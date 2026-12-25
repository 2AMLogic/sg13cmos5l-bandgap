# closed-loop-stability — loop stability of the committed bandgap (issue #319)

**Status: the 45-point grids have not run.** The bench and its positive control are
committed; there is no stability result for the committed design here yet, and issue
#319 stays open for it. A characterisation: the spec has no stability row, so nothing
is graded.

**Why they have not run** (all 2026-12-25): the shared Spot batch fleet refused the
launches. About 10:12–12:30 UTC: `batch_no_capacity`, `batch_concurrency_cap` and two
900 s launch-command timeouts. Again at about 15:00–15:11 UTC: the schematic AC grid
(job `klt-sim-ac13717b08b8`) was refused until its 600 s capacity wait ran out, the last
refusal being `batch_concurrency_cap`. No grid was run locally. The fixed launch timeout
is [klayout-tools#11162](https://github.com/2AMLogic/klayout-tools/issues/11162); the
missing crossing count for `tian` is
[klayout-tools#11163](https://github.com/2AMLogic/klayout-tools/issues/11163).

```bash
source sim/env.sh && sim/closed-loop-stability/run.sh schematic|extracted|control
```

## Method

| Run | What it does |
|---|---|
| AC (`request-ac.json`) | Loop opened between the amplifier's two output drains plus its tail gate (driver side) and everything else on `fb`; voltage and current injection, `T = (Tv*Ti-1)/(Tv+Ti+2)`, formed by `klt sim` (`tian.series_injection`), DC loop closed |
| Pulse (`request-tran.json`) | Closed circuit, 1 µV, 5 ns supply pulse at 50 ns; `vref` peak-to-peak at 80–180 ns and 800–1000 ns; 0.25 ns step |
| Half step | The pulse run again at 0.125 ns, at every point |

`timeout_s` in `request-tran.json` is 900 on purpose. An oscillating point takes far more
solver steps than a settled one, and the grid benches' 60 s killed the positive control.
Do not lower it to match them.

Output load: none, as in the committed grid decks. The extracted netlist is the one the
item-7 envelopes name; it is flat, and the loop is opened by editing three device
terminals (`../tools/stability.py`). Its `fb` RC stub stays on the load side.

## Verdict rules

- AC: one unity crossing with positive phase margin is stable, with negative margin
  unstable. No crossing, or more than one, is reported as such and is undetermined.
- Pulse: unstable if the late window is at least 1 mV or more than twice the early one;
  stable if it is at most half the early one; otherwise undetermined.

## Positive control (SIMULATED, `wcs`/2.970 V/125 °C, candidate amplifier)

The tolerances are in `bench.json` and were fixed before the first run. The record in
`records/*.control.json` reproduces the committed probe within them, and both methods call
the candidate unstable.
