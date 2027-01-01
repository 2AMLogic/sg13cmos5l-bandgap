# closed-loop-vref-mc-temp-trim — finite-step PTAT trim on the per-die curves (issue #340)

How much of #332's one-point PTAT correction survives finite trim steps and a finite range?
Everything here is **SIMULATED**, and every correction is **ideal arithmetic on simulated
curves**: no trim element exists, and none is chosen here.

## Answer

- **Step matters.** With ±175 mV range, an 8 mV step keeps **150 / 140 / 123 of 300** dice
  inside the evidence window at 2.97 / 3.30 / 3.63 V, against 300 / 300 / 300 for the
  continuous control. No die is clipped, so all of that loss is quantisation.
- **Finer steps recover it, gradually.** Kept dice at 4 mV are 240 / 219 / 202, at 2 mV
  297 / 287 / 265, and at 1 mV 300 / 299 / 290. At 0.5 mV, 3.63 V still loses 2. **No finite
  step tried keeps all 300 at all three supplies.** The continuous control's lowest die is
  only 57 µV inside the window at 3.63 V.
- **Range is not the constraint in this population.** The largest correction any die needs is
  107.6 / 108.2 / 108.6 mV (die 138, a high outlier). ±112 mV and above clip nothing, so
  ±125, ±150 and ±175 mV give identical results. ±96 mV clips that one die.

## What the comparison supports

