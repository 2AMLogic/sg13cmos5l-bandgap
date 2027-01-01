#!/usr/bin/env python3
"""Finite-step, finite-range PTAT trim applied to the recorded per-die vref(T) curves (#340).

    python3 -I sim/closed-loop-vref-mc-temp-trim/analyze.py CURVES ENVELOPE PRIOR [--limits FILE]
    python3 -I sim/closed-loop-vref-mc-temp-trim/analyze.py --tables ANALYSIS

CURVES is curves/<name>.curves.json.gz (collect.py), ENVELOPE the `klt sim` envelope of the same
run, PRIOR the #332 `line` envelope. Everything is IDEAL ARITHMETIC ON SIMULATED CURVES: no
trim element exists.

Per die and supply, with v(T) the curve, T in kelvin, T0 = 300.15 K, Vt = 1.19696 V, a step s
and a nominal range R (both are correction AT 27 C):

    need  = Vt - v(T0)
    code  = need / s rounded to nearest, ties away from zero
    kmax  = ceil(R / s)                    end codes are -kmax and +kmax: kmax * s >= R
    c     = clamp(code, -kmax, kmax) * s   clipped when |code| > kmax
    v'(T) = v(T) + c * T / T0              one c held over all 166 temperatures

The continuous control has c = clamp(need, -R, R), clipped when |need| > R. `unbounded` never
clips.

The rounding and clipping decisions are taken in decimal from the recorded v(T0), Vt, s and R:
in binary, Vt - v(T0) can fall just short of an exact half step and round the wrong way.
A die is kept when min v' and max v' lie in the closed evidence window of
../closed-loop-vref-mc/yield-limits.json. That window is not a spec limit.
"""
import argparse
import gzip
import hashlib
import importlib.util
import json
import math
import os
import sys
from decimal import ROUND_HALF_UP, Decimal

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
PARENT = os.path.join(HERE, "..", "closed-loop-vref-mc-temp")
T0 = 300.15
TEMPS_C = list(range(-40, 126))
I27 = TEMPS_C.index(27)
STEPS_MV = (None, 0.5, 1, 2, 4, 8, 12, 16)          # None: continuous
RANGES_MV = (48, 64, 96, 112, 125, 150, 175, None)  # None: unbounded

# Python's -I keeps the script's directory off sys.path, so load #332's analysis by path.
_spec = importlib.util.spec_from_file_location("mc_temp_analyze", os.path.join(PARENT, "analyze.py"))
parent = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(parent)


def decimal(x):
    """The decimal a float was recorded or written as (its shortest round-trip form)."""
    return x if isinstance(x, Decimal) else Decimal(repr(x))


def needed(vt, v27):
    """Vt - v(T0) without binary rounding."""
    return decimal(vt) - decimal(v27)


def correction(need, step, rng):
    """(c in volts at 27 C, code or None, clipped) for one die. step and rng are in volts; need
    comes from needed(), or is a float standing for the decimal it prints as."""
    need = decimal(need)
    if step is None:
        if rng is None or abs(need) <= decimal(rng):
            return float(need), None, False
        return math.copysign(rng, need), None, True
    code = int((need / decimal(step)).to_integral_value(rounding=ROUND_HALF_UP))
    if rng is None:
        return code * step, code, False
    k = kmax(step, rng)
    held = max(-k, min(k, code))
    return held * step, held, held != code


def kmax(step, rng):
    # The slack keeps an exact multiple (112 / 16) from gaining a code through rounding dust.
    return math.ceil(rng / step - 1e-9)


def evaluate(dice, vt, window, step, rng):
    """One case over one supply's dice: [{sample, vref_v: [166]}]."""
    lo, hi = window
    out = {"dice": len(dice), "clipped": 0, "below_window": 0, "above_window": 0, "kept": 0,
           "lowest": None, "highest": None, "worst": None, "max_abs_code": None}
    for d in dice:
        c, code, clipped = correction(needed(vt, d["vref_v"][I27]), step, rng)
        curve = [v + c * (t + 273.15) / T0 for v, t in zip(d["vref_v"], TEMPS_C)]
        a, b = min(curve), max(curve)
        out["clipped"] += clipped
        out["below_window"] += a < lo
        out["above_window"] += b > hi
        out["kept"] += lo <= a and b <= hi
        if code is not None:
            out["max_abs_code"] = max(out["max_abs_code"] or 0, abs(code))
        for key, v, better in (("lowest", a, lambda x, y: x < y), ("highest", b, lambda x, y: x > y),
                               ("worst", max((a, b), key=lambda x: abs(x - vt)),
                                lambda x, y: abs(x - vt) > abs(y - vt))):
            if out[key] is None or better(v, out[key]["v"]):
                out[key] = {"v": v, "error_v": v - vt, "sample": d["sample"],
                            "temp_c": TEMPS_C[curve.index(v)]}
    return out


