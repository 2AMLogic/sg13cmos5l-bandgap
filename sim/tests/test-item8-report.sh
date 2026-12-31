#!/usr/bin/env bash
# Offline consistency test for the T1-item-8 characterization report (issue #33): the inventory
# attest/item8.json, the report characterization/report.md and the manifest's item-5/6/7
# citations. Needs only bash and python3: no PDK, no klt, no ngspice, no network.
# Run: bash sim/tests/test-item8-report.sh
#
# `klt signoff --attest 8` already refuses an inventory row that is neither cited nor listed
# in uncited_rows, and re-hashes the report and every cited envelope on --check. What it does
# not know is this repo's manifest, and that is where the report could drift silently:
#
#  1. The inventory's row set is exactly the manifest's spec_rows.5 ids, and every id is one
#     spec/target-spec.md's Row id column spells. A row removed from the inventory (and so
#     from the attestation) while the manifest still declares it would make item 8 `met` on a
#     report that no longer covers it.
#  2. Every inventory row is cited or an uncited_rows entry, never both; every uncited row is a
#     gap the manifest declares under spec_rows.5, and names a positive issue number. A row
#     declared a gap for the report but cited for corner verification (or the reverse) is the
#     relaxation CLAUDE.md forbids, in either direction.
#  3. The envelopes the inventory cites are exactly the envelopes the manifest cites for items
#     5, 6 and 7, row for row. The report therefore cannot rest a verdict on an envelope the
#     grader never graded (a superseded one, a passing one picked from beside a failing one),
#     and cannot skip an envelope the manifest does cite.
#  4. Every cited envelope has a freshness command, every command names a committed script, and
#     no command targets an uncited path.
#  5. The manifest cites evidence/item8.json for item 8 with a content_hash, and the report is
#     in sim/documented-figures.json, so the item-5 figures it prints are re-derived by
#     sim/tools/check-documented-figures.py on every CI run rather than trusted as prose.
#  6. The report names every inventory row id and the two id-less rows (Area, Signoff), and
#     carries every cited envelope's path verbatim: the evidence link each verdict rests on.
#
# Negative controls (each run while writing it, then reverted): deleting `supply` from
# uncited_rows fails 2 once ("every inventory row is cited or an uncited gap: unaccounted: ['supply']");
# citing closed-loop-psrr's superseded envelope 20261113T115930Z-0be5a53.json for psrr_dc fails
# four times -- 3 ("every envelope the inventory cites is cited by the manifest for item 5, 6 or 7:
# not cited by the manifest: ['sim/closed-loop-psrr/envelopes/20261113T115930Z-0be5a53.json']" and
# "row psrr_dc cites exactly the envelopes the manifest cites for it"), 4 ("every cited envelope has
# a freshness command and no command targets an uncited path: missing [...]") and 6 ("report carries
# every cited envelope's path verbatim: missing [...])"); removing the `iq` row id from the report
# fails 6 ("report names every inventory row id: missing ['iq']"). All exit 1.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import json, os, sys

root, libdir = sys.argv[1], sys.argv[2]
sys.path.insert(0, libdir)
from bench_checks import CheckRunner, _spec_row_ids

checks = CheckRunner(root)
check, load = checks.check, checks.load

INVENTORY = "attest/item8.json"
REPORT = "characterization/report.md"
ENVELOPE = "evidence/item8.json"
GRADED_ITEMS = ("5", "6", "7")      # the items whose citations the report aggregates
IDLESS_ROWS = ("Area", "Signoff")   # spec rows with no Row id; reported, graded by items 2/3/4

manifest = load("manifests/sg13cmos5l-bandgap.json")
inv = load(INVENTORY)

# ---- 1. the row set is the manifest's, and the spec's --------------------------------
rows = inv.get("spec_rows")
check("inventory declares a row list", isinstance(rows, list) and bool(rows))
check("inventory row ids are unique", isinstance(rows, list) and len(rows) == len(set(rows)))
declared = [r["id"] for r in manifest["spec_rows"]["5"]]
check("inventory row set equals the manifest's spec_rows.5 ids",
      isinstance(rows, list) and set(rows) == set(declared),
      "%s vs %s" % (sorted(rows or []), sorted(declared)))
spec_ids = _spec_row_ids(checks.text("spec/target-spec.md"))
for rid in rows or []:
    check("row id %r appears in spec/target-spec.md's Row id column" % rid, rid in spec_ids)
