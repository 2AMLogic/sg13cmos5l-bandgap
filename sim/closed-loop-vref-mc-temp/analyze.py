#!/usr/bin/env python3
"""Trim residuals, correlations and yield from the per-die vref(T) envelopes (#318, #332).

    python3 -I sim/closed-loop-vref-mc-temp/analyze.py LINE ZERO HOLDCHECK COMMITTED [--limits FILE]

Expected units are the (supply, sample, temperature) identities of each committed request.
A missing or duplicated identity, a unit that did not pass, and a sweep without the
requested `temp_points` are excluded with a reason; only the remaining rows are used. A unit
the request does not ask for is an error.

Each argument is a committed envelope; COMMITTED is the sim/closed-loop-vref-mc `line`
envelope the 27 C mean and sigma are compared with. Prints one JSON document. Everything
here is IDEAL ARITHMETIC ON SIMULATED CURVES, not a trim design.

With v(T) one die's curve, T in kelvin, T0 = 300.15 K (27 C), v0 = v(T0) and Vt the trim
target (bench.json `trim_target_v`), each correction is fitted on v0 alone:

    untrimmed        e(T) = v(T) - Vt
    offset           e(T) = v(T) + (Vt - v0) - Vt
    PTAT gain        e(T) = v(T) + (Vt - v0) * T / T0 - Vt
    output gain      e(T) = v(T) * Vt / v0 - Vt

`worst` is max |e(T)| over the 1 C sweep, per die. `three_sigma_bound` is
|mean| + 3 sigma for a signed residual and mean + 3 sigma for `worst`.

Yield: a die is inside only if the signed minimum AND maximum of its corrected curve over
the whole sweep lie within the closed window of ../closed-loop-vref-mc/yield-limits.json
(an evidence-reporting window, not a spec limit). Membership is exact on the 166 sweep
points: the untrimmed and offset extrema follow from vref_min_v / vref_max_v and v0, the
output-gain extrema likewise (v > 0, Vt > 0), and the PTAT-gain extrema are measured in
the deck (ptat_min_v / ptat_max_v). Intervals are 95 % Wilson score intervals on the
usable dice. `yield_counting_excluded_as_outside` is the conservative figure.

Each supply is calibrated on its own 27 C value. Nothing here evaluates one physical trim
shared across supplies, and the three supply evaluations of one seed are not independent
dice, so no figure is pooled over supplies.
"""
import argparse
import hashlib
import json
import math
import os
import sys
from itertools import product
from statistics import median

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
WINDOW_FILE = os.path.join(HERE, "..", "closed-loop-vref-mc", "yield-limits.json")
CASES = ("untrimmed", "offset", "ptat_gain", "output_gain")
HOLD_TOLERANCE_V = 1e-5
KEYS = ("vref_m40_v", "vref_27_v", "vref_125_v", "vref_min_v", "vref_max_v",
        "offset_worst_v", "ptat_worst_v", "ptat_min_v", "ptat_max_v")
T0 = 300.15


def load(path):
    with open(path) as f:
        return json.load(f)


