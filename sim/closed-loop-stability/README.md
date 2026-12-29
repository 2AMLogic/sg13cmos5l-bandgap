# closed-loop-stability — loop stability of the committed bandgap (issue #319)

**Status: both loop-gain grids have run over all 45 points (SIMULATED, 2026-12-29, issue
#331).** The committed design's loop is stable at every point on the schematic and on the
extracted netlist by the AC rule, with phase margin and gain margin measured at every point.
The pulse grids ran against a fleet that refused most of their launches; their coverage is in
the results below. The spec has no stability row, so nothing is graded.

```bash
source sim/env.sh && sim/closed-loop-stability/run.sh schematic|extracted|control
```

## Results (SIMULATED)

All figures: ngspice-47 on the Spot batch fleet, PDK `f7bca326…` with staged corner
libraries (15 files, hashes matched by the worker), runner `klt` 0.10.0
(`runner_compatibility: match`), under the verdict rules below. Records:
`records/20261229T034204Z-8783e50.schematic.json` and
`records/20261229T024701Z-8783e50.extracted.json`, each re-derived from its envelopes by
`sim/tests/test-stability.sh`.
Each point is one process corner × one supply × one temperature out of 5 × 3 × 3.

### Loop gain (AC, `request-ac.json`): 90 of 90 points

| Netlist | Worst corner | Points | Loop gain at 1 Hz | Unity crossing | Phase margin | Gain margin | AC verdict |
|---|---|---|---|---|---|---|---|
| schematic | `wcs`/3.630 V/−40 °C worst | 45/45 | 42.20–43.33 dB | 24.99–31.35 MHz | **31.60°** at `wcs`/3.630 V/−40 °C; 37.05° at `bcs`/2.970 V/125 °C | **7.93 dB** at `wcs`/3.630 V/−40 °C; 9.52 dB at `bcs`/2.970 V/125 °C | stable 45, one crossing each |
| extracted | `wcs`/3.630 V/−40 °C worst | 45/45 | 42.20–43.33 dB | 19.98–25.49 MHz | **32.98°** at `wcs`/3.630 V/−40 °C; 38.98° at `bcs`/2.970 V/125 °C | **6.88 dB** at `wcs`/3.630 V/−40 °C; 8.46 dB at `bcs`/2.970 V/125 °C | stable 45, one crossing each |

- Phase margin is positive and the gain never climbs back above 0 dB past the crossing
  (`gain_above_crossover_db` = 0.0) at all 90 points, so every point is `stable` by the AC
  rule; none is `undetermined`.
- Gain margin is the `tian` metric `gain_margin_db` (minus the loop gain where the phase first
  crosses −180°), read at 47.6–58.7 MHz on the schematic and 36.7–45.7 MHz on the extraction.
  It was measured at every point; it is unavailable at none.
- The worst corner is the same for both margins on both netlists, `wcs`/3.630 V/−40 °C. At
  it the extraction reads 1.38° more phase margin and 1.05 dB less gain margin than the
  schematic; over the grid its unity crossing sits 5.0 to 5.9 MHz lower and its −180° crossing
  10.9 to 13.0 MHz lower.
- Against the one-corner debugging probe of #319 (not evidence, nothing committed): the
  schematic at `wcs`/2.970 V/125 °C reads 34.55° / 24.99 MHz / 43.21 dB here against the
  probe's +34.6° / 25.0 MHz / 43.2 dB, and the extraction 36.49° / 19.98 MHz / 43.21 dB
  against +36.5° / 20.0 MHz / 43.2 dB.

Envelopes: `envelopes/20261229T034204Z-8783e50.schematic.ac.json` (job `klt-sim-62792c28e35c`)
and `envelopes/20261229T024701Z-8783e50.extracted.ac.json` (job `klt-sim-503809c3de16`).

### Supply pulse (`request-tran.json`) and half step

The pulse grids did not complete. Each went to the fleet as 15 three-unit jobs, and the
fleet refused most of their launches (`batch_no_capacity`, `batch_concurrency_cap`) throughout
the step; every shard that did get an instance ran for under a second per unit and called its
three points stable. What ran agrees with the loop gain at every point:

| Netlist | Record | Pulse points that ran | Pulse verdicts | AC = pulse | Early window (80–180 ns) | Late window (800–1000 ns) | Half step |
|---|---|---|---|---|---|---|---|
| schematic | `records/20261229T034204Z-8783e50.schematic.json` | 30/45 | stable 30, 15 undetermined (lost shards) | 30/30 that ran | 1.21–1.95e-7 V | 2.9e-14–1.3e-11 V | not run |
| extracted | `records/20261229T024701Z-8783e50.extracted.json` | 15/45 | stable 15, 30 undetermined (lost shards) | 15/15 that ran | 1.76–2.42e-7 V | 6.4e-14–1.4e-11 V | not run |

- At every point that ran, the late window is at most 8.1e-5 of the early one (the rule's
  stability bound is one half) and far below the 1 mV sustained bound, so the pulse verdict is
  `stable` with wide margin; none is `undetermined` for a circuit reason.
- Half-step verdict changes: none to report, because the half-step grid never obtained an
  instance. The AC/pulse agreement is therefore open at 45 of the 90 points and the half step
  at all 90.
- Both pulse envelopes are `status: error` for that reason: 45 of 90 units carry a
  `lost_shard` diagnostic and no measurements. The extracted one is `run.sh`'s own (its
  resumption harvested 5 shards, then its deadline passed); the schematic one was collected
  with `klt sim --attach <shard map> --collect-partial` after `run.sh` was stopped at 04:22 UTC
  with 10 of 15 shards done. Both records were then written with the same
  `stability.py record` step `run.sh` uses, without `--tran-half`.

