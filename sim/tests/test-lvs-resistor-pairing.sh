#!/usr/bin/env bash
# Offline check that the resistor pairing decision record 0027 rests on is what the committed LVS
# reports say it is (issue #291). Needs only bash and python3: no PDK, no klt, no klayout, so it
# runs on every push, where `layout/lvs/run-lvs.sh` itself cannot.
#
#   bash sim/tests/test-lvs-resistor-pairing.sh
#
# Two committed reports compare the same committed top stream under the same runset:
#   layout/lvs/top.json          the cited report: the item-1 netlist through klt's
#                                `subckt-call` conversion, which at the klt 0.10.0 pin keeps a
#                                positional 0 on the poly-resistor cards (klayout-tools#9437),
#                                so the resistors read `device.unmatched` there whatever their
#                                parameters;
#   layout/lvs/top-native.json   the uncited diagnostic: the same netlist transliterated into the
#                                runset's own card dialect by layout/lvs/native-reference.py.
# The diagnostic must show R1, R2 and RPU paired with identical `w l ps b m` on both sides and
# no resistor left unpaired; the cited report must still show the six rows the diagnostic exists
# for (a pinned klt that pairs them there makes this suite fail, which is the signal to retire
# the diagnostic).
#
# The transliteration is checked as a mapping, not trusted: the committed reference equals what
# the script writes for the committed netlist, inverting its four edits gives the netlist back
# byte for byte, and every input it must refuse does exit 2 naming the line.
#
# Negative controls for the pairing check are real reports, reduced to their device rows, counts
# and status: one from the straight-bar (pre-0027) netlist and one from a copy of the native
# reference with R1's `l` moved by 1 nm, both produced by `klt lvs` 0.10.0 on the committed
# stream through requests/top-native.json (klayout 0.30.12, runset sha256:0d91cb6e…).
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
fails=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: ${2:-}"; fails=$((fails + 1)); }

script="${root}/layout/lvs/native-reference.py"
netlist="${root}/design/sg13cmos5l/netlist/bandgap_top.spice"
reference="${root}/layout/lvs/reference/bandgap_top.native.spice"
superseded="${root}/sim/pex-bandgap-top/superseded/a29624d3bbcc-bandgap_top.spice"
gen() { python3 -I "${script}" --netlist "$1" ${2:+-o "$2"} 2>&1; }

# expect <label> <want-rc> <substring> -- <netlist>
expect() {
  local label="$1" want="$2" needle="$3" src="$5" out rc
  out="$(gen "${src}")"; rc=$?
  if [[ ${rc} -eq ${want} && "${out}" == *"${needle}"* ]]; then
    pass "${label}"
  else
    fail "${label}" "want rc=${want} containing '${needle}', got rc=${rc}: ${out}"
  fi
}

# ---- the transliteration, as a mapping ---------------------------------------------------------
gen "${netlist}" > "${tmp}/fresh.native.spice"
check_ref() { if cmp -s "${tmp}/fresh.native.spice" "${reference}"; then pass "$1"; else fail "$1" "${reference} differs from what native-reference.py writes for the committed netlist"; fi; }
check_ref "the committed native reference is what the script writes for the committed netlist"
expect "the committed netlist transliterates (exit 0)" 0 ".subckt bandgap_top vdd vss vref" -- "${netlist}"
expect "the superseded straight-bar netlist transliterates too" 0 "R1 vref e3 sub! rppd w=2u l=647.0u m=1 b=0" -- "${superseded}"

out="$(python3 -I - "${netlist}" "${reference}" "${superseded}" "${root}" <<'PY'
import os, subprocess, sys
from collections import Counter
netlist, reference, superseded, root = sys.argv[1:5]
text = open(netlist).read()
ref = open(reference).read()
CLASSES = ("sg13_hv_pmos", "sg13_hv_nmos", "pnpMPA", "rppd", "rhigh")

def model_of(tokens):
    bare = []
    for tok in tokens:
        if "=" in tok:
            break
        bare.append(tok)
    return bare[-1] if bare else None

# Invert the script's four edits by hand: X back on the five device classes' cards, the pnpMPA
# area and perimeter back as the symbol's expressions, the top block back to a comment.
back = []
for line in ref.split("\n"):
    if line == ".subckt bandgap_top vdd vss vref":
        line = "**.subckt bandgap_top vdd vss vref"
    elif line == ".ends bandgap_top":
        line = "**.ends"
    elif line[:1] in ("M", "Q", "R") and model_of(line.split()[1:]) in CLASSES:
        line = ("X" + line).replace("a=2p", "a={ 1u * 2u }").replace("p=6u", "p={ ( 1u + 2u ) * 2 }")
    back.append(line)
