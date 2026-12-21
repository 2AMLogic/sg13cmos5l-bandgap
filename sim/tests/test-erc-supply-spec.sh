#!/usr/bin/env bash
# Offline validation of the T1-item-11 ERC supply evidence (issue #36, decision record 0029):
# the committed supply spec and the committed `klt erc` report beside it. Needs only bash and
# python3: no PDK, no klt -- the live runs are layout/README.md's to reproduce.
#
#   1. The spec declares the two supplies and the three tie populations the stream draws, each
#      tap reaching Metal1 only through a drawn Cont (through: "Cont") -- the join under which
#      every population's missing-contact negative control fails, where the plan-view overlap
#      join the spec was migrated with let all of them pass.
#   2. The report is the run of that spec on the committed top GDS (input and spec hashes),
#      with the curated sg13cmos5l deck named (so the substrate path is evaluated, not disclosed
#      as undecidable), at the release the LVS runner and `klt signoff` are pinned to.
#   3. The measurement: erc_status clean, no finding, vdd and vss each one island of one, the
#      three erc.missing_tie identities and the substrate supply-short check in
#      erc_coverage.checked, nothing skipped, inapplicable or resting on a caller assertion.
#
# Negative controls, on scratch copies of the committed report and spec: a supply finding, a
# supply on two islands, a tie population left out of `checked`, the substrate question disclosed
# as undecidable, a tap joined by overlap, a report on another stream, a spec edited after the
# run, and a report from another release are each reported.
#
# Run: bash sim/tests/test-erc-supply-spec.sh
set -eu
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

if ! out="$(python3 -I - "${root}" <<'PY'
import copy
import hashlib
import json
import os
import sys

root = sys.argv[1]
path = lambda rel: os.path.join(root, rel)
load = lambda rel: json.load(open(path(rel)))
sha256 = lambda rel: hashlib.sha256(open(path(rel), "rb").read()).hexdigest()
SPEC = "layout/sg13cmos5l-bandgap_top/erc-supply-spec.json"
REPORT = "layout/sg13cmos5l-bandgap_top/erc_report.json"
GDS = "layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds"
RUNNER = "layout/lvs/run-lvs.sh"
PIN = "0.10.9"
# ---- 1. the spec ---------------------------------------------------------------------------------------
TIES = {  # name: (selectors, tap_requires, net)
    "nwell_tap_vdd": ({"well_layer": "31/0", "well_requires": ["5/0"]}, ["7/0"], "vdd"),
    "pnp_base_well_tap_vss": ({"well_layer": "31/0", "well_excludes": ["5/0"]}, ["6/0"], "vss"),
    "substrate_tap_vss": ({"well_layer": None, "well_complement_of": ["31/0"]}, ["14/0"], "vss"),
}
IDENTITIES = ['erc.missing_tie:["%s"]' % name for name in TIES]

out = []
def emit(name, problems):
    out.append(name if not problems else "%s off: %s" % (name, "; ".join(problems)))


def spec_problems(spec):
    """Why `spec` is not the committed supply declaration; empty when it is."""
    p = []
    if sorted((n["name"], n["kind"]) for n in spec["nets"]) != [("vdd", "supply"), ("vss", "supply")]:
        p.append("nets %r" % spec["nets"])
    if [t["name"] for t in spec["ties"]] != list(TIES):
        p.append("ties %r" % [t["name"] for t in spec["ties"]])
    else:
        for tie in spec["ties"]:
            selectors, tap_requires, net = TIES[tie["name"]]
            for key, want in selectors.items():
                if tie.get(key) != want:
                    p.append("%s.%s is %r, not %r" % (tie["name"], key, tie.get(key), want))
            if tie["tap_layer"] != "1/0" or tie["tap_requires"] != tap_requires or tie["connect_to"] != "Metal1" or tie["net"] != net:
                p.append("%s: tap %s %r -> %s on %s" % (tie["name"], tie["tap_layer"], tie["tap_requires"], tie["connect_to"], tie["net"]))
            if tie.get("through") != "Cont":
                p.append("%s joins Metal1 by %s, not through Cont" % (tie["name"], tie.get("through") or "overlap"))
    if [(v["name"], v["between"]) for v in spec["vias"]] != [("Cont", ["GatPoly", "Metal1"])]:
        p.append("vias %r" % spec["vias"])
    return p


spec = load(SPEC)
emit("spec", spec_problems(spec))


# ---- 2. and 3. the report ------------------------------------------------------------------------------
report = load(REPORT)
gds_sha, spec_sha = sha256(GDS), sha256(SPEC)


def report_problems(rep, spec_hash=spec_sha, gds_hash=gds_sha):
    """Why `rep` is not the cited run of the committed spec on the committed stream; empty when it is."""
    p = []
    prov = rep["provenance"]
    if prov["input"]["content_hash"] != "sha256:" + gds_hash or rep["file"]["path"] != GDS:
        p.append("not on the committed stream")
    if prov["spec"]["content_hash"] != "sha256:" + spec_hash or rep["spec"] != SPEC:
        p.append("not the run of the committed spec")
    if prov["klt_version"] != PIN:
        p.append("klt %r, not the pinned %s" % (prov["klt_version"], PIN))
    if (prov.get("deck") or {}).get("name") != "sg13cmos5l":
        p.append("run without the curated deck, so the substrate path is not evaluated")
    if rep["erc_status"] != "clean" or rep["erc_findings"] != [] or rep["erc_finding_count"] != 0:
        p.append("%s with %d findings" % (rep["erc_status"], rep["erc_finding_count"]))
    nets = {n["name"]: (n["matched_islands"], n["expected_islands"]) for n in rep["nets"]}
    if nets != {"vdd": (1, 1), "vss": (1, 1)}:
        p.append("supplies %r" % nets)
    cov = rep["erc_coverage"]
    checked = cov["checked"]
    for identity in IDENTITIES + ["erc.supply_short", "erc.supply_short.substrate", "erc.net_connectivity:[\"vdd\"]", "erc.net_connectivity:[\"vss\"]"]:
        if identity not in checked:
            p.append("%s was not checked" % identity)
    if cov["skipped"] != [] or cov["inapplicable"] != []:
        p.append("skipped %r, inapplicable %r" % (cov["skipped"], cov["inapplicable"]))
    if cov["checked_by_assertion"] != []:
        p.append("checked by assertion %r" % cov["checked_by_assertion"])
    return p


