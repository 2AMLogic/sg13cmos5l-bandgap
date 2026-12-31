#!/usr/bin/env bash
# Offline consistency test for the statistical Monte Carlo bench sim/closed-loop-vref-mc
# (issue #31, T1 item 6). Needs only bash and python3: no PDK, no ngspice, no klt, no
# network. Run: bash sim/tests/test-mc-bench.sh
#
# What it guards, and why each one can break silently:
#
#  1. The bench directory is well formed: every campaign bench.json declares has its
#     request, the deck template exists, and the `yield` block names a limits file that
#     exists and a measurement the requests actually declare.
#  2. THE EVIDENCE-REPORTING WINDOW IS QUOTED, NOT INVENTED. yield-limits.json's min and
#     max must still equal, to the digit, the smallest and largest `vref_v` in the
#     item-5 envelope the manifest cites for `vref_nominal`. This is the check that keeps
#     the one number in this bench that could be mistaken for a ratified bound tied to a
#     committed measurement -- edit the window and this test fails, which is the point.
#  3. The campaigns are comparable and are what they claim to be: the zero control selects
#     no statistical section at all, the line and inflated campaigns do, and line /
#     inflated run the same axes and the same measurements, because `klt yield-samples`
#     pairs them as nominal and negative control. And the four requests share ONE BODY:
#     everything but what defines a campaign -- its `_comment`, `monte_carlo.n`, the process
#     sections and the axes -- is compared whole against the line campaign's, not by
#     measurement name only (issue #278). The four request files are one body copied by
#     hand and frozen by decision record 0016 (each record's request_sha256 names them), so
#     a measurement's `spice`/`expr`, a `limits` bound, `options.timeout_s`, a `batch.*` or
#     a `monte_carlo.{vary,seed_scope,k_sigma}` that lands in one request and not the other
#     three used to pass every offline check and surface at the first fleet submit; it now
#     fails here, naming the drifted key.
#  4. The line campaign really does draw N >= 300 per point, which is the sample size
#     the issue and T1 item 6 ask a statistical claim to carry.
#  5. No committed request names a path that only exists on the submitting host, and each
#     stages its model inputs -- the same portability contract the item-5 grids have, for
#     the same reason.
#  6. The deck template carries no SPICE title line, no `.control` block and no `.end`
#     card (issue #19), every @@PLACEHOLDER@@ it uses is one the runner supplies, and it
#     instantiates the wrapped staged DUT exactly once with runner-lib.sh's cell name and
#     pin order, with `sub!` declared `.global` where it drives it (issues #80/#83,
#     decision records 0013 and 0014-substrate-net-global).
#  7. Every committed envelope is paired with a record of the same name that carries
#     schema_version 1, names its own envelope, names the fleet job(s) it ran as, binds
#     the staged models by hash on every one of them, and reports its expectation as met -- and the zero control's record shows
#     stddev exactly 0.0 at EVERY point, which is the whole of its evidential value. A zero record
#     is compared with the item-5 grid measured on its own DUT bytes (decision record 0027, the
#     same-bytes rule): the manifest's cited envelope for the live netlist, any committed
#     envelope of those bytes for a record kept from superseded bytes.
#  8. The committed `klt yield` report is internally consistent with the bench: it grades
#     the bench's measurement, its sample-set document is committed beside it, that
#     document's `derivation` names the two committed envelopes, the yield-step record
#     beside it names the klt build that produced the report and hashes every input,
#     and its negative control reached a verdict rather than being absent.
#  9. The manifest's item-6 declaration agrees with all of it: every declared row appears
#     in spec/target-spec.md's Row id column, every declared row is cited or a declared
#     gap, no row is both, and every citation names a committed file.
# 10. The RUNNER on a shard the fleet refused (issue #295). Sections 1-9 read committed
#     evidence; this one runs sim/mc-run.sh in a throwaway bench tree against a stubbed
#     `klt sim` answering a split campaign with one shard's job and JSON null for the
#     shard it refused (`batch_no_capacity`). The envelope must come back paired with a
#     same-name `failed` record that names the refusal, the shard it hit and the units it
#     lost, the runner exiting 5 -- never the exit-1 traceback that left the envelope
#     dangling with no record.
#
# Negative controls (each run while writing it): changing yield-limits.json's `max` by one
# digit fails check 2 ("yield window max equals the item-5 envelope's measured max");
# adding `res_stat` to the zero campaign's sections fails check 3 ("zero campaign selects
# no statistical section"); dropping the line campaign's n to 299 fails check 4; deleting
# the record beside an envelope fails check 7. All exit 1. The shared-body half of check 3
# (issue #278) the same way: `options.timeout_s` 60 in the zero request alone fails "zero
# request shares the line campaign's request body" naming "options.timeout_s"; fb_v's
# `spice` changed in the line request alone fails the other three campaigns' lines, each
# naming "measurements[2].spice"; and the intentional differences (n, sections, axes,
# `_comment`) fail nothing: the committed files differ in exactly those, and pass.
# Inventoried as a T1 item-10 hygiene check (attest/item10.json), so CI re-runs it through
# `klt signoff --attest 10`.
#
# Refused-submit control (issue #295), run by section 10 rather than by hand: a split
# campaign's `environment.remote.fleet` holds one job block per shard and JSON null for a
# shard the fleet refused (`batch_no_capacity`, once --wait-for-capacity's budget is spent).
# mc-run.sh published the envelope and then died on that null in its per-job summary: exit
# 1, a Python traceback, one envelope and no record -- the state check 7 reports as
# malformed, and the one only a hand cleanup recovers from. The real sim/mc-run.sh,
# sim/runner-lib.sh and sim/tools/cm5_record.py are copied into a throwaway bench tree
# (minimal bench.json, request, template, pin and DUT; `klt`, `ngspice` and `git` stubbed
# on its PATH) and fed klt's envelope for that response from a stubbed submit. Pinned:
# exit 5 and no traceback; the submit unchanged (--backend batch --wait-for-capacity 600);
# the envelope and a record of the same name; the record `failed`, pointing at that
# envelope and carrying the refusal's code, shard and lost unit ids; the job that did
# report back still summarized. The same holds when the fleet refused every shard and the
# response carries no fleet list at all (klt publishes one only once a shard reported
# back), and the same campaign with both shards run is the control: exit 0, an `ok`
# record and no lost shard. Nothing is submitted, simulated or committed, and nothing is
# read from the tree under test but the runner, runner-lib.sh, cm5_record.py and pdk.json,
# so the control behaves the same in a sim/tests/test-malformed-request.sh copy.
#
# Malformed-request controls (issue #194), run by sim/tests/test-malformed-request.sh rather
# than by hand: a campaign request whose `corners` is missing or wrong-typed, whose
# `sections` is an object or a string, whose `supply_v` has no `Vvdd`, whose `temperature_c`
# is not a list, whose `measurements` or `monte_carlo` is absent, or whose `netlist_source`
# is not a string is reported as FAIL lines naming the campaign and the key ("zero request
# declares corners as a mapping: None"), and the suite still runs to its closing "N failure(s)"
# line. Before issue #194 the same input raised out of sections()/axes() or
# check_request_portability, printed no FAIL line, and skipped every check after it.
#
# The same for the shape issue #197 found (same harness): a request whose `measurements` is
# a string or holds a non-object entry ("line request measurements entry is an object: 1"),
# whose `monte_carlo` is a list or null, whose `monte_carlo.n` is a string ("line campaign
# draws N >= 300 per point: '300'"), whose `options` or `models` is not a mapping, or whose
# `options.osdi_preload` is not a list or holds a non-string; and a bench.json whose
# `yield`, `yield.limits`, `yield.measurement`, a campaign's `stat_scale`, `deck_template`
# or `deck_substitutions` is missing or wrong-typed. Each fails once by name through
# bench_checks' require_list / require_mapping / require_objects and reads empty; a
# deck_template that is not a readable file skips the template's own checks (section 1 has
# already failed it) and the suite runs on. Before issue #197 each ended in a traceback.
#
# The same for the shape issue #202 found: a bench.json whose `campaigns` is not a list, holds
# a non-object entry ("bench.json campaigns entry is an object: 1") or an entry with no string
# name ("bench.json campaign entry names a campaign: {...}"), whose `yield` role is not a
# string ("yield nominal_campaign names a declared campaign: []"), whose `deck_template` or
# `testbench` is not a string (inside the shared path check, which is then skipped), or a
# yield-limits.json whose `measurements` is not a mapping ("yield limits declares measurements
# as a mapping: 'ab'"). Each fails once by name and reads empty. Before issue #202 each ended
# in a traceback.
#
# The same for the reporting primitive (issue #205): a bench.json `bench` that is a non-string
# value ("bench.json 'bench' matches its directory: 5") is reported by CheckRunner.check as its
# repr rather than raising on the concatenation inside the FAIL path. This suite's own reads of
# `deck_substitutions` were already guarded (issue #197).
#
# Runner-read keys, and the ones deliberately not validated (issue #211). `kind`, `criteria` and
# `osdi` are asserted PRESENT by section 1 but their value was consumed nowhere, so "criteria: 5"
# passed silently and first failed in mc-run.sh, one submitted run later; they are now
# type-checked where section 1 first reads the file, failure-only (bench_checks'
# check_runner_read_keys, shared with the grid suite). `stat_scale_params` is `.items()`-ed by
# mc-run.sh only for a campaign whose stat_scale is not 1, `_`-prefixed entries skipped, so a
# wrong-typed one surfaced on an inflated-control campaign and on no other; it is type-checked
# the same way here, as a mapping whose entries are mappings with a string `file`. A well-typed
# value prints nothing, so a passing run's output is unchanged; a wrong-typed one fails once by
# name ("bench.json declares stat_scale_params as a mapping whose entries are mappings with a
# string file: 'ab'"). Deliberately NOT validated offline, a type test here only duplicating
# klt's own request validation: this bench.json's `_comment` and `spec_rows` (an empty list on
# purpose, per its own `_comment`; nothing here reads it), every request's `_comment`, `engine`,
# `netlist`, `analysis` and `batch`, and yield-limits.json's `_comment`, `confidence` and
# `target_ci_halfwidth`, which are klt yield's.
#
# The same for a file that is not JSON (issue #220): a bench.json that is truncated or empty is
# read behind the grid suite's guard at section 1's first read, so it fails once by name
# ("bench.json readable: Expecting value: line 1 column 11 (char 10)") and the whole bench.json
# reads empty; every check after it then fails on its own key rather than the suite ending on
# json.load's traceback ahead of the first of them.
#
# The same for the document itself (issue #215): a bench.json whose top level is not an object
# is read through require_mapping at its first read, so it fails once by name ("bench.json
# declares its top level as a mapping: []") and reads empty, and every check after reports its
# own key rather than raising on the `.get` that follows the key-presence check's `in` -- which
# a list passes, and null or a number raised on before any FAIL line.
#
# The same for a numeric model library (issue #245): a campaign request whose
# `corners.process[0].sections[0].lib` is the JSON number 5 is reported as "line corner lib 5
# is PDK-relative", from the corners walk of 3/4 that every loaded campaign takes, and the
# suite runs on. Before issue #245 check 5 walked the corners a second time, unvalidated, and
# raised on the number's `.startswith` with no FAIL line at all.
#
# Check 5, the deck-template half of check 6, check 7's point coverage, check 9 and the
# deck_template/testbench path agreement are shared with sim/tests/test-grid-benches.sh
# through sim/tests/bench_checks.py (issue #192), which also owns this suite's
# `check`/`load`/`exists` helpers. Since issue #238 the first read of bench.json (section 1),
# the placeholder check of 6, check 7's paired-record assertions and the corners walk of 3/4
# are the module's too (load_bench_json, check_deck_placeholders, check_paired_record,
# iter_process_sections, with require_mapping / require_list for the axes), under the same
# names; the corners FAIL lines take the guards' wording ("zero request declares corners as
# a mapping: None", "line request declares corners.supply_v as a mapping: [1]").
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import hashlib, json, os, re, shutil, subprocess, sys, tempfile

