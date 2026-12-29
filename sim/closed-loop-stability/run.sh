#!/usr/bin/env bash
# sg13cmos5l-bandgap -- closed-loop stability bench (issue #319). Cold start:
#
#   source sim/env.sh && sim/closed-loop-stability/run.sh extracted  # or schematic or control
#
# schematic / extracted: three `klt sim` grids over the 45 ratified points on the Spot batch
# fleet -- loop gain (request-ac.json), supply pulse (request-tran.json) and the pulse again at
# half the time step. control: the candidate amplifier at the one corner its committed probe
# ran, `--backend local`, no half step (a single-unit run). Writes envelopes/ and records/
# (append-only). Characterisation: no limit is graded. Figures are SIMULATED.
#
# Exit: 0 runs completed (and, for control, reproduced the committed record); 2 usage;
# 3 prerequisite; 4 artifact exists; 5 collection was incomplete or the control missed.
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
cm5_gate "${TAG}" ngspice klt python3 sha256sum git patch flock
cm5_bench_osdi_gate "${TAG}" "${BENCH_DIR}/bench.json"

field() { python3 -I -c 'import json,sys; v=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): v=v[k]
print(v)' "${BENCH_DIR}/bench.json" "$1"; }

WORK="${SIM_DIR}/build/${TAG}/${DUT}"
mkdir -p "${WORK}" "${BENCH_DIR}/records" "${BENCH_DIR}/envelopes"
# A second invocation must not stage inputs or submit while the first owns this DUT.
exec 9<"${WORK}"
flock -n 9 || { echo "${TAG}: another runner is using ${WORK}" >&2; exit 3; }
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
# klt's recovery state, the widest collection and the completion mark live in a directory
# keyed by the inputs that made them. Identical inputs return to it, so klt can check them and
# reuse a receipt, shard map or completion record. Changed inputs start in a separate one.
# klt submits afresh when the inputs no longer match its receipt, even while that job's launch
# is unconfirmed. The `unresolved` link is therefore set before each dispatch of a run not
# yet complete, and while it stands nothing is dispatched for other inputs.
inputs_digest() {
  sha256sum "${WORK}/request-$1.json" "${WORK}/${1%-half}.cir" "${CLOSED}" "${WORK}/opened.spice" \
    | cut -d' ' -f1
  echo "${CM5_PDK_REVISION}"
}
recovery_state() {
  [[ -e "$1/batch-receipt.json" || -e "$1/batch-shards.json" || -e "$1/batch-complete.json" ]]
}
collect_run() {
  local run="$1" unresolved="${WORK}/$1.unresolved" legacy="${WORK}/out-$1"
  local state dir best attempt result rc digest key
  digest="$(inputs_digest "${run}")"
  key="$(sha256sum <<<"${digest}" | cut -c1-16)"
  state="${WORK}/${run}.inputs-${key}"
  dir="${state}/out-${run}" best="${state}/best"
  [[ "${DUT}" != control ]] || dir="${legacy}"
  mkdir -p "${state}"
  # A control run is local and repeatable: never publish an earlier one.
  [[ "${DUT}" != control ]] || rm -f "${best}"
  local -a resume
  out=""
  # Earlier runners kept klt's state here, with no dependable record of its inputs. Its job
  # may be unconfirmed or running, so nothing is dispatched beside it.
  if [[ "${DUT}" != control && -n "$(ls -A "${legacy}" 2>/dev/null)" ]]; then
    echo "${TAG}: ${legacy} holds ${run} state from an earlier runner. Nothing submitted. Reconcile the job IDs in it (klt sim --attach), and once all are finished move it aside and remove ${unresolved}." >&2
    collection_failed=1
    return
  fi
  # Already collected for these inputs: publish it even if this collection fails.
  [[ ! -e "${best}/stdout.json" ]] || out="${best}/stdout.json"
  while :; do
    resume=()
    if [[ -L "${unresolved}" && "$(cat "${unresolved}/inputs.sha256" 2>/dev/null)" != "${digest}" ]]; then
      echo "${TAG}: ${run} inputs differ from those of the unresolved job in $(readlink "${unresolved}"). Nothing submitted. Restore them to recover it, or remove ${unresolved} once its jobs are confirmed finished." >&2
      break
    elif recovery_state "${dir}"; then
      resume=(--resume)
    elif [[ -L "${unresolved}" ]]; then
      echo "${TAG}: reconcile the job in ${unresolved} before retrying ${run}. Its klt receipt or shard map is missing." >&2
      break
    elif [[ -e "${dir}/checkpoint.json" ]]; then
      resume=(--resume)
    fi
    attempt="$(mktemp -d "${WORK}/${run}.${STAMP}.XXXXXX")"
    printf '%s\n' "${digest}" > "${attempt}/inputs.sha256"
    [[ "${DUT}" == control || -L "${unresolved}" || -e "${state}/done" ]] \
      || ln -s "${attempt}" "${unresolved}"
    if [[ "${DUT}" == control ]]; then
      rc=0
      klt sim --backend local --format json -o "${dir}" "${WORK}/request-${run}.json" \
        > "${attempt}/stdout.json" 2> "${attempt}/stderr" || rc=$?
      (( rc == 0 )) || cat "${attempt}/stderr" >&2
    else
      cm5_grid_submit "${TAG}" "${WORK}/request-${run}.json" "${dir}" \
        "${attempt}/stdout.json" "${attempt}/stderr" "${resume[@]}"
      rc="${CM5_KLT_RC}"
    fi
    echo "${rc}" > "${attempt}/exit-code"
    result="$(python3 -I "${SIM_DIR}/tools/stability.py" collection "${attempt}")"
    case "${result}" in
      collected|partial|skipped|skipped-open)
        if [[ -e "${best}/stdout.json" ]] && ! python3 -I "${SIM_DIR}/tools/stability.py" \
             supersedes "${attempt}/stdout.json" "${best}/stdout.json"; then
          echo "${TAG}: ${run} collection in ${attempt} lost coverage. Keeping ${best}." >&2
        else
          ln -sfn "${attempt}" "${best}"
        fi
        out="${best}/stdout.json" ;;&
      collected)
        touch "${state}/done"
        rm -f "${unresolved}"
        return ;;
      partial)  # A completed run has no job left to protect.
        [[ -e "${state}/done" ]] || ln -sfn "${attempt}" "${unresolved}" ;;
      skipped|skipped-open)
        # `skipped` means every job is finished, so changed limits may start a new run.
        if [[ "${result}" == skipped ]]; then
          rm -f "${unresolved}"
        elif [[ "${DUT}" != control && ! -e "${state}/done" ]]; then
          ln -sfn "${attempt}" "${unresolved}"
        fi
        echo "${TAG}: ${run} has corners the worker skipped. Raise the limit named in ${attempt}/stderr before rerunning." >&2
        break ;;
      refused)  # klt confirmed a capacity refusal. A fresh retry is safe without a receipt.
        recovery_state "${dir}" || rm -f "${unresolved}" ;;
      unknown)
        ln -sfn "${attempt}" "${unresolved}"
        echo "${TAG}: ${run} launch unconfirmed. Job diagnostics retained in ${attempt}." >&2
        break ;;
      *) recovery_state "${dir}" || rm -f "${unresolved}"
         echo "${TAG}: ${run} collection failed. See ${attempt}." >&2
         break ;;
    esac
    if [[ "${DUT}" == control ]] || (( $(date +%s) >= SUBMIT_DEADLINE )); then
      break
    fi
    echo "${TAG}: ${run} ${result}. Waiting to retry." >&2
    sleep 60
    (( $(date +%s) < SUBMIT_DEADLINE )) || break
  done
  collection_failed=1
}

collection_failed=0
envelopes=()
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
  final="${BENCH_DIR}/envelopes/${STAMP}-${SHA}.${DUT}.${run}.json"
  cm5_assert_append_only "${TAG}" "${final}"
  collect_run "${run}"
  if [[ -n "${out}" ]]; then
    cp "${out}" "${final}"
    envelopes+=("--${run}" "${final}")
    echo "${TAG}: saved ${run} collection in ${final}." >&2
  else
    echo "${TAG}: ${run} wrote no usable envelope." >&2
  fi
  (( collection_failed == 0 )) || break
done

# AC and pulse are required for a record. A failed half step can still leave both usable.
(( ${#envelopes[@]} >= 4 )) || exit 5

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
python3 -I "${SIM_DIR}/tools/stability.py" record --bench-json "${BENCH_DIR}/bench.json" \
  --dut "${DUT}" --out "${REC}" --meta "${WORK}/meta.json" "${envelopes[@]}"
echo "${TAG}: wrote ${REC}"
(( collection_failed == 0 )) || exit 5
