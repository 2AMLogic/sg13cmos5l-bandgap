#!/usr/bin/env python3
"""Netlist derivation, verdicts and record for sim/closed-loop-stability (issue #319).
Stdlib only; called by that bench's run.sh with `python3 -I`, not an operator entry point.

    stability.py check-extraction <repo> <bench.json>
    stability.py open-loop --kind schematic|extracted --in <netlist> --out <file>
    stability.py collection <attempt directory>
    stability.py supersedes <new envelope> <kept envelope>
    stability.py record --bench-json .. --dut .. --out <record> --ac <envelope>
        --tran <envelope> [--tran-half <envelope>] --meta <json file>

`open-loop` separates the amplifier's output node from `fb` and adds `drive` to the top-level
pins. The drive side is the two amplifier output devices' channel terminals and the tail
gate (the amplifier's own `out` port, as sim/closed-loop-psrr-cand/probe-stability.sh breaks
it); everything else on `fb` stays on the load side.
"""
import argparse
import json
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from cm5_record import sha256, staged_models_match, write_record

TOP = "sg13cmos5l_bandgap_top"


def check_extraction(root, bench):
    """Bind the selected extraction to the current top, even if both old files agree."""
    config = json.loads((root / "sim/pex-bandgap-top/pex.json").read_text())
    envelope = json.loads((root / bench["extracted_envelope"]).read_text())
    layout = config["layout"]
    if (envelope["layout"]["path"] != layout or
            envelope["provenance"]["input"]["content_hash"] != "sha256:" + sha256(root / layout)):
        raise ValueError("extraction does not match the current top GDS")
    netlist = bench["extracted_netlist"]
    if sha256(root / netlist) != envelope["extraction"]["netlist_sha256"].removeprefix("sha256:"):
        raise ValueError("extracted netlist does not match the PEX envelope")


def open_schematic(text):
    amp = "Xx2 sns2 sns1 vss fb vdd bandgap_amp"
    head = ".subckt %s vdd vref vss" % TOP
    lines = text.splitlines()
    if lines.count(amp) != 1 or lines.count(head) != 1:
        raise ValueError("expected one amplifier call and one top-level wrapper")
    lines[lines.index(amp)] = amp.replace(" fb ", " drive ")
    lines[lines.index(head)] = head + " drive fb"
    return "\n".join(lines) + "\n"


def open_extracted(text):
    """The extracted netlist is flat: move the three driver terminals from fb to drive.
    Each is identified by what else it touches; MOS channel terminals are tokens 1 and 3."""
    lines = text.splitlines()
    roles = {
        "output_pmos": lambda m, n: m == "sg13_hv_pmos" and n[1] == "pn" and "fb" in (n[0], n[2]),
        "output_nmos": lambda m, n: m == "sg13_hv_nmos" and n[1] == "d1" and "fb" in (n[0], n[2]),
        "tail_gate": lambda m, n: m == "sg13_hv_pmos" and n[1] == "fb" and "tail" in (n[0], n[2]),
    }
    hits = {role: [] for role in roles}
    heads = []
    for i, line in enumerate(lines):
        tok = line.split()
        if tok[:2] == [".SUBCKT", TOP]:
            heads.append(i)
        if len(tok) < 6 or not tok[0].startswith("X$"):
            continue
        for role, match in roles.items():
            if match(tok[5], tok[1:5]):
                hits[role].append(i)
    if len(heads) != 1 or any(len(v) != 1 for v in hits.values()):
        raise ValueError("expected one header and one device per driver role, got %s"
                         % {k: len(v) for k, v in hits.items()})
    for role, (i,) in hits.items():
        tok = lines[i].split()
        where = [2] if role == "tail_gate" else [k for k in (1, 3) if tok[k] == "fb"]
        if len(where) != 1:
            raise ValueError("%s has fb on %d channel terminals" % (role, len(where)))
        tok[where[0]] = "drive"
        lines[i] = " ".join(tok)
    lines[heads[0]] += " drive"
    return "\n".join(lines) + "\n"