root, libdir = sys.argv[1], sys.argv[2]
sys.path.insert(0, libdir)

from bench_checks import (BASE_BENCH_KEYS, LIVE_DUT, CheckRunner, check_deck_path_agreement,
                          check_deck_placeholders, check_deck_template,
                          check_envelope_coverage, check_manifest_spec_rows,
                          check_paired_record, check_request_portability,
                          file_sha256, iter_process_sections, item5_on_bytes, load_bench_json,
                          read_runner_dut_contract, require_list, require_mapping, require_objects)

BENCH = "closed-loop-vref-mc"
BD = "sim/%s" % BENCH
ITEM5_BENCH = "closed-loop-vref-pvt"           # the grid the zero control is compared with
checks = CheckRunner(root)
check, load, exists = checks.check, checks.load, checks.exists


def measurement_names(name, req):
    """A request's measurement names, in order. A missing or wrong-typed `measurements` or
    entry fails by name and reads empty, so a malformed request is reported and the checks
    after it still run instead of a traceback (issue #194). The walk is bench_checks'
    require_objects, shared with the grid suite (issue #197)."""
    names = []
    for m in require_objects(checks, "%s request" % name, "measurements",
                             req.get("measurements")):
        if not isinstance(m.get("name"), str):
            check("%s request measurement entry names a measurement" % name, False, repr(m))
        else:
            names.append(m["name"])
    return names


