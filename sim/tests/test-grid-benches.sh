#!/usr/bin/env bash
# Offline consistency test for the five T1-item-5 PVT-grid benches (issue #30). Needs only bash
# and python3: no PDK, no ngspice, no klt, no network. Run: bash sim/tests/test-grid-benches.sh
#
# What it guards, and why each one can break silently:
#
#  1. Every bench directory sim/grid-run.sh can be pointed at is well formed, and the deck
#     template and request bench.json names really exist.
#  2. A bench's `spec_row` tags, its bench.json `spec_rows`, and the rows the manifest cites it
#     for all agree. If they drift, `klt signoff` reports the row `uncovered` and item 5 silently
#     loses coverage -- a manifest-only edit is enough to cause it.
#  3. Every row the manifest declares under `spec_rows.5` is either cited or a declared gap, and
#     every row id appears in spec/target-spec.md's Row id column. A typo'd row id would
#     otherwise read as an uncovered row with no hint of where it came from.
#  4. Every graded (`limits`-bearing) measurement tagged with a spec row is reachable: derived
#     coverage needs a PASSING, limits-bearing, tagged measurement, so a tag on a measurement
#     with no `limits` covers nothing.
#  5. No committed request names a path that only exists on the submitting host: `klt sim`
#     refuses those on `batch` (`models_lib_host_path`), and the point of the shape is that one
#     request serves a local probe and the fleet grid.
#  6. The deck templates carry no SPICE title line and no `.control` block (issue #19: `klt sim`
#     `.include`s the generated deck, so line 1 is not in title position and a `.control` block
#     would never run), and every `@@PLACEHOLDER@@` a template uses is one bench.json supplies.
#  7. Every committed envelope a manifest citation names exists, is graded exactly as the
#     bench declares (passing, or failing with the declared row set and point count -- see
#     `expected_failure` in bench.json), returns a verdict for every expanded point with no
#     errored or inconclusive ones, and is append-only paired with a record of the same name
#     that carries `schema_version`.
#  8. The five benches' whole `corners` mappings are identical to each other, axis by
#     axis (process, supply_v, temperature_c -- decision record 0011's §PVT grid), and
#     the (corner file, section) pairs they select are exactly `REQUIRED` in
#     sim/tools/check-model-sections.py minus the one non-corner entry
#     (`cornerPNP.lib` `stat`). That checker exists to prove at pin time that the
#     sections the benches select resolve in the PDK, but it proves it for its own
#     hand-written list: edit a request's `section` -- or a `REQUIRED` entry -- alone and
#     every offline test stayed green while "12/12 required sections found" described
#     sections no bench uses. `REQUIRED` is imported from the checker here, never retyped.
#     Two ratified deviations are declared rather than ignored: closed-loop-vref-pvt-boxtc
#     sweeps temperature inside its analysis (`dc temp -40 125 1`) and so carries no
#     `corners.temperature_c` (an undeclared omission fails), and an axis a bench adds
#     beyond the reference's keys (0011 §4, closed-loop-startup's `supply_waveforms`) is
#     an addition, not a divergent value. Before issue #101 only `corners.process` was
#     compared, so a request edited to a new supply or temperature axis left every offline
#     test green.
#
# Negative controls (each run while writing it, decision record 0011): retagging one manifest
# citation's `rows` to `psrr_dc_typo` fails check 2 ("closed-loop-psrr manifest rows equal
# bench.json's spec_rows") AND check 3 ("every declared row is cited or a declared gap:
# unaccounted: ['psrr_dc']"); changing closed-loop-psrr's declared `failing_points` from 24 to
# 23 fails check 7 ("failing point count equals the declared 23: 24 failing"); deleting its
# `expected_failure` block altogether fails check 7 twice ("cited envelope status is pass as
# declared: fail", "record status is ok as declared: failed"). All exit 1.
#
# Negative controls for check 8 (issue #61), each run while writing it and reverted before
# commit: (a) changing closed-loop-psrr's `wcs` MOS `section` from `mos_ss` to `mos_zz` fails
# twice -- "closed-loop-psrr corners.process equals closed-loop-vref-pvt's: corner 2: ('wcs',
# [... ('cornerMOShv.lib', 'mos_zz') ...]) vs ('wcs', [... ('cornerMOShv.lib', 'mos_ss')
# ...])" and "closed-loop-psrr selects exactly REQUIRED minus cornerPNP.lib:stat: missing
# [('cornerMOShv.lib', 'mos_ss')]; unexpected [('cornerMOShv.lib', 'mos_zz')]". (b) deleting
# the ("cornerRES.lib", "res_wcs") entry from the checker's `REQUIRED` fails once per bench --
# "<bench> selects exactly REQUIRED minus cornerPNP.lib:stat: missing []; unexpected
# [('cornerRES.lib', 'res_wcs')]". Both exit 1. Edge case, same method: replacing one
# closed-loop-iq `sections` entry with the string "cornerRES.lib:res_wcs" is reported as
# "closed-loop-iq corner 'wcs' sections entry is an object: 'cornerRES.lib:res_wcs'" (exit 1),
# not a Python traceback. Inventoried as a T1 item-10 hygiene check (attest/item10.json), so CI
# re-runs it through `klt signoff --attest 10 --check`.
#
# Negative controls for the whole-corners comparison (issue #101), each run while writing
# it and reverted before commit: (a) editing closed-loop-iq's `corners.supply_v` to
# {"Vvdd": [2.97, 3.3, 3.5]} fails once, naming the bench and the axis -- "closed-loop-iq
# corners.supply_v equals closed-loop-vref-pvt's: {"Vvdd": [2.97, 3.3, 3.5]} vs
# {"Vvdd": [2.97, 3.3, 3.63]}". (b) editing closed-loop-psrr's `corners.temperature_c` to
# [-40, 27, 150] fails once, same shape ("closed-loop-psrr corners.temperature_c equals
# closed-loop-vref-pvt's: [-40, 27, 150] vs [-40, 27, 125]"). (c) emptying
# `DECLARED_AXIS_OMISSIONS` fails once -- "closed-loop-vref-pvt-boxtc omits
# corners.temperature_c only if it declares the axis in-analysis: undeclared omission". (d)
# giving boxtc a divergent `corners.temperature_c` while it still declares the omission
# fails twice -- the equality check above plus "closed-loop-vref-pvt-boxtc declares
# corners.temperature_c in-analysis and so omits it: stale declaration:
# corners.temperature_c present". All exit 1.
#
# Negative controls for the substrate-tie half of check 6 (issue #83), each run while writing
# it and reverted before commit: (a) deleting the `.global sub!` card from
# closed-loop-startup's template fails once -- "sim/closed-loop-startup/deck.cir.tmpl deck
# template declares sub! global where it drives it: 0 .global cards naming sub! for 1 Vsub
# sub! cards", which is the exact pre-#83 state of all five decks and the thing no simulated
# value reveals. (b) widening the shared DC fixture's card (the vref.cir.tmpl that
# closed-loop-iq's bench.json names) to `.global sub! vdd` fails once -- "sim/
# closed-loop-vref-pvt/vref.cir.tmpl deck template's .global cards name only sub!:
# [['.global', 'sub!', 'vdd']]" -- so the card cannot quietly globalise a second net. (c)
# deleting closed-loop-psrr's `Vsub sub! vss dc 0` card fails TWICE -- "sim/closed-loop-psrr/
# deck.cir.tmpl deck template drives sub! with a Vsub card: 0 Vsub cards naming sub!" and
# "...declares sub! global where it drives it: 1 .global cards naming sub! for 0 Vsub sub!
# cards" -- so dropping the tie is caught as well as dropping the card, and a card left with
# nothing to make true is reported too. All exit 1.
#
# Negative controls for the DUT-wrapper half of check 6 (issue #80), each run while writing it
# and reverted before commit: (a) flipping sim/runner-lib.sh's CM5_DUT_PINS to the schematic
# export's own "vdd vss vref" order fails SIX times -- once per distinct deck template (the
# three fixtures; "sim/closed-loop-<bench>/deck.cir.tmpl Xdut card is runner-lib.sh's cell
# name and pin order: ['Xdut', 'vdd', 'vref', 'vss', ...] vs ['Xdut', 'vdd', 'vss', 'vref',
# ...]") and once on the extraction tie per committed netlist (three under
# sim/pex-bandgap-top/extracted/ as of this writing; "...extracted/20261113T123950Z-8422e4d.spice
# header equals the staged wrapper's cell name and pin order"), which is exactly the
# `pin_order_mismatch` klt would report one submitted grid later. (b) deleting the `Xdut`
# card from the shared DC fixture (the vref.cir.tmpl closed-loop-iq's bench.json names) fails
# once ("sim/closed-loop-vref-pvt/vref.cir.tmpl deck template instantiates the staged DUT
# exactly once: 0 Xdut cards"). Both exit 1.
#
# Negative controls for the reference-anchor axis guard (issue #109), each run while writing
# it and reverted before commit: check 8's cross-bench loops iterate the *reference's*
# corners keys, so an axis the reference (closed-loop-vref-pvt) itself omits is compared
# nowhere -- the new guard above requires the three ratified §PVT axes (process, supply_v,
# temperature_c; spec/target-spec.md, decision record 0011) present and non-empty on it.
# (a) deleting corners.supply_v from the reference request fails once -- "closed-loop-vref-pvt
# declares a non-empty corners.supply_v: null"; the four `corners.supply_v equals` comparisons
# cease to exist rather than fail, which is exactly the silent state this guard exists to end.
# (b) deleting corners.temperature_c fails twice -- the presence guard plus the pre-existing
# stale-declaration check ("closed-loop-vref-pvt declares a non-empty corners.temperature_c:
# null", "closed-loop-vref-pvt-boxtc declares corners.temperature_c in-analysis and so omits
# it: stale declaration: corners.temperature_c is not a reference axis") -- so the cover no
# longer depends on closed-loop-vref-pvt-boxtc continuing to declare that omission. (c)
# emptying corners.supply_v to {} fails FIVE times -- the guard ("closed-loop-vref-pvt
# declares a non-empty corners.supply_v: {}") plus the four pre-existing per-axis equality
# FAILs -- because emptiness was already caught once the key is present: the hole is key
# absence, so this control does not flip green-to-red. Edge case, same method: deleting the
# reference's whole `corners` mapping fails without a traceback -- the three guard FAILs
# ("...: null" for each axis) plus the stale-declaration and REQUIRED-selection failures
# downstream; since issue #197 the mapping FAIL ("closed-loop-vref-pvt declares corners as a
# mapping: None") and corner_pairs' own "closed-loop-vref-pvt declares corners.process as a
# list: None" are printed too. All exit 1.
#
# Malformed-request controls for the shape issue #197 found, run by
# sim/tests/test-malformed-request.sh: a request whose `corners` is a list, whose
# `corners.process[0].sections` is a number ("closed-loop-vref-pvt corner 'typ' declares
# sections as a list: 27"), whose top-level or step `measurements` holds a non-object entry
# ("closed-loop-psrr analysis_steps.measurements entry is an object: 1"), whose `options` or
# `models` is not a mapping, or whose `options.osdi_preload` is not a list or holds a
# non-string is reported as FAIL lines naming the bench and the key, and the suite runs to
# its closing "N failure(s)" line. `corners` is validated once per bench and the mapping
# reused by every comparison in check 8, so a wrong-typed one fails once and nothing after
# it raises on `.get`; corner_summary, the difference reporter, reads a malformed entry as it
# finds it because corner_pairs has already failed it by name. Before issue #197 each of
# these ended in a traceback with no FAIL line.
#
# Malformed-request control for the shape issue #245 found, same harness: a `lib` that is
# not a string ("corners.process[0].sections[0].lib: 5") is reported as "closed-loop-vref-pvt
# corner lib 5 is PDK-relative" beside corner_pairs' own "section entry names a lib and a
# section", and the suite runs to its closing "N failure(s)" line. Before issue #245 check 5
# walked the corners a second time, unvalidated, and raised on the number's `.startswith`
# with no FAIL line at all. That assertion is now the corners walk's, so check 8 collects the
# pairs once per loaded request whether or not the checker's REQUIRED imports.
#
# Malformed-bench controls for the shape issue #202 found, same harness: a bench.json whose
# `deck_template` is not a string or is absent fails once by name ("closed-loop-vref-pvt
# declares deck_template as a string: 5") and leaves both fixture loops of check 6, so the
# suite no longer ends on os.path.join or on a KeyError; a `testbench` that is not a string
# fails the same way inside the shared path check, which is skipped when either path cannot be
# normalised. A tagged measurement whose `spec_row` is truthy but not a string ("<bench>
# measurement 'vref_settle_v' declares spec_row as a string: [1]") is left untagged and the
# row-set checks of 2/4 report it, rather than raising on the set add. A falsy `spec_row` is
# skipped as before. Before issue #202 each of the truthy ones ended in a traceback.
#
# Malformed-bench controls for the shape issue #205 found, same harness: a bench.json whose
# `deck_substitutions` is not a mapping or whose `spec_rows` is not a list ("<bench> declares
# deck_substitutions as a mapping: 5", "<bench> declares spec_rows as a list: 5"), null included,
# fails once by name and reads empty, so check 6 reports the placeholders unsupplied and 2/4 the
# rows untagged rather than raising on set(); a truthy `expected_failure` that is not a mapping
# ("closed-loop-psrr declares expected_failure as a mapping: 5") reads empty, and its three
# comparisons in check 7 fail on it rather than raising on `.get`. A `bench` that is not a string
# ("<bench> bench.json 'bench' matches its directory: 5") is reported by CheckRunner.check as its
# repr. Before issue #205 each of these ended in a traceback.
# Issue #214 is the ABSENT `spec_rows` those value injections cannot reach: check 2/4 already
# read it as empty, and check 7's cited-envelope comparison now reads it through the same
# accessor ("<bench> declared failing rows equal bench.json's spec_rows") instead of raising on
# the subscript, which before #214 cut the suite off after check 7's coverage assertion.
#
# Runner-read keys, and the ones deliberately not validated (issue #211). `kind`, `criteria` and
# `osdi` are the three bench.json keys check 1 asserts PRESENT but whose value nothing here
# consumed, so "criteria: 5" passed silently and first failed in grid-run.sh, one submitted run
# later. Each is now type-checked where section 1 first reads the file, failure-only
# (bench_checks' check_runner_read_keys, shared with the MC suite): a well-typed value prints
# nothing, so a passing run's output is unchanged, and a wrong-typed one fails once by name
# ("<bench> declares criteria as a string: 5"). Deliberately NOT validated offline, a type test
# here only duplicating klt's own request validation or the bench being fixture-only: a
# bench.json's `_comment`; every request's `_comment`, `engine`, `netlist`, `analysis` and
# `batch`, which no suite consumes and `klt sim` or the runner reads; and every
# closed-loop-psrr-op key but its three fixture keys (`bench`, `request`, `spec_rows`, `kind`,
# `criteria` and `osdi` included), that bench not being in BENCHES.
#
# Malformed-bench control for a file that is not JSON (issue #220), same harness: a bench.json
# that is truncated or empty raises out of `load` itself, ahead of every shape guard, so there
# was no FAIL line at all -- not even the key-presence one -- and the suite ended on json.load's
# traceback. The five graded benches were already read behind section 1's try/except; the
# fixture loop's read of a bench section 1 left out of `meta` (the fixture-only
# closed-loop-psrr-op) was not. It is guarded the same way ("<bench> bench.json readable: ..."),
# failing once by name and skipping the bench, which is how the fixture groups and the per-bench
# placeholder check below already treat an absent one.
#
# Malformed-bench control for the document itself (issue #215), same harness: a bench.json whose
# top level is not an object fails once by name ("<bench> bench.json is an object: []") and the
# bench is skipped as an unreadable one is, so the benches after it and every later section still
# run. Before issue #215 a list passed the key-presence check's `in` and the very next `.get`
# ended the suite on a traceback after that one generic FAIL line; null or a number ended it on
# the `in` itself, with no FAIL line at all; and the fixture-only closed-loop-psrr-op raised the
# same way in the fixture loop, which now leaves every graded bench to section 1.
#
# Checks 3, 5 and 6, the per-bench deck_template/testbench path agreement and the cited
# envelopes' point coverage are shared with sim/tests/test-mc-bench.sh through
# sim/tests/bench_checks.py (issue #192), which also owns this suite's `check`/`load`
# helpers. The assertion names the negative controls above quote are emitted there
# unchanged. Since issue #238 the first read of a bench.json (section 1), the per-bench
# placeholder check of 6, the paired-record assertions of 7 and the corners.process walk
# of 8 are the module's too (load_bench_json, check_deck_placeholders, check_paired_record,
# iter_process_sections), under the same names.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import glob, importlib.util, json, os, sys

