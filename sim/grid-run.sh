#!/usr/bin/env bash
# sg13cmos5l-bandgap -- shared PVT-grid runner for the T1-item-5 corner-verification
# benches (issue #30, Part of #5). Cold start:
#
#   source sim/env.sh && sim/grid-run.sh closed-loop-vref-pvt
#
# One invocation runs ONE bench's committed `klt sim` request over the whole
# spec/target-spec.md §PVT grid on the Spot batch fleet, then writes two artifacts:
#
#   <bench>/envelopes/<UTC>-<short sha>.json   the raw `klt sim --format json` envelope.
#                                              THIS is what manifests/ cites for T1 item 5;
#                                              `klt signoff` reads it, not the record below.
#   <bench>/records/<UTC>-<short sha>.json     the repo's own append-only record: the pin,
#                                              the DUT and deck hashes, the per-row verdict
#                                              and binding corner, and the envelope's name.
#
# Why one runner and not one per bench (issue #37's sequencing advice, decision record 0008):
# the five benches differ only in their deck fixture, their request and their criteria text.
# Those three live in the bench directory. All benches share the staging and submission
# steps here and the record writer in tools/grid_record.py.
#
# A bench directory must contain:
#   bench.json          {bench, kind, testbench, spec_rows[], criteria, osdi[],
#                        deck_substitutions{}, deck_template, request}
#                       optional candidate_patch: repo-relative DUT delta for a bench with empty spec_rows.
#                       plus the OPTIONAL `expected_failure` {rows[], failing_points, of, why}:
#                       a bench whose grid is expected to FAIL its graded bound declares it
#                       there with the exact point count, so sim/tests/test-grid-benches.sh
#                       accepts that one failure and still catches any other. The runner
#                       itself does not read it -- a failing grid still exits 5 here.
#   <deck_template>     the deck body; @@WORK@@ is the scratch dir, plus bench.json's own keys
#   <request>           the committed, host-portable `klt sim` request (see any bench README)
#
# `deck_template` and `request` are named by bench.json rather than fixed, so a bench whose
# files a ratified decision record already cites by name keeps those names.
#
# Figures are SIMULATED. Grids go to the batch fleet, never to a local ngspice loop; a failed
# submit is recorded and reported, never replaced by a local grid (sim/README.md, CLAUDE.md).
#
# Exit: 0 grid ran and every point passed; 2 bad usage / malformed bench directory;
# 3 missing prerequisite; 4 record exists; 5 the grid ran but did not pass, or the submit
# failed (an envelope and a record stating it are written either way); 6 DUT or pin missing.
set -euo pipefail

SIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SIM_DIR}/.." && pwd)"

