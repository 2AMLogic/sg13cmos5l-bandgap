# closed-loop-vref-mc-temp — per-die `vref(T)` under statistical draws (issues #318, #332)

Does one magnitude correction, fitted once per die at 27 °C, remove the sampled spread of
`vref` over −40…125 °C? Everything here is **SIMULATED**, and every correction is **ideal
arithmetic on simulated curves**: the design has no trim network.

## Answer

It depends on the shape of the correction.

- **A PTAT-shaped correction** (a term proportional to T) removes about 98 % of the σ at
  both temperature endpoints. All 300 dice at each supply stay inside the evidence window
  over the whole sweep. The margin is thin at 3.63 V (below).
- **A constant offset or a scaling of the output** removes about 72 % of the σ at −40 °C
  and 76 % at 125 °C. Only 55 to 57 % of the dice stay inside the window.
- **Untrimmed**, 9 to 11 % of the dice stay inside.

The limiting temperature of the PTAT case is 125 °C: every die's largest residual is there.
What remains is mostly the nominal curve's own shape. With nominal sections (`zero`) the
PTAT residual at 125 °C is −5.85 / −6.03 / −6.32 mV at 2.97 / 3.30 / 3.63 V, close to the
population means, and the die-to-die σ around it is about 0.44 mV.

**The PTAT result is not a 3σ pass.** The window reaches 7.51 mV below the trim target.
The PTAT 3σ bound (|mean| + 3σ of the largest residual) is 7.16 / 7.34 / **7.65** mV, so it
misses at 3.63 V. The lowest die there is 1.189507 V, 57 µV above the window's lower edge,
and the mean of `ptat_min_v` is only 2.7 σ above that edge. A larger sample should be
expected to show misses. 300 of 300 bounds the yield below at 98.7 % (95 % Wilson), not at
100 %.

This is evidence, not a spec verdict. `spec/target-spec.md` states no numeric trimmed-line
limit and no target yield, and its trim row says "magnitude only". Which correction a trim
network can realise is a design decision this bench does not take.

## What was run

<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"count","subset":{},"printed":{"value":"900/900"},"status":"pass"} -->
<!-- figure: {"envelope":"envelopes/20261229T005615Z-c82c94c.zero.json","kind":"count","subset":{},"printed":{"value":"60/60"},"status":"pass"} -->
<!-- figure: {"envelope":"envelopes/20261225T132358Z-5426339.holdcheck.json","kind":"count","subset":{},"printed":{"value":"90/90"},"status":"pass"} -->
Units passed: `line` 900/900, `zero` 60/60, `holdcheck` 90/90.

| campaign | requested per supply | completed | usable | excluded | fleet job | artifacts (`envelopes/`, `records/`) |
|---|---|---|---|---|---|---|
| `line` (population) | 300 | 300 | 300 | 0 | `klt-sim-7857a3b41a18` | `20261229T005636Z-c82c94c.line.json` |
| `zero` (nominal sections) | 20 | 20 | 20 | 0 | `klt-sim-d1d48ba3d8ac` | `20261229T005615Z-c82c94c.zero.json` |
| `holdcheck` (separate solves) | 10 × 3 temperatures | all | all | 0 | in its record | `20261225T132358Z-5426339.holdcheck.json` |

Each `line` and `zero` unit is one DC sweep of 166 points (`temp_points`), so one draw
covers the whole curve. The records carry the PDK revision, the source commit of the DUT,
and the deck, template and request hashes. `seed_scope: shared` makes sample k one die at
all three supplies: **the three supply rows are not independent dice**, and nothing is
pooled across them.

Controls:

- **Zero control.** With nominal sections, every measurement and every derived residual has
  a spread of exactly 0 within each supply. `line` has non-zero spread.