root, libdir = sys.argv[1], sys.argv[2]
sys.path.insert(0, libdir)
from bench_checks import (BASE_BENCH_KEYS, LIVE_DUT, CheckRunner, check_deck_path_agreement,
                          check_deck_placeholders, check_deck_template,
                          check_envelope_coverage, check_manifest_spec_rows,
                          check_paired_record, check_request_portability,
                          file_sha256, iter_process_sections, load_bench_json, read_runner_dut_contract,
                          require_list, require_mapping, require_objects)

checks = CheckRunner(root)
check, load = checks.check, checks.load

BENCHES = [
    "closed-loop-vref-pvt",
    "closed-loop-vref-pvt-boxtc",
    "closed-loop-psrr",
    "closed-loop-iq",
    "closed-loop-startup",
]

manifest = load("manifests/sg13cmos5l-bandgap.json")

# ---- 1. bench directories are well formed -----------------------------------------------
# Both reads below are bench_checks' load_bench_json (issue #238): unreadable JSON and a top
# level that is not an object fail once by name and the bench is skipped (issues #215, #220),
# and kind, criteria and osdi are type-checked at that first read, failure-only (issue #211).
# The request is this suite's own second read.
meta, requests = {}, {}
for b in BENCHES:
    m = load_bench_json(checks, b, BASE_BENCH_KEYS + ("request",),
                        "bench.json has every key grid-run.sh reads", prefix=b)
    if m is None:
        continue
    meta[b] = m
    try:
        requests[b] = load("sim/%s/%s" % (b, m["request"]))
    except Exception as exc:                                    # noqa: BLE001
        check("%s request readable" % b, False, str(exc))

