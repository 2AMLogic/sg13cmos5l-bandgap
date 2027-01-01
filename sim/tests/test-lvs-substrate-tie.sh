#!/usr/bin/env bash
# Offline validation of the top-cell LVS substrate tie (decision record 0028, issue #290)
# and of the cited report's `match` (issue #36, decision record 0029).
# Needs only bash and python3: no PDK, no klt.
#
# On the committed files:
#   1. layout/lvs/tools/lvs_derive.py reference, run on the item-1 netlist, writes a copy that
#      differs in exactly three tokens -- the body terminal of XR2, XR1 and XRPU, `sub!` -> `vss`
#      -- and in nothing else, and reports the item-1 file's SHA-256 beside the copy's.
#   2. Every top report that carries the tie binds its reference by path and SHA-256: the cited
#      layout/lvs/top.json (klt 0.10.9) and layout/lvs/diagnostics/top-9437-tied.json (the
#      klayout-tools #9437 fix) name the staged path and the derived copy's SHA-256; the untied
#      control top-9437.json names the item-1 file and its SHA-256. The two diagnostics were run
#      on the pre-#36 stream, whose bytes are preserved under sim/pex-bandgap-top/superseded/.
#   3. The request surface: requests/top.json names the staged path and nothing `klt lvs` would
#      reject as unknown, run-lvs.sh stages it from the item-1 netlist under the gitignored
#      sim/build/ at the cited report's own pin, and the three leaf requests name their item-1
#      netlists directly.
#   4. The measurement: the untied control has `X1.SUB!` and `X3.SUB!` with no counterpart; the
#      tied reference pairs all 20 devices and 13 nets and leaves only the three strict-port
#      findings klayout-tools#9438 owns. The cited report, on the committed stream with its
#      ports named on the runset's text layer, is `match`: 20 of 20 devices, 13 of 13 nets, 3 of
#      3 pins, vdd, vss and vref each paired by name, no power-connectivity mismatch.
#
# Negative controls, all on scratch copies under a temp dir:
#   - the report validators refuse the untied control read as tied, a tied report with the
#     substrate row put back, a cited report re-pointed at the bare item-1 netlist, a cited
#     report whose `match` is withdrawn, whose pin rows are gone, or whose VSS pairing is;
#   - the derivation refuses changes to the three resistors or their path to the top's vss,
#     including continued cards and extra or nested calls, with a named reason and nothing written.
#
# Run: bash sim/tests/test-lvs-substrate-tie.sh
set -eu
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

if ! out="$(python3 -I - "${root}" "${tmp}" <<'PY'
import copy
import hashlib
import json
import os
import re
import subprocess
import sys
from collections import Counter

root, tmp = sys.argv[1:3]
path = lambda rel: os.path.join(root, rel)
load = lambda rel: json.load(open(path(rel)))
NL = "design/sg13cmos5l/netlist/bandgap_top.spice"
STAGED = "sim/build/lvs/bandgap_top.reference.spice"
# The item-1 netlist the diagnostics measured, preserved since decision record 0030 restated it.
MEASURED_NL = "sim/pex-bandgap-top/superseded/10fb13281939-bandgap_top.spice"
TOOL = path("layout/lvs/tools/lvs_derive.py")
CITED, UNTIED, TIED = "layout/lvs/top.json", "layout/lvs/diagnostics/top-9437.json", "layout/lvs/diagnostics/top-9437-tied.json"
GDS = "layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds"
SUPERSEDED = "sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds"  # the diagnostics' stream, preserved (issue #36)
PIN = "0.10.9"                                                              # the cited report's release, = run-lvs.sh KLT_PIN
FIX = "c506347f762cd7c81e404d68ed021f5ec78d0458"
RUNSET = "sha256:0d91cb6e4c4aba974ffb07175614c183faab1cb8c6b7fab483e38d3cfcb5df5c"
TIES = [("bandgap_core", "XR2", "sub!", "vss", ["Xx1"]),
        ("bandgap_core", "XR1", "sub!", "vss", ["Xx1"]),
        ("bandgap_startup", "XRPU", "sub!", "vss", ["Xx3"])]

def sha256(data):
    return hashlib.sha256(data).hexdigest()

