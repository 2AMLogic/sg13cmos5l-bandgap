#!/usr/bin/env python3
"""The T1-item-7 delta record writer sim/pex-delta-run.sh calls (issue #32, decision record 0025).
Stdlib only; not an operator entry point. It reduces ONE `klt pex` testbench-mode envelope
(the per-corner, per-measurement `delta[]` of one item-5 bench over the PVT grid) into the
repo's own append-only record beside it, and is what sim/tests/test-pex-device-inventory.sh
re-derives offline. Nothing here re-grades a row: a row's verdict is the envelope's own, which
mirrors the extracted-side measurement against the bench's ratified limits.

    python3 -I sim/tools/pex_delta_record.py --envelope <klt pex json> \
        --envelope-out <committed> --record <record.json> \
        --pex-config sim/pex-bandgap-top/pex.json --bench <item-5 bench> \
        --request <derived request> --source-request <committed bench request> \
        --source-request-rel <path> \
        --request-derivation <pex_derive.py request summary.json> \
        --deck <derived deck> --template <bench template> --template-rel <path> \
        --derivation <pex_derive.py stage-dut summary.json> --staged-dut <cm5_stage_dut output> \
        --source-dut <attested source as fetched> --pex-dut <PEX-staged DUT> \
        --layout <gds> --layout-rel <path> --dut-rel <path> --bench-json <bench.json> \
        --extracted-netlist <committed path or ''> --netlist-name <name> \
        --envelope-name <name> \
        --klt-rc <rc> --backend <backend> --ngspice <ver> --pdk-rev <rev> \
        --git-sha <sha> --stamp <utc> \
        --src-repo <r> --src-commit <c> --klt-err <file> [--probe]

Exit 0 = the delta ran and every delta row passed; 5 = it ran and did not pass, or `klt pex`
failed (the envelope and the record are written either way); 2 = usage.
"""
import argparse
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cm5_record import sha256, write_record

#: Row statuses klt pex reports on a delta[] entry, and how each counts against a row verdict.
ROW_STATUSES = ("pass", "fail", "error", "skipped")


def _measurement_defs(request):
    """{measurement name: {spec_row, limits}} over a request's own and step-scoped measurements."""
    defs = {}
    for m in request.get("measurements", []):
        defs[m["name"]] = {"spec_row": m.get("spec_row"), "limits": m.get("limits"),
                           "unit": m.get("unit")}
    for step in request.get("analysis_steps", []) or []:
        for m in step.get("measurements", []):
            defs["%s.%s" % (step["name"], m["name"])] = {
                "spec_row": m.get("spec_row"), "limits": m.get("limits"), "unit": m.get("unit")}
    return defs


