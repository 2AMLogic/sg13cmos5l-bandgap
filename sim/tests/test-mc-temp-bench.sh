#!/usr/bin/env bash
# Offline consistency test for the per-die vref(T) Monte Carlo bench
# sim/closed-loop-vref-mc-temp (issue #318). Needs only bash and python3: no PDK, no
# ngspice, no klt, no network. Run: bash sim/tests/test-mc-temp-bench.sh
#
# Separate from test-mc-bench.sh because that suite's checks (the yield window, the
# inflated control, the item-5 reproduction) have no counterpart here. Guarded: the three
# requests are comparable and fleet-safe; every committed envelope has its record; the
# completed `line` and `zero` campaigns cover every requested unit and their controls
# hold; the committed analysis and the README tables are recomputed from the envelopes;
# and analyze.py's accounting and window test are checked on a synthetic set.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import glob, hashlib, json, math, os, subprocess, sys, tempfile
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


# ---- the completed campaigns, their analysis and the README ---------------------------
def run_analyze(paths):
    return subprocess.run([sys.executable, "-I", os.path.join(root, BD, "analyze.py")] + paths,
                          capture_output=True, text=True, cwd=root)


def differences(a, b, at="$"):
    """Paths where two documents differ, floats to 1e-9 relative (1e-12 absolute)."""
    if isinstance(a, dict) and isinstance(b, dict) and a.keys() == b.keys():
        return [d for k in a for d in differences(a[k], b[k], "%s.%s" % (at, k))]
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        return [d for i, (x, y) in enumerate(zip(a, b)) for d in differences(x, y, "%s[%d]" % (at, i))]
    if isinstance(a, float) and isinstance(b, float):
        return [] if math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-12) else [at]
    return [] if a == b else [at]


sys.path.insert(0, os.path.join(root, BD))
sys.dont_write_bytecode = True
from report import tables

reports = sorted(glob.glob(os.path.join(root, BD, "analysis", "*.trim.json")))
check("an analysis of the completed campaigns is committed", bool(reports))
for path in reports:
    with open(path) as f:
        doc = json.load(f)
    name = os.path.basename(path)
    for key, inp in doc["inputs"].items():
        with open(os.path.join(root, inp["path"]), "rb") as f:
            check("%s input %s is the committed file" % (name, key),
                  hashlib.sha256(f.read()).hexdigest() == inp["sha256"], inp["path"])
    proc = run_analyze([doc["inputs"][k]["path"]
                        for k in ("line", "zero", "holdcheck", "committed_line")]
                       + ["--limits", doc["window_v"]["source"]["path"]])
    diff = differences(json.loads(proc.stdout), doc) if proc.returncode == 0 else ["$"]
    check("%s is reproduced from the envelopes" % name, not diff,
          proc.stderr[-300:] + str(diff[:5]))
    for campaign, per_supply in (("line", 300), ("zero", 20)):
        rec = load("%s/records/%s" % (BD, os.path.basename(doc["inputs"][campaign]["path"])))
        check("%s %s record is ok" % (name, campaign), rec.get("status") == "ok")
        acct = doc["accounting"][campaign]
        check("%s %s has %d usable dice at each of three supplies" % (name, campaign, per_supply),
              sorted(acct) == ["2.97", "3.30", "3.63"]
              and all(a["requested"] == a["completed"] == a["usable"] == per_supply
                      and not a["excluded"] for a in acct.values()), str(acct)[:300])
    check("%s zero control is exactly zero" % name, doc["zero_control"]["exact_zero"])
    hold = doc["hold_control"]
    check("%s method control held on all 90 pairs and discriminates" % name,
          hold["held"] and hold["comparisons"] == 90 and not hold["missing_pairs"]
          and hold["next_sample_differences_above_tolerance"] == 90, str(hold))
    check("%s line has spread at every supply" % name,
          all(s["residuals"]["27C"]["untrimmed"]["sigma_v"] > 0 for s in doc["by_supply"].values()))
    with open(os.path.join(root, BD, "README.md")) as f:
        readme = set(f.read().splitlines())
    missing = [r for rows in tables(doc).values() for r in rows if r not in readme]
    check("README.md carries every table row of %s" % name, not missing, str(missing[:3]))
    median_text = "median %.2f mV" % (1e3 * hold["median_abs_difference_next_sample_v"])
    check("README.md reports the next-sample median of %s" % name,
          any(median_text in row for row in readme), median_text)