# ---- 1. the bench directory is well formed ----------------------------------------------
# bench_checks' load_bench_json (issue #238), the grid suite's own first read: a bench.json
# that is truncated or empty fails once by name and the whole file reads empty (issue #220),
# and a top level that is not a mapping reads empty the same way (issue #215), so every check
# below fails on its own key rather than the suite ending on a traceback or on one FAIL. The
# existence check stays here, in this suite's own wording, because section 6 reuses the path.
meta = load_bench_json(checks, BENCH, BASE_BENCH_KEYS + ("campaigns", "stat_scale_params", "yield"),
                       "bench.json has every key mc-run.sh and mc-yield.sh read", exists_keys=())
# stat_scale_params is read by mc-run.sh for an inflated campaign only, `_`-prefixed entries
# skipped, so it is checked as that one shape here and the same failure-only way (issue #211).
ssp = meta.get("stat_scale_params")
if not (isinstance(ssp, dict) and all(isinstance(w, dict) and isinstance(w.get("file"), str)
                                       for k, w in ssp.items() if not k.startswith("_"))):
    check("bench.json declares stat_scale_params as a mapping whose entries are mappings with "
          "a string file", False, repr(ssp))
tmpl_rel = "%s/%s" % (BD, meta.get("deck_template", ""))
check("deck template exists (%s)" % meta.get("deck_template"), exists(tmpl_rel))
check_deck_path_agreement(checks, BENCH, meta)

# Each campaign entry is an object that names itself: the name is the key every consumer looks
# a campaign up by, mc-run.sh's included (it compares c["name"] to its argument), so the list
# is read through require_objects and an entry with no string name fails once by name and is
# dropped rather than raising on the subscript (issue #202). An empty list reads empty.
campaigns = {}
for c in require_objects(checks, "bench.json", "campaigns", meta.get("campaigns")):
    if not isinstance(c.get("name"), str):
        check("bench.json campaign entry names a campaign", False, json.dumps(c)[:200])
        continue
    campaigns[c["name"]] = c
requests = {}
for name, c in campaigns.items():
    rel = "%s/%s" % (BD, c["request"])
    if not exists(rel):
        check("%s campaign request exists (%s)" % (name, c["request"]), False)
        continue
    check("%s campaign request exists (%s)" % (name, c["request"]), True)
    requests[name] = load(rel)
    check("%s campaign declares a stat_scale" % name,
          isinstance(c.get("stat_scale"), (int, float)) and c["stat_scale"] > 0,
          repr(c.get("stat_scale")))
    check("%s campaign declares an expectation mc-run.sh can grade" % name,
          c.get("expect") in ("spread", "zero_spread"), repr(c.get("expect")))

# bench.json's own metadata is read the way a request's is (issue #197): each key the yield
# block names is type-checked before its first consumer and reads empty after one FAIL naming
# it, so a bench.json with a key missing or wrong-typed is reported and the suite runs to its
# end rather than ending on a KeyError.
ycfg = require_mapping(checks, "bench.json", "yield", meta.get("yield"))
limits_name = ycfg.get("limits")
if not isinstance(limits_name, str):
    check("bench.json yield names a limits file", False, repr(limits_name))
    limits_name = ""
limits_rel = "%s/%s" % (BD, limits_name)
check("yield limits file exists (%s)" % limits_name, exists(limits_rel))
for role in ("nominal_campaign", "negative_control_campaign"):
    # The role is a campaign name, so it is looked up only when it is a string: an unhashable
    # value would raise on the dict lookup (issue #202) instead of failing by name here.
    named = ycfg.get(role)
    check("yield %s names a declared campaign" % role,
          isinstance(named, str) and named in campaigns, repr(named))
MEAS = ycfg.get("measurement")
if not isinstance(MEAS, str):
    check("bench.json yield names the measurement it grades", False, repr(MEAS))
    MEAS = None
# Each request's measurements are walked once, here, and the names reused by the
# line-vs-inflated comparison in 3/4: a malformed entry then fails once, not once per
# consumer that rereads it.
names = {}
for name, req in requests.items():
    names[name] = measurement_names(name, req)
    check("%s request declares the graded measurement %r" % (name, MEAS), MEAS in names[name])

# ---- 2. the evidence-reporting window is quoted from committed item-5 evidence ----------
# The window is the one number in this bench a reader could mistake for a ratified bound.
# spec/target-spec.md ratifies NO number for this row, so the window has to be traceable
# to a measurement rather than chosen -- and this check is what keeps it traceable.
# The load is guarded by the existence check above: a limits file that is not there has
# already failed by name, and an empty window then fails the comparisons below (issue #197).
# Its `measurements` is read through require_mapping the same way (issue #202), so a limits
# file whose measurements is not a mapping is named rather than raising on `.get`.
limits = load(limits_rel) if exists(limits_rel) else {}
window = require_mapping(checks, "yield limits", "measurements",
                         limits.get("measurements")).get(MEAS) or {}
manifest = load("manifests/sg13cmos5l-bandgap.json")
item5 = {e["file"]: e for e in manifest["evidence"]["5"]}
src = [f for f, e in item5.items() if "vref_nominal" in e.get("rows", [])]
check("the item-5 manifest still cites exactly one envelope for vref_nominal",
      len(src) == 1, str(src))
if len(src) == 1 and exists(src[0]):
    vals = [m["value"] for c in load(src[0])["corners"] for m in c["measurements"]
            if m["name"] == MEAS and m.get("value") is not None]
    check("the cited item-5 envelope reports %r at every one of its points" % MEAS,
          len(vals) == load(src[0])["corner_count"],
          "%d of %d" % (len(vals), load(src[0])["corner_count"]))
    if vals:
        check("yield window min equals the item-5 envelope's measured min",
              window.get("min") == min(vals), "%r vs %r" % (window.get("min"), min(vals)))
        check("yield window max equals the item-5 envelope's measured max",
              window.get("max") == max(vals), "%r vs %r" % (window.get("max"), max(vals)))
elif len(src) == 1:
    check("the cited item-5 envelope is in this tree (%s)" % src[0], False)
check("the yield limits declare no target_yield (the row ratifies none)",
      "target_yield" not in window and "target_yield" not in limits,
      "a target_yield would make an unratified row pass or fail a claim nobody ratified")
check("the yield limits tag the measurement with the spec row it is about",
      window.get("spec_row") == "vref_untrimmed_line_3sigma", repr(window.get("spec_row")))

# ---- 3/4. the campaigns are what they claim to be ---------------------------------------
STAT = re.compile(r"stat|mismatch")


