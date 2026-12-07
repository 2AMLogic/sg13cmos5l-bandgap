"""The T1-item-7 (post-layout extraction) record writer sim/pex-run.sh calls (issue #32).
Stdlib only; not an operator entry point. The runner and the offline fixtures in
sim/tests/test-runner-lib.sh both invoke it as

    python3 -I sim/tools/pex_record.py <positional arguments, in the runner's order>

Isolated mode (`-I`) keeps this file's directory off sys.path, so the shared record helpers
are imported from this file's own location rather than a tools directory passed on the command
line.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cm5_record import sha256, write_record

(env_p, envelope_out, rec_p, envelope_name, cfg_p, inv_p, inv_rc, klt_rc, layout_abs,
 layout_rel, dut_abs, dut_rel, netlist_name, pdk_rev, sha, stamp, pin_p, src_repo,
 src_commit, klt_pin, bench, klt_err_p, engine, deck_file, deck, pins_joined,
 device_params_joined) = sys.argv[1:]
cfg = json.load(open(cfg_p))
pin = json.load(open(pin_p))
try:
    envelope = json.load(open(env_p))
except Exception:
    envelope = None
# The envelope is committed verbatim whatever it says -- it is the cited artifact, and a
# report that cannot grade the item is evidence of exactly that. Only an unparseable run has
# nothing to commit.
if envelope is not None:
    write_record(envelope_out, envelope)

inventory = None
if os.path.exists(inv_p):
    try:
        inventory = json.load(open(inv_p))
    except Exception:
        inventory = None

extraction = (envelope or {}).get("extraction") or {}
provenance = (envelope or {}).get("provenance") or {}
runset = provenance.get("runset") or {}
correspondence = extraction.get("net_correspondence") or {}

reason = None
if int(klt_rc) != 4:
    reason = "klt pex exited %s (expected 4 for --extract-only): %s" % (
        klt_rc, open(klt_err_p).read()[-600:].strip())
elif envelope is None:
    reason = "klt pex wrote no parseable JSON envelope"
elif envelope.get("status") != "not_checked":
    reason = "envelope status is %r, expected 'not_checked' for --extract-only" % (
        envelope.get("status"),)
elif extraction.get("parasitics_carried") is not True:
    reason = ("the merged extraction attached no parasitic card (parasitics_carried=%r); "
              "klt signoff refuses an item-7 citation of it as no_parasitics"
              % (extraction.get("parasitics_carried"),))
elif inventory is None:
    reason = "no device inventory was taken (pex_device_inventory.py exited %s)" % inv_rc
elif inventory["difference"]["status"] != "match":
    d = inventory["difference"]
    reason = ("device inventory %s (%s): schematic-only %s, extracted-only %s" % (
        d["status"], d["kind"],
        {k: v["units"] for k, v in d["schematic_only"].items()} or "{}",
        {k: v["units"] for k, v in d["extracted_only"].items()} or "{}"))

record = {
    "schema_version": 2,
    "kind": cfg["kind"],
    # Not SIMULATED: nothing here runs a simulator. Every figure is layout-derived --
    # geometry out of the committed GDS, R/C out of the deck's own coefficients.
    "label": "LAYOUT-DERIVED (extraction only; no simulation leg)",
    "status": "failed" if reason else "ok",
    "bench": bench,
    "t1_item": 7,
    "mode": cfg.get("mode"),
    "spec_rows": cfg["spec_rows"],
    "criteria": cfg["criteria"],
    "timestamp_utc": stamp,
    "repo_git_sha": sha,
    "pdk_revision": pdk_rev,
    "pdk": {"name": pin["pdk"], "pin_file": "sim/pdk.json"},
    "source_repo": src_repo,
    "source_commit": src_commit,
    "layout": {"path": layout_rel, "sha256": sha256(layout_abs), "top_cell": cfg["top_cell"]},
    "schematic_dut": {"path": dut_rel, "sha256": sha256(dut_abs)},
    "tool": {
        "klt_pin": klt_pin,
        "klt_version": provenance.get("klt_version"),
        # The pip `klayout` module that ran the curated parasitic leg; the runset ran under
        # the standalone application named below.
        "klayout_version": provenance.get("klayout_version"),
        "engine": engine,
        # The curated deck the parasitic network came from. Its content hash is not reported
        # on a merged leg (provenance.deck is the runset's), so the klt pin above is what
        # pins it: the deck ships inside the klt build.
        "deck": deck,
        "runset": {
            "deck_file": deck_file,
            "content_hash": runset.get("content_hash"),
            "klayout_application_version": runset.get("klayout_application_version"),
            "deck_vars": runset.get("deck_vars"),
            "exit_status": runset.get("exit_status"),
        },
        "device_params": device_params_joined.split(),
    },
    "extraction": {
        "device_count": extraction.get("device_count"),
        "net_count": extraction.get("net_count"),
        "device_counts": extraction.get("device_counts"),
        "netlist_sha256": extraction.get("netlist_sha256"),
        # Quoted verbatim: T1 item 7 names `extraction.model` as the machine-checkable
        # statement of what the lumped-RC model does and does not account for.
        "model": extraction.get("model"),
        "engine": extraction.get("engine"),
        "parasitics_carried": extraction.get("parasitics_carried"),
        "params_not_carried": extraction.get("params_not_carried"),
        "device_classes": extraction.get("device_classes"),
        "extra_circuits": extraction.get("extra_circuits"),
        # The `.SUBCKT <top>` header's pin list, in order: the interface a delta run's deck
        # instantiates on both legs (pex.json `pins`).
        "header_pins": pins_joined.split(),
        "net_correspondence": {
            "matched": len(correspondence.get("matched") or []),
            "unmatched_runset_nets": correspondence.get("unmatched_runset_nets"),
            "unmatched_curated_nets": correspondence.get("unmatched_curated_nets"),
            "disagreements": correspondence.get("disagreements"),
            "incomplete_geometry": correspondence.get("incomplete_geometry"),
            "attached_card_count": correspondence.get("attached_card_count"),
            "declared_ports": correspondence.get("declared_ports"),
            "substrate_return": correspondence.get("substrate_return"),
            "omitted_couplings": correspondence.get("omitted_couplings"),
        },
    },
    # Also quoted verbatim: item 7's own note requires a claim citing it to read this field
    # and say whether the numbers were taken on a properly-biased netlist. The runset engine
    # never runs the floating-body check, so this is `not_assessed` with null counts -- a
    # statement that nothing was measured, never a measured zero.
    "body_bias": (envelope or {}).get("body_bias"),
    "measurement": (envelope or {}).get("measurement"),
    "delta": (envelope or {}).get("delta"),
    "envelope": "sim/%s/envelopes/%s" % (bench, envelope_name) if envelope is not None else None,
    # Written only when `klt pex` produced a netlist to commit.
    "extracted_netlist": None if inventory is None else "sim/%s/extracted/%s" % (
        bench, netlist_name),
    "device_inventory": inventory,
}
if reason:
    record["failure_reason"] = reason
write_record(rec_p, record)
print("%s: wrote %s" % (bench, rec_p))
if envelope is not None:
    print("%s: wrote %s" % (bench, envelope_out))
if inventory is not None:
    d = inventory["difference"]
    print("  device inventory: %s; schematic %s cards/%s units vs extracted %s/%s" % (
        d["status"], inventory["schematic"]["device_cards"],
        inventory["schematic"]["device_units"], inventory["extracted"]["device_cards"],
        inventory["extracted"]["device_units"]))
    for name, c in d["schematic_only"].items():
        print("  NOT EXTRACTED: %s -- %s card(s), %s unit(s)" % (
            "/".join(c["names"]), c["instances"], c["units"]))
if reason:
    print("%s: NOT GRADEABLE: %s" % (bench, reason), file=sys.stderr)
    sys.exit(5)
print("  extraction ran, carried parasitics, and the device inventory matches "
      "(layout-derived, extract-only)")