def ac_verdict(m, errors):
    """(crossings, verdict). `crossings` is "0", "1" or ">=2"."""
    if m.get("crossover_hz") is None:
        if any("no_" in e and "crossing" in e for e in errors.get("crossover_hz", [])):
            return "0", "undetermined"
        return None, "undetermined"
    above = m.get("gain_above_crossover_db")
    if above is None or m.get("phase_margin_deg") is None:
        return None, "undetermined"
    if above > 0:
        return ">=2", "undetermined"
    pm = m["phase_margin_deg"]
    return "1", "stable" if pm > 0 else "unstable" if pm < 0 else "undetermined"


def tran_verdict(m, rules):
    early, late = m.get("early_pp_v"), m.get("late_pp_v")
    if early is None or late is None or not math.isfinite(early) or not math.isfinite(late):
        return "undetermined"
    if late >= rules["sustained_late_pp_v"] or late > rules["growth_ratio"] * early:
        return "unstable"
    if late <= rules["decay_ratio"] * early and early > 0:
        return "stable"
    return "undetermined"


def points(envelope):
    """{corner_id: ({name: value}, {name: [diagnostic messages]})} for every corner."""
    out = {}
    for c in envelope["corners"]:
        values = {m["name"]: m.get("value") for m in c.get("measurements") or []}
        errors = {}
        for d in c.get("diagnostics") or []:
            msg = str(d.get("message", ""))
            for name in values:
                if name in msg:
                    errors.setdefault(name, []).append(msg)
        if c["corner_id"] in out:
            raise ValueError("duplicate corner %s" % c["corner_id"])
        out[c["corner_id"]] = (values, errors)
    return out


def reduce_points(ac, tran, half, rules):
    if set(ac) != set(tran) or (half is not None and set(half) != set(tran)):
        raise ValueError("the envelopes do not cover the same corners")
    rows = []
    for corner in sorted(ac):
        values, errors = ac[corner]
        crossings, av = ac_verdict(values, errors)
        t = tran[corner][0]
        tv = tran_verdict(t, rules)
        row = {"corner_id": corner, "unity_crossings": crossings, "ac_verdict": av,
               "tran_verdict": tv,
               "agree": None if "undetermined" in (av, tv) else av == tv}
        row.update(values)
        row.update(t)
        if half is not None:
            h = half[corner][0]
            row.update({"half_step_" + k: h.get(k) for k in ("early_pp_v", "late_pp_v")})
            row["half_step_tran_verdict"] = tran_verdict(h, rules)
        rows.append(row)
    return rows


def summarise(rows):
    def count(key):
        out = {}
        for r in rows:
            if key in r:
                out[str(r[key])] = out.get(str(r[key]), 0) + 1
        return out

    def span(key):
        have = [(r[key], r["corner_id"]) for r in rows if r.get(key) is not None]
        if not have:
            return None
        lo, hi = min(have), max(have)
        return {"min": lo[0], "min_at": lo[1], "max": hi[0], "max_at": hi[1], "points": len(have)}

    out = {"points": len(rows)}
    out.update({k: count(k) for k in
                ("unity_crossings", "ac_verdict", "tran_verdict", "half_step_tran_verdict", "agree")})
    out.update({k: span(k) for k in ("loop_gain_lf_db", "crossover_hz", "phase_margin_deg",
                                     "early_pp_v", "late_pp_v")})
    if any("gain_margin_db" in r for r in rows):
        out.update({k: span(k) for k in ("gain_margin_db", "phase_crossover_hz")})
        out["gain_margin_unavailable"] = [r["corner_id"] for r in rows
                                          if r.get("gain_margin_db") is None]
    out["half_step_verdict_changes"] = [r["corner_id"] for r in rows
                                        if "half_step_tran_verdict" in r
                                        and r["half_step_tran_verdict"] != r["tran_verdict"]]
    return out