def sections_and_axes(name, req):
    """(section names, (Vvdd, temperature_c), corners) a campaign's request declares, each
    axis sorted. A missing or wrong-typed `corners`, `process`, `sections`, `supply_v` or
    `temperature_c` fails by name and reads empty, so a malformed request is reported and
    the checks after it still run instead of a traceback (issue #194). The corners walk is
    bench_checks' iter_process_sections, the one the grid suite's corner_pairs uses, and the
    axes read through require_mapping and require_list (issue #238); only a section entry
    that is an object without a string `section` is this function's own check. The validated
    `corners` mapping is returned too, for the shared body of check 3 to strip the axes and
    the sections from, so a malformed one is reported once here and not once per consumer."""
    label = "%s request" % name
    corners = require_mapping(checks, label, "corners", req.get("corners"))
    secs = []
    for corner, sections in iter_process_sections(checks, label, name, corners):
        for s in sections:
            if not isinstance(s.get("section"), str):
                check("%s sections entry names a section" % corner, False, repr(s))
            else:
                secs.append(s["section"])
    supply = require_mapping(checks, label, "corners.supply_v", corners.get("supply_v"))
    axes = [sorted(require_list(checks, label, "corners.%s" % key, v), key=repr)
            for key, v in (("supply_v.Vvdd", supply.get("Vvdd")),
                           ("temperature_c", corners.get("temperature_c")))]
    return secs, tuple(axes), corners


secs, ax, corners_of = {}, {}, {}
for name, req in requests.items():
    secs[name], ax[name], corners_of[name] = sections_and_axes(name, req)
if "zero" in requests:
    check("zero campaign selects no statistical section",
          not any(STAT.search(s) for s in secs["zero"]), str(sorted(set(secs["zero"]))))
for name in ("line", "inflated", "families"):
    if name in requests:
        check("%s campaign selects at least one statistical section" % name,
              any(STAT.search(s) for s in secs[name]), str(sorted(set(secs[name]))))
if "line" in requests and "zero" in requests:
    check("zero control runs the same axes as the line campaign", ax["zero"] == ax["line"])
if "line" in requests and "inflated" in requests:
    check("negative control runs the same axes as the line campaign", ax["inflated"] == ax["line"])
    check("negative control declares the same measurements as the line campaign",
          names["inflated"] == names["line"])
    # stat_scale is compared only when both campaigns declare a number: section 1 has
    # already failed a missing or wrong-typed one by name (issue #197).
    scales = [campaigns[n].get("stat_scale") for n in ("inflated", "line")]
    check("negative control is the inflated campaign and line is not",
          all(isinstance(s, (int, float)) for s in scales) and scales[0] > scales[1] == 1)
# `monte_carlo` is read for the line campaign's sample size and again for every request's
# n/seed/vary, so it is validated once per request here and the block reused: a missing or
# wrong-typed one fails by name and reads empty (issue #197) instead of raising on `.get`.
mc_blocks = {}
for name, req in requests.items():
    mc_blocks[name] = require_mapping(checks, "%s request" % name, "monte_carlo",
                                      req.get("monte_carlo"))
if "line" in requests:
    mc = mc_blocks["line"]
    n = mc.get("n")
    check("line campaign draws N >= 300 per point", isinstance(n, (int, float)) and n >= 300,
          repr(n))
    check("line campaign declares an integer seed", isinstance(mc.get("seed"), int),
          repr(mc.get("seed")))
    check("line campaign declares k_sigma 3 (the row is a 3 sigma claim)",
          mc.get("k_sigma") == 3, repr(mc.get("k_sigma")))
for name in requests:
    mc = mc_blocks[name]
    check("%s request declares monte_carlo n/seed/vary" % name,
          all(k in mc for k in ("n", "seed", "vary")), str(sorted(mc)))

# The four requests are one body (issue #278). What defines a campaign, and so the only
# part of a request that may differ between them: the explanatory `_comment`, the sample
# count `monte_carlo.n`, the process sections `corners.process` and the axes. Everything
# else is compared whole, each request against the line campaign's (the population, the
# reference of every comparison above), where names alone were compared before: a drifted
# `spice`/`expr`, `limits` bound, `options.timeout_s`, `batch.*` or
# `monte_carlo.{vary,seed_scope,k_sigma}` in one request passed every offline check. The
# files themselves stay as committed, each record's request_sha256 naming them (decision
# record 0016): this contains the copy's drift risk offline instead of removing the copy.
# The two nested mappings are the ones already validated (sections_and_axes' corners and
# mc_blocks), so a malformed one is reported once where it is read and reads empty here.
CAMPAIGN_CORNERS_KEYS = ("process", "supply_v", "temperature_c")


def without_comments(v):
    """`v` with every `_comment` key dropped, at any depth: the prose is each campaign's own."""
    if isinstance(v, dict):
        return {k: without_comments(w) for k, w in v.items() if k != "_comment"}
    if isinstance(v, list):
        return [without_comments(w) for w in v]
    return v


def shared_body(name):
    """Request `name`'s shared body: the request minus its comments and campaign-defining keys."""
    body = {k: without_comments(v) for k, v in requests[name].items()
            if k not in ("_comment", "corners", "monte_carlo")}
    body["corners"] = without_comments({k: v for k, v in corners_of[name].items()
                                        if k not in CAMPAIGN_CORNERS_KEYS})
    body["monte_carlo"] = without_comments({k: v for k, v in mc_blocks[name].items()
                                            if k != "n"})
    return body


def differing_paths(a, b, path=""):
    """The paths at which `a` and `b` differ, each named to the deepest node both sides have:
    a leaf to itself, a type or a length mismatch to its container. Types are compared
    strictly, as JSON values are (20 and 20.0 differ), the way the issue's own key-by-key
    `json.dumps(..., sort_keys=True)` comparison reads them."""
    if type(a) is not type(b):
        return [path or "<root>"]
    if isinstance(a, dict):
        out = []
        for k in sorted(set(a) | set(b)):
            at = "%s.%s" % (path, k) if path else k
            out += [at] if k not in a or k not in b else differing_paths(a[k], b[k], at)
        return out
    if isinstance(a, list):
        if len(a) != len(b):
            return ["%s (length %d vs %d)" % (path or "<root>", len(a), len(b))]
        return [p for i, (x, y) in enumerate(zip(a, b))
                for p in differing_paths(x, y, "%s[%d]" % (path, i))]
    return [] if a == b else [path or "<root>"]


# line is the reference while it is declared; a bench.json without it compares the rest
# against the first campaign it does declare, so the body is still compared.
ref = "line" if "line" in requests else next(iter(requests), None)
bodies = {name: shared_body(name) for name in requests}
for name in requests:
    if name != ref:
        drift = differing_paths(bodies[name], bodies[ref])
        check("%s request shares the %s campaign's request body (all but n, sections, axes "
              "and comments)" % (name, ref), not drift,
              ", ".join(drift[:8]) + (", ..." if len(drift) > 8 else ""))

