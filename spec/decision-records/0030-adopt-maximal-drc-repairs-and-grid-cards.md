# 0030: Adopt the source's maximal-DRC repairs and its on-grid resistor cards

- **Status**: ratified, effective when the PR for issue #343 merges
- **Spec limits**: unchanged

## Problem

The PDK maximal runset found 1,980 markers on the assembled top, 1,050 of them off the 5 nm
grid (`layout/drc-maximal/`). The grid findings come from the serpentine planner working in
whole nanometres. Clearing them changes drawn resistor dimensions, so it changes the
`(l, b, ps)` the runset extracts, and LVS needs the schematic cards to say the same.

## What moved, and from where (`2AMLogic/sg13g2-bandgap`)

| Source commit | What | How |
|---|---|---|
| `b212902af51ce442d1465f962994c22f1552143f` (PR #1014) | resistor head and mask construction, 0.36 um well tap, amp and core tie placement, Q2 pitch 6.25 um | patch to `layout/common_sg13cmos5l.py` and the amp and core generators |
| `d829662385ae1e66afb6c4be6e8582a2d54043cd` (PR #1022) | R1 `l=38u ps=0.44u`, R2 `l=12.05u ps=0.4u`, RPU `l=42.535u ps=0.54u` | core and startup schematics and netlists byte for byte; the same three lines in `bandgap_top.spice` |
| `d829662…` | gap = smallest 5 nm multiple at or above 0.4 um, stripe rounded to 5 nm; startup column shift of +4 um | `layout/serpentine.py`, startup and top generators |

## Local adaptations

- The source's amplifier is now compensated; this repo's is not. Its amp and top layouts, and
  the rest of its `bandgap_top.spice`, are not adopted.
- This repo keeps its own planner (`serpentine_plan`); only the grid rule is taken. The plan it
  produces matches the three source cards exactly.
- The core's `fb` tap pad grows from 0.40 x 0.20 to 0.40 x 0.24 um. The source top covers the
  standalone `M1.d`; here the leaf is cleared too.
- The top's `fb` riser moves from startup-local x = 87 to 91, which the wider startup cell
  needs: at 87 it shorted `det` to `fb` (caught by LVS).

## Consequences

- The model-effective lengths stay within ±0.1 % of nominal
  (`sim/tests/test-layout-serpentine.sh`, which also checks every stripe and link vertex).
- R1 widens from 38.12 to 38.6 um and RPU from 44.772 to 48.74 um.
- The complete top combines the uncompensated netlist from `sg13g2-bandgap` at
  `0917a242564312ac8eaaed695c4e0466031914fb` (record 0027) with the three cards from
  `d829662` above. The lock pins `design/sg13cmos5l/netlist/bandgap_top.spice`
  at `2AMLogic/sg13cmos5l-bandgap@81b5556f4c6d85afc62bcbc28d8af7aa7038590e`, where the full file hashes to
  `e8305abd54e246a32514a9e411073a645d90eb97dabcab641a88b2018dbacf2f`.
  The extraction record corrects its original source attribution to this commit.
- The DUT and extraction both changed. Issue #343 tracks the required simulation reruns.
  Earlier measurements remain historical evidence.
