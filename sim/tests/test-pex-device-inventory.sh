#!/usr/bin/env bash
# Fixture test for sim/tools/pex_device_inventory.py (issue #32), plus a re-derivation of
# every committed T1-item-7 record from the files it names. Needs only bash and python3: no
# PDK, no klt, no ngspice, no network.
#
#   bash sim/tests/test-pex-device-inventory.sh
#
# The committed-record checks are the load-bearing ones. An extraction-of-record's device
# inventory -- the claim that the extracted netlist instantiates the schematic DUT's 20 cards /
# 27 units, `pnpMPA` included, so a delta compares like with like -- is re-derived here from
# the committed extracted netlist and the committed schematic DUT, and compared against what
# the record says. A delta record's per-row reduction is re-derived from its committed envelope,
# which must also have compared both legs over all 45 points with the two device sets equal and
# parasitics attached. A record edited by hand, an extracted netlist swapped under it, or a
# design change that adds or removes a device without a fresh run all fail here rather than
# being believed.
#
# Negative controls (each run while writing the first version): deleting one `XQ` card from
# the schematic fixture flips "drops a device class" to reporting 2 units instead of 10;
# renaming the extracted fixture's `.SUBCKT` makes the --extracted-top lookup exit 2; and
# editing the committed record's `difference.schematic_only` fails the re-derivation.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tool="${root}/sim/tools/pex_device_inventory.py"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
fails=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: ${2:-}"; fails=$((fails + 1)); }

# expect <label> <want-rc> <substring> -- <args to the tool>
expect() {
  local label="$1" want="$2" needle="$3"; shift 4
  local out rc
  out="$(python3 -I "${tool}" "$@" 2>&1)"; rc=$?
  if [[ ${rc} -eq ${want} && ( -z "${needle}" || "${out}" == *"${needle}"* ) ]]; then
    pass "${label}"
  else
    # shellcheck disable=SC2016  # the quotes are literal; ${needle} is inside double quotes.
    fail "${label}" "want rc=${want}${needle:+ containing '${needle}'}, got rc=${rc}: ${out}"
  fi
}

# ---- fixtures: a hierarchical schematic export and flat `.SUBCKT` extractions --------------
# Shaped like this repo's own pair: the schematic top is FLAT (an xschem export whose
# `.subckt` top line is commented out) and calls sub-blocks that define their own devices,
# while `klt extract` output is always one flat `.SUBCKT`.
cat > "${tmp}/schematic.spice" <<'SPICE'
** sch_path: /fixture/top.sch
**.subckt top vdd vss out
Xx1 vdd vss out core
**.ends

.subckt core vdd vss out
XM1 out g vdd vdd pfet w=10u l=1u m=1
XM2 out g vss vss nfet w=10u l=1u m=1
XQ1 vss vss out bip a={ 1u * 2u } m=1
XQ2 vss vss e2 bip a={ 1u * 2u } m=8
XQ3 vss vss e3 bip a={ 1u * 2u } m=1
XR1 out e3 vss poly w=2u l=10u m=1
.ends
.end
SPICE

# The same devices, flat and `.SUBCKT`-wrapped, with parasitic R/C cards beside them.
cat > "${tmp}/extracted-full.spice" <<'SPICE'
* extracted by a fixture
.GLOBAL vsubs
.SUBCKT top vdd vss out
X$1 out__t0 g__t0 vdd__t0 vdd__t1 pfet L=1U W=10U
X$2 out__t1 g__t1 vss__t0 vss__t1 nfet L=1U W=10U
Q$3 vss vss out bip
Q$4 vss vss e2 bip m=8
Q$5 vss vss e3 bip
X$6 out__t2 e3__t0 vss__t2 poly r=1234.5 L=10U W=2U
Rout_t0 out__t0 out 8.5
Cout out vsubs 5.6e-15
Rvsubs_dctie vsubs 0 1e+12
.ENDS top
SPICE