# ---- 5. no host-local path in a committed request ---------------------------------------
for name, req in requests.items():
    check_request_portability(checks, name, req)

# ---- 6. the deck template ----------------------------------------------------------------
# The staged DUT is wrapped in a subckt (issue #80, decision record 0013) and the deck
# instantiates it, so the cell name and pin order live in TWO places that must agree; the
# substrate tie (issue #83, decision record 0014-substrate-net-global) needs `sub!` to be
# an ngspice GLOBAL net, and no measured value would look wrong without one. Both are
# checked by the helper the grid benches share (sim/tests/bench_checks.py), so a drift
# between the staging header and an `Xdut` card fails offline here instead of as an
# "unknown subckt" at load time on the fleet, one submitted campaign later.
# A deck_template that is not a readable file has already failed by name in section 1
# ("deck template exists"); the template's own checks then have nothing to read and are
# skipped rather than run on an empty string, and the suite goes on (issue #197).
_, _, want_xdut = read_runner_dut_contract(checks)
if exists(tmpl_rel):
    with open(os.path.join(root, tmpl_rel)) as f:
        tmpl = f.read()
    check_deck_template(checks, None, tmpl, want_xdut)
    # bench_checks' check_deck_placeholders (issue #238): deck_substitutions is read through
    # require_mapping, and @@STAT_SCALE_BLOCK@@ is the MC runner's own, beside @@WORK@@.
    placeholders = check_deck_placeholders(checks, "bench.json", tmpl, meta,
                                           extra=("STAT_SCALE_BLOCK",), prefix=False)
    for token in sorted(placeholders):
        check("placeholder %s appears exactly once (a comment holding it would expand into "
              "live cards)" % token, tmpl.count("@@%s@@" % token) == 1,
              str(tmpl.count("@@%s@@" % token)))

# ---- 7. committed envelopes, their records, and the controls' own evidence ---------------
env_dir = os.path.join(root, BD, "envelopes")
envelopes = sorted(os.listdir(env_dir)) if os.path.isdir(env_dir) else []
check("at least one campaign envelope is committed", bool(envelopes))
campaign_records = {}
seen_campaigns = set()
for name in envelopes:
    rel = "%s/envelopes/%s" % (BD, name)
    rec_rel = "%s/records/%s" % (BD, name)
    if not exists(rec_rel):
        check("%s has a record of the same name" % name, False, rec_rel)
        continue
    check("%s has a record of the same name" % name, True)
    rec = load(rec_rel)
    campaign_records[rel] = rec
    seen_campaigns.add(rec.get("campaign"))
    # schema_version, envelope, staged-model hash and status are bench_checks'
    # check_paired_record (issue #238); the fleet jobs, seed and N and the expectation are
    # this suite's own record checks.
    check_paired_record(checks, name, rel, rec)
    # The fleet job ids are the out-of-band handle for re-reading a run against the
    # fleet's own logs, and a split campaign runs as several jobs, so "at least one id,
    # and an id for every job" is the check -- not "the job id", which only a one-job
    # run has.
    jobs = rec.get("fleet_jobs")
    check("%s record names the fleet job(s) it ran as" % name,
          isinstance(jobs, list) and bool(jobs) and all(j.get("job_id") for j in jobs),
          json.dumps(jobs)[:200])
    check("%s record states its seed and N" % name,
          isinstance((rec.get("monte_carlo") or {}).get("seed"), int)
          and isinstance((rec.get("monte_carlo") or {}).get("n"), int))
    check("%s record reports its declared expectation as met" % name,
          (rec.get("expectation") or {}).get("met") is True,
          json.dumps(rec.get("expectation")))
    env = load(rel)
    check_envelope_coverage(checks, "%s covers every expanded unit with a verdict" % name, env)
    if rec.get("campaign") == "zero":
        pts = (rec.get("statistics") or {}).get("by_point") or []
        bad = [p["corner_id"] for p in pts if p.get("stddev") != 0.0 or p.get("min") != p.get("max")]
        check("zero control reports stddev exactly 0.0 at every one of its %d points" % len(pts),
              bool(pts) and not bad, str(bad))
        # And the stronger claim the same run supports for free: with its statistics off,
        # the Monte Carlo harness must land on the number the DETERMINISTIC item-5 grid
        # already recorded at the same point. Any difference means the two benches are
        # not solving the same circuit, which would invalidate every spread measured
        # against the item-5 envelope's window.
        # Which grid is the record's own follows the same-bytes rule (decision record 0027,
        # bench_checks.item5_on_bytes): a record on the live netlist's bytes is held to the
        # manifest's cited envelope, a record kept from superseded bytes to any committed
        # envelope measured on those bytes. A grid measured on other bytes is another circuit.
        live_sha = file_sha256(os.path.join(root, LIVE_DUT))
        grids = item5_on_bytes(root, ITEM5_BENCH, rec.get("source_file_sha256"))
        if live_sha and len(src) == 1 and rec.get("source_file_sha256") == live_sha:
            check("zero record on the live netlist is held to the cited item-5 envelope", src[0] in grids, str(grids))
            grids = [src[0]] if src[0] in grids else grids
        reproduced = []
        for g in grids:
            grid = {c["corner_id"]: m["value"] for c in load(g)["corners"]
                    for m in c["measurements"] if m["name"] == MEAS}
            reproduced.append((g, [(p["corner_id"], p.get("mean"), grid.get(p["corner_id"]))
                                   for p in pts if grid.get(p["corner_id"]) != p.get("mean")]))
        check("zero control reproduces an item-5 grid measured on its own bytes exactly at all %d shared points (%s)"
              % (len(pts), ", ".join(grids)), bool(pts) and any(not off for _, off in reproduced),
              json.dumps(reproduced[0][1][:4]) if reproduced else "no candidate envelope")
for required in ("line", "zero", "inflated"):
    check("campaign %r has a committed envelope" % required, required in seen_campaigns,
          str(sorted(c for c in seen_campaigns if c)))

# ---- 8. the committed klt yield report ---------------------------------------------------
y_dir = os.path.join(root, BD, "yield")
reports = sorted(f for f in (os.listdir(y_dir) if os.path.isdir(y_dir) else [])
                 if f.endswith(".yield.json"))