# The sixth bench (issue #93, decision record 0015-psrr-dc-attribution) is ungraded and is
# deliberately not in BENCHES: item 5 cites exactly the five grids (asserted above), check 7
# iterates the cited manifests and check 8 the five grids' corners mapping -- none of which
# may grow. Its deck fixture and its placeholder supply, though, follow decision record 0017
# like any bench on an already-attested stimulus, so its bench.json joins the
# per-distinct-template fixture groups and the per-bench placeholder check only. It is read
# through the same helper, for just the three keys those checks read; a graded bench is not
# re-read here whatever became of it in section 1.
FIXTURE_BENCHES = BENCHES + ["closed-loop-psrr-op"]
m = load_bench_json(checks, "closed-loop-psrr-op",
                    ("testbench", "deck_substitutions", "deck_template"),
                    "bench.json has the keys the fixture checks read", prefix="closed-loop-psrr-op",
                    runner_read_keys=False, match_directory=False, exists_keys=("deck_template",))
if m is not None:
    meta["closed-loop-psrr-op"] = m

# ---- 2/4. spec_row tags vs bench.json vs the manifest -----------------------------------
cited = {}
for entry in manifest["evidence"]["5"]:
    bench = entry["file"].split("/")[1]
    cited[bench] = entry

check("manifest item 5 cites exactly the five grid benches",
      sorted(cited) == sorted(BENCHES), "%s vs %s" % (sorted(cited), sorted(BENCHES)))

