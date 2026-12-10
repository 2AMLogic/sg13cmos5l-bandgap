# 0028: Tie the poly-resistor bodies to `vss` in the top-cell LVS reference, derived from the item-1 netlist at run time

- **Status**: ratified, effective when the PR for issue #290 merges
- **Extends**: decision record [`0014`](0014-substrate-net-global.md) — its
  substrate-net reasoning, from simulation to LVS. Nothing in 0014 is
  superseded or rewritten: the item-5 deck fixtures keep their `.global sub!`
  and `Vsub` cards.
- **Date**: 2026-12-10
- **Decided by**: Loom Builder agent, issue #290, under the curated scope
  recorded there (option 1 of the options at filing, as the explicit terminal
  mapping)

## Context

The item-1 netlist (`design/sg13cmos5l/netlist/bandgap_top.spice`, `sha256:10fb1328…`)
puts the body terminal of the three poly resistors on `sub!`:

```
line 26, bandgap_core     XR2  sns2 e2  sub! rppd  ps=0.4u   w=2u l=12.048u m=1 b=5
line 29, bandgap_core     XR1  vref e3  sub! rppd  ps=0.408u w=2u l=38.028u m=1 b=15
line 67, bandgap_startup  XRPU vdd  det sub! rhigh ps=0.412u w=1u l=42.657u m=1 b=31
```

`!` is xschem's global-net marker, not a SPICE `.global` card, and the netlist
declares none. Each leaf subcircuit therefore has a local net there: in an LVS
reference they are `X1.SUB!` and `X3.SUB!`.

[`0014`](0014-substrate-net-global.md) settled what the design means by that net,
for simulation. The schematics say `body=sub!` on all three resistors, the
source's own benches inline the DUT so that `Vsub sub! vss dc 0` really holds
the bulks at `vss`, and the extracted leg ties them to `vss`: one design-wide
substrate net, tied to `vss`. It filed no finding on `sg13g2-bandgap` — the
source has no defect — and made the tie reach the DUT with a `.global sub!` card
in each deck fixture, outside the DUT.

LVS has no fixture to put that card in: its reference is the netlist itself. The
layout ties the resistor bulks to the substrate, which the ten `pSD` collector
rings bring out as `vss` (`layout/README.md` §ERC). Against the bare netlist the
reference and the layout are two circuits on one net, reference `SUB!` against
layout `VSS`. With the klayout-tools #9437 conversion fix and
[`0027`](0027-migrate-restated-serpentine-resistor-cards.md)'s cards every
device pairs, and the nets left without a counterpart are `X1.SUB!`, `X3.SUB!`
and, on the same cascade, `X1.E2` (`layout/lvs/diagnostics/top-9437.json`).
Nothing in the runset or in `klt lvs` can state the tie on the reference's
behalf (measured below).

## Decision

**1. The top-cell LVS reference states the tie the layout draws.** In a copy
derived from the committed item-1 netlist, the body terminal of `XR1`, `XR2`
and `XRPU` is on the `vss` port of its own subcircuit. Both subcircuits declare
`vss`, and the top already passes its own `vss` to each (`Xx1 vdd vss …`,
`Xx3 vdd vss …`), so the three bodies reach the top-level `vss` net. The copy
differs from the item-1 netlist in exactly those three tokens and in nothing
else: no `.global`, no tie device, no reworded card, no line added or dropped.

**2. It is an explicit terminal mapping, not [`0014`](0014-substrate-net-global.md)'s
`.global sub!` plus `Vsub` tie.** The layout's statement is that three
terminals sit on `VSS`; the reference now makes the same statement with the
same three terminals and nothing else. The simulation mechanism does not carry
over: the runset's reader rejects the `V` card, and `klt lvs` refuses to short
its nodes on this engine (measured below). A `.global sub!` on its own leaves
`SUB!` and `VSS` two nets.

**3. The copy is derived at LVS run time and never committed.**
`layout/lvs/tools/lvs_derive.py reference` reads the item-1 netlist and writes
`sim/build/lvs/bandgap_top.reference.spice` (gitignored);
`layout/lvs/run-lvs.sh` runs it before every check and every run, and
`layout/lvs/requests/top.json` names the staged path. It has the standing
[`0013`](0013-subckt-wrapped-staged-dut.md) gave `cm5_stage_dut` and
[`0025`](0025-item7-pex-delta-via-pdk-runset.md) gave `pex_derive.py`: a
derivation from committed files, re-made each run, with no hand-derived copy
in the tree.

**4. `design/` is not edited.** [`0006`](0006-migrate-sg13cmos5l-design-sources.md)
holds the netlist byte for byte to the pinned source and item 1 attests it. A
tie stated in the schematic itself is `2AMLogic/sg13g2-bandgap`'s to make, by
migration under its own record — and by [`0014`](0014-substrate-net-global.md)'s
finding the schematic is not wrong.

**5. The tie is for the top cell.** The three leaf requests keep naming their
item-1 netlists, and their reports are unchanged and still not cited: a leaf
layout carries no substrate tap, and the tie is made at the top through the
core's collector rings (`layout/lvs/README.md`).

