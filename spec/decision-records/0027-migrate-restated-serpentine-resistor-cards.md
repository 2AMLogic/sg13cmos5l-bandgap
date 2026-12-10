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

## Measured

**SIMULATED** on the Spot batch fleet through `klt sim` and `klt pex`, each
with `--wait-for-capacity 600`; PDK pin `f7bca326…`, models staged from the
pinned libraries and hash-matched by the workers on every run; `klt` 0.10.0
for every `klt pex` and `klt lvs`. Every record names the commit it ran at,
`c7eaba5`, and the DUT bytes, `10fb1328…`.

### 1. The migrated cards are the extracted cards

`sim/pex-run.sh` exits 0: 20 cards / 27 units, `pnpMPA` included, parasitics
carried, and the extracted netlist is byte-identical to the one
[`0026`](0026-pdk-serpentine-fold-convention.md) committed
(`sha256:22268b89…`). The extraction of record `20261210T162502Z-c7eaba5` and
the schematic now agree on every parameter, resistors included:

| Resistor | Schematic card (migrated) | Extracted card | `leff` | vs nominal |
|---|---|---|---|---|
| R1 | `w=2u l=38.028u b=15 ps=0.408u` | the same | 647.0004 µm | +0.0001 % |
| R2 | `w=2u l=12.048u b=5 ps=0.4u` | the same | 85.0988 µm | −0.0014 % |
| RPU | `w=1u l=42.657u b=31 ps=0.412u` | the same | 1411.3095 µm | +0.0007 % |

`sim/tests/test-layout-serpentine.sh` holds this on every push, with the
superseded #173-fold extraction as the control that differs from the schematic
card and misses the nominal by +5.0 / +12.7 / +2.4 %.

### 2. LVS: the resistors pair

Five `klt lvs` reports through `layout/lvs/run-lvs.sh`, all on the committed
stream `eeebb281…` under the pinned runset (`sha256:0d91cb6e…`). The four
cited per-cell reports keep their counts, because at the `klt` 0.10.0 pin
klayout-tools#9437's conversion keeps a positional `0` on the converted
poly-resistor cards however they are spelled. The fifth is new and uncited,
`layout/lvs/top-native.json`: the same netlist in the runset's own card
dialect, written by `layout/lvs/native-reference.py`, which computes nothing
and refuses what it does not recognise.

| Reference, same stream and runset | Devices matched / layout / reference | Findings | Resistors |
|---|---|---|---|
| Migrated cards, native dialect — `top-native.json` | 16 / 20 / 20 | 14 | R1 `18`/`X1.1`, R2 `19`/`X1.2`, RPU `20`/`X3.PU` paired, `w l ps b m` identical on both sides |
| Straight-bar cards (`a29624d3…`), native dialect | 15 / 20 / 20 | 22 | 6 × `device.unmatched` |
| Migrated cards, R1's `l` moved 1 nm | 15 / 20 / 20 | 19 | R1 and RPU unmatched |

Each paired resistor carries `device.connectivity`, not `device.unmatched`:
the parameters are equal and the terminal nets differ, which is #290 (`sub!`
on the reference against `vss` on the layout). The third row is what makes
"equal parameters" a measurement rather than a reading of the first. With
resistor bodies on `vss` and the port texts on 8/25 the same reference reaches
`match`, 20/20 devices and 13/13 nets, 3/3 pins — the four causes remain
each necessary and jointly sufficient, and #290, #9437 and #9438 are not
removed here. Measured the same day: klt `0.10.1.dev1673`, which carries the
unreleased fix for #9437, runs the cited `requests/top.json` to this report
without any native reference.

### 3. The item-5 grids

The five benches, before (the envelopes the manifest cited) and after:

| Row | Bench | Verdict | Worst, schematic leg | Before |
|---|---|---|---|---|
| `vref_nominal` | `closed-loop-vref-pvt` | pass 45/45 → 45/45 | `vref` 1.19697 V at `typ`/3.30 V/27 °C; grid 1.18945 … 1.19998 V | 1.19696 V; 1.18874 … 1.20039 V |
| `tc_box` | `closed-loop-vref-pvt-boxtc` | pass 15/15 → 15/15 | **40.518 ppm/°C** at `bcs`/3.63 V | 39.186 ppm/°C |
| `tc_endpoint` | `closed-loop-vref-pvt-boxtc` | pass 15/15 → 15/15 | **40.185 ppm/°C** at `bcs`/3.63 V | 38.758 ppm/°C |
| `psrr_dc` | `closed-loop-psrr` | fail 24/45 → 24/45, the same 24 | **55.234 dB** at `wcs`/2.97 V/125 °C | 55.249 dB |
| `iq` | `closed-loop-iq` | pass 45/45 → 45/45 | **41.012 µA** at `bcs`/3.63 V/125 °C | 41.085 µA |
| `startup_self_starting`, `startup_time` | `closed-loop-startup` | pass 45/45 → 45/45 | 100 µs at `wcs`/2.97 V/−40 °C | unchanged |

No verdict moves and no bound is edited; `psrr_dc` fails the same 24 points,
decision record [`0015`](0015-psrr-dc-attribution.md)'s finding. Batch jobs:
`klt-sim-a1e0fa64182a`, `cd92eb2645fe`, `156be2165f71`, `af68e96b545b`,
`faaccf21ef42`.

### 4. The item-7 deltas

Extraction of record `20261210T162502Z-c7eaba5` and five deltas,
`20261210T<time>Z-c7eaba5.<bench>` (jobs `82e539af268d`/`6d0340250666`,
`8c77547bf1f4`/`01ca326a6ab2`, `18a93a2db761`/`8c066c700466`,
`cba673521f66`/`31369040b554`, `fdef6f83f864`/`9a52aa7d93bf`, schematic and
extracted leg). The extracted leg is [`0026`](0026-pdk-serpentine-fold-convention.md)'s
value for value, all 1,485: the layout and the extracted netlist did not
move. Only the schematic leg did, and it now sits within −0.004 % to +0.000 %
of the extracted leg in `vref` (was −0.06 % to +0.06 %) and +0.37 % to +0.77 %
in the TC rows (was −4.6 % to +4.3 %). The post-layout verdicts are
unchanged: the TC rows pass at every unit, 28.07 … 40.67 and 26.72 … 40.35
ppm/°C on the extracted leg; `psrr_dc` fails the same 24 of 45.

### 5. The Monte Carlo bench

The Monte Carlo bench moved with the item-5 evidence because both of its ties to
that evidence moved: the evidence-reporting window `yield-limits.json` quotes
from the `vref_nominal` envelope, and the zero control is checked against the
same grid. The four campaigns were therefore taken again (seed `20261113`,
same deck and requests): `zero` `20261210T172442Z-6733e7a`, `families`
`20261210T171259Z-f1eb53d`, `inflated` `20261210T171427Z-f1eb53d`, `line`
`20261210T171731Z-6733e7a`, and `klt yield` 0.10.0 over the last two as
`yield/20261210T171731Z-6733e7a.line.yield.json`. **SIMULATED.** The
statistical sections exist only at typ, where the restated cards value within
0.002 % of the straight-bar ones, so the population is unchanged: pooled σ
**22.272 mV** (was 22.272), mean 1.19485 V, mean ± 3σ [1.12804 V, 1.26167 V],
±5.59 %; the zero control reports σ exactly 0.0 at all nine points, each equal
to the re-run grid; the known-bad control is still `detected`. The window is
re-quoted from the new envelope, [1.18945 V, 1.19998 V] against [1.18874 V,
1.20039 V], and the yield read against it is **21.81 % [20.27 %, 23.42 %]**
where it was 23.67 % [22.07 %, 25.32 %]: the corner envelope, not the
population, moved. The row stays `ratified: false` and item 6 `unmet` /
`partial_coverage`; no target yield is declared.

