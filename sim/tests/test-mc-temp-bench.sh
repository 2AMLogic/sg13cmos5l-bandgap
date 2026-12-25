#!/usr/bin/env bash
# Offline consistency test for the per-die vref(T) Monte Carlo bench
# sim/closed-loop-vref-mc-temp (issue #318). Needs only bash and python3: no PDK, no
# ngspice, no klt, no network. Run: bash sim/tests/test-mc-temp-bench.sh
#
# Separate from test-mc-bench.sh because that suite's checks (the yield window, the
# inflated control, the item-5 reproduction) have no counterpart here. Guarded: the three
# requests are comparable and fleet-safe; every committed envelope has its record; and
# analyze.py runs, including at the highest sample index its two inputs share. The `line`
# and `zero` campaigns have not run, so no envelope of theirs is required.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import json, os, subprocess, sys, tempfile
root = sys.argv[1]
sys.path.insert(0, sys.argv[2])
from bench_checks import (BASE_BENCH_KEYS, CheckRunner, check_deck_path_agreement,
                          check_deck_template, check_envelope_coverage, check_paired_record,
                          check_request_portability, load_bench_json,
                          read_runner_dut_contract)

BENCH = "closed-loop-vref-mc-temp"
BD = "sim/%s" % BENCH
checks = CheckRunner(root)
check, load, exists = checks.check, checks.load, checks.exists

meta = load_bench_json(checks, BENCH, BASE_BENCH_KEYS + ("campaigns", "trim_target_v"),
                       "bench.json has every key mc-run.sh and analyze.py read", exists_keys=())
check_deck_path_agreement(checks, BENCH, meta)
with open(os.path.join(root, BD, meta["deck_template"])) as f:
    check_deck_template(checks, None, f.read(), read_runner_dut_contract(checks)[2])

campaigns = {c["name"]: c for c in meta["campaigns"]}
check("bench.json declares the line, zero and holdcheck campaigns",
      sorted(campaigns) == ["holdcheck", "line", "zero"], str(sorted(campaigns)))
req = {n: load("%s/%s" % (BD, c["request"])) for n, c in campaigns.items()}
for name, r in req.items():
    check_request_portability(checks, name, r)
    check("%s request waits for fleet capacity" % name,
          r.get("batch", {}).get("capacity_wait_s", 0) >= 600)
    names = [m["name"] for m in r["measurements"]]
    check("%s request declares its campaign's graded measurement" % name,
          campaigns[name].get("measurement") in names, str(names))


def mc(name):
    return {k: req[name]["monte_carlo"].get(k) for k in ("seed", "vary", "seed_scope")}


def sections(name):
    return [s["section"] for p in req[name]["corners"]["process"] for s in p["sections"]]


check("the three campaigns share seed, vary and seed_scope",
      mc("line") == mc("zero") == mc("holdcheck"), str([mc(n) for n in req]))
check("seed_scope is shared, so sample k is one die", mc("line")["seed_scope"] == "shared")
check("line draws at least 300 dice", req["line"]["monte_carlo"]["n"] >= 300)
check("zero selects no statistical section",
      not any("stat" in s or "mismatch" in s for s in sections("zero")), str(sections("zero")))
check("line and holdcheck select the same statistical sections",
      sections("line") == sections("holdcheck") and all("stat" in s for s in sections("line")))
check("the three campaigns run the same supplies",
      len({json.dumps(r["corners"]["supply_v"]) for r in req.values()}) == 1)
for key in ("analysis", "measurements"):
    check("zero and line share %s" % key, req["zero"][key] == req["line"][key])
points = next(m for m in req["line"]["measurements"] if m["name"] == "temp_points")
check("the sweep is -40..125 C in 1 C steps and temp_points pins its 166 points",
      req["line"]["analysis"] == {"kind": "dc", "args": "temp -40 125 1"}
      and points.get("limits") == {"min": 166, "max": 166})

env_dir = os.path.join(root, BD, "envelopes")
envelopes = sorted(os.listdir(env_dir))
check("at least one campaign envelope is committed", bool(envelopes))
for name in envelopes:
    rel, rec_rel = "%s/envelopes/%s" % (BD, name), "%s/records/%s" % (BD, name)
    if not exists(rec_rel):
        check("%s has a record of the same name" % name, False, rec_rel)
        continue
    rec = load(rec_rel)
    if rec.get("status") == "failed":
        check("%s failed record names its envelope and its reason" % name,
              rec.get("envelope") == rel and bool(rec.get("failure_reason")))
        continue
    check_paired_record(checks, name, rel, rec)
    check_envelope_coverage(checks, "%s covers every expanded unit" % name, load(rel))
    check("%s record names its fleet job(s)" % name,
          bool(rec.get("fleet_jobs")) and all(j.get("job_id") for j in rec["fleet_jobs"]))
    check("%s record reports its expectation as met" % name,
          (rec.get("expectation") or {}).get("met") is True)


# analyze.py on a three-die synthetic set: line and holdcheck share every sample index, so
# the "next sample" control has to wrap at the top one.
def unit(sample, temp, values):
    return {"corner_id": "c/%d/%d" % (temp, sample), "status": "pass", "supply_v": {"Vvdd": 3.3},
            "temperature_c": temp, "monte_carlo": {"sample_index": sample, "seed": 10 + sample},
            "measurements": [{"name": k, "value": v, "status": "pass"} for k, v in values.items()]}


def die(v):
    return {"vref_m40_v": v - 0.001, "vref_27_v": v, "vref_125_v": v + 0.002,
            "vref_min_v": v - 0.001, "vref_max_v": v + 0.002,
            "offset_worst_v": 0.002, "ptat_worst_v": 0.001}


V = (1.19, 1.20, 1.21)
fake = {
    "line": {"corners": [unit(k, 27, die(v)) for k, v in enumerate(V)]},
    "zero": {"corners": [unit(k, 27, die(1.2)) for k in range(3)]},
    "holdcheck": {"corners": [unit(k, t, {"vref_v": die(v)[key]})
                              for k, v in enumerate(V) for t, key in
                              ((-40, "vref_m40_v"), (27, "vref_27_v"), (125, "vref_125_v"))]},
    "committed": {"measurements": [{"name": "vref_v", "monte_carlo": {"by_corner": [
        {"corner_id": "stat/3.300V/27C", "mean": 1.2, "stddev": 0.01, "n": 3}]}}]},
}
with tempfile.TemporaryDirectory() as tmp:
    paths = []
    for key, body in fake.items():
        paths.append(os.path.join(tmp, key + ".json"))
        with open(paths[-1], "w") as f:
            json.dump(body, f)
    proc = subprocess.run([sys.executable, "-I", os.path.join(root, BD, "analyze.py")] + paths,
                          capture_output=True, text=True)
check("analyze.py runs when line and holdcheck share their top sample index",
      proc.returncode == 0, proc.stderr[-300:])
if proc.returncode == 0:
    out = json.loads(proc.stdout)
    hold = out["hold_control"]
    check("  ... holding the same seed and telling two samples apart",
          hold["held"] and hold["comparisons"] == 9
          and hold["median_abs_difference_next_sample_v"] > hold["tolerance_v"], str(hold))
    check("  ... with an exactly zero control", out["zero_control"]["exact_zero"])

sys.exit(checks.finish("all per-die temperature MC bench consistency checks passed"))
PY