for b in BENCHES:
    req = requests.get(b)
    if req is None:
        continue
    tagged, graded_tagged = set(), set()
    # Measurements are read through bench_checks' require_objects (issue #197): a
    # wrong-typed list or a non-object entry fails once by name and is dropped, so the
    # checks after it still run instead of raising on `.get`.
    for m in require_objects(checks, b, "measurements", req.get("measurements")):
        # A spec_row is a row id and goes into the two sets below, so a truthy value that is
        # not a string fails once by name and is not tagged, rather than raising on the add
        # (issue #202). A falsy one is skipped as before; the row-set checks below report the
        # measurement either leaves untagged.
        row = m.get("spec_row")
        if row and not isinstance(row, str):
            check("%s measurement %r declares spec_row as a string" % (b, m.get("name")),
                  False, repr(row))
        elif row:
            tagged.add(row)
            if m.get("limits"):
                graded_tagged.add(row)
    # step measurements may not carry spec_row at all; only top-level rows are claimed.
    # A request with no analysis_steps is the common case and reads empty silently.
    for step in require_objects(checks, b, "analysis_steps", req.get("analysis_steps", [])):
        for m in require_objects(checks, b, "analysis_steps.measurements",
                                 step.get("measurements", [])):
            check("%s step measurement %r carries no spec_row" % (b, m.get("name")),
                  "spec_row" not in m)
    # bench.json's spec_rows is a list of row ids that goes into the two sets compared below, so
    # a wrong-typed one fails once by name and reads empty rather than raising on set() (issue
    # #205); the row-set checks then report the bench's rows as untagged. An empty list is valid.
    declared = set(require_list(checks, b, "spec_rows", meta.get(b, {}).get("spec_rows", [])))
    check("%s request tags exactly bench.json's spec_rows" % b, tagged == declared,
          "tagged %s vs bench.json %s" % (sorted(tagged), sorted(declared)))
    check("%s every tagged row has a limits-bearing measurement" % b,
          tagged == graded_tagged, "ungraded: %s" % sorted(tagged - graded_tagged))
    check("%s manifest rows equal bench.json's spec_rows" % b,
          set(cited.get(b, {}).get("rows", [])) == declared,
          "manifest %s vs bench.json %s" % (sorted(cited.get(b, {}).get("rows", [])),
                                            sorted(declared)))

