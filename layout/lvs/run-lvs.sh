#!/usr/bin/env bash
# sg13cmos5l-bandgap -- the T1-item-4 (LVS) report runner, issue #29. From the repo root, on a
# host with the pinned PDK (sim/env.sh resolves it and refuses any other revision):
#
#   layout/lvs/run-lvs.sh          # freshness: `klt lvs --check` on each committed report
#   layout/lvs/run-lvs.sh --run    # regenerate the reports at the pinned klt
#
# Four `klt lvs` requests, one per committed cell (amp, core, startup, top), each comparing the
# cell's committed GDS with its item-1 schematic netlist under design/sg13cmos5l/netlist/ through
# `"engine": "klayout-runset"`: the PDK's own KLayout LVS runset, the route spec/target-spec.md
# §Signoff names for this block because the curated deck declares no pnpMPA class. The requests
# live in layout/lvs/requests/ with repo-relative paths and are fed to `klt lvs -` from the repo
# root, so every path a report echoes is repo-scoped and `--check` re-hashes it from here; the
# runset is named as the `$PDK_ROOT/...` token, so a report does not move with the PDK mount.
#
# A fifth report, `top-native.json`, is the uncited native-card diagnostic of layout/lvs/README.md
# (issue #291): the same stream and runset as `top.json`, with the top netlist in the runset's own
# card dialect. `layout/lvs/native-reference.py` writes that reference from the committed netlist
# and `--run` regenerates it first; `--check` refuses it as drifted when it is no longer the
# transliteration of the netlist. Nothing in it is cited by the manifest.
#
# `--run` overwrites the reports in place: the "latest LVS report", refreshed like the drc.json
# beside each cell rather than appended like sim/ evidence. Nothing is edited to make a report
# match; the request surface is the only thing between the committed netlist and the runset.
# `--expect-deck-hash` asserts the runset digest `klt signoff` pins for this PDK revision, so a
# deck bump is a loud failure here, not a silent re-score.
#
# Exit: --check: 0 all fresh; 3 a report drifted, or the native reference is not the netlist's
# transliteration; 4 a recorded input is unavailable; 1 usage or setup. --run: 0 all `match`;
# 3 at least one is not `match` (every report is still written); 1 usage, setup, or a `klt lvs`
# run that produced no report.
set -euo pipefail

LVS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${LVS_DIR}/../.." && pwd)"
SIM_DIR="${REPO_DIR}/sim"
TAG="run-lvs.sh[layout/lvs]"
CELLS=(amp core startup top)
NATIVE_CELL="top-native"
NATIVE_REQUEST="layout/lvs/requests/${NATIVE_CELL}.json"
NATIVE_REFERENCE="layout/lvs/reference/bandgap_top.native.spice"
NATIVE_NETLIST="design/sg13cmos5l/netlist/bandgap_top.spice"

# The pin manifests/README.md grades `klt signoff` at and sim/pex-bandgap-top/pex.json's
# `klt_pin`; `uvx --from` runs it without touching the host tool install. $CM5_KLT_CMD overrides
# it for an operator who already has that version resolved.
KLT_PIN="0.10.0"
# sha256 of ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs at the revision sim/pdk.json
# pins -- the entry `klt signoff --describe-grader` lists under `pinned_runsets` (dev@f7bca32).
RUNSET_HASH="sha256:0d91cb6e4c4aba974ffb07175614c183faab1cb8c6b7fab483e38d3cfcb5df5c"
RUNSET_REL="ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs"

MODE="check"
case "${1:-}" in
  ""|--check) MODE="check" ;;
  --run) MODE="run" ;;
  *) echo "usage: layout/lvs/run-lvs.sh [--run|--check]   (no other arguments)" >&2; exit 1 ;;
