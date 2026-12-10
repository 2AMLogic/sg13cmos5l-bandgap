#!/usr/bin/env bash
# Offline validation of the LVS measurement in decision record 0027 (issue #291).
# The frozen diagnostic uses the item-1 netlist directly with the klayout-tools
# #9437 fix. The cited top report was run with the released 0.10.0 pin against
# the reference layout/lvs/run-lvs.sh stages from that netlist, R1, R2 and RPU's
# body terminal tied to vss (decision record 0028, issue #290). At that pin RPU
# pairs and R1 and R2 stay unmatched: the reference has lost the pnpMPA their
# emitter nets touch (#9437). sim/tests/test-lvs-substrate-tie.sh owns the tie.
#
# The straight-bar and 1 nm perturbation controls are device rows from scratch
# runs on the same stream and runset, using klt 0.10.0 and native SPICE cards.
set -eu
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

# The cited report's reference, staged the way the runner stages it.
python3 -I "${root}/layout/lvs/tools/lvs_derive.py" reference \
    --source "${root}/design/sg13cmos5l/netlist/bandgap_top.spice" \
    --out "${tmp}/bandgap_top.reference.spice" > "${tmp}/staged.json"

# ---- the committed reports ---------------------------------------------------------------------
cat > "${tmp}/straight.json" <<'JSON'
{"counts":{"devices":{"layout":20,"matched":15,"reference":20},"nets":{"layout":13,"matched":6,"reference":15},"pins":{"layout":0,"matched":0,"reference":3}},"mismatches":[{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":1.0},"reference_parameters":{"A":2.0,"P":6.0,"m":1.0}},"device":{"class":"pnpMPA","layout":"15","reference":"X1.3"}},{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":8.0},"reference_parameters":{"A":2.0,"P":6.0,"m":8.0}},"device":{"class":"pnpMPA","layout":"17","reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"18","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"19","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rhigh","layout":"20","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.1"}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"RHIGH","layout":null,"reference":"X3.PU"}}],"status":"mismatch"}
JSON
cat > "${tmp}/perturbed.json" <<'JSON'
{"counts":{"devices":{"layout":20,"matched":15,"reference":20},"nets":{"layout":13,"matched":8,"reference":15},"pins":{"layout":0,"matched":0,"reference":3}},"mismatches":[{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":1.0},"reference_parameters":{"A":2.0,"P":6.0,"m":1.0}},"device":{"class":"pnpMPA","layout":"15","reference":"X1.3"}},{"category":"device.connectivity","details":{"layout_parameters":{"A":2.0,"P":6.0,"m":8.0},"reference_parameters":{"A":2.0,"P":6.0,"m":8.0}},"device":{"class":"pnpMPA","layout":"17","reference":"X1.2"}},{"category":"device.connectivity","details":{"layout_parameters":{"b":5.0,"l":12.048,"m":1.0,"ps":0.4,"w":2.0},"reference_parameters":{"b":5.0,"l":12.048,"m":1.0,"ps":0.4,"w":2.0}},"device":{"class":"rppd","layout":"19","reference":"X1.2"}},{"category":"device.unmatched","details":null,"device":{"class":"rppd","layout":"18","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"rhigh","layout":"20","reference":null}},{"category":"device.unmatched","details":null,"device":{"class":"RPPD","layout":null,"reference":"X1.1"}},{"category":"device.unmatched","details":null,"device":{"class":"RHIGH","layout":null,"reference":"X3.PU"}}],"status":"mismatch"}
JSON
if ! out="$(python3 -I - "${root}" "${tmp}" <<'PY'
import copy, hashlib, json, os, sys
from collections import Counter
root, tmp = sys.argv[1:3]
RESISTORS = {  # layout ID: (device class, item-1 instance)
    "18": ("rppd", "X1.XR1"),
    "19": ("rppd", "X1.XR2"),
    "20": ("rhigh", "X3.XRPU"),
}
CONVERSION_FIX = "c506347f762cd7c81e404d68ed021f5ec78d0458"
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


diagnostic = json.load(open(os.path.join(root, "layout/lvs/diagnostics/top-9437.json")))
cited = json.load(open(os.path.join(root, "layout/lvs/top.json")))
gds = "layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds"
nl = "design/sg13cmos5l/netlist/bandgap_top.spice"

print("pairing" if not pairing(diagnostic) else "pairing: " + "; ".join(pairing(diagnostic)))
conn = sorted(m["device"]["layout"] for m in diagnostic["mismatches"] if m["category"] == "device.connectivity")
print("paired4" if conn == ["17", "18", "19", "20"] and diagnostic["counts"]["devices"] == {"layout": 20, "reference": 20, "matched": 16} else "paired4 off: %r %r" % (conn, diagnostic["counts"]["devices"]))
cats = dict(Counter(m["category"] for m in diagnostic["mismatches"]))
print("findings" if (diagnostic["status"], diagnostic["engine"]) == ("mismatch", "klayout-runset") and cats == {
    "device.connectivity": 4, "net.unmatched": 7, "pin.unmatched": 3} else "findings off: %r %r" % (diagnostic["status"], cats))