def derive(source, out):
    """(exit, parsed stdout or None, stderr) of one derivation."""
    r = subprocess.run([sys.executable, "-I", TOOL, "reference", "--source", source, "--out", out],
                       capture_output=True, text=True)
    try:
        summary = json.loads(r.stdout)
    except ValueError:
        summary = None
    return r.returncode, summary, r.stderr.strip()

out = []
def emit(name, problems):
    out.append(name if not problems else "%s off: %s" % (name, "; ".join(problems)))

# ---- 1. the derivation ---------------------------------------------------------------------------
source = open(path(NL), "rb").read()
staged_out = os.path.join(tmp, "reference.spice")
rc, summary, err = derive(path(NL), staged_out)
problems = []
if rc != 0 or summary is None:
    problems.append("exit %d: %s" % (rc, err))
else:
    staged = open(staged_out, "rb").read()
    a, b = source.decode().split("\n"), staged.decode().split("\n")
    if len(a) != len(b):
        problems.append("%d lines become %d" % (len(a), len(b)))
    changed = [(i + 1, x.split(), y.split()) for i, (x, y) in enumerate(zip(a, b)) if x != y]
    if sorted(c[2][0] for c in changed) != sorted(t[1] for t in TIES):
        problems.append("the changed cards are %r" % [c[2][0] for c in changed])
    for line, x, y in changed:
        if len(x) != len(y) or [p.lower() for p, q in zip(x, y) if p != q] != ["sub!"] or [q for p, q in zip(x, y) if p != q] != ["vss"]:
            problems.append("line %d differs by more than its body terminal: %r -> %r" % (line, x, y))
    if len(staged) != len(source) - len(TIES) * (len("sub!") - len("vss")):
        problems.append("%d bytes become %d" % (len(source), len(staged)))
    if re.search(r"(?im)^[^*].*(?<!\S)sub!(?!\S)", staged.decode()):
        problems.append("`sub!` survives on a card")
    got = [(t["circuit"], t["instance"], t["from"], t["to"], t["through"]) for t in summary["ties"]]
    if got != list(TIES):
        problems.append("summary ties %r" % got)
    if sorted(t["line"] for t in summary["ties"]) != sorted(c[0] for c in changed):
        problems.append("summary lines %r against the diff's %r" % (sorted(t["line"] for t in summary["ties"]), sorted(c[0] for c in changed)))
    if (summary["source_sha256"], summary["reference_sha256"]) != (sha256(source), sha256(staged)):
        problems.append("summary hashes are not the item-1 file's and the copy's")
    if (summary["top"], summary["top_pins"]) != ("bandgap_top", ["vdd", "vss", "vref"]):
        problems.append("summary top %r %r" % (summary["top"], summary["top_pins"]))
emit("derive", problems)

# An inline comment can mention a net or model without changing the card. Preserve
# its bytes and report every real top-level instance that supplies the leaf's vss.
startup = "Xx3 vdd vss sns1 fb bandgap_startup"
def commented_calls(data):
    return data.replace(startup, startup + " ; first\n" + startup.replace("Xx3", "Xsecond") + " $ second").replace(
        "b=31\n", "b=31 ; sub! in a comment\n")

commented_src = os.path.join(tmp, "commented.spice")
commented_out = os.path.join(tmp, "commented.out")
with open(commented_src, "w") as fh:
    fh.write(commented_calls(source.decode()))
rc_c, summary_c, err_c = derive(commented_src, commented_out)
problems = []
if rc_c != 0 or summary_c is None:
    problems.append("exit %d: %s" % (rc_c, err_c))
else:
    through = [t["through"] for t in summary_c["ties"] if t["instance"] == "XRPU"]
    if through != [["Xx3", "Xsecond"]]:
        problems.append("XRPU reached through %r" % through)
    if open(commented_out, "rb").read() != commented_calls(staged.decode()).encode():
        problems.append("the derived copy changed more than the three body terminals")
emit("commented", problems)

# ---- 2. what the committed reports bind their reference to -----------------------------------------
cited, untied, tied = load(CITED), load(UNTIED), load(TIED)