check("a klt yield report is committed", bool(reports))
cited_reports = {entry["file"] for entry in manifest["evidence"].get("6", [])}
checked_reports = set()
live_sha = file_sha256(os.path.join(root, LIVE_DUT))
for name in reports:
    rel = "%s/yield/%s" % (BD, name)
    rep = load(rel)
    is_cited = rel in cited_reports
    der = {}
    entry = next((m for m in rep.get("measurements") or [] if m.get("name") == MEAS), None)
    check("%s grades the bench's measurement %r" % (name, MEAS), entry is not None)
    if entry is None:
        continue
    samples_rel = "%s/yield/%s" % (BD, name.replace(".yield.json", ".samples.json"))
    check("%s has its sample-set document committed beside it" % name, exists(samples_rel),
          samples_rel)
    if exists(samples_rel):
        der = load(samples_rel).get("derivation") or {}
        for role in ("nominal", "negative_control"):
            p = (der.get(role) or {}).get("path")
            check("%s sample set's %s source is a committed envelope (%s)" % (name, role, p),
                  bool(p) and exists(p))
    rec_rel = "%s/yield/%s" % (BD, name.replace(".yield.json", ".yield-record.json"))
    check("%s has a yield-step record beside it" % name, exists(rec_rel), rec_rel)
    if exists(rec_rel):
        yr = load(rec_rel)
        # The report does not carry the klt build that produced it, and this host's own
        # `klt` cannot produce it (no klt_yield_native). The record is the only place the
        # build is written down, so an empty one would leave the cited artifact unattributed.
        check("%s yield record names the klt build that produced the report" % name,
              bool((yr.get("tool") or {}).get("version")),
              json.dumps(yr.get("tool")))
        for role in ("nominal_envelope", "negative_control_envelope", "limits", "sample_set"):
            src_ = (yr.get("inputs") or {}).get(role) or {}
            recorded_path = src_.get("file")
            recorded_sha = src_.get("sha256")
            observed_sha = file_sha256(os.path.join(root, recorded_path)) if recorded_path else None
            check("%s yield record's %s input matches its recorded SHA-256" % (name, role),
                  observed_sha is not None and observed_sha == recorded_sha,
                  "%s: recorded %s, observed %s" % (recorded_path, recorded_sha, observed_sha))
        if is_cited:
            checked_reports.add(rel)
            inputs = yr.get("inputs") or {}
            check("item-6 citation %s uses its recorded sample set" % rel,
                  rep.get("samples") == samples_rel == inputs.get("sample_set", {}).get("file"))
            check("item-6 citation %s uses the current Vref reporting window" % rel,
                  inputs.get("limits", {}).get("file") == limits_rel and rep.get("limits") == limits_rel)
            for role, input_key, config_key in (
                ("nominal", "nominal_envelope", "nominal_campaign"),
                ("negative_control", "negative_control_envelope", "negative_control_campaign"),
            ):
                source = der.get(role) or {}
                path = source.get("path")
                campaign = campaign_records.get(path, {})
                recorded = inputs.get(input_key) or {}
                check("item-6 citation %s binds its %s sample source" % (rel, role),
                      path and path == recorded.get("file")
                      and source.get("content_hash") == "sha256:" + (recorded.get("sha256") or ""))
                check("item-6 citation %s uses a current %s campaign" % (rel, role),
                      live_sha is not None and campaign.get("source_file_sha256") == live_sha
                      and campaign.get("campaign") == ycfg.get(config_key)
                      and campaign.get("status") == "ok", str(path))
    nc = entry.get("negative_control") or {}
    check("%s negative control reached a verdict" % name,
          nc.get("verdict") in ("detected", "not_detected", "not_applicable"),
          repr(nc.get("verdict")))
    check("%s reports a sample-size verdict" % name,
          (entry.get("sample_size") or {}).get("verdict") in ("sufficient", "insufficient"),
          repr((entry.get("sample_size") or {}).get("verdict")))
    check("%s publishes a confidence interval with its yield" % name,
          ((entry.get("yield") or {}).get("empirical") or {}).get("confidence_interval")
          is not None)

# ---- 9. the manifest's item-6 declaration ------------------------------------------------
check_manifest_spec_rows(checks, manifest, "6", require_citations_exist=True)
check("all item-6 citations have a checked yield report", checked_reports == cited_reports,
      sorted(cited_reports - checked_reports))

# ---- 10. a shard the fleet refused is a paired failed record, not a dangling envelope ------
# The header's "Refused-submit control" paragraph says what is pinned and why. The stubs
# answer only what the runner asks of them: `klt sim` prints the envelope it was given,
# klt's own shape for a lost shard (those units `error`, one `lost_shard` diagnostic naming
# the shard and carrying the refusal code), and exits as klt does; `klt --version`,
# `ngspice --version` and `git rev-parse` answer one line each.
JOBS = ("klt-sim-8c053b0c91f5", "klt-sim-6383dfd7f751")
POINTS, DRAWS = ("typ/3.300V/27C", "wcs/3.630V/125C"), 4
SUBMIT = ["sim", "--backend", "batch", "--wait-for-capacity", "600"]


def refusal(shard):
    """The `lost_shard` message klt publishes on every unit of batch shard `shard` whose
    launch it gave up on: the shard's exception text, ending in the refusal code."""
    return ("shard lost: shard %d: launch refused: no Spot capacity for profile sim "
            "(capacity wait budget of 600s exhausted) [remote job %s: unknown] "
            "(capacity wait budget of 600s exhausted) [batch_no_capacity]" % (shard, JOBS[shard]))


def lost_entry(shard):
    """What the record's `lost_shards` is to say about refused shard `shard`."""
    return {"shard": shard, "code": "batch_no_capacity", "message": refusal(shard),
            "units": DRAWS, "unit_ids": ["%s/mc%d" % (POINTS[shard], k) for k in range(DRAWS)]}


def rollup(values, errored, n):
    """A `monte_carlo` statistics block: `n` samples drawn, `errored` of them, and the
    statistics of those that produced a number."""
    return {"n": n, "errored": errored, "inconclusive": 0,
            "mean": sum(values) / len(values) if values else None,
            "stddev": (0.0 if len(values) == 1 else 0.001) if values else None,
            "min": min(values) if values else None, "max": max(values) if values else None,
            "quantiles": {}, "sigma_window": {}}


def fleet_unit(shard, k, lost):
    """Unit `k` of the point shard `shard` ran, as klt reports it. `lost` is a unit of a
    shard that never ran: no numbers, and the one diagnostic that says why."""
    process, supply, temperature = POINTS[shard].split("/")
    unit = {"corner_id": "%s/mc%d" % (POINTS[shard], k), "process": process,
            "supply_v": {"Vvdd": float(supply[:-1])}, "temperature_c": float(temperature[:-1]),
            "artifacts": {"log": None, "raw": None, "waveform": None, "deck": None},
            "monte_carlo": {"sample_index": k, "seed": 1000 + k, "process_seed": 2000 + k,
                            "mismatch_seed": 3000 + k, "seed_scope": "point"}}
    if lost:
        unit.update(status="error", runtime_s=0.0, engine_exit_code=None,
                    engine_killed_by_signal=None,
                    measurements=[{"name": "vref_v", "value": None, "unit": "V",
                                   "status": "error", "margin": None}],
                    diagnostics=[{"severity": "error", "code": "lost_shard",
                                  "message": refusal(shard)}])
    else:
        unit.update(status="pass", runtime_s=0.3, engine_exit_code=0, engine_killed_by_signal=None,
                    measurements=[{"name": "vref_v", "value": 1.197 + 0.001 * k, "unit": "V",
                                   "status": "pass", "margin": None}],
                    diagnostics=[])
    return unit


