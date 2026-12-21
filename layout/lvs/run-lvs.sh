#!/usr/bin/env bash
# sg13cmos5l-bandgap -- the T1-item-4 (LVS) report runner, issue #29. From the repo root, on a
# host with the pinned PDK (sim/env.sh resolves it and refuses any other revision):
#
#   layout/lvs/run-lvs.sh          # freshness: `klt lvs --check` on each committed report
#   layout/lvs/run-lvs.sh --run    # regenerate the four reports at the pinned klt
#
# Four `klt lvs` requests, one per committed cell (amp, core, startup, top), each comparing the
# cell's committed GDS with its item-1 schematic netlist under design/sg13cmos5l/netlist/ through
# `"engine": "klayout-runset"`: the PDK's own KLayout LVS runset, the route spec/target-spec.md
# §Signoff names for this block because the curated deck declares no pnpMPA class. The requests
# live in layout/lvs/requests/ with repo-relative paths and are fed to `klt lvs -` from the repo
# root, so every path a report echoes is repo-scoped and `--check` re-hashes it from here; the
# runset is named as the `$PDK_ROOT/...` token, so a report does not move with the PDK mount.
#
# The top's reference is a staged copy of its item-1 netlist, not the file itself (decision
# record 0028, issue #290). The item-1 netlist puts R1's, R2's and RPU's body terminal on `sub!`,
# which nothing ties to `vss`, while the layout draws those bulks on the `vss` substrate, so
# against the bare netlist the two differ on one net. layout/lvs/tools/lvs_derive.py reference
# derives the copy the top request names under sim/build/ (gitignored, never committed): the
# three body terminals on the `vss` port of their own subcircuit, every other byte the item-1
# file's. It is derived again before every check and every run, so `design/` is never edited and
# a netlist change moves the staged file's hash, which the top report records. The three leaves
# name their item-1 netlists directly.
#
# `--run` overwrites layout/lvs/<cell>.json in place: the "latest LVS report", refreshed like the
# drc.json beside each cell rather than appended like sim/ evidence. Nothing is edited to make a
# report match; the request surface and the top's stated tie are the only things between the
# committed netlists and the runset. `--expect-deck-hash` asserts the runset digest `klt signoff`
# pins for this PDK revision, so a deck bump is a loud failure here, not a silent re-score.
#
# Exit: --check: 0 all four fresh; 3 a report drifted; 4 a recorded input is unavailable; 1 usage,
# setup, or a top reference that does not derive. --run: 0 all four `match`; 3 at least one is not
# `match` (every report is still written); 1 usage, setup, a top reference that does not derive,
# or a `klt lvs` run that produced no report.
set -euo pipefail

LVS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${LVS_DIR}/../.." && pwd)"
SIM_DIR="${REPO_DIR}/sim"
TAG="run-lvs.sh[layout/lvs]"
CELLS=(amp core startup top)

# The top's reference: the item-1 netlist as committed, and the copy derived from it that
# requests/top.json names (decision record 0028).
TOP_SOURCE="design/sg13cmos5l/netlist/bandgap_top.spice"
TOP_REFERENCE="sim/build/lvs/bandgap_top.reference.spice"

# The pin manifests/README.md grades `klt signoff` at: 0.10.9, the first PyPI
# release carrying the native-card conversion fix for sg13cmos5l.lvs
# (klayout-tools#9448) and #9456's port-label diagnostics (decision record
# 0029, issue #36). At the 0.10.0 pin this compare could not match however the
# layout was labelled. `uvx --from` runs it without touching the host tool
# install. $CM5_KLT_CMD overrides it for an operator who already has that
# version resolved.
KLT_PIN="0.10.9"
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

# stage_top_reference: derive the top's reference from the item-1 netlist into the path the top
# request names. Both modes call it first: --run compares against the copy, and --check needs it
# on disk because the committed top report records that path and its hash. Exit 1 if the top
# request names another reference -- a request pointed elsewhere would compare something this
# runner never derived -- or if the netlist is not the shape the tie is defined on.
stage_top_reference() {
  local summary="${REPO_DIR}/${TOP_REFERENCE%.spice}.json"
  [[ "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["reference"]["netlist"])' \
        "${REPO_DIR}/layout/lvs/requests/top.json" 2>/dev/null)" == "${TOP_REFERENCE}" ]] \
    || { echo "${TAG}: layout/lvs/requests/top.json does not name ${TOP_REFERENCE} as its reference." >&2; exit 1; }
  mkdir -p "${REPO_DIR}/$(dirname "${TOP_REFERENCE}")"
  python3 -I "${LVS_DIR}/tools/lvs_derive.py" reference \
      --source "${TOP_SOURCE}" --out "${TOP_REFERENCE}" > "${summary}" \
    || { echo "${TAG}: the top reference was not staged; see the error above." >&2; exit 1; }
  python3 -I -c 'import json,sys
d = json.load(open(sys.argv[1]))
print("%s: top: reference staged from %s (%s) -> %s (%s): %s (decision record 0028)" % (
    sys.argv[2], d["source"], d["source_sha256"][:12], d["out"], d["reference_sha256"][:12],
    ", ".join("%s.%s %s -> %s" % (t["circuit"], t["instance"], t["from"], t["to"]) for t in d["ties"])))' \
    "${summary}" "${TAG}" >&2
}

# shellcheck disable=SC2206  # deliberate word split: this is a command line, not one word.
KLT_CMD=(${CM5_KLT_CMD:-uvx --from "klayout-tools==${KLT_PIN}" klt})
cd "${REPO_DIR}"
# After the cd: the tool is given, and echoes, the repo-relative paths.
stage_top_reference

WORST=0
note() { # keep the worst exit: 0 fresh/match, 3 drifted or not match, 4 input unavailable, 1 no report
  if (( $1 > WORST )); then WORST="$1"; fi
}

for cell in "${CELLS[@]}"; do
  report="layout/lvs/${cell}.json"
  request="layout/lvs/requests/${cell}.json"
  [[ -f "${request}" ]] || { echo "${TAG}: ${request} is missing." >&2; exit 1; }
  if [[ "${MODE}" == "check" ]]; then
    [[ -f "${report}" ]] || { echo "${TAG}: ${report} is missing; run with --run first." >&2; exit 1; }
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