- **Method control.** The sweep and `holdcheck` joined on supply and sample index: 90 pairs,
  none missing, identical seeds, largest difference 1.58 µV (tolerance 10 µV). Against the
  next sample instead, all 90 pairs differ by more than the tolerance (median 22.04 mV), so
  the comparison does discriminate.
- **Reused controls.** `holdcheck` and the parameter probe
  (`probe/20261225T143903Z-6a9fc55.params.json`: 12,644 model parameters per seed, none
  changing across temperature, 231 differing between two seeds) are from 2026-12-25. Their
  template, DUT and PDK revision are those of the new runs; the deck hash differs because
  it covers the checkout path and, for `holdcheck`, the work suffix.

## Equations

v(T) is one die's curve, T in kelvin, T0 = 300.15 K, v0 = v(T0) and Vt = 1.19696 V
(`bench.json` `trim_target_v`). e(T) is fitted on v0 alone:

| correction | e(T) |
|---|---|
| untrimmed | v(T) − Vt |
| offset | v(T) + (Vt − v0) − Vt |
| PTAT gain | v(T) + (Vt − v0)·T/T0 − Vt |
| output gain | v(T)·Vt/v0 − Vt |

## Residuals per die

Each cell is **mean / σ / 3σ bound** in mV, over 300 dice. The 3σ bound is |mean| + 3σ
(mean + 3σ for max |e|). "Largest die" is the maximum of max |e(T)|; with 300 dice it is
also the empirical 99.73 % point. Every correction is exact at 27 °C.

| supply (V) | correction | −40 °C | 125 °C | max \|e(T)\| over the sweep | largest die |
|---|---|---|---|---|---|
| 2.97 | untrimmed | 2.00 / 16.03 / 50.08 | -3.40 / 27.08 / 84.63 | 22.00 / 16.42 / 71.27 | 136.21 |
| 2.97 | offset | 0.14 / 4.50 / 13.66 | -5.25 / 6.57 / 24.95 | 7.47 / 4.38 / 20.61 | 28.57 |
| 2.97 | PTAT gain | 0.56 / 0.27 / 1.36 | -5.85 / 0.43 / 7.16 | 5.85 / 0.43 / 7.16 | 6.96 |
| 2.97 | output gain | 0.22 / 4.48 / 13.65 | -5.35 / 6.61 / 25.19 | 7.51 / 4.49 / 20.97 | 26.21 |
| 3.30 | untrimmed | 2.42 / 16.05 / 50.57 | -3.00 / 27.11 / 84.32 | 22.05 / 16.36 / 71.14 | 136.77 |
| 3.30 | offset | 0.13 / 4.51 / 13.65 | -5.28 / 6.57 / 24.99 | 7.50 / 4.38 / 20.65 | 28.56 |
| 3.30 | PTAT gain | 0.64 / 0.27 / 1.45 | -6.03 / 0.44 / 7.34 | 6.03 / 0.44 / 7.34 | 7.14 |
| 3.30 | output gain | 0.21 / 4.48 / 13.64 | -5.39 / 6.61 / 25.23 | 7.54 / 4.49 / 21.01 | 26.19 |
| 3.63 | untrimmed | 2.74 / 16.06 / 50.94 | -2.95 / 27.11 / 84.29 | 22.13 / 16.31 / 71.04 | 136.86 |
| 3.63 | offset | 0.20 / 4.50 / 13.71 | -5.50 / 6.56 / 25.18 | 7.63 / 4.42 / 20.88 | 28.31 |
| 3.63 | PTAT gain | 0.77 / 0.27 / 1.58 | -6.33 / 0.44 / 7.65 | 6.33 / 0.44 / 7.65 | 7.45 |
| 3.63 | output gain | 0.28 / 4.48 / 13.70 | -5.60 / 6.61 / 25.42 | 7.67 / 4.53 / 21.25 | 25.95 |

Corrected divided by untrimmed (below 1 is narrower):

