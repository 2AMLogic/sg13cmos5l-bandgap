# 0027: Migrate the restated serpentine resistor cards from sg13g2-bandgap, so the item-1 netlist and the layout describe one device

- **Status**: ratified, effective when the PR for issue #291 merges
- **Date**: 2026-12-10
- **Decided by**: Loom Builder agent, issue #291, under the operator decision
  recorded there (option a, auto-selected; closes the half of
  [`0026`](0026-pdk-serpentine-fold-convention.md) §4 that record left open;
  moves five of the twelve paths [`0006`](0006-migrate-sg13cmos5l-design-sources.md) migrated)

## Context

[`0026`](0026-pdk-serpentine-fold-convention.md) redrew R1, R2 and RPU in the
PDK's serpentine convention, so the `(w, l, b, ps)` the PDK LVS runset measures
reproduce each schematic's straight-bar `l` under the compact model. The
item-1 cards were not touched: they still say `b=0`, and the runset compares
`rppd` / `rhigh` on `w`, `l`, `ps`, `b`, `m` exactly, so the three resistors
could never pair. Issue #291 asked which side changes. The operator decision
picked option a: restate the three cards in `2AMLogic/sg13g2-bandgap`, the
lineage master, and migrate here under a decision record.

The source change is that repo's #914, landed as its PR #915. The merge commit
is `0917a242564312ac8eaaed695c4e0466031914fb` (2026-12-10T01:04:26Z), and it
is the commit pinned here. The restated cards, at
`design/sg13cmos5l/netlist/bandgap_top.spice:26,29,67`:

```
XR2 sns2 e2 sub! rppd ps=0.4u w=2u l=12.048u m=1 b=5
XR1 vref e3 sub! rppd ps=0.408u w=2u l=38.028u m=1 b=15
XRPU vdd det sub! rhigh ps=0.412u w=1u l=42.657u m=1 b=31
```

`ps` follows the model name because the PDK's `rppd.sym` and `rhigh.sym`
`format` strings emit no `@ps`: in the schematic it rides in the instance
`model` attribute (`model="rppd ps=0.408u"`), which is how it reaches the
netlist.

## Decision

### 1. Five paths re-migrated byte for byte

| Path | blob at `52535387…` (0006) | blob at `0917a242…` | SHA-256 (first 12) |
|---|---|---|---|
| `design/sg13cmos5l/bandgap_core.sch` | `6d99e78a1d39` | `893c142a36b9` | `e84a7dce9b3f` |
| `design/sg13cmos5l/bandgap_startup.sch` | `e807585b3f31` | `fd48717eef2e` | `0ccfd404424f` |
| `design/sg13cmos5l/netlist/bandgap_core.spice` | `224ef6da1345` | `7f06cdcae309` | `e6883e923d64` |
| `design/sg13cmos5l/netlist/bandgap_startup.spice` | `3226292a604b` | `9b6417a287d6` | `98720e19ac5c` |
| `design/sg13cmos5l/netlist/bandgap_top.spice` | `792c17d2a003` | `60814b37f8f0` | `10fb13281939` |

Each new blob SHA-1 was checked three ways: `git hash-object` on the file in
this tree, the source tree listing at `0917a242…`, and the forge's own
listing of that commit. The source diff between the two commits over these
five paths is 18 insertions and 13 deletions, and all of it is the three cards
and the schematic comments that quote them. Nothing here edits a migrated
file.

### 2. `reuse.lock.json`

A new `mode: "migrate"` entry pins the five paths at `0917a242…` and names
this record. The [`0006`](0006-migrate-sg13cmos5l-design-sources.md) entry
keeps its other seven paths, which are the same blobs at both commits, and
stays at `52535387…`. The `pin`, [`0007`](0007-migrate-sg13cmos5l-layout.md)
and [`0020`](0020-migrate-erc-supply-spec.md) entries are not bumped.

**What else moved upstream, and is not migrated.** 877 commits separate the
two pins. Against the lock's own path lists, `git diff --name-only 52535387
0917a242 -- <path>` is empty for only three of them: the `pin` entry's
`spec/porting-plan-sg13cmos5l.md` and records 0004 and 0005. Changed and left
where they are: the other ten `pin` paths (`design/sg13cmos5l/README.md`,
`sim/pdk-sg13cmos5l.json`, the four `sim/sg13cmos5l-*` directories and the four
`layout/sg13cmos5l-bandgap_*` entries), eight of the ten [`0007`](0007-migrate-sg13cmos5l-layout.md)
layout paths (all but the amplifier's `generate.py` and GDS) and the
[`0020`](0020-migrate-erc-supply-spec.md) `erc-supply-spec.json`. The layout
paths have diverged here since [`0026`](0026-pdk-serpentine-fold-convention.md)
anyway. Each is its own decision record's to move.

### 3. The evidence bound to the old bytes is re-run, not re-hashed

Every item-5 record names `source_file_sha256` of
`design/sg13cmos5l/netlist/bandgap_top.spice`, the item-7 record names
`schematic_dut.sha256`, and both were `a29624d3bbcc…`, the straight-bar
bytes. They are now `10fb13281939…`. A hash re-written without a run would
cite bytes the figure was not measured on, so the five item-5 grids, the
item-7 extraction of record and its five deltas, and the item-6 Monte Carlo
bench are run again on the migrated netlist, and the superseded artifacts stay
where they are, append-only.

## Alternatives considered

- **An `equal_parameters` rule for `rppd` / `rhigh` in IHP-Open-PDK** (option
  b). Rejected by the operator decision: it depends on an upstream merge this
  repo does not control and moves the runset digest, forcing a
  `pinned_runsets` re-review.
- **A derived serpentine LVS reference in this repo** (option c). Rejected by
  the operator decision: a second, hand-derived description of each resistor
  to keep in step, and a weaker reading of item 4's "checked against the
  netlist from item 1".
- **Edit the cards here.** Rejected: [`0006`](0006-migrate-sg13cmos5l-design-sources.md)
  forbids editing a migrated file, and `2AMLogic/sg13g2-bandgap` owns these
  cells by lineage. The change was filed there (#914) and migrated back.
- **Regenerate the netlists at this repo's PDK pin.** Rejected for the reasons
  [`0024`](0024-item1-netlist-freshness-gate.md) records; the source's own
  regeneration is its #322.

## Consequences

- **The item-1 gate holds.** `design/check-netlist-freshness.sh` reports all
  four cells `FRESH` on the migrated tree, with the same tolerated `mm_ok=1`
  counts as before (9 / 5 / 3 / 17). The migrated netlists are still the
  source's archived-pin exports, not what this pin produces.
- **The migrated cards equal the extracted cards.** The extraction of record
  reads R1 `w=2u l=38.028u b=15 ps=0.408u`, R2 `w=2u l=12.048u b=5 ps=0.4u`
  and RPU `w=1u l=42.657u b=31 ps=0.412u`; with `layout/serpentine.py`'s
  `model_leff_um` the model lengths are 647.0004, 85.0988 and 1411.3095 µm
  against nominals of 647.0, 85.1 and 1411.3 µm.