def control_check(row, committed, tol):
    """Compare the control point with the committed candidate record. A missing measurement
    fails the control."""
    need = ("phase_margin_deg", "crossover_hz", "loop_gain_lf_db", "early_pp_v", "late_pp_v")
    missing = [k for k in need if row.get(k) is None]
    if missing:
        return {"within_tolerance": {k: False for k in missing}, "reproduced": False}
    checks = {
        "phase_margin_deg": abs(row["phase_margin_deg"] - committed["phase_margin_deg"])
        <= tol["phase_margin_deg_abs"],
        "crossover_hz": abs(row["crossover_hz"] / committed["crossover_hz"] - 1)
        <= tol["crossover_rel"],
        "loop_gain_lf_db": abs(row["loop_gain_lf_db"] - committed["loop_gain_1hz_db"])
        <= tol["loop_gain_lf_db_abs"],
        "early_pp_v": 1 / tol["early_pp_factor"]
        <= row["early_pp_v"] / committed["vref_pp_80_180ns_v"] <= tol["early_pp_factor"],
        "late_pp_v": abs(row["late_pp_v"] / committed["vref_pp_800_1000ns_v"] - 1)
        <= tol["late_pp_rel"],
        "both_unstable": row["ac_verdict"] == "unstable" and row["tran_verdict"] == "unstable",
    }
    return {"within_tolerance": checks, "reproduced": all(checks.values())}


# Corner diagnostics klt uses for units that never ran: the worker's own skips, and (with any
# `batch_*` code) the ones the batch backend lost.
WORKER_SKIPS = {"budget_exceeded", "orphaned", "timeout_budget_unreachable"}


def codes(corner):
    return {str(d.get("code", "")) for d in corner.get("diagnostics") or []}


def lost(code):
    return code == "lost_shard" or code.startswith("batch_")


def ran(envelope):
    """Ids of the corners that ran, with or without every measurement available."""
    return {c["corner_id"] for c in envelope["corners"]
            if not any(x in WORKER_SKIPS or lost(x) for x in codes(c))}


def supersedes(new, kept):
    """Whether a later collection may replace the kept one: it loses no corner that ran,
    or it has more of them."""
    a, b = ran(new), ran(kept)
    return a >= b or len(a) > len(b)


def collection(attempt):
    """Classify one klt invocation. Only a terminal structured refusal permits a fresh retry."""
    stdout = (attempt / "stdout.json").read_text(errors="replace")
    stderr = (attempt / "stderr").read_text(errors="replace")

    def document(text):
        try:
            obj = json.loads(text)
        except ValueError:
            return {}
        return obj if isinstance(obj, dict) else {}

    report = document(stdout)
    corners = report.get("corners")
    if isinstance(corners, list) and corners:
        try:
            points(report)  # A usable envelope must also be readable by the record writer.
            found = set().union(*(codes(c) for c in corners))
            remote = (report.get("environment") or {}).get("remote") or {}
            unrun = remote.get("unrun_units") or remote.get("unlaunched_shards")
        except (AttributeError, KeyError, TypeError, ValueError):
            return "failed"
        if found & WORKER_SKIPS:
            # The same limits would skip them again; never retried here. A lost or unlaunched
            # shard beside them may still have a job outstanding.
            outstanding = remote.get("unlaunched_shards") or any(map(lost, found))
            return "skipped-open" if outstanding else "skipped"
        return "partial" if unrun or any(map(lost, found)) else "collected"

    # In JSON mode klt can prefix its terminal error with progress lines on stderr.
    # An earlier capacity message does not establish the outcome of the paid launch.
    stderr_report = document(stderr[stderr.rfind("\n{") + 1:])
    error = stderr_report.get("error") or report.get("error")
    diagnostics = stdout + "\n" + stderr
    if "batch_launch_unknown" in diagnostics or re.search(r"\blaunch\b.*\b(timed out|timeout)\b",
                                                          diagnostics, re.IGNORECASE):
        if isinstance(error, dict) and error.get("job_id"):
            print("Unconfirmed fleet job %s" % error["job_id"], file=sys.stderr)
        return "unknown"
    if isinstance(error, dict) and error.get("code") in ("batch_no_capacity", "batch_concurrency_cap"):
        return "refused"
    return "failed"