# analyze.py on a synthetic set covering the whole holdcheck request (three supplies x ten
# dice x three temperatures). line stops at the same top sample index as holdcheck, so the
# "next sample" control has to wrap there.
def unit(sample, temp, values, supply=3.3):
    return {"corner_id": "c/%.2f/%d/%d" % (supply, temp, sample), "status": "pass",
            "supply_v": {"Vvdd": supply}, "temperature_c": temp,
            "monte_carlo": {"sample_index": sample, "seed": 10 + sample},
            "measurements": [{"name": k, "value": v, "status": "pass"} for k, v in values.items()]}


def die(v):
    return {"temp_points": 166, "vref_m40_v": v - 0.001, "vref_27_v": v,
            "vref_125_v": v + 0.002, "vref_min_v": v - 0.001, "vref_max_v": v + 0.002,
            "offset_worst_v": 0.002, "ptat_worst_v": 0.001,
            "ptat_min_v": 1.195, "ptat_max_v": 1.198}


SUPPLIES, N = (2.97, 3.3, 3.63), 10


def volts(k):
    return (1.19, 1.20, 1.21)[k % 3]


def line_set():
    return [unit(k, 27, die(volts(k)), s) for s in SUPPLIES for k in range(N)]


hold_set = [unit(k, t, {"vref_v": die(volts(k))[key]}, s) for s in SUPPLIES for k in range(N)
            for t, key in ((-40, "vref_m40_v"), (27, "vref_27_v"), (125, "vref_125_v"))]


def at(units, sample, temp=27, supply=3.3):
    return next(i for i, c in enumerate(units) if c["corner_id"] == "c/%.2f/%d/%d"
                % (supply, temp, sample))


with tempfile.TemporaryDirectory() as tmp:
    paths = [os.path.join(tmp, key + ".json") for key in ("line", "zero", "holdcheck", "committed")]
    with open(paths[3], "w") as f:
        json.dump({"measurements": [{"name": "vref_v", "monte_carlo": {"by_corner": [
            {"corner_id": "stat/%.3fV/27C" % s, "mean": 1.2, "stddev": 0.01, "n": 3}
            for s in SUPPLIES]}}]}, f)

    zero_set = [unit(k, 27, die(1.2), s) for s in SUPPLIES for k in range(2)]

    def run(line_units, hold_units=hold_set, zero_units=zero_set):
        for path, units in zip(paths, (line_units, zero_units, hold_units)):
            with open(path, "w") as f:
                json.dump({"corners": units}, f)
        return run_analyze(paths)

    proc = run(line_set())
    # The same set with one failed unit, one that never came back and two further dice.
    lossy = line_set()
    lossy[at(lossy, 1)]["status"] = "error"
    lossy[at(lossy, 1)]["diagnostics"] = [{"code": "boom", "severity": "error"}]
    del lossy[at(lossy, 2)]
    lossy += [unit(k, 27, die(1.197)) for k in (10, 11)]
    partial = run(lossy)
    # Identity and point-count defects: each must be excluded, not silently counted.
    repeated = run(line_set() + [line_set()[at(line_set(), 1)]])
    first = at(hold_set, 0, -40, 2.97)
    rest = hold_set[:first] + hold_set[first + 1:]
    dropped = run(line_set(), rest)
    doubled = run(line_set(), rest + rest[:1])
    short = []
    for points in (None, 165):
        units = line_set()
        bad = units[at(units, 1)]
        if points is None:
            bad["measurements"] = [m for m in bad["measurements"] if m["name"] != "temp_points"]
        else:
            bad["measurements"][0]["value"] = points
        short.append(run(units))
    stray = run(line_set() + [unit(1, 85, die(1.2))])

    # Population dice are usable but none have a matching holdcheck sample.
    disjoint = run([unit(k, 27, die(volts(k)), s) for s in SUPPLIES for k in (10, 11)])
    # A singleton, two identical dice, and an empty group at the three supplies.
    sparse = run([unit(0, 27, die(volts(0)), 2.97)]
                 + [unit(k, 27, die(1.2), 3.3) for k in (0, 1)])
    # With line_set(), the neighbours of samples 0 and 2 differ by 10 and 20 mV.
    two_pairs = run(line_set(), [hold_set[at(hold_set, k)] for k in (0, 2)])
    sparse_zero = []
    for n in (0, 1):
        available = [c for c in zero_set
                     if c["supply_v"]["Vvdd"] != 3.63 or c["monte_carlo"]["sample_index"] < n]
        sparse_zero.append(run(line_set(), zero_units=available))