print("inverse" if "\n".join(back) == text else "inverse differs")

script = os.path.join(root, "layout/lvs/native-reference.py")
old = subprocess.run([sys.executable, "-I", script, "--netlist", superseded], capture_output=True, text=True, cwd=root).stdout
old_r = sorted(l for l in old.split("\n") if l.startswith("R"))
print("straight" if (len(old_r) == 3 and all(" b=0" in l and " ps=" not in l for l in old_r)) else "straight off: %r" % old_r)
# As multisets of lines the two native references differ in the three resistor cards alone.
co, cn = Counter(old.split("\n")), Counter(ref.split("\n"))
moved = list((co - cn).elements()) + list((cn - co).elements())
print("three" if len(moved) == 6 and all(l.startswith("R") for l in moved) else "three off: %r" % moved)
u = 1e-6
print("spelling" if (u * 2 * u == 2e-12 and (u + 2 * u) * 2 == 6e-6) else "spelling off")
PY
)"
want="$(printf 'inverse\nstraight\nthree\nspelling')"
check_inv() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "got '$2', want '$3'"; fi; }
check_inv "inverting the four edits on the native reference gives back the committed netlist byte for byte" "$(sed -n 1p <<<"${out}")" inverse
check_inv "a straight-bar card stays b=0 with no ps in the native dialect" "$(sed -n 2p <<<"${out}")" straight
check_inv "the committed and straight-bar native references differ in the three resistor cards and nothing else" "$(sed -n 3p <<<"${out}")" three
check_inv "the pnpMPA spelling is the symbol's own arithmetic: 1u*2u is 2p, (1u+2u)*2 is 6u" "$(sed -n 4p <<<"${out}")" spelling
# ---- what the script refuses -------------------------------------------------------------------
sed 's/^Xx1 vdd vss fb sns1 sns2 vref bandgap_core/Xx1 vdd vss fb sns1 sns2 vref bandgap_other/' "${netlist}" > "${tmp}/callee.spice"
expect "an X card calling a subcircuit the file does not define is refused (exit 2)" 2 "neither a device class nor a subcircuit" -- "${tmp}/callee.spice"
sed 's/a={ 1u \* 2u }/a={ 1u * 3u }/' "${netlist}" > "${tmp}/expr.spice"
expect "a pnpMPA area spelled some other way is refused (exit 2)" 2 "not one of a={ 1u * 2u }" -- "${tmp}/expr.spice"
sed 's/ p={ ( 1u + 2u ) \* 2 }//' "${netlist}" > "${tmp}/noperim.spice"
expect "a pnpMPA card without its perimeter is refused (exit 2)" 2 "must state both its area" -- "${tmp}/noperim.spice"
sed 's/^XR2 /R2 /' "${netlist}" > "${tmp}/native.spice"
expect "a device card already in the native dialect is refused (exit 2)" 2 "already in the native dialect" -- "${tmp}/native.spice"
grep -v '^\*\*\.subckt bandgap_top ' "${netlist}" > "${tmp}/notop.spice"
expect "a netlist without exactly one top block is refused (exit 2)" 2 "want exactly one" -- "${tmp}/notop.spice"
expect "a netlist that cannot be read is refused (exit 2)" 2 "cannot read" -- "${tmp}/absent.spice"

