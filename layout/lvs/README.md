# layout/lvs — T1 item 4 (LVS), issue #29

`klt lvs` reports for the four committed cells, each comparing the cell's
GDS with its item-1 schematic netlist, plus the requests that produced them
and the runner that regenerates and freshness-checks them. **Every report is
`mismatch`**, and T1 item 4 grades **`unmet` / `check_failed`** on the top
report (`manifests/sg13cmos5l-bandgap.signoff.json`). Nothing was edited to
change that: each failure is attributed below to a filed issue — two in
`2AMLogic/klayout-tools` (#9437, #9438) and one in this repo (#290). #291,
the fourth, is closed by decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md):
the item-1 cards now describe the serpentines the layout draws, and on the
native-card diagnostic below R1, R2 and RPU pair with equal parameters. The
reports are against the committed stream of `eeebb281…` (top), the one item
2 cites, re-run 2026-12-10 on the migrated netlist.

## The route

`"engine": "klayout-runset"`: the PDK's own KLayout LVS runset,
`ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs` at the revision
`sim/pdk.json` pins (`f7bca326…`), `sha256:0d91cb6e…` — the digest
`klt signoff` lists under `pinned_runsets`, so the grader accepts the
engine (`klt signoff --describe-grader`). It is the route
`spec/target-spec.md` §Signoff names for this block: the curated deck
declares no `pnpMPA` class, and the runset recognises every family the
design draws. The reference is the committed netlist byte for byte
(`design/sg13cmos5l/netlist/<cell>.spice`, the item-1 evidence), read with
`reference.form: "subckt-call"` so klt converts its xschem `X` cards into
the runset's dialect and promotes the commented-out `**.subckt` wrapper
xschem leaves at the top of every export, renaming the top to the layout
cell's name. Pin: `klayout-tools==0.10.0`
(`manifests/README.md`); KLayout application 0.30.12.

The one thing the requests add by hand is `reference.device_map`, naming
each MOS flavour's runset class (`sg13_hv_pmos`, `sg13_hv_nmos`). Without it
the conversion writes the generic `pfet`/`nfet`, nothing pairs, and the
census disagrees — klayout-tools#9437 below.

## Results (committed reports, 2026-12-10)