check("analyze.py runs when line and holdcheck share their top sample index",
      proc.returncode == 0, proc.stderr[-300:])
if proc.returncode == 0:
    out = json.loads(proc.stdout)
    hold = out["hold_control"]
    check("  ... holding the same seed and telling two samples apart",
          hold["held"] and hold["comparisons"] == 90
          and hold["median_abs_difference_next_sample_v"] > hold["tolerance_v"], str(hold))
    check("  ... with an exactly zero control", out["zero_control"]["exact_zero"])
    # Vt = 1.19696 and the reporting window spans the nominal voltage: the offset curve spans
    # Vt-0.001 .. Vt+0.002 for every die; the four untrimmed dice at 1.19 dip to 1.189.
    y = out["by_supply"]["3.30"]["yield"]
    check("  ... and the window test on signed extrema",
          (y["offset"]["inside"], y["untrimmed"]["inside"], y["untrimmed"]["below_window"],
           y["untrimmed"]["above_window"], y["ptat_gain"]["inside"]) == (10, 0, 4, 6, 10), str(y))

check("analyze.py runs with a failed and a missing unit", partial.returncode == 0,
      partial.stderr[-300:])
if partial.returncode == 0:
    out = json.loads(partial.stdout)
    acct = out["accounting"]["line"]["3.30"]
    reasons = {e["sample"]: e["reason"] for e in acct["excluded"]}
    check("  ... counting requested, completed, usable and excluded apart",
          (acct["requested"], acct["completed"], acct["usable"]) == (300, 10, 10)
          and len(reasons) == 290 and "boom" in reasons[1]
          and reasons[2] == "no unit in the envelope", str(acct)[:300])
    check("  ... naming the holdcheck pairs it could not join",
          len(out["hold_control"]["missing_pairs"]) == 6)
    y = out["by_supply"]["3.30"]["yield"]["offset"]
    check("  ... and excluded dice counted as outside in the conservative yield",
          (y["usable"], y["excluded"]) == (10, 290)
          and y["yield_counting_excluded_as_outside"] == y["inside"] / 300, str(y))

for label, proc in (("missing holdcheck temperature", dropped),
                    ("duplicate replacing a holdcheck temperature", doubled)):
    check("analyze.py runs with a %s" % label, proc.returncode == 0, proc.stderr[-300:])
    if proc.returncode != 0:
        continue
    out = json.loads(proc.stdout)
    hold, acct = out["hold_control"], out["accounting"]["holdcheck"]["2.97"]
    # The duplicate is of the 27 C solve, so that identity is ambiguous and lost too.
    lost = [-40] if label.startswith("missing") else [-40, 27]
    check("  ... which fails the method control",
          not hold["held"] and hold["comparisons"] == 90 - len(lost)
          and hold["missing_pairs"] == [{"supply": 2.97, "sample": 0, "temp": t} for t in lost]
          and (acct["requested"], acct["usable"]) == (30, 30 - len(lost)), str((acct, hold))[:300])

