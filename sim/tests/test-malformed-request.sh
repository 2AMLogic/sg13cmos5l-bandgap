#!/usr/bin/env bash
# Offline negative controls for a malformed committed `klt sim` request, bench.json or
# yield-limits file (issues #194, #197, #202, #205, #211, #214, #215, #220). Needs only bash and python3:
# no PDK, no ngspice, no klt, no network.
# Run: bash sim/tests/test-malformed-request.sh
#
# What it guards, and why it can break silently:
#
# sim/tests/test-grid-benches.sh and sim/tests/test-mc-bench.sh are the offline gate on the
# committed benches, and each is one python3 heredoc: an uncaught exception anywhere in it
# ends the suite with a traceback, which both loses the FAIL line that names what is wrong
# and skips every assertion after it. A traceback is exit 1, so nothing downstream notices
# the difference -- only a reader does, and the reader sees a line number in a heredoc
# instead of the check that failed. Issue #192 consolidated the shared checks into
# sim/tests/bench_checks.py; issue #194 is the two sites that still raised on a malformed
# request: check_request_portability handing a non-string `netlist_source` to
# CheckRunner.check, which concatenates it, and the MC suite's sections()/axes()
# bare-indexing `corners` before any guarded check was reached. Issue #197 is the shape
# that remained after it: `.get()` on a wrong-typed container or a non-object entry, and a
# leaf compared with the wrong type, in a request (`measurements`, `monte_carlo` and its
# `n`, `options`, `models`, `corners`, `sections`, step measurements) and in the MC
# bench.json metadata (`yield` and its keys, a campaign's `stat_scale`, `deck_template`,
# `deck_substitutions`). Those sites now read through bench_checks' require_list /
# require_mapping / require_objects, which fail once by name and read empty. Issue #202 is the
# same shape on wrong-typed values #197 does not name, each at its first consumer: a bench.json's
# `deck_template` (os.path.join raises on a non-string), its `campaigns` list and each entry's
# `name` (a dict key and a subscript), `yield`'s campaign roles (a dict-key lookup an unhashable
# value raises on), the yield limits file's `measurements` (`.get` on a non-dict), and a
# measurement's `spec_row` (added to a set). Each is type-checked where it is first read.
# Issue #205 is the same shape on the grid bench.json keys #202 does not name, and in the
# reporting primitive itself: `deck_substitutions` and `spec_rows` (set() on a non-iterable) and
# `expected_failure` (`.get` on a non-mapping) are read through the same require_* guards, and
# a check whose detail is a raw non-string value (a bench.json's `bench`) is reported as its repr
# by CheckRunner.check instead of raising on the concatenation inside the FAIL path.
# Issue #211 is the bench.json keys a runner reads and both suites only asserted PRESENT:
# `kind`, `criteria` and `osdi`, and the MC `stat_scale_params`. Their value was consumed
# nowhere, so a wrong-typed one passed silently (exit 0, no FAIL line) -- the one shape this
# harness could not pin, a row asserting a FAIL. Each is now type-checked where a suite first
# reads the file, failure-only, so a passing run's output is unchanged.
# Issue #214 is the shape #205's value-injection survey could not reach, an ABSENT key: the grid
# suite's cited-envelope block re-subscripted a bench.json's `spec_rows` after check 2/4 had read
# it through `.get(..., [])`, so deleting it ended in a KeyError on the one bench that declares an
# `expected_failure`. It now reads empty through the same accessor and fails by name.
# Issue #215 is the document itself rather than a key in it: a bench.json whose top level is not
# an object. A list passed the key-presence check's `in` and the very next `.get` raised; null or
# a number raised on the `in` itself, before any FAIL line. Each suite now guards its first read
# of the top level: the grid suite fails once by name and skips the bench like an unreadable one,
# the MC suite reads it empty through require_mapping so every check after reports its own key.
#
# Issue #220 is a file that is not JSON at all -- truncated mid-key, or empty -- at the two first
# reads that had no readability guard: the grid suite's fixture loop (closed-loop-psrr-op is the
# one bench.json it reads) and the MC suite's section 1. json.load raised before any shape guard
# could run, so there was no FAIL line at all, not even the key-presence one, and the suite ended
# on a JSONDecodeError. Each read is now wrapped the way the grid suite's section 1 already was:
# fail once by name ("<bench> bench.json readable: ...") and skip the bench (grid) or read the
# whole file empty (MC), so the checks after it fail on their own keys. Such a file cannot be
# made by mutating a parsed document, so a row whose `path` is RAW writes `value` verbatim as the
# file's whole content.
#
# Issue #238 adds no shape: the MC suite's corners walk now runs through bench_checks'
# require_mapping / require_list / iter_process_sections like the grid suite's, so its FAIL
# lines carry their wording ("zero request declares corners as a mapping: None", "line request
# declares corners.supply_v as a mapping: [1]"), and the needle of the corners.supply_v row
# below says so. It also drops one probe row issue #205 had added that was a byte-for-byte
# copy of #207's `testbench is a number` row for the grid bench, which ran the same suite
# on the same input twice.
#
# Issue #245 is a numeric `lib`: check_request_portability walked the corners a second time,
# unvalidated, and called `.startswith` on a truthy one, so both suites ended on an
# AttributeError with no FAIL line and no failure summary. The lib is now asserted in the
# validated corners walk (bench_checks' iter_process_sections), so the two rows at the end of
# the list below fail once by name, each naming the bad library.
#
# Method: copy sim/, manifests/ and spec/ to a temp tree (each suite locates its root from
# its own path), inject ONE malformed value -- into a request, a bench.json or the yield-limits
# file, or in place of a bench.json's whole content --
# run the suite there, and assert four things
# -- exit 1, a FAIL line naming the malformed thing, the suite's own closing "%d failure(s)"
# line (printed only after its last assertion ran), and no "Traceback" anywhere in the
# output. The unmodified copy runs first as the control: a copy that failed for an unrelated
# reason would satisfy "exit 1 with a FAIL line" while proving nothing, so both suites must
# pass on the copy before any probe counts. Nothing here is committed to the bench trees:
# every mutation is written to the temp copy and discarded with it.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import json, os, shutil, subprocess, sys, tempfile