# ---- the committed reports ---------------------------------------------------------------------
cat > "${tmp}/straight.json" <<'JSON'
{"counts":{"devices":{"layout":20,"matched":15,"reference":20},"nets":{"layout":13,"matched":6,"reference":15},"pins":{"layout":0,"matched":0,"reference":3}},"mismatches":[{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":1.0},"reference_parameters":{"A":2.0,"P":6.0,"m":1.0}},"device":{"class":"pnpMPA","layout":"15","reference":"X1.3"}},{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":8.0},"reference_parameters":{"A":2.0,"P":6.0,"m":8.0}},"device":{"class":"pnpMPA","layout":"17","reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"18","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"19","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rhigh","layout":"20","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.1"}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"RHIGH","layout":null,"reference":"X3.PU"}}],"status":"mismatch"}
JSON
cat > "${tmp}/perturbed.json" <<'JSON'
{"counts":{"devices":{"layout":20,"matched":15,"reference":20},"nets":{"layout":13,"matched":8,"reference":15},"pins":{"layout":0,"matched":0,"reference":3}},"mismatches":[{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":1.0},"reference_parameters":{"A":2.0,"P":6.0,"m":1.0}},"device":{"class":"pnpMPA","layout":"15","reference":"X1.3"}},{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":8.0},"reference_parameters":{"A":2.0,"P":6.0,"m":8.0}},"device":{"class":"pnpMPA","layout":"17","reference":"X1.2"}},{"category":"device.connectivity","details":{"layout_parameters":{"b":5.0,"l":12.048,"m":1.0,"ps":0.4,"w":2.0},"reference_parameters":{"b":5.0,"l":12.048,"m":1.0,"ps":0.4,"w":2.0}},"device":{"class":"rppd","layout":"19","reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"18","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rhigh","layout":"20","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.1"}},{"category":"device.unmatched","details":null,"device":{"class":"RHIGH","layout":null,"reference":"X3.PU"}}],"status":"mismatch"}
JSON
out="$(python3 -I - "${root}" "${tmp}" <<'PY'
import copy, hashlib, json, os, sys
from collections import Counter
root, tmp = sys.argv[1:3]
RESISTORS = {"18": ("rppd", "X1.1"), "19": ("rppd", "X1.2"), "20": ("rhigh", "X3.PU")}   # R1, R2, RPU
PARAMS = ("b", "l", "m", "ps", "w")            # the runset's equal_parameters set for rppd / rhigh
KNOWN = {"device.unmatched", "device.connectivity", "net.unmatched", "pin.unmatched"}
RUNSET = "sha256:0d91cb6e4c4aba974ffb07175614c183faab1cb8c6b7fab483e38d3cfcb5df5c"


def sha256(rel):
    with open(os.path.join(root, rel), "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def pairing(report):
    """Why `report` does not show R1, R2 and RPU paired with equal parameters; empty when it does."""
    problems = []
    rows = report["mismatches"]
    for m in rows:
        dev = m.get("device") or {}
        if m["category"] == "device.unmatched" and (dev.get("class") or "").lower() in ("rppd", "rhigh"):
            problems.append("device.unmatched layout %s / reference %s (%s)" % (dev.get("layout"), dev.get("reference"), dev["class"]))
    paired = {m["device"]["layout"]: m for m in rows
              if m["category"] == "device.connectivity" and m["device"]["class"].lower() in ("rppd", "rhigh")}
    for lid in sorted(RESISTORS):
        cls, ref = RESISTORS[lid]
        m = paired.get(lid)
        if m is None:
            problems.append("layout device %s (%s) is not paired" % (lid, cls))
            continue
        if (m["device"]["class"], m["device"]["reference"]) != (cls, ref):
            problems.append("layout device %s is paired with %s (%s), not %s" % (lid, m["device"]["reference"], m["device"]["class"], ref))
        lp = (m.get("details") or {}).get("layout_parameters") or {}
        rp = (m.get("details") or {}).get("reference_parameters") or {}
        if sorted(lp) != sorted(PARAMS) or sorted(rp) != sorted(PARAMS):
            problems.append("device %s is compared on %s against %s, not %s" % (lid, sorted(lp), sorted(rp), sorted(PARAMS)))
        elif any(lp[k] != rp[k] for k in PARAMS):
            problems.append("device %s parameters differ: %s against %s" % (lid, lp, rp))
    other = sorted({m["category"] for m in rows} - KNOWN)
    if other:
        problems.append("finding categories outside the four attributed ones: %s" % other)
    return problems


native = json.load(open(os.path.join(root, "layout/lvs/top-native.json")))
cited = json.load(open(os.path.join(root, "layout/lvs/top.json")))
gds = "layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds"
nref = "layout/lvs/reference/bandgap_top.native.spice"
nl = "design/sg13cmos5l/netlist/bandgap_top.spice"

print("pairing" if not pairing(native) else "pairing: " + "; ".join(pairing(native)))
conn = sorted(m["device"]["layout"] for m in native["mismatches"] if m["category"] == "device.connectivity")
print("paired4" if conn == ["17", "18", "19", "20"] and native["counts"]["devices"] == {"layout": 20, "reference": 20, "matched": 16} else "paired4 off: %r %r" % (conn, native["counts"]["devices"]))
cats = dict(Counter(m["category"] for m in native["mismatches"]))
print("findings" if (native["status"], native["engine"]) == ("mismatch", "klayout-runset") and cats == {
    "device.connectivity": 4, "net.unmatched": 7, "pin.unmatched": 3} else "findings off: %r %r" % (native["status"], cats))
print("stream" if (native["layout"]["path"] == gds and native["environment"]["layout_sha256"] == sha256(gds)
                  and native["provenance"]["input"]["content_hash"] == "sha256:" + sha256(gds)
                  and cited["environment"]["layout_sha256"] == sha256(gds)) else "stream off")
print("binding" if (native["reference"] == nref and native["environment"]["reference_sha256"] == sha256(nref)
                   and cited["reference"] == nl and cited["environment"]["reference_sha256"] == sha256(nl)) else "binding off")
print("pin" if (native["provenance"]["klt_version"] == "0.10.0" == cited["provenance"]["klt_version"]
               and native["provenance"]["deck"]["content_hash"] == RUNSET == cited["provenance"]["deck"]["content_hash"]) else "pin off")
six = pairing(cited)
unmatched = lambda problems: sorted(p for p in problems if p.startswith("device.unmatched"))
print("cited" if len(unmatched(six)) == 6 else "cited off: %r" % six)

for name, want_rows in (("straight", ["layout 18 / reference None (rppd)", "layout 19 / reference None (rppd)",
                                      "layout 20 / reference None (rhigh)", "layout None / reference X1.1 (RPPD)",
                                      "layout None / reference X1.2 (RPPD)", "layout None / reference X3.PU (RHIGH)"]),
                        ("perturbed", ["layout 18 / reference None (rppd)", "layout 20 / reference None (rhigh)",
                                       "layout None / reference X1.1 (RPPD)", "layout None / reference X3.PU (RHIGH)"])):
    problems = pairing(json.load(open(os.path.join(tmp, name + ".json"))))
    rows = sorted(p[len("device.unmatched "):] for p in unmatched(problems))
    print(name if rows == sorted(want_rows) else name + " off: %r" % problems)

moved = copy.deepcopy(native)
row = next(m for m in moved["mismatches"] if m["category"] == "device.connectivity" and m["device"]["layout"] == "18")
row["details"]["reference_parameters"]["l"] = 38.029
print("moved" if pairing(moved) == ["device 18 parameters differ: %s against %s" % (
    row["details"]["layout_parameters"], row["details"]["reference_parameters"])] else "moved off: %r" % pairing(moved))
dropped = copy.deepcopy(native)
dropped["mismatches"] = [m for m in dropped["mismatches"] if not (m["category"] == "device.connectivity" and m["device"]["layout"] == "20")]
print("dropped" if pairing(dropped) == ["layout device 20 (rhigh) is not paired"] else "dropped off: %r" % pairing(dropped))
PY
)"
want="$(printf 'pairing\npaired4\nfindings\nstream\nbinding\npin\ncited\nstraight\nperturbed\nmoved\ndropped')"
n=0
while IFS= read -r line; do n=$((n + 1)); label="$(sed -n "${n}p" <<'LABELS'
top-native.json: R1, R2 and RPU are paired, each with identical w l ps b m on both sides, and no resistor is unmatched
  ... the four paired-but-differing devices are the m=8 pnpMPA and the three resistors: 16 of 20 matched, 20 on the reference
  ... 14 findings under the klayout-runset engine: 4 device.connectivity, 7 net.unmatched, 3 pin.unmatched, nothing else
both reports are on the committed stream: the path, the environment hash and the input hash are the top GDS's sha256
each report's reference is the file it names: the native reference for the diagnostic, the item-1 netlist for the cited route
both reports ran at klt 0.10.0 under the pinned runset (sha256:0d91cb6e...)
the cited top.json still carries the six resistor device.unmatched rows the diagnostic exists for (klayout-tools#9437)
negative control: the straight-bar reference leaves all three resistors unmatched on both sides
negative control: R1 moved 1 nm in l leaves 18 / X1.1 unmatched, and takes RPU with it
negative control: a paired R1 whose reference l differs is reported as a parameter difference
negative control: a report that no longer pairs RPU is reported as not paired
LABELS
)"; check_inv "${label}" "${line}" "$(sed -n "${n}p" <<<"${want}")"; done <<<"${out}"

exit "${fails}"