# ---- 3. the declared row set, and the spec's own Row id column ---------------------------
check_manifest_spec_rows(checks, manifest, "5")

# ---- 5. no host-local path in a committed request ---------------------------------------
for b, req in requests.items():
    check_request_portability(checks, b, req)

# ---- 6. deck templates ------------------------------------------------------------------
# The DUT wrapper (issue #80, decision record 0013): cm5_stage_dut emits the staged
# `.subckt` header and each deck instantiates it, so the cell name and the pin order live in
# TWO places that must agree. They are read from sim/runner-lib.sh here rather than retyped,
# the same discipline check 8 applies to the checker's REQUIRED: a drift between the staging
# header and an `Xdut` card would otherwise surface as an "unknown subckt" at load time on
# the fleet, one submitted grid later, instead of failing offline here.
dut_subckt, dut_pins, want_xdut = read_runner_dut_contract(checks)

# Fixture assertions run once per DISTINCT template, not once per bench (issue #99, decision
# record 0017): benches whose supply stimulus is already identical share one fixture
# (closed-loop-iq and closed-loop-vref-pvt-boxtc name closed-loop-vref-pvt/vref.cir.tmpl in
# their bench.json, and the ungraded closed-loop-psrr-op names closed-loop-psrr/deck.cir.tmpl),
# so six bench directories carry three fixtures between them -- checking the same file once
# per bench would re-read the same bytes and guard copies that no longer exist. The
# placeholder check stays per bench, further down: each bench's own deck_substitutions
# is read against the template its bench.json names, whatever directory that template sits in.
# Each bench's deck_template is resolved once, before the grouping, and reused by both loops
# below: this is the suite's first read of it, ahead of the shared path check. A deck_template
# that is not a string fails once by name (os.path.join raises on it), and one that is not a
# file was already failed by name in section 1 ("<bench> deck_template exists"). A bench with
# either leaves both loops rather than ending the suite on it (issue #202).
def named_template(bench, m):
    """The repo-relative deck template `bench`'s deck_template names, or None when there is
    none to group or read: the type is checked here, the file's existence in section 1."""
    tpl = m.get("deck_template")
    if not isinstance(tpl, str):
        check("%s declares deck_template as a string" % bench, False, repr(tpl))
        return None
    tpl_rel = os.path.normpath(os.path.join("sim", bench, tpl))
    return tpl_rel if os.path.isfile(os.path.join(root, tpl_rel)) else None


tpl_of = {}
for b in FIXTURE_BENCHES:
    if meta.get(b):
        tpl_of[b] = named_template(b, meta[b])