- **Under this evidence window, an 8 mV step is too coarse for this core.** Nearest-code
  rounding leaves up to ±4 mV at 27 °C. The window reaches only 3.02 mV above the 1.19696 V
  target and 7.51 mV below it, and the nominal curve already sits about 6 mV low at 125 °C
  after a PTAT correction (#332). Both ends are then exceeded: at 3.30 V, 108 dice fall
  below the window and 52 rise above it.
- **It does not say that 8 mV fails the regulator's requirement.** The regulator's draft
  ±2 % output window behind its 1.5× divider is a different, wider criterion on a different
  quantity and a different population. It is not evaluated here, and the regulator study is
  neither confirmed nor contradicted. The worst residual at 8 mV here is 12.1 mV at `vref`.
- **±175 mV covers this population with about 66 mV to spare.** These draws cannot separate
  ±125 from ±175 mV. They also cannot size the allowance for bipolar mismatch, which is
  not modelled. The regulator's population has about twice this σ and is not this one.
- **Not a spec verdict.** The window is not a spec limit, and the trimmed-line figure, the
  Trim row, the network's ownership and the trim element remain open (`ROADMAP.md`).

## What was run

One campaign: #332's `line` request with the whole `v(vref)` curve of each unit kept
(`request-mc-line.json`; the only differences are `keep_artifacts`, `waveforms` and
`waveform_vectors`). It uses the same deck template, statistical sections (`stat`,
`mos_tt_stat`, `res_stat`), seed 20261113, `seed_scope: shared`, sweep (−40…125 °C in 1 °C
steps) and supplies.

| item | value |
|---|---|
| DUT | `design/sg13cmos5l/netlist/bandgap_top.spice` (pinned source in the record) |
| PDK revision | `f7bca32694fe3d58be0cc7d9df4b9f5db7161a14` |
| testbench | `../closed-loop-vref-mc/vref-mc.cir.tmpl` (records before issue #342 name a since-removed copy: [how to read it](../closed-loop-vref-mc-temp/README.md#deck-fixture)) |
| units | 900 requested, completed and usable; 300 dice at each of 2.97, 3.30, 3.63 V; **0 excluded** |
| fleet job | `klt-sim-dac58ed6ec7d` |
| record, envelope | `records/`, `envelopes/` `20261229T080425Z-e8a7ec8.line.json` |
| curves (900 × 166 points) | `curves/20261229T080425Z-e8a7ec8.curves.json.gz` |
| analysis (all 64 step × range cases) | `analysis/20261229T080425Z-e8a7ec8.trim.json` |

Sample k is the same die at every supply, so the three supply rows are not independent
dice and nothing is pooled across them. A zero-spread control and a separate-solve method
control were not rerun; #332's cover the same deck.

**Control against #332** (`20261229T005636Z-c82c94c`): all 900 seeds match, every stored
measurement is identical (largest difference 0 V), and the continuous unbounded correction
computed from the curves reproduces #332's `ptat_min_v` / `ptat_max_v` to within 5e-13 V,
which is floating-point rounding. Kept dice are 300 / 300 / 300 in both. There are no
differences to explain. The comparison counts usable curves with a matching usable
unit in the prior envelope.

## Correction rule

With v(T) one die's curve at one supply, T in kelvin, Vt = 1.19696 V, step s and range R
(both are correction **at 27 °C**):

- need = Vt − v(300.15 K)
- code = need / s, rounded to the nearest integer, ties away from zero. This and the
  clipping test are decided in decimal from the recorded 27 °C voltage, so an exact half step
  is not lost to binary rounding
- end codes are ±⌈R / s⌉, so the grid covers **at least** ±R. A code beyond them saturates
  to the end code and the die counts as clipped.
- v′(T) = v(T) + (code · s) · T / 300.15, with one code held over all 166 temperatures.

At 8 mV, "±175" is codes −22…+22: 45 levels, ±176 mV, 352 mV span. "±125" is ±128 mV and
"±150" is ±152 mV. The continuous control uses need itself, clipped at exactly ±R. Each
supply is calibrated on its own 27 °C value.

Kept means min v′ ≥ 1.18945 V and max v′ ≤ 1.19998 V (closed). "Below" and "above" count
dice, and one die can be both. "Worst" is the largest |v′ − Vt| over all dice and
temperatures. The kept denominator counts usable curves. A supply with no usable
curves still has its request and exclusions in the analysis, and its tables show
unavailable extrema as em dashes.

## Step size, at ±175 mV

| supply (V) | step (mV) | range (mV) | end codes | clipped | below | above | kept | lowest V | highest V | worst v − Vt (mV) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2.97 | continuous | ±175 | — | 0 | 0 | 0 | 300 / 300 | 1.190004 (die 84, 125 °C) | 1.198237 (die 84, -33 °C) | -6.956 (die 84, 125 °C) |
| 2.97 | 0.5 | ±175 | ±350 | 0 | 0 | 0 | 300 / 300 | 1.189974 (die 59, 125 °C) | 1.198347 (die 84, -32 °C) | -6.986 (die 59, 125 °C) |
| 2.97 | 1 | ±175 | ±175 | 0 | 0 | 0 | 300 / 300 | 1.189523 (die 84, 125 °C) | 1.198397 (die 228, -26 °C) | -7.437 (die 84, 125 °C) |
| 2.97 | 2 | ±175 | ±88 | 0 | 3 | 0 | 297 / 300 | 1.189252 (die 83, 125 °C) | 1.198775 (die 197, -26 °C) | -7.708 (die 83, 125 °C) |
| 2.97 | 4 | ±175 | ±44 | 0 | 60 | 0 | 240 / 300 | 1.187560 (die 82, 125 °C) | 1.199526 (die 237, -19 °C) | -9.400 (die 82, 125 °C) |
| 2.97 | 8 | ±175 | ±22 | 0 | 104 | 46 | 150 / 300 | 1.185379 (die 56, 125 °C) | 1.201245 (die 124, -10 °C) | -11.581 (die 56, 125 °C) |
| 2.97 | 12 | ±175 | ±15 | 0 | 114 | 79 | 107 / 300 | 1.182254 (die 82, 125 °C) | 1.203082 (die 272, 4 °C) | -14.706 (die 82, 125 °C) |
| 2.97 | 16 | ±175 | ±11 | 0 | 119 | 97 | 84 / 300 | 1.180025 (die 59, 125 °C) | 1.204992 (die 280, 15 °C) | -16.935 (die 59, 125 °C) |
| 3.30 | continuous | ±175 | — | 0 | 0 | 0 | 300 / 300 | 1.189820 (die 84, 125 °C) | 1.198320 (die 84, -35 °C) | -7.140 (die 84, 125 °C) |
| 3.30 | 0.5 | ±175 | ±350 | 0 | 0 | 0 | 300 / 300 | 1.189786 (die 197, 125 °C) | 1.198393 (die 84, -34 °C) | -7.174 (die 197, 125 °C) |
| 3.30 | 1 | ±175 | ±175 | 0 | 1 | 0 | 299 / 300 | 1.189318 (die 82, 125 °C) | 1.198418 (die 13, -26 °C) | -7.642 (die 82, 125 °C) |
| 3.30 | 2 | ±175 | ±88 | 0 | 13 | 0 | 287 / 300 | 1.188616 (die 84, 125 °C) | 1.198775 (die 184, -26 °C) | -8.344 (die 84, 125 °C) |
| 3.30 | 4 | ±175 | ±44 | 0 | 81 | 0 | 219 / 300 | 1.187527 (die 264, 125 °C) | 1.199617 (die 61, -18 °C) | -9.433 (die 264, 125 °C) |
| 3.30 | 8 | ±175 | ±22 | 0 | 108 | 52 | 140 / 300 | 1.184992 (die 78, 125 °C) | 1.201367 (die 228, -11 °C) | -11.968 (die 78, 125 °C) |
| 3.30 | 12 | ±175 | ±15 | 0 | 121 | 80 | 99 / 300 | 1.182221 (die 264, 125 °C) | 1.202935 (die 113, 6 °C) | -14.739 (die 264, 125 °C) |
| 3.30 | 16 | ±175 | ±11 | 0 | 124 | 103 | 73 / 300 | 1.180316 (die 98, 125 °C) | 1.204971 (die 190, 15 °C) | -16.644 (die 98, 125 °C) |
| 3.63 | continuous | ±175 | — | 0 | 0 | 0 | 300 / 300 | 1.189507 (die 84, 125 °C) | 1.198441 (die 84, -37 °C) | -7.453 (die 84, 125 °C) |
| 3.63 | 0.5 | ±175 | ±350 | 0 | 2 | 0 | 298 / 300 | 1.189320 (die 84, 125 °C) | 1.198371 (die 83, -30 °C) | -7.640 (die 84, 125 °C) |
| 3.63 | 1 | ±175 | ±175 | 0 | 10 | 0 | 290 / 300 | 1.189175 (die 197, 125 °C) | 1.198725 (die 84, -35 °C) | -7.785 (die 197, 125 °C) |
| 3.63 | 2 | ±175 | ±88 | 0 | 35 | 0 | 265 / 300 | 1.188483 (die 59, 125 °C) | 1.198989 (die 82, -32 °C) | -8.477 (die 59, 125 °C) |
| 3.63 | 4 | ±175 | ±44 | 0 | 98 | 0 | 202 / 300 | 1.187555 (die 264, 125 °C) | 1.199703 (die 174, -21 °C) | -9.405 (die 264, 125 °C) |
| 3.63 | 8 | ±175 | ±22 | 0 | 115 | 62 | 123 / 300 | 1.184880 (die 228, 125 °C) | 1.201375 (die 9, -10 °C) | -12.080 (die 228, 125 °C) |
| 3.63 | 12 | ±175 | ±15 | 0 | 127 | 89 | 84 / 300 | 1.182249 (die 264, 125 °C) | 1.203030 (die 108, 1 °C) | -14.711 (die 264, 125 °C) |
| 3.63 | 16 | ±175 | ±11 | 0 | 127 | 107 | 66 / 300 | 1.179231 (die 103, 125 °C) | 1.204970 (die 284, 16 °C) | -17.729 (die 103, 125 °C) |

## Range

| supply (V) | range (mV) | end codes at 8 mV | clipped, 8 mV | kept, 8 mV | worst \|v − Vt\| (mV), 8 mV | clipped, continuous | kept, continuous |
|---|---|---|---|---|---|---|---|
| 2.97 | ±48 | ±6 (±48 mV) | 2 | 150 / 300 | 72.536 | 4 | 298 / 300 |
| 2.97 | ±64 | ±8 (±64 mV) | 1 | 150 / 300 | 51.312 | 1 | 299 / 300 |
| 2.97 | ±96 | ±12 (±96 mV) | 1 | 150 / 300 | 11.641 | 1 | 299 / 300 |
| 2.97 | ±112 | ±14 (±112 mV) | 0 | 150 / 300 | 11.581 | 0 | 300 / 300 |
| 2.97 | ±125 | ±16 (±128 mV) | 0 | 150 / 300 | 11.581 | 0 | 300 / 300 |
| 2.97 | ±150 | ±19 (±152 mV) | 0 | 150 / 300 | 11.581 | 0 | 300 / 300 |
| 2.97 | ±175 | ±22 (±176 mV) | 0 | 150 / 300 | 11.581 | 0 | 300 / 300 |
| 2.97 | unbounded | — | 0 | 150 / 300 | 11.581 | 0 | 300 / 300 |
| 3.30 | ±48 | ±6 (±48 mV) | 2 | 140 / 300 | 73.100 | 4 | 298 / 300 |
| 3.30 | ±64 | ±8 (±64 mV) | 1 | 140 / 300 | 51.876 | 1 | 299 / 300 |
| 3.30 | ±96 | ±12 (±96 mV) | 1 | 140 / 300 | 12.217 | 1 | 299 / 300 |
| 3.30 | ±112 | ±14 (±112 mV) | 0 | 140 / 300 | 11.968 | 0 | 300 / 300 |
| 3.30 | ±125 | ±16 (±128 mV) | 0 | 140 / 300 | 11.968 | 0 | 300 / 300 |
| 3.30 | ±150 | ±19 (±152 mV) | 0 | 140 / 300 | 11.968 | 0 | 300 / 300 |
| 3.30 | ±175 | ±22 (±176 mV) | 0 | 140 / 300 | 11.968 | 0 | 300 / 300 |
| 3.30 | unbounded | — | 0 | 140 / 300 | 11.968 | 0 | 300 / 300 |
| 3.63 | ±48 | ±6 (±48 mV) | 1 | 123 / 300 | 73.186 | 4 | 297 / 300 |
| 3.63 | ±64 | ±8 (±64 mV) | 1 | 123 / 300 | 51.962 | 1 | 299 / 300 |
| 3.63 | ±96 | ±12 (±96 mV) | 1 | 123 / 300 | 12.550 | 1 | 299 / 300 |
| 3.63 | ±112 | ±14 (±112 mV) | 0 | 123 / 300 | 12.080 | 0 | 300 / 300 |
| 3.63 | ±125 | ±16 (±128 mV) | 0 | 123 / 300 | 12.080 | 0 | 300 / 300 |
| 3.63 | ±150 | ±19 (±152 mV) | 0 | 123 / 300 | 12.080 | 0 | 300 / 300 |
| 3.63 | ±175 | ±22 (±176 mV) | 0 | 123 / 300 | 12.080 | 0 | 300 / 300 |
| 3.63 | unbounded | — | 0 | 123 / 300 | 12.080 | 0 | 300 / 300 |

Correction each die needs at 27 °C:

| supply (V) | need, min … max (mV) | largest \|need\| (mV) | die | signed 8 mV code |
|---|---|---|---|---|
| 2.97 | -107.639 … +52.413 | 107.639 | 138 | -13 |
| 3.30 | -108.215 … +52.045 | 108.215 | 138 | -14 |
| 3.63 | -108.550 … +51.823 | 108.550 | 138 | -14 |

## Limits

- **No bipolar (`pnpMPA`) or MOS pair mismatch is sampled** (decision record 0016).
  Resistor per-instance mismatch is. Draws are around the typ sections only.
- **Ideal correction.** Each step is exact and exactly PTAT. The trim element's matching,
  switch resistance, temperature behaviour and supply dependence are absent.
- **One target and one rounding rule.** Codes are chosen against 1.19696 V as the issue
  asks. The window is asymmetric about that value; another target, another code anchor or
  a rule using more than the 27 °C reading was not studied, and counts would change.
- One supply per calibration: nothing holds one physical setting across supplies.
- 300 of 300 bounds the yield below at 98.7 % (95 % Wilson), not at 100 %.

## Reproduce

```bash
source sim/env.sh
CM5_MC_BENCH=closed-loop-vref-mc-temp-trim sim/mc-run.sh line
B=sim/closed-loop-vref-mc-temp-trim
# N is the new run name (UTC stamp and SHA). Set prior_line to the
# closed-loop-vref-mc-temp line envelope on the same circuit revision.
python3 -I $B/collect.py $B/envelopes/$N.line.json $B/curves/$N.curves.json.gz   # same host, scratch still present
python3 -I $B/analyze.py $B/curves/$N.curves.json.gz $B/envelopes/$N.line.json \
    "$prior_line" > $B/analysis/$N.trim.json
python3 -I $B/analyze.py --tables $B/analysis/$N.trim.json
```

To replay the December 29 analysis, pass the prior line envelope and limits file
listed in its `inputs`, using `--limits` for the latter.

`bash sim/tests/test-mc-temp-trim.sh` recomputes the committed analysis from the committed
curves offline and checks the tables above against it. The envelope's `artifacts.*` paths
point into the submitting host's scratch directory and are not expected to resolve.