def binding_problems(reports, ref_sha, old_ref_sha, old_nl_sha):
    """Which of `reports` (name, report) does not record the reference it should."""
    p = []
    for name, report, want_path, want_sha in (("cited", reports[0], STAGED, ref_sha),
                                              ("tied", reports[1], STAGED, old_ref_sha),
                                              ("untied", reports[2], NL, old_nl_sha)):
        if (report["reference"], report["environment"]["reference_sha256"]) != (want_path, want_sha):
            p.append("%s records %r %s" % (name, report["reference"], report["environment"]["reference_sha256"][:12]))
    return p

rc_old, old, _ = derive(path(MEASURED_NL), os.path.join(tmp, "measured.spice"))
if rc == 0 and summary is not None and rc_old == 0 and old is not None:
    emit("binding", binding_problems((cited, tied, untied), summary["reference_sha256"],
                                     old["reference_sha256"], old["source_sha256"]))
else:
    emit("binding", ["no derivation to bind to"])

# ---- 3. the request surface ---------------------------------------------------------------------------
request = load("layout/lvs/requests/top.json")
runner = open(path("layout/lvs/run-lvs.sh")).read()
problems = []
if request["reference"]["netlist"] != STAGED:
    problems.append("requests/top.json names %r" % request["reference"]["netlist"])
if "_comment" in request:
    problems.append("requests/top.json carries a _comment field, which `klt lvs` rejects as unknown at the cited pin")
if 'KLT_PIN="%s"' % PIN not in runner:
    problems.append("run-lvs.sh does not pin klt %s, the cited report's own release" % PIN)
for needle in ('TOP_SOURCE="%s"' % NL, 'TOP_REFERENCE="%s"' % STAGED, '--source "${TOP_SOURCE}" --out "${TOP_REFERENCE}"',
               "tools/lvs_derive.py\" reference"):
    if needle not in runner:
        problems.append("run-lvs.sh no longer carries %r" % needle)
call, loop = runner.find("\nstage_top_reference\n"), runner.find("for cell in \"${CELLS[@]}\"")
if not 0 <= call < loop:
    problems.append("run-lvs.sh does not stage the reference before the cell loop")
if "sim/build/" not in [line.strip() for line in open(path(".gitignore"))]:
    problems.append(".gitignore no longer ignores sim/build/, so the staged reference could be committed")
for cell in ("amp", "core", "startup"):
    leaf = load("layout/lvs/requests/%s.json" % cell)
    if leaf["reference"]["netlist"] != "design/sg13cmos5l/netlist/bandgap_%s.spice" % cell:
        problems.append("requests/%s.json names %r" % (cell, leaf["reference"]["netlist"]))
echoed = [(request["engine"], "klayout-runset"), (request["layout"]["file"], tied["layout"]["path"]),
          (request["layout"]["top"], tied["top"]), (request["reference"]["top"], tied["reference_top"]),
          (request["reference"]["form"], tied["reference_conversion"]["form"]),
          (request["reference"]["deck"], tied["reference_conversion"]["deck"]),
          (request["reference"]["device_map"], tied["reference_conversion"]["device_map"]),
          (request["deck_file"].replace("${PDK_ROOT}", "$PDK_ROOT"), tied["deck_file"])]  # klt's own echo of the token
bad = [a for a, b in echoed if a != b]
if bad:
    problems.append("requests/top.json and top-9437-tied.json disagree on %r" % bad)
emit("surface", problems)

# ---- 4. the measurement ------------------------------------------------------------------------------
def uncounterparted(report):
    """Reference nets the layout has no counterpart for."""
    return sorted(m["net"]["reference"] for m in report["mismatches"]
                  if m["category"] == "net.unmatched" and m.get("net") and m["net"].get("layout") is None)

problems = []
# `X1.E2` is R2's terminal net, left without a counterpart by the same cascade.
if uncounterparted(untied) != ["X1.E2", "X1.SUB!", "X3.SUB!"]:
    problems.append("the control's uncounterparted reference nets are %r" % uncounterparted(untied))
if (untied["counts"]["devices"]["matched"], untied["counts"]["nets"]["matched"]) != (16, 9):
    problems.append("the control matches %d devices and %d nets" % (untied["counts"]["devices"]["matched"], untied["counts"]["nets"]["matched"]))
if sorted(m["device"]["layout"] for m in untied["mismatches"]
          if m["category"] == "device.connectivity" and m["device"]["class"].lower() in ("rppd", "rhigh")) != ["18", "19", "20"]:
    problems.append("the control does not report the three resistors paired with differing connectivity")
