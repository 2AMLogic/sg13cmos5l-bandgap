# layout

Layout generators and committed GDS for the SG13CMOS5L cells, migrated from
`2AMLogic/sg13g2-bandgap` at `52535387e6ccf0a89f6490901a9abb2b78144176` by
[decision record 0007](../spec/decision-records/0007-migrate-sg13cmos5l-layout.md).
Files are byte-for-byte the source's, unedited; the record lists each blob.

| Path | Role |
|---|---|
| `_klayout_builder_base.py`, `common_sg13cmos5l.py` | shared drawing helpers (imported by every generator) |
| `serpentine.py` | the PDK-convention serpentine plan and core geometry for the folded poly resistors (issue #286, pure Python) |
| `sg13cmos5l-bandgap_{core,amp,startup}/generate.py` + `.gds` | leaf cells |
| `sg13cmos5l-bandgap_top/generate.py` + `.gds` | assembly: instantiates the three leaf GDS and draws the inter-cell routing |
| `area.json` | `klt stats` envelope of the top GDS (layout-derived area, see below) |

## SG13CMOS5L layer numbers

Every GDS `(layer, datatype)` pair the generators draw is defined once, as the
`L_*` constant block and `LAYER_NAMES` mapping in
[`common_sg13cmos5l.py`](common_sg13cmos5l.py), and every ERC/DRC/LVS artifact
in this repo is graded against these numbers. Each pair was read from the resolved
CMOS5L technology's own layer-properties file
(`ihp-sg13cmos5l/libs.tech/klayout/tech/sg13cmos5l.lyp`, IHP release v0.2.0
as installed at `~/share/pdk/ihp-sg13cmos5l`) — not copied from SG13G2's
table and not assumed identical to it.
The 15 entries of `LAYER_NAMES`:

| `L_*` constant | Name (`LAYER_NAMES`) | GDS layer/datatype |
|---|---|---|
| `L_ACTIV` | Activ.drawing | 1/0 |
| `L_GATPOLY` | GatPoly.drawing | 5/0 |
| `L_CONT` | Cont.drawing | 6/0 |
| `L_NSD` | nSD.drawing | 7/0 |
| `L_METAL1` | Metal1.drawing | 8/0 |
| `L_METAL1_PIN` | Metal1.pin | 8/2 |
| `L_METAL1_TEXT` | Metal1.text | 8/25 |
| `L_PSD` | pSD.drawing | 14/0 |
| `L_SALBLOCK` | SalBlock.drawing | 28/0 |
| `L_NWELL` | NWell.drawing | 31/0 |
| `L_NWELL_PIN` | NWell.pin | 31/2 |
| `L_THICKGATEOX` | ThickGateOx.drawing | 44/0 |
| `L_TEXT` | TEXT.drawing | 63/0 |
| `L_EXTBLOCK` | EXTBlock.drawing | 111/0 |
| `L_POLYRES` | PolyRes.drawing | 128/0 |

`Metal1.pin` (8/2) carries net-name text only, never geometry: `klt`'s curated
`sg13cmos5l` extraction deck reads net names from it. `Metal1.text` (8/25)
carries text only too, and since issue #36 three texts in all: the top cell's
own `vdd`, `vss` and `vref` ports, at the points of their 8/2 labels, because
the PDK's own KLayout LVS runset reads net names from 8/25 alone
(`metal1_text = labels(8, 25)`) and reads nothing from 8/2 — the pair the
SG13G2 layout labels every net on, narrowed here to the ports the runset's
strict-port compare must see (`Builder.port_label`, decision record
[`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)).
`NWell.pin` (31/2) is the
deck's well label layer, but this layout deliberately draws nothing on it:
since the base ring's own `Cont` rows (issue #170, decision record
[0022](../spec/decision-records/0022-pnpmpa-base-tie-contacts.md)) connect each
`pnpMPA` base well, through the ring's n+ `Activ` and its Metal1, to the
base-ring net label without any well text (`common_sg13cmos5l.py:606-616`).
The #240 `nSD` marker ring that used to be cited here is gone.

## Regenerate

The generators use only `klayout.db`: no PDK checkout and no files outside
`layout/` are read. Run from the repo root, leaves first (the top reads their
GDS):

```
for c in core amp startup top; do
  uv run --with klayout python3 layout/sg13cmos5l-bandgap_$c/generate.py
done
```

GDS write timestamps are disabled, so output is byte-stable: a rerun at the
source commit's generators reproduced all four committed streams
byte-for-byte (checked with `cmp`, klayout 0.30.12). Run `git diff` after.

## Evidence

T1 item 2 cites `evidence/item2.json`, bound to the top GDS
(`sha256:e29b7caedca8…`) with a regeneration claim. klayout-tools 0.8.0 has no
verb that emits an item-2 envelope (`klt signoff --attest` covers items 1, 9
and 10), so `attest/make-item2-envelope.py` writes it. The script reruns the
four generators itself in a temp copy of `layout/` and hashes that fresh top
stream as `regenerated_hash`; `content_hash` is the committed stream. A stale
committed stream gives differing hashes (the grader's `stale_artifact`).
`python3 -I attest/make-item2-envelope.py --check` rebuilds the envelope and
compares it with `evidence/item2.json` without writing (`signoff.yml` runs it;
it needs only `klayout`). After regenerating, rerun the script without
`--check`, update the cited `content_hash` in the manifest, and regenerate the signoff
record (`manifests/README.md`).

The current envelope is [0022](../spec/decision-records/0022-pnpmpa-base-tie-contacts.md)'s
regeneration (#170's base-tie repair: base-ring contacts added, the ten PNP
`nSD` markers removed). The committed stream is the repaired one, its rerun
verified byte-identical with `cmp`, and the item-2/item-3 hashes and the
signoff record refreshed in the same change — items 2 and 3 both remain
`met`. Superseded stream of record: `sha256:4e4e4f85fa08…` (item 2 committed
at `33249ff` / PR #41, item 3 at `fce5dca` / PR #44; both cited by 0022).

Issue #177 (PR #183) regenerated the streams once more: the `pnpMPA` collector ring's
bottom `Cont` row now stops `CNT_B` short of the side columns, as #170's follow-up
already did for the base ring, so no L-shaped `ContBar`-class polygons remain in the
collector ring. That top stream was `sha256:7222dd7e542cd…` (rerun byte-identical),
DRC clean on `core` and `top` at klayout 0.30.12, and the item-2/item-3 hashes, the
item-7 `klt pex` extraction and the signoff record were refreshed in the same change.
The 0022 stream `sha256:7f6e35d5fa145…` is preserved at
`sim/pex-bandgap-top/superseded/7f6e35d5fa14-bandgap_top.gds`.

Issue #286 ([decision record 0026](../spec/decision-records/0026-pdk-serpentine-fold-convention.md))
regenerated them once more: the three folded poly resistors are drawn in the PDK's own
serpentine convention ([`serpentine.py`](serpentine.py)), so the `(w, l, b, ps)` the PDK
LVS runset measures off them reproduce the schematic's `l` under the compact model —
#173's fold over-valued them by 5.0 / 12.7 / 2.4 % on that path. Only the legs'
y-geometry moved; every terminal and the top assembly's routing are unchanged. The
committed top stream is `sha256:eeebb2819201…` (rerun byte-identical at klayout
0.30.14), DRC is clean on `core`, `startup` and `top` (`klayout-tools==0.8.0`,
`klayout==0.30.12`), the item-2/item-3 hashes and the item-7 extraction of record were
refreshed in the same change, and the `7222dd7e…` stream is preserved at
`sim/pex-bandgap-top/superseded/7222dd7e542c-bandgap_top.gds`.

Issue #36 ([decision record 0029](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md))
changed the top stream once more, by three texts only: the top's `vdd`, `vss`
and `vref` ports are named on `Metal1.text` (8/25) beside their `Metal1.pin`
labels, at the same points on Metal1 the assembly already draws, so the PDK's
own LVS runset can pair them. Flattened and merged, every layer the `eeebb281…`
stream draws is identical in the new one; the three leaf streams are
byte-unchanged (`fd430fca…`, `f277d985…`, `485a63ec…`). The committed top
stream is `sha256:c5e5000437a3…` (rerun byte-identical at klayout 0.30.14),
the item-2/3/4/11 hashes and the signoff record were refreshed in the same
change at `klayout-tools==0.10.9`, and `eeebb281…` is preserved at
`sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds` for the LVS
diagnostics and the item-7 evidence, which extract to the same circuit.

Issue #343 ([decision record 0030](../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md))
regenerated all four streams to clear the [maximal-runset findings](drc-maximal/README.md):
resistor heads and masks, well ties, Q2 pitch, and the serpentine on the 5 nm grid with
restated R1/R2/RPU cards. The circuit's devices and nets are unchanged; the resistor
`(l, b, ps)` and the layout parasitics are not, so the extraction and simulations were
re-run. The top stream is `sha256:e29b7caedca8…`. Sections below that name `c5e50004…` for a
measurement describe the stream it was taken on.

## Assembled-top area (layout-derived, not simulated)

From `klt stats` on `sg13cmos5l-bandgap_top.gds`, top cell
`sg13cmos5l_bandgap_top` (`area.json`):

- Bounding box: 248.0 × 134.467 µm = **33 347.8 µm²** (the cell footprint; the
  Area row of `spec/target-spec.md` is "whole `bandgap_top` cell"). 248.0 ×
  135.514 µm = 33 607.5 µm² through #177; #286's redraw of the folded resistors
  brought `startup`'s top down 1.05 µm (RPU's core is 43.657 µm tall against
  43.704).
- Drawn area, all layers, overlaps unioned: 21 059.64 µm²
  (raw sum 21 159.00 µm²; 21 153.10 / 21 252.47 µm² on the #177 stream — the
  PDK-convention serpentine draws the same model value in 0.7 % less conductor
  area — and 21 177.44 / 21 279.96 on the pre-0022 stream: the ten removed `nSD`
  rings outweigh the widened base walls).

This gives the number only; no budget is set, and the Area row stays
`target-only`. #36's three port texts move none of it: `klt stats` 0.10.9
reproduces every figure on the committed stream and now records its
provenance beside them. The top stream is LVS-clean ([`lvs/`](lvs/README.md));
the three leaves are not claimed to be.

## Extraction (T1 item 7)

The `top` stream extracts, under the same pinned deck, into a
parasitic-annotated netlist with a clean `parasitic_integrity` result (13 nets,
0 findings) and fully biased device bodies — committed with its `klt pex`
envelope under [`sim/pex-bandgap-top/`](../sim/pex-bandgap-top/README.md).
The extraction of record and the five deltas are measured on the pre-#36
stream `eeebb281…`, preserved at `sim/pex-bandgap-top/superseded/`: the three
port texts #36 added leave the extracted netlist the same circuit, measured
card for card ([0029](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)
§6), and the records name the preserved copy.
[0022](../spec/decision-records/0022-pnpmpa-base-tie-contacts.md)'s
regeneration forced a fresh extract-only run on the repaired stream (the
record pins the layout hash); the delta/measurement half stays #32's.

What it does **not** yield is a post-layout figure for any spec row. The curated
`sg13cmos5l` extraction deck declares no bipolar device class, so the core's
three `pnpMPA` devices are absent from the extracted netlist (17 devices against
the design's 20 cards / 27 units; every MOS and both poly-resistor flavours match
card-for-card), and a schematic-vs-extracted delta against it would compare two
different circuits. Filed upstream as
[klayout-tools#5477](https://github.com/2AMLogic/klayout-tools/issues/5477);
decision record
[`0012`](../spec/decision-records/0012-post-layout-pex-extraction-gap.md). This
is the same deck-coverage gap the generators' own docstrings describe for LVS —
confirmed upstream as klayout-tools#4927 (closed) — reaching extraction, where
`klt lvs`'s runset-engine escape hatch has no counterpart. On the repaired
stream that escape hatch itself now derives the full `pnpMPA` inventory with
every base terminal on one shared `vss` net
([0022](../spec/decision-records/0022-pnpmpa-base-tie-contacts.md),
[measurement](../measurements/2026-11-pnpmpa-base-tie-repair/README.md)) —
0018's runset disclosure has lapsed for this stream; the curated-deck gap
0012 records has not moved.

## ERC (T1 item 11)

`klt erc` (`klayout-tools==0.10.9`, klayout 0.30.14) with
[`sg13cmos5l-bandgap_top/erc-supply-spec.json`](sg13cmos5l-bandgap_top/erc-supply-spec.json)
and `--deck sg13cmos5l`, on the committed `top` stream `sha256:c5e5000437a3…`:
`erc_status: "clean"`, zero findings, `vdd` and `vss` each one island of one.
The report is committed beside the spec as `erc_report.json`
(`sg13cmos5l-bandgap_top/erc_report.json`) and cited under item 11 beside
item 4's `lvs/top.json`, both bound to that stream hash; `klt signoff` 0.10.9
grades item 11 **`met`**. Freshness, run from the repo root — the report's
paths are repo-scoped: `klt erc --check layout/sg13cmos5l-bandgap_top/erc_report.json`
(re-hashes the stream, the spec and the deck: `match`) and the same with
`--rerun` (replays the run and diffs the verdict-bearing fields: `match`).
Decision record [`0020`](../spec/decision-records/0020-migrate-erc-supply-spec.md)
migrates the spec from the pinned source and splits the ties per population;
[`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)
is the run of record and the three changes below. `sim/tests/test-erc-supply-spec.sh`
holds the committed spec and report to every statement in this section,
offline.

**What the run needs, and why each is load-bearing (0029 §4–5, measured).**

- `--deck sg13cmos5l`. The curated deck declares the `nbulay` isolation layer,
  so the substrate path between the two supplies is *evaluated*:
  `erc.supply_short.substrate` is in `erc_coverage.checked`, not asserted
  (`checked_by_assertion: []`), and `provenance.substrate_bodies` names
  `vsubs` reached by `substrate_tap_vss` alone beside the twelve drawn wells —
  no supply reaches the body the other one taps. Run without the deck, the
  same spec and stream grade `erc_status: clean` too, but disclose
  `erc.supply_short` as `inapplicable` / `substrate_isolation_undecidable`,
  and `klt signoff` renders item 11 `unmet` with that reason. The deck also
  carves the `rppd` and `rhigh` `GatPoly` bodies out of the gate role
  (`provenance.devices`, `source: "deck"`), so the poly resistors are read as
  devices, never as wires.
- `through: "Cont"` on every `ties[]` entry: a tap reaches `Metal1` only
  through a drawn `Cont` that lands on both. Without it the join is plan-view
  overlap, and on this stream ten `Metal1` shapes cross a collector ring's
  diffusion with no contact into it — the three emitters' escape routes
  (`e2` over eight rings, `e3`, `sns1`), 0.105 µm² each. The substrate entry's
  tap then welded the emitter nets into the `vss` cluster of the tie graph and
  **no tie population could report a missing contact** (first column below).
  Filed generically as
  [klayout-tools#10103](https://github.com/2AMLogic/klayout-tools/issues/10103).
- `tap_requires: ["6/0"]` on the `pnpMPA` base-well tie: the tap is a `Cont`
  on `Activ` in the well, the form [0022](../spec/decision-records/0022-pnpmpa-base-tie-contacts.md)'s
  measurement graded. Through 0020 the entry keyed on the #240 `nSD` marker
  the repaired stream no longer draws, and reported ten "no tap contact
  drawn" findings on it — the marker-only form having passed the known-bad
  superseded stream precisely because a marker without a contact grades
  nothing.

**Negative controls** (0029 §5; scratch copies under `/tmp`, `klt erc` 0.10.9
with `--deck sg13cmos5l`, nothing written to the checkout):

| Stream | overlap join | `through: "Cont"` |
|---|---|---|
| `c5e50004…` | clean | **clean** |
| superseded `4e4e4f85fa08…` (0022's contact-less stream) | clean | **10 × `erc.missing_tie` on `pnp_base_well_tap_vss`** |
| committed, 240 base-ring contacts deleted | clean | **10 × `pnp_base_well_tap_vss`** |
| committed, 480 collector-ring contacts deleted | clean | **1 × `substrate_tap_vss`** |
| committed, 2 MOS well-tap contacts deleted | clean | **2 × `nwell_tap_vdd`** |
| committed, `vdd` bus severed between two risers | 1 × `erc.unconnected_net` | **1 × `erc.unconnected_net`**, `vdd` 2 islands of 1 |

The spec's `ties[]` declares the three well populations separately, every
tap in boolean form and joined through its contact:

- `nwell_tap_vdd` — the two MOS shared wells (selected by
  `well_requires: ["5/0"]`, the only `NWell` islands carrying gates), each
  tied by its `nSD`-covered `Activ` tap island through `Cont` to `Metal1` and
  the `vdd` rail.
- `pnp_base_well_tap_vss` — the ten `pnpMPA` base wells (the gate-free
  complement, `well_excludes: ["5/0"]`), tied by the `Cont` on each base
  ring's n+ `Activ` to the `Metal1` base ring labelled `vss`.
- `substrate_tap_vss` — the native p-substrate (`well_layer: null`,
  `well_complement_of: ["31/0"]`: top-cell extent minus the merged n-well
  union), tied by the ten `pSD`-covered collector rings outside every well
  (10 polygons, 75.74 µm², 48 contacts each) through `Cont` to a `Metal1`
  ring labelled `vss`.

Coverage, quoted from the committed report: `erc_coverage.checked` carries
the three `erc.missing_tie:["…"]` identities, `erc.supply_short`,
`erc.supply_short.substrate` and both `erc.net_connectivity` identities;
`skipped`, `inapplicable` and `checked_by_assertion` are empty;
`checked_by_well_assertion` names `substrate_tap_vss` alone — the weaker
provenance a region with no drawn layer carries, stated in the report itself
(`well_selection_coverage`: every drawn `31/0` shape is graded by exactly one
well entry, `uncovered_fraction: 0.0`).
`layers_in_stream_without_declaration` is `["8/25", "63/0"]` under the deck,
which narrows the list to the routing stack (`provenance.deck`:
`sg13cmos5l`, `sha256:fabcfa52…`); without the deck it is the unfiltered
`["8/25", "28/0", "44/0", "63/0", "111/0", "128/0"]`. `8/25` is new since #36
(the three port texts); `63/0` is the annotation layer, and `28/0`, `44/0`,
`111/0`, `128/0` are the resistor and marker layers outside the ERC model, as
through 0020. Finding attribution for 0020's baseline is unchanged: the ten findings
the unedited source spec produced were a spec declaration gap, not a layout
defect and not a tool gap. The LVS supply pairing is item 4's
[`lvs/top.json`](lvs/README.md): `vdd`/`VDD` and `vss`/`VSS` paired by name.

## DRC (T1 item 3)

`klt drc --deck sg13cmos5l` (`klayout-tools==0.10.9`, klayout 0.30.14, deck
content hash `sha256:fabcfa5293acf50dcf62c6212dc74ad5af1a0830143e93a93615b0a19a63690d`)
is `status: clean`, 0 violations, on each committed stream. All four reports
were re-run at that release with #36 (the pin moved from 0.8.0, whose deck
hashed `sha256:5a43b8eb…`; the deck scope and the rules checked are the same,
the leaf streams are unchanged). Reports sit beside their cell as `drc.json`
(`amp`, `core`, `startup`, `top`); the `top` report is the one cited by
`manifests/sg13cmos5l-bandgap.json` for item 3. Freshness:
`klt drc --check layout/<cell>/drc.json` — `match` on all four.

"Clean" is measured inside a starter-grade deck, quoted verbatim from the
`top` report's `coverage` block:

- `layers_in_stream_without_rules`: ["8/2", "8/25", "28/0", "44/0", "63/0", "111/0", "128/0"]
- `rules_skipped`: ["metal1.enclosing.via1.1", "metal2.enclosing.via1.1", "metal2.enclosing.via2.1", "metal2.space.1", "metal2.width.1", "metal3.enclosing.via2.1", "metal3.enclosing.via3.1", "metal3.space.1", "metal3.width.1", "metal4.enclosing.topvia1.1", "metal4.enclosing.via3.1", "metal4.space.1", "metal4.width.1", "topmetal1.enclosing.topvia1.1", "topmetal1.space.1", "topmetal1.width.1", "topvia1.space.1", "topvia1.width.1", "via1.space.1", "via1.width.1", "via2.space.1", "via2.width.1", "via3.space.1", "via3.width.1"]
- `deck_scope`: ["5.1 NWell", "5.16 Metal1", "5.17 Metaln", "5.19 Via1", "5.20 Vian", "5.21 TopVia1", "5.22 TopMetal1", "5.5 Activ", "5.8 GatPoly", "Via1 upper-landing containment (curated)", "Via2 upper-landing containment (curated)", "Via3 upper-landing containment (curated)"]

Every rule in `rules_skipped` is reported as `inapplicable` with reason
`no_applicable_geometry` (`coverage.inapplicable`): the layout draws no
Metal2+ or via geometry, so those rules had nothing to check. Rule-free
drawn layers (`8/2`, `8/25`, `28/0`, `44/0`, `63/0`, `111/0`, `128/0`) are not
checked at all — the two label layers carry text only. This is a deck coverage
limit, not a waiver.

The [supplemental maximal DRC audit](drc-maximal/README.md) records the native PDK
findings on these same four streams, including the leaf-to-assembly comparison
and the short-extension control.

## LVS (T1 item 4)

`klt lvs` with `"engine": "klayout-runset"` — the PDK's own runset, since the
curated deck declares no `pnpMPA` class — on each committed cell against its
item-1 netlist, at `klayout-tools==0.10.9`; requests, reports and their
account are in [`lvs/`](lvs/README.md). The top report, `lvs/top.json`, is
**`match`**: 20 of 20 devices, 13 of 13 nets and 3 of 3 pins, `vdd`, `vss`
and `vref` each paired by name, zero findings, `power_connectivity`
`unchecked` (does not apply, not `mismatch`). T1 item 4 grades **`met`** on
it, and item 11 cites it beside the ERC report for its LVS half. Three things
carry it, none of them an edit to a netlist or a report: the 0.10.9 release,
which converts the reference with native cards (klayout-tools#9448); the top's
three port texts on the runset's `Metal1.text` layer (klayout-tools#9438,
decision record [`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md));
and the staged reference decision record
[`0028`](../spec/decision-records/0028-lvs-reference-substrate-tie.md) derives
at run time with the three resistor bodies tied to `vss` (issue #290), on the
restated resistor cards of decision record
[`0027`](../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)
(issue #291). `layout/lvs/run-lvs.sh` stages that reference and checks the
four routine reports. The three leaf reports stay `mismatch` on their
hierarchy boundary and are committed but not cited.
