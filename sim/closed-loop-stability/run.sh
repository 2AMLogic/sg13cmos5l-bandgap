#!/usr/bin/env bash
# sg13cmos5l-bandgap -- closed-loop stability bench (issue #319). Cold start:
#
#   source sim/env.sh && sim/closed-loop-stability/run.sh schematic|extracted|control
#
# schematic / extracted: three `klt sim` grids over the 45 ratified points on the Spot batch
# fleet -- loop gain (request-ac.json), supply pulse (request-tran.json) and the pulse again at
# half the time step. control: the candidate amplifier at the one corner its committed probe
# ran, `--backend local`, no half step (a single-unit run). Writes envelopes/ and records/
# (append-only). Characterisation: no limit is graded. Figures are SIMULATED.
#
# Exit: 0 runs completed (and, for control, reproduced the committed record); 2 usage;
# 3 prerequisite; 4 artifact exists; 5 a run gave no usable envelope or the control missed.
set -euo pipefail
BENCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${BENCH_DIR}/../.." && pwd)"
SIM_DIR="${REPO_DIR}/sim"
TAG="closed-loop-stability"
DUT="${1:-}"
case "${DUT}" in schematic|extracted|control) ;; *)
  echo "usage: source sim/env.sh && $0 schematic|extracted|control" >&2; exit 2 ;;
esac
# shellcheck source=../env.sh
source "${SIM_DIR}/env.sh" || exit 3
# shellcheck source=../runner-lib.sh
source "${SIM_DIR}/runner-lib.sh"
cm5_gate "${TAG}" ngspice klt python3 sha256sum git patch
cm5_bench_osdi_gate "${TAG}" "${BENCH_DIR}/bench.json"

field() { python3 -I -c 'import json,sys; v=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): v=v[k]
print(v)' "${BENCH_DIR}/bench.json" "$1"; }

# fleet_lost <envelope>: true when a unit reports the fleet lost it (a lost shard, a job that
# failed, timed out or was interrupted) rather than a simulation outcome; false with no envelope.
fleet_lost() { python3 -I -c 'import json,sys
try: e = json.load(open(sys.argv[1]))
except (OSError, ValueError): sys.exit(1)
codes = (d.get("code", "") for c in e.get("corners") or [] for d in c.get("diagnostics") or [])
sys.exit(0 if any(c == "lost_shard" or c.startswith("batch_") for c in codes) else 1)' "$1"; }

WORK="${SIM_DIR}/build/${TAG}/${DUT}"
rm -rf "${WORK}"; mkdir -p "${WORK}" "${BENCH_DIR}/records" "${BENCH_DIR}/envelopes"
cm5_record_path "${TAG}" "${REPO_DIR}" "${BENCH_DIR}/records" ".${DUT}"

if [[ "${DUT}" == extracted ]]; then
  SOURCE="$(field extracted_netlist)"
  WANT="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraction"]["netlist_sha256"])' \
    "${REPO_DIR}/$(field extracted_envelope)")"
  [[ "$(sha256sum "${REPO_DIR}/${SOURCE}" | cut -d' ' -f1)" == "${WANT#sha256:}" ]] \
    || { echo "${TAG}: ${SOURCE} is not the netlist the item-7 envelope names." >&2; exit 3; }
  CLOSED="${REPO_DIR}/${SOURCE}"
  python3 -I "${SIM_DIR}/tools/stability.py" open-loop --kind extracted --in "${CLOSED}" --out "${WORK}/opened.spice"
  XAC="Xdut det fb sns1 sns2 vdd vref 0 drive sg13cmos5l_bandgap_top"
  XTRAN="Xdut det fb sns1 sns2 vdd vref 0 sg13cmos5l_bandgap_top"
else
  SOURCE="design/sg13cmos5l/netlist/bandgap_top.spice"
  PATCH=""
  [[ "${DUT}" == control ]] && PATCH="${REPO_DIR}/$(field positive_control.candidate_patch)"
  cm5_stage_dut "${TAG}" "${REPO_DIR}" "${WORK}" "${PATCH}"
  CLOSED="${CM5_DUT}"
  python3 -I "${SIM_DIR}/tools/stability.py" open-loop --kind schematic --in "${CLOSED}" --out "${WORK}/opened.spice"
  XAC="Xdut vdd vref 0 drive fb sg13cmos5l_bandgap_top"
  XTRAN="Xdut vdd vref 0 sg13cmos5l_bandgap_top"
fi

printf '%s\n' "${WORK}/opened.spice" > "${WORK}/dut.ac"; printf '%s\n' "${XAC}" > "${WORK}/x.ac"
printf '%s\n' "${CLOSED}" > "${WORK}/dut.tran"; printf '%s\n' "${XTRAN}" > "${WORK}/x.tran"
printf '3.3\n' > "${WORK}/vdd"
for k in ac tran; do
  cm5_render_deck "${TAG}" "${BENCH_DIR}/${k}.cir.tmpl" "${BENCH_DIR}/bench.json" "${WORK}" "${WORK}/${k}.cir" \
    "DUT=${WORK}/dut.${k}" "XDUT=${WORK}/x.${k}" "VDD=${WORK}/vdd"
done