emit("control", problems)

def tied_problems(report):
    """Why `report` is not a compare of the tied reference; empty when it is."""
    p = []
    if report["counts"]["devices"] != {"layout": 20, "reference": 20, "matched": 20}:
        p.append("devices %d of %d / %d" % (report["counts"]["devices"]["matched"], report["counts"]["devices"]["layout"], report["counts"]["devices"]["reference"]))
    if report["counts"]["nets"] != {"layout": 13, "reference": 13, "matched": 13}:
        p.append("nets %d of %d / %d" % (report["counts"]["nets"]["matched"], report["counts"]["nets"]["layout"], report["counts"]["nets"]["reference"]))
    cats = dict(Counter(m["category"] for m in report["mismatches"]))
    if cats != {"pin.unmatched": 3, "port.name_mismatch": 3}:
        p.append("findings %r" % cats)
    if report["category_error_counts"] != {"port.name_mismatch": 3}:
        p.append("errors %r" % report["category_error_counts"])
    if (report["status"], report["engine"]) != ("mismatch", "klayout-runset"):
        p.append("status %r under %r" % (report["status"], report["engine"]))
    sub = [m["description"] for m in report["mismatches"] if "sub!" in json.dumps(m).lower()]
    if sub:
        p.append("a finding still names the substrate net: %r" % sub)
    corr = report["net_correspondence"]
    if len(corr) != 13 or len({c["layout"] for c in corr}) != 13 or len({c["reference"] for c in corr}) != 13:
        p.append("%d net rows" % len(corr))
    if any("sub!" in c["reference"].lower() for c in corr):
        p.append("a net row still names the substrate net")
    if [c for c in corr if c["reference"] == "VSS"] != [{"layout": "\\$1", "reference": "VSS", "pin": False}]:
        p.append("no row pairs the layout's $1 with VSS")
    if any(c["pin"] for c in corr):
        p.append("a net row is a pin")
    return p

problems = tied_problems(tied)
for key in ("klt_git_commit", "klt_reinstall_spec"):
    if tied["provenance"][key] != untied["provenance"][key]:
        problems.append("%s differs from the control's" % key)
if tied["provenance"]["klt_git_commit"] != FIX:
    problems.append("klt_git_commit %r" % tied["provenance"]["klt_git_commit"])
if tied["reference_conversion"] != untied["reference_conversion"]:
    problems.append("reference_conversion differs from the control's")
if tied["reference_conversion"].get("native_cards") is not True:
    problems.append("the native-card conversion did not run")
superseded_sha = sha256(open(path(SUPERSEDED), "rb").read())
for name, report in (("tied", tied), ("untied", untied)):
    if report["layout"]["path"] != GDS or not superseded_sha.startswith("eeebb2819201"):
        problems.append("%s did not run at the live path, or the preserved stream is not eeebb281..." % name)
    if report["environment"]["layout_sha256"] != superseded_sha or report["provenance"]["input"]["content_hash"] != "sha256:" + superseded_sha:
        problems.append("%s is not on the preserved pre-#36 stream" % name)
    if report["provenance"]["deck"]["content_hash"] != RUNSET:
        problems.append("%s is not on the pinned runset" % name)
if tied["provenance"]["runset"]["strict_top_port_mode"] is not True:
    problems.append("strict-port mode was off, so the port findings were not looked for")
emit("tied", problems)