def fleet_job(job_id):
    """One `environment.remote.fleet` entry: a job that ran and reported the models it loaded."""
    return {"job_id": job_id, "state": "done", "exit_code": "0", "instance_type": "m7i.4xlarge",
            "lifecycle": "spot", "elapsed_seconds": 13, "runner_klt_version": "0.10.0",
            "runner_compatibility": "match",
            "runner_model_inputs": [{"name": "cornerPNP.lib", "sha256": "1" * 64}]}


def fleet_response(lost):
    """`klt sim --format json` for a two-point, DRAWS-draw campaign split over two shards,
    one point each, the shards in `lost` refused for lack of capacity. klt publishes
    `environment.remote.fleet` -- a job block per shard, null for a lost one -- only once
    at least one shard reported back, and marks the run resumable either way."""
    units = [fleet_unit(i, k, i in lost) for i in range(len(POINTS)) for k in range(DRAWS)]
    unrun = sum(1 for u in units if u["status"] == "error")
    remote = {"max_concurrent_jobs": 3, "runner_compatibility": "match"}
    if len(lost) < len(POINTS):
        # klt's own roll-ups of the list (sim_batch_features.attach_fleet_rollups): the
        # non-null shards' ids in shard order, null left out.
        remote.update(fleet=[None if i in lost else fleet_job(JOBS[i]) for i in range(len(POINTS))],
                      job_ids=[JOBS[i] for i in range(len(POINTS)) if i not in lost])
    if unrun:
        remote.update(unrun_units=unrun, resumable=True)
    by_corner = []
    for i in range(len(POINTS)):
        ran = [u["measurements"][0]["value"] for u in units[i * DRAWS:(i + 1) * DRAWS]
               if u["status"] == "pass"]
        by_corner.append(dict(rollup(ran, DRAWS if i in lost else 0, DRAWS), corner_id=POINTS[i]))
    values = [u["measurements"][0]["value"] for u in units if u["status"] == "pass"]
    return {"schema_version": 4, "netlist": {"path": None, "scope": "external"},
            "status": "error" if unrun else "pass", "corner_count": len(units),
            "passed": len(units) - unrun, "failed": 0, "errored": unrun, "inconclusive": 0,
            "corners": units,
            "measurements": [{"name": "vref_v", "unit": "V",
                              "status": "pass" if not unrun else "error", "limits": None,
                              "monte_carlo": dict(rollup(values, unrun, len(units)),
                                                  by_corner=by_corner)}],
            "environment": {
                "backend": "batch",
                "monte_carlo": {"n": DRAWS, "seed": 7, "vary": "both", "seed_scope": "point",
                                "k_sigma": 3.0},
                "staged_model_inputs": [{"name": "cornerPNP.lib", "kind": "library",
                                         "sha256": "1" * 64}],
                "remote": remote}}