tmpl_benches, tmpl_text, body_by_tpl = {}, {}, {}
for b, tpl_rel in tpl_of.items():
    if tpl_rel is None:
        continue
    tmpl_benches.setdefault(tpl_rel, []).append(b)
    if tpl_rel not in tmpl_text:
        with open(os.path.join(root, tpl_rel)) as f:
            tmpl_text[tpl_rel] = f.read()

for tpl_rel in sorted(tmpl_benches):
    body_by_tpl[tpl_rel] = check_deck_template(checks, tpl_rel, tmpl_text[tpl_rel], want_xdut)

# Decision record 0017, section 2: no two templates named by any bench.json may have equal
# card bodies. Sharing is by filename, so a stimulus edit that silently moves several
# benches' generated decks -- converging one named fixture's cards onto another's -- must
# fail here and force the convention (repoint the benches at the one fixture they now
# share), not pass as a routine edit of an inventoried file.
tpl_order = sorted(body_by_tpl)
body_dupes = [(a, b) for i, a in enumerate(tpl_order)
              for b in tpl_order[i + 1:] if body_by_tpl[a] == body_by_tpl[b]]
check("no two named deck templates share identical card bodies", not body_dupes,
      "identical card bodies: %s" % (body_dupes,))

# Per bench: every @@PLACEHOLDER@@ the template this bench names uses must be one its own
# deck_substitutions (plus the runner's @@WORK@@) supplies. A shared fixture carries exactly
# the placeholders its stimulus needs; a bench repointed at it supplies the same map.
# bench_checks' check_deck_placeholders reads deck_substitutions through require_mapping
# (issue #205): a wrong-typed or absent one fails once by name and reads empty, and the check
# reports what is unsupplied.
for b in FIXTURE_BENCHES:
    m = meta.get(b)
    if not m or tpl_of.get(b) is None:
        continue
    check_deck_path_agreement(checks, b, m)
    check_deck_placeholders(checks, b, tmpl_text[tpl_of[b]], m)

# The wrapper's pin ORDER is only correct relative to the extracted netlist: `klt pex` reuses
# the bench's positional Xdut line on both legs and fires pin_order_mismatch when the two
# headers hold the same pins in a different order (and flat_dut_mismatch with no wrapper at
# all). Every committed extracted netlist is checked, so a re-extraction that reorders the
# pins fails here offline rather than at the item-7 delta run (#32).
#
# Two wrapper contracts are committed (decision record 0025). The 0012-era extractions carry the
# three-pin block interface, which is `sim/runner-lib.sh`'s CM5_DUT_PINS; a runset-era record
# states its own header under `extraction.header_pins` -- the block pins plus the probe nets the
# benches measure, in the order `sim/pex-delta-run.sh` stages the PEX schematic DUT with -- and
# that list must be `sim/pex-bandgap-top/pex.json`'s `pins`, because the delta decks instantiate
# the pinned order, not whatever the extractor happened to write.
extracted = sorted(glob.glob(os.path.join(root, "sim/pex-bandgap-top/extracted/*.spice")))
check("a committed extracted netlist exists to check the wrapper against", bool(extracted))
pex_records = [json.load(open(p)) for p in
               glob.glob(os.path.join(root, "sim/pex-bandgap-top/records/*.json"))]
pex_pins = load("sim/pex-bandgap-top/pex.json")["pins"]
for path in extracted:
    rel = os.path.relpath(path, root)
    with open(path) as f:
        heads = [l.split() for l in f if l.upper().startswith(".SUBCKT ")]
    check("%s declares exactly one top .SUBCKT" % rel, len(heads) == 1, str(len(heads)))
    if len(heads) != 1:
        continue
    owners = [r for r in pex_records if r.get("extracted_netlist") == rel]
    check("%s is named by at least one committed item-7 record" % rel, bool(owners))
    declared = {tuple(r["extraction"]["header_pins"]) for r in owners if "header_pins" in r.get("extraction", {})}
    if declared:
        check("%s records agree on one header" % rel, len(declared) == 1, str(declared))
        want_head = [dut_subckt] + list(next(iter(declared)))
        check("%s header is pex.json's pin order (the delta decks' Xdut order)" % rel,
              want_head[1:] == pex_pins, "%s vs %s" % (want_head[1:], pex_pins))
    else:
        want_head = [dut_subckt] + (dut_pins or "").split()
    check("%s header equals the wrapper its records stage, cell name and pin order" % rel,
          heads[0][1:] == want_head, "%s vs %s" % (heads[0][1:], want_head))

