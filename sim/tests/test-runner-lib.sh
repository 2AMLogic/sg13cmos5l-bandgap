#!/usr/bin/env bash
# Stub-tool test for sim/runner-lib.sh, sim/tools/cm5_record.py, sim/tools/pex_record.py,
# sim/tools/pex_derive.py and sim/tools/pex_delta_record.py.
# Needs only bash and python3: no PDK, no ngspice, no klt. Run: bash sim/tests/test-runner-lib.sh
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
fails=0
check() { if [[ "$2" == "$3" ]]; then echo "PASS $1"; else echo "FAIL $1: got '$2', want '$3'"; fails=$((fails+1)); fi; }

mkdir -p "${tmp}/bin"
stub() { printf '#!/bin/sh\necho "%s"\n' "$2" > "${tmp}/bin/$1"; chmod +x "${tmp}/bin/$1"; }
gate() { PATH="${tmp}/bin:${PATH}" bash -c "source '${root}/sim/runner-lib.sh'; cm5_gate t ngspice; echo \$NGSPICE_VERSION" 2>&1; }

stub ngspice "** ngspice-42 : x"
check "gate refuses ngspice 42" "$(gate | head -1 | cut -c1-40)" "t: ngspice-42 cannot load the OSDI v0.4 "
stub ngspice "** ngspice-46.1 : x"
check "gate accepts ngspice 46.1" "$(gate)" "ngspice-46.1"
check "gate names a missing tool" "$(PATH="${tmp}/bin" "$(command -v bash)" -c "source '${root}/sim/runner-lib.sh'; cm5_gate t nosuchtool" 2>&1)" "t: nosuchtool not on PATH."