def record(args):
    bench = json.load(open(args.bench_json))
    envs = {k: json.load(open(p)) for k, p in
            (("ac", args.ac), ("tran", args.tran), ("tran_half", args.tran_half)) if p}
    pts = {k: points(e) for k, e in envs.items()}
    rows = reduce_points(pts["ac"], pts["tran"], pts.get("tran_half"), bench["verdict_rules"])
    out = json.load(open(args.meta))
    out.update({"schema_version": 1, "kind": bench["kind"], "label": "SIMULATED",
                "bench": bench["bench"], "dut": args.dut, "output_load": bench["output_load"],
                "verdict_rules": bench["verdict_rules"], "points": rows,
                "summary": summarise(rows), "envelopes": {}})
    for key, path in (("ac", args.ac), ("tran", args.tran), ("tran_half", args.tran_half)):
        if not path:
            continue
        env = envs[key].get("environment") or {}
        out["envelopes"][key] = {
            "file": "sim/closed-loop-stability/envelopes/" + Path(path).name,
            "sha256": sha256(path), "status": envs[key].get("status"),
            "job": (env.get("remote") or {}).get("job_id"),
            "models_hashes_match": staged_models_match(
                env.get("staged_model_inputs"),
                (env.get("remote") or {}).get("runner_model_inputs")),
        }
    if args.dut == "control":
        ctl = bench["positive_control"]
        repo = Path(__file__).resolve().parents[2]
        committed = json.load(open(repo / ctl["committed_record"]))
        out["positive_control"] = dict(control_check(rows[0], committed, ctl["tolerance"]),
                                       committed_record=ctl["committed_record"],
                                       tolerance=ctl["tolerance"])
    write_record(args.out, out)
    print(json.dumps({"summary": out["summary"],
                      "positive_control": out.get("positive_control")}, indent=1))
    if args.dut == "control" and not out["positive_control"]["reproduced"]:
        return 5
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description="closed-loop stability bench (issue #319)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    extraction = sub.add_parser("check-extraction")
    extraction.add_argument("root", type=Path)
    extraction.add_argument("bench_json", type=Path)
    o = sub.add_parser("open-loop")
    o.add_argument("--kind", choices=("schematic", "extracted"), required=True)
    o.add_argument("--in", dest="infile", required=True)
    o.add_argument("--out", required=True)
    c = sub.add_parser("collection")
    c.add_argument("attempt", type=Path)
    p = sub.add_parser("supersedes")
    p.add_argument("new", type=Path)
    p.add_argument("kept", type=Path)
    r = sub.add_parser("record")
    for name in ("--bench-json", "--out", "--ac", "--tran", "--meta"):
        r.add_argument(name, required=True)
    r.add_argument("--tran-half")
    r.add_argument("--dut", choices=("schematic", "extracted", "control"), required=True)
    args = ap.parse_args(argv)
    if args.cmd == "check-extraction":
        try:
            check_extraction(args.root, json.loads(args.bench_json.read_text()))
        except (OSError, KeyError, ValueError) as exc:
            sys.exit("closed-loop-stability: %s" % exc)
        return 0
    if args.cmd == "collection":
        print(collection(args.attempt))
        return 0
    if args.cmd == "supersedes":
        return 0 if supersedes(*(json.loads(p.read_text()) for p in (args.new, args.kept))) else 1
    if args.cmd == "record":
        return record(args)
    fn = open_schematic if args.kind == "schematic" else open_extracted
    Path(args.out).write_text(fn(Path(args.infile).read_text()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