**6. The derivation is narrow and refuses what it is not defined on.** It
writes nothing unless the netlist is the shape the tie was decided on: each of
the three cards found once in its subcircuit, as the expected model, with three
nodes and its body on `sub!`; `vss` a port of that subcircuit and of the top;
every top-level call of the subcircuit passing the top's `vss` to its `vss`
pin; exactly one commented-out top block; and no other card naming `sub!`. A
migrated netlist that moves any of those is a new decision, not a derivation.
The generator accepts single-line cards and checks every call to either tied
leaf. Each must appear directly in the top wrapper and supply the leaf's full
pin list. `sim/tests/test-lvs-substrate-tie.sh` exercises these refusals.

**7. The provenance is mechanical, not a comment.** A `klt lvs` report records
the path and SHA-256 of the file it compared, which is the staged copy.
`sim/tests/test-lvs-substrate-tie.sh` derives the copy from the committed
netlist and asserts that the cited `layout/lvs/top.json` and the tied diagnostic
record that copy's hash, that the copy differs from the netlist in the three
body terminals and nothing else, and that the request surface stages what it
names; `sim/tests/test-lvs-resistor-pairing.sh` binds the cited report the same
way. `klt lvs --check` on the top report re-hashes the staged copy, so an
item-1 netlist change drifts the report: checked against the bare netlist the
tied report reads `drifted`.

**8. No spec changes.** No row of `spec/target-spec.md` is touched, T1 item 4's
pass criteria are untouched, and nothing is waived.

## Measured

**LVS**, KLayout application 0.30.12 with the pinned runset
`sg13cmos5l.lvs` (`sha256:0d91cb6e…`, IHP-Open-PDK `dev@f7bca326…`), on the
committed top stream (`sha256:eeebb281…`). The reference is the migrated item-1
netlist (`sha256:10fb1328…`) unless a row says otherwise. The staged copy is
`sha256:fd6cba37…`.

### 1. The tie is the last topology difference

