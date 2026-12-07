#!/usr/bin/env bash
# sg13cmos5l-bandgap -- the T1-item-7 (post-layout verification) extraction runner,
# issue #32, Part of #5. Cold start:
#
#   source sim/env.sh && sim/pex-run.sh
#
# One invocation runs ONE `klt pex --extract-only` request over the committed top-cell GDS
# at the klt version sim/pex-bandgap-top/pex.json pins, then writes three append-only
# artifacts:
#
#   <bench>/envelopes/<UTC>-<short sha>.json   the raw `klt pex --format json` envelope.
#   <bench>/extracted/<UTC>-<short sha>.spice  the extracted netlist that envelope's
#                                              `extraction.netlist_sha256` names, committed so
#                                              the device inventory below is auditable offline.
#   <bench>/records/<UTC>-<short sha>.json     the repo's own record: the pins, the layout and
#                                              netlist hashes, the extraction model and
#                                              body-bias blocks quoted from the envelope, and
#                                              the schematic-vs-extracted device inventory.
#
# This is the EXTRACTION OF RECORD, not the delta: it establishes that the committed layout
# extracts, with parasitics, to the same 20 device cards / 27 units the schematic DUT
# instantiates -- `pnpMPA` 3 cards / 10 units included -- which is what makes a delta run a
# comparison of like with like. The per-row deltas are sim/pex-delta-run.sh's, one per
# item-5 bench, and cite this directory's config too.
#
# THE ROUTE (decision record 0025). `klt pex --engine klayout-runset --deck sg13cmos5l`:
# the PDK's own KLayout LVS runset recognises the `pnpMPA` the curated deck declares no
# class for (the 0012 gap), and `--deck` attaches that curated deck's lumped-RC network to
# the runset devices by geometric net correspondence (klayout-tools#6606). `--device-param`
# carries every measured parameter onto the cards; `--pins`/`--rename-declared-pins` give
# the header the order and spelling the PEX-staged schematic DUT is wrapped with, so the
# same `Xdut` line binds on both legs of a delta run. sim/tools/pex_device_inventory.py
# measures the device sets rather than trusting the route.
#
# Nothing here is simulated: every figure is layout-derived (geometry and deck coefficients).
# The five `klt pex` delta runs that ARE simulated are sim/pex-delta-run.sh's.
#
# Exit: 0 the extraction ran and the device inventory MATCHES (a delta run would compare like
# with like); 2 bad usage / malformed bench directory; 3 missing prerequisite; 4 an artifact
# path exists (append-only); 5 the extraction ran but the device inventory does not match, or
# `klt pex` failed (an envelope and a record stating it are written either way); 6 the DUT
# netlist, the layout or the pin is missing.
set -euo pipefail

SIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SIM_DIR}/.." && pwd)"
BENCH="pex-bandgap-top"
BENCH_DIR="${SIM_DIR}/${BENCH}"
TAG="pex-run.sh[${BENCH}]"