root, libdir = sys.argv[1], sys.argv[2]
sys.path.insert(0, libdir)
from bench_checks import LIVE_DUT, CheckRunner

checks = CheckRunner(root)
check = checks.check

GRID, MC = "sim/tests/test-grid-benches.sh", "sim/tests/test-mc-bench.sh"
SUITES = {GRID: "grid-bench", MC: "mc-bench"}
GRID_REQ = "sim/closed-loop-vref-pvt/request-45pt.json"
MC_REQ = "sim/closed-loop-vref-mc/request-mc-%s.json"
DEL = object()
# RAW in a row's `path` slot (issue #220): `value` is the file's whole content, written verbatim.
RAW = object()

# (suite, request, what the probe breaks, where in the request, replacement (DEL = remove; with
#  RAW as the path, the file's whole content), a word the FAIL line must carry). One entry per
#  site issue #194 names: the non-string `netlist_source` in both suites, each of the five keys
# the MC suite's sections()/axes() read, missing and wrong-typed, and the two bare indexes the
# survey found below them.
# Then issue #197: a wrong-typed container (`.get` on a non-dict), a non-object entry, and
# a leaf compared with the wrong type -- both suites for each shared field, both grid
# measurement sites, and the six MC bench.json keys whose absence ended in a KeyError.
# `campaigns[2]` is the `inflated` campaign. Issue #197's last group exercises the shapes that
# reach different branches of the shared guards: null (malformed, fails by name), an empty list
# (a valid empty collection: the guard is silent and the consumers report it), and a
# non-object entry in a list the suite only iterates. Issue #202 adds the wrong-typed values on
# keys #197 does not name, each at its first consumer, and then pins the inputs that issue
# records as already tolerated so they stay FAIL-by-name.
MC_BENCH = "sim/closed-loop-vref-mc/bench.json"
MC_LIMITS = "sim/closed-loop-vref-mc/yield-limits.json"
GRID_BENCH = "sim/closed-loop-vref-pvt/bench.json"
PSRR_BENCH = "sim/closed-loop-psrr/bench.json"
PSRR_OP_BENCH = "sim/closed-loop-psrr-op/bench.json"
PSRR_REQ = "sim/closed-loop-psrr/request-grid.json"
CASES = [
    (GRID, LIVE_DUT, "the schematic changed after the cited grids ran", RAW,
     checks.text(LIVE_DUT) + "\n* changed input\n", "cited grid measured the current schematic"),
    (GRID, GRID_REQ, "netlist_source is a list", ("netlist_source",), ["netlist"],
     "netlist_source"),
    (MC, MC_REQ % "line", "netlist_source is a list", ("netlist_source",), ["netlist"],
     "netlist_source"),
    (MC, MC_REQ % "zero", "process[0].sections is an object",
     ("corners", "process", 0, "sections"), {"section": "mos_tt"}, "sections"),
    (MC, MC_REQ % "zero", "corners is absent", ("corners",), DEL, "corners"),
    (MC, MC_REQ % "line", "supply_v has no Vvdd", ("corners", "supply_v", "Vvdd"), DEL,
     "Vvdd"),
    (MC, MC_REQ % "zero", "corners is a list", ("corners",), [1], "corners"),
    (MC, MC_REQ % "zero", "process is a string", ("corners", "process"), "mos_tt", "process"),
    (MC, MC_REQ % "line", "process[0].sections is a string",
     ("corners", "process", 0, "sections"), "cornerPNP.lib:stat", "sections"),
    (MC, MC_REQ % "line", "temperature_c is a number", ("corners", "temperature_c"), 27,
     "temperature_c"),
    (MC, MC_REQ % "inflated", "measurements is absent", ("measurements",), DEL, "measurements"),
    (MC, MC_REQ % "line", "monte_carlo is absent", ("monte_carlo",), DEL, "N >= 300"),
    # issue #197: the request shapes both suites and bench_checks.py consume.
    (MC, MC_REQ % "line", "measurements is a string", ("measurements",), "abc",
     "measurements as a list"),
    (MC, MC_REQ % "line", "measurements has a non-object entry", ("measurements",), [1],
     "measurements entry is an object"),
    (MC, MC_REQ % "line", "monte_carlo is a list", ("monte_carlo",), [1],
     "monte_carlo as a mapping"),
    (MC, MC_REQ % "line", "monte_carlo.n is a string", ("monte_carlo", "n"), "300", "N >= 300"),
    (MC, MC_REQ % "line", "options is a list", ("options",), [], "options as a mapping"),
    (MC, MC_REQ % "line", "models is a number", ("models",), 5, "models as a mapping"),
    (GRID, GRID_REQ, "options is a list", ("options",), [], "options as a mapping"),
    (GRID, GRID_REQ, "models is a number", ("models",), 5, "models as a mapping"),
    (GRID, GRID_REQ, "corners is a list", ("corners",), [1], "corners as a mapping"),
    (GRID, GRID_REQ, "corners.process[0].sections is a number",
     ("corners", "process", 0, "sections"), 27, "sections as a list"),
    (GRID, GRID_REQ, "measurements has a non-object entry", ("measurements",), [1],
     "measurements entry is an object"),
    (GRID, PSRR_REQ, "analysis_steps[0].measurements has a non-object entry",
     ("analysis_steps", 0, "measurements"), [1], "analysis_steps.measurements entry is an object"),
    # issue #197: the MC bench.json keys whose absence ended in a KeyError.
    (MC, MC_BENCH, "yield is absent", ("yield",), DEL, "yield as a mapping"),
    (MC, MC_BENCH, "yield.limits is absent", ("yield", "limits"), DEL,
     "yield names a limits file"),
    (MC, MC_BENCH, "yield.measurement is absent", ("yield", "measurement"), DEL,
     "yield names the measurement"),
    (MC, MC_BENCH, "the inflated campaign's stat_scale is absent",
     ("campaigns", 2, "stat_scale"), DEL, "stat_scale"),
    (MC, MC_BENCH, "deck_template is absent", ("deck_template",), DEL, "deck_template"),
    (MC, MC_BENCH, "deck_substitutions is absent", ("deck_substitutions",), DEL,
     "deck_substitutions as a mapping"),
    # The same shape beside a table row, in the helper the row sits in.
    (MC, MC_REQ % "line", "options.osdi_preload is a number", ("options", "osdi_preload"), 5,
     "osdi_preload as a list"),
    (GRID, GRID_REQ, "options.osdi_preload has a non-string entry",
     ("options", "osdi_preload"), [5], "osdi_preload"),
    # null, empty and non-object-entry shapes.
    (MC, MC_REQ % "line", "measurements is null", ("measurements",), None,
     "measurements as a list"),
    (MC, MC_REQ % "line", "measurements is empty", ("measurements",), [], "measurements"),
    (MC, MC_REQ % "line", "monte_carlo is null", ("monte_carlo",), None,
     "monte_carlo as a mapping"),
    (GRID, PSRR_REQ, "analysis_steps has a non-object entry", ("analysis_steps",), [1],
     "analysis_steps entry is an object"),
    # issue #202: wrong-typed values on keys #197 does not name. Index 6 of the grid request's
    # measurements is its one tagged measurement (vref_settle_v).
    (MC, MC_BENCH, "deck_template is a number", ("deck_template",), 5,
     "deck_template as a string"),
    (MC, MC_BENCH, "campaigns has a non-object entry", ("campaigns",), [1],
     "campaigns entry is an object"),
    (MC, MC_BENCH, "a campaign entry has no name", ("campaigns", 0, "name"), DEL,
     "campaign entry names a campaign"),
    (MC, MC_BENCH, "yield.nominal_campaign is a list", ("yield", "nominal_campaign"), [],
     "yield nominal_campaign names a declared campaign"),
    (MC, MC_LIMITS, "measurements is a string", ("measurements",), "ab",
     "measurements as a mapping"),
    (GRID, GRID_REQ, "the tagged measurement's spec_row is a list", ("measurements", 6, "spec_row"),
     [1], "spec_row as a string"),
    # The grid suite's own first read of a bench.json's deck_template: it groups the fixtures by
    # it before the shared path check sees it, so the shared check alone leaves it raising. The
    # same shape in the sibling suite, and the deletion the same guard covers.
    (GRID, GRID_BENCH, "deck_template is a number", ("deck_template",), 5,
     "deck_template as a string"),
    (GRID, GRID_BENCH, "deck_template is absent", ("deck_template",), DEL,
     "deck_template as a string"),
    # issue #207: the `testbench` half of the same shared guard. check_deck_path_agreement's
    # `bad` loop type-checks both keys (#206), but the rows above pin only `deck_template`, so a
    # later edit narrowing that loop back to `deck_template` alone would leave os.path.normpath
    # raising on this key with no row to catch it. Neither suite reads `testbench` before the
    # shared check (their key-present tests are membership tests), so no first-consumer row is
    # needed beside these.
    (GRID, GRID_BENCH, "testbench is a number", ("testbench",), 5, "testbench as a string"),
    (MC, MC_BENCH, "testbench is a number", ("testbench",), 5, "testbench as a string"),
    # The inputs issue #202 records as already tolerated, FAIL by name with no traceback: pinned
    # so the guards above cannot turn one into a traceback or a pass. `campaigns: []` is
    # require_objects' empty-collection branch, which the fix now routes the list through; a
    # falsy spec_row is skipped, and the row-set mismatch reports it.
    (MC, MC_BENCH, "deck_substitutions is empty", ("deck_substitutions",), [],
     "deck_substitutions as a mapping"),
    (MC, MC_BENCH, "yield is empty", ("yield",), [], "yield as a mapping"),
    (MC, MC_BENCH, "campaigns is empty", ("campaigns",), [],
     "yield nominal_campaign names a declared campaign"),
    (GRID, GRID_REQ, "the tagged measurement's spec_row is empty", ("measurements", 6, "spec_row"),
     [], "request tags exactly bench.json's spec_rows"),
    (GRID, GRID_REQ, "the tagged measurement's spec_row is a number", ("measurements", 6, "spec_row"),
     5, "request tags exactly bench.json's spec_rows"),
    (GRID, GRID_REQ, "corners.supply_v is a list", ("corners", "supply_v"), [1],
     "declares a non-empty corners.supply_v"),
    (MC, MC_REQ % "line", "corners.supply_v is a list", ("corners", "supply_v"), [1],
     "declares corners.supply_v as a mapping"),
    (GRID, GRID_REQ, "corners.temperature_c holds a string", ("corners", "temperature_c"),
     [1, "a"], "corners.temperature_c equals"),
    (MC, MC_REQ % "line", "corners.temperature_c holds a string", ("corners", "temperature_c"),
     [1, "a"], "runs the same axes as the line campaign"),
    # issue #205: the remaining first consumers of a grid bench.json's keys, and the reporting
    # primitive itself. `expected_failure` is read only for a bench with a cited envelope, so
    # that probe sits on closed-loop-psrr, the one bench that declares one. `bench` is passed
    # raw as a check's detail, which CheckRunner.check used to concatenate as a string, so
    # the probe is the same in both suites: a non-string detail must be reported, not raised on.
    (GRID, GRID_BENCH, "deck_substitutions is a number", ("deck_substitutions",), 5,
     "deck_substitutions as a mapping"),
    (GRID, GRID_BENCH, "spec_rows is a number", ("spec_rows",), 5, "spec_rows as a list"),
    (GRID, PSRR_BENCH, "expected_failure is a number", ("expected_failure",), 5,
     "expected_failure as a mapping"),
    (GRID, PSRR_BENCH, "expected_failure is a string", ("expected_failure",), "ab",
     "expected_failure as a mapping"),
    (GRID, GRID_BENCH, "bench is a number", ("bench",), 5,
     "bench.json 'bench' matches its directory"),
    (MC, MC_BENCH, "bench is a number", ("bench",), 5,
     "bench.json 'bench' matches its directory"),
    # The same two containers as null: a present key holding null is not the absent key the
    # `.get` default covers, and set(None) raised the same TypeError.
    (GRID, GRID_BENCH, "deck_substitutions is null", ("deck_substitutions",), None,
     "deck_substitutions as a mapping"),
    (GRID, GRID_BENCH, "spec_rows is null", ("spec_rows",), None, "spec_rows as a list"),
    # More inputs issue #205 records as already tolerated, FAIL by name with no traceback, pinned
    # like #202's.
    (GRID, GRID_BENCH, "request is a number", ("request",), 5, "request readable"),
    (MC, MC_BENCH, "yield.limits is a number", ("yield", "limits"), 5, "yield names a limits file"),
    # issue #211: the runner-read keys both suites asserted present and never read. `5` and `[]`
    # are wrong for a string, `5` and "ab" for a list, a non-string entry for a list of strings;
    # an empty `osdi` is valid and so is not a row. stat_scale_params is one shape -- a mapping
    # whose non-`_` entries are mappings with a string `file` -- so each wrong shape fails the one
    # line; its committed `_comment` string entry is skipped by the check, as mc-run.sh skips it.
    (GRID, GRID_BENCH, "kind is a number", ("kind",), 5, "kind as a string"),
    (GRID, GRID_BENCH, "kind is a list", ("kind",), [], "kind as a string"),
    (GRID, GRID_BENCH, "criteria is a number", ("criteria",), 5, "criteria as a string"),
    (GRID, GRID_BENCH, "criteria is a list", ("criteria",), [], "criteria as a string"),
    (GRID, GRID_BENCH, "osdi is a number", ("osdi",), 5, "osdi as a list of strings"),
    (GRID, GRID_BENCH, "osdi is a string", ("osdi",), "ab", "osdi as a list of strings"),
    (GRID, GRID_BENCH, "osdi holds a non-string", ("osdi",), ["psp103", 5],
     "osdi as a list of strings"),
    (MC, MC_BENCH, "kind is a number", ("kind",), 5, "kind as a string"),
    (MC, MC_BENCH, "kind is a list", ("kind",), [], "kind as a string"),
    (MC, MC_BENCH, "criteria is a number", ("criteria",), 5, "criteria as a string"),
    (MC, MC_BENCH, "criteria is a list", ("criteria",), [], "criteria as a string"),
    (MC, MC_BENCH, "osdi is a number", ("osdi",), 5, "osdi as a list of strings"),
    (MC, MC_BENCH, "osdi is a string", ("osdi",), "ab", "osdi as a list of strings"),
    (MC, MC_BENCH, "osdi holds a non-string", ("osdi",), ["psp103", 5],
     "osdi as a list of strings"),
    (MC, MC_BENCH, "stat_scale_params is a number", ("stat_scale_params",), 5,
     "stat_scale_params as a mapping"),
    (MC, MC_BENCH, "stat_scale_params is a list", ("stat_scale_params",), [],
     "stat_scale_params as a mapping"),
    (MC, MC_BENCH, "stat_scale_params is a string", ("stat_scale_params",), "ab",
     "stat_scale_params as a mapping"),
    (MC, MC_BENCH, "a stat_scale_params entry is a number", ("stat_scale_params", "num_sigmas"),
     5, "stat_scale_params as a mapping"),
    (MC, MC_BENCH, "a stat_scale_params entry's file is a number",
     ("stat_scale_params", "num_sigmas", "file"), 5, "stat_scale_params as a mapping"),
    # issue #215: the document itself, not a key in it. An empty `path` replaces the whole file
    # content: a top level that is not an object used to pass the key-presence check's `in` (a
    # list) and raise on the very next `.get`, or raise on the `in` (null, a number), before any
    # FAIL line. The grid suite skips the bench; the MC suite reads it empty, and every check
    # after it fails on its own key.
    (GRID, GRID_BENCH, "bench.json is a list, not an object", (), [], "bench.json is an object"),
    (MC, MC_BENCH, "bench.json is a list, not an object", (), [],
     "bench.json declares its top level as a mapping"),
    # issue #214: an ABSENT grid bench.json `spec_rows`, on the one bench whose cited envelope
    # reaches the comparison that re-subscripted it (closed-loop-psrr, which declares an
    # `expected_failure`). It reads empty and fails by name, beside the required-keys and
    # row-set FAILs that already name the key.
    (GRID, PSRR_BENCH, "spec_rows is absent", ("spec_rows",), DEL,
     "declared failing rows equal bench.json's spec_rows"),
    # issue #220: a bench.json that is not JSON, at the two first reads that had no readability
    # guard -- the grid suite's fixture loop and the MC suite's section 1. A truncated file and an
    # empty one raise the same JSONDecodeError, so each shape is a row. The last row is a control:
    # a graded bench.json is read only in section 1, whose guard, older than #220, fails it once
    # by name, and the fixture loop no longer re-reads one (issue #215), so nothing raises and the
    # row passes with or without #220's guards.
    (GRID, PSRR_OP_BENCH, "bench.json is not JSON", RAW, '{"bench": ',
     "closed-loop-psrr-op bench.json readable"),
    (MC, MC_BENCH, "bench.json is not JSON", RAW, '{"bench": ', "bench.json readable"),
    (GRID, PSRR_OP_BENCH, "bench.json is empty", RAW, "", "closed-loop-psrr-op bench.json readable"),
    (MC, MC_BENCH, "bench.json is empty", RAW, "", "bench.json readable"),
    (GRID, GRID_BENCH, "bench.json is not JSON", RAW, '{"bench": ',
     "closed-loop-vref-pvt bench.json readable"),
    # issue #245: a numeric model library, the one truthy `lib` the portability check's second
    # corners walk raised on. It fails once by name in the validated walk, as a lib that is not
    # a PDK-relative path.
    (GRID, GRID_REQ, "process[0].sections[0].lib is a number",
     ("corners", "process", 0, "sections", 0, "lib"), 5, "corner lib 5 is PDK-relative"),
    (MC, MC_REQ % "line", "process[0].sections[0].lib is a number",
     ("corners", "process", 0, "sections", 0, "lib"), 5, "corner lib 5 is PDK-relative"),
]