for label, proc in (("repeated population unit", repeated), ("sweep without temp_points", short[0]),
                    ("sweep of 165 points", short[1])):
    check("analyze.py runs with a %s" % label, proc.returncode == 0, proc.stderr[-300:])
    if proc.returncode != 0:
        continue
    out = json.loads(proc.stdout)
    acct = out["accounting"]["line"]["3.30"]
    y = out["by_supply"]["3.30"]["yield"]["ptat_gain"]
    check("  ... which drops that die from accounting, comparisons and yield",
          (acct["requested"], acct["usable"], y["usable"], y["inside"], y["excluded"])
          == (300, 9, 9, 9, 291) and len(out["hold_control"]["missing_pairs"]) == 3
          and not out["hold_control"]["held"]
          and any(e["sample"] == 1 for e in acct["excluded"]), str(y))
check("analyze.py refuses a unit the request does not ask for",
      stray.returncode != 0 and "not in the request" in stray.stderr, stray.stderr[-300:])

check("analyze.py emits accounting when no holdcheck pair can be joined",
      disjoint.returncode == 0, disjoint.stderr[-300:])
if disjoint.returncode == 0:
    out = json.loads(disjoint.stdout)
    h = out["hold_control"]
    check("  ... listing every missing pair with undefined comparison statistics",
          not h["held"] and h["comparisons"] == 0
          and h["max_abs_difference_same_seed_v"] is None
          and h["median_abs_difference_next_sample_v"] is None
          and {(p["supply"], p["sample"], p["temp"]) for p in h["missing_pairs"]}
              == {(s, k, t) for s in SUPPLIES for k in range(N) for t in (-40, 27, 125)}
          and all(a["usable"] == 2 for a in out["accounting"]["line"].values()))

check("analyze.py handles singleton, constant and empty population groups",
      sparse.returncode == 0, sparse.stderr[-300:])
if sparse.returncode == 0:
    out = json.loads(sparse.stdout)
    one, flat, empty = (out["by_supply"][s] for s in ("2.97", "3.30", "3.63"))
    p = one["at_27C_vs_committed"]
    check("  ... preserving one die's yield and mean with sample sigma and SE undefined",
          one["yield"]["ptat_gain"]["inside"] == 1 and p["mean_v"] == volts(0)
          and p["sigma_v"] is None and p["se_of_mean_difference_v"] is None
          and one["residuals"]["125C"]["offset"]["three_sigma_bound_v"] is None)
    check("  ... distinguishing measured zero spread from undefined ratios and correlations",
          flat["at_27C_vs_committed"]["sigma_v"] == 0
          and flat["correlation_with_error_at_27C"]["125C"] is None
          and flat["ratio_to_untrimmed"]["m40C"]["offset"]["sigma_v"] is None)
    y = empty["yield"]["ptat_gain"]
    check("  ... keeping empty-group counts and avoiding self-comparisons on the lone die",
          y["usable"] == y["inside"] == 0 and y["excluded"] == 300 and y["yield"] is None
          and out["hold_control"]["comparisons"] == 9
          and out["hold_control"]["next_sample_comparisons"] == 6)
    check("  ... showing undefined results in the Markdown tables",
          any(row.startswith("| 2.97 |") and "—" in row for row in tables(out)["prior"]))

check("an even-sized next-sample median averages the two middle differences",
      two_pairs.returncode == 0 and math.isclose(
          json.loads(two_pairs.stdout)["hold_control"]["median_abs_difference_next_sample_v"],
          0.015), two_pairs.stderr[-300:])

for n, result in enumerate(sparse_zero):
    check("analyze.py reports the zero control with %d usable dice at one supply" % n,
          result.returncode == 0, result.stderr[-300:])
    if result.returncode == 0:
        z = json.loads(result.stdout)["zero_control"]
        group = z["by_supply"].get("3.63", {})
        check("  ... requiring at least two replicates at every requested supply",
              not z["exact_zero"] and z["max_spread_v"] is None and group.get("dice") == n
              and group["spreads_checked"] == 0 and group["max_spread_v"] is None
              and z["by_supply"]["2.97"]["max_spread_v"] == 0, str(z))

sys.exit(checks.finish("all per-die temperature MC bench consistency checks passed"))
PY
