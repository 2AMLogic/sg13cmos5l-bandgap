#!/usr/bin/env python3
"""Markdown tables of README.md, generated from an analyze.py document.

    python3 -I sim/closed-loop-vref-mc-temp/report.py analysis/<name>.trim.json

sim/tests/test-mc-temp-bench.sh requires every row printed here to appear in README.md.
"""
import json
import sys

NAMES = {"untrimmed": "untrimmed", "offset": "offset", "ptat_gain": "PTAT gain",
         "output_gain": "output gain"}


def number(value, digits, scale=1):
    return "—" if value is None else f"{value * scale:.{digits}f}"


def mv(value):
    return number(value, 2, 1e3)


def difference_mv(value, prior):
    return mv(value - prior) if value is not None and prior is not None else "—"


def tables(doc):
    spread = ["| supply (V) | correction | −40 °C | 125 °C | max \\|e(T)\\| over the sweep | "
              "largest die |", "|---|---|---|---|---|---|"]
    ratio = ["| supply (V) | correction | σ at −40 °C | σ at 125 °C | σ of max \\|e\\| | "
             "3σ bound of max \\|e\\| |", "|---|---|---|---|---|---|"]
    fit = ["| supply (V) | correction | inside / usable | yield (95 % Wilson) | excluded | "
           "below / above | outside at −40 / 27 / 125 °C | lowest … highest (V) |",
           "|---|---|---|---|---|---|---|---|"]
    prior = ["| supply (V) | dice now / before | mean now / before (V) | difference (mV) ± SE | "
             "σ now / before (mV) | difference (mV) ± SE | r(27, −40) | r(27, 125) |",
             "|---|---|---|---|---|---|---|---|"]
    for supply, s in doc["by_supply"].items():
        res = s["residuals"]
        for case, label in NAMES.items():
            cells = [" / ".join(mv(res[e][case][k])
                                for k in ("mean_v", "sigma_v", "three_sigma_bound_v"))
                     for e in ("m40C", "125C", "worst_over_sweep")]
            spread.append("| %s | %s | %s | %s |" % (supply, label, " | ".join(cells),
                                                    mv(res["worst_over_sweep"][case]["max_v"])))
            if case != "untrimmed":
                r = s["ratio_to_untrimmed"]
                cells = [number(r[e][case]["sigma_v"], 3)
                         for e in ("m40C", "125C", "worst_over_sweep")]
                cells.append(number(r["worst_over_sweep"][case]["three_sigma_bound_v"], 3))
                ratio.append("| %s | %s | %s |" % (supply, label, " | ".join(cells)))
            y = s["yield"][case]
            estimate = "—"
            if y["wilson_95"] is not None:
                lo, hi = y["wilson_95"]
                estimate = "%.1f %% (%.1f–%.1f)" % (100 * y["yield"], 100 * lo, 100 * hi)
            fit.append("| %s | %s | %d / %d | %s | %d | %d / %d | %s | %s … %s |" % (
                supply, label, y["inside"], y["usable"], estimate, y["excluded"],
                y["below_window"], y["above_window"],
                " / ".join(str(y["outside_at"][e]) for e in ("m40C", "27C", "125C")),
                number(y["lowest_v"], 5), number(y["highest_v"], 5)))
        p, c = s["at_27C_vs_committed"], s["correlation_with_error_at_27C"]
        prior.append("| %s | %d / %d | %s / %s | %s ± %s | %s / %s | %s ± %s | %s | %s |" % (
            supply, s["dice"], p["committed_n"], number(p["mean_v"], 5),
            number(p["committed_mean_v"], 5), difference_mv(p["mean_v"], p["committed_mean_v"]),
            mv(p["se_of_mean_difference_v"]), mv(p["sigma_v"]), mv(p["committed_sigma_v"]),
            difference_mv(p["sigma_v"], p["committed_sigma_v"]), mv(p["se_of_sigma_difference_v"]),
            number(c["m40C"], 5), number(c["125C"], 5)))
    return {"spread": spread, "ratio": ratio, "yield": fit, "prior": prior}


if __name__ == "__main__":
    with open(sys.argv[1]) as f:
        for name, rows in tables(json.load(f)).items():
            print("\n".join(rows), end="\n\n")