| supply (V) | correction | σ at −40 °C | σ at 125 °C | σ of max \|e\| | 3σ bound of max \|e\| |
|---|---|---|---|---|---|
| 2.97 | offset | 0.281 | 0.242 | 0.267 | 0.289 |
| 2.97 | PTAT gain | 0.017 | 0.016 | 0.026 | 0.100 |
| 2.97 | output gain | 0.279 | 0.244 | 0.273 | 0.294 |
| 3.30 | offset | 0.281 | 0.242 | 0.268 | 0.290 |
| 3.30 | PTAT gain | 0.017 | 0.016 | 0.027 | 0.103 |
| 3.30 | output gain | 0.279 | 0.244 | 0.274 | 0.295 |
| 3.63 | offset | 0.280 | 0.242 | 0.271 | 0.294 |
| 3.63 | PTAT gain | 0.017 | 0.016 | 0.027 | 0.108 |
| 3.63 | output gain | 0.279 | 0.244 | 0.278 | 0.299 |

## Yield against the evidence window

The December 29 analysis used the [1.18945–1.19998 V window](../closed-loop-vref-mc/yield/0a7e9d477a57-limits.json)
from the December 10 deterministic 45-point Vref grid (decision record 0016 §3). It is **not a spec limit**. A die counts as inside only if its signed minimum and
maximum over all 166 points lie within both ends. Membership is exact on those points: the
PTAT extrema are measured in the deck (`ptat_min_v`, `ptat_max_v`), and the others follow
from `vref_min_v`, `vref_max_v` and `vref_27_v`. No unit was excluded, so the conservative
figure (excluded counted as outside) equals the yield.

| supply (V) | correction | inside / usable | yield (95 % Wilson) | excluded | below / above | outside at −40 / 27 / 125 °C | lowest … highest (V) |
|---|---|---|---|---|---|---|---|
| 2.97 | untrimmed | 32 / 300 | 10.7 % (7.7–14.7) | 0 | 121 / 147 | 228 / 239 / 238 | 1.12295 … 1.33317 |
| 2.97 | offset | 166 / 300 | 55.3 % (49.7–60.9) | 0 | 112 / 116 | 94 / 0 / 134 | 1.17390 … 1.22553 |
| 2.97 | PTAT gain | 300 / 300 | 100.0 % (98.7–100.0) | 0 | 0 / 0 | 0 / 0 / 0 | 1.19000 … 1.19824 |
| 2.97 | output gain | 166 / 300 | 55.3 % (49.7–60.9) | 0 | 111 / 116 | 93 / 0 / 134 | 1.17438 … 1.22317 |
| 3.30 | untrimmed | 29 / 300 | 9.7 % (6.8–13.5) | 0 | 118 / 153 | 235 / 244 / 235 | 1.12328 … 1.33373 |
| 3.30 | offset | 166 / 300 | 55.3 % (49.7–60.9) | 0 | 112 / 116 | 94 / 0 / 134 | 1.17387 … 1.22552 |
| 3.30 | PTAT gain | 300 / 300 | 100.0 % (98.7–100.0) | 0 | 0 / 0 | 0 / 0 / 0 | 1.18982 … 1.19832 |
| 3.30 | output gain | 167 / 300 | 55.7 % (50.0–61.2) | 0 | 111 / 115 | 93 / 0 / 133 | 1.17434 … 1.22315 |
| 3.63 | untrimmed | 27 / 300 | 9.0 % (6.3–12.8) | 0 | 116 / 157 | 238 / 246 / 233 | 1.12331 … 1.33382 |
| 3.63 | offset | 168 / 300 | 56.0 % (50.3–61.5) | 0 | 112 / 114 | 94 / 0 / 132 | 1.17395 … 1.22527 |
| 3.63 | PTAT gain | 300 / 300 | 100.0 % (98.7–100.0) | 0 | 0 / 0 | 0 / 0 / 0 | 1.18951 … 1.19844 |
| 3.63 | output gain | 170 / 300 | 56.7 % (51.0–62.2) | 0 | 110 / 112 | 92 / 0 / 130 | 1.17414 … 1.22291 |