def run(tree, suite):
    """(exit code, whole output) of one suite run against the temp tree."""
    p = subprocess.run(["bash", os.path.join(tree, suite)], capture_output=True, text=True)
    out = p.stdout + p.stderr
    return p.returncode, out, (out.rstrip().splitlines() or [""])[-1]


def mutate(req, path, value):
    """`req` with the node at `path` replaced by `value`, or removed when it is DEL. An empty
    `path` is the whole document (issue #215): the file's content, not a key in it."""
    if not path:
        return None if value is DEL else value
    node = req
    for key in path[:-1]:
        node = node[key]
    if value is DEL:
        del node[path[-1]]
    else:
        node[path[-1]] = value
    return req


tree = tempfile.mkdtemp(prefix="malformed-request-")
try:
    for d in ("sim", "manifests", "spec", os.path.dirname(LIVE_DUT)):
        shutil.copytree(os.path.join(root, d), os.path.join(tree, d), symlinks=True,
                        ignore=shutil.ignore_patterns("__pycache__", "build"))

    # ---- 1. control: the copy is a faithful tree --------------------------------------------
    for suite, name in ((GRID, "grid-bench"), (MC, "mc-bench")):
        code, out, last = run(tree, suite)
        check("%s passes on the unmodified copy" % name,
              code == 0 and "FAIL " not in out and "Traceback" not in out,
              "exit %d, last line %r" % (code, last))

    # ---- 2. one malformed value per probe -----------------------------------------------------
    # Each probe restores the file's original bytes afterwards: the tree is shared, so a
    # mutation left behind would crash every later probe on someone else's bad input.
    for suite, req_rel, what, path, value, needle in CASES:
        with open(os.path.join(root, req_rel)) as f:
            original = f.read()
        if path is RAW:
            content = value
        else:
            content = json.dumps(mutate(json.loads(original), path, value), indent=2)
        target = os.path.join(tree, req_rel)
        with open(target, "w") as f:
            f.write(content)
        try:
            code, out, last = run(tree, suite)
        finally:
            with open(target, "w") as f:
                f.write(original)
        fails = [l for l in out.splitlines() if l.startswith("FAIL ")]
        check("%s: %s is a FAIL line, not a traceback, and the suite runs to its end"
              % (SUITES[suite], what),
              code == 1 and any(needle in l for l in fails) and "Traceback" not in out
              and last.endswith(" failure(s)"),
              "exit %d, %d FAIL line(s)%s, last line %r"
              % (code, len(fails), " and a Traceback" if "Traceback" in out else "", last))
finally:
    shutil.rmtree(tree, ignore_errors=True)

sys.exit(checks.finish("all malformed-request probes reported FAIL and ran to the end"))
PY