esac
[[ $# -le 1 ]] || { echo "usage: layout/lvs/run-lvs.sh [--run|--check]   (no other arguments)" >&2; exit 1; }

# shellcheck source=../sim/env.sh
source "${SIM_DIR}/env.sh" || { echo "${TAG}: sim/env.sh refused; see the error above." >&2; exit 1; }
for tool in uvx python3; do
  command -v "${tool}" >/dev/null 2>&1 || { echo "${TAG}: ${tool} not on PATH." >&2; exit 1; }
done
[[ -f "${PDK_ROOT}/${RUNSET_REL}" ]] \
  || { echo "${TAG}: ${PDK_ROOT}/${RUNSET_REL} is not in this PDK install (sim/pdk.json pin)." >&2; exit 1; }

# shellcheck disable=SC2206  # deliberate word split: this is a command line, not one word.
KLT_CMD=(${CM5_KLT_CMD:-uvx --from "klayout-tools==${KLT_PIN}" klt})
cd "${REPO_DIR}"

WORST=0
note() { # keep the worst exit: 0 fresh/match, 3 drifted or not match, 4 input unavailable, 1 no report
  if (( $1 > WORST )); then WORST="$1"; fi
}

# The native-card diagnostic's reference is derived, never edited: it is whatever
# native-reference.py writes for the committed netlist, and a committed copy that differs from
# that is drift.
native_reference_is_current() {
  python3 -I "${LVS_DIR}/native-reference.py" --netlist "${NATIVE_NETLIST}" | cmp -s - "${NATIVE_REFERENCE}"
}

for cell in "${CELLS[@]}" "${NATIVE_CELL}"; do
  report="layout/lvs/${cell}.json"
  request="layout/lvs/requests/${cell}.json"
  [[ -f "${request}" ]] || { echo "${TAG}: ${request} is missing." >&2; exit 1; }
  if [[ "${MODE}" == "check" ]]; then
    [[ -f "${report}" ]] || { echo "${TAG}: ${report} is missing; run with --run first." >&2; exit 1; }
    if [[ "${cell}" == "${NATIVE_CELL}" ]] && ! native_reference_is_current; then
      echo "${TAG}: ${cell}: DRIFTED (${NATIVE_REFERENCE} is not ${NATIVE_NETLIST} in the native dialect); re-run with --run." >&2
      note 3
      continue
    fi
    rc=0
    "${KLT_CMD[@]}" lvs --check "${report}" --format json > /dev/null 2> "${TMPDIR:-/tmp}/lvs-check-${cell}.err" || rc=$?
    case "${rc}" in
      0) echo "${TAG}: ${cell}: fresh (${report})" >&2 ;;
      3) echo "${TAG}: ${cell}: DRIFTED (${report}); re-run with --run." >&2 ;;
      4) echo "${TAG}: ${cell}: a recorded input is unavailable (${report})." >&2 ;;
      *) echo "${TAG}: ${cell}: klt lvs --check exited ${rc}; tail of stderr:" >&2; tail -20 "${TMPDIR:-/tmp}/lvs-check-${cell}.err" >&2 || true ;;
    esac
    note "${rc}"
    continue
  fi
  # --run: the request names the runset as the $PDK_ROOT token; klt takes it literally only as
  # an echo, so expand it for the invocation.
  if [[ "${cell}" == "${NATIVE_CELL}" ]]; then
    mkdir -p "$(dirname "${NATIVE_REFERENCE}")"
    python3 -I "${LVS_DIR}/native-reference.py" --netlist "${NATIVE_NETLIST}" -o "${NATIVE_REFERENCE}"
  fi
  rc=0
  sed "s|\\\${PDK_ROOT}|${PDK_ROOT}|g" "${request}" \
    | "${KLT_CMD[@]}" lvs - --expect-deck-hash "${RUNSET_HASH}" --format json -o "${report}" \
        > /dev/null 2> "${TMPDIR:-/tmp}/lvs-run-${cell}.err" || rc=$?
  status="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "${report}" 2>/dev/null || true)"
  if [[ -z "${status}" ]]; then
    echo "${TAG}: ${cell}: klt lvs exited ${rc} and wrote no report; tail of stderr:" >&2
    tail -20 "${TMPDIR:-/tmp}/lvs-run-${cell}.err" >&2 || true
    exit 1
  fi
  echo "${TAG}: ${cell}: status=${status} (klt lvs exit ${rc}) -> ${report}" >&2
  case "${rc}:${status}" in
    0:match) note 0 ;;
    3:mismatch|4:inconclusive) note 3 ;;
    *) echo "${TAG}: ${cell}: unexpected klt lvs exit ${rc} for status ${status}." >&2; exit 1 ;;
  esac
done
exit "${WORST}"
