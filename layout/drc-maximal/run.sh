#!/usr/bin/env bash
# Regenerate the five supplemental native DRC envelopes from the repository root.
set -euo pipefail
[[ $# -eq 0 ]] || { echo "Usage: $0" >&2; exit 1; }
cd "$(dirname "$0")/../.."
source sim/env.sh
# env.sh keeps a caller's PDK_ROOT as spelled. klt writes a portable $PDK_ROOT/...
# deck path only when the deck and --pdk-root are absolute, so resolve it once.
PDK_ROOT=$(CDPATH='' cd -- "$PDK_ROOT" && pwd)
export PDK_ROOT

audit=layout/drc-maximal
deck="$PDK_ROOT/$PDK/libs.tech/klayout/tech/drc/rule_decks/sg13cmos5l_maximal.drc"
digest=e793b434ff6a2fc0fd44a3bbad3688ca6019aa89bdb8367632a848d1b6586bf9
printf '%s  %s\n' "$digest" "$deck" | sha256sum --check --status || {
    echo "Maximal DRC runset missing or SHA-256 mismatch: $deck" >&2
    exit 1
}

klayout_binary="${KLT_KLAYOUT_BINARY:-klayout}"
[[ "$(klt --version)" == 'klt 0.10.9' ]] || { echo 'Expected klt 0.10.9' >&2; exit 1; }
[[ "$("$klayout_binary" -b -v)" == 'KLayout 0.30.12' ]] || {
    echo "Expected standalone KLayout 0.30.12 at $klayout_binary" >&2
    exit 1
}

options=(--engine klayout --deck-file "$deck" --expect-deck-hash "sha256:$digest"
         --klayout-binary "$klayout_binary" --pdk "$PDK" --pdk-root "$PDK_ROOT"
         --deck-var run_mode=deep --deck-var threads=1
         --deck-var fillerRules=true --deck-var latchUpRules=true
         --deck-var no_recommended=false --deck-var no_offgrid=true
         --portable-paths --format json)

# A failed tool, wrong control or incomplete set must not overwrite good evidence.
stage=$(mktemp -d "$audit/.run-XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
for cell in control core amp startup top; do
    top="sg13cmos5l_bandgap_${cell}"
    name="sg13cmos5l-bandgap_${cell}"
    stream="layout/$name/$name.gds"
    if [[ "$cell" == control ]]; then
        stream="$audit/short-extension.gds"
        top=short_extension
    fi
    rc=0
    klt drc "$stream" --top "$top" "${options[@]}" > "$stage/report.json" || rc=$?
    status=$(jq -er '.status' "$stage/report.json") || status=missing
    case "$rc:$status" in
        3:violations|4:coverage_unknown) ;;
        *)
            echo "$cell: unexpected klt exit $rc, status $status" >&2
            jq -r '.error.message // empty' "$stage/report.json" >&2
            exit 1
            ;;
    esac
    gzip -nc "$stage/report.json" > "$stage/$cell.json.gz"
done

python3 -I sim/tests/check-drc-maximal.py --reports "$stage"
mv -- "$stage"/*.json.gz "$audit/"