def run_mc_runner(lost, suffix=""):
    """Run the real sim/mc-run.sh in a throwaway bench tree on fleet_response(lost), the
    stubbed submit answering with it. Returns (exit code, whole output, `klt sim`'s argv,
    the response, [envelope names, their text], [record names, their text]); a text is None
    unless exactly one file was written."""
    response = fleet_response(lost)
    # The malformed-request suite can copy this entire checkout onto a noexec TMPDIR.
    for parent in (tempfile.gettempdir(), root, os.getcwd()):
        noexec = os.statvfs(parent).f_flag & getattr(os, "ST_NOEXEC", 0)
        if noexec or not os.access(parent, os.W_OK | os.X_OK):
            continue
        tree = tempfile.mkdtemp(prefix="mc-run-fleet-refusal-", dir=parent)
        break
    else:
        sys.exit("FAIL mc-run.sh fixture needs a writable, executable TMPDIR for its stubs")
    try:
        def put(rel, text):
            path = os.path.join(tree, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as fh:
                fh.write(text)

        for rel in ("sim/mc-run.sh", "sim/runner-lib.sh", "sim/tools/cm5_record.py",
                    "sim/pdk.json"):
            put(rel, open(os.path.join(root, rel)).read())
        put("sim/env.sh", 'export CM5_PDK_REVISION=rev CM5_NGSPICE_MODELS="$SIM_DIR/models" '
                          'CM5_OSDI_DIR="$SIM_DIR/osdi"\n')
        put("sim/osdi/psp103.osdi", "")
        put("reuse.lock.json", json.dumps({"sources": [
            {"repo": "example/source", "commit": "0" * 40, "mode": "pin",
             "paths": ["design/sg13cmos5l/netlist/bandgap_top.spice"]}]}))
        # The DUT cm5_stage_dut accepts: its commented-out top block, one leaf, an .end card.
        put("design/sg13cmos5l/netlist/bandgap_top.spice",
            "**.subckt bandgap_top vdd vss vref\nXcore vdd vref vss bandgap_core\n**.ends\n"
            ".subckt bandgap_core vdd vref vss\nR1 vdd vref 1k\n.ends bandgap_core\n.end\n")
        put("sim/%s/deck.cir.tmpl" % BENCH,
            "* the runner's deck contract, as small as it renders\n"
            "Vvdd vdd 0 dc @@VDD@@\n@@STAT_SCALE_BLOCK@@\n"
            '.include "@@WORK@@/bandgap_top.spice"\nXdut vdd vref vss sg13cmos5l_bandgap_top\n')
        put("sim/%s/request.json" % BENCH, json.dumps({"netlist": "deck.cir"}))
        put("sim/%s/bench.json" % BENCH, json.dumps({
            "bench": BENCH, "kind": "closed-loop-vref-statistical-mc", "spec_rows": [],
            "testbench": "sim/%s/deck.cir.tmpl" % BENCH, "deck_template": "deck.cir.tmpl",
            "criteria": "c", "osdi": ["psp103"], "deck_substitutions": {"VDD": "3.3"},
            "campaigns": [{"name": "line", "role": "population", "request": "request.json",
                           "stat_scale": 1, "expect": "spread"}],
            "stat_scale_params": {}, "yield": {"measurement": "vref_v"}}))
        put("klt-response.json", json.dumps(response, indent=1) + "\n")
        put("bin/klt", """#!/bin/sh
# klt stub: `klt sim` answers with the fleet response it was given and exits as klt does
case "$1" in
  --version) echo "klt-stub" ;;
  sim)
    printf '%%s\\n' "$@" > "$MC_TEST_ROOT/klt-sim-argv.txt"
    cat "$MC_TEST_ROOT/klt-response.json"
    echo "klt sim: %d of %d shard(s) lost" >&2
    exit %d ;;
  *) echo "klt stub: unexpected arguments: $*" >&2; exit 9 ;;
esac
""" % (len(lost), len(POINTS), 1 if lost else 0))
        put("bin/ngspice", '#!/bin/sh\necho "** ngspice-46.1 : x"\n')
        put("bin/git", "#!/bin/sh\necho 0123abc\n")
        # Give the runner a private PATH with just its stubs and the utilities it uses.
        # Even if a stub stops working, there is no host klt to submit the campaign.
        path = os.path.join(tree, "bin")
        for tool in ("bash", "cat", "cp", "cut", "date", "dirname", "grep", "mkdir", "python3",
                     "rm", "sha256sum", "tail"):
            host_tool = shutil.which(tool)
            if host_tool is None:
                sys.exit("FAIL mc-run.sh fixture needs %s on PATH" % tool)
            os.symlink(os.path.abspath(host_tool), os.path.join(path, tool))
        for tool in ("klt", "ngspice", "git"):
            stub = os.path.join(path, tool)
            os.chmod(stub, 0o755)
            if shutil.which(tool, path=path) != stub:
                sys.exit("FAIL mc-run.sh fixture cannot execute its %s stub" % tool)
        proc = subprocess.run(["bash", os.path.join(tree, "sim/mc-run.sh"), "line"],
                              capture_output=True, text=True, env={"PATH": path, "MC_TEST_ROOT": tree,
                                                             "CM5_MC_WORK_SUFFIX": suffix})
        bench = os.path.join(tree, "sim", BENCH)

        def written(sub):
            """The names under sim/<bench>/<sub>/ and the text of the file, when exactly one."""
            names = sorted(os.listdir(os.path.join(bench, sub)))
            text = None
            if len(names) == 1:
                with open(os.path.join(bench, sub, names[0])) as fh:
                    text = fh.read()
            return names, text

        argv_file = os.path.join(tree, "klt-sim-argv.txt")
        argv = open(argv_file).read().splitlines() if os.path.exists(argv_file) else None
        return (proc.returncode, proc.stdout + proc.stderr, argv, response,
                written("envelopes"), written("records"),
                open(os.path.join(tree, "sim/build", BENCH + suffix, "deck.cir")).read())
    finally:
        shutil.rmtree(tree, ignore_errors=True)


# (what the fleet answered, the shards it refused, the runner's exit, the record's status,
#  the record's `lost_shards`, the job ids its `fleet_jobs` summarizes, its
#  `models_staged.hashes_match` -- None: nothing ran, so nothing to bind -- and what the
#  NOT PASSED line says about the shards). The control is last: the same tree and the same
#  stub, both shards run.
CASES = (
    ("a shard the fleet refused (batch_no_capacity)", (1,), 5, "failed", [lost_entry(1)],
     [JOBS[0]], True, "1 of 2 shard(s) lost: shard 1 [batch_no_capacity]: 4 unit(s)"),
    ("every shard refused, so the response carries no fleet list", (0, 1), 5, "failed",
     [lost_entry(0), lost_entry(1)], [], None,
     "no fleet job reported back; shard 0 [batch_no_capacity]: 4 unit(s); "
     "shard 1 [batch_no_capacity]: 4 unit(s)"),
    ("the control, both shards run", (), 0, "ok", [], list(JOBS), True, None),
)
for what, lost, want_code, want_status, want_lost, want_jobs, want_match, want_note in CASES:
    code, out, argv, response, (envelopes, envelope), (records, record_text), _ = run_mc_runner(lost)
    record = json.loads(record_text) if record_text else {}
    last = (out.rstrip().splitlines() or [""])[-1]
    check("mc-run.sh: %s exits %d" % (what, want_code), code == want_code,
          "exit %s, last line %r" % (code, last))
    check("  ... with no Python traceback", "Traceback" not in out, last)
    check("  ... from the unchanged fleet submit (--backend batch --wait-for-capacity 600)",
          argv is not None and argv[:len(SUBMIT)] == SUBMIT, json.dumps(argv))
    check("  ... and writes the envelope with a record of the same name",
          len(envelopes) == 1 and envelopes == records,
          "envelopes %s, records %s" % (envelopes, records))
    check("  ... the envelope being klt's response, whole",
          envelope is not None and json.loads(envelope) == response,
          "no envelope written" if envelope is None else "differs from the stubbed response")
    check("  ... the record %s and pointing at that envelope" % want_status,
          bool(envelopes) and record.get("status") == want_status
          and record.get("envelope") == "%s/envelopes/%s" % (BD, envelopes[0] if envelopes else ""),
          "status %r, envelope %r" % (record.get("status"), record.get("envelope")))
    check("  ... carrying %s" % ("the lost shard(s) as the response published them: code, "
                                 "shard and lost units" if want_lost else "no lost shard"),
          record.get("lost_shards") == want_lost, json.dumps(record.get("lost_shards")))
    check("  ... and the %d job(s) that reported back summarized, models %s"
          % (len(want_jobs), "bound" if want_match else "unbound"),
          [j.get("job_id") for j in record.get("fleet_jobs") or []] == want_jobs
          and (record.get("models_staged") or {}).get("hashes_match") is want_match,
          "fleet_jobs %s, models_staged %s" % (json.dumps(record.get("fleet_jobs")),
                                               json.dumps(record.get("models_staged"))))
    if want_note:
        check("  ... the NOT PASSED line naming the lost shard(s) and the refusal",
              "NOT PASSED" in last and want_note in last, repr(last))

# $CM5_MC_WORK_SUFFIX moves where a campaign runs and must not move its deck_sha256: the
# record hashes the render for the unsuffixed scratch directory (PR #323 review).
for suffix in ("", "-zero"):
    *_, (_, record_text), deck = run_mc_runner((), suffix)
    got = json.loads(record_text or "{}").get("deck_sha256")
    want = hashlib.sha256(deck.replace(BENCH + suffix, BENCH).encode()).hexdigest()
    check("mc-run.sh: with work suffix %r the deck names that scratch directory" % suffix,
          "/sim/build/%s%s/" % (BENCH, suffix) in deck)
    check("  ... and deck_sha256 is that of the unsuffixed render", got == want,
          "%s vs %s" % (got, want))

sys.exit(checks.finish("all Monte Carlo bench consistency checks passed"))
PY