if [[ $# -ne 0 ]]; then
  echo "usage: source sim/env.sh && sim/pex-run.sh   (no arguments)" >&2
  exit 2
fi
[[ -f "${BENCH_DIR}/pex.json" ]] \
  || { echo "${TAG}: ${BENCH_DIR}/pex.json is missing." >&2; exit 2; }

# shellcheck source=env.sh
source "${SIM_DIR}/env.sh" || { echo "${TAG}: sim/env.sh refused; see the error above." >&2; exit 3; }
# shellcheck source=runner-lib.sh
source "${SIM_DIR}/runner-lib.sh"

# No ngspice gate: `klt pex --extract-only` runs no simulator (so cm5_gate, which always
# version-checks ngspice, is deliberately not used here).
for tool in uvx python3 sha256sum git; do
  command -v "${tool}" >/dev/null 2>&1 \
    || { echo "${TAG}: ${tool} not on PATH." >&2; exit 3; }
done

cm5_pex_config "${TAG}" "${BENCH_DIR}/pex.json"
for rel in "${PEX_LAYOUT}" "${PEX_DUT_REL}"; do
  [[ -f "${REPO_DIR}/${rel}" ]] \
    || { echo "${TAG}: SOURCE_MISSING ${rel} is not in this tree." >&2; exit 6; }
done
cm5_pinned_source "${TAG}" "${REPO_DIR}"
cm5_pex_args "${TAG}"
cm5_pex_klt "${TAG}"

WORK="${SIM_DIR}/build/${BENCH}"
rm -rf "${WORK}"; mkdir -p "${WORK}"
mkdir -p "${BENCH_DIR}/records" "${BENCH_DIR}/envelopes" "${BENCH_DIR}/extracted"
cm5_record_path "${TAG}" "${REPO_DIR}" "${BENCH_DIR}/records"
ENVELOPE_NAME="${STAMP}-${SHA}.json"
NETLIST_NAME="${STAMP}-${SHA}.spice"
ENVELOPE="${BENCH_DIR}/envelopes/${ENVELOPE_NAME}"
NETLIST="${BENCH_DIR}/extracted/${NETLIST_NAME}"
cm5_assert_append_only "${TAG}" "${ENVELOPE}" "${NETLIST}"

PEX_ARGS+=(
  --extract-only
  -o "${WORK}/extracted.spice"
  --outdir "${WORK}/out"
  --format json
  "${REPO_DIR}/${PEX_LAYOUT}"
)

echo "${TAG}: ${KLT_CMD[*]} pex --extract-only --engine ${PEX_ENGINE} --deck-file ${PEX_DECK_FILE} --deck ${PEX_DECK} --top ${PEX_TOP} --pins $(IFS=,; echo "${PEX_PINS[*]}") (${#PEX_DEVICE_PARAMS[@]} --device-param)" >&2
KLT_RC=0
"${KLT_CMD[@]}" "${PEX_ARGS[@]}" > "${WORK}/envelope.json" 2> "${WORK}/klt.err" || KLT_RC=$?
# `--extract-only` reports `status: not_checked` and exits 4 BY DESIGN (no measurement leg to
# pass or fail). Any other code is a real failure of the run.
if (( KLT_RC != 4 )); then
  echo "${TAG}: klt pex exited ${KLT_RC} (expected 4 for --extract-only); tail of stderr:" >&2
  tail -20 "${WORK}/klt.err" >&2 || true
fi

INV_RC=0
INVENTORY="${WORK}/inventory.json"
if [[ -s "${WORK}/extracted.spice" ]]; then
  cp "${WORK}/extracted.spice" "${NETLIST}"
  # Run from the repo root with repo-relative paths: the inventory report is committed
  # inside the record, so it must not carry this host's absolute paths.
  ( cd "${REPO_DIR}" && python3 -I sim/tools/pex_device_inventory.py \
      --schematic "${PEX_DUT_REL}" \
      --extracted "sim/${BENCH}/extracted/${NETLIST_NAME}" \
      --extracted-top "${PEX_TOP}" \
      --format json -o "${INVENTORY}" > /dev/null ) || INV_RC=$?
  if (( INV_RC > 1 )); then
    echo "${TAG}: pex_device_inventory.py exited ${INV_RC}." >&2
  fi
else
  INV_RC=2
  echo "${TAG}: klt pex wrote no extracted netlist; no device inventory to take." >&2
fi

set +e
python3 -I "${SIM_DIR}/tools/pex_record.py" \
  "${WORK}/envelope.json" "${ENVELOPE}" "${REC}" "${ENVELOPE_NAME}" \
  "${BENCH_DIR}/pex.json" "${INVENTORY}" "${INV_RC}" "${KLT_RC}" \
  "${REPO_DIR}/${PEX_LAYOUT}" "${PEX_LAYOUT}" "${REPO_DIR}/${PEX_DUT_REL}" "${PEX_DUT_REL}" \
  "${NETLIST_NAME}" "${CM5_PDK_REVISION}" "${SHA}" "${STAMP}" "${SIM_DIR}/pdk.json" \
  "${SRC_REPO}" "${SRC_COMMIT}" "${KLT_PIN}" "${BENCH}" "${WORK}/klt.err" \
  "${PEX_ENGINE}" "${PEX_DECK_FILE}" "${PEX_DECK}" "${PEX_PINS[*]}" "${PEX_DEVICE_PARAMS[*]}"
exit $?