def reduce_delta(envelope, defs):
    """The per-measurement and per-spec-row reduction of one testbench's delta[]."""
    rows = envelope.get("delta") or []
    by_meas = {}
    for r in rows:
        by_meas.setdefault(r["measurement"], []).append(r)
    measurements = []
    for name in sorted(by_meas):
        rs = by_meas[name]
        d = defs.get(name, {})
        counts = {s: sum(1 for r in rs if r.get("status") == s) for s in ROW_STATUSES}
        numeric = [r for r in rs if isinstance(r.get("delta_pct"), (int, float))]
        worst = max(numeric, key=lambda r: abs(r["delta_pct"])) if numeric else None
        limited = [r for r in rs if d.get("limits")]
        failing = [r["corner_id"] for r in limited if r.get("status") != "pass"]
        ext = [r for r in limited if isinstance(r.get("extracted_value"), (int, float))]
        lo = d.get("limits") or {}
        binding = None
        if ext:
            if "max" in lo:
                binding = max(ext, key=lambda r: r["extracted_value"])
                active = lo["max"]
            else:
                binding = min(ext, key=lambda r: r["extracted_value"])
                active = lo.get("min")
            binding = {"corner_id": binding["corner_id"],
                       "extracted_value": binding["extracted_value"],
                       "schematic_value": binding.get("schematic_value"), "active_bound": active,
                       "margin": (active - binding["extracted_value"]) if "max" in lo
                       else (binding["extracted_value"] - active)}
        measurements.append({
            "measurement": name,
            "spec_row": d.get("spec_row"),
            "limits": d.get("limits"),
            "unit": d.get("unit"),
            "corners": len(rs),
            "counts": counts,
            "schematic_failed": sum(1 for r in rs if r.get("schematic_status") == "fail"),
            "worst_abs_delta_pct": None if worst is None else {
                "delta_pct": worst["delta_pct"], "corner_id": worst["corner_id"],
                "schematic_value": worst.get("schematic_value"),
                "extracted_value": worst.get("extracted_value")},
            "binding_extracted": binding,
            "non_passing_corners": failing,
        })
    by_row = {}
    for m in measurements:
        if m["spec_row"]:
            by_row.setdefault(m["spec_row"], []).append(m)
    spec_rows = []
    for row in sorted(by_row):
        ms = by_row[row]
        counts = {s: sum(m["counts"][s] for m in ms) for s in ROW_STATUSES}
        status = ("error" if counts["error"] else "fail" if counts["fail"] else
                  "skipped" if counts["skipped"] and not counts["pass"] else "pass")
        spec_rows.append({
            "spec_row": row,
            "measurements": [m["measurement"] for m in ms],
            "corners": ms[0]["corners"],
            "counts": counts,
            "status": status,
            "non_passing_corners": sorted({c for m in ms for c in m["non_passing_corners"]}),
        })
    return {
        "status": envelope.get("status"),
        "corners": envelope.get("corner_count"),
        "delta_rows": len(rows),
        "passed": envelope.get("passed"),
        "failed": envelope.get("failed"),
        "errored": envelope.get("errored"),
        "schematic_failed": envelope.get("schematic_failed"),
        "coverage": envelope.get("coverage"),
        "measurements": measurements,
        "spec_rows": spec_rows,
    }


