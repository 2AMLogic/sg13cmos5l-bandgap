# closed-loop-stability — loop stability of the committed bandgap (issue #319)

**Issue #343 changed both netlists.** The extracted runner now checks the selected
[PEX envelope](../pex-bandgap-top/envelopes/20261229T204315Z-81b5556.json) against
the current top GDS and the extracted netlist before submitting. Both grids need reruns.

**Historical results (SIMULATED, 2026-12-29, issue #331).** Both loop-gain grids ran
over all 45 points on the previous schematic and extraction. Both were stable at
every point by the AC rule, with phase margin and gain margin measured at every point.
The pulse collections returned 30 of 45 schematic points and 15 of 45 extracted points.
The spec has no stability row, so nothing is graded.

```bash
source sim/env.sh && sim/closed-loop-stability/run.sh extracted  # or schematic or control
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

Each pulse grid went to the fleet as 15 three-unit jobs. Ten schematic shards and five
extracted shards returned measurements. Each collected unit ran for under a second and
agrees with the loop-gain verdict.

| Netlist | Record | Pulse points collected | Pulse verdicts | AC = pulse | Early window (80–180 ns) | Late window (800–1000 ns) | Half step |
|---|---|---|---|---|---|---|---|
| schematic | `records/20261229T034204Z-8783e50.schematic.json` | 30/45 | stable 30, 15 undetermined (lost shards) | 30/30 collected | 1.21–1.95e-7 V | 2.9e-14–1.3e-11 V | no result |
| extracted | `records/20261229T024701Z-8783e50.extracted.json` | 15/45 | stable 15, 30 undetermined (lost shards) | 15/15 collected | 1.76–2.42e-7 V | 6.4e-14–1.4e-11 V | no result |

- At every collected point, the late window is at most 8.1e-5 of the early one (the rule's
  stability bound is one half) and far below the 1 mV sustained bound, so the pulse verdict is
  `stable` with wide margin; none is `undetermined` for a circuit reason.
- AC/pulse agreement is open at 45 of the 90 points. Neither half-step grid returned
  an envelope, so no half-step comparison is available.
- Both pulse envelopes report `status: error`. Across the two grids, 45 of 90 units carry a
  `lost_shard` diagnostic and no measurements. The extracted one is `run.sh`'s own (its
  resumption harvested 5 shards, then its deadline passed); the schematic one was collected
  with `klt sim --attach <shard map> --collect-partial` after `run.sh` was stopped at 04:22 UTC
  with 10 of 15 shards done. Both records were then written with the same
  `stability.py record` step `run.sh` uses, without `--tran-half`.

### Missing, non-converged or undetermined points

- Loop gain: none. 90 of 90 points carry every measurement, one unity crossing and a gain
  margin.
- Pulse, schematic (15, `lost_shard`, no result at collection): `bcs` at 2.970 V and 3.300 V,
  `wcs` at 2.970 V and 3.630 V, and `sf` at 3.300 V, each at all three temperatures.
- Pulse, extracted (30, `lost_shard`, no result at collection): `typ` at 2.970 V and 3.300 V, `wcs`
  at all three supplies, `fs` at all three supplies, and `sf` at 2.970 V and 3.630 V, each at
  all three temperatures.
- Half step: all 90 points.

The [schematic pulse envelope](envelopes/20261229T034204Z-8783e50.schematic.tran.json)
lists three unfinished shards as `unknown` and two as `unlaunched` at collection.
In the [extracted pulse envelope](envelopes/20261229T024701Z-8783e50.extracted.tran.json),
the diagnostics for all 30 missing points say the launch was unconfirmed and the job could
still start. The pulse verdict for every missing point remains `undetermined`.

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
ceiling, while 15 jobs of 3 units (2 820 s) fit. The collected three-unit shards took 14 to 17 s.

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

## Resuming a grid

Re-run the same command in the same checkout. For each grid the runner keeps klt’s receipts,
shard maps and checkpoints in
`sim/build/closed-loop-stability/<dut>/<run>.inputs-<key>/out-<run>/`, where the key is a hash
of the rendered request and deck, netlists and PDK revision. It passes `--resume` when recovery
state exists so klt can verify the staged inputs and recover the original jobs. Changed inputs
get a new directory, so a completed run stays reusable for its own inputs.

An `out-<run>/` directly under `<dut>/` was left by an earlier runner, which recorded no
dependable input hash. The runner submits nothing for that grid. Reconcile the job IDs in it,
and once all are finished move it aside and remove any `<run>.unresolved` link. The control
runs locally and still uses that path.

A confirmed capacity refusal can be retried until `CM5_SUBMIT_DEADLINE` (epoch seconds,
default one hour from startup). A request-level launch timeout with an unconfirmed outcome
stops the runner and leaves the job diagnostics in the reported attempt directory. If the
klt receipt or shard map is missing, the `<run>.unresolved` link identifies the attempt
to reconcile before another submission.

While a `<run>.unresolved` link stands, the runner dispatches only the inputs it was made
with, because klt submits afresh when they no longer match its receipt. With changed inputs it
stops before calling klt. Restore them to recover the job, or remove the link once its jobs are
confirmed finished.

Each attempt keeps its stdout, stderr and exit code. For the same inputs, a later collection
that covers fewer corners does not replace a wider one. If a collection fails, including the
first one after a restart, the runner saves the widest usable envelope already collected for
those inputs, with its original status. When both AC and pulse envelopes are available it also
writes their record. An incomplete collection exits 5. That includes corners the worker skipped
(`orphaned`, `budget_exceeded`, `timeout_budget_unreachable`), which the runner does not retry
itself. If no shard is also lost or unlaunched, the jobs are finished and a run with raised
limits may follow.

## The fleet on 2026-12-29 (#331)

Both loop-gain grids returned results. The first schematic AC submission
(`klt-sim-bc8bd660339d`) reported `batch_no_capacity` and `batch_concurrency_cap` during
its 600 s wait. The second (`klt-sim-32e72ed15f3d`) hit the 900 s launch timeout and was
still `pending` when the runner used for this collection submitted the job that returned the
schematic AC envelope. Its launch outcome was unresolved at collection.
[Launch timeout report](https://github.com/2AMLogic/klayout-tools/issues/11162)

During the pulse collections (02:59–04:22 UTC), the reported shared vCPU budget ranged
from −80 to −688 of 1024 with 22 to 32 other launches waiting ahead. The recorded pulse
coverage and the outstanding job states are listed above. No grid was run locally.
The submitting client was `klt` 0.10.15.dev615 for the control and both loop-gain jobs,
and 0.10.15.dev961 for the pulse collection and records. The fleet runner used `klt` 0.10.0
throughout.