def cited_problems(report):
    """Why `report` is not the cited route's `match` of the committed stream -- the tie, the
    port texts and the supply pairing T1 item 11 reads; empty when it is."""
    p = []
    if (report["status"], report["engine"]) != ("match", "klayout-runset"):
        p.append("status %r under %r" % (report["status"], report["engine"]))
    if report["mismatches"] != [] or report["mismatch_count"] != 0 or report["error_count"] != 0:
        p.append("%d findings" % len(report["mismatches"]))
    if report["counts"]["devices"] != {"layout": 20, "reference": 20, "matched": 20}:
        p.append("devices %d of %d / %d" % (report["counts"]["devices"]["matched"], report["counts"]["devices"]["layout"], report["counts"]["devices"]["reference"]))
    if report["counts"]["nets"] != {"layout": 13, "reference": 13, "matched": 13}:
        p.append("nets %d of %d / %d" % (report["counts"]["nets"]["matched"], report["counts"]["nets"]["layout"], report["counts"]["nets"]["reference"]))
    if report["counts"]["pins"] != {"layout": 3, "reference": 3, "matched": 3}:
        p.append("pins %d of %d / %d" % (report["counts"]["pins"]["matched"], report["counts"]["pins"]["layout"], report["counts"]["pins"]["reference"]))
    sub = [m["description"] for m in report["mismatches"] if "sub!" in json.dumps(m).lower()]
    if sub:
        p.append("a finding still names the substrate net: %r" % sub)
    corr = report["net_correspondence"]
    if len(corr) != 13 or len({c["layout"] for c in corr}) != 13 or len({c["reference"] for c in corr}) != 13:
        p.append("%d net rows" % len(corr))
    if any("sub!" in c["reference"].lower() for c in corr):
        p.append("a net row still names the substrate net")
    for layout_name, ref in (("vdd", "VDD"), ("vss", "VSS"), ("vref", "VREF")):
        if [c for c in corr if c["reference"] == ref] != [{"layout": layout_name, "reference": ref, "pin": True}]:
            p.append("no pin row pairs %s with %s by name" % (layout_name, ref))
    if sorted(c["layout"] for c in corr if c["pin"]) != ["vdd", "vref", "vss"]:
        p.append("pin rows %r" % [c["layout"] for c in corr if c["pin"]])
    if report["power_connectivity"]["status"] == "mismatch" or report["power_connectivity"].get("finding_count"):
        p.append("power connectivity %r" % report["power_connectivity"]["status"])
    if report["reference"] != STAGED:
        p.append("reference %r" % report["reference"])
    if report["reference_conversion"].get("native_cards") is not True:
        p.append("the native-card conversion did not run")
    if report["provenance"]["klt_version"] != PIN:
        p.append("klt %r, not the pinned %s" % (report["provenance"]["klt_version"], PIN))
    if report["provenance"]["runset"]["strict_top_port_mode"] is not True:
        p.append("strict-port mode was off, so the ports were not compared by name")
    return p


problems = cited_problems(cited)
gds_sha = sha256(open(path(GDS), "rb").read())
if cited["layout"]["path"] != GDS or cited["environment"]["layout_sha256"] != gds_sha or cited["provenance"]["input"]["content_hash"] != "sha256:" + gds_sha:
    problems.append("cited is not on the committed stream")
if cited["provenance"]["deck"]["content_hash"] != RUNSET:
    problems.append("cited is not on the pinned runset")
emit("cited", problems)

# ---- negative controls: the validators have teeth ---------------------------------------------------
problems = []
missed = tied_problems(untied)
if not any("nets 9 of 13 / 15" in m for m in missed) or not any("X1.SUB!" in m or "substrate" in m for m in missed):
    problems.append("the untied control read as tied: %r" % missed)
back = copy.deepcopy(tied)
back["mismatches"].append(next(m for m in untied["mismatches"] if (m.get("net") or {}).get("reference") == "X1.SUB!"))
back["mismatch_count"] += 1
if not any("substrate" in m for m in tied_problems(back)):
    problems.append("the substrate row put back is not reported: %r" % tied_problems(back))
short = copy.deepcopy(tied)
short["counts"]["devices"]["matched"] = 19
if not any("devices 19 of 20" in m for m in tied_problems(short)):
    problems.append("19 of 20 devices is not reported")
waived = copy.deepcopy(tied)
waived["mismatches"] = [m for m in waived["mismatches"] if m["category"] != "port.name_mismatch"]
waived["category_error_counts"] = {}
if not any("findings" in m for m in tied_problems(waived)):
    problems.append("a report without the three port findings is not reported")
repointed = copy.deepcopy(cited)
repointed["reference"], repointed["environment"]["reference_sha256"] = NL, summary["source_sha256"]
missed = binding_problems((repointed, tied, untied), summary["reference_sha256"],
                          old["reference_sha256"], old["source_sha256"])
if not any(m.startswith("cited records") for m in missed):
    problems.append("a cited report on the bare item-1 netlist reads as staged: %r" % missed)