# The real shape this repo hits: the extraction deck recognises no bipolar, so every `bip` is
# simply absent -- not flagged, not a zero-valued device, gone.
sed '/ bip/d' "${tmp}/extracted-full.spice" > "${tmp}/extracted-nobip.spice"
# Same model set, one MOS finger more: the `count_only` shape.
# shellcheck disable=SC2016  # the `$2` here is SPICE instance text, not a shell positional.
sed 's/^X\$2 /X$2x out__t1 g__t1 vss__t0 vss__t1 nfet L=1U W=10U\nX$2 /' \
    "${tmp}/extracted-full.spice" > "${tmp}/extracted-extramos.spice"

expect "identical device multisets match" 0 '"status": "match"' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-full.spice" --extracted-top top --format json

expect "m=8 is expanded into unit counts (3 cards, 10 units)" 0 '"units": 10' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-full.spice" --extracted-top top --format json

expect "an extraction that drops a device class is a model_set mismatch" 1 '"model_set"' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-nobip.spice" --extracted-top top --format json

expect "the dropped class is named with its unit count" 1 'bip' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-nobip.spice" --extracted-top top

expect "same models, different instance counts is count_only" 1 '"count_only"' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-extramos.spice" --extracted-top top --format json

expect "parasitic R/C primitives are not counted as devices" 0 '"device_cards": 6' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-full.spice" --extracted-top top --format json

expect "a --extracted-top that is not in the netlist is a usage error" 2 'in this netlist (have: top)' -- \
  --schematic "${tmp}/schematic.spice" \
  --extracted "${tmp}/extracted-full.spice" --extracted-top nosuchcell

expect "an unreadable netlist is a usage error" 2 "" -- \
  --schematic "${tmp}/nonexistent.spice" \
  --extracted "${tmp}/extracted-full.spice" --extracted-top top

# ---- the committed item-7 records re-derive from the files they name ------------------------
# Two record kinds live under records/ (decision record 0025), told apart by `mode`:
#   extract-only -- sim/pex-run.sh's extraction of record. Its device inventory must re-derive
#                   from the two committed netlists, its hashes must still describe those files,
#                   and it must not pretend to carry a delta.
#   testbench     -- sim/pex-delta-run.sh's schematic-vs-extracted delta for one item-5 bench.
#                   Its per-row reduction must re-derive from the committed envelope, the
#                   envelope must have compared both legs over the whole 45-point grid with the
#                   two device sets equal (model_mismatch null) and parasitics attached, and the
#                   record's status must agree with the envelope's own status.
if ! python3 -I - "${root}" "${tool}" <<'PY'
import glob, hashlib, json, os, subprocess, sys

root, tool = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "sim", "tools"))
sys.path.insert(0, os.path.join(root, "sim", "tests"))
from pex_delta_record import reduce_delta, _measurement_defs
from bench_checks import CheckRunner, check_manifest_spec_rows, item5_on_bytes

checks = CheckRunner(root)
check, load = checks.check, checks.load