print("stream" if (diagnostic["layout"]["path"] == gds and diagnostic["environment"]["layout_sha256"] == sha256(gds)
                  and diagnostic["provenance"]["input"]["content_hash"] == "sha256:" + sha256(gds)
                  and cited["environment"]["layout_sha256"] == sha256(gds)) else "stream off")
netlist_sha = sha256(nl)
staged = json.load(open(os.path.join(tmp, "staged.json")))
STAGED = "sim/build/lvs/bandgap_top.reference.spice"  # what layout/lvs/run-lvs.sh stages and the top request names
print("binding" if (diagnostic["reference"] == nl and diagnostic["environment"]["reference_sha256"] == netlist_sha
                    and staged["source_sha256"] == netlist_sha
                    and cited["reference"] == STAGED
                    and cited["environment"]["reference_sha256"] == staged["reference_sha256"])
      else "binding off")
print("pin" if (diagnostic["provenance"]["klt_git_commit"] == CONVERSION_FIX
               and diagnostic["reference_conversion"]["form"] == "subckt-call"
               and diagnostic["reference_conversion"]["native_cards"] is True
               and cited["provenance"]["klt_version"] == "0.10.0"
               and diagnostic["provenance"]["deck"]["content_hash"] == RUNSET == cited["provenance"]["deck"]["content_hash"]) else "pin off")
six = pairing(cited)
unmatched = lambda problems: sorted(p for p in problems if p.startswith("device.unmatched"))
want_cited = ["layout 18 / reference None (rppd)", "layout 19 / reference None (rppd)",
              "layout None / reference X1.1 (RPPD)", "layout None / reference X1.2 (RPPD)"]
rows = sorted(p[len("device.unmatched "):] for p in unmatched(six))
print("cited" if rows == sorted(want_cited) else "cited off: %r" % six)

for name, want_rows in (("straight", ["layout 18 / reference None (rppd)", "layout 19 / reference None (rppd)",
                                      "layout 20 / reference None (rhigh)", "layout None / reference X1.1 (RPPD)",
                                      "layout None / reference X1.2 (RPPD)", "layout None / reference X3.PU (RHIGH)"]),
                        ("perturbed", ["layout 18 / reference None (rppd)", "layout 20 / reference None (rhigh)",
                                       "layout None / reference X1.1 (RPPD)", "layout None / reference X3.PU (RHIGH)"])):
    # The older control reports name native SPICE cards rather than xschem instances.
    problems = pairing(json.load(open(os.path.join(tmp, name + ".json"))))
    rows = sorted(p[len("device.unmatched "):] for p in unmatched(problems))
    print(name if rows == sorted(want_rows) else name + " off: %r" % problems)

moved = copy.deepcopy(diagnostic)
row = next(m for m in moved["mismatches"] if m["category"] == "device.connectivity" and m["device"]["layout"] == "18")
row["details"]["reference_parameters"]["l"] = 38.029
print("moved" if pairing(moved) == ["device 18 parameters differ: %s against %s" % (
    row["details"]["layout_parameters"], row["details"]["reference_parameters"])] else "moved off: %r" % pairing(moved))
dropped = copy.deepcopy(diagnostic)
dropped["mismatches"] = [m for m in dropped["mismatches"] if not (m["category"] == "device.connectivity" and m["device"]["layout"] == "20")]
print("dropped" if pairing(dropped) == ["layout device 20 (rhigh) is not paired"] else "dropped off: %r" % pairing(dropped))
PY
)"; then
  echo "FAIL LVS report validation did not complete" >&2
  exit 1
fi

expected=(pairing paired4 findings stream binding pin cited straight perturbed moved dropped)
mapfile -t results <<< "${out}"
mapfile -t labels <<'LABELS'
top-9437.json: R1, R2 and RPU are paired, each with identical w l ps b m on both sides, and no resistor is unmatched
  ... the four paired-but-differing devices are the m=8 pnpMPA and the three resistors: 16 of 20 matched, 20 on the reference
  ... 14 findings under the klayout-runset engine: 4 device.connectivity, 7 net.unmatched, 3 pin.unmatched, nothing else
both reports are on the committed stream: the path, the environment hash and the input hash are the top GDS's sha256
the diagnostic binds to the committed item-1 netlist and the cited report to the reference staged from it, by path and SHA-256
the diagnostic uses the #9437 conversion fix, and the cited report uses klt 0.10.0 under the same pinned runset
the cited top.json still carries the four resistor device.unmatched rows on R1 and R2 that the diagnostic exists for (klayout-tools#9437)
negative control: the straight-bar reference leaves all three resistors unmatched on both sides
negative control: R1 moved 1 nm in l leaves 18 / X1.1 unmatched, and takes RPU with it
negative control: a paired R1 whose reference l differs is reported as a parameter difference
negative control: a report that no longer pairs RPU is reported as not paired
LABELS

if (( ${#results[@]} != ${#expected[@]} )); then
  printf 'FAIL LVS report validation emitted %d results, expected %d\n' "${#results[@]}" "${#expected[@]}" >&2
  exit 1
fi
status=0
for i in "${!expected[@]}"; do
  if [[ "${results[i]}" == "${expected[i]}" ]]; then
    printf 'PASS %s\n' "${labels[i]}"
  else
    printf 'FAIL %s: %s\n' "${labels[i]}" "${results[i]}"
    status=1
  fi
done
exit "${status}"