Raw extremes of the PTAT and offset cases, from the `line` envelope:

<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_min_v","extremum":"min","subset":{"supply_v":2.97},"anchor":"| 2.97 | ","printed":{"value":"1.190004","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_max_v","extremum":"max","subset":{"supply_v":2.97},"anchor":"| 2.97 | ","printed":{"value":"1.198238","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_worst_v","extremum":"max","subset":{"supply_v":2.97},"anchor":"| 2.97 | ","printed":{"value":"6.956","unit":"mV"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"offset_worst_v","extremum":"max","subset":{"supply_v":2.97},"anchor":"| 2.97 | ","printed":{"value":"28.570","unit":"mV"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_min_v","extremum":"min","subset":{"supply_v":3.3},"anchor":"| 3.30 | ","printed":{"value":"1.189819","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_max_v","extremum":"max","subset":{"supply_v":3.3},"anchor":"| 3.30 | ","printed":{"value":"1.198320","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_worst_v","extremum":"max","subset":{"supply_v":3.3},"anchor":"| 3.30 | ","printed":{"value":"7.141","unit":"mV"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"offset_worst_v","extremum":"max","subset":{"supply_v":3.3},"anchor":"| 3.30 | ","printed":{"value":"28.557","unit":"mV"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_min_v","extremum":"min","subset":{"supply_v":3.63},"anchor":"| 3.63 | ","printed":{"value":"1.189506","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_max_v","extremum":"max","subset":{"supply_v":3.63},"anchor":"| 3.63 | ","printed":{"value":"1.198442","unit":"V"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"ptat_worst_v","extremum":"max","subset":{"supply_v":3.63},"anchor":"| 3.63 | ","printed":{"value":"7.454","unit":"mV"}} -->
<!-- figure: {"envelope":"envelopes/20261229T005636Z-c82c94c.line.json","kind":"extremum","measurement":"offset_worst_v","extremum":"max","subset":{"supply_v":3.63},"anchor":"| 3.63 | ","printed":{"value":"28.309","unit":"mV"}} -->
| supply (V) | lowest `ptat_min_v` | highest `ptat_max_v` | largest `ptat_worst_v` | largest `offset_worst_v` |
|---|---|---|---|---|
| 2.97 | 1.190004 V | 1.198238 V | 6.956 mV | 28.570 mV |
| 3.30 | 1.189819 V | 1.198320 V | 7.141 mV | 28.557 mV |
| 3.63 | 1.189506 V | 1.198442 V | 7.454 mV | 28.309 mV |

Each supply is calibrated on its own 27 °C value. This says nothing about **one** physical
trim setting held across supplies, which would need calibration at 3.30 V and evaluation at
the other two.

## Against the previous campaign at 27 °C

"Before" is `../closed-loop-vref-mc/envelopes/20261210T171731Z-6733e7a.line.json`, the same
sections, supplies and N on the same resistor cards (decision record 0027).

| supply (V) | dice now / before | mean now / before (V) | difference (mV) ± SE | σ now / before (mV) | difference (mV) ± SE | r(27, −40) | r(27, 125) |
|---|---|---|---|---|---|---|---|
| 2.97 | 300 / 300 | 1.19881 / 1.19530 | 3.51 ± 1.66 | 20.52 / 20.24 | 0.28 ± 1.18 | 0.99987 | 0.99989 |
| 3.30 | 300 / 300 | 1.19925 / 1.19802 | 1.22 ± 1.65 | 20.55 / 19.80 | 0.75 ± 1.17 | 0.99987 | 0.99989 |
| 3.63 | 300 / 300 | 1.19950 / 1.19710 | 2.40 ± 1.72 | 20.56 / 21.49 | -0.93 ± 1.22 | 0.99987 | 0.99989 |

No mean or σ differs by 3 standard errors. The largest is the mean at 2.97 V (2.1 SE). The
standard errors assume independent samples and a normal population. The earlier campaign
drew separately at every supply and temperature, so its means scatter between supplies by
sampling; here the same dice give all three, and the means move by 0.7 mV with supply, as
the nominal die does. The population is skewed (skew about +0.38): one die, sample 138,
reads 1.3046 V at 27 °C (2.97 V) and 1.3332 V at 125 °C. It is one draw seen at all three
supplies, the PTAT correction brings it inside the window, and it is kept. It sets the "largest die" of the untrimmed rows.

## Limits

- **Bipolar per-instance mismatch is not sampled** (`pnpMPA` has no model of it), and
  **neither is MOS pair mismatch** (decision record 0016). Both would add error that a
  one-point fit may not remove. Per-instance resistor mismatch **is** sampled (`res_stat`).
- The statistical draws are around the **typ** sections only. They are not combined with
  the skew corners.
- **No trim network exists.** Range, resolution, quantisation and the trim element's own
  temperature behaviour are all absent.
- The spec's numeric trimmed-line figure and the Trim row remain to be ratified.

## Reproduce

```bash
source sim/env.sh
export CM5_MC_BENCH=closed-loop-vref-mc-temp
sim/mc-run.sh zero
sim/mc-run.sh line
sim/mc-run.sh holdcheck
# Set these paths to the four envelopes for the same circuit revision.
python3 -I sim/closed-loop-vref-mc-temp/analyze.py "$line" "$zero" "$holdcheck" "$mc_line"
```

To replay the December 29 analysis, use the December 10 line envelope and pass
`--limits sim/closed-loop-vref-mc/yield/0a7e9d477a57-limits.json`.

The committed output is `analysis/20261229T005636Z-c82c94c.trim.json`, with the path and
sha256 of each input. `report.py` prints the tables above from it, and
`sim/tests/test-mc-temp-bench.sh` recomputes both from the envelopes.

For partial runs, the analysis reports counts at every requested supply. An undefined
statistic appears as `null` in JSON and as a dash in the tables. The zero control needs
at least two usable dice at each supply to establish a spread. The hold control lists
every missing same-seed pair, and a next-sample comparison requires a second usable die.

## Deck fixture

This bench and `../closed-loop-vref-mc-temp-trim` run
`../closed-loop-vref-mc/vref-mc.cir.tmpl` (decision record 0017). The temperature sweep and
the measurements are in the campaign requests.

Records written before issue #342 name `sim/closed-loop-vref-mc-temp/vref-mc.cir.tmpl`, a
copy that differed only in its comments and has been removed. Read the bytes behind a
record's `template_sha256` from its own `repo_git_sha` and `testbench`:

```bash
git show <repo_git_sha>:<testbench>
```

Later records name the shared path and carry its hash. The rendered deck is unchanged.

## Failed records of 2026-12-25

The `failed` records under `records/` are attempts that never ran (fleet capacity or a
launch timeout); they are kept as history. All ran one deck. The `-zero`, `-line` and
`-holdcheck` records of that day were written with `CM5_MC_WORK_SUFFIX` set, when
`deck_sha256` still covered the scratch directory's name. Replacing
`closed-loop-vref-mc-temp<suffix>` with `closed-loop-vref-mc-temp` in the rendered deck
gives `9cab79e2…`, the hash of the unsuffixed records and of the hold probe:

| `deck_sha256` | suffix | records |
|---|---|---|
| `9cab79e2…` | none | `6a6828e.zero`, `6a6828e.holdcheck`, probe |
| `144902bb…` | `-zero` | every later `zero` of 2026-12-25 |
| `87720529…` | `-line` | every `line` of 2026-12-25 |
| `a92699ac…` | `-holdcheck` | `5426339.holdcheck` |
