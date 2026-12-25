#!/usr/bin/env python3
"""Trim residuals and correlations from the per-die vref(T) envelopes (issue #318).

    python3 -I sim/closed-loop-vref-mc-temp/analyze.py LINE ZERO HOLDCHECK COMMITTED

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
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
HOLD_TOLERANCE_V = 1e-5
KEYS = ("vref_m40_v", "vref_27_v", "vref_125_v", "vref_min_v", "vref_max_v",
        "offset_worst_v", "ptat_worst_v")
T0 = 300.15


def load(path):
    with open(path) as f:
        return json.load(f)


def dice(env, keys):
    """(usable, excluded): a die is usable only if the unit ran and every value passed."""
    good, bad = [], []
    for c in env["corners"]:
        m = {x["name"]: x for x in c.get("measurements") or []}
        if (c.get("status") == "pass"
                and all(k in m and m[k].get("status") == "pass" for k in keys)):
            good.append({"supply": c["supply_v"]["Vvdd"], "temp": c["temperature_c"],
                         "sample": c["monte_carlo"]["sample_index"],
                         "seed": c["monte_carlo"]["seed"],
                         **{k: m[k]["value"] for k in keys}})
        else:
            bad.append(c["corner_id"])
    return good, bad


def mean_sd(xs):
    n = len(xs)
    m = math.fsum(xs) / n
    return m, math.sqrt(math.fsum((x - m) ** 2 for x in xs) / (n - 1))


def stats(xs, signed=True):
    # A population with no variation must report exactly zero, not rounding dust.
    m, s = (xs[0], 0.0) if min(xs) == max(xs) else mean_sd(xs)
    return {"n": len(xs), "mean_v": m, "sigma_v": s, "min_v": min(xs), "max_v": max(xs),
            "three_sigma_v": 3 * s,
            "three_sigma_bound_v": (abs(m) if signed else m) + 3 * s,
            "p99_73_abs_v": sorted(abs(x) for x in xs)[math.ceil(0.9973 * len(xs)) - 1]}


def pearson(a, b):
    (ma, sa), (mb, sb) = mean_sd(a), mean_sd(b)
    return math.fsum((x - ma) * (y - mb) for x, y in zip(a, b)) / ((len(a) - 1) * sa * sb)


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


def main():
    line, zero, hold, committed = (load(p) for p in sys.argv[1:5])
    vt = load(os.path.join(HERE, "bench.json"))["trim_target_v"]
    rows, excluded = dice(line, KEYS)
    zrows, zexcluded = dice(zero, KEYS)
    hrows, hexcluded = dice(hold, ("vref_v",))
    by_supply = {}
    for supply in sorted({r["supply"] for r in rows}):
        sub = [r for r in rows if r["supply"] == supply]
        e = {k: [r[k] - vt for r in sub] for k in ("vref_m40_v", "vref_27_v", "vref_125_v")}
        n = len(sub)
        m, s = mean_sd([r["vref_27_v"] for r in sub])
        ref = next(c for c in next(x for x in committed["measurements"] if x["name"] == "vref_v")
                   ["monte_carlo"]["by_corner"]
                   if "/%.3fV/27C" % supply in c["corner_id"])
        se_m = math.sqrt(s ** 2 / n + ref["stddev"] ** 2 / ref["n"])
        se_s = math.sqrt(s ** 2 / (2 * (n - 1)) + ref["stddev"] ** 2 / (2 * (ref["n"] - 1)))
        by_supply["%.2f" % supply] = {
            "dice": n,
            "residuals": residuals(sub, vt),
            "correlation_with_error_at_27C": {
                "m40C": pearson(e["vref_27_v"], e["vref_m40_v"]),
                "125C": pearson(e["vref_27_v"], e["vref_125_v"])},
            "at_27C_vs_committed": {
                "mean_v": m, "sigma_v": s,
                "committed_mean_v": ref["mean"], "committed_sigma_v": ref["stddev"],
                "committed_n": ref["n"],
                "se_of_mean_difference_v": se_m, "se_of_sigma_difference_v": se_s,
                "mean_difference_in_se": (m - ref["mean"]) / se_m,
                "sigma_difference_in_se": (s - ref["stddev"]) / se_s},
        }

    # Zero control: the spread of every value and every derived residual, per supply.
    zmax, zcount = 0.0, 0
    for supply in sorted({r["supply"] for r in zrows}):
        sub = [r for r in zrows if r["supply"] == supply]
        spreads = [max(r[k] for r in sub) - min(r[k] for r in sub) for k in KEYS]
        spreads += [q["max_v"] - q["min_v"] for end in residuals(sub, vt).values()
                    for q in end.values()]
        zmax, zcount = max([zmax] + spreads), zcount + len(spreads)

    # Method control: sweep value against a separate solve of the same seed and temperature.
    swept = {(r["supply"], r["sample"]): r for r in rows}
    key = {-40: "vref_m40_v", 27: "vref_27_v", 125: "vref_125_v"}
    same, other = [], []
    for h in hrows:
        a = swept[(h["supply"], h["sample"])]
        if a["seed"] != h["seed"]:
            sys.exit("holdcheck seed differs from the sweep's for sample %d" % h["sample"])
        same.append(abs(h["vref_v"] - a[key[h["temp"]]]))
        # The next usable sample, wrapping at the top: the last index, or a neighbour of
        # an excluded die, still has another die to be compared with.
        peers = sorted(n for s, n in swept if s == h["supply"])
        nxt = peers[(peers.index(h["sample"]) + 1) % len(peers)]
        other.append(abs(h["vref_v"] - swept[(h["supply"], nxt)][key[h["temp"]]]))

    json.dump({
        "label": "SIMULATED; trim figures are ideal arithmetic on simulated curves",
        "trim_target_v": vt,
        "inputs": [os.path.basename(p) for p in sys.argv[1:5]],
        "excluded_dice": {"line": excluded, "zero": zexcluded, "holdcheck": hexcluded},
        "zero_control": {"dice": len(zrows), "spreads_checked": zcount, "max_spread_v": zmax,
                         "exact_zero": zmax == 0.0},
        "hold_control": {
            "comparisons": len(same), "tolerance_v": HOLD_TOLERANCE_V,
            "max_abs_difference_same_seed_v": max(same),
            "median_abs_difference_next_sample_v": sorted(other)[len(other) // 2],
            "held": max(same) <= HOLD_TOLERANCE_V},
        "by_supply": by_supply,
    }, sys.stdout, indent=2)
    print()


if __name__ == "__main__":
    main()
