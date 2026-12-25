# closed-loop-vref-mc-temp — per-die `vref(T)` under statistical draws (issue #318)

**Incomplete: the question is not answered yet.** The `line` and `zero` campaigns have
not run. Every submit on 2026-12-25 was refused for fleet capacity or timed out at
launch; the `failed` records under `records/` say which. Everything here is **SIMULATED**.

| Piece | State |
|---|---|
| draw held across temperature, direct | done: `probe/20261225T143903Z-6a9fc55.params.json` |
| separate single-temperature solves (`holdcheck`, N = 10 per point) | ran: `envelopes/20261225T132358Z-5426339.holdcheck.json` |
| sweep against `holdcheck`, same seeds | **not run** (needs `line`) |
| `line` (3 supplies × 300 dice) | **not run** |
| `zero` (nominal sections) | **not run** |

**Deck hashes of the committed records.** All ran one deck. The `-zero`, `-line` and
`-holdcheck` records were written with `CM5_MC_WORK_SUFFIX` set, when `deck_sha256` still
covered the scratch directory's name. Replacing `closed-loop-vref-mc-temp<suffix>` with
`closed-loop-vref-mc-temp` in the rendered deck gives `9cab79e2…`, the hash of the
unsuffixed records and of the hold probe:

| `deck_sha256` | suffix | records |
|---|---|---|
| `9cab79e2…` | none | `6a6828e.zero`, `6a6828e.holdcheck`, probe |
| `144902bb…` | `-zero` | every later `zero` |
| `87720529…` | `-line` | every `line` |
| `a92699ac…` | `-holdcheck` | `5426339.holdcheck` |

`sim/mc-run.sh` now hashes the unsuffixed render, so new records carry one hash whatever the
suffix. (The hash still depends on the checkout's path.)

To finish (one campaign at a time, or set a distinct `CM5_MC_WORK_SUFFIX` for each):

```bash
source sim/env.sh
export CM5_MC_BENCH=closed-loop-vref-mc-temp
sim/mc-run.sh zero
sim/mc-run.sh line
python3 -I sim/closed-loop-vref-mc-temp/analyze.py <line> <zero> <holdcheck> \
    sim/closed-loop-vref-mc/envelopes/20261210T171731Z-6733e7a.line.json
```

`analyze.py` has not yet been run on real envelopes. Its docstring defines the trim
corrections; the target is `bench.json` `trim_target_v`. Device matching of the bipolar
and MOS pairs is not sampled (decision record 0016).

Still to do after the campaigns: state the results here, list this file in
`sim/documented-figures.json` with annotations, point `README.md` and `ROADMAP.md` to
it, and extend `sim/tests/test-mc-temp-bench.sh` to the `line` and `zero` results.