mkdir -p "${tmp}/rec"
git init -q "${tmp}/repo" && git -C "${tmp}/repo" -c user.email=a@b -c user.name=t commit -q --allow-empty -m x
rp() { bash -c "source '${root}/sim/runner-lib.sh'; cm5_record_path t '${tmp}/repo' '${tmp}/rec'; echo \"\$REC\"; : > \"\$REC\""; }
rec="$(rp)"; check "record path created" "$([[ -f "${rec}" ]] && echo yes)" yes
rm -f "${tmp}"/rec/*
out="$(bash -c "source '${root}/sim/runner-lib.sh'; date() { echo FIXED; }; git() { command git \"\$@\"; }; : > '${tmp}/rec/FIXED-'\"\$(git -C '${tmp}/repo' rev-parse --short HEAD)\".json; cm5_record_path t '${tmp}/repo' '${tmp}/rec'" 2>&1)"; rc=$?
check "existing record refused (exit 4)" "${rc}:${out##*; }" "4:records are append-only."

# ---- cm5_record_path suffix + cm5_assert_append_only (issue #203) ----------------------
# A runner that suffixes its artifact names (`.${CAMPAIGN}`, `.image-models`) passes the suffix
# in, so the existence check is on the file it will actually write; the legacy single-corner
# runners' 3-argument call still yields the unsuffixed name. The artifacts named beside the
# record (envelope, extracted netlist) go through cm5_assert_append_only in one call.
mkdir -p "${tmp}/rec2"; sha="$(git -C "${tmp}/repo" rev-parse --short HEAD)"
rps() { bash -c "source '${root}/sim/runner-lib.sh'; date() { echo FIXED; }; cm5_record_path t '${tmp}/repo' '${tmp}/rec2' $1; echo \"\$REC\"" 2>&1; }
check "record path, 3 arguments, keeps the unsuffixed name" "$(rps "")" "${tmp}/rec2/FIXED-${sha}.json"
check "record path with a suffix puts it before .json" "$(rps .line)" "${tmp}/rec2/FIXED-${sha}.line.json"
# Only the SUFFIXED name exists: the guard must refuse on it, not on the unsuffixed one.
: > "${tmp}/rec2/FIXED-${sha}.line.json"
out="$(rps .line)"; rc=$?
check "existing suffixed record refused (exit 4)" "${rc}:${out##*; }" "4:records are append-only."
out="$(bash -c "source '${root}/sim/runner-lib.sh'; cm5_assert_append_only t '${tmp}/rec2/absent.json'" 2>&1)"; rc=$?
check "assert_append_only passes when no path exists" "${rc}:${out}" "0:"
out="$(bash -c "source '${root}/sim/runner-lib.sh'; cm5_assert_append_only t '${tmp}/rec2/absent.json' '${tmp}/rec2/FIXED-${sha}.line.json'" 2>&1)"; rc=$?
check "assert_append_only refuses an existing path and names it (exit 4)" "${rc}:${out}" \
  "4:t: ${tmp}/rec2/FIXED-${sha}.line.json exists; artifacts are append-only."

# ---- cm5_bench_osdi_gate: bench.json's osdi list, then the gate (issue #203) -------------
mkdir -p "${tmp}/osdi" "${tmp}/bench"
: > "${tmp}/osdi/psp103.osdi"
printf '{"osdi": ["psp103"]}\n' > "${tmp}/bench/ok.json"
printf '{"osdi": ["psp103", "nosuch"]}\n' > "${tmp}/bench/unbuilt.json"
printf '{"bench": "x"}\n' > "${tmp}/bench/no-osdi.json"
printf 'not json\n' > "${tmp}/bench/not-json.json"
printf '{"osdi": "psp103"}\n' > "${tmp}/bench/osdi-string.json"
osdi_gate() { CM5_OSDI_DIR="${tmp}/osdi" bash -c "source '${root}/sim/runner-lib.sh'; cm5_bench_osdi_gate t '$1'" 2>&1; }
out="$(osdi_gate "${tmp}/bench/ok.json")"; rc=$?
check "bench_osdi_gate passes when every osdi object is built" "${rc}:${out}" "0:"
out="$(osdi_gate "${tmp}/bench/unbuilt.json")"; rc=$?
check "bench_osdi_gate gates each object (exit 3, cm5_osdi_gate's own message)" "${rc}:${out}" \
  "3:t: ${tmp}/osdi/nosuch.osdi missing; build it first (sim/README.md 'OSDI build')."
for bad in no-osdi not-json osdi-string; do
  out="$(osdi_gate "${tmp}/bench/${bad}.json")"; rc=$?
  check "bench_osdi_gate refuses ${bad}.json (exit 2)" "${rc}:${out##*$'\n'}" \
    "2:t: ${tmp}/bench/${bad}.json has no readable 'osdi' list."
done

# ---- cm5_pinned_source: the lock entry that owns the DUT netlist (decision record 0027) ------
# A record's source_commit has to be the commit at which source_path reads source_file_sha256.
# The DUT netlist moved from the 0006 entry to a `migrate` entry of its own at another commit,
# so the owner is the entry that lists the file by its exact name -- not the first `pin` entry,
# which still sits at the old commit and no longer carries the file.
A40=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; B40=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
C40=cccccccccccccccccccccccccccccccccccccccc; DUT=design/sg13cmos5l/netlist/bandgap_top.spice
mkdir -p "${tmp}/lock"
pinned() { # pinned <lock-dir>: SRC_REPO and SRC_COMMIT cm5_pinned_source sets for that tree
  bash -c "source '${root}/sim/runner-lib.sh'; cm5_pinned_source t '$1'; echo \" \$SRC_REPO \$SRC_COMMIT\"" 2>&1
}
local_commit=81b5556f4c6d85afc62bcbc28d8af7aa7038590e
check "pinned_source: the real lock names the entry that owns the DUT netlist" "$(pinned "${root}")" \
  " 2AMLogic/sg13cmos5l-bandgap ${local_commit}"
# The local composite has no single upstream blob. Verify the pin against the
# committed bytes when history is present and against the lock in shallow clones.
check "pinned_source: the locked digest matches the working DUT" \
  "$(sha256sum "${root}/${DUT}" | cut -d' ' -f1)" \
  "$(python3 -I -c 'import json, sys
owner, = [s for s in json.load(open(sys.argv[1]))["sources"] if sys.argv[2] in s.get("paths", [])]
print(owner["source_file_sha256"])' "${root}/reuse.lock.json" "${DUT}")"
if [[ "$(git -C "${root}" rev-parse --is-shallow-repository)" == false ]]; then
  check "pinned_source: the selected commit reproduces the complete DUT" \
    "$(git -C "${root}" show "${local_commit}:${DUT}" | sha256sum | cut -d' ' -f1)" \
    "$(sha256sum "${root}/${DUT}" | cut -d' ' -f1)"
fi
mkdir -p "${tmp}/lock/$(dirname "${DUT}")"
cp "${root}/reuse.lock.json" "${tmp}/lock/"
cp "${root}/${DUT}" "${tmp}/lock/${DUT}"
echo '* changed' >> "${tmp}/lock/${DUT}"
out="$(pinned "${tmp}/lock")"; rc=$?
check "pinned_source: rejects a modified DUT before submission" "${rc}:${out%%$'\n'*}" \
  "6:${DUT} does not match the pinned source_file_sha256"
check "exactly one migration owns the DUT" \
  "$(python3 -I -c '
import json, sys
sources = json.load(open(sys.argv[1]))["sources"]
print([s["mode"] for s in sources if sys.argv[2] in s.get("paths", [])])' \
    "${root}/reuse.lock.json" "${DUT}")" "['migrate']"
check "every migration names its decision document in the record field" \
  "$(python3 -I -c '
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
for entry in json.loads((root / "reuse.lock.json").read_text())["sources"]:
    if entry["mode"] == "migrate" and not (root / entry.get("record", "")).is_file():
        print(entry["paths"][0])' "${root}")" ""
lock() { printf '{ "sources": [%s] }' "$1" > "${tmp}/lock/reuse.lock.json"; }
pin_a="{\"repo\": \"r/p\", \"commit\": \"${A40}\", \"mode\": \"pin\", \"paths\": [\"spec/x.md\"]}"
lock "${pin_a}, {\"repo\": \"r/p\", \"commit\": \"${B40}\", \"mode\": \"migrate\", \"paths\": [\"${DUT}\"]}"
check "pinned_source: a later migrate entry that lists the DUT wins over the first pin entry" "$(pinned "${tmp}/lock")" " r/p ${B40}"
lock "{\"repo\": \"r/p\", \"commit\": \"${C40}\", \"mode\": \"pin\", \"block\": \"osdi_build\", \"paths\": [\"${DUT}\"]}, ${pin_a}, {\"repo\": \"r/p\", \"commit\": \"${B40}\", \"mode\": \"migrate\", \"paths\": [\"${DUT}\"]}"
check "pinned_source: a blocked pin entry that lists the DUT does not own it" "$(pinned "${tmp}/lock")" " r/p ${B40}"
lock "${pin_a}, {\"repo\": \"r/p\", \"commit\": \"${B40}\", \"mode\": \"migrate\", \"paths\": [\"design/sg13cmos5l/netlist/\", \"${DUT} (netlists only)\", \"design/sg13cmos5l/netlist/bandgap_amp.spice\"]}"
check "pinned_source: a directory and a qualified path are not the file; falls back to the first pin" "$(pinned "${tmp}/lock")" " r/p ${A40}"
lock "${pin_a}"
check "pinned_source: no entry naming the DUT reads the first non-block pin, as before" "$(pinned "${tmp}/lock")" " r/p ${A40}"
lock "{\"repo\": \"r/p\", \"commit\": \"bbbbbbb\", \"mode\": \"migrate\", \"paths\": [\"${DUT}\"]}"
out="$(pinned "${tmp}/lock")"; rc=$?
check "pinned_source: refuses a commit that is not 40 hex (exit 6)" "${rc}:${out##*$'\n'}" "6:t: cannot read the pinned source from reuse.lock.json."
check "  ... naming the offending commit" "$(printf '%s' "${out}" | grep -c 'not a 40-hex sha')" 1
lock "{\"repo\": \"r/p\", \"commit\": \"${B40}\", \"mode\": \"migrate\", \"paths\": [\"design/x.spice\"]}"
out="$(pinned "${tmp}/lock")"; rc=$?
check "pinned_source: no owner and no pin is refused (exit 6)" "${rc}:${out##*$'\n'}" "6:t: cannot read the pinned source from reuse.lock.json."

# ---- cm5_render_deck: deck template -> deck, for the grid and MC runners alike (issue #203)
# The @@EXTRA@@ in the work path must survive even when the template also uses that key.
deck_work="${tmp}/deck/work@@EXTRA@@pin/build/closed-loop-x"
mkdir -p "${deck_work}"
printf '* a comment that also says @@VDD@@\nVvdd vdd 0 dc @@VDD@@\n.include "@@WORK@@/top.spice"\n@@EXTRA@@\n' > "${tmp}/deck/vref.cir.tmpl"
printf '{"deck_substitutions": {"VDD": "3.3"}}\n' > "${tmp}/deck/bench.json"
printf '.param a = 1\n' > "${tmp}/deck/extra.inc"
: > "${tmp}/deck/empty.inc"
render() { rm -f "${tmp}/deck/out.cir"; bash -c "source '${root}/sim/runner-lib.sh'; cm5_render_deck t '${tmp}/deck/vref.cir.tmpl' '${tmp}/deck/bench.json' '${deck_work}' '${tmp}/deck/out.cir' $1" 2>&1; }
out="$(render "EXTRA=${tmp}/deck/extra.inc")"; rc=$?
want="$(printf "* sg13cmos5l closed-loop-x deck -- generated by sim/runner-lib.sh cm5_render_deck from vref.cir.tmpl; do not edit.\n* klt sim .include's this file, so this deck carries no SPICE title line.\nVvdd vdd 0 dc 3.3\n.include \"%s/top.spice\"\n.param a = 1\n" "${deck_work}")"
check "render_deck substitutes deck_substitutions, WORK and the extra file, strips comments, names the template" \
  "${rc}:$(cat "${tmp}/deck/out.cir" 2>/dev/null)" "0:${want}"
render "EXTRA=${tmp}/deck/empty.inc" >/dev/null
check "render_deck: an empty extra file (the stat_scale 1 block) leaves no blank card line" "$(wc -l < "${tmp}/deck/out.cir" 2>/dev/null)" 4
out="$(render "")"; rc=$?
check "render_deck refuses an unsubstituted placeholder (exit 2)" "${rc}:${out##*$'\n'}" \
  "2:t: ${tmp}/deck/vref.cir.tmpl is not a renderable deck template; see the error above."
check "  ... naming the leftover token" "$(printf '%s' "${out}" | grep -c 'unsubstituted placeholder: @@EXTRA@@')" 1
check "  ... and writes no deck" "$([[ -e "${tmp}/deck/out.cir" ]] && echo yes || echo no)" no
out="$(render "EXTRA=${tmp}/deck/absent.inc")"; rc=$?
check "render_deck refuses a missing substitution file (exit 2)" "${rc}:${out}" \
  "2:t: EXTRA substitution file ${tmp}/deck/absent.inc is missing."
printf '@@unfinished\n' >> "${tmp}/deck/vref.cir.tmpl"
out="$(render "EXTRA=${tmp}/deck/extra.inc")"; rc=$?
check "render_deck refuses an unmatched @@ in the template" "${rc}:${out%%$'\n'*}" \
  "2:deck template still has an unsubstituted placeholder: @@"

# ---- closed-loop-vref-pvt/run.sh: the local probe renders its deck through cm5_render_deck (issue #258)
# The probe rendered the shared fixture with an inline `sed ... | grep -v '^\*'`, where an `&` in the
# scratch path is sed's "the whole match": under `work&pin` it exited 0 with an include naming
# `work@@WORK@@pin/...`, a file that does not exist. Run the real probe in scratch git trees
# with ordinary paths and paths containing &, @@ or brackets. Only sim/env.sh, ngspice and klt
# are stubbed. Each copy writes its own record.
cat > "${tmp}/bin/klt" <<'SH'
#!/bin/sh
case "$1" in
  --version) echo klt-stub ;;
  sim) echo '{"status": "pass", "corners": [{"status": "pass", "measurements": [' \
            '{"name": "vref_v", "value": 1.19696}, {"name": "vref_prev_v", "value": 1.19696},' \
            '{"name": "fb_v", "value": 0.7}, {"name": "sns1_v", "value": 0.7},' \
            '{"name": "sns2_v", "value": 0.7}, {"name": "vref_settle_v", "value": 1e-9}]}]}' ;;
  *) echo "klt stub: unexpected arguments: $*" >&2; exit 9 ;;
esac
SH
chmod +x "${tmp}/bin/klt"
probe_tree() {
  local t="$1" f
  mkdir -p "${t}/sim/closed-loop-vref-pvt/records" "${t}/sim/tools" "${t}/osdi" "${t}/design/sg13cmos5l/netlist"
  for f in sim/closed-loop-vref-pvt/run.sh sim/closed-loop-vref-pvt/bench.json sim/closed-loop-vref-pvt/vref.cir.tmpl \
           sim/closed-loop-vref-pvt/request-45pt.json sim/runner-lib.sh sim/tools/cm5_record.py sim/pdk.json \
           reuse.lock.json design/sg13cmos5l/netlist/bandgap_top.spice; do
    cp "${root}/${f}" "${t}/${f}"
  done
  printf 'export CM5_PDK_REVISION=rev\nexport CM5_OSDI_DIR="%s/osdi"\n' "${t}" > "${t}/sim/env.sh"
  : > "${t}/osdi/psp103.osdi"; : > "${t}/osdi/r3_cmc.osdi"
  git init -q "${t}" && git -C "${t}" -c user.email=a@b -c user.name=t commit -q --allow-empty -m x
  PATH="${tmp}/bin:${PATH}" bash "${t}/sim/closed-loop-vref-pvt/run.sh" 2>&1
}
rec_field() {  # rec_field <tree> <key>...: those fields of the copy's one record, one per line
  python3 -I -c '
import json, sys
from pathlib import Path
records = Path(sys.argv[1]) / "sim/closed-loop-vref-pvt/records"
(rec,) = records.glob("*.json")
r = json.load(open(rec))
for k in sys.argv[2:]:
    print(r[k] if isinstance(r[k], str) else json.dumps(r[k], sort_keys=True))' "$@"
}
file_sha256() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
grid_render() {  # what the grid's own cm5_render_deck call writes for <tree>'s scratch dir
  bash -c "source '${root}/sim/runner-lib.sh'; cm5_render_deck t '${root}/sim/closed-loop-vref-pvt/vref.cir.tmpl' '${root}/sim/closed-loop-vref-pvt/bench.json' '$1/sim/build/closed-loop-vref-pvt' '$1/grid-deck.cir'" 2>/dev/null
}
records_before="$(find "${root}/sim/closed-loop-vref-pvt/records" -type f | wc -l)"
check "run.sh renders its deck through cm5_render_deck, with no inline @@WORK@@ substitution" \
  "$(grep -c '^cm5_render_deck ' "${root}/sim/closed-loop-vref-pvt/run.sh"):$(grep -c '@@WORK@@' "${root}/sim/closed-loop-vref-pvt/run.sh")" "1:0"
for name in work 'work&pin' 'work@@pin' 'probe[1]'; do
  t="${tmp}/${name}"; deck="${t}/sim/build/closed-loop-vref-pvt/deck.cir"
  out="$(probe_tree "${t}")"; rc=$?
  check "probe under '${name}': exits 0 with a settled vref_v" "${rc}:${out##*$'\n'}" \
    "0:  vref_v = 1.19696 V (simulated, typ/27C/3.30V, closed loop)"
  check "  ... the deck carries the seven fixture cards, the include path intact" \
    "$(grep -v '^\*' "${deck}" 2>&1 | grep -v '^$')" \
    "$(printf '%s\n' '.options rshunt=1e9 gmin=1e-9' 'Vvdd vdd 0 dc 3.3' 'Vvss vss 0 dc 0' '.global sub!' 'Vsub sub! vss dc 0' \
        ".include \"${t}/sim/build/closed-loop-vref-pvt/bandgap_top.spice\"" 'Xdut vdd vref vss sg13cmos5l_bandgap_top')"
  check "  ... the quoted include resolves to the staged DUT the record hashes" \
    "$(file_sha256 "$(sed -n 's/^\.include "\(.*\)"$/\1/p' "${deck}")")" "$(rec_field "${t}" staged_dut_sha256)"
  check "  ... the record is ok and hashes the deck and template that actually ran" \
    "$(rec_field "${t}" status deck_sha256 template_sha256)" \
    "$(printf 'ok\n%s\n%s\n' "$(file_sha256 "${deck}")" "$(file_sha256 "${t}/sim/closed-loop-vref-pvt/vref.cir.tmpl")")"
  check "  ... and keeps the corner and the settle criterion" "$(rec_field "${t}" corner settle_criterion)" \
    "$(printf '{"process": "typ", "temperature_c": 27, "vdd_v": 3.3}\nabs(vref at 2.0 ms - vref at 1.5 ms) < 1 mV; vref_v read at 2.0 ms of a 2 ms transient\n')"
  check "  ... the one-corner request points at that deck" "$(python3 -I -c '
import json, os, sys
work = os.path.join(sys.argv[1], "sim", "build", "closed-loop-vref-pvt")
r = json.load(open(os.path.join(work, "request.json")))
print(r["netlist"] == os.path.join(work, "deck.cir"), [p["name"] for p in r["corners"]["process"]],
      r["corners"]["supply_v"], r["corners"]["temperature_c"], r["options"]["timeout_s"], "batch" in r)' "${t}")" \
    "True ['typ'] {'Vvdd': [3.3]} [27] 300 False"
  grid_render "${t}"
  check "  ... byte-identical to the grid's cm5_render_deck render of the same fixture" \
    "$(cmp -s "${deck}" "${t}/grid-deck.cir" && echo same)" same
done
check "the offline probe runs leave the committed records untouched" \
  "$(find "${root}/sim/closed-loop-vref-pvt/records" -type f | wc -l)" "${records_before}"

# ---- cm5_stage_dut: the .SUBCKT-wrapped staged DUT (issue #80, decision record 0013) ----
# The DUT the benches .include is derived at staging time, never committed and never edited
# in design/: the attested source's commented-out top block becomes a live
# `.subckt sg13cmos5l_bandgap_top vdd vref vss` (the EXTRACTED netlist's cell name and pin
# order, so `klt pex` fires neither flat_dut_mismatch nor pin_order_mismatch) and the final
# `.end` card is dropped. Run against the real committed netlist -- needs no PDK or klt.
dut="${root}/design/sg13cmos5l/netlist/bandgap_top.spice"
mkdir -p "${tmp}/work"
out="$(bash -c "source '${root}/sim/runner-lib.sh'
cm5_stage_dut t '${root}' '${tmp}/work'
echo \"\${CM5_DUT_SUBCKT} \${CM5_DUT_SHA256}\"" 2>&1)"
staged="${tmp}/work/bandgap_top.spice"
check "stage_dut reports the wrapper cell and the staged hash" "${out}" \
  "sg13cmos5l_bandgap_top $(sha256sum "${staged}" 2>/dev/null | cut -d' ' -f1)"
check "staged top block is the extracted .subckt header, in the extracted pin order" \
  "$(grep -c '^\.subckt sg13cmos5l_bandgap_top vdd vref vss$' "${staged}")" 1
check "staged top block is closed by a named .ends" \
  "$(grep -c '^\.ends sg13cmos5l_bandgap_top$' "${staged}")" 1
check "staged DUT leaves no commented-out top block behind" \
  "$(grep -c '^\*\*\.\(subckt\|ends\)' "${staged}")" 0
check "staged DUT still carries the three leaf subckts" \
  "$(grep -c '^\.subckt bandgap_\(core\|amp\|startup\) ' "${staged}")" 3
check "staged DUT has no .end card (the including deck's is the only one)" \
  "$(grep -c -x '\.end' "${staged}")" 0
check "staged DUT is the source plus exactly those two rewritten lines" \
  "$(diff <(grep -v -x '\.end' "${dut}") "${staged}" | grep -c '^[<>]')" 4
check "fetched copy is byte-identical to the attested source" \
  "$(cmp -s "${dut}" "${tmp}/work/bandgap_top.fetched.spice" && echo same)" same

# A research grid applies its amplifier delta to the staged copy only.
source "${root}/sim/runner-lib.sh"
mkdir -p "${tmp}/candidate"
cm5_stage_dut t "${root}" "${tmp}/candidate" "${root}/sim/closed-loop-psrr-cand/amplifier.patch"
check "candidate stages the mirror load and independent tail bias" \
  "$(grep -cE '^(XMN2 d2 d1|XMTAIL tail nb|XMPB nb nb|XRB nb vss) ' "${CM5_DUT}")" 4
check "candidate record hash covers the patched deck" "${CM5_DUT_SHA256}" \
  "$(sha256sum "${CM5_DUT}" | cut -d' ' -f1)"
check "candidate retains the pristine source for provenance" \
  "$(cmp -s "${dut}" "${CM5_DUT_FETCHED}" && echo same)" same

# Refusal: an unexpected top block is exit 6 with a named reason, never a silent flat stage.
# A changed pin order is the case that matters most -- it is what pin_order_mismatch is.
stage_refusal() {
  local expr="$2" dir="${tmp}/bad-${1}" out rc
  mkdir -p "${dir}/design/sg13cmos5l/netlist" "${dir}/work"
  sed -e "${expr}" "${dut}" > "${dir}/design/sg13cmos5l/netlist/bandgap_top.spice"
  # Captured, not piped: a `| head -1` would SIGPIPE the refusal and report 141, not 6.
  out="$(bash -c "source '${root}/sim/runner-lib.sh'; cm5_stage_dut t '${dir}' '${dir}/work'" 2>&1)"
  rc=$?
  printf '%s' "${out%%:*}"
  return "${rc}"
}
for bad in \
  'pin-order:s|^\*\*\.subckt bandgap_top vdd vss vref$|**.subckt bandgap_top vdd vref vss|' \
  'no-footer:/^\*\*\.ends$/d' \
  'duplicate:s|^\*\*\.subckt bandgap_top vdd vss vref$|&\n&|'
do
  reason="$(stage_refusal "${bad%%:*}" "${bad#*:}")"; rc=$?
  check "stage_dut refuses a ${bad%%:*} top block (exit 6, named)" \
    "${rc}:${reason}" "6:TOP_BLOCK_UNEXPECTED"
done

py="$(python3 -I - "${root}/sim/tools" "${tmp}/rec/new.json" <<'PY'
import sys, json
sys.path.insert(0, sys.argv[1])
from cm5_record import collect, write_record
env = {"a": [{"name": "x", "value": 1.5}, {"y": 2}], "z": {"w": "no"}}
print(sorted(collect(env, ("x", "y", "w")).items()))
write_record(sys.argv[2], {"k": 1})
try:
    write_record(sys.argv[2], {"k": 2})
except FileExistsError:
    print("exclusive")
PY
)"
check "collect + exclusive write" "${py}" "[('x', 1.5), ('y', 2)]
exclusive"

# ---- cm5_record.staged_models_match: what binds the models that RAN to the pin -----------
# Both the grid record's hashes_match and each MC fleet job's staged_models_hashes_match come
# from here. Order and the other per-file fields are irrelevant; nothing staged or nothing
# reported is None (unbound), never a mismatch and never a match.
py="$(python3 -I - "${root}/sim/tools" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
from cm5_record import staged_models_match
staged = [{"name": "a.lib", "kind": "lib", "sha256": "1"}, {"name": "b.lib", "kind": "lib", "sha256": "2"}]
print(staged_models_match(staged, [{"name": "b.lib", "sha256": "2", "kind": "lib"},
                                    {"name": "a.lib", "sha256": "1", "kind": "lib"}]))
print(staged_models_match(staged, [{"name": "a.lib", "sha256": "1"}, {"name": "b.lib", "sha256": "3"}]))
print(staged_models_match(staged, None), staged_models_match([], [{"name": "a.lib", "sha256": "1"}]))
PY
)"
check "staged_models_match: order-insensitive True, drifted hash False, unbound None/None" "${py}" "True
False
None None"

mkdir -p "${tmp}/grid/out"
stub klt "klt-stub"
: > "${tmp}/grid/input"; : > "${tmp}/grid/klt.err"
printf '{"kind": "k", "testbench": "t", "spec_rows": [], "criteria": "c", "osdi": []}\n' > "${tmp}/grid/bench.json"
builder_start="$(awk '/<<.PY.$/ {s=NR} /from cm5_record import grid_summary/ {print s; exit}' "${root}/sim/grid-run.sh")"
builder="$(awk -v s="${builder_start}" 'NR>s && /^PY$/ {exit} NR>s' "${root}/sim/grid-run.sh")"
check "grid-run.sh record builder is located in the runner by its cm5_record import" \
  "${builder_start:+found}:${builder:+body}" "found:body"
for shape in null absent empty; do
  case "${shape}" in
    null) printf '{"status": "pass", "corner_count": 1, "passed": 1, "environment": null}\n' > "${tmp}/grid/env.json" ;;
    absent) printf '{"status": "pass", "corner_count": 1, "passed": 1}\n' > "${tmp}/grid/env.json" ;;
    empty) printf '{"status": "pass", "corner_count": 1, "passed": 1, "environment": {}}\n' > "${tmp}/grid/env.json" ;;
  esac
  out="$(PATH="${tmp}/bin:${PATH}" python3 -I - "${tmp}/grid/env.json" "${tmp}/grid/out/${shape}-envelope.json" \
    "${tmp}/grid/out/${shape}-record.json" "${shape}-envelope.json" "${tmp}/grid/bench.json" \
    "${tmp}/grid/input" "${tmp}/grid/input" "${tmp}/grid/input" "${tmp}/grid/input" design/x.spice \
    ngspice-46 rev sha stamp "${root}/sim/pdk.json" repo commit 0 batch "${tmp}/grid/klt.err" \
    closed-loop-x "${root}/sim/tools" d s "${root}" <<< "${builder}" 2>&1)"; rc=$?
  check "grid-run.sh record builder: an envelope whose environment is ${shape} writes the record (exit 0)" \
    "${rc}:${out}" "0:closed-loop-x: wrote ${tmp}/grid/out/${shape}-record.json
closed-loop-x: wrote ${tmp}/grid/out/${shape}-envelope.json
  1/1 points passed (simulated, batch backend)"
  check "  ... and leaves models_staged unbound" "$(python3 -I -c '
import json, sys
print(json.dumps(json.load(open(sys.argv[1]))["models_staged"], sort_keys=True))' "${tmp}/grid/out/${shape}-record.json" 2>&1)" \
    '{"count": 0, "files": [], "hashes_match": null, "runner_reported_count": null}'
done

mkdir -p "${tmp}/pex/out"
: > "${tmp}/pex/input"; printf 'stub klt stderr\n' > "${tmp}/pex/klt.err"
printf '%s\n' '{"difference": {"status": "match", "kind": "model_set", "schematic_only": {}, "extracted_only": {}}, "schematic": {"device_cards": 1, "device_units": 1}, "extracted": {"device_cards": 1, "device_units": 1}}' > "${tmp}/pex/inventory.json"
# sim/pex-run.sh's record builder (sim/tools/pex_record.py) at the runset-engine argument list:
# the last five positionals are the engine, the PDK-relative runset file, the curated deck, the
# header pin order and the device-parameter mappings (decision record 0025).
pex_builder() {
  python3 -I "${root}/sim/tools/pex_record.py" \
    "${tmp}/pex/env.json" "${tmp}/pex/out/$1-envelope.json" "${tmp}/pex/out/$1-record.json" \
    "$1-envelope.json" "${root}/sim/pex-bandgap-top/pex.json" "${tmp}/pex/inventory.json" 0 "$2" \
    "${tmp}/pex/input" layout/x.gds "${tmp}/pex/input" design/x.spice x.spice rev sha stamp \
    "${root}/sim/pdk.json" repo commit 0.10.0 pex-bandgap-top "${tmp}/pex/klt.err" \
    klayout-runset ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs sg13cmos5l \
    "det fb sns1 sns2 vdd vref vss" "sg13_hv_nmos:W=w:u pnpMPA:m=m" \
    2> "${tmp}/pex/stderr"
}
pex_tool() { python3 -I -c '
import json, sys
print(json.dumps(json.load(open(sys.argv[1]))["tool"], sort_keys=True))' "${tmp}/pex/out/$1-record.json" 2>&1; }
pex_extraction() { python3 -I -c '
import json, sys
rec = json.load(open(sys.argv[1]))
print(json.dumps({k: rec["extraction"][k] for k in ("header_pins", "engine", "parasitics_carried")}, sort_keys=True))' "${tmp}/pex/out/$1-record.json" 2>&1; }
RUNSET_FILE="ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs"
runset_tool() { printf '{"deck": "sg13cmos5l", "device_params": ["sg13_hv_nmos:W=w:u", "pnpMPA:m=m"], "engine": "klayout-runset", "klayout_version": %s, "klt_pin": "0.10.0", "klt_version": %s, "runset": {"content_hash": %s, "deck_file": "%s", "deck_vars": null, "exit_status": null, "klayout_application_version": %s}}' "$1" "$2" "$3" "${RUNSET_FILE}" "$4"; }
for shape in deck-null deck-absent deck-empty provenance-null provenance-absent provenance-empty populated; do
  case "${shape}" in
    deck-null) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": {"klt_version": "0.10.0", "deck": null}}\n' > "${tmp}/pex/env.json" ;;
    deck-absent) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": {"klt_version": "0.10.0"}}\n' > "${tmp}/pex/env.json" ;;
    deck-empty) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": {"klt_version": "0.10.0", "deck": {}}}\n' > "${tmp}/pex/env.json" ;;
    provenance-null) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": null}\n' > "${tmp}/pex/env.json" ;;
    provenance-absent) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}}\n' > "${tmp}/pex/env.json" ;;
    provenance-empty) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": {}}\n' > "${tmp}/pex/env.json" ;;
    populated) printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset", "net_correspondence": {"matched": [{"curated": "vss"}], "unmatched_runset_nets": [], "attached_card_count": 27}}, "provenance": {"klt_version": "0.10.0", "klayout_version": "0.30.14", "runset": {"content_hash": "sha256:abc", "klayout_application_version": "0.30.12"}}}\n' > "${tmp}/pex/env.json" ;;
  esac
  case "${shape}" in
    deck-*) want_tool="$(runset_tool null '"0.10.0"' null null)" ;;
    provenance-*) want_tool="$(runset_tool null null null null)" ;;
    populated) want_tool="$(runset_tool '"0.30.14"' '"0.10.0"' '"sha256:abc"' '"0.30.12"')" ;;
  esac
  out="$(pex_builder "${shape}" 4)"; rc=$?
  check "pex-run.sh record builder: the ${shape} envelope writes record and envelope, nothing on stderr (exit 0)" \
    "${rc}:${out}:$(cat "${tmp}/pex/stderr")" "0:pex-bandgap-top: wrote ${tmp}/pex/out/${shape}-record.json
pex-bandgap-top: wrote ${tmp}/pex/out/${shape}-envelope.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1
  extraction ran, carried parasitics, and the device inventory matches (layout-derived, extract-only):"
  check "  ... and records tool as" "$(pex_tool "${shape}")" "${want_tool}"
  check "  ... and records the header pins and engine" "$(pex_extraction "${shape}")" \
    '{"engine": "klayout-runset", "header_pins": ["det", "fb", "sns1", "sns2", "vdd", "vref", "vss"], "parasitics_carried": true}'
done
check "pex-run.sh record builder: the populated envelope's net correspondence is summarised" \
  "$(python3 -I -c '
import json, sys
nc = json.load(open(sys.argv[1]))["extraction"]["net_correspondence"]
print(nc["matched"], nc["attached_card_count"], nc["unmatched_runset_nets"])' "${tmp}/pex/out/populated-record.json")" "1 27 []"

printf '{"status": "not_checked", "extraction": {"parasitics_carried": false}, "provenance": {"klt_version": "0.10.0"}}\n' > "${tmp}/pex/env.json"
out="$(pex_builder no-parasitics 4)"; rc=$?
check "pex-run.sh record builder: an extraction that attached no parasitic card is NOT GRADEABLE by name (exit 5)" \
  "${rc}:$(cat "${tmp}/pex/stderr")" "5:pex-bandgap-top: NOT GRADEABLE: the merged extraction attached no parasitic card (parasitics_carried=False); klt signoff refuses an item-7 citation of it as no_parasitics"

printf 'not json\n' > "${tmp}/pex/env.json"
out="$(pex_builder unparseable 4)"; rc=$?
check "pex-run.sh record builder: an unparseable envelope writes the record, no envelope (exit 5)" \
  "${rc}:${out}:$(cat "${tmp}/pex/stderr"):$([[ -e "${tmp}/pex/out/unparseable-envelope.json" ]] && echo yes || echo no)" \
  "5:pex-bandgap-top: wrote ${tmp}/pex/out/unparseable-record.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1:pex-bandgap-top: NOT GRADEABLE: klt pex wrote no parseable JSON envelope:no"
check "  ... and records tool as" "$(pex_tool unparseable)" "$(runset_tool null null null null)"

printf '{"status": "not_checked", "extraction": {"parasitics_carried": true, "engine": "klayout-runset"}, "provenance": {"klt_version": "0.10.0", "deck": null}}\n' > "${tmp}/pex/env.json"
out="$(pex_builder klt-failed 1)"; rc=$?
check "pex-run.sh record builder: a failed klt pex whose envelope parses writes record AND envelope (exit 5, not an orphaned envelope)" \
  "${rc}:${out}:$(cat "${tmp}/pex/stderr")" "5:pex-bandgap-top: wrote ${tmp}/pex/out/klt-failed-record.json
pex-bandgap-top: wrote ${tmp}/pex/out/klt-failed-envelope.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1:pex-bandgap-top: NOT GRADEABLE: klt pex exited 1 (expected 4 for --extract-only): stub klt stderr"

# ---- cm5_pex_config / cm5_pex_args / cm5_pex_klt: the shared `klt pex` argument list (issue #32)
# pex.json is the one place the item-7 route is recorded; the helpers turn it into the words klt
# hears. Run against the real committed config -- needs no PDK or klt.
pex_env() { PDK_ROOT="${tmp}/pdkroot" bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${root}/sim'; cm5_pex_config t '${1}'; cm5_pex_args t >/dev/null; cm5_pex_klt t; echo \"engine=\${PEX_ENGINE} deck=\${PEX_DECK} file=\${PEX_DECK_FILE}\"; echo \"pins=\${PEX_PINS[*]}\"; echo \"args=\${PEX_ARGS[*]}\"; echo \"klt=\${KLT_CMD[*]}\"; echo \"probes=\${PEX_PROBE_PINS[*]} globals=\${PEX_DUT_GLOBALS[*]}\"" 2>&1; }
mkdir -p "${tmp}/pdkroot/ihp-sg13cmos5l/libs.tech/klayout/tech/lvs"; : > "${tmp}/pdkroot/ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs"
out="$(pex_env "${root}/sim/pex-bandgap-top/pex.json")"; rc=$?
check "pex helpers: the committed pex.json reads into the runset route (exit 0)" "${rc}:${out}" \
"0:engine=klayout-runset deck=sg13cmos5l file=ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs
pins=det fb sns1 sns2 vdd vref vss
args=pex --engine klayout-runset --deck-file ${tmp}/pdkroot/ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs --deck sg13cmos5l --top sg13cmos5l_bandgap_top --pins det,fb,sns1,sns2,vdd,vref,vss --rename-declared-pins $(python3 -I -c '
import json, sys
print(" ".join("--device-param " + p for p in json.load(open(sys.argv[1]))["device_params"]))' "${root}/sim/pex-bandgap-top/pex.json")
klt=uvx --from klayout-tools==0.10.0 klt
probes=det fb sns1 sns2 globals=sub!"
check "pex helpers: --pdk/--pdk-root are never on the argument list (the runset engine refuses them)" \
  "$(grep -c -- '--pdk' <<< "${out}")" 0
check "pex helpers: one --device-param per entry, 25 of them" "$([[ "$(grep -o -- '--device-param' <<< "${out}" | wc -l)" == 25 ]] && echo 25)" 25
out="$(PDK_ROOT="${tmp}/nosuchpdk" bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${root}/sim'; cm5_pex_config t '${root}/sim/pex-bandgap-top/pex.json'; cm5_pex_args t" 2>&1)"; rc=$?
check "pex helpers: a PDK install without the runset file is exit 3, named" "${rc}:${out##*$'\n'}" \
  "3:t: ${tmp}/nosuchpdk/ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs is not in this PDK install (sim/pdk.json pin)."
out="$(PDK_ROOT="${tmp}/pdkroot" CM5_KLT_CMD="klt-pinned --x" bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${root}/sim'; cm5_pex_config t '${root}/sim/pex-bandgap-top/pex.json'; cm5_pex_klt t; echo \"\${KLT_CMD[*]}\"" 2>&1)"
check "pex helpers: CM5_KLT_CMD overrides the uvx pin" "${out}" "klt-pinned --x"
for bad in missing-key pins-unsorted pins-dupe unknown-key probe-outside; do
  python3 -I - "${root}/sim/pex-bandgap-top/pex.json" "${tmp}/pex-${bad}.json" "${bad}" <<'PY'
import json, sys
src, dst, bad = sys.argv[1:]
c = json.load(open(src))
if bad == "missing-key":
    del c["deck_file"]
elif bad == "pins-unsorted":
    c["pins"] = ["vdd", "vss", "vref"]
elif bad == "pins-dupe":
    c["pins"] = ["det", "det", "fb", "sns1", "sns2", "vdd", "vref", "vss"]
elif bad == "unknown-key":
    c["pdk"] = "ihp-sg13cmos5l"
elif bad == "probe-outside":
    c["probe_pins"] = ["det", "nosuchnet"]
json.dump(c, open(dst, "w"), indent=2)
PY
  out="$(PDK_ROOT="${tmp}/pdkroot" bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${root}/sim'; cm5_pex_config t '${tmp}/pex-${bad}.json'" 2>&1)"; rc=$?
  check "pex helpers: a ${bad} pex.json is refused (exit 2, named)" "${rc}:${out##*$'\n'}" "2:t: ${tmp}/pex-${bad}.json is not a readable item-7 config."
done
out="$(PDK_ROOT="${tmp}/pdkroot" bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${root}/sim'; cm5_pex_config t '${tmp}/pex-unknown-key.json'" 2>&1)"
check "  ... and an unknown key names itself on stderr" "${out%%$'\n'*}" "pex.json carries an unknown key 'pdk'"

# ---- cm5_pex_commit_netlist: append-only, byte-identical reuse (issue #32) ------------------
mkdir -p "${tmp}/simdir/pex-bandgap-top/extracted"
printf 'netlist A\n' > "${tmp}/simdir/pex-bandgap-top/extracted/20260101T000000Z-aaaaaaa.spice"
printf 'netlist A\n' > "${tmp}/a.spice"; printf 'netlist B\n' > "${tmp}/b.spice"; printf 'netlist C\n' > "${tmp}/c.spice"
net() { local o rc; o="$(bash -c "source '${root}/sim/runner-lib.sh'; SIM_DIR='${tmp}/simdir'; cm5_pex_commit_netlist t '$1' pex-bandgap-top '$2'" 2>&1)"; rc=$?; echo "${o} rc=${rc}"; }
check "commit_netlist: a byte-identical netlist names the committed copy" "$(net "${tmp}/a.spice" 20260102T000000Z-bbbbbbb.spice)" \
  "sim/pex-bandgap-top/extracted/20260101T000000Z-aaaaaaa.spice rc=0"
check "commit_netlist: new bytes are committed under their own name" "$(net "${tmp}/b.spice" 20260102T000000Z-bbbbbbb.spice)" \
  "sim/pex-bandgap-top/extracted/20260102T000000Z-bbbbbbb.spice rc=0"
check "  ... and the file is there with those bytes" "$(cat "${tmp}/simdir/pex-bandgap-top/extracted/20260102T000000Z-bbbbbbb.spice")" "netlist B"
check "commit_netlist: a different netlist under an existing name is refused (exit 4, append-only)" "$(net "${tmp}/c.spice" 20260102T000000Z-bbbbbbb.spice)" \
  "t: sim/pex-bandgap-top/extracted/20260102T000000Z-bbbbbbb.spice exists with other bytes; artifacts are append-only. rc=4"

# ---- sim/tools/pex_derive.py: the PEX-staged DUT, deck and request (decision record 0025) ----
# Run against the real staged DUT and the real committed bench files -- needs no PDK or klt.
derive="${root}/sim/tools/pex_derive.py"
mkdir -p "${tmp}/derive"
source "${root}/sim/runner-lib.sh"
cm5_stage_dut t "${root}" "${tmp}/derive" >/dev/null 2>&1
out="$(python3 -I "${derive}" stage-dut --staged "${CM5_DUT}" --out "${tmp}/derive/pex.spice" \
  --pins det fb sns1 sns2 vdd vref vss --global 'sub!' 2>&1)"; rc=$?
check "pex_derive stage-dut: the real staged DUT derives (exit 0)" "${rc}" 0
check "  ... its root wrapper carries the extracted header, in order" \
  "$(grep -c '^\.subckt sg13cmos5l_bandgap_top det fb sns1 sns2 vdd vref vss$' "${tmp}/derive/pex.spice")" 1
check "  ... det is promoted to a bandgap_startup pin on the definition and the one root call" \
  "$(grep -cE '^(\.subckt bandgap_startup vdd vss sns1 fb det|Xx3 vdd vss sns1 fb det bandgap_startup)$' "${tmp}/derive/pex.spice")" 2
check "  ... sub! is declared global inside the DUT so --flatten-schematic keeps it global" \
  "$(grep -c '^\.global sub!$' "${tmp}/derive/pex.spice")" 1
check "  ... and the derivation is exactly three rewritten lines plus one inserted" \
  "$(diff "${CM5_DUT}" "${tmp}/derive/pex.spice" | grep -c '^[<>]')" 7
check "  ... summarising what it did" "$(python3 -I -c '
import json, sys
d = json.load(sys.stdin)
print(d["source_root_pins"], [p["pin"] for p in d["promoted"]], [p["pin"] for p in d["exposed"]], d["globals"])' <<< "${out}")" \
  "['vdd', 'vref', 'vss'] ['det'] ['fb', 'sns1', 'sns2'] ['sub!']"
# A probe that is internal to a leaf the root calls twice is ambiguous and refused, nothing written.
sed -e 's/^\.subckt bandgap_startup vdd vss sns1 fb$/.subckt bandgap_startup vdd vss sns1 fb/' "${CM5_DUT}" > "${tmp}/derive/twice.spice"
printf 'Xx4 vdd vss sns1 fb bandgap_startup\n' | sed -i '/^Xx3 /r /dev/stdin' "${tmp}/derive/twice.spice"
out="$(python3 -I "${derive}" stage-dut --staged "${tmp}/derive/twice.spice" --out "${tmp}/derive/twice-out.spice" \
  --pins det fb sns1 sns2 vdd vref vss 2>&1)"; rc=$?
check "pex_derive stage-dut: a probe internal to a twice-called leaf is refused (exit 3, nothing written)" \
  "${rc}:${out}:$([[ -e "${tmp}/derive/twice-out.spice" ]] && echo written || echo none)" \
  "3:pex_derive: PROBE_AMBIGUOUS: det is in bandgap_startup, which the root calls 2 times:none"
out="$(python3 -I "${derive}" stage-dut --staged "${CM5_DUT}" --out "${tmp}/derive/none.spice" \
  --pins det fb sns1 sns2 nosuch vdd vref vss 2>&1)"; rc=$?
check "pex_derive stage-dut: a pin that is no net anywhere is refused (exit 3)" "${rc}:${out}" \
  "3:pex_derive: PROBE_UNRESOLVED: nosuch is neither a root-level net nor internal to a leaf"
out="$(python3 -I "${derive}" stage-dut --staged "${CM5_DUT}" --out "${tmp}/derive/none.spice" \
  --pins det fb sns1 sns2 vdd vref vss vref 2>&1)"; rc=$?
check "pex_derive stage-dut: a repeated pin is refused (exit 3)" "${rc}:${out}" "3:pex_derive: PINS_NOT_UNIQUE: det fb sns1 sns2 vdd vref vss vref"

cm5_render_deck t "${root}/sim/closed-loop-startup/deck.cir.tmpl" "${root}/sim/closed-loop-startup/bench.json" "${tmp}/derive" "${tmp}/derive/deck.rendered.cir"
out="$(python3 -I "${derive}" deck --in "${tmp}/derive/deck.rendered.cir" --out "${tmp}/derive/deck.cir" \
  --dut-line "Xdut det fb sns1 sns2 vdd vref vss sg13cmos5l_bandgap_top" 2>&1)"; rc=$?
check "pex_derive deck: the rendered startup deck re-pins its Xdut line (exit 0)" "${rc}" 0
check "  ... exactly one Xdut line, the pex one, and the include untouched" \
  "$(grep -cE '^(Xdut det fb sns1 sns2 vdd vref vss sg13cmos5l_bandgap_top|\.include "'"${tmp//./\\.}"'/derive/bandgap_top\.spice")$' "${tmp}/derive/deck.cir")" 2
printf 'Xdut vdd vref vss sg13cmos5l_bandgap_top\nXdut vdd vref vss sg13cmos5l_bandgap_top\n.include "x"\n' > "${tmp}/derive/two.cir"
out="$(python3 -I "${derive}" deck --in "${tmp}/derive/two.cir" --out "${tmp}/derive/two-out.cir" --dut-line "Xdut x" 2>&1)"; rc=$?
check "pex_derive deck: two Xdut lines are refused (exit 3)" "${rc}:${out}" \
  "3:pex_derive: XDUT_LINE_UNEXPECTED: want exactly one 'Xdut vdd vref vss sg13cmos5l_bandgap_top', found 2"

for b in closed-loop-startup closed-loop-vref-pvt closed-loop-vref-pvt-boxtc closed-loop-psrr closed-loop-iq; do
  req="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["request"])' "${root}/sim/${b}/bench.json")"
  out="$(python3 -I "${derive}" request --src "${root}/sim/${b}/${req}" --out "${tmp}/derive/${b}.json" \
    --netlist "${tmp}/derive/deck.cir" --pins det fb sns1 sns2 vdd vref vss 2>&1)"; rc=$?
  check "pex_derive request: ${b}'s committed request derives (exit 0, no xdut.* probe left)" \
    "${rc}:$(python3 -I -c '
import json, sys
r = json.load(open(sys.argv[1]))
ms = r["measurements"] + [m for s in r.get("analysis_steps", []) or [] for m in s["measurements"]]
print(sum("xdut." in str(m.get(k)) for m in ms for k in ("expr", "spice")))' "${tmp}/derive/${b}.json")" "0:0"
done
check "  ... the startup request's probes are the deck-level pin names" \
  "$(python3 -I -c '
import json, sys
r = json.load(open(sys.argv[1]))
print([m["expr"] for m in r["measurements"] if m["name"] in ("sns1_final_v", "sns2_final_v", "fb_final_v", "det_final_v")])' "${tmp}/derive/closed-loop-startup.json")" \
  "['v(sns1)[length(time)-1]', 'v(sns2)[length(time)-1]', 'v(fb)[length(time)-1]', 'v(det)[length(time)-1]']"
check "  ... the vref request's .meas cards likewise" \
  "$(python3 -I -c '
import json, sys
r = json.load(open(sys.argv[1]))
print([m["spice"] for m in r["measurements"] if m["name"] in ("fb_v", "sns1_v", "sns2_v")])' "${tmp}/derive/closed-loop-vref-pvt.json")" \
  "['.meas tran fb_v find v(fb) at=2m', '.meas tran sns1_v find v(sns1) at=2m', '.meas tran sns2_v find v(sns2) at=2m']"
check "  ... netlist points at the derived deck and everything else is copied verbatim" \
  "$(python3 -I -c '
import json, sys
a = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2]))
a["netlist"] = b["netlist"]
for m, n in zip(a["measurements"], b["measurements"]):
    m.pop("expr", None); m.pop("spice", None); n.pop("expr", None); n.pop("spice", None)
print(a == b)' "${root}/sim/closed-loop-startup/request-grid.json" "${tmp}/derive/closed-loop-startup.json")" "True"
python3 -I - "${root}/sim/closed-loop-startup/request-grid.json" "${tmp}/derive/outside.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
r["measurements"][4]["expr"] = "v(xdut.tail)[length(time)-1]"
json.dump(r, open(sys.argv[2], "w"))
PY
out="$(python3 -I "${derive}" request --src "${tmp}/derive/outside.json" --out "${tmp}/derive/outside-out.json" \
  --netlist "${tmp}/derive/deck.cir" --pins det fb sns1 sns2 vdd vref vss 2>&1)"; rc=$?
check "pex_derive request: a probe outside the pin set is refused (exit 3, nothing written)" \
  "${rc}:${out}:$([[ -e "${tmp}/derive/outside-out.json" ]] && echo written || echo none)" \
  "3:pex_derive: PROBE_NOT_A_PIN: v(xdut.tail) names a net outside the pex pin set:none"

# ---- sim/tools/pex_delta_record.py: the delta reduction and the record writer -----------------
mkdir -p "${tmp}/delta"
python3 -I - "${tmp}/delta" <<'PY'
import json, sys
out = sys.argv[1]
req = {"measurements": [
    {"name": "vref_v", "spice": ".meas tran vref_v find v(vref) at=2m"},
    {"name": "psrr_db", "expr": "db(x)", "limits": {"min": 60}, "spec_row": "psrr_dc"},
    {"name": "iq_a", "expr": "i", "limits": {"max": 5e-05}, "spec_row": "iq"}]}
json.dump(req, open(out + "/request.json", "w"))
corners = ["typ/2.970V/-40C", "typ/3.300V/27C", "wcs/3.630V/125C"]
def row(c, m, s, e, st="pass", sst="pass"):
    return {"spec_row": m, "testbench": "r", "measurement": m, "corner_id": c,
            "schematic_value": s, "extracted_value": e,
            "delta_pct": None if s in (None, 0) else round(100 * (e - s) / abs(s), 3),
            "status": st, "schematic_status": sst, "extracted_status": st}
delta = []
for c in corners:
    delta.append(row(c, "vref_v", 1.2, 1.188))
    delta.append(row(c, "psrr_db", 59.0, 61.0, "pass", "fail"))
    delta.append(row(c, "iq_a", 1e-05, 2e-05, "pass"))
delta[4].update({"extracted_value": 59.5, "status": "fail", "extracted_status": "fail", "delta_pct": 0.847})
delta[7].update({"extracted_value": None, "status": "error", "extracted_status": "error", "delta_pct": None})
side = {"corners": [{"corner_id": c, "produced_value": True} for c in corners],
        "environment": {"engine": "ngspice"}}
env = {"schema_version": 2, "status": "fail", "corner_count": 3, "passed": 7, "failed": 1, "errored": 1,
       "schematic_failed": 3, "delta": delta, "coverage": {"corners_compared": 3, "delta_rows": 9},
       "extraction": {"engine": "klayout-runset", "parasitics_carried": True, "params_not_carried": {},
                      "device_count": 20, "net_count": 13, "model": {"capacitance": "c"},
                      "net_correspondence": {"matched": [{"curated": "vss"}], "attached_card_count": 27}},
       "body_bias": {"status": "not_assessed", "unbiased_device_count": None},
       "provenance": {"klt_version": "0.10.0", "klayout_version": "0.30.14",
                      "runset": {"content_hash": "sha256:abc", "klayout_application_version": "0.30.12"}},
       "model_mismatch": None, "instance_params_not_carried": {"sg13_hv_nmos": ["m", "ng"]},
       "testbenches": [{"request_sha256": "sha256:1", "sides": {
           "schematic": side,
           "extracted": {"corners": side["corners"],
                         "environment": {"engine": "ngspice", "remote": {"job_id": "j-1"}}}}}]}
json.dump(env, open(out + "/env.json", "w"))
open(out + "/klt.err", "w").write("")
for p in ("layout", "staged", "source", "pexdut", "deck", "template"):
    open(out + "/" + p, "w").write(p + "\n")
json.dump({"bench": "closed-loop-x", "spec_rows": ["psrr_dc", "iq"], "criteria": "c", "osdi": []},
          open(out + "/bench.json", "w"))
json.dump({"root_pins": ["det", "fb", "sns1", "sns2", "vdd", "vref", "vss"], "promoted": [], "exposed": [], "globals": ["sub!"]},
          open(out + "/stage-dut.json", "w"))
json.dump({"node_map": {"fb": "v(fb)"}}, open(out + "/request-derivation.json", "w"))
PY
delta_rc=0
python3 -I "${root}/sim/tools/pex_delta_record.py" --envelope "${tmp}/delta/env.json" \
  --envelope-out "${tmp}/delta/out-envelope.json" --record "${tmp}/delta/out-record.json" \
  --pex-config "${root}/sim/pex-bandgap-top/pex.json" --bench closed-loop-x \
  --request "${tmp}/delta/request.json" --source-request "${tmp}/delta/request.json" --source-request-rel sim/x/request.json \
  --request-derivation "${tmp}/delta/request-derivation.json" --deck "${tmp}/delta/deck" --template "${tmp}/delta/template" \
  --template-rel sim/x/deck.cir.tmpl --derivation "${tmp}/delta/stage-dut.json" --staged-dut "${tmp}/delta/staged" \
  --source-dut "${tmp}/delta/source" --pex-dut "${tmp}/delta/pexdut" --layout "${tmp}/delta/layout" --layout-rel layout/x.gds \
  --dut-rel design/x.spice --bench-json "${tmp}/delta/bench.json" --extracted-netlist sim/pex-bandgap-top/extracted/a.spice \
  --netlist-name a.spice --envelope-name a.closed-loop-x.json --klt-rc 3 --backend batch --ngspice ngspice-47 --pdk-rev rev \
  --git-sha sha --stamp stamp --src-repo repo --src-commit commit --klt-err "${tmp}/delta/klt.err" \
  > "${tmp}/delta/stdout" 2> "${tmp}/delta/stderr" || delta_rc=$?
check "pex_delta_record: a failing delta is written and reported, exit 5" "${delta_rc}:$(tail -1 "${tmp}/delta/stderr")" \
  "5:closed-loop-x: NOT PASSED: delta status 'fail': 7/9 delta rows passed (1 failed, 1 errored)"
check "  ... the envelope is committed whole (re-serialised, content-equal)" "$(python3 -I -c '
import json, sys
print(json.load(open(sys.argv[1])) == json.load(open(sys.argv[2])))' "${tmp}/delta/env.json" "${tmp}/delta/out-envelope.json")" True
py="$(python3 -I - "${tmp}/delta/out-record.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
d = r["delta"]
print(r["status"], r["kind"], r["label"], r["mode"], r["probe"], r["t1_item"])
print(json.dumps(d["spec_rows"], sort_keys=True))
print(json.dumps([(m["measurement"], m["counts"], m["schematic_failed"], m["worst_abs_delta_pct"]["delta_pct"], (m["binding_extracted"] or {}).get("margin")) for m in d["measurements"]], sort_keys=True))
print(r["envelope"], r["extracted_netlist"], r["body_bias"]["status"], r["model_mismatch"], r["extraction"]["net_correspondence"]["attached_card_count"])
print(r["sides"]["extracted"]["environment"]["remote"], r["testbench"]["node_map"], r["staged_dut"]["derivation"]["root_pins"], r["tool"]["runset"]["content_hash"])
PY
)"
check "  ... the record reduces rows per measurement and per spec row, quoting the envelope's verdicts" "${py}" \
"failed pex-delta SIMULATED testbench False 7
[{\"corners\": 3, \"counts\": {\"error\": 0, \"fail\": 0, \"pass\": 3, \"skipped\": 0}, \"measurements\": [\"iq_a\"], \"non_passing_corners\": [], \"spec_row\": \"iq\", \"status\": \"pass\"}, {\"corners\": 3, \"counts\": {\"error\": 1, \"fail\": 1, \"pass\": 1, \"skipped\": 0}, \"measurements\": [\"psrr_db\"], \"non_passing_corners\": [\"typ/3.300V/27C\", \"wcs/3.630V/125C\"], \"spec_row\": \"psrr_dc\", \"status\": \"error\"}]
[[\"iq_a\", {\"error\": 0, \"fail\": 0, \"pass\": 3, \"skipped\": 0}, 0, 100.0, 3e-05], [\"psrr_db\", {\"error\": 1, \"fail\": 1, \"pass\": 1, \"skipped\": 0}, 3, 3.39, -0.5], [\"vref_v\", {\"error\": 0, \"fail\": 0, \"pass\": 3, \"skipped\": 0}, 0, -1.0, null]]
sim/pex-bandgap-top/envelopes/a.closed-loop-x.json sim/pex-bandgap-top/extracted/a.spice not_assessed None 27
{'job_id': 'j-1'} {'fb': 'v(fb)'} ['det', 'fb', 'sns1', 'sns2', 'vdd', 'vref', 'vss'] sha256:abc"
python3 -I - "${tmp}/delta/env.json" <<'PY'
import json, sys
e = json.load(open(sys.argv[1]))
e["status"] = "pass"; e["passed"] = 9; e["failed"] = 0; e["errored"] = 0
for r in e["delta"]:
    r.update({"status": "pass", "extracted_status": "pass", "schematic_value": 60.0, "extracted_value": 60.0, "delta_pct": 0.0})
json.dump(e, open(sys.argv[1].replace("env.json", "env-pass.json"), "w"))
e["model_mismatch"] = {"kind": "model_set"}
json.dump(e, open(sys.argv[1].replace("env.json", "env-mm.json"), "w"))
PY
delta_write() { python3 -I "${root}/sim/tools/pex_delta_record.py" --envelope "${tmp}/delta/$1" --envelope-out "${tmp}/delta/$2-envelope.json" --record "${tmp}/delta/$2-record.json" --pex-config "${root}/sim/pex-bandgap-top/pex.json" --bench closed-loop-x --request "${tmp}/delta/request.json" --source-request "${tmp}/delta/request.json" --source-request-rel sim/x/request.json --request-derivation "${tmp}/delta/request-derivation.json" --deck "${tmp}/delta/deck" --template "${tmp}/delta/template" --template-rel sim/x/deck.cir.tmpl --derivation "${tmp}/delta/stage-dut.json" --staged-dut "${tmp}/delta/staged" --source-dut "${tmp}/delta/source" --pex-dut "${tmp}/delta/pexdut" --layout "${tmp}/delta/layout" --layout-rel layout/x.gds --dut-rel design/x.spice --bench-json "${tmp}/delta/bench.json" --extracted-netlist "" --netlist-name "" --envelope-name "$2.json" --klt-rc "$3" --backend batch --ngspice ngspice-47 --pdk-rev rev --git-sha sha --stamp stamp --src-repo repo --src-commit commit --klt-err "${tmp}/delta/klt.err" 2>&1; }
out="$(delta_write env-pass.json pass 0)"; rc=$?
check "pex_delta_record: a passing delta is exit 0 with status ok" "${rc}:$(grep -c 'wrote' <<< "${out}"):$(python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r["status"], r["delta"]["status"], [s["status"] for s in r["delta"]["spec_rows"]])' "${tmp}/delta/pass-record.json")" "0:2:ok pass ['pass', 'pass']"
out="$(delta_write env-mm.json mm 0)"; rc=$?
check "pex_delta_record: a non-null model_mismatch is NOT PASSED even with status pass (exit 5)" "${rc}:$(grep -o 'NOT PASSED.*' <<< "${out}")" \
  "5:NOT PASSED: model_mismatch is not null: the two legs do not instantiate the same devices"
printf 'not json\n' > "${tmp}/delta/env-bad.json"
out="$(delta_write env-bad.json bad 1)"; rc=$?
check "pex_delta_record: a failed klt pex writes the record alone (exit 5)" "${rc}:$(grep -o 'NOT PASSED.*' <<< "${out}"):$([[ -e "${tmp}/delta/bad-record.json" ]] && echo record || echo no-record):$([[ -e "${tmp}/delta/bad-envelope.json" ]] && echo env || echo no-env)" \
  "5:NOT PASSED: klt pex exited 1: :record:no-env"
out="$(delta_write env-pass.json dup 0)"; rc=$?
before="$(sha256sum "${tmp}/delta/dup-record.json" | cut -d' ' -f1)"
out="$(delta_write env-pass.json dup 0 2>/dev/null)"; rc=$?
check "pex_delta_record: a second run under the same name is refused and leaves the first record (append-only)" \
  "${rc}:$(cmp -s "${tmp}/delta/dup-record.json" "${tmp}/delta/dup-record.json" && sha256sum "${tmp}/delta/dup-record.json" | cut -d' ' -f1)" "1:${before}"
mkdir -p "${tmp}/yield/sim/closed-loop-vref-mc/envelopes" "${tmp}/yield/sim/closed-loop-vref-mc/yield"
cp "${root}/sim/mc-yield.sh" "${root}/sim/runner-lib.sh" "${tmp}/yield/sim/"
printf '{"yield": {"limits": "yield-limits.json", "measurement": "vref_v"}}\n' > "${tmp}/yield/sim/closed-loop-vref-mc/bench.json"
: > "${tmp}/yield/sim/closed-loop-vref-mc/yield-limits.json"
: > "${tmp}/yield/sim/closed-loop-vref-mc/envelopes/a.json"
: > "${tmp}/yield/sim/closed-loop-vref-mc/envelopes/b.json"
mc_yield() { (cd "${tmp}/yield" && PATH="${tmp}/bin:${PATH}" CM5_KLT_YIELD=klt bash sim/mc-yield.sh "$@" 2>&1); }
yield_dir="${tmp}/yield/sim/closed-loop-vref-mc/yield"
check "mc-yield.sh sources runner-lib.sh and its append-only guards are cm5_assert_append_only calls, none inline" \
  "$(grep -c '\[\[ ! -e ' "${root}/sim/mc-yield.sh"):$(grep -c 'cm5_assert_append_only "[^"]*TAG}' "${root}/sim/mc-yield.sh"):$(grep -c 'source "[^"]*runner-lib\.sh"' "${root}/sim/mc-yield.sh")" \
  "0:2:1"
: > "${yield_dir}/a.samples.json"
out="$(mc_yield sim/closed-loop-vref-mc/envelopes/a.json sim/closed-loop-vref-mc/envelopes/b.json)"; rc=$?
check "mc-yield.sh: an existing sample set is refused (exit 4, same message)" "${rc}:${out##*$'\n'}" \
  "4:mc-yield.sh: ${yield_dir}/a.samples.json exists; artifacts are append-only."
rm -f "${yield_dir}"/*
: > "${yield_dir}/a.yield-record.json"
out="$(mc_yield sim/closed-loop-vref-mc/envelopes/a.json sim/closed-loop-vref-mc/envelopes/b.json)"; rc=$?
check "mc-yield.sh: an existing yield record is refused (exit 4, same message)" "${rc}:${out##*$'\n'}" \
  "4:mc-yield.sh: ${yield_dir}/a.yield-record.json exists; artifacts are append-only."

# ---- mc-yield.sh premise checks (issue #256) ----------------------------------------------
# A yield report that contradicts the campaign's premise (no negative-control verdict, or
# the measurement missing) exits 6 with a diagnostic and writes no yield record; an accepted
# verdict writes the record and exits 0. The stub klt dispatches on its subcommand, and
# `yield --format json` prints the report under test.
rm -f "${yield_dir}"/*
mkdir -p "${tmp}/yield/sim/tools"
cp "${root}/sim/tools/cm5_record.py" "${tmp}/yield/sim/tools/"
cat > "${tmp}/bin/klt" <<STUB
#!/bin/sh
case "\$1" in
  --version) echo "klt-stub" ;;
  yield-samples) echo '{}' ;;
  yield) case " \$* " in
    *" --format json "*) cat "${tmp}/yield/klt-report.json" ;;
    *) echo "stub klt yield text" ;;
  esac ;;
esac
STUB
chmod +x "${tmp}/bin/klt"

mkdir -p "${tmp}/yield/design/sg13cmos5l/netlist" "${tmp}/yield/sim/closed-loop-vref-mc/records"
printf '* repaired circuit\n' > "${tmp}/yield/design/sg13cmos5l/netlist/bandgap_top.spice"
yield_dut_sha="$(sha256sum "${tmp}/yield/design/sg13cmos5l/netlist/bandgap_top.spice" | cut -d' ' -f1)"
nominal_rel="sim/closed-loop-vref-mc/envelopes/a.json"
control_rel="sim/closed-loop-vref-mc/envelopes/b.json"
printf '{"envelope":"%s","campaign":"line","status":"ok","source_file_sha256":"%s"}\n' \
  "${nominal_rel}" "${yield_dut_sha}" > "${tmp}/yield/sim/closed-loop-vref-mc/records/a.json"
printf '{"status":"reported","measurements":[{"name":"vref_v","negative_control":{"verdict":"detected"}}]}\n' \
  > "${tmp}/yield/klt-report.json"
printf '{"envelope":"%s","campaign":"inflated","status":"ok","source_file_sha256":"%s"}\n' \
  "${control_rel}" '10fb13281939846214a6754e51939f5fa30710187ed321b7acc2d123cc8cfe5e' \
  > "${tmp}/yield/sim/closed-loop-vref-mc/records/b.json"
out="$(mc_yield "${nominal_rel}" "${control_rel}")"; rc=$?
check "mc-yield.sh: rejects a superseded control before writing the sample set" \
  "${rc}:${out##*$'\n'}:$([[ -e "${yield_dir}/a.samples.json" ]] && echo samples || echo no-samples)" \
  "6:mc-yield.sh: ${control_rel} did not measure the current schematic:no-samples"
rm -f "${yield_dir}"/*
printf '{"envelope":"%s","campaign":"inflated","status":"ok","source_file_sha256":"%s"}\n' \
  "${control_rel}" "${yield_dut_sha}" > "${tmp}/yield/sim/closed-loop-vref-mc/records/b.json"
out="$(mc_yield "${control_rel}" "${nominal_rel}")"; rc=$?
check "mc-yield.sh: refuses a control passed as the nominal campaign" \
  "${rc}:${out##*$'\n'}" "6:mc-yield.sh: ${control_rel} needs a successful line campaign record"
rm -f "${yield_dir}"/*

# Runs mc-yield.sh with $1 as klt's JSON yield report and reports
# "<exit>:<last output line>:<record written?>".
mc_yield_report() {
  printf '%s\n' "$1" > "${tmp}/yield/klt-report.json"
  rm -f "${yield_dir}"/*
  local out rc
  out="$(mc_yield sim/closed-loop-vref-mc/envelopes/a.json sim/closed-loop-vref-mc/envelopes/b.json)"; rc=$?
  printf '%s:%s:%s' "${rc}" "${out##*$'\n'}" \
    "$([[ -e "${yield_dir}/a.yield-record.json" ]] && echo record || echo no-record)"
}
check "mc-yield.sh: a report whose negative control reached no verdict exits 6, names it, writes no record" \
  "$(mc_yield_report '{"status": "reported", "measurements": [{"name": "vref_v", "status": "reported"}]}')" \
  "6:mc-yield.sh: the negative control reached no verdict (None):no-record"
check "mc-yield.sh: a report missing the measurement exits 6, names it, writes no record" \
  "$(mc_yield_report '{"status": "reported", "measurements": [{"name": "vdd_v", "status": "reported"}]}')" \
  "6:mc-yield.sh: the yield report carries no measurement 'vref_v':no-record"
for verdict in detected not_detected not_applicable; do
  check "mc-yield.sh: an accepted negative-control verdict '${verdict}' writes the record (exit 0)" \
    "$(mc_yield_report "{\"status\": \"reported\", \"measurements\": [{\"name\": \"vref_v\", \"status\": \"reported\", \"negative_control\": {\"verdict\": \"${verdict}\", \"n\": 3}}]}")" \
    "0:mc-yield.sh: wrote sim/closed-loop-vref-mc/yield/a.yield-record.json:record"
  check "  ... and the record carries status ok and that verdict" \
    "$(python3 -I -c 'import json, sys; r = json.load(open(sys.argv[1])); print(r["status"], r["verdicts"]["negative_control"]["verdict"])' "${yield_dir}/a.yield-record.json" 2>&1)" \
    "ok ${verdict}"
done
exit "${fails}"
