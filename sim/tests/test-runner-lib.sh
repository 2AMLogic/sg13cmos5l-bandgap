#!/usr/bin/env bash
# Stub-tool test for sim/runner-lib.sh and sim/tools/cm5_record.py. Needs only bash and
# python3: no PDK, no ngspice, no klt. Run: bash sim/tests/test-runner-lib.sh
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
builder_start="$(awk '/<<.PY.$/ {s=NR} /from cm5_record import sha256, write_record/ {print s; exit}' "${root}/sim/pex-run.sh")"
builder="$(awk -v s="${builder_start}" 'NR>s && /^PY$/ {exit} NR>s' "${root}/sim/pex-run.sh")"
check "pex-run.sh record builder is located in the runner by its cm5_record import" \
  "${builder_start:+found}:${builder:+body}" "found:body"
pex_builder() {
  python3 -I - "${tmp}/pex/env.json" "${tmp}/pex/out/$1-envelope.json" "${tmp}/pex/out/$1-record.json" \
    "$1-envelope.json" "${root}/sim/pex-bandgap-top/pex.json" "${tmp}/pex/inventory.json" 0 "$2" \
    "${tmp}/pex/input" layout/x.gds "${tmp}/pex/input" design/x.spice x.spice rev sha stamp \
    "${root}/sim/pdk.json" repo commit 0.8.0 pex-bandgap-top "${tmp}/pex/klt.err" "${root}/sim/tools" \
    <<< "${builder}" 2> "${tmp}/pex/stderr"
}
pex_tool() { python3 -I -c '
import json, sys
print(json.dumps(json.load(open(sys.argv[1]))["tool"], sort_keys=True))' "${tmp}/pex/out/$1-record.json" 2>&1; }
for shape in deck-null deck-absent deck-empty provenance-null provenance-absent provenance-empty populated; do
  case "${shape}" in
    deck-null) printf '{"status": "not_checked", "provenance": {"klt_version": "0.8.0", "deck": null}}\n' > "${tmp}/pex/env.json" ;;
    deck-absent) printf '{"status": "not_checked", "provenance": {"klt_version": "0.8.0"}}\n' > "${tmp}/pex/env.json" ;;
    deck-empty) printf '{"status": "not_checked", "provenance": {"klt_version": "0.8.0", "deck": {}}}\n' > "${tmp}/pex/env.json" ;;
    provenance-null) printf '{"status": "not_checked", "provenance": null}\n' > "${tmp}/pex/env.json" ;;
    provenance-absent) printf '{"status": "not_checked"}\n' > "${tmp}/pex/env.json" ;;
    provenance-empty) printf '{"status": "not_checked", "provenance": {}}\n' > "${tmp}/pex/env.json" ;;
    populated) printf '{"status": "not_checked", "provenance": {"klt_version": "0.8.0", "deck": {"content_hash": "sha256:abc"}}}\n' > "${tmp}/pex/env.json" ;;
  esac
  case "${shape}" in
    deck-*) want_tool='{"deck": "sg13cmos5l", "deck_content_hash": null, "klt_pin": "0.8.0", "klt_version": "0.8.0"}' ;;
    provenance-*) want_tool='{"deck": "sg13cmos5l", "deck_content_hash": null, "klt_pin": "0.8.0", "klt_version": null}' ;;
    populated) want_tool='{"deck": "sg13cmos5l", "deck_content_hash": "sha256:abc", "klt_pin": "0.8.0", "klt_version": "0.8.0"}' ;;
  esac
  out="$(pex_builder "${shape}" 4)"; rc=$?
  check "pex-run.sh record builder: the ${shape} envelope writes record and envelope, nothing on stderr (exit 0)" \
    "${rc}:${out}:$(cat "${tmp}/pex/stderr")" "0:pex-bandgap-top: wrote ${tmp}/pex/out/${shape}-record.json
pex-bandgap-top: wrote ${tmp}/pex/out/${shape}-envelope.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1
  extraction ran and the device inventory matches (layout-derived, extract-only):"
  check "  ... and records tool as" "$(pex_tool "${shape}")" "${want_tool}"
done

printf 'not json\n' > "${tmp}/pex/env.json"
out="$(pex_builder unparseable 4)"; rc=$?
check "pex-run.sh record builder: an unparseable envelope writes the record, no envelope (exit 5)" \
  "${rc}:${out}:$(cat "${tmp}/pex/stderr"):$([[ -e "${tmp}/pex/out/unparseable-envelope.json" ]] && echo yes || echo no)" \
  "5:pex-bandgap-top: wrote ${tmp}/pex/out/unparseable-record.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1:pex-bandgap-top: NOT GRADEABLE: klt pex wrote no parseable JSON envelope:no"
check "  ... and records tool as" "$(pex_tool unparseable)" \
  '{"deck": "sg13cmos5l", "deck_content_hash": null, "klt_pin": "0.8.0", "klt_version": null}'

printf '{"status": "not_checked", "provenance": {"klt_version": "0.8.0", "deck": null}}\n' > "${tmp}/pex/env.json"
out="$(pex_builder klt-failed 1)"; rc=$?
check "pex-run.sh record builder: a failed klt pex whose envelope carries deck: null writes record AND envelope (exit 5, not an orphaned envelope)" \
  "${rc}:${out}:$(cat "${tmp}/pex/stderr")" "5:pex-bandgap-top: wrote ${tmp}/pex/out/klt-failed-record.json
pex-bandgap-top: wrote ${tmp}/pex/out/klt-failed-envelope.json
  device inventory: match; schematic 1 cards/1 units vs extracted 1/1:pex-bandgap-top: NOT GRADEABLE: klt pex exited 1 (expected 4 for --extract-only): stub klt stderr"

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