def usable_dice(curves, envelope, request):
    """Dice per supply that passed #332's accounting AND have a whole curve which agrees with
    the measurements the same unit reported."""
    rows, acct = parent.validate(envelope, request, parent.KEYS)
    by_id = {}
    for u in curves["units"]:
        by_id.setdefault((u["supply"], u["sample"]), []).append(u)
    dice = {s: [] for s in acct}
    for r in rows:
        key = "%.2f" % r["supply"]
        found = by_id.get((r["supply"], r["sample"]), [])
        reason = None
        if len(found) != 1:
            reason = "%d curves for this unit" % len(found)
        else:
            v = found[0]["vref_v"]
            if len(v) != len(TEMPS_C) or not all(math.isfinite(x) for x in v):
                reason = "curve is not 166 finite points"
            elif found[0]["seed"] != r["seed"]:
                reason = "curve seed differs from the unit's"
            else:
                pairs = ((v[0], "vref_m40_v"), (v[I27], "vref_27_v"), (v[-1], "vref_125_v"),
                         (min(v), "vref_min_v"), (max(v), "vref_max_v"))
                bad = [k for x, k in pairs if abs(x - r[k]) > 1e-9]
                reason = "curve disagrees with %s" % ",".join(bad) if bad else None
        if reason:
            acct[key]["usable"] -= 1
            acct[key]["excluded"].append({"sample": r["sample"], "temp": r["temp"], "reason": reason})
            continue
        dice[key].append(found[0])
    return dice, rows, acct


def against_prior(dice, rows, prior, request, vt, window):
    """The continuous unbounded control against #332: its envelope unit by unit."""
    old, acct = parent.validate(prior, request, parent.KEYS)
    old = {(r["supply"], r["sample"]): r for r in old}
    new = {(r["supply"], r["sample"]): r for r in rows}
    measured, control, seeds, compared = 0.0, 0.0, 0, 0
    for supply_dice in dice.values():
        for d in supply_dice:
            i = (d["supply"], d["sample"])
            if i not in old:
                continue
            compared += 1
            seeds += d["seed"] != old[i]["seed"]
            measured = max(measured, max(abs(new[i][k] - old[i][k]) for k in parent.KEYS))
            c = vt - d["vref_v"][I27]
            curve = [v + c * (t + 273.15) / T0 for v, t in zip(d["vref_v"], TEMPS_C)]
            control = max(control, abs(min(curve) - old[i]["ptat_min_v"]),
                          abs(max(curve) - old[i]["ptat_max_v"]))
    return {"units_compared": compared, "seed_mismatches": seeds,
            "max_abs_measurement_difference_v": measured if compared else None,
            "max_abs_continuous_extremum_difference_v": control if compared else None,
            "prior_kept": {s: parent.yields([r for r in old.values() if "%.2f" % r["supply"] == s],
                                            vt, window, acct[s]["requested"])["ptat_gain"]["inside"]
                           for s in acct}}


def analyze(curves, envelope, prior, limits_file=parent.WINDOW_FILE):
    bench = parent.load(os.path.join(HERE, "bench.json"))
    request = parent.load(os.path.join(HERE, "request-mc-line.json"))
    prior_request = parent.load(os.path.join(PARENT, "request-mc-line.json"))
    vt = bench["trim_target_v"]
    limits = parent.load(limits_file)["measurements"]["vref_v"]
    window = (limits["min"], limits["max"])
    dice, rows, acct = usable_dice(curves, envelope, request)
    volts = lambda x: None if x is None else x / 1000
    by_supply = {}
    for supply, ds in dice.items():
        needs = {d["sample"]: vt - d["vref_v"][I27] for d in ds}
        top = max(needs, key=lambda sample: abs(needs[sample]), default=None)
        by_supply[supply] = {
            "need": None if top is None else {
                "min_v": min(needs.values()),
                "max_v": max(needs.values()),
                "largest_abs_v": abs(needs[top]),
                "largest_sample": top,
                "largest_v": needs[top],
            },
            "cases": [{"step_mv": s, "range_mv": r,
                       "end_code": None if s is None or r is None else kmax(s, r),
                       **evaluate(ds, vt, window, volts(s), volts(r))}
                      for s in STEPS_MV for r in RANGES_MV]}
    return {"label": "SIMULATED; ideal trim arithmetic", "issue": 340, "trim_target_v": vt,
            "window_v": list(window), "accounting": acct,
            "against_332": against_prior(dice, rows, prior, prior_request, vt, window),
            "by_supply": by_supply}