SUBMIT_DEADLINE="${CM5_SUBMIT_DEADLINE:-$(( $(date +%s) + 3600 ))}"
RUNS=(ac tran tran-half); [[ "${DUT}" == control ]] && RUNS=(ac tran)
for run in "${RUNS[@]}"; do
  kind="${run%-half}"
  python3 -I - "${BENCH_DIR}/request-${kind}.json" "${BENCH_DIR}/bench.json" "${WORK}/request-${run}.json" \
    "${WORK}/${kind}.cir" "${run}" "${DUT}" <<'PY'
import json, sys
src, bench, dst, deck, run, dut = sys.argv[1:]
r, b = json.load(open(src)), json.load(open(bench))
r["netlist"] = deck
if run == "tran-half":
    r["analysis"]["args"] = b["half_step_tran_args"]
if dut == "extracted":
    r["netlist_source"] = "extracted"
if dut == "control":
    proc, supply, temp = b["positive_control"]["corner"].split("/")
    r["corners"] = {"process": [c for c in r["corners"]["process"] if c["name"] == proc],
                    "supply_v": {"Vvdd": [float(supply.rstrip("V"))]},
                    "temperature_c": [int(temp.rstrip("C"))]}
    r.pop("batch", None)
    r.pop("remote", None)
json.dump(r, open(dst, "w"), indent=2)
PY
  out="${WORK}/${run}.envelope.json"
  if [[ "${DUT}" == control ]]; then
    rc=0
    klt sim --backend local --format json -o "${WORK}/out-${run}" "${WORK}/request-${run}.json" \
      > "${out}" 2> "${WORK}/${run}.err" || rc=$?
  else
    # The fleet is shared: a submit refused for capacity after its 600 s wait, whose launch
    # timed out or stayed unconfirmed, or with a unit the fleet lost rather than simulated
    # (fleet_lost), is resubmitted until CM5_SUBMIT_DEADLINE (epoch seconds; default one hour
    # after this run started). Only the last kind resumes: a shard that ran is not rerun, while
    # a job that never launched goes in fresh (--cancel refuses it). Never a local run.
    resume=(); for (( try = 1; ; try++ )); do
      cm5_grid_submit "${TAG}" "${WORK}/request-${run}.json" "${WORK}/out-${run}" "${out}" "${WORK}/${run}.err" \
        "${resume[@]}"
      (( CM5_KLT_RC != 0 )) && { grep -qE '"code": "(batch_no_capacity|batch_concurrency_cap|batch_launch_unknown)"|launch timed out' \
          "${out}" "${WORK}/${run}.err" || fleet_lost "${out}"; } || break
      (( $(date +%s) < SUBMIT_DEADLINE )) || break
      resume=(); fleet_lost "${out}" && resume=(--resume)
      echo "${TAG}: ${run} not launched or incomplete (try ${try}); resubmitting." >&2
      sleep 60
    done
  fi
  # A point with no unity crossing is a per-measurement error (nonzero exit), so the envelope,
  # not the exit code, decides whether the run is usable.
  python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])).get("corners") else 1)' "${out}" \
    || { cat "${WORK}/${run}.err" >&2; echo "${TAG}: ${run} wrote no usable envelope." >&2; exit 5; }
  final="${BENCH_DIR}/envelopes/${STAMP}-${SHA}.${DUT}.${run}.json"
  cm5_assert_append_only "${TAG}" "${final}"
  cp "${out}" "${final}"
done

python3 -I - "${WORK}/meta.json" "${SHA}" "${STAMP}" "${CM5_PDK_REVISION}" "${NGSPICE_VERSION}" \
  "$(klt --version)" "${SOURCE}" "${REPO_DIR}" "${CLOSED}" "${WORK}" "${DUT}" <<'PY'
import hashlib, json, sys
out, sha, stamp, pdk, ngspice, klt, source, repo, closed, work, dut = sys.argv[1:]
h = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
bench = repo + "/sim/closed-loop-stability/"
json.dump({"repo_git_sha": sha, "timestamp_utc": stamp, "pdk_revision": pdk,
           "simulator": {"ngspice_local": ngspice, "klt": klt,
                         "backend": "local" if dut == "control" else "batch"},
           "source_path": source, "source_sha256": h(repo + "/" + source),
           "closed_dut_sha256": h(closed), "opened_dut_sha256": h(work + "/opened.spice"),
           "bench_files_sha256": {n: h(bench + n) for n in (
               "run.sh", "bench.json", "ac.cir.tmpl", "tran.cir.tmpl",
               "request-ac.json", "request-tran.json")},
           "tool_sha256": h(repo + "/sim/tools/stability.py")}, open(out, "w"))
PY
ARGS=(record --bench-json "${BENCH_DIR}/bench.json" --dut "${DUT}" --out "${REC}" --meta "${WORK}/meta.json"
      --ac "${BENCH_DIR}/envelopes/${STAMP}-${SHA}.${DUT}.ac.json"
      --tran "${BENCH_DIR}/envelopes/${STAMP}-${SHA}.${DUT}.tran.json")
[[ "${DUT}" == control ]] || ARGS+=(--tran-half "${BENCH_DIR}/envelopes/${STAMP}-${SHA}.${DUT}.tran-half.json")
rc=0; python3 -I "${SIM_DIR}/tools/stability.py" "${ARGS[@]}" || rc=$?
echo "${TAG}: wrote ${REC}"
exit "${rc}"
