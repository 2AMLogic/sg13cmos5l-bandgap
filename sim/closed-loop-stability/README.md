# closed-loop-stability — loop stability of the committed bandgap (issue #319)

**Status: the 45-point grids have not run.** The bench and its positive control are
committed; there is no stability result for the committed design here yet. A
characterisation: the spec has no stability row, so nothing is graded.

```bash
source sim/env.sh && sim/closed-loop-stability/run.sh schematic|extracted|control
```

## Method

| Run | What it does |
|---|---|
| AC (`request-ac.json`) | Loop opened between the amplifier's two output drains plus its tail gate (driver side) and everything else on `fb`; voltage and current injection, `T = (Tv*Ti-1)/(Tv+Ti+2)`, formed by `klt sim` (`tian.series_injection`), DC loop closed |
| Pulse (`request-tran.json`) | Closed circuit, 1 µV, 5 ns supply pulse at 50 ns; `vref` peak-to-peak at 80–180 ns and 800–1000 ns; 0.25 ns step |
| Half step | The pulse run again at 0.125 ns, at every point |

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
