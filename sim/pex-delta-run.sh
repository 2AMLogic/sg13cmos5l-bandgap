#!/usr/bin/env bash
# sg13cmos5l-bandgap -- the T1-item-7 (post-layout verification) delta runner, issue #32,
# Part of #5. One item-5 bench per invocation, over the whole spec/target-spec.md §PVT grid:
#
#   source sim/env.sh && sim/pex-delta-run.sh closed-loop-startup
#
# One invocation runs ONE `klt pex` request -- the bench's committed `klt sim` request over
# the 45-point grid, twice: once on the schematic DUT, once on the netlist `klt pex` itself
# extracts from the committed top-cell GDS on the same run -- then writes three append-only
# artifacts beside the extraction of record's (sim/pex-run.sh):
#
#   <bench>/envelopes/<UTC>-<short sha>.<bench>.json   the raw `klt pex --format json` envelope:
#                                                    the per-corner, per-measurement
#                                                    schematic-vs-extracted delta[]. THIS is
#                                                    what manifests/ cites for T1 item 7.
#   <bench>/records/<UTC>-<short sha>.<bench>.json     the repo's own record: the pins, the
#                                                    hashes of everything that ran, the
#                                                    extraction disclosures, and the per-row
#                                                    reduction of delta[].
#   <bench>/extracted/...                             the extracted netlist, committed when
#                                                    no byte-identical one is there already.
#
# Figures are SIMULATED, on both legs, and every leg goes to the Spot batch fleet
# (`--backend batch --wait-for-capacity 600`), never to a local ngspice loop. A failed
# submit is recorded and reported, never replaced by a local grid.
#
# HOW ONE DECK BINDS ON BOTH LEGS (decision record 0025). `klt pex` reuses the deck's
# positional `Xdut` line verbatim on both sides, and the item-5 decks probe nodes that
# extraction names differently (`v(xdut.sns1)` against the layout's own `in_n|sns1`, and
# `v(xdut.xx3.det)` against a flat `det`). So, for this run only and under sim/build/:
#   - sim/tools/pex_derive.py stage-dut wraps the staged DUT (sim/runner-lib.sh cm5_stage_dut)
#     with the extracted header's pin list, promoting the probe nets to pins;
#   - `klt pex --flatten-schematic` inlines the three leaf subcircuits on the schematic leg,
#     so it compares flat against flat and `model_mismatch` is null;
#   - sim/tools/pex_derive.py deck/request point the bench's own template and committed
#     request at a deck whose `Xdut` line and probe expressions use those pin names.
# Nothing under design/ or a bench directory is edited; the item-5 benches keep their own
# decks, requests and envelopes untouched. The schematic leg is electrically the item-5
# bench's circuit -- its values reproduce the item-5 envelope's, which
# sim/pex-bandgap-top/README.md records.
#
# $CM5_PEX_PROBE=<process>/<supply V>/<temp C> (e.g. typ/3.3/27) narrows the request to that
# one corner, forces `--backend local` and writes everything under sim/build/ instead of the
# bench directory: a single-corner debug probe, never a citable artifact and never a grid.
#
# Exit: 0 the delta ran and every delta[] row passed; 2 bad usage; 3 missing prerequisite;
# 4 an artifact path exists (append-only); 5 the delta ran and did not pass, or the submit
# failed (an envelope and a record stating it are written either way); 6 DUT or pin missing.
set -euo pipefail

SIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SIM_DIR}/.." && pwd)"
PEX_BENCH="pex-bandgap-top"
PEX_DIR="${SIM_DIR}/${PEX_BENCH}"