if [[ $# -ne 1 || "$1" == -* ]]; then
  echo "usage: source sim/env.sh && sim/grid-run.sh <bench-directory-name>" >&2
  echo "  e.g. sim/grid-run.sh closed-loop-vref-pvt" >&2
  exit 2
fi
BENCH="$1"
BENCH_DIR="${SIM_DIR}/${BENCH}"
TAG="grid-run.sh[${BENCH}]"

[[ -f "${BENCH_DIR}/bench.json" ]] \
  || { echo "${TAG}: ${BENCH_DIR}/bench.json is missing; not a grid bench directory." >&2; exit 2; }
read -r TMPL_NAME REQUEST_NAME PATCH_NAME < <(python3 -I -c '
import json, sys
b = json.load(open(sys.argv[1]))
patch = b.get("candidate_patch", "")
if patch and b["spec_rows"] != []:
    sys.exit("a candidate bench must declare empty spec_rows")
print(b.get("deck_template", "deck.cir.tmpl"), b.get("request", "request-grid.json"), patch)
' "${BENCH_DIR}/bench.json") \
  || { echo "${TAG}: ${BENCH_DIR}/bench.json is not readable JSON." >&2; exit 2; }
for f in "${TMPL_NAME}" "${REQUEST_NAME}"; do
  [[ -f "${BENCH_DIR}/${f}" ]] \
    || { echo "${TAG}: ${BENCH_DIR}/${f} (named by bench.json) is missing." >&2; exit 2; }
done
TMPL="${BENCH_DIR}/${TMPL_NAME}"
REQUEST_SRC="${BENCH_DIR}/${REQUEST_NAME}"

# shellcheck source=env.sh
source "${SIM_DIR}/env.sh" || { echo "${TAG}: sim/env.sh refused; see the error above." >&2; exit 3; }
# shellcheck source=runner-lib.sh
source "${SIM_DIR}/runner-lib.sh"

cm5_gate "${TAG}" ngspice klt python3 sha256sum git
cm5_bench_osdi_gate "${TAG}" "${BENCH_DIR}/bench.json"

cm5_pinned_source "${TAG}" "${REPO_DIR}"

WORK="${SIM_DIR}/build/${BENCH}"
rm -rf "${WORK}"; mkdir -p "${WORK}/out"
cm5_stage_dut "${TAG}" "${REPO_DIR}" "${WORK}" "${PATCH_NAME:+${REPO_DIR}/${PATCH_NAME}}"

# ---- deck: the bench's own fixture, with @@WORK@@ and bench.json's substitutions ----
# Line 1 is a generated `*` comment on purpose (issue #19): `klt sim` `.include`s this deck
# into a top deck of its own, so a SPICE title line here would be parsed as a netlist element.
DECK="${WORK}/deck.cir"
cm5_render_deck "${TAG}" "${TMPL}" "${BENCH_DIR}/bench.json" "${WORK}" "${DECK}"

# ---- request: the committed grid request, with `netlist` pointed at the generated deck ----
# Candidate requests retain the comparison limits but carry no signoff row tags.
# The model sections stay PDK-relative and the osdi_preload entries stay `$PDK_ROOT/...`, so the fleet runner resolves both on its own box (klt sim docs,
# "Model library resolution" and "OSDI (Verilog-A) model preload").
#
# $CM5_GRID_NO_STAGE=1 turns options.stage_model_inputs off and suffixes both artifacts
# `.image-models`. That is the provenance cross-check decision record 0011 §7 relies on, kept
# reproducible rather than merely described: the same grid run against the fleet image's own PDK
# tree instead of this host's pinned one, so the two envelopes can be compared value for value.
# Never the default: only a staged run binds the models to sim/pdk.json by hash.
REQUEST="${WORK}/request.json"
SUFFIX=""
if [[ "${CM5_GRID_NO_STAGE:-0}" == "1" ]]; then
  SUFFIX=".image-models"
  echo "${TAG}: CM5_GRID_NO_STAGE=1 -- models resolved on the runner, NOT staged from the pin." >&2
fi
python3 -I - "${REQUEST_SRC}" "${REQUEST}" "${DECK}" "${CM5_GRID_NO_STAGE:-0}" "${PATCH_NAME}" <<'PY'
import json, sys
src, dst, deck, no_stage, candidate = sys.argv[1:]
r = json.load(open(src))
r["netlist"] = deck
if candidate:
    for analysis in [r, *r.get("analysis_steps", [])]:
        for measurement in analysis.get("measurements", []):
            measurement.pop("spec_row", None)
if no_stage == "1":
    r.setdefault("options", {})["stage_model_inputs"] = False
json.dump(r, open(dst, "w"), indent=2)
PY

mkdir -p "${BENCH_DIR}/records" "${BENCH_DIR}/envelopes"
cm5_record_path "${TAG}" "${REPO_DIR}" "${BENCH_DIR}/records" "${SUFFIX}"
ENVELOPE_NAME="${STAMP}-${SHA}${SUFFIX}.json"
ENVELOPE="${BENCH_DIR}/envelopes/${ENVELOPE_NAME}"
cm5_assert_append_only "${TAG}" "${ENVELOPE}"

cm5_grid_submit "${TAG}" "${REQUEST}" "${WORK}/out" "${WORK}/envelope.json" "${WORK}/klt.err"

set +e
python3 -I "${SIM_DIR}/tools/grid_record.py" \
  "${WORK}/envelope.json" "${ENVELOPE}" "${REC}" "${ENVELOPE_NAME}" "${BENCH_DIR}/bench.json" \
  "${DECK}" "${TMPL}" "${REQUEST_SRC}" "${CM5_DUT_FETCHED}" \
  "${CM5_DUT_SOURCE_PATH}" "${NGSPICE_VERSION}" "${CM5_PDK_REVISION}" "${SHA}" "${STAMP}" \
  "${SIM_DIR}/pdk.json" "${SRC_REPO}" "${SRC_COMMIT}" "${CM5_KLT_RC}" "${CM5_BACKEND}" \
  "${WORK}/klt.err" "${BENCH}" "${CM5_DUT_SHA256}" "${CM5_DUT_SUBCKT}" "${REPO_DIR}"
exit $?
