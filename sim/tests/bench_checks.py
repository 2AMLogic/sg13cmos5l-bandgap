"""Shared offline bench checks (issue #192). Stdlib only; import with
sys.path.insert(0, <this dir>) because the suites run python3 -I.

sim/tests/test-grid-benches.sh and sim/tests/test-mc-bench.sh enforce the same
invariants on their committed `klt sim` benches. Each used to carry its own
inline copy, and the copies drifted: a check reached one suite and not the
other, and one copy guarded malformed input where the other raised. This module
is the one copy. Assertion names are the grid suite's, which the negative
controls in its header quote byte for byte; a suite that checks a single bench
passes no path and its assertions name only the thing checked.
"""
import hashlib
import json
import math
import os
import re


class CheckRunner:
    """PASS/FAIL lines, failure tracking and repo-relative file reads for one suite."""

    def __init__(self, root):
        self.root = root
        self.fails = []

    def check(self, name, ok, detail=""):
        """Print one PASS/FAIL line, and remember a failing `name` for finish().

        A truthy `detail` that is not a string -- a raw value a caller hands over as the
        detail, such as a bench.json's `bench` -- is reported as its repr rather than raising
        on the concatenation (issue #205), so the FAIL line still names the check and the
        checks after it still run. A falsy detail prints none, as before.
        """
        if ok:
            print("PASS " + name)
        else:
            if detail and not isinstance(detail, str):
                detail = repr(detail)
            print("FAIL %s%s" % (name, (": " + detail) if detail else ""))
            self.fails.append(name)

    def load(self, rel):
        with open(os.path.join(self.root, rel)) as f:
            return json.load(f)

    def text(self, rel):
        with open(os.path.join(self.root, rel)) as f:
            return f.read()

    def exists(self, rel):
        return os.path.isfile(os.path.join(self.root, rel))

    def finish(self, ok_message):
        """Print the suite's closing lines and return its exit code."""
        print("" if self.fails else ok_message)
        if self.fails:
            print("%d failure(s)" % len(self.fails))
        return 1 if self.fails else 0


def require_list(checks, label, key, v):
    """`v` when it is a list, else [] after one FAIL naming `key`.

    A wrong-typed container reads empty, so the checks after it run instead of
    raising, but it is reported rather than skipped, and a reader sees which key was
    malformed (issue #197). An empty list is a valid empty collection and passes.
    """
    if isinstance(v, list):
        return v
    checks.check("%s declares %s as a list" % (label, key), False, repr(v))
    return []


def require_mapping(checks, label, key, v):
    """`v` when it is a mapping, else {} after one FAIL naming `key`: require_list's
    counterpart for a mapping. An empty mapping is a valid empty collection and passes.
    """
    if isinstance(v, dict):
        return v
    checks.check("%s declares %s as a mapping" % (label, key), False, repr(v))
    return {}


def require_objects(checks, label, key, v):
    """The object entries of list `v`; anything else is dropped after one FAIL naming `key`.

    A wrong-typed `v` ("declares <key> as a list") and a non-object entry ("<key> entry
    is an object") each fail once where they sit, and the checks after them still run
    instead of raising on `.get` (issues #194, #197).
    """
    entries = []
    for entry in require_list(checks, label, key, v):
        if isinstance(entry, dict):
            entries.append(entry)
        else:
            checks.check("%s %s entry is an object" % (label, key), False, repr(entry))
    return entries