def identity(path):
    full = os.path.abspath(path)
    with open(full, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    rel = os.path.relpath(full, ROOT)
    return {"path": os.path.basename(full) if rel.startswith("..") else rel, "sha256": digest}


def why_excluded(c, keys):
    """One line naming why a unit is not usable: its status, its diagnostics and every
    required measurement that is missing or did not pass."""
    m = {x["name"]: x for x in c.get("measurements") or []}
    bad = ["%s=%s" % (k, m[k].get("status") if k in m else "missing")
           for k in keys if k not in m or m[k].get("status") != "pass"]
    codes = sorted({d.get("code") for d in c.get("diagnostics") or []
                    if d.get("severity") != "info" and d.get("code")})
    return "status=%s; diagnostics=%s; measurements=%s" % (
        c.get("status"), ",".join(codes) or "none", ",".join(bad) or "all pass")


def validate(env, request, keys):
    """(rows, accounting): one row per usable requested unit, and requested / completed /
    usable / excluded per supply. The expected (supply, sample, temperature) identities
    come from the request; a missing or duplicated one is an exclusion, and a unit the
    request does not ask for is an error."""
    supplies = request["corners"]["supply_v"]["Vvdd"]
    expected = [(v, k, t) for v in supplies for k in range(request["monte_carlo"]["n"])
                for t in request["corners"]["temperature_c"]]
    units = {i: [] for i in expected}
    for c in env["corners"]:
        i = (c["supply_v"]["Vvdd"], c["monte_carlo"]["sample_index"], c["temperature_c"])
        if i not in units:
            sys.exit("unit %s is not in the request" % c["corner_id"])
        units[i].append(c)
    # A sweep is whole only with the point count the request pins.
    points = {m["name"]: m["limits"]["min"] for m in request["measurements"]
              if m["name"] == "temp_points"}
    required = tuple(points) + keys
    rows = []
    out = {"%.2f" % v: {"requested": 0, "completed": 0, "usable": 0, "excluded": []}
           for v in supplies}
    for i in expected:
        supply, sample, temp = i
        acct = out["%.2f" % supply]
        acct["requested"] += 1
        reason = None
        if len(units[i]) != 1:
            reason = ("duplicate: %d units in the envelope" % len(units[i]) if units[i]
                      else "no unit in the envelope")
        else:
            c = units[i][0]
            m = {x["name"]: x for x in c.get("measurements") or []}
            acct["completed"] += c.get("status") != "error"
            if (c.get("status") != "pass"
                    or any(k not in m or m[k].get("status") != "pass" for k in required)):
                reason = why_excluded(c, required)
            else:
                wrong = ["%s=%s, expected %s" % (k, m[k].get("value"), n)
                         for k, n in points.items() if m[k].get("value") != n]
                reason = "; ".join(wrong) or None
        if reason:
            acct["excluded"].append({"sample": sample, "temp": temp, "reason": reason})
            continue
        acct["usable"] += 1
        rows.append({"supply": supply, "temp": temp, "sample": sample,
                     "seed": c["monte_carlo"]["seed"], **{k: m[k]["value"] for k in keys}})
    return rows, out


def mean_sd(xs):
    n = len(xs)
    if n < 2:
        return (xs[0] if n else None), None
    # Constant replicates have exactly zero sample SD, even after rounding.
    if min(xs) == max(xs):
        return xs[0], 0.0
    m = math.fsum(xs) / n
    return m, math.sqrt(math.fsum((x - m) ** 2 for x in xs) / (n - 1))


def stats(xs, signed=True):
    m, s = mean_sd(xs)
    bound = None if s is None else (abs(m) if signed else m) + 3 * s
    tail = sorted(abs(x) for x in xs)[math.ceil(0.9973 * len(xs)) - 1] if xs else None
    return {"n": len(xs), "mean_v": m, "sigma_v": s,
            "min_v": min(xs, default=None), "max_v": max(xs, default=None),
            "three_sigma_v": 3 * s if s is not None else None,
            "three_sigma_bound_v": bound, "p99_73_abs_v": tail}


def pearson(a, b):
    (ma, sa), (mb, sb) = mean_sd(a), mean_sd(b)
    if not sa or not sb:
        return None
    return math.fsum((x - ma) * (y - mb) for x, y in zip(a, b)) / ((len(a) - 1) * sa * sb)


def wilson(k, n, z=1.959963984540054):
    p = k / n
    mid = p + z * z / (2 * n)
    half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    # k = 0 and k = n give an exact 0 / 1 bound; do not print rounding dust past it.
    return [max(0.0, (mid - half) / (1 + z * z / n)), min(1.0, (mid + half) / (1 + z * z / n))]


def corrected(r, case, vt):
    """One die's corrected curve: (minimum, maximum) over the sweep and {end: value}."""
    v0 = r["vref_27_v"]
    ends = (("m40C", r["vref_m40_v"], 233.15), ("27C", v0, T0), ("125C", r["vref_125_v"], 398.15))
    if case == "ptat_gain":
        at = {e: v + (vt - v0) * k / T0 for e, v, k in ends}
        return (r["ptat_min_v"], r["ptat_max_v"]), at
    f = {"untrimmed": lambda v: v, "offset": lambda v: v + (vt - v0),
         "output_gain": lambda v: v * vt / v0}[case]
    return (f(r["vref_min_v"]), f(r["vref_max_v"])), {e: f(v) for e, v, _ in ends}


def yields(rows, vt, window, requested):
    lo, hi = window
    out = {}
    for case in CASES:
        curves = [corrected(r, case, vt) for r in rows]
        inside = sum(lo <= a and b <= hi for (a, b), _ in curves)
        # Where the largest |e(T)| sits. An interior worst is one neither endpoint reaches.
        where = {"m40C": 0, "125C": 0, "interior": 0}
        for (a, b), at in curves:
            worst = max(abs(a - vt), abs(b - vt))
            end = max(("m40C", "125C"), key=lambda e: abs(at[e] - vt))
            where[end if abs(at[end] - vt) >= worst - 1e-9 else "interior"] += 1
        out[case] = {
            "inside": inside, "usable": len(rows), "excluded": requested - len(rows),
            "yield": inside / len(rows) if rows else None,
            "wilson_95": wilson(inside, len(rows)) if rows else None,
            "yield_counting_excluded_as_outside": inside / requested,
            "below_window": sum(a < lo for (a, _), _ in curves),
            "above_window": sum(b > hi for (_, b), _ in curves),
            "outside_at": {e: sum(not lo <= at[e] <= hi for _, at in curves)
                           for e in ("m40C", "27C", "125C")},
            "worst_residual_at": where,
            "lowest_v": min((a for (a, _), _ in curves), default=None),
            "highest_v": max((b for (_, b), _ in curves), default=None),
        }
    return out


def residuals(rows, vt):
    out = {}
    d = [vt - r["vref_27_v"] for r in rows]
    for end, key, kelvin in (("m40C", "vref_m40_v", 233.15), ("125C", "vref_125_v", 398.15),
                             ("27C", "vref_27_v", T0)):
        v = [r[key] for r in rows]
        out[end] = {
            "untrimmed": stats([x - vt for x in v]),
            "offset": stats([x + c - vt for x, c in zip(v, d)]),
            "ptat_gain": stats([x + c * kelvin / T0 - vt for x, c in zip(v, d)]),
            "output_gain": stats([x * vt / r["vref_27_v"] - vt for x, r in zip(v, rows)]),
        }
    out["worst_over_sweep"] = {
        "untrimmed": stats([max(abs(r["vref_max_v"] - vt), abs(r["vref_min_v"] - vt))
                            for r in rows], False),
        "offset": stats([r["offset_worst_v"] for r in rows], False),
        "ptat_gain": stats([r["ptat_worst_v"] for r in rows], False),
        "output_gain": stats([r["offset_worst_v"] * vt / r["vref_27_v"] for r in rows], False),
    }
    return out


def zero_control(rows, supplies, vt):
    """Check every requested supply for repeatability of measurements and residuals."""
    groups = {}
    for supply in supplies:
        sub = [r for r in rows if r["supply"] == supply]
        spreads = []
        if len(sub) >= 2:
            spreads = [max(r[k] for r in sub) - min(r[k] for r in sub) for k in KEYS]
            spreads += [q["max_v"] - q["min_v"] for end in residuals(sub, vt).values()
                        for q in end.values()]
        groups["%.2f" % supply] = {"dice": len(sub), "spreads_checked": len(spreads),
                                   "max_spread_v": max(spreads, default=None)}
    maxima = [g["max_spread_v"] for g in groups.values()]
    overall = None if None in maxima else max(maxima, default=None)
    return {"dice": len(rows), "by_supply": groups, "max_spread_v": overall,
            "exact_zero": overall == 0.0}


def hold_control(rows, hold_rows, request):
    """Pair each requested spot solve with its sweep and the next available die."""
    solved = {(r["supply"], r["sample"], r["temp"]): r for r in hold_rows}
    keys = {-40: "vref_m40_v", 27: "vref_27_v", 125: "vref_125_v"}
    requested_samples = range(request["monte_carlo"]["n"])
    same, other, missing = [], [], []
    for supply in request["corners"]["supply_v"]["Vvdd"]:
        sweeps = {r["sample"]: r for r in rows if r["supply"] == supply}
        samples = sorted(sweeps)
        # Wrap to the first usable die. With a singleton there is no distinct peer.
        neighbours = dict(zip(samples, samples[1:] + samples[:1])) if len(samples) >= 2 else {}
        for sample, temp in product(requested_samples, request["corners"]["temperature_c"]):
            spot = solved.get((supply, sample, temp))
            if spot is None or sample not in sweeps:
                missing.append({"supply": supply, "sample": sample, "temp": temp})
                continue
            if sweeps[sample]["seed"] != spot["seed"]:
                sys.exit("holdcheck seed differs from the sweep's for sample %d" % sample)
            key = keys[temp]
            same.append(abs(spot["vref_v"] - sweeps[sample][key]))
            if sample in neighbours:
                other.append(abs(spot["vref_v"] - sweeps[neighbours[sample]][key]))

    max_same = max(same, default=None)
    return {"comparisons": len(same), "missing_pairs": missing, "tolerance_v": HOLD_TOLERANCE_V,
            "max_abs_difference_same_seed_v": max_same, "next_sample_comparisons": len(other),
            "median_abs_difference_next_sample_v": median(other) if other else None,
            "next_sample_differences_above_tolerance": sum(x > HOLD_TOLERANCE_V for x in other),
            "held": not missing and max_same is not None and max_same <= HOLD_TOLERANCE_V}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    input_names = ("line", "zero", "holdcheck", "committed_line")
    for name in input_names:
        parser.add_argument(name)
    parser.add_argument("--limits", default=WINDOW_FILE, help="reporting window used by these campaigns")
    args = parser.parse_args()
    paths = {name: getattr(args, name) for name in input_names}
    line, zero, hold, committed = map(load, paths.values())
    bench = load(os.path.join(HERE, "bench.json"))
    vt = bench["trim_target_v"]
    limits = load(args.limits)["measurements"]["vref_v"]
    window = (limits["min"], limits["max"])
    requests = {c["name"]: load(os.path.join(HERE, c["request"])) for c in bench["campaigns"]}
    rows, line_acct = validate(line, requests["line"], KEYS)
    zrows, zero_acct = validate(zero, requests["zero"], KEYS)
    hrows, hold_acct = validate(hold, requests["holdcheck"], ("vref_v",))
    accounting = {"line": line_acct, "zero": zero_acct, "holdcheck": hold_acct}
    by_supply = {}
    for supply in requests["line"]["corners"]["supply_v"]["Vvdd"]:
        sub = [r for r in rows if r["supply"] == supply]
        e = {k: [r[k] - vt for r in sub] for k in ("vref_m40_v", "vref_27_v", "vref_125_v")}
        n = len(sub)
        m, s = mean_sd([r["vref_27_v"] for r in sub])
        ref = next(c for c in next(x for x in committed["measurements"] if x["name"] == "vref_v")
                   ["monte_carlo"]["by_corner"]
                   if "/%.3fV/27C" % supply in c["corner_id"])
        se_m = se_s = None
        if s is not None and ref["n"] > 1:
            se_m = math.sqrt(s ** 2 / n + ref["stddev"] ** 2 / ref["n"])
            se_s = math.sqrt(s ** 2 / (2 * (n - 1)) + ref["stddev"] ** 2 / (2 * (ref["n"] - 1)))
        res = residuals(sub, vt)
        by_supply["%.2f" % supply] = {
            "dice": n,
            "residuals": res,
            # corrected / untrimmed: below 1 the correction narrows the spread.
            "ratio_to_untrimmed": {
                end: {case: {k: res[end][case][k] / res[end]["untrimmed"][k]
                                if res[end]["untrimmed"][k] else None
                             for k in ("sigma_v", "three_sigma_bound_v")}
                      for case in CASES[1:]}
                for end in ("m40C", "125C", "worst_over_sweep")},
            "yield": yields(sub, vt, window, accounting["line"]["%.2f" % supply]["requested"]),
            "correlation_with_error_at_27C": {
                "m40C": pearson(e["vref_27_v"], e["vref_m40_v"]),
                "125C": pearson(e["vref_27_v"], e["vref_125_v"])},
            "at_27C_vs_committed": {
                "mean_v": m, "sigma_v": s,
                "committed_mean_v": ref["mean"], "committed_sigma_v": ref["stddev"],
                "committed_n": ref["n"],
                "se_of_mean_difference_v": se_m, "se_of_sigma_difference_v": se_s,
                "mean_difference_in_se": (m - ref["mean"]) / se_m if se_m else None,
                "sigma_difference_in_se": (s - ref["stddev"]) / se_s if se_s else None},
        }

    json.dump({
        "label": "SIMULATED; trim figures are ideal arithmetic on simulated curves",
        "trim_target_v": vt,
        "window_v": {"min": window[0], "max": window[1], "source": identity(args.limits),
                     "role": "evidence-reporting window (decision record 0016), not a spec limit"},
        "inputs": {name: identity(path) for name, path in paths.items()},
        "accounting": accounting,
        "zero_control": zero_control(zrows, requests["zero"]["corners"]["supply_v"]["Vvdd"], vt),
        "hold_control": hold_control(rows, hrows, requests["holdcheck"]),
        "by_supply": by_supply,
    }, sys.stdout, indent=2)
    print()


if __name__ == "__main__":
    main()