### Missing, non-converged or undetermined points

- Loop gain: none. 90 of 90 points carry every measurement, one unity crossing and a gain
  margin.
- Pulse, schematic (15, `lost_shard`, no simulation run): `bcs` at 2.970 V and 3.300 V,
  `wcs` at 2.970 V and 3.630 V, and `sf` at 3.300 V, each at all three temperatures.
- Pulse, extracted (30, `lost_shard`, no simulation run): `typ` at 2.970 V and 3.300 V, `wcs`
  at all three supplies, `fs` at all three supplies, and `sf` at 2.970 V and 3.630 V, each at
  all three temperatures.
- Half step: all 90 points.

None of these is counted as a pass. Every missing point is a fleet refusal, not a circuit
result: the loop-gain verdict at each of them is `stable`, and its pulse verdict is unknown.

## Method

| Run | What it does |
|---|---|
| AC (`request-ac.json`) | Loop opened between the amplifier's two output drains plus its tail gate (driver side) and everything else on `fb`; voltage and current injection, `T = (Tv*Ti-1)/(Tv+Ti+2)`, formed by `klt sim` (`tian.series_injection`), DC loop closed |
| Pulse (`request-tran.json`) | Closed circuit, 1 µV, 5 ns supply pulse at 50 ns; `vref` peak-to-peak at 80–180 ns and 800–1000 ns; 0.25 ns step |
| Half step | The pulse run again at 0.125 ns, at every point |

`timeout_s` in `request-tran.json` is 900 on purpose. An oscillating point takes far more
solver steps than a settled one, and the grid benches' 60 s killed the positive control.
Do not lower it to match them. Because of it the pulse grids go to the fleet as
`remote.hosts: 15`: the pre-submit bound is `timeout_s` × units + 120 s, and 45 units in one
job (40 620 s) is refused under `job_ceiling_check: "enforce"` against the 3600 s whole-job
ceiling, while 15 jobs of 3 units (2 820 s) fit. Each 3-unit shard ran for 14 to 17 s once
it had an instance.

Output load: none, as in the committed grid decks. The extracted netlist is the one the
item-7 envelopes name; it is flat, and the loop is opened by editing three device
terminals (`../tools/stability.py`). Its `fb` RC stub stays on the load side.

## Verdict rules

- AC: one unity crossing with positive phase margin is stable, with negative margin
  unstable. No crossing, or more than one, is reported as such and is undetermined.
- Pulse: unstable if the late window is at least 1 mV or more than twice the early one;
  stable if it is at most half the early one; otherwise undetermined.

Gain margin is reported and not graded: no rule uses it, and a point whose phase never
reaches −180° in the swept band would carry no value and be listed above.

## Positive control (SIMULATED, `wcs`/2.970 V/125 °C, candidate amplifier)

The tolerances are in `bench.json` and were fixed before the first run. The record in
`records/20261225T110903Z-81030e4.control.json` reproduces the committed probe within them, and
both methods call the candidate unstable. It was run again on 2026-12-29 under `klt` 0.10.15
with the gain-margin measurements added (`records/20261229T024932Z-8783e50.control.json`):
every figure is identical to the digit (−69.344°, 44.388 MHz, 74.988 dB, 96.04 mV → 1.5801 V),
`reproduced: true`, and the candidate's gain margin reads −23.79 dB at 12.71 MHz, a negative
margin for a loop both methods call unstable.

## Why the grids had not run (2026-12-25)

The shared Spot batch fleet refused the launches. About 10:12–12:30 UTC: `batch_no_capacity`,
`batch_concurrency_cap` and two 900 s launch-command timeouts. Again at about 15:00–15:11 UTC:
the schematic AC grid (job `klt-sim-ac13717b08b8`) was refused until its 600 s capacity wait
ran out, the last refusal being `batch_concurrency_cap`. No grid was run locally. The fixed
launch timeout is [klayout-tools#11162](https://github.com/2AMLogic/klayout-tools/issues/11162);
the crossing count for `tian` ([klayout-tools#11163](https://github.com/2AMLogic/klayout-tools/issues/11163))
is closed and this bench does not depend on it.

What #331 changed so they could: the pulse requests carry `remote.hosts: 15` (above), and
`run.sh` now resubmits with `--resume` a run whose units the fleet lost after launching, so
a shard that ran is not run again, while a job that never launched is submitted afresh.

## The fleet on 2026-12-29 (#331)

Both loop-gain jobs were admitted within minutes of submission. The schematic's first
(`klt-sim-bc8bd660339d`) was refused `batch_no_capacity` and then `batch_concurrency_cap` for
its whole 600 s wait; its second (`klt-sim-32e72ed15f3d`) hit the 900 s launch timeout of
[klayout-tools#11162](https://github.com/2AMLogic/klayout-tools/issues/11162) and stayed
`pending` with its launch unconfirmed, so `run.sh` gave it up and submitted a third, which ran.
The pulse shards were not admitted: from 02:59 to 04:22 UTC the shared vCPU budget read −80 to
−688 of 1024 with 22 to 32 other launches waiting ahead, and the fleet took 10 of the 15
schematic shards and 5 of the 15 extracted ones. `run.sh` was stopped at 04:22 UTC, after its
`CM5_SUBMIT_DEADLINE` (04:05 and 04:15 UTC) had passed, and the unlaunched shard jobs were
cancelled. No grid was run locally. The submitting client was `klt` 0.10.15.dev615 for the
control and both loop-gain jobs and 0.10.15.dev961 (a host tool roll mid-step) for the pulse
collection and the records; the runner was `klt` 0.10.0 throughout.