def iter_process_sections(checks, req_label, corner_prefix, corners):
    """Yield ("<corner_prefix> corner <name>", [section object, ...]) over a request's
    `corners.process`, both lists read through require_objects.

    Both suites walk a request's process corners to their sections -- the grid suite to
    compare the (lib, section) pairs against the checker's REQUIRED, the MC suite to name
    the statistical sections -- and after issue #197 moved the grid walk onto the guards
    the MC one stayed a hand-written isinstance ladder (issue #238). A wrong-typed list
    fails once where it sits ("<req_label> declares corners.process as a list", "<corner>
    declares sections as a list") and a non-object entry once ("<req_label> corners.process
    entry is an object", "<corner> sections entry is an object"), and the walk reads empty
    rather than raising. `req_label` names the request; `corner_prefix` is what each
    corner's own assertions are prefixed with.

    Each section's `lib` is asserted PDK-relative here, once per section ("<corner_prefix>
    corner lib '...' is PDK-relative"), the per-section half of check_request_portability
    (issue #245). That used to be a second, unvalidated walk of the same two lists, which
    called `.startswith` on whatever truthy lib it found: a numeric one raised there and
    ended both suites ahead of their failure summary. A lib that is not a nonempty string
    now fails once by name with its repr, and the prefix is read only for a string. An
    absent lib reads "".
    """
    for proc in require_objects(checks, req_label, "corners.process", corners.get("process")):
        corner = "%s corner %r" % (corner_prefix, proc.get("name"))
        sections = require_objects(checks, corner, "sections", proc.get("sections"))
        for sec in sections:
            lib = sec.get("lib", "")
            checks.check("%s corner lib %r is PDK-relative" % (corner_prefix, lib),
                         isinstance(lib, str) and bool(lib)
                         and not lib.startswith("/") and not lib.startswith("$"))
        yield corner, sections


def check_request_portability(checks, label, req):
    """No host-local path in a committed request, and it stages its model inputs.

    `klt sim` refuses a request naming a path that only exists on the submitting
    host when run on `batch` (`models_lib_host_path`), and the point of the request
    shape is that one request serves a local probe and the fleet grid. A malformed
    request fails these checks instead of raising (issue #197): `models` and `options`
    are read through require_mapping and `options.osdi_preload` through require_list,
    so a wrong-typed block fails once by name and reads empty rather than raising on
    `.get` or on a non-iterable, and a non-string preload entry fails the resolvable
    check instead of raising on `.startswith`. The per-section half, a corner section's
    `lib` being PDK-relative, is asserted by iter_process_sections (issue #245), the one
    walk of the corners; this function does not walk them.
    """
    blob = json.dumps({k: v for k, v in req.items() if k != "_comment"})
    for bad in ("/home/", "/Users/", os.path.expanduser("~")):
        checks.check("%s request has no %s path" % (label, bad), bad not in blob)
    rl = "%s request" % label
    models = require_mapping(checks, rl, "models", req.get("models"))
    checks.check("%s request declares models.pdk" % label, "pdk" in models)
    options = require_mapping(checks, rl, "options", req.get("options"))
    checks.check("%s request stages its model inputs" % label,
                 options.get("stage_model_inputs") is True)
    for entry in require_list(checks, rl, "options.osdi_preload",
                              options.get("osdi_preload", [])):
        checks.check("%s osdi_preload %r is runner-resolvable" % (label, entry),
                     isinstance(entry, str) and entry.startswith("$PDK_ROOT/"))
    checks.check("%s request declares netlist_source schematic" % label,
                 req.get("netlist_source") == "schematic", str(req.get("netlist_source")))


def check_runner_read_keys(checks, label, meta):
    """Fail by name on a wrong-typed `kind`, `criteria` or `osdi` in a bench.json (issue #211).

    These are the bench.json keys a runner reads but no offline check consumes: grid-run.sh
    and mc-run.sh emit `kind` and `criteria` verbatim into the record and hand `osdi` to
    cm5_bench_osdi_gate, which rejects a non-list (exit 2) but raises on a non-string entry.
    So "criteria: 5" passed every offline suite and first failed one submitted run later.
    Each is type-checked where a suite first reads the file, and only a wrong-typed one prints:
    a well-typed value earns no PASS line, so a passing run's output is byte for byte what it
    was. An empty `osdi` is valid. Returns nothing, since no suite reads these values back.
    """
    for key in ("kind", "criteria"):
        v = meta.get(key)
        if not isinstance(v, str):
            checks.check("%s declares %s as a string" % (label, key), False, repr(v))
    osdi = meta.get("osdi")
    if not (isinstance(osdi, list) and all(isinstance(o, str) for o in osdi)):
        checks.check("%s declares osdi as a list of strings" % label, False, repr(osdi))


BASE_BENCH_KEYS = ("bench", "kind", "testbench", "spec_rows", "criteria", "osdi",
                   "deck_substitutions", "deck_template")