if [[ $# -ne 1 || "$1" == -* ]]; then
  echo "usage: source sim/env.sh && sim/pex-delta-run.sh <item-5 bench-directory-name>" >&2
  echo "  e.g. sim/pex-delta-run.sh closed-loop-startup" >&2
  exit 2
fi
BENCH="$1"
BENCH_DIR="${SIM_DIR}/${BENCH}"
TAG="pex-delta-run.sh[${BENCH}]"
[[ -f "${PEX_DIR}/pex.json" ]] || { echo "${TAG}: ${PEX_DIR}/pex.json is missing." >&2; exit 2; }
[[ -f "${BENCH_DIR}/bench.json" ]] || { echo "${TAG}: ${BENCH_DIR}/bench.json is missing; not a bench directory." >&2; exit 2; }

# Which committed request this bench's delta re-runs, and the rows its envelope is cited for.
read -r REQUEST_NAME ROWS_JOINED < <(python3 -I - "${PEX_DIR}/pex.json" "${BENCH}" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
for b in cfg["delta"]["benches"]:
    if b["bench"] == sys.argv[2]:
        print(b["request"], ",".join(b["rows"]))
        break
else:
    sys.exit("pex.json delta.benches names no %s" % sys.argv[2])
PY
) || { echo "${TAG}: ${BENCH} is not a delta bench in ${PEX_DIR}/pex.json." >&2; exit 2; }
read -r TMPL_NAME < <(python3 -I - "${BENCH_DIR}/bench.json" "${REQUEST_NAME}" "${ROWS_JOINED}" "${BENCH}" <<'PY'
import json, sys
meta, request_name, rows, bench = sys.argv[1:]
b = json.load(open(meta))
want = sorted(rows.split(","))
if b.get("request", "request-grid.json") != request_name or sorted(b["spec_rows"]) != want:
    sys.exit("pex.json delta.benches[%s] (%s: %s) disagrees with bench.json (%s: %s)"
             % (bench, request_name, rows, b.get("request", "request-grid.json"), ",".join(b["spec_rows"])))
print(b.get("deck_template", "deck.cir.tmpl"))
PY
) || { echo "${TAG}: bench.json does not name ${REQUEST_NAME} for the rows ${ROWS_JOINED} (pex.json delta.benches[${BENCH}]); see above." >&2; exit 2; }
REQUEST_SRC="${BENCH_DIR}/${REQUEST_NAME}"
TMPL_SRC="${BENCH_DIR}/${TMPL_NAME}"
# Two benches name a sibling's template (`../closed-loop-vref-pvt/vref.cir.tmpl`, decision
# record 0017); the record cites the repo-relative path, normalised.
TMPL_REL="$(python3 -I -c 'import os, sys; print(os.path.relpath(os.path.realpath(sys.argv[1]), sys.argv[2]))' "${TMPL_SRC}" "${REPO_DIR}")"
for f in "${REQUEST_SRC}" "${TMPL_SRC}"; do
  [[ -f "${f}" ]] || { echo "${TAG}: ${f} is missing." >&2; exit 2; }
done

# shellcheck source=env.sh
source "${SIM_DIR}/env.sh" || { echo "${TAG}: sim/env.sh refused; see the error above." >&2; exit 3; }
# shellcheck source=runner-lib.sh
source "${SIM_DIR}/runner-lib.sh"

PROBE="${CM5_PEX_PROBE:-}"
cm5_gate "${TAG}" ngspice klt python3 sha256sum git
cm5_bench_osdi_gate "${TAG}" "${BENCH_DIR}/bench.json"
cm5_pinned_source "${TAG}" "${REPO_DIR}"
cm5_pex_config "${TAG}" "${PEX_DIR}/pex.json"
for rel in "${PEX_LAYOUT}" "${PEX_DUT_REL}"; do
  [[ -f "${REPO_DIR}/${rel}" ]] \
    || { echo "${TAG}: SOURCE_MISSING ${rel} is not in this tree." >&2; exit 6; }
done
cm5_pex_args "${TAG}"
cm5_pex_klt "${TAG}"
read -r BACKEND WAIT_S < <(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))["delta"]
print(d["backend"], d["wait_for_capacity_s"])' "${PEX_DIR}/pex.json")

# ---- artifacts: committed beside the extraction of record, or a scratch probe ------------
if [[ -n "${PROBE}" ]]; then
  echo "${TAG}: CM5_PEX_PROBE=${PROBE} -- one corner, --backend local, nothing committed." >&2
  mkdir -p "${SIM_DIR}/build/pex-probe/${BENCH}"
  cm5_record_path "${TAG}" "${REPO_DIR}" "${SIM_DIR}/build/pex-probe/${BENCH}" ".probe"
  ENVELOPE="${SIM_DIR}/build/pex-probe/${BENCH}/${STAMP}-${SHA}.probe-envelope.json"
  REC="${SIM_DIR}/build/pex-probe/${BENCH}/${STAMP}-${SHA}.probe-record.json"
  ENVELOPE_NAME="${STAMP}-${SHA}.probe.json"
  BACKEND="local"
else
  mkdir -p "${PEX_DIR}/records" "${PEX_DIR}/envelopes" "${PEX_DIR}/extracted"
  cm5_record_path "${TAG}" "${REPO_DIR}" "${PEX_DIR}/records" ".${BENCH}"
  ENVELOPE_NAME="${STAMP}-${SHA}.${BENCH}.json"
  ENVELOPE="${PEX_DIR}/envelopes/${ENVELOPE_NAME}"
  NETLIST_NAME="${STAMP}-${SHA}.${BENCH}.spice"
fi
cm5_assert_append_only "${TAG}" "${ENVELOPE}"

# ---- the schematic DUT: the item-5 staging, then the PEX derivation (decision record 0025)
WORK="${SIM_DIR}/build/pex-delta/${BENCH}"
rm -rf "${WORK}"; mkdir -p "${WORK}/staged" "${WORK}/pex"
cm5_stage_dut "${TAG}" "${REPO_DIR}" "${WORK}/staged"
python3 -I "${SIM_DIR}/tools/pex_derive.py" stage-dut \
  --staged "${CM5_DUT}" --out "${WORK}/pex/bandgap_top.spice" \
  --pins "${PEX_PINS[@]}" --global "${PEX_DUT_GLOBALS[@]}" > "${WORK}/stage-dut.json" \
  || { echo "${TAG}: the staged DUT is not the expected wrapper; see the error above." >&2; exit 6; }
PEX_DUT="${WORK}/pex/bandgap_top.spice"

# ---- the deck: the bench's own fixture, with the PEX instantiation line ------------------
# @@WORK@@ is the directory holding the PEX-staged DUT, so the template's own
# `.include "@@WORK@@/bandgap_top.spice"` resolves unmodified.
cm5_render_deck "${TAG}" "${TMPL_SRC}" "${BENCH_DIR}/bench.json" "${WORK}/pex" "${WORK}/pex/deck.rendered.cir"
DUT_LINE="Xdut ${PEX_PINS[*]} ${CM5_DUT_SUBCKT}"
python3 -I "${SIM_DIR}/tools/pex_derive.py" deck \
  --in "${WORK}/pex/deck.rendered.cir" --out "${WORK}/deck.cir" --dut-line "${DUT_LINE}" \
  > "${WORK}/deck.json" \
  || { echo "${TAG}: the rendered deck has no single ${CM5_DUT_SUBCKT} instantiation to re-pin." >&2; exit 2; }

# ---- the request: the committed grid request, probes rewritten to the pin names ----------
REQUEST="${WORK}/request.json"
python3 -I "${SIM_DIR}/tools/pex_derive.py" request \
  --src "${REQUEST_SRC}" --out "${REQUEST}" --netlist "${WORK}/deck.cir" --pins "${PEX_PINS[@]}" \
  > "${WORK}/request-derivation.json" \
  || { echo "${TAG}: ${REQUEST_SRC} probes a node the PEX pin set does not carry." >&2; exit 2; }
if [[ -n "${PROBE}" ]]; then
  python3 -I - "${REQUEST}" "${PROBE}" <<'PY'
import json, sys
path, probe = sys.argv[1:]
proc, supply, temp = probe.split("/")
r = json.load(open(path))
if [c["name"] for c in r["corners"]["process"] if c["name"] == proc] != [proc]:
    sys.exit("no process corner %r" % proc)
r["corners"]["process"] = [c for c in r["corners"]["process"] if c["name"] == proc]
r["corners"]["supply_v"] = {k: [float(supply)] for k in r["corners"]["supply_v"]}
r["corners"]["temperature_c"] = [float(temp)]
json.dump(r, open(path, "w"), indent=2)
PY
fi

# ---- the run -----------------------------------------------------------------------------
PEX_RUN_ARGS=("${PEX_ARGS[@]}" --flatten-schematic "${REPO_DIR}/${PEX_LAYOUT}" "${REQUEST}")
if [[ -n "${PROBE}" ]]; then
  PEX_RUN_ARGS+=(--backend local)
else
  PEX_RUN_ARGS+=(--backend "${BACKEND}" --wait-for-capacity "${WAIT_S}")
fi
PEX_RUN_ARGS+=(-o "${WORK}/extracted.spice" --outdir "${WORK}/out" --format json
               --envelope-out "${WORK}/envelope.json")
echo "${TAG}: ${KLT_CMD[*]} pex --engine ${PEX_ENGINE} --deck-file ${PEX_DECK_FILE} --deck ${PEX_DECK} --top ${PEX_TOP} --pins $(IFS=,; echo "${PEX_PINS[*]}") (${#PEX_DEVICE_PARAMS[@]} --device-param) --flatten-schematic <${BENCH} request> --backend ${BACKEND}$([[ -n "${PROBE}" ]] || echo " --wait-for-capacity ${WAIT_S}")" >&2
KLT_RC=0
"${KLT_CMD[@]}" "${PEX_RUN_ARGS[@]}" > "${WORK}/stdout.json" 2> "${WORK}/klt.err" || KLT_RC=$?
# 0 = every delta row passed; 3 = a row failed its limit; 4 = a row errored / nothing compared.
if (( KLT_RC != 0 && KLT_RC != 3 && KLT_RC != 4 )); then
  echo "${TAG}: klt pex exited ${KLT_RC}; tail of stderr:" >&2
  tail -20 "${WORK}/klt.err" >&2 || true
fi
if [[ ! -s "${WORK}/envelope.json" && -s "${WORK}/stdout.json" ]]; then
  cp "${WORK}/stdout.json" "${WORK}/envelope.json"
fi

EXTRACTED_REL=""
if [[ -z "${PROBE}" && -s "${WORK}/extracted.spice" ]]; then
  EXTRACTED_REL="$(cm5_pex_commit_netlist "${TAG}" "${WORK}/extracted.spice" "${PEX_BENCH}" "${NETLIST_NAME}")"
fi

set +e
python3 -I "${SIM_DIR}/tools/pex_delta_record.py" \
  --envelope "${WORK}/envelope.json" --envelope-out "${ENVELOPE}" --record "${REC}" \
  --pex-config "${PEX_DIR}/pex.json" --bench "${BENCH}" \
  --request "${REQUEST}" --source-request "${REQUEST_SRC}" --source-request-rel "sim/${BENCH}/${REQUEST_NAME}" \
  --request-derivation "${WORK}/request-derivation.json" \
  --deck "${WORK}/deck.cir" --template "${TMPL_SRC}" --template-rel "${TMPL_REL}" \
  --derivation "${WORK}/stage-dut.json" --staged-dut "${CM5_DUT}" --source-dut "${CM5_DUT_FETCHED}" \
  --pex-dut "${PEX_DUT}" --layout "${REPO_DIR}/${PEX_LAYOUT}" --layout-rel "${PEX_LAYOUT}" \
  --dut-rel "${PEX_DUT_REL}" --bench-json "${BENCH_DIR}/bench.json" \
  --extracted-netlist "${EXTRACTED_REL}" --netlist-name "${NETLIST_NAME:-}" --envelope-name "${ENVELOPE_NAME}" \
  --klt-rc "${KLT_RC}" --backend "${BACKEND}" --ngspice "${NGSPICE_VERSION}" --pdk-rev "${CM5_PDK_REVISION}" \
  --git-sha "${SHA}" --stamp "${STAMP}" --src-repo "${SRC_REPO}" --src-commit "${SRC_COMMIT}" \
  --klt-err "${WORK}/klt.err" ${PROBE:+--probe}
exit $?