withdrawn = copy.deepcopy(cited)
withdrawn["status"] = "mismatch"
if not any("status 'mismatch'" in m for m in cited_problems(withdrawn)):
    problems.append("a withdrawn `match` is not reported: %r" % cited_problems(withdrawn))
portless = copy.deepcopy(cited)
for c in portless["net_correspondence"]:
    if c["pin"]:
        c["pin"] = False
portless["counts"]["pins"] = {"layout": 0, "reference": 3, "matched": 0}
missed = cited_problems(portless)
if not any(m.startswith("pins 0 of 0 / 3") for m in missed) or not any(m.startswith("pin rows []") for m in missed):
    problems.append("a cited report without its pin rows is not reported: %r" % missed)
novss = copy.deepcopy(cited)
novss["net_correspondence"] = [c for c in novss["net_correspondence"] if c["reference"] != "VSS"]
missed = cited_problems(novss)
if not any(m == "no pin row pairs vss with VSS by name" for m in missed) or not any(m == "12 net rows" for m in missed):
    problems.append("a cited report whose VSS pairing is gone is not reported: %r" % missed)
renamed = copy.deepcopy(cited)
for c in renamed["net_correspondence"]:
    if c["reference"] == "VDD":
        c["layout"] = "vdda"
if not any(m == "no pin row pairs vdd with VDD by name" for m in cited_problems(renamed)):
    problems.append("a cited report whose VDD row pairs another name is not reported: %r" % cited_problems(renamed))
power = copy.deepcopy(cited)
power["power_connectivity"]["status"] = "mismatch"
if not any(m.startswith("power connectivity 'mismatch'") for m in cited_problems(power)):
    problems.append("a power-connectivity mismatch is not reported: %r" % cited_problems(power))
emit("validators", problems)

# ---- negative controls: the derivation refuses what the tie is not defined on ----------------------
text = source.decode()
extra = "Xextra vdd fb sns1 fb bandgap_startup"
cases = [
    ("already-tied", lambda s: staged.decode(), "BODY_NOT_ON_SOURCE_NET"),
    ("another-card-on-sub", lambda s: s.replace("XMSENSE det sns1 vss vss", "XRX det det sub! rppd ps=0.4u w=2u l=12.048u m=1 b=5\nXMSENSE det sns1 vss vss"), "SOURCE_NET_REMAINS"),
    ("top-passes-another-net", lambda s: s.replace("Xx3 vdd vss sns1 fb bandgap_startup", "Xx3 vdd vssa sns1 fb bandgap_startup"), "TIE_NOT_PASSED"),
    ("leaf-port-gone", lambda s: s.replace(".subckt bandgap_startup vdd vss sns1 fb", ".subckt bandgap_startup vdd sns1 fb"), "TIE_PORT_MISSING"),
    ("top-port-gone", lambda s: s.replace("**.subckt bandgap_top vdd vss vref", "**.subckt bandgap_top vdd vref"), "TIE_PORT_MISSING"),
    ("card-renamed", lambda s: s.replace("XRPU vdd det sub! rhigh", "XRPULL vdd det sub! rhigh"), "INSTANCE_MISSING"),
    ("model-changed", lambda s: s.replace("XRPU vdd det sub! rhigh", "XRPU vdd det sub! rppd"), "MODEL_UNEXPECTED"),
    ("fourth-node", lambda s: s.replace("XRPU vdd det sub! rhigh", "XRPU vdd det det sub! rhigh"), "CARD_UNEXPECTED"),
    ("live-top", lambda s: s.replace("**.subckt bandgap_top vdd vss vref", ".subckt bandgap_top vdd vss vref").replace("**.ends\n", ".ends\n"), "TOP_BLOCK_UNEXPECTED"),
    ("continued-startup", lambda s: s.replace(startup, "Xx3 vdd fb\n+ sns1 vss bandgap_startup"), "CONTINUATION_UNSUPPORTED"),
    ("continued-core", lambda s: s.replace("Xx1 vdd vss fb sns1", "Xx1 vdd fb\n  + sns1 vss"), "CONTINUATION_UNSUPPORTED"),
    ("extra-commented-call", lambda s: s.replace(startup, startup + "\n" + extra + " ; extra load"), "TIE_NOT_PASSED"),
    ("nested-call", lambda s: s.replace("XMTAIL ", "Xextra vdd out in_p in_n bandgap_startup\nXMTAIL "), "CALL_OUTSIDE_TOP"),
    ("after-top", lambda s: s.replace("**.ends\n", "**.ends\n" + extra + "\n"), "CALL_OUTSIDE_TOP"),
    ("wrong-pin-count", lambda s: s.replace(startup, "Xx3 vdd vss fb bandgap_startup"), "CALL_PIN_COUNT"),
    ("non-instance", lambda s: s.replace(startup, startup.replace("Xx3", "Rx3")), "SUBCKT_NOT_INSTANTIATED"),
]
for name, mutate, reason in cases:
    problems = []
    variant = mutate(text)
    if variant == text and name != "already-tied":
        problems.append("the control did not change the netlist")
    src, dst = os.path.join(tmp, name + ".spice"), os.path.join(tmp, name + ".out")
    open(src, "w").write(variant)
    rc_v, _, err_v = derive(src, dst)
    if rc_v != 3 or reason not in err_v:
        problems.append("exit %d, %r" % (rc_v, err_v[:160]))
    if os.path.exists(dst):
        problems.append("a copy was written")
    emit("refuse:" + name, problems)