def load_bench_json(checks, bench, keys, keys_check, prefix=None, runner_read_keys=True,
                    match_directory=True, exists_keys=("deck_template", "request")):
    """Read sim/<bench>/bench.json behind the two shape guards and make the checks every
    first read of a bench.json makes; return the mapping, or None for a bench to skip.

    The suites' three first reads were three copies of this and drifted (issues #215, #220,
    #238): one was guarded against a file that is not JSON and the others were not, and
    `keys` -- BASE_BENCH_KEYS plus what a suite's runners read -- was retyped in each. A
    truncated or empty file raises out of `load` ahead of any key to check ("bench.json
    readable: ..."), and a top level that is not an object passes the key-presence `in`
    while its first `.get` raises, null raising on the `in` itself ("bench.json is an
    object: ...").

    `prefix` is the bench name a multi-bench suite prepends to every assertion; such a
    suite gets None back on either state and skips the bench, as its later sections treat
    an absent one. A suite that checks a single bench passes no prefix, as it passes no
    path to check_deck_template: its assertions name only the file, and the same two states
    read {} instead, the second through require_mapping, so every check after reports its
    own key rather than the suite ending on one FAIL. Then every key in `keys` is checked
    present (`keys_check`, prefixed the same way); the keys a runner reads but no offline
    check consumes are type-checked here, failure-only (check_runner_read_keys), unless
    `runner_read_keys` is False for a fixture-only bench; with `match_directory`, `bench`
    equals the directory the file sits in; and each key in `exists_keys` names a file
    under sim/<bench>/ ("<prefix> <key> exists (<value>)").
    """
    def n(words):
        return "%s %s" % (prefix, words) if prefix else words

    try:
        m = checks.load("sim/%s/bench.json" % bench)
    except Exception as exc:                                      # noqa: BLE001
        checks.check(n("bench.json readable"), False, str(exc))
        if prefix:
            return None
        m = {}
    if prefix and not isinstance(m, dict):
        checks.check("%s bench.json is an object" % prefix, False, repr(m))
        return None
    if not prefix:
        m = require_mapping(checks, "bench.json", "its top level", m)
    missing = [k for k in keys if k not in m]
    checks.check(n(keys_check), not missing, str(missing))
    if runner_read_keys:
        check_runner_read_keys(checks, prefix or "bench.json", m)
    if match_directory:
        checks.check(n("bench.json 'bench' matches its directory"), m.get("bench") == bench,
                     m.get("bench"))
    for key in exists_keys:
        rel = "sim/%s/%s" % (bench, m.get(key, ""))
        checks.check(n("%s exists (%s)" % (key, m.get(key))), checks.exists(rel))
    return m


def read_runner_dut_contract(checks):
    """Read the staged DUT's cell name and pin order from sim/runner-lib.sh.

    cm5_stage_dut emits the staged `.subckt` header and every deck instantiates it, so
    the cell name and the pin order live in TWO places that must agree. They are read
    from runner-lib.sh rather than retyped: a drift between the staging header and an
    `Xdut` card would otherwise surface as an "unknown subckt" at load time on the
    fleet, one submitted run later, instead of failing offline. Returns
    `(dut_subckt, dut_pins, want_xdut)`, the last being the card a deck must carry.
    """
    runner_lib = checks.text("sim/runner-lib.sh")

    def shvar(name):
        m = re.search(r'^%s="([^"]*)"$' % name, runner_lib, re.M)
        return m.group(1) if m else None

    dut_subckt, dut_pins = shvar("CM5_DUT_SUBCKT"), shvar("CM5_DUT_PINS")
    checks.check("sim/runner-lib.sh declares CM5_DUT_SUBCKT and CM5_DUT_PINS",
                 bool(dut_subckt) and bool(dut_pins), "%r %r" % (dut_subckt, dut_pins))
    want_xdut = ["Xdut"] + (dut_pins or "").split() + [dut_subckt or ""]
    return dut_subckt, dut_pins, want_xdut