check("inventory t1_item is 8", inv.get("t1_item") == 8, repr(inv.get("t1_item")))

# ---- 2. cited or an owned gap, never both -------------------------------------------
citations = inv.get("citations") or {}
uncited = inv.get("uncited_rows") or []
cited = set(citations)
check("citation keys are declared rows", cited <= set(rows or []), str(sorted(cited - set(rows or []))))
uncited_rows = [e.get("row") for e in uncited]
check("every inventory row is cited or an uncited gap",
      cited | set(uncited_rows) == set(rows or []),
      "unaccounted: %s" % sorted(set(rows or []) - (cited | set(uncited_rows))))
check("no row is both cited and an uncited gap", not (cited & set(uncited_rows)),
      str(sorted(cited & set(uncited_rows))))
check("every uncited entry names a positive issue number",
      all(isinstance(e.get("issue"), int) and not isinstance(e.get("issue"), bool) and e["issue"] > 0
          for e in uncited))
gaps = {r["id"] for r in manifest["spec_rows"]["5"] if r.get("gap")}
check("every uncited row is a gap the manifest declares under spec_rows.5",
      set(uncited_rows) <= gaps, str(sorted(set(uncited_rows) - gaps)))

# ---- 3. exactly the manifest's evidence, row for row ---------------------------------
cited_files = {f for paths in citations.values() for f in paths}
manifest_files, manifest_rows = set(), {}
for item in GRADED_ITEMS:
    for entry in manifest["evidence"].get(item, []):
        manifest_files.add(entry["file"])
        manifest_rows.setdefault(entry["file"], set()).update(entry.get("rows", []))
check("every envelope the inventory cites is cited by the manifest for item 5, 6 or 7",
      cited_files <= manifest_files, "not cited by the manifest: %s" % sorted(cited_files - manifest_files))
check("every envelope the manifest cites for item 5, 6 or 7 is cited by the inventory",
      manifest_files <= cited_files, "not cited by the inventory: %s" % sorted(manifest_files - cited_files))
for rid, paths in sorted(citations.items()):
    want = {f for f, r in manifest_rows.items() if rid in r}
    check("row %s cites exactly the envelopes the manifest cites for it" % rid,
          set(paths) == want, "%s vs %s" % (sorted(set(paths)), sorted(want)))
    for f in paths:
        check("item-8 citation %s is committed" % f, checks.exists(f))

# ---- 4. one freshness command per cited envelope -------------------------------------
envelope_checks = inv.get("envelope_checks") or {}
check("every cited envelope has a freshness command and no command targets an uncited path",
      set(envelope_checks) == cited_files,
      "missing %s; extra %s" % (sorted(cited_files - set(envelope_checks)),
                                sorted(set(envelope_checks) - cited_files)))
for target, cmd in sorted(envelope_checks.items()):
    argv = cmd.get("argv") if isinstance(cmd, dict) else None
    check("freshness command for %s names a committed script" % target,
          isinstance(argv, list) and any(checks.exists(a) for a in argv if isinstance(a, str)),
          json.dumps(cmd))

# ---- 5. the manifest and the documented-figure manifest bind the report ---------------
entry = manifest["evidence"].get("8")
check("manifest cites %s for item 8" % ENVELOPE,
      isinstance(entry, dict) and entry.get("file") == ENVELOPE, json.dumps(entry))
check("item-8 citation pins a content_hash",
      isinstance(entry, dict) and str(entry.get("content_hash", "")).startswith("sha256:"))
check("inventory's report path is %s" % REPORT, inv.get("report") == REPORT, repr(inv.get("report")))
figures = load("sim/documented-figures.json")
check("report is in sim/documented-figures.json",
      any(d.get("path") == REPORT for d in figures.get("documents", [])))

# ---- 6. the report covers every row and links every envelope -------------------------
report = checks.text(REPORT)
missing = [rid for rid in rows or [] if ("`%s`" % rid) not in report]
check("report names every inventory row id", not missing, "missing %s" % missing)
check("report names the id-less rows",
      all(("### %s" % name) in report for name in IDLESS_ROWS))
missing = sorted(f for f in cited_files if f not in report)
check("report carries every cited envelope's path verbatim", not missing, "missing %s" % missing)

sys.exit(checks.finish("all item-8 report consistency checks passed"))
PY