`klt` at klayout-tools commit `c506347f762c` (the merged [#9448](https://github.com/2AMLogic/klayout-tools/pull/9448),
the #9437 fix), through `layout/lvs/requests/top.json` as
[`layout/lvs/README.md`](../../layout/lvs/README.md) reproduces it.

| Reference | Devices matched / layout / reference | Nets matched / layout / reference | Findings |
|---|---|---|---|
| Item-1 netlist, untied (control, `diagnostics/top-9437.json`) | 16 / 20 / 20 | 9 / 13 / 15 | 14: 4 `device.connectivity` (the m=8 `pnpMPA`, R1, R2, RPU), 7 `net.unmatched` (`X1.SUB!`, `X3.SUB!` and `X1.E2` with no counterpart), 3 `pin.unmatched` |
| **Item-1 netlist with R1, R2 and RPU's body on `vss`** (this record, `diagnostics/top-9437-tied.json`) | **20 / 20 / 20** | **13 / 13 / 13** | **6**: 3 `port.name_mismatch` errors (`$1` vs `VSS`, `$18` vs `VREF`, `$19` vs `VDD`) and 3 `pin.unmatched` warnings — klayout-tools#9438, and nothing else |

No net named `SUB!` survives on the tied reference and no finding names it.
All three reports use the same GDS and runset. The cited `layout/lvs/top.json`
uses the 0.10.0 release at `9152898a2cde`. The tied and untied diagnostics
both use `c506347f762c` and record the same `klt_reinstall_spec` and
`reference_conversion`. The tied diagnostic's `provenance.klt_version` reads
`0.10.1.dev1212+gc506347f762c` where the control's reads
`0.10.0.dev1+gc506347f762c`: the same commit, a different dev counter from the
build clone. The final status stays `mismatch` on the three strict-port
findings, which belong to klayout-tools#9438.

### 2. Nothing else can state it

Same stream, runset and `klt` commit; scratch copies of the netlist, nothing
written to the checkout.

| Reference or request | Result |
|---|---|
| Untied, with `deck_vars.implicit_nets` = `SUB!`, `sub!` and `VSS` (three runs) | Identical to the untied control, row for row. The runset's `connect_implicit` joins same-named **layout** nets and does not touch the reference. |
| Untied, with `request.hints` (`same_nets` `VSS` → `SUB!`; `short_nets` `SUB!` + `VSS`) | Exit 1, no report: `request.hints is only supported for engine 'klayout'`. |
| Untied, plus `.global sub!` | 16 / 20 / 20 devices, 9 of 13 layout nets; `SUB!` is one reference net and still has no counterpart. |
| Untied, plus `.global sub!` and `Vsub sub! vss dc 0` — [`0014`](0014-substrate-net-global.md)'s mechanism | Exit 1, no report: `Not a known element type: 'V'` in the runset's reader. |
| The same, with `reference.source_cards` `{"V": "open"}` | The card is removed; the result is the `.global sub!` row. |
| The same, with `reference.source_cards` `{"V": "short"}` | Exit 1, no report: `"short" is not supported for 'V' by engine 'klayout-runset'`. |

The refusal's own remedy is the derived reference: "have the schematic flow
export an LVS reference that represents that connectivity".

### 3. At the release pin

`layout/lvs/run-lvs.sh --run` regenerated the four reports at `klt` 0.10.0
(`KLT_PIN`). The three leaf reports came out byte-identical and are not
recommitted. `layout/lvs/top.json`, the report the manifest cites, moved:

| `layout/lvs/top.json` | Devices matched / layout / reference | Nets matched / layout / reference | Findings |
|---|---|---|---|
| Untied reference (committed 2026-12-08) | 14 / 20 / 17 | 5 / 13 / 15 | 24: 9 `device.unmatched`, 12 `net.unmatched`, 3 `pin.unmatched` |
| Staged reference (this record) | 15 / 20 / 17 | 5 / 13 / 13 | 20: 7 `device.unmatched`, 10 `net.unmatched`, 3 `pin.unmatched` |

The reference has 13 nets, not 15: the two `SUB!` nets are gone, and with them
their two `net.unmatched` rows. RPU now pairs, layout `20` with reference
`X3.PU`, and takes its two rows out of `device.unmatched`. R1 and R2 do not
pair: each has a terminal on a net that holds a `pnpMPA` the reference has lost
(#9437). RPU's pair is **not a verified pair at this pin**: the 0.10.0
conversion writes the resistor card without `ps` and `b`, so the reference side
reads `ps=0`, `b=0` against the layout's `0.412` and `31`, and the runset
grades the pair `MatchWithWarning`. That is why the diagnostic of §1 runs with
the #9437 fix, where the three resistors carry `w l ps b m` identical on both
sides.

### 4. The freshness check binds the tie

`klt lvs --check layout/lvs/top.json` (cheap mode, 0.10.0) with the staged copy
re-derived by the runner: `match`. With the bare item-1 netlist supplied as
`--reference`: `drifted`, exit 3. On a checkout that never staged the copy:
exit 4, which is why the runner stages before it checks.

### 5. Nothing simulated moves

The item-1 netlist, every deck fixture and the layout are untouched, so no
item-5, item-6 or item-7 evidence is re-run. [`0014`](0014-substrate-net-global.md)
had to re-take its grids because it changed what the benches simulate; this
record changes only what LVS compares against.

## Alternatives considered

- **`.global sub!` alone.** Measured: one reference net `SUB!`, no counterpart.
  It names the net; it does not tie it.
- **[`0014`](0014-substrate-net-global.md)'s `.global sub!` plus `Vsub sub! vss dc 0`.**
  Measured: refused by the runset's reader, and `klt lvs` declines to short the
  nodes on this engine. In simulation the source is the tie; in LVS it would be
  a device the layout does not have.
- **The runset's `implicit_nets` switch.** Measured: no effect. It is
  layout-side and joins by name.
- **`klt lvs` hints.** Measured: refused on `"engine": "klayout-runset"`.
- **Commit the derived reference** and point the request at it. Rejected: a
  second copy of the item-1 netlist to keep in step, against the curated
  scope's "derived at LVS run time", and the same drift risk
  [`0027`](0027-migrate-restated-serpentine-resistor-cards.md) rejected a
  hand-derived resistor description for.
- **Change the schematic in `sg13g2-bandgap`** (the issue's option 2).
  Rejected: a lineage migration for a tool-side tie, and by
  [`0014`](0014-substrate-net-global.md)'s finding the schematic is not wrong.
- **Tie the layout bulks to a labelled `sub!` rail** (option 3). Rejected: it
  changes the attested stream and re-runs items 2 and 3 for no gain.
- **Tie the leaves too.** Not done: the leaf layouts carry no substrate tap and
  are tied only through the top, so a standalone leaf compare cannot match
  either way. The curated scope is the top cell.
- **Edit the reference the runset reads, the deck or a report** to make the
  net disappear. Not an option ([`0027`](0027-migrate-restated-serpentine-resistor-cards.md),
  `CLAUDE.md`).

## Consequences

- **T1 item 4 stays `unmet` / `check_failed`**, now on klayout-tools#9438 and on
  #9437 at the release pin. What a `match` still needs, each measured necessary
  in [`layout/lvs/README.md`](../../layout/lvs/README.md): a `klt` release
  carrying the #9437 fix, and port texts on the layer the runset reads.
- **`layout/lvs/top.json` is regenerated** on the staged reference (§3) and
  `layout/lvs/diagnostics/top-9437-tied.json` is committed beside its untied
  control. `layout/lvs/README.md` carries both.
- **A top report's `reference` names a file under `sim/build/`.** A reader
  reaches the item-1 netlist through the offline suite, not through the report.
  Filed as [klayout-tools#9731](https://github.com/2AMLogic/klayout-tools/issues/9731):
  a request-side reference tie on the runset engine, or a way for a derived
  reference to name its source.
- **The item-10 inventory gains `sim/tests/test-lvs-substrate-tie.sh`**, so
  items 10 and 8 are re-attested and the signoff record regenerated; the
  item-4 verdict does not move.
- **The schematic and extracted legs already agreed** on the resistor bulks
  ([`0014`](0014-substrate-net-global.md)); the LVS reference now does too.