The four cited reports compare the migrated netlist; their counts are those
of 2026-12-08 to the device, because at the klt 0.10.0 pin the resistor cards
do not reach the compare on this route whichever way they are spelled
(#9437 below). The fifth is the uncited diagnostic.

| Report | `status` | devices matched / layout / reference | nets matched / layout / reference | `power_connectivity` |
|---|---|---|---|---|
| `top.json` | `mismatch` | 14 / 20 / 17 | 5 / 13 / 15 | `unchecked` |
| `core.json` | `mismatch` | 0 / 8 / 5 | 2 / 8 / 8 | `unchecked` |
| `amp.json` | `mismatch` | 5 / 9 / 9 | 4 / 10 / 9 | `unchecked` |
| `startup.json` | `mismatch` | 0 / 3 / 3 | 0 / 6 / 6 | `unchecked` |
| `top-native.json` (uncited) | `mismatch` | 16 / 20 / 20 | 9 / 13 / 15 | `unchecked` |

Layout-side census of the top (runset extraction, flat): `sg13_hv_nmos` 6,
`sg13_hv_pmos` 8, `pnpMPA` 3, `rppd` 2, `rhigh` 1 — the design's 20 cards,
`pnpMPA` included. **The two deck-recognition gaps this issue was filed
around are closed on this stream**: #3094 (poly resistors) and the `pnpMPA`
half of klayout-tools#4927 both extract under the runset. What fails is on
the reference side and in the design itself.

`power_connectivity.status` is `unchecked` on all four, by the runset
engine's rule: it is derived from subcircuit instances that declare a
supply-named pin, and a flat extraction has none. Per the T1 item-4 text
that reads as "does not apply here", never as "verified" — and it is **not
`mismatch`**, which is the second half of the item's pass rule.

## Attribution

Measured on the committed reports and on scratch probes that remove one
cause at a time (probes are evidence of mechanism, not citable artifacts:
scratch copies of the top GDS and of hand-written references under `/tmp`,
nothing written to the checkout).

**klayout-tools#9437 — the `subckt-call` conversion for `sg13cmos5l.lvs`.**
The native-card conversion #7836/#7855 gave `sg13g2.lvs` is keyed on that
file name; `sg13cmos5l.lvs` includes the same reader but gets the generic
path. Three consequences, read row for row off the committed `top.json`:
MOS `X` cards become `nfet`/`pfet` (worked around with `device_map`, above,
which is why the 14 MOS pair); the poly-resistor cards keep a positional `0`
that the IHP reader takes as the substrate terminal, so the resistors never
pair — `device.unmatched` ×6: `rppd` ×2 and `rhigh` on the layout, `RPPD`
×2 and `RHIGH` on the reference; and the `pnpMPA` `X` cards are dropped by
the runset's reader with **no finding**: `device.unmatched` ×3 on the
layout's `pnpMPA` (15–17), nothing on the reference side, no
`reference.unresolved_subckt_call`, and `device_census.reference` without a
`pnpMPA` row while `.layout` has 3. The 12 `net.unmatched` rows (`$1`/`VSS`,
`$18`/`VREF`, `$19`/`VDD`, `$25`/`X3.DET`, `$4`/`SNS1`, `$6`/`SNS2`, and
the orphaned `$2`, `$5`, `X1.E2`, `X1.E3`, `X1.SUB!`, `X3.SUB!`) are that
gap's cascade: every one of those nets touches a device the reference lost
or misread. In `core.json` the three `device.connectivity` rows on the
PMOS are the same cascade.

**klayout-tools#9438 — the port-label layer.** The layout labels its ports
on `Metal1.pin` (8/2), the curated deck's convention (`layout/README.md`);
the runset reads `Metal1.text` (8/25). So every report has
`counts.pins.layout == 0` and the reference ports as `pin.unmatched`
warnings. On a pair that mismatches elsewhere that is all it amounts to;
on a pair whose topology matches, the runset's strict-port mode fails it
outright, one `port.name_mismatch` per port (measured: `Port mismatch '$19'
vs. 'VDD'`, …). Under this engine the stream can therefore never `match`
as labelled.

**#291 — the resistor cards, migrated (decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)).**
Until 0027 the cards said `l=647.0u b=0` against a layout that extracts
`R1 rppd w=2u l=38.028u b=15 ps=0.408u`, and the runset compares `w`, `l`,
`ps`, `b`, `m` exactly, so the resistors could not pair however they were
read. The cards now carry the extracted `(l, b, ps)`, and the diagnostic
below shows the three pairs. On this route they still read `device.unmatched`
×6, for #9437's `0` alone: the card is right, the conversion is not.

**#290 — `sub!` is untied in the item-1 netlist.** The resistors' body
terminals sit on `sub!`, which is xschem's global marker, not a SPICE
`.global`, and nothing in the netlist ties it to `vss` (decision record
[`0014`](../../spec/decision-records/0014-substrate-net-global.md), for
simulation). The layout ties the resistor bulks to the substrate, which the
`pSD` collector rings tie to `vss`. Reference `SUB!`, layout `VSS`: two
circuits on one net.

**The leaves have no substrate tap.** `amp` and `startup` draw no `pSD` tie,
so inside each leaf the NMOS bulk is a floating substrate net while the
schematic says `S = B = vss`: `amp` extracts sources on `$2` and bulks on
`$1` ("Connecting nets $2 and $1 is making a better match to net VSS", the
runset's own log), `startup` likewise. The tie is made at the top through
the core's collector rings — the top extraction has every NMOS bulk on
`$1` = `vss` — so this is a property of the hierarchy boundary, not an
open, and it is why the leaf reports are **committed but not cited**: a
standalone leaf compare cannot match, and a list citation is `met` only if
every member is. `core` fails for the four reasons above, not this one.

### The native-card diagnostic (`top-native.json`, uncited)

#9437's conversion gap is measured away rather than argued around. The
runset's reader turns only `M`, `C`, `R`, `Q`, `L` and `D` cards into
devices, so one report compares the layout with the item-1 netlist written
in that dialect: `layout/lvs/native-reference.py` transliterates
`design/sg13cmos5l/netlist/bandgap_top.spice` into
`layout/lvs/reference/bandgap_top.native.spice`, and
`requests/top-native.json` is `requests/top.json` with that file as its
reference. The script computes nothing. It makes the top block live, drops
the `X` of the five device classes' cards, spells each `pnpMPA` area and
perimeter as the PDK's extracted netlist does (`a=2p p=6u`), and refuses
anything else, so a card it does not recognise cannot reach LVS as a call the
reader drops without a finding. The stream, the runset (`sha256:0d91cb6e…`),
the engine and the pin (`klt` 0.10.0, KLayout 0.30.12) are `top.json`'s own.

| Reference, all on the committed stream `eeebb281…` | Devices | Findings | Resistors |
|---|---|---|---|
| Migrated cards, native dialect — **`top-native.json`** | 16 / 20 / 20 | 14 | **R1 `18`/`X1.1`, R2 `19`/`X1.2`, RPU `20`/`X3.PU` paired, `w l ps b m` identical on both sides** |
| Straight-bar cards (`a29624d3…`), native dialect | 15 / 20 / 20 | 22 | 6 × `device.unmatched` |
| Migrated cards with R1's `l` moved 1 nm (38.029 µm) | 15 / 20 / 20 | 19 | R1 and RPU unmatched |

The first row is the committed report. Each paired resistor carries
`device.connectivity`, not `device.unmatched`: the parameters are equal and
the terminal nets differ, which is #290 (`sub!` on the reference against
`vss` on the layout). The two controls were scratch runs and are held by
`sim/tests/test-lvs-resistor-pairing.sh` as reduced fixtures; that suite
re-reads the committed reports on every push, and the third row is what makes
"equal parameters" a measurement: one nanometre of `l` breaks the pair.

Two consequences. Item 4 stays `unmet` on #9437, #9438 and #290, and the
manifest keeps citing `top.json` alone. And the diagnostic has a retirement
condition: a pinned klt that pairs the resistors on `top.json` makes the
suite's "six rows" check fail, and `top-native.json`, its request and
`reference/` go together. Measured 2026-12-10: klt `0.10.1.dev1673` (the
unreleased fix for #9437) runs `requests/top.json` to this same report —
the same three pairs, the same 14 findings — with no native reference at all.

### What a `match` needs, measured

Each row adds one fix to the one above, on scratch copies of the committed
stream, through `klt lvs` 0.10.0 (`native-reference.py`'s output stands in
for #9437; the resistor cards as migrated; the body terminal on `vss` for
#290; the port texts copied to 8/25 for #9438):

| Reference / stream | Circuit pair | `klt lvs` |
|---|---|---|
| Straight-bar cards, native dialect | 14 MOS + Q1 matched; resistors unpaired | `mismatch` |
| + resistor cards as migrated (0027) — `top-native.json` | every device paired, resistor parameters equal | `mismatch`: `X1.SUB!`, `X3.SUB!` have no counterpart |
| + resistor body on `vss` | **`Match`**, 20/20 devices, 13/13 nets | `mismatch`: 3 × `port.name_mismatch` |
| + port texts on 8/25 | `Match` | **`match`**, 3/3 pins |

Four causes, each necessary, jointly sufficient. The second is removed by
0027; the other three are not removed here, and the table says what the
issue's "once matching" criterion is waiting on.

## Regenerate and check

From the repo root, on a host with the pinned PDK (`sim/env.sh` resolves it
and refuses any other revision):

```
layout/lvs/run-lvs.sh          # klt lvs --check on each report: 0 fresh, 3 drifted, 4 input unavailable
layout/lvs/run-lvs.sh --run    # regenerate the five reports: 0 all match, 3 otherwise (reports written)
```

`--run` feeds each request under `requests/` to `klt lvs -` from the repo
root with `--expect-deck-hash`, so every path a report echoes is
repo-scoped and a runset bump fails the run instead of re-scoring it. For
the diagnostic it first rewrites `reference/` from the committed netlist, and
`--check` reports that report drifted when the committed reference is no
longer what the script writes. The reports are the "latest LVS report" and
are overwritten in place, like the `drc.json` beside each cell. The manifest
cites `top.json` with the top GDS hash as `content_hash` — the stream items
2 and 3 cite — so a layout or netlist change re-hashes it stale under `klt
signoff` and in `.github/workflows/signoff.yml` without the PDK; the
`$PDK_ROOT/…` runset token is re-resolved wherever a PDK is installed and
left alone where none is (the committed record is byte-identical either
way, checked).

## Not claimed

- That the layout is LVS-clean. Item 4 is `unmet` on the evidence above.
- That any port is verified: until klayout-tools#9438, `counts.pins.matched`
  is 0 by construction.
- That the leaf reports are defects. They are the hierarchy boundary stated
  above, kept so the per-cell record the issue asked for exists.