def sha256(p):
    with open(os.path.join(root, p), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


manifest = load("manifests/sg13cmos5l-bandgap.json")
lock = load("reuse.lock.json")
pex = load("sim/pex-bandgap-top/pex.json")
live_dut = pex["schematic_dut"]
live_dut_hash = sha256(live_dut)
live_layout_hash = sha256(pex["layout"])
owner, = [s for s in lock["sources"] if live_dut in s.get("paths", []) and "block" not in s]
records = sorted(glob.glob(os.path.join(root, "sim/pex-bandgap-top/records/*.json")))
check("at least one committed item-7 record exists", bool(records))
deltas = {}
live_extractions = set()
for rec_path in records:
    rel = os.path.relpath(rec_path, root)
    rec = json.load(open(rec_path))
    mode = rec.get("mode")
    check("%s is a known item-7 record kind" % rel, mode in ("extract-only", "testbench"), str(mode))
    if mode not in ("extract-only", "testbench"):
        continue
    netlist = rec.get("extracted_netlist")
    check("%s names a committed extracted netlist" % rel,
          bool(netlist) and os.path.exists(os.path.join(root, netlist)), str(netlist))
    if not netlist or not os.path.exists(os.path.join(root, netlist)):
        continue
    # The record's own hashes must still describe the files it names.
    check("%s extracted netlist matches extraction.netlist_sha256" % rel,
          sha256(netlist) == rec["extraction"]["netlist_sha256"])
    # An extraction-of-record names the attested DUT as `schematic_dut`; a delta record follows
    # the grid records' `source_path`/`source_file_sha256` pair. Either way it is design/'s
    # attested netlist as it was when the record was written, and the hash must still describe
    # the file it names. When the netlist has moved on (decision record 0027 restated the
    # resistor cards), the superseded bytes are preserved under sim/pex-bandgap-top/superseded/
    # and the record is repointed there with a `relocated_by` note, by the rule decision record
    # 0022 set for a superseded layout: preserve the measured bytes, repoint, disclose.
    dut_path, dut_sha = ((rec["schematic_dut"]["path"], rec["schematic_dut"]["sha256"]) if mode == "extract-only"
                         else (rec.get("source_path"), rec.get("source_file_sha256")))
    if dut_path == live_dut:
        check("%s source identity agrees with the live DUT pin" % rel,
              rec["source_repo"] == owner["repo"] and rec["source_commit"] == owner["commit"])
    relocated = ((rec["schematic_dut"].get("relocated_by") if mode == "extract-only" else rec.get("source_path_relocated_by"))
                 if dut_path != live_dut else None)
    check("%s schematic DUT is the live netlist, or a preserved copy it says it was relocated to" % rel,
          dut_path == live_dut or (dut_path.startswith("sim/pex-bandgap-top/superseded/")
                                   and isinstance(relocated, str) and ("0027" in relocated or "0030" in relocated)),
          "%s (relocated_by %r)" % (dut_path, relocated))
    check("%s schematic DUT matches its recorded sha256" % rel, sha256(dut_path) == dut_sha, "%s %s" % (dut_path, dut_sha))
    check("%s layout matches its recorded sha256" % rel,
          sha256(rec["layout"]["path"]) == rec["layout"]["sha256"])
    check("%s quotes extraction.model and body_bias" % rel,
          isinstance(rec["extraction"].get("model"), dict)
          and isinstance(rec.get("body_bias"), dict))
    check("%s carried parasitics (an item-7 citation without them is no_parasitics)" % rel,
          # A curated-deck record predating the runset route makes no engine statement and
          # carries parasitics by construction; a runset-era one must say `true`.
          rec["extraction"].get("parasitics_carried",
                                rec["extraction"].get("engine") is None) is True)

    if mode == "extract-only":
        if (rec["status"] == "ok" and dut_sha == live_dut_hash
                and rec["layout"]["sha256"] == live_layout_hash):
            live_extractions.add(rec["extraction"]["netlist_sha256"])
        proc = subprocess.run(
            [sys.executable, "-I", tool,
             "--schematic", rec["schematic_dut"]["path"],
             "--extracted", netlist,
             "--extracted-top", rec["layout"]["top_cell"],
             "--format", "json"],
            cwd=root, capture_output=True, text=True)
        check("%s inventory re-runs (exit 0 or 1)" % rel, proc.returncode in (0, 1),
              "exit %s: %s" % (proc.returncode, proc.stderr[-300:]))
        if proc.returncode not in (0, 1):
            continue
        fresh = json.loads(proc.stdout)
        # The tool echoes the schematic netlist's path, so a record that was relocated to the
        # preserved copy is compared with that copy's path in the recorded echo and nothing else
        # moved: same bytes, same inventory.
        recorded = json.loads(json.dumps(rec.get("device_inventory")))
        if isinstance(recorded, dict) and isinstance(recorded.get("schematic"), dict):
            recorded["schematic"]["netlist"] = rec["schematic_dut"]["path"]
        check("%s recorded inventory equals a fresh one" % rel, fresh == recorded,
              "recorded difference %r vs fresh %r" % ((rec.get("device_inventory") or {}).get("difference"),
                                                      fresh.get("difference")))
        # The record's status and the inventory verdict are one statement, not two.
        expect_ok = fresh["difference"]["status"] == "match"
        check("%s status agrees with the inventory verdict" % rel,
              (rec["status"] == "ok") == expect_ok,
              "status %r with inventory %r" % (rec["status"], fresh["difference"]["status"]))
        # Item 7 cannot be graded met from an extraction-only report: assert the record says so
        # rather than leaving it to prose.
        check("%s is an extraction-only report with no delta rows" % rel,
              rec.get("mode") == "extract-only" and rec.get("delta") == [],
              "mode %r delta %r" % (rec.get("mode"), rec.get("delta")))
        continue

    # ---- a delta record ---------------------------------------------------------------------
    env_path = rec.get("envelope")
    check("%s names a committed envelope" % rel,
          bool(env_path) and os.path.exists(os.path.join(root, env_path)), str(env_path))
    if not env_path or not os.path.exists(os.path.join(root, env_path)):
        continue
    env = load(env_path)
    check("%s is the only delta record for %s" % (rel, env_path), env_path not in deltas)
    deltas[env_path] = (rec, env)
    check("%s is a probe-free, testbench-mode delta" % rel,
          rec.get("probe") is False and env.get("measurement", {}).get("mode") == "testbench"
          and rec.get("t1_item") == 7)
    check("%s envelope: model_mismatch null, no pin/flat mismatch, no backend failure" % rel,
          env.get("model_mismatch") is None and env.get("pin_count_mismatch") is None
          and env.get("pin_order_mismatch") is None and env.get("flat_dut_mismatch") is None
          and env.get("backend_failure") is None and env.get("unfinished") == [],
          json.dumps({k: env.get(k) for k in ("model_mismatch", "pin_count_mismatch",
                                               "pin_order_mismatch", "flat_dut_mismatch",
                                               "backend_failure", "unfinished")})[:300])
    check("%s envelope: runset engine, parasitics carried, every measured parameter carried" % rel,
          env["extraction"].get("engine") == "klayout-runset"
          and env["extraction"].get("parasitics_carried") is True
          and env["extraction"].get("params_not_carried") == {})
    tb = (env.get("testbenches") or [{}])[0]
    sides = tb.get("sides") or {}
    # The grid is the one the item-5 bench runs: 45 corners for four benches, and for the
    # temperature-coefficient bench 15 units whose `dc temp` sweep carries the temperature axis
    # (decision record 0011). Read the expected corner count off an item-5 envelope measured on
    # the same DUT bytes, so a delta that silently dropped points fails here.
    #
    # Which envelope the schematic leg is held to follows the same-bytes rule (decision record
    # 0027): a record that ran on the live netlist is held to the manifest's cited envelope; a
    # record kept from superseded bytes is held to any committed envelope of its own bench
    # measured on those bytes. A grid measured on other bytes is not this leg's circuit, and
    # comparing against it would report a netlist change as a staging drift.
    bench = rec["bench"]
    cited5 = [e["file"] for e in (manifest.get("evidence") or {}).get("5") or []
              if e["file"].split("/")[1] == bench]
    check("%s bench %s is cited under item 5 (the grid the delta re-runs)" % (rel, bench), len(cited5) == 1, str(cited5))
    own_bytes = item5_on_bytes(root, bench, rec.get("source_file_sha256"))
    on_live = rec.get("source_file_sha256") == live_dut_hash
    if on_live:
        check("%s ran on the live netlist, so the cited envelope is one measured on its bytes" % rel,
              len(cited5) == 1 and cited5[0] in own_bytes, "%s vs %s" % (cited5, own_bytes))
    grids = [cited5[0]] if (on_live and len(cited5) == 1 and cited5[0] in own_bytes) else own_bytes
    check("%s has an item-5 envelope measured on its own DUT bytes (%s…)" % (rel, (rec.get("source_file_sha256") or "")[:12]),
          bool(grids), str(grids))
    item5 = json.load(open(os.path.join(root, grids[0]))) if grids else {}
    want_corners = len(item5.get("corners") or [])
    check("%s envelope: both legs simulated every corner of the item-5 grid (%s)" % (rel, want_corners),
          want_corners > 0
          and all((sides.get(s_) or {}).get("corners") and len(sides[s_]["corners"]) == want_corners
                  and all(c.get("produced_value") for c in sides[s_]["corners"]) for s_ in ("schematic", "extracted"))
          and tb.get("nothing_simulated_corners") == [],
          json.dumps({s_: len((sides.get(s_) or {}).get("corners") or []) for s_ in sides}))
    check("%s envelope: one delta row per corner per measurement, every corner compared" % rel,
          env.get("corner_count") == want_corners
          and len(env.get("delta") or []) == want_corners * len(tb.get("measurement_names") or [])
          and (env.get("coverage") or {}).get("corners_compared") == want_corners,
          "corner_count %r, %s delta rows, %s measurements, coverage %r" % (
              env.get("corner_count"), len(env.get("delta") or []), len(tb.get("measurement_names") or []),
              (env.get("coverage") or {}).get("corners_compared")))
    # The schematic leg IS the item-5 bench's circuit (decision record 0025): every schematic-side
    # value must reproduce an item-5 envelope's at the same corner and measurement, bit for bit.
    # A change to the PEX staging, the flattener's global handling or the probe rewrite that
    # moved the schematic leg would show here as a delta that is not a post-layout effect.
    reproduced = []
    for grid in grids:
        env5 = json.load(open(os.path.join(root, grid)))
        item5_values = {(c["corner_id"], m["name"]): m.get("value")
                        for c in env5.get("corners") or [] for m in c.get("measurements") or []}
        reproduced.append((grid, env5, [(r["corner_id"], r["measurement"], r.get("schematic_value"), item5_values.get((r["corner_id"], r["measurement"])))
                                        for r in env.get("delta") or []
                                        if r.get("schematic_value") != item5_values.get((r["corner_id"], r["measurement"]))]))
    matched = [grid for grid, env5, drifted in reproduced if env5.get("corners") and not drifted]
    check("%s schematic leg reproduces every item-5 value of an envelope measured on its own bytes (%s rows; %s)"
          % (rel, len(env.get("delta") or []), ", ".join(grids)), bool(matched),
          json.dumps(reproduced[0][2][:3]) if reproduced else "no candidate envelope")
    if matched:
        item5 = next(env5 for grid, env5, _ in reproduced if grid == matched[0])
    # ... and both legs ran the pinned model bytes: what each fleet runner reports it received
    # (`remote.runner_model_inputs`) is that envelope's staged set, hash for hash, under the
    # PDK revision sim/pdk.json pins. A `klt pex` envelope carries the runner-reported list
    # but not the client's, so this is the binding available for a delta leg.
    staged5 = sorted((x["name"], x["sha256"]) for x in (item5.get("environment") or {}).get("staged_model_inputs") or [])
    pin_rev = json.load(open(os.path.join(root, "sim/pdk.json")))["revision"]
    legs = {s_: (((sides.get(s_) or {}).get("environment") or {}).get("remote") or {}) for s_ in ("schematic", "extracted")}
    check("%s both legs ran the item-5 envelopes' staged model bytes under the pinned PDK" % rel,
          bool(staged5) and all(
              sorted((x["name"], x["sha256"]) for x in (legs[s_].get("runner_model_inputs") or [])) == staged5
              and ((legs[s_].get("worker_environment") or {}).get("pdk") or {}).get("install", {}).get("version") == pin_rev
              and legs[s_].get("models_staged") is not False
              for s_ in legs),
          json.dumps({s_: {"n": len(legs[s_].get("runner_model_inputs") or []),
                           "stamp": ((legs[s_].get("worker_environment") or {}).get("pdk") or {}).get("install", {}).get("version")}
                      for s_ in legs}))
    # The derived request is not committed (sim/build/ is gitignored); the reduction's
    # spec_row/limits come from the bench's own committed request, which the derived one
    # copies verbatim apart from `netlist` and the probe node names.
    src_req = os.path.join(root, rec["testbench"]["request"])
    check("%s names the bench's committed request, hash intact" % rel,
          os.path.exists(src_req) and sha256(rec["testbench"]["request"]) == rec["testbench"]["request_sha256"])
    defs = _measurement_defs(json.load(open(src_req))) if os.path.exists(src_req) else {}
    fresh = reduce_delta(env, defs)
    check("%s recorded delta reduction equals a fresh one" % rel, fresh == rec.get("delta"),
          "recorded spec_rows %r vs fresh %r" % ((rec.get("delta") or {}).get("spec_rows"),
                                                 fresh.get("spec_rows")))
    graded = [r for r in fresh["spec_rows"]]
    check("%s reduces every spec row it is cited for" % rel,
          sorted(r["spec_row"] for r in graded) == sorted(rec["spec_rows"]) and bool(graded),
          "%s vs %s" % ([r["spec_row"] for r in graded], rec["spec_rows"]))
    expect_ok = env.get("status") == "pass"
    check("%s status agrees with the envelope's own status" % rel,
          (rec["status"] == "ok") == expect_ok,
          "status %r with envelope %r" % (rec["status"], env.get("status")))
    check("%s states the pins the deck instantiated, in the envelope header's order" % rel,
          rec["extraction"]["header_pins"] == rec["staged_dut"]["derivation"]["root_pins"]
          and rec["staged_dut"]["derivation"]["source_root_pins"] == ["vdd", "vref", "vss"])

# Archived records reproduce against their own inputs. A live citation must also
# match the current schematic, top stream and a successful extraction of that pair.
check_manifest_spec_rows(checks, manifest, "7", require_citations_exist=True)
want_rows = set(pex["spec_rows"])
declared_rows = {r["id"] for r in manifest["spec_rows"].get("7", [])}
check("manifest item 7 declares all configured PEX rows", declared_rows == want_rows)
recorded_rows = {row for rec, _ in deltas.values() for row in rec["spec_rows"]}
check("the delta records together cover the configured PEX rows", recorded_rows == want_rows)
for entry in manifest["evidence"].get("7", []):
    path = entry["file"]
    check("item-7 citation %s has a delta record" % path, path in deltas)
    if path not in deltas:
        continue
    rec, env = deltas[path]
    check("item-7 citation %s uses the current schematic" % path,
          rec.get("source_file_sha256") == live_dut_hash)
    check("item-7 citation %s uses the current top GDS" % path,
          rec["layout"]["sha256"] == live_layout_hash
          and env["provenance"]["input"]["content_hash"] == "sha256:" + live_layout_hash)
    check("item-7 citation %s uses a current extracted netlist" % path,
          rec["extraction"]["netlist_sha256"] in live_extractions
          and env["extraction"]["netlist_sha256"] == rec["extraction"]["netlist_sha256"])
    check("item-7 citation %s names exactly its delta rows" % path,
          sorted(entry.get("rows", [])) == sorted(rec["spec_rows"]))

sys.exit(checks.finish("All committed PEX records and live citations checked."))
PY
then
  fails=$((fails + 1))
fi

echo
if [[ ${fails} -eq 0 ]]; then
  echo "All checks passed."
  exit 0
fi
echo "${fails} check(s) failed."
exit 1