def check_deck_template(checks, path, tmpl, want_xdut):
    """Assert the deck-template contract on one template's text; return its card body.

    `path` is the template's repo-relative path, or None for a suite's only template;
    it names the assertions. The returned body is the template's card lines (non-blank,
    non-comment), for a caller that compares templates against each other.

    No SPICE title line and no `.control` block (issue #19: `klt sim` `.include`s the
    generated deck, so line 1 is not in title position and a `.control` block would
    never run) and no `.end` card. The substrate tie (issue #83, decision record 0014):
    a deck that drives `sub!` with `Vsub` only ties the DUT's rppd/rhigh bulks if
    `sub!` is an ngspice GLOBAL net, and no measured value looks wrong without one.
    The DUT wrapper (issue #80, decision record 0013): instantiated exactly once,
    after the `.include` that defines it, with runner-lib.sh's cell name and pin order.
    """
    def n(words):
        return "%s %s" % (path, words) if path else words

    body = [l for l in tmpl.splitlines() if l and not l.startswith("*")]
    checks.check(n("deck template line 1 is a comment"), tmpl.splitlines()[0].startswith("*"))
    checks.check(n("deck template has no .control block"),
                 not any(l.lower().startswith(".control") for l in body))
    checks.check(n("deck template has no .end card"),
                 not any(l.strip().lower() == ".end" for l in body))
    globals_ = [l.split() for l in body if l.split()[:1] == [".global"]]
    vsub_sub = [l for l in body
                if l.split()[:1] and l.split()[0].lower().startswith("vsub")
                and "sub!" in l.lower()]
    sub_global = [g for g in globals_ if "sub!" in g[1:]]
    checks.check(n("deck template drives sub! with a Vsub card"), len(vsub_sub) == 1,
                 "%d Vsub cards naming sub!" % len(vsub_sub))
    checks.check(n("deck template declares sub! global where it drives it"),
                 len(sub_global) == 1 if vsub_sub else not sub_global,
                 "%d .global cards naming sub! for %d Vsub sub! cards"
                 % (len(sub_global), len(vsub_sub)))
    checks.check(n("deck template's .global cards name only sub!"),
                 all(g[1:] == ["sub!"] for g in globals_), str(globals_))
    includes = [i for i, l in enumerate(body) if l.lower().startswith(".include")]
    xduts = [i for i, l in enumerate(body) if l.split()[:1] == ["Xdut"]]
    checks.check(n("deck template instantiates the staged DUT exactly once"), len(xduts) == 1,
                 "%d Xdut cards" % len(xduts))
    if len(xduts) == 1 and len(includes) == 1:
        checks.check(n("instantiates the DUT after the .include that defines it"),
                     xduts[0] > includes[0], "Xdut at %d, .include at %d" % (xduts[0], includes[0]))
    if xduts:
        card = body[xduts[0]].split()
        checks.check(n("Xdut card is runner-lib.sh's cell name and pin order"),
                     card == want_xdut, "%s vs %s" % (card, want_xdut))
    return body


def check_deck_path_agreement(checks, bench, meta):
    """A bench.json's `deck_template` and `testbench` resolve to the same file.

    The runner substitutes the first and `klt sim` is pointed at the second, so a
    bench repointed on one key alone could commit records citing a testbench that is
    not the file whose bytes its `template_sha256` hashes (issue #119). Normalised
    repo-relative paths are compared, never raw strings. A key that is not a string
    (issue #202) fails once by name and the comparison is skipped: os.path.join raises
    on it, and there is no path to compare. An absent key reads "" as before.
    """
    paths = {k: meta.get(k, "") for k in ("deck_template", "testbench")}
    bad = sorted(k for k, v in paths.items() if not isinstance(v, str))
    for k in bad:
        checks.check("%s declares %s as a string" % (bench, k), False, repr(paths[k]))
    if bad:
        return
    tpl_rel = os.path.normpath(os.path.join("sim", bench, paths["deck_template"]))
    tb_rel = os.path.normpath(paths["testbench"])
    checks.check("%s deck_template and testbench resolve to the same file" % bench,
                 tpl_rel == tb_rel, "deck_template->%s vs testbench->%s" % (tpl_rel, tb_rel))