### 6. Why the figures move, and one attribution it revises

The compact model values each bend with the corner's effective width:
`leff = (b+1)·l + (2/κ·w_eff + ps)·b`, `w_eff = w + dw_*_par`
(`resistors_mod.lib` at the pin), and `cornerRES.lib` sets `dw_rppd_par` to
+0.03 µm at `bcs` and −0.03 µm at `wcs` (`dw_rhigh_par` ±0.04 µm). A
straight-bar card has no bend term. At `bcs` the serpentine's adds 752 ppm to
R1, 1906 ppm to R2 and 950 ppm to RPU in `leff`, and subtracts them at `wcs`,
so R1/R2, the ΔV_BE gain, moves 0.115 %: `vref` sits 0.034 % to 0.058 % lower
at `bcs` and 0.036 % to 0.061 % higher at `wcs`, within 0.001 % at `typ`,
`sf` and `fs`, and the PTAT term that tracks temperature moves with it — the
TC rows' 39.19 → 40.52 and 38.76 → 40.18 ppm/°C.

The extracted leg has carried these cards since
[`0026`](0026-pdk-serpentine-fold-convention.md) redrew the fold. The
schematic-to-extracted shift that record's §5 read as parasitics was
therefore this: with both legs on the same cards the shift is the −0.004 % to
+0.000 % of §4. [`0026`](0026-pdk-serpentine-fold-convention.md) is not
rewritten; the correction is recorded here.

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
- **The migrated cards equal the extracted cards**, and the model length of
  each is its nominal (§1).
- **Under the PDK LVS runset R1, R2 and RPU pair with equal parameters** (§2).
  T1 item 4 stays `unmet` / `check_failed` on klayout-tools#9437, #9438 and
  #290 alone; the manifest keeps citing `layout/lvs/top.json`, and
  `layout/lvs/top-native.json` is uncited until a pinned `klt` pairs the
  resistors there.
- **No verdict moves and no bound is edited** (§3, §4). Item 5 stays `unmet` /
  `check_failed` on `psrr_dc`; item 7 stays `unmet` / `check_failed` on
  `psrr_dc` alone.
- **A record's `source_commit` names the commit its bytes come from.**
  `sim/runner-lib.sh`'s `cm5_pinned_source` reads the `reuse.lock.json` entry
  that owns the DUT netlist by exact path, not the first `pin` entry, which
  still sits at `52535387…` and no longer carries the file.
- **Superseded evidence stays re-derivable.** The straight-bar netlist is
  preserved at `sim/pex-bandgap-top/superseded/a29624d3bbcc-bandgap_top.spice`
  and the fifteen item-7 records measured on it are repointed to it with a
  `relocated_by` note, by the rule [`0022`](0022-pnpmpa-base-tie-contacts.md)
  set for a superseded layout. The offline suites compare each record with
  item-5 evidence measured on its own bytes (`bench_checks.item5_on_bytes`).
- **`spec/target-spec.md`'s preamble and row table keep the straight-bar
  figures** they were ratified with (PSRR worst 55.249 dB, `tc_endpoint`
  38.758 ppm/°C); its dated LVS and post-layout status paragraphs are brought
  up to date. The re-run's figures are in `characterization/report.md`.
- **A fifth LVS report, uncited.** `layout/lvs/top-native.json`, its request
  and `layout/lvs/reference/` exist only while klayout-tools#9437 keeps the
  cited route from pairing the resistors at the pinned release.
  `sim/tests/test-lvs-resistor-pairing.sh` (inventoried under item 10) fails
  the day a pinned `klt` pairs them on `top.json`, which is the signal to
  retire all three together.
- Items 1, 8 and 10 are re-attested and the signoff record regenerated; 6 of
  11 T1 items are `met`, as before.