# ---- 7. cited envelopes exist, are graded as declared, and are paired with a record ------
# An envelope that FAILS is still valid evidence -- since decision record 0011 §2 the grids
# are graded at the ratified Target, and `psrr_dc` misses it. What must never pass silently
# is an UNDECLARED failure, so a bench that expects one declares it in bench.json
# (`expected_failure`) with the exact point count. Any drift in that count, a failure on a
# bench that declares none, or a declared failure that stops happening, fails this test.
dut_sha256 = file_sha256(os.path.join(root, LIVE_DUT))
for b, entry in cited.items():
    rel = entry["file"]
    path = os.path.join(root, rel)
    if not os.path.isfile(path):
        check("%s cited envelope exists (%s)" % (b, rel), False)
        continue
    env = load(rel)
    exp = (meta.get(b) or {}).get("expected_failure")
    want_status = "fail" if exp else "pass"
    check("%s cited envelope status is %s as declared" % (b, want_status),
          env.get("status") == want_status, str(env.get("status")))
    check("%s cited envelope graded at least one limit" % b,
          (env.get("coverage") or {}).get("measurements_with_limits", 0) > 0)
    failed = env.get("failed") or 0
    check_envelope_coverage(checks, "%s cited envelope covers every expanded point" % b, env)
    if exp:
        # The block's truthiness above is the declaration; its contents are a mapping, and a
        # truthy one that is not fails once by name and reads empty rather than raising on .get
        # (issue #205). The three comparisons below then fail on it instead.
        exp = require_mapping(checks, b, "expected_failure", exp)
        # bench.json's spec_rows is read through the accessor check 2/4 uses (issue #214): an
        # absent key reads empty and fails this comparison by name rather than raising on the
        # subscript. The raw list, not check 2/4's set: this compares the order too.
        spec_rows = meta.get(b, {}).get("spec_rows", [])
        check("%s declared failing rows equal bench.json's spec_rows" % b,
              exp.get("rows") == spec_rows,
              "%s vs %s" % (exp.get("rows"), spec_rows))
        check("%s failing point count equals the declared %s" % (b, exp.get("failing_points")),
              failed == exp.get("failing_points"),
              "%s failing, declared %s" % (failed, exp.get("failing_points")))
        check("%s declared grid size equals the envelope's" % b,
              exp.get("of") == env.get("corner_count"),
              "%s vs %s" % (exp.get("of"), env.get("corner_count")))
    name = os.path.basename(rel)
    rec_rel = "sim/%s/records/%s" % (b, name)
    if not os.path.isfile(os.path.join(root, rec_rel)):
        check("%s cited envelope has a record of the same name" % b, False, rec_rel)
        continue
    rec = load(rec_rel)
    check("%s cited grid measured the current schematic" % b,
          dut_sha256 is not None and rec.get("source_file_sha256") == dut_sha256, rec_rel)
    want_rec = "failed" if (meta.get(b) or {}).get("expected_failure") else "ok"
    check_paired_record(checks, b, rel, rec, want_rec, " as declared")
    check("%s record spec_rows equal bench.json's" % b,
          rec.get("spec_rows") == meta.get(b, {}).get("spec_rows"))

# ---- 8. the five corners mappings agree, and agree with the checker's REQUIRED ----------
# sim/tools/check-model-sections.py is what proves (at the pin, against the real PDK) that
# every section these benches select is defined. It checks its own hand-written REQUIRED
# list, so nothing tied that list to the sections the committed requests actually select:
# a request edited to a new section name, or a REQUIRED entry edited alone, left every
# offline test green and the checker's "12/12 required sections found" then described
# sections no bench uses. The pairs are compared by basename because a request names the
# lib PDK-relative (checked in 5 above) while REQUIRED names the file only.
STAT_EXEMPT = ("cornerPNP.lib", "stat")   # mismatch section; no PVT grid corner selects it

# Every comparison in this section rereads `corners` -- the reference's axes, each bench's,
# the declared omissions and corner_pairs -- so it is validated once per bench here and the
# mappings reused: a wrong-typed one fails once by name and reads empty (issue #197), and no
# comparison after it raises on `.get`. An absent one reads empty the same way; the axis
# guards below then report each of its axes as null, as before.
corners_of = {}
for b, req in requests.items():
    corners_of[b] = require_mapping(checks, b, "corners", req.get("corners"))


def corner_pairs(bench, corners):
    """{(basename(lib), section)} a request selects. Malformed entries fail, never raise:
    the two lists are read through bench_checks' iter_process_sections, the walk the MC
    suite's sections_and_axes shares (issue #238)."""
    pairs = set()
    for corner, sections in iter_process_sections(checks, bench, bench, corners):
        for sec in sections:
            lib, section = sec.get("lib"), sec.get("section")
            if not isinstance(lib, str) or not isinstance(section, str):
                check("%s section entry names a lib and a section" % corner, False, json.dumps(sec))
                continue
            pairs.add((os.path.basename(lib), section))
    return pairs


def corner_summary(proc):
    """Compact [(name, [(lib basename, section), ...]), ...], for difference reporting.

    A reporter, not a checker: it reads a malformed entry as it finds it and never raises
    (issue #197), because corner_pairs has already failed that entry by name and this
    runs once per comparison that rereads the lists.
    """
    out = []
    for c in proc if isinstance(proc, list) else []:
        if not isinstance(c, dict):
            out.append((None, repr(c)))
            continue
        secs = []
        entries = c.get("sections")
        for s in entries if isinstance(entries, list) else []:
            if isinstance(s, dict):
                lib = s.get("lib", "")
                secs.append((os.path.basename(lib) if isinstance(lib, str) else lib,
                             s.get("section")))
        out.append((c.get("name"), secs))
    return out