def main(argv=None):
    ap = argparse.ArgumentParser(description="T1-item-7 delta record writer (issue #32)")
    a = ap.add_argument
    a("--envelope", required=True)
    a("--envelope-out", required=True)
    a("--record", required=True)
    a("--pex-config", required=True)
    a("--bench", required=True)
    a("--request", required=True)
    a("--source-request", required=True)
    a("--source-request-rel", required=True)
    a("--deck", required=True)
    a("--template", required=True)
    a("--template-rel", required=True)
    a("--derivation", required=True, help="pex_derive.py stage-dut's JSON summary")
    a("--request-derivation", required=True, help="pex_derive.py request's JSON summary")
    a("--staged-dut", required=True)
    a("--source-dut", required=True)
    a("--pex-dut", required=True)
    a("--layout", required=True)
    a("--layout-rel", required=True)
    a("--dut-rel", required=True)
    a("--bench-json", required=True)
    a("--extracted-netlist", default="")
    a("--netlist-name", default="")
    a("--envelope-name", required=True)
    a("--klt-rc", required=True)
    a("--backend", required=True)
    a("--ngspice", required=True)
    a("--pdk-rev", required=True)
    a("--git-sha", required=True)
    a("--stamp", required=True)
    a("--src-repo", required=True)
    a("--src-commit", required=True)
    a("--klt-err", required=True)
    a("--probe", action="store_true")
    args = ap.parse_args(argv)

    cfg = json.load(open(args.pex_config))
    bench_meta = json.load(open(args.bench_json))
    request = json.load(open(args.request))
    derivation = json.load(open(args.derivation))
    request_derivation = json.load(open(args.request_derivation))
    pin = json.load(open(os.path.join(os.path.dirname(os.path.abspath(args.pex_config)),
                                      "..", "pdk.json")))
    try:
        envelope = json.load(open(args.envelope))
    except Exception:
        envelope = None
    # The envelope is committed verbatim whatever it says -- it is the cited artifact, and a
    # failing delta is evidence of a failing delta. Only an unparseable run has nothing to commit.
    if envelope is not None:
        write_record(args.envelope_out, envelope)

    extraction = (envelope or {}).get("extraction") or {}
    provenance = (envelope or {}).get("provenance") or {}
    runset = provenance.get("runset") or {}
    correspondence = extraction.get("net_correspondence") or {}
    tb = ((envelope or {}).get("testbenches") or [{}])[0]
    sides = tb.get("sides") or {}
    defs = _measurement_defs(request)
    delta = reduce_delta(envelope, defs) if envelope else None

    reason = None
    if int(args.klt_rc) not in (0, 3, 4):
        reason = "klt pex exited %s: %s" % (
            args.klt_rc, open(args.klt_err).read()[-600:].strip())
    elif envelope is None:
        reason = "klt pex wrote no parseable JSON envelope"
    elif envelope.get("status") != "pass":
        reason = "delta status %r: %s/%s delta rows passed (%s failed, %s errored)" % (
            envelope.get("status"), envelope.get("passed"), len(envelope.get("delta") or []),
            envelope.get("failed"), envelope.get("errored"))
    elif envelope.get("model_mismatch") is not None:
        reason = "model_mismatch is not null: the two legs do not instantiate the same devices"

    def side(name):
        s = sides.get(name) or {}
        corners = s.get("corners") or []
        return {"ran": bool(s), "corners": len(corners),
                "produced_value": sum(1 for c in corners if c.get("produced_value")),
                "not_produced": [c["corner_id"] for c in corners if not c.get("produced_value")],
                "environment": s.get("environment")}

    record = {
        "schema_version": 1,
        "kind": "pex-delta",
        "label": "SIMULATED",
        "status": "failed" if reason else "ok",
        "bench": args.bench,
        "pex_bench": cfg["bench"],
        "t1_item": 7,
        "mode": "testbench",
        "probe": bool(args.probe),
        "spec_rows": bench_meta["spec_rows"],
        "criteria": bench_meta["criteria"],
        "timestamp_utc": args.stamp,
        "repo_git_sha": args.git_sha,
        "pdk_revision": args.pdk_rev,
        "pdk": {"name": pin["pdk"], "pin_file": "sim/pdk.json"},
        "source_repo": args.src_repo,
        "source_commit": args.src_commit,
        "source_path": args.dut_rel,
        # The attested, unedited source (decision record 0006); what RAN on the schematic
        # leg is derived from it and pinned below.
        "source_file_sha256": sha256(args.source_dut),
        "layout": {"path": args.layout_rel, "sha256": sha256(args.layout),
                   "top_cell": cfg["top_cell"]},
        "tool": {
            "klt_pin": cfg["klt_pin"],
            "klt_version": provenance.get("klt_version"),
            "klayout_version": provenance.get("klayout_version"),
            "engine": cfg["engine"],
            "deck": cfg["deck"],
            "runset": {
                "deck_file": cfg["deck_file"],
                "content_hash": runset.get("content_hash"),
                "klayout_application_version": runset.get("klayout_application_version"),
                "deck_vars": runset.get("deck_vars"),
                "exit_status": runset.get("exit_status"),
            },
            "device_params": cfg["device_params"],
        },
        "simulator": {"ngspice": args.ngspice, "backend": args.backend,
                      "wait_for_capacity_s": (None if args.probe
                                              else cfg["delta"]["wait_for_capacity_s"])},
        "extraction": {
            "device_count": extraction.get("device_count"),
            "net_count": extraction.get("net_count"),
            "device_counts": extraction.get("device_counts"),
            "netlist_sha256": extraction.get("netlist_sha256"),
            "model": extraction.get("model"),
            "engine": extraction.get("engine"),
            "parasitics_carried": extraction.get("parasitics_carried"),
            "params_not_carried": extraction.get("params_not_carried"),
            "header_pins": cfg["pins"],
            "net_correspondence": {
                "matched": len(correspondence.get("matched") or []),
                "unmatched_runset_nets": correspondence.get("unmatched_runset_nets"),
                "unmatched_curated_nets": correspondence.get("unmatched_curated_nets"),
                "disagreements": correspondence.get("disagreements"),
                "incomplete_geometry": correspondence.get("incomplete_geometry"),
                "attached_card_count": correspondence.get("attached_card_count"),
                "substrate_return": correspondence.get("substrate_return"),
                "omitted_couplings": correspondence.get("omitted_couplings"),
            },
        },
        # Quoted verbatim, never graded on (klt signoff reports it on the citation): the runset
        # engine never runs the floating-body check, so it reads `not_assessed` with null counts.
        "body_bias": (envelope or {}).get("body_bias"),
        # Null on every citable delta: the flattened schematic and the flat extraction
        # instantiate the same leaf devices the same number of times.
        "model_mismatch": (envelope or {}).get("model_mismatch"),
        # Call-site parameters the schematic cards set that the extracted cards do not. The
        # runset measures no `ng` or `m` for a MOS, so `ng=1`/`m=1` -- the PDK subcircuit's
        # own defaults -- are not carried; every other parameter is.
        "instance_params_not_carried": (envelope or {}).get("instance_params_not_carried"),
        "pin_count_mismatch": (envelope or {}).get("pin_count_mismatch"),
        "pin_order_mismatch": (envelope or {}).get("pin_order_mismatch"),
        "flat_dut_mismatch": (envelope or {}).get("flat_dut_mismatch"),
        "backend_failure": (envelope or {}).get("backend_failure"),
        "unfinished": (envelope or {}).get("unfinished"),
        "schematic_flatten": (envelope or {}).get("schematic_flatten"),
        "staged_dut": {
            # cm5_stage_dut's output: the attested source wrapped `.subckt ... vdd vref vss`
            # (decision record 0013), never committed.
            "sha256": sha256(args.staged_dut),
            # The PEX derivation of it (decision record 0025), never committed either.
            "pex_sha256": sha256(args.pex_dut),
            "derivation": derivation,
        },
        "testbench": {
            "request": args.source_request_rel,
            "request_sha256": sha256(args.source_request),
            "deck_template": args.template_rel,
            "template_sha256": sha256(args.template),
            "derived_request_sha256": sha256(args.request),
            "deck_sha256": sha256(args.deck),
            "node_map": request_derivation.get("node_map"),
            "envelope_request_sha256": tb.get("request_sha256"),
            "envelope_netlist_sha256": tb.get("netlist_sha256"),
            "envelope_schematic_netlist_sha256": tb.get("schematic_netlist_sha256"),
            "stage_model_inputs": (request.get("options") or {}).get("stage_model_inputs"),
            "osdi_preload": (request.get("options") or {}).get("osdi_preload"),
        },
        "sides": {"schematic": side("schematic"), "extracted": side("extracted"),
                  "nothing_simulated_corners": tb.get("nothing_simulated_corners")},
        "delta": delta,
        "envelope": ("sim/%s/envelopes/%s" % (cfg["bench"], args.envelope_name)
                     if envelope is not None else None),
        "extracted_netlist": args.extracted_netlist or None,
    }
    if reason:
        record["failure_reason"] = reason
    write_record(args.record, record)
    print("%s: wrote %s" % (args.bench, args.record))
    if envelope is not None:
        print("%s: wrote %s" % (args.bench, args.envelope_out))
    if args.extracted_netlist:
        print("%s: extracted netlist %s" % (args.bench, args.extracted_netlist))
    if delta:
        print("  delta %s: %s/%s rows passed over %s corners (simulated, %s backend)" % (
            delta["status"], delta["passed"], delta["delta_rows"], delta["corners"], args.backend))
        for row in delta["spec_rows"]:
            print("  %-22s %-8s %s" % (
            row["spec_row"], row["status"], "" if row["status"] == "pass" else
            "non-passing: %s" % ", ".join(row["non_passing_corners"][:6]) +
            (" ..." if len(row["non_passing_corners"]) > 6 else "")))
        for m in delta["measurements"]:
            w = m["worst_abs_delta_pct"]
            if w:
                print("  %-22s worst |delta| %7.3f%% at %s" % (
                    m["measurement"], w["delta_pct"], w["corner_id"]))
    if reason:
        print("%s: NOT PASSED: %s" % (args.bench, reason), file=sys.stderr)
        return 5
    return 0


if __name__ == "__main__":
    sys.exit(main())
