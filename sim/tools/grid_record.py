"""Private grid record writer for sim/grid-run.sh and its offline fixtures.

Both callers use python3 -I, which leaves this script's directory off sys.path.
Resolve cm5_record beside this file so callers can run from any directory.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cm5_record import grid_summary, sha256, staged_models_match, write_record
from cm5_record import klt_version as get_klt_version

(env_p, envelope_out, rec_p, envelope_name, bench_p, deck_p, tmpl_p, request_p, dut_p,
 dut_rel, ngspice, pdk_rev, sha, stamp, pin_p, src_repo, src_commit, klt_rc, backend,
 klt_err_p, bench, staged_dut_sha256, staged_dut_subckt, repo_dir) = sys.argv[1:]

bench_meta = json.load(open(bench_p))
pin = json.load(open(pin_p))
try:
    envelope = json.load(open(env_p))
except Exception:
    envelope = None

# The envelope is committed verbatim whatever it says -- it is the cited artifact, and a
# failing grid is evidence of a failing grid. Only an unparseable submit has nothing to commit.
if envelope is not None:
    write_record(envelope_out, envelope)

summary = grid_summary(envelope)
reason = None
if int(klt_rc) != 0:
    reason = "klt sim exited %s: %s" % (klt_rc, open(klt_err_p).read()[-600:].strip())
elif summary is None:
    reason = "klt sim wrote no parseable JSON envelope"
elif summary["envelope_status"] != "pass":
    reason = "grid status %r: %s/%s points passed" % (
        summary["envelope_status"], summary["points_passed"], summary["points_total"])

# schema_version 1 is the common grid-record shape decision record 0008 deferred to the
# first #30 bench and 0011 defines. A record with no schema_version is one of the two
# legacy single-corner shapes (sim/smoke, closed-loop-vref-pvt/run.sh).
staged = ((envelope or {}).get("environment") or {}).get("staged_model_inputs") or []
remote = ((envelope or {}).get("environment") or {}).get("remote") or {}
runner_inputs = remote.get("runner_model_inputs")
record = {
    "schema_version": 1,
    "kind": bench_meta["kind"],
    "label": "SIMULATED",
    "status": "failed" if reason else "ok",
    "bench": bench,
    "testbench": bench_meta["testbench"],
    "spec_rows": bench_meta["spec_rows"],
    "criteria": bench_meta["criteria"],
    "timestamp_utc": stamp,
    "repo_git_sha": sha,
    "pdk_revision": pdk_rev,
    "pdk": {"name": pin["pdk"], "pin_file": "sim/pdk.json"},
    "source_repo": src_repo,
    "source_commit": src_commit,
    "source_path": dut_rel,
    "source_file_sha256": sha256(dut_p),
    # The staged DUT is the source wrapped in `.subckt <staged_dut_subckt> vdd vref vss`
    # with its `.end` card dropped, derived by cm5_stage_dut and never committed (decision
    # record 0013). source_file_sha256 still pins the unedited source; this pins what RAN.
    "staged_dut_sha256": staged_dut_sha256,
    "staged_dut_subckt": staged_dut_subckt,
    "simulator": {"ngspice": ngspice, "klt": get_klt_version(), "backend": backend},
    "deck_sha256": sha256(deck_p),
    "template_sha256": sha256(tmpl_p),
    "request_sha256": sha256(request_p),
    "osdi_preload": bench_meta["osdi"],
    "envelope": "sim/%s/envelopes/%s" % (bench, envelope_name) if envelope is not None else None,
    # What binds the models that RAN to sim/pdk.json's pin: options.stage_model_inputs uploads
    # this host's pinned corner libraries and their closure, and the worker reports back the
    # hashes it received. The batch image's own PDK tree publishes no revision stamp, so without
    # this the pdk_revision above would only describe the submitting host (sim/README.md).
    "models_staged": {
        "count": len(staged),
        "runner_reported_count": None if runner_inputs is None else len(runner_inputs),
        "hashes_match": staged_models_match(staged, runner_inputs),
        "files": [{"name": s["name"], "kind": s["kind"], "sha256": s["sha256"]} for s in staged],
    },
    "grid": summary,
}
if bench_meta.get("candidate_patch"):
    patch = bench_meta["candidate_patch"]
    record["candidate_patch"] = {"path": patch, "sha256": sha256(os.path.join(repo_dir, patch))}
if reason:
    record["failure_reason"] = reason
write_record(rec_p, record)
print("%s: wrote %s" % (bench, rec_p))
if envelope is not None:
    print("%s: wrote %s" % (bench, envelope_out))
if reason:
    print("%s: NOT PASSED: %s" % (bench, reason), file=sys.stderr)
    sys.exit(5)
print("  %s/%s points passed (simulated, %s backend)" % (
    summary["points_passed"], summary["points_total"], backend))
for row in summary["rows"]:
    if row.get("limits"):
        wc = row.get("worst_case") or {}
        print("  %-22s %-8s worst %-14s at %s" % (
            row["name"], row["status"], wc.get("value"), wc.get("corner_id")))