def check_deck_placeholders(checks, label, tmpl_text, meta, extra=(), prefix=True):
    """Every @@PLACEHOLDER@@ a template uses is one its bench.json supplies; return the set.

    The runner substitutes `deck_substitutions` key for placeholder and supplies @@WORK@@
    itself; `extra` names the further placeholders a suite's runner supplies on its own
    (the MC deck's @@STAT_SCALE_BLOCK@@). Only the keys are supplied, so a wrong-typed or
    absent `deck_substitutions` fails once by name through require_mapping and reads empty
    rather than raising on set() or on a KeyError (issue #205); the check then reports what
    is unsupplied. With `prefix`, the grid suite's per-bench form, the assertion is "<label>
    every deck placeholder is supplied"; a suite with one bench passes prefix=False, and its
    assertion names only the check, `label` naming just the require_mapping FAIL. The set is
    returned for a caller that checks each placeholder's occurrence count.
    """
    placeholders = set(re.findall(r"@@([A-Z_]+)@@", tmpl_text))
    subs = require_mapping(checks, label, "deck_substitutions", meta.get("deck_substitutions"))
    supplied = set(subs) | {"WORK"} | set(extra)
    checks.check(("%s every deck placeholder is supplied" % label) if prefix
                 else "every deck placeholder is supplied", placeholders <= supplied,
                 "unsupplied: %s" % sorted(placeholders - supplied))
    return placeholders


def _spec_row_ids(spec_text):
    """Every `code` token in the Row id column of spec/target-spec.md's tables."""
    spec_ids = set()
    for line in spec_text.splitlines():
        if not line.startswith("| "):
            continue
        cells = re.split(r"(?<!\\)\|", line)
        if len(cells) >= 3:
            spec_ids.update(re.findall(r"`([a-z0-9_]+)`", cells[2]))
    return spec_ids


def check_manifest_spec_rows(checks, manifest, item_key, require_citations_exist=False):
    """The manifest's `spec_rows.<item_key>` declaration is accounted for and spelled right.

    Every declared row is cited under `evidence.<item_key>` or a declared gap, no row is
    both, and every row id appears in spec/target-spec.md's Row id column: a typo'd row
    id would otherwise read as an uncovered row with no hint of where it came from.
    With `require_citations_exist`, every citation must also name a committed file.
    """
    rows = manifest.get("spec_rows", {}).get(item_key)
    checks.check("the manifest declares an item-%s row set" % item_key,
                 isinstance(rows, list) and bool(rows))
    if not isinstance(rows, list):
        return
    ids = [r["id"] for r in rows]
    checks.check("spec_rows.%s has no duplicate row id" % item_key, len(ids) == len(set(ids)))
    gaps = {r["id"] for r in rows if r.get("gap")}
    evidence = manifest.get("evidence", {}).get(item_key) or []
    covered = {row for e in evidence for row in e.get("rows", [])}
    checks.check("every declared row is cited or a declared gap", covered | gaps == set(ids),
                 "unaccounted: %s" % sorted(set(ids) - (covered | gaps)))
    checks.check("no row is both cited and a declared gap", not (covered & gaps),
                 str(sorted(covered & gaps)))
    if require_citations_exist:
        for e in evidence:
            checks.check("item-%s citation %s is committed" % (item_key, e.get("file")),
                         checks.exists(e.get("file", "")))
    spec_ids = _spec_row_ids(checks.text("spec/target-spec.md"))
    for rid in ids:
        checks.check("row id %r appears in spec/target-spec.md's Row id column" % rid,
                     rid in spec_ids)


def check_envelope_coverage(checks, label, env):
    """An envelope returns a verdict for every expanded point, none errored or inconclusive.

    Coverage is "every expanded point returned a verdict", pass or fail -- not "every
    point passed". An errored or inconclusive point is a hole in the grid and is never
    allowed. `label` names the envelope in the assertion.
    """
    passed, failed = env.get("passed") or 0, env.get("failed") or 0
    checks.check(label, passed + failed == env.get("corner_count") and not env.get("errored")
                 and not env.get("inconclusive"),
                 "%s pass + %s fail of %s (errored %s, inconclusive %s)"
                 % (passed, failed, env.get("corner_count"), env.get("errored"),
                    env.get("inconclusive")))