problems = report_problems(report)
runner = open(path(RUNNER)).read()
workflow = open(path(".github/workflows/signoff.yml")).read()
if 'KLT_PIN="%s"' % PIN not in runner or "klayout-tools==%s" % PIN not in workflow:
    problems.append("the LVS runner or the signoff workflow is not pinned to the report's release")
emit("report", problems)

# ---- negative controls: the validators have teeth ---------------------------------------------------
problems = []
shorted = copy.deepcopy(report)
shorted["erc_findings"] = [{"rule": "erc.supply_short", "net": "vdd", "details": {"other": "vss"}}]
shorted["erc_finding_count"], shorted["erc_status"] = 1, "violations"
if not any("violations with 1 findings" in m for m in report_problems(shorted)):
    problems.append("a supply short is not reported")
split = copy.deepcopy(report)
split["nets"][0]["matched_islands"] = 2
if not any("supplies {'vdd': (2, 1)" in m for m in report_problems(split)):
    problems.append("vdd on two islands is not reported")
unchecked = copy.deepcopy(report)
unchecked["erc_coverage"]["checked"] = [i for i in unchecked["erc_coverage"]["checked"] if i != IDENTITIES[1]]
if not any(m == "%s was not checked" % IDENTITIES[1] for m in report_problems(unchecked)):
    problems.append("a tie population left out of `checked` is not reported")
undecidable = copy.deepcopy(report)
undecidable["erc_coverage"]["inapplicable"] = [{"id": "erc.supply_short", "reason": "substrate_isolation_undecidable", "missing": ["--deck naming the PDK family"]}]
if not any("inapplicable" in m for m in report_problems(undecidable)):
    problems.append("a substrate question disclosed as undecidable is not reported")
asserted = copy.deepcopy(report)
asserted["erc_coverage"]["checked_by_assertion"] = IDENTITIES[2:]
if not any(m.startswith("checked by assertion") for m in report_problems(asserted)):
    problems.append("a tie resting on a caller assertion is not reported")
nodeck = copy.deepcopy(report)
nodeck["provenance"]["deck"] = None
if not any("not evaluated" in m for m in report_problems(nodeck)):
    problems.append("a run without the deck is not reported")
other_stream = copy.deepcopy(report)
other_stream["provenance"]["input"]["content_hash"] = "sha256:" + "0" * 64
if not any(m == "not on the committed stream" for m in report_problems(other_stream)):
    problems.append("a report on another stream is not reported")
edited = copy.deepcopy(report)
if not any(m == "not the run of the committed spec" for m in report_problems(edited, spec_hash="f" * 64)):
    problems.append("a spec edited after the run is not reported")
other_pin = copy.deepcopy(report)
other_pin["provenance"]["klt_version"] = "0.10.0"
if not any(m == "klt '0.10.0', not the pinned 0.10.9" for m in report_problems(other_pin)):
    problems.append("a report from another release is not reported")
overlap = copy.deepcopy(spec)
overlap["ties"][1].pop("through")
if spec_problems(overlap) != ["pnp_base_well_tap_vss joins Metal1 by overlap, not through Cont"]:
    problems.append("an overlap-joined tap is not reported: %r" % spec_problems(overlap))
marker = copy.deepcopy(spec)
marker["ties"][1]["tap_requires"] = ["7/0"]
if spec_problems(marker) != ["pnp_base_well_tap_vss: tap 1/0 ['7/0'] -> Metal1 on vss"]:
    problems.append("a marker-keyed tap is not reported: %r" % spec_problems(marker))
emit("validators", problems)
print("\n".join(out))
PY
)"; then
  echo "FAIL ERC supply-spec validation did not complete" >&2
  exit 1
fi

expected=(spec report validators)
mapfile -t results <<< "${out}"
mapfile -t labels <<'LABELS'
the spec declares vdd and vss as supplies and the three tie populations with their selectors, each tap narrowed as documented and joined to Metal1 only through Cont
the committed erc_report.json is the run of that spec, by hash, on the committed top GDS at klt 0.10.9 with the curated deck named: clean, both supplies one island of one, every tie identity and the substrate supply-short check checked, nothing skipped, inapplicable or asserted; the runner and the workflow pin the same release
negative controls: a supply short, vdd on two islands, a tie population unchecked, an undecidable substrate question, a caller assertion, a deck-less run, another stream, an edited spec, another release, an overlap-joined tap and a marker-keyed tap are each reported
LABELS

if (( ${#results[@]} != ${#expected[@]} )); then
  printf 'FAIL ERC supply-spec validation emitted %d results, expected %d\n' "${#results[@]}" "${#expected[@]}" >&2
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
