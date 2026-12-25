#!/usr/bin/env bash
# Offline test for sim/tools/stability.py (issue #319): the loop is opened at the same three
# driver terminals on the committed schematic and extracted netlists, and the verdict rules
# classify as documented. Needs only bash, python3 and patch. Run: bash sim/tests/test-stability.sh
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../runner-lib.sh
source "${root}/sim/runner-lib.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
cm5_stage_dut test-stability "${root}" "${work}"
python3 -I - "${root}" "${CM5_DUT}" <<'PY'
import json, sys
from pathlib import Path

root, staged = Path(sys.argv[1]), Path(sys.argv[2])
sys.path.insert(0, str(root / "sim/tools"))
import stability as s

fails = []
def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)

bench = json.load(open(root / "sim/closed-loop-stability/bench.json"))

opened = s.open_schematic(staged.read_text())
check("schematic: the amplifier drives `drive`",
      "Xx2 sns2 sns1 vss drive vdd bandgap_amp" in opened)
check("schematic: core and startup stay on fb",
      "Xx1 vdd vss fb sns1 sns2 vref bandgap_core" in opened
      and "Xx3 vdd vss sns1 fb bandgap_startup" in opened)

source = (root / bench["extracted_netlist"]).read_text()
opened = s.open_extracted(source)
def on(net):
    return sorted(t[0] for t in (l.split() for l in opened.splitlines())
                  if t and t[0].startswith("X$") and net in t[1:5])
changed = [(a.split(), b.split()) for a, b in zip(source.splitlines(), opened.splitlines()) if a != b]
check("extracted: three device cards and the header change", len(changed) == 4)
check("extracted: `drive` has the two output drains and the tail gate", len(on("drive")) == 3)
check("extracted: fb keeps three mirror gates and the startup drain", len(on("fb")) == 4)
for bad in (source.replace(" d1 fb ", " d9 fb "), source.replace("tail fb", "tail fbx")):
    try:
        s.open_extracted(bad)
        check("extracted: a missing driver is refused", False)
    except ValueError:
        check("extracted: a missing driver is refused", True)

ac = lambda **m: s.ac_verdict(m, {})
one = dict(crossover_hz=1e6, gain_above_crossover_db=0.0)
check("ac: one crossing, positive margin", ac(phase_margin_deg=45.0, **one) == ("1", "stable"))
check("ac: one crossing, negative margin", ac(phase_margin_deg=-69.0, **one) == ("1", "unstable"))
check("ac: a second crossing is reported, not graded",
      ac(crossover_hz=1e6, gain_above_crossover_db=3.0, phase_margin_deg=45.0)
      == (">=2", "undetermined"))
check("ac: no crossing is reported", s.ac_verdict(
    {"crossover_hz": None},
    {"crossover_hz": ["[tian_metric_unavailable] (no_falling_crossing)"]}) == ("0", "undetermined"))
check("ac: a failed run is not a crossing count",
      s.ac_verdict({"crossover_hz": None}, {}) == (None, "undetermined"))

rules = bench["verdict_rules"]
tran = lambda e, l: s.tran_verdict({"early_pp_v": e, "late_pp_v": l}, rules)
check("tran: decay", tran(1e-6, 1e-8) == "stable")
check("tran: growth", tran(1e-6, 1e-5) == "unstable")
check("tran: sustained oscillation", tran(1.0, 1.0) == "unstable")
check("tran: neither", tran(1e-6, 8e-7) == "undetermined")
check("tran: missing", tran(None, None) == "undetermined")

# Every committed record re-derives from its envelopes.
for path in sorted((root / "sim/closed-loop-stability/records").glob("*.json")):
    rec = json.load(open(path))
    env = {k: s.points(json.load(open(root / v["file"]))) for k, v in rec["envelopes"].items()}
    rows = s.reduce_points(env["ac"], env["tran"], env.get("tran_half"), rec["verdict_rules"])
    check("%s re-derives from its envelopes" % path.name,
          rows == rec["points"] and s.summarise(rows) == rec["summary"])
    check("%s covers %s" % (path.name, "1 point" if rec["dut"] == "control" else "45 points"),
          len(rows) == (1 if rec["dut"] == "control" else 45))

print("%d failure(s)" % len(fails))
sys.exit(1 if fails else 0)
PY