def first_difference(got, ref_):
    """Name the first corner at which two corners.process lists differ."""
    a, b = corner_summary(got), corner_summary(ref_)
    for i in range(max(len(a), len(b))):
        x = a[i] if i < len(a) else None
        y = b[i] if i < len(b) else None
        if x != y:
            return "corner %d: %s vs %s" % (i, x, y)
    return "lists differ outside the (name, sections) summary"


ref = BENCHES[0]
ref_corners = corners_of.get(ref, {})
# Every cross-bench corners comparison below iterates the *reference's* keys, so an
# axis the reference omits is in neither loop and is compared nowhere -- the other
# benches' values for it read as additions, which decision record 0011 §4 accepts by
# design. The three ratified §PVT axes of spec/target-spec.md (Process/Temperature/
# Supply rows) must therefore be present and non-empty on the reference, or the
# comparison silently stops meaning anything for that axis (issue #109: deleting
# corners.supply_v from the reference request left every offline test green). The
# keys are hard-coded because the spec table names the axes in prose, not by request
# key; each keeps its request shape (process/temperature_c lists, supply_v a dict)
# so a reshaped axis fails this guard rather than merely reading empty.
PVT_AXIS_SHAPES = {"process": list, "supply_v": dict, "temperature_c": list}
for axis, shape in sorted(PVT_AXIS_SHAPES.items()):
    check("%s declares a non-empty corners.%s" % (ref, axis),
          isinstance(ref_corners.get(axis), shape) and bool(ref_corners.get(axis)),
          json.dumps(ref_corners.get(axis)))
# A bench may declare an axis it handles in-analysis instead of in the grid (decision
# record 0011): closed-loop-vref-pvt-boxtc sweeps temperature inside its analysis
# (`dc temp -40 125 1`), so it carries no `corners.temperature_c`. Any axis omitted
# without an entry here fails, so the exception is checked rather than assumed -- and a
# declaration that stops describing an omission fails too. An axis a bench *adds*
# beyond the reference's keys (0011 §4, closed-loop-startup's `supply_waveforms`) is an
# addition, not a divergent value, and is accepted.
DECLARED_AXIS_OMISSIONS = {("closed-loop-vref-pvt-boxtc", "temperature_c")}


def axis_difference(axis, got, ref_axis):
    """Name the first difference at which one corners axis diverges from the reference's."""
    if axis == "process":
        return first_difference(got, ref_axis)
    return "%s vs %s" % (json.dumps(got, sort_keys=True), json.dumps(ref_axis, sort_keys=True))


for b in BENCHES[1:]:
    if b not in requests or ref not in requests:
        continue
    corners = corners_of[b]
    ref_keys = set(ref_corners)
    for axis in sorted(ref_keys & set(corners)):
        check("%s corners.%s equals %s's" % (b, axis, ref),
              corners[axis] == ref_corners[axis],
              axis_difference(axis, corners[axis], ref_corners[axis]))
    for axis in sorted(ref_keys - set(corners)):
        check("%s omits corners.%s only if it declares the axis in-analysis" % (b, axis),
              (b, axis) in DECLARED_AXIS_OMISSIONS, "undeclared omission")
for bench, axis in sorted(DECLARED_AXIS_OMISSIONS):
    bench_corners = corners_of.get(bench, {})
    check("%s declares corners.%s in-analysis and so omits it" % (bench, axis),
          axis in ref_corners and axis not in bench_corners,
          "stale declaration: %s" % ("corners.%s present" % axis if axis in bench_corners
                                     else "corners.%s is not a reference axis" % axis))

# The validated corners walk runs once per loaded request here, outside the REQUIRED
# comparison below: it is where each section's lib is asserted PDK-relative (issue #245), so
# those library checks must not depend on an independent import having succeeded.
pairs_of = {b: corner_pairs(b, corners_of[b]) for b in BENCHES if b in requests}

# REQUIRED is imported from the checker by path -- the file name has a hyphen so it cannot be
# named by a plain import, and it is `__main__`-guarded so executing the module runs nothing.
required = None
checker_rel = "sim/tools/check-model-sections.py"
try:
    _spec = importlib.util.spec_from_file_location("cm5_check_model_sections",
                                                   os.path.join(root, checker_rel))
    _mod = importlib.util.module_from_spec(_spec)
    _spec.loader.exec_module(_mod)
    required = {tuple(pair) for pair in _mod.REQUIRED}
except Exception as exc:                                        # noqa: BLE001
    check("%s is importable and exports REQUIRED" % checker_rel, False, str(exc))

if required is not None:
    check("%s REQUIRED keeps the %s:%s exemption" % ((checker_rel,) + STAT_EXEMPT),
          STAT_EXEMPT in required, sorted(required))
    want = required - {STAT_EXEMPT}
    for b in BENCHES:
        if b not in requests:
            continue
        got = pairs_of[b]
        check("%s selects exactly REQUIRED minus %s:%s" % ((b,) + STAT_EXEMPT), got == want,
              "missing %s; unexpected %s" % (sorted(want - got), sorted(got - want)))

sys.exit(checks.finish("all grid-bench consistency checks passed"))
PY