def check_paired_record(checks, label, env_rel, rec, want_status="ok", status_note=""):
    """The four assertions both suites make on the record paired with a committed envelope.

    A record is append-only evidence beside its envelope (sim/<bench>/records/<name>): it
    carries `schema_version` 1, names the envelope it is paired with, binds the staged
    models by hash, and reports the status the bench.json declares -- `ok`, or `failed`
    for a grid bench that declares an `expected_failure` and so cites a failing envelope on
    purpose, which the grid suite says through `status_note` (" as declared"). Both suites
    inlined the four beside check_envelope_coverage (issue #238). The checks a suite adds
    of its own, the MC suite's fleet jobs, seed and N and expectation, stay in that suite.
    """
    staged = rec.get("models_staged") or {}
    checks.check("%s record carries schema_version 1" % label, rec.get("schema_version") == 1,
                 str(rec.get("schema_version")))
    checks.check("%s record names its own envelope" % label, rec.get("envelope") == env_rel,
                 str(rec.get("envelope")))
    checks.check("%s record binds the staged models by hash" % label,
                 staged.get("hashes_match") is True, json.dumps(staged.get("hashes_match")))
    checks.check("%s record status is %s%s" % (label, want_status, status_note),
                 rec.get("status") == want_status, str(rec.get("status")))


def check_analysis_inputs(checks, name, inputs):
    """Check each input named in a saved analysis against its recorded SHA-256."""
    for key, inp in inputs.items():
        with open(os.path.join(checks.root, inp["path"]), "rb") as f:
            checks.check("%s input %s is the committed file" % (name, key),
                         hashlib.sha256(f.read()).hexdigest() == inp["sha256"], inp["path"])


def analysis_differences(a, b, at="$"):
    """Return differing paths in two analysis documents, tolerating roundoff only for float pairs.

    A change in keys or list length names the container. Other values use Python equality,
    unlike the type-strict campaign request comparison in test-mc-bench.sh.
    """
    if isinstance(a, dict) and isinstance(b, dict) and a.keys() == b.keys():
        return [d for k in a for d in analysis_differences(a[k], b[k], "%s.%s" % (at, k))]
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        return [d for i, (x, y) in enumerate(zip(a, b))
                for d in analysis_differences(x, y, "%s[%d]" % (at, i))]
    if isinstance(a, float) and isinstance(b, float):
        return [] if math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-12) else [at]
    return [] if a == b else [at]


def check_analysis_reproduction(checks, label, proc, doc):
    """Compare a successful analyzer run with the saved report and show up to five differences."""
    diff = analysis_differences(json.loads(proc.stdout), doc) if proc.returncode == 0 else ["$"]
    checks.check(label, not diff, proc.stderr[-300:] + str(diff[:5]))


def item5_on_bytes(root, bench, source_sha256):
    """Envelopes of the item-5 bench `bench` measured on the DUT bytes `source_sha256`.

    The same-bytes rule of decision record 0027. A committed envelope is bound to the
    netlist bytes it ran on (`source_file_sha256` in its record), and the netlist can move
    on while the envelope stays, append-only. A delta's schematic leg or a zero control is
    therefore held to a grid measured on its own bytes, never to one measured on other
    bytes -- which, for the current netlist, is the envelope the manifest cites. Returns
    repo-relative envelope paths, newest record first, skipping a record whose envelope is
    missing or an `.image-models` cross-check (sim/README.md), and never raising on a
    record it cannot read.
    """
    import glob
    out = []
    for rec_path in glob.glob(os.path.join(root, "sim", bench, "records", "*.json")):
        try:
            with open(rec_path, encoding="utf-8") as fh:
                rec = json.load(fh)
        except (OSError, ValueError):
            continue
        env = rec.get("envelope")
        if (rec.get("schema_version") == 1 and rec.get("source_file_sha256") == source_sha256
                and isinstance(env, str) and not env.endswith(".image-models.json")
                and os.path.exists(os.path.join(root, env))):
            out.append(env)
    return sorted(out, reverse=True)