def tables(doc):
    """The README tables, as rows of Markdown."""
    def case(s, step, rng):
        return next(c for c in doc["by_supply"][s]["cases"]
                    if c["step_mv"] == step and c["range_mv"] == rng)

    def name(x):
        return "continuous" if x is None else "%g" % x

    def point(p, *, error=False):
        if p is None:
            return "—"
        value = "%+.3f" % (1e3 * p["error_v"]) if error else "%.6f" % p["v"]
        return "%s (die %d, %d °C)" % (value, p["sample"], p["temp_c"])

    main = ["| supply (V) | step (mV) | range (mV) | end codes | clipped | below | above | kept | lowest V | highest V | worst v − Vt (mV) |",
            "|---|---|---|---|---|---|---|---|---|---|---|"]
    for s in doc["by_supply"]:
        for step in STEPS_MV:
            c = case(s, step, 175)
            main.append("| %s | %s | ±175 | %s | %d | %d | %d | %d / %d | %s | %s | %s |" % (
                s, name(step), "—" if step is None else "±%d" % c["end_code"], c["clipped"],
                c["below_window"], c["above_window"], c["kept"], c["dice"], point(c["lowest"]),
                point(c["highest"]), point(c["worst"], error=True)))
    rng = ["| supply (V) | range (mV) | end codes at 8 mV | clipped, 8 mV | kept, 8 mV | worst \\|v − Vt\\| (mV), 8 mV | clipped, continuous | kept, continuous |",
           "|---|---|---|---|---|---|---|---|"]
    for s in doc["by_supply"]:
        for r in RANGES_MV:
            c, k = case(s, 8, r), case(s, None, r)
            w = c["worst"]
            rng.append("| %s | %s | %s | %d | %d / %d | %s | %d | %d / %d |" % (
                s, "unbounded" if r is None else "±%d" % r,
                "—" if r is None else "±%d (±%d mV)" % (c["end_code"], 8 * c["end_code"]),
                c["clipped"], c["kept"], c["dice"], "—" if w is None else "%.3f" % (1e3 * abs(w["error_v"])),
                k["clipped"], k["kept"], k["dice"]))
    need = ["| supply (V) | need, min … max (mV) | largest \\|need\\| (mV) | die | signed 8 mV code |",
            "|---|---|---|---|---|"]
    for s, d in doc["by_supply"].items():
        n = d["need"]
        if n is None:
            need.append("| %s | — | — | — | — |" % s)
            continue
        largest = n.get("largest_v")
        if largest is None:
            # Older reports give the magnitude. Infer the sign when the extrema resolve it.
            lo, hi = n["min_v"], n["max_v"]
            if lo == hi or abs(lo) != abs(hi):
                largest = max((lo, hi), key=abs)
        # The die with the largest |need| holds the largest |code|, which evaluate() decided
        # from its recorded voltage; rounding the stored float difference again could differ.
        magnitude = case(s, 8, None)["max_abs_code"]
        code = "—" if largest is None else "%+d" % (-magnitude if largest < 0 else magnitude)
        need.append("| %s | %+.3f … %+.3f | %.3f | %d | %s |" % (
            s, 1e3 * n["min_v"], 1e3 * n["max_v"], 1e3 * n["largest_abs_v"], n["largest_sample"], code))
    return {"step": main, "range": rng, "need": need}


def identity(path):
    with open(path, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    return {"path": os.path.relpath(os.path.abspath(path), ROOT), "sha256": digest}


def main():
    if sys.argv[1:2] == ["--tables"]:
        print("\n\n".join("\n".join(t) for t in tables(parent.load(sys.argv[2])).values()))
        return
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("curves")
    parser.add_argument("envelope")
    parser.add_argument("prior")
    parser.add_argument("--limits", default=parent.WINDOW_FILE, help="reporting window used by these campaigns")
    args = parser.parse_args()
    with gzip.open(args.curves, "rt") as f:
        curves = json.load(f)
    doc = analyze(curves, parent.load(args.envelope), parent.load(args.prior), args.limits)
    doc["inputs"] = {name: identity(path) for name, path in vars(args).items()}
    print(json.dumps(doc, indent=1))


if __name__ == "__main__":
    main()