print("\n".join(out))
PY
)"; then
  echo "FAIL substrate-tie validation did not complete" >&2
  exit 1
fi

expected=(derive commented binding surface control tied cited validators \
  refuse:already-tied refuse:another-card-on-sub refuse:top-passes-another-net refuse:leaf-port-gone \
  refuse:top-port-gone refuse:card-renamed refuse:model-changed refuse:fourth-node refuse:live-top \
  refuse:continued-startup refuse:continued-core refuse:extra-commented-call refuse:nested-call \
  refuse:after-top refuse:wrong-pin-count refuse:non-instance)
mapfile -t results <<< "${out}"
mapfile -t labels <<'LABELS'
the derivation turns the item-1 netlist into a copy that differs in the three resistor body terminals and nothing else, and reports both hashes
every grounded top call is reported and inline comments survive byte for byte
the cited top.json and top-9437-tied.json bind to the staged copy by path and SHA-256, and the untied control to the item-1 netlist
requests/top.json names the staged path and no field `klt lvs` rejects, run-lvs.sh stages it from the item-1 netlist under gitignored sim/build/ at the cited report's klt release, and the leaves name their netlists directly
negative control: the untied top-9437.json leaves X1.SUB! and X3.SUB! with no counterpart, 16 of 20 devices and 9 of 13 nets matched
top-9437-tied.json: 20 of 20 devices and 13 of 13 nets matched, $1 paired with VSS, three port.name_mismatch errors and nothing else, on the preserved pre-#36 stream with the same runset and klt commit as the control
the cited top.json is `match` at klt 0.10.9 on the committed stream: 20 of 20 devices, 13 of 13 nets, 3 of 3 pins, vdd, vss and vref each paired by name, power connectivity not `mismatch`, the staged reference and the pinned runset
negative controls: the validators refuse the untied report read as tied, the substrate row put back, 19 of 20 devices, a report without the port findings, a cited report on the bare netlist, a withdrawn `match`, a report without its pin rows, without its VSS pairing, with VDD paired to another name, and with a power-connectivity mismatch
negative control: a netlist whose resistor bodies are already on vss is refused, nothing written
negative control: another card on sub! is refused
negative control: a top that passes another net to the leaf's vss pin is refused
negative control: a leaf without a vss port is refused
negative control: a top without a vss port is refused
negative control: a renamed resistor card is refused
negative control: a resistor card with another model is refused
negative control: a four-node resistor card is refused
negative control: a netlist without the commented-out top block is refused
negative control: a continued startup call that passes fb on its vss pin is refused
negative control: a continued core call that passes fb on its vss pin is refused
negative control: an extra startup call with a trailing SPICE comment is refused
negative control: a startup call inside the amplifier is refused
negative control: a startup call after the top wrapper is refused
negative control: a startup call with the wrong number of pins is refused
negative control: a non-X card cannot stand in for the startup call
LABELS

if (( ${#results[@]} != ${#expected[@]} )); then
  printf 'FAIL substrate-tie validation emitted %d results, expected %d\n' "${#results[@]}" "${#expected[@]}" >&2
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
