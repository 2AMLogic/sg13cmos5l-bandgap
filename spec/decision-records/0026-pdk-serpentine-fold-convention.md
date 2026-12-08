# 0026: The folded poly resistors are drawn in the PDK's own serpentine convention — the runset-measured parameters reproduce the schematic's `l` under the compact model

- **Status**: ratified, effective when the PR for issue #286 merges
- **Date**: 2026-12-08
- **Decided by**: Loom Builder agent, issue #286 (resolves the finding of
  [`0025`](0025-item7-pex-delta-via-pdk-runset.md) §4; narrows the fold
  [`0007`](0007-migrate-sg13cmos5l-layout.md) migrated, which drew the
  construction issue #173 introduced)
- **Numbering note**: 0024 is claimed by the in-flight PR #95 (issue #26) on its
  own branch, as [`0025`](0025-item7-pex-delta-via-pdk-runset.md) records; this
  record takes the next free number. The gap is permanent and correct.

## Context

[`0025`](0025-item7-pex-delta-via-pdk-runset.md) §4 measured item 7's post-layout
delta on the committed stream (`sha256:7222dd7e542c…`) and found the temperature
compensation gone: `tc_box` 117.0 … 129.5 ppm/°C (15/15 fail, < 50 ratified),
`tc_endpoint` 116.6 … 129.0 (15/15 fail), closed-loop `vref` 1.16518 V against
1.19696 V on the schematic leg (−2.66 % at typ / 3.30 V / 27 °C), `iq` −10.2 …
−10.7 %. **SIMULATED**, both legs over the item-5 grids, `klt` 0.10.0, PDK pin
`f7bca326…`, batch fleet.

The runset measured the three serpentine resistors as R1 `rppd w=2u l=40.055u
b=15 ps=0.408u`, R2 `rppd w=2u l=13.85u b=5 ps=0.4u`, RPU `rhigh w=1u l=43.704u
b=31 ps=0.412u`, and the PDK compact model values a fold as
`leff = (b+1)·l + (2/κ·w_eff + ps)·b`, κ = 1.85: **+5.0 % / +12.7 % / +2.4 %** in
`leff` against the schematic's straight-bar cards (`b=0`, `l` = 647.0 / 85.1 /
1411.3 µm). R1/R2 is the ΔV_BE gain ratio, so the PTAT term falls against the
CTAT V_BE — the −2.66 % and the 34 → 124 ppm/°C. Issue #286 asked which side to
change: the drawing, the leg length, or the extracted cards.

Three PDK sources decide it, all read at the pin before any design work:

1. **The PCells** (`libs.tech/klayout/python/sg13cmos5l_pycell_lib/ihp/rppd_code.py`
   and `rhigh_code.py`, byte-identical in their body loop): every stripe is drawn
   `l` long over the **same** span — the loop resets `ypos1` to the previous
   stripe's own end — and each bend ("res bend") is a separate `(2w + ps) × w`
   box placed *beyond* that span: above the top end for an even link index, below
   the bottom end for an odd one. The corner squares belong to the link, not to
   `l`. The PCell's own R label (`utility_functions.CbResCalc`) is computed from
   that `l` as `l·(b+1) + (2/κ·w + ps)·b`.
2. **The LVS runset** (`tech/lvs/rule_decks/custom_extractor.lvs`,
   `GeneralNTerminalExtractor.calc_res_params`, with the layer derivations in
   `res_derivations.lvs`): `w` is the length of the body edge a terminal head
   shares with the body; `l` is the **shortest** merged-polygon edge that meets a
   port edge, **plus `w` once `b > 0`**; `b` is the number of the body's corners
   not touching a port, over four; `ps` is the body's smallest notch.
3. **The compact model** (`libs.tech/ngspice/models/resistors_mod.lib`, `rppd`
   and `rhigh` alike): `kappa = 1.85`, `leff = (b+1)*l + (2/kappa*weff + ps)*b`,
   `weff = w + dw_*_par` (0 in every `stat` section).

### Measured, not inferred

Nine probe resistors were drawn with the repo's own layer stack, heads and
contacts and run through the pinned runset (`klayout -b -r sg13cmos5l.lvs`,
KLayout 0.30.12), the derived layers re-read per device with the runset's own
booleans:

| Probe | Construction | `w` | shortest port edge → reported `l` | `b` | `ps` |
|---|---|---|---|---|---|
| 16 legs, h = 40.055, g = 0.408 | #173's (links inside the legs' span) | 2.0 | 38.055 → **40.055 = h** | 15 | 0.408 |
| 6 legs, h = 13.85, g = 0.4 | #173's | 2.0 | 11.85 → **13.85 = h** | 5 | 0.4 |
| straight bar, l = 647 | — | 2.0 | **647.0** | 0 | — |
| 16 stripes, l_s = 36.028, ps = 0.408 | PCell's | 2.0 | 36.028 → **38.028 = l_s + w** | 15 | 0.408 |
| 6 stripes, l_s = 10.048, ps = 0.4 | PCell's | 2.0 | 10.048 → **12.048 = l_s + w** | 5 | 0.4 |
| 3 stripes, l_s = 30 | PCell's | 2.0 | 30 → **32 = l_s + w** | 2 | 0.4 |
| 5 stripes, l_s = 20 | PCell's | 2.0 | 20 → **22 = l_s + w** | 4 | 0.4 |
| 2 stripes, l_s = 60 | PCell's | 2.0 | 60 → **62 = l_s + w** | 1 | 0.4 |

The first two rows reproduce the extraction of record to the digit, which
confirms the issue's reading: on #173's fold the runset's `l` **is** the full leg
height, corner squares included, and the model's bend term counts them again.
The PCell rows establish the one fact the curation did not have: for the PCell's
own geometry the runset reports `l = l_s + w` — its `length + width` step — at
every parity, so the Curator's formula `leff = (b+1)·l_leg + (2/κ·w_eff + ps)·b`
is off by `(b+1)·w`. The arithmetic below uses the measured rule.

The PCell's own `CbResCalc` label uses `l_s` where the runset-fed model uses
`l_s + w`, so a PCell-drawn serpentine's label and its LVS-extracted card
disagree by `(b+1)·w / leff` (5.0 % for R1's shape). That is an inconsistency
inside the PDK (IHP-Open-PDK at `f7bca326…`), between two of its own
artefacts; which one matches silicon is not knowable from this repo. What the
post-layout simulation consumes is the runset-fed model, and that is the path
this record targets.

## Decision

### 1. The fold is the PCell's construction, sized so the reported parameters reproduce the nominal

`_draw_poly_res` draws what `rppd_code.py` draws: `legs` vertical stripes, all
spanning `[y0, y0 + l_s]` at `x in [x0 + i·pitch, +w]`, joined by `w`-thick links
that alternate beyond the top end (even `i`) and beyond the bottom end (odd `i`),
each spanning `[x_i, x_{i+1} + w]`. The runset will report `w`, `l = l_s + w`,
`b = legs − 1`, `ps = gap`, so `l_s` is chosen to make the model's `leff` the
schematic's `l`:

```
legs · (l_s + w) + (legs − 1) · (2/κ·w + ps)  =  l_nominal
l_s = ( l_nominal − (legs − 1) · (2/κ·w + ps) ) / legs − w
```

`l_s` is rounded to whole nanometres (the layout's database unit); `2/κ·w` is not
a round number, so the residual is reported rather than hidden (`leff_rel_err`
in the plan, asserted ≤ 0.1 % by the test, §4).

**The x-footprint is #173's, unchanged.** The gap keeps the rule
`_klayout_builder_base.fold_plan` applied (the smallest gap at or above 0.4 µm
that divides the nominal into whole-nanometre legs: 0.408 / 0.400 / 0.412 µm),
so pitch, width and both terminals' x are exactly where #173 put them and the
top assembly's routing is untouched. Only the legs' y-geometry moved:

| Resistor | #173's fold (w × h, gap) | This record (w × l_s, ps) | Core y-extent | End B |
|---|---|---|---|---|
| R1 (`rppd`, 2u × 647.0u, 16 legs) | 38.12 × 40.055, 0.408 | 38.12 × 36.028, 0.408 | 40.028 (l_s + 2w) | bottom row, x unchanged |
| R2 (`rppd`, 2u × 85.1u, 6 legs) | 14.0 × 13.85, 0.4 | 14.0 × 10.048, 0.4 | 14.048 | bottom row, x unchanged |
| RPU (`rhigh`, 1u × 1411.3u, 32 legs) | 44.772 × 43.704, 0.412 | 44.772 × 41.657, 0.412 | 43.657 | bottom row, x unchanged |

The terminal heads, contacts and Metal1 pads are unchanged; the bottom links now
reach `w` below `y0` beside them, 0.3 µm clear of each head's GatPoly overhang.

### 2. Where it lives

`layout/serpentine.py` (new, pure Python, no `klayout` import): the plan
(`serpentine_plan`), the model (`model_leff_um`), the core geometry
(`serpentine_core_geometry`) and a pure-Python replica of the runset's two
geometry-reading steps (`runset_res_params`), validated against the probe rows
above. `layout/common_sg13cmos5l.py::_draw_poly_res` calls it and no longer calls
`_klayout_builder_base.fold_plan` / `poly_res_core_geometry`, which stay as the
SG13G2-shared construction ([`0007`](0007-migrate-sg13cmos5l-layout.md)) and are
not edited: the SG13G2 port has the same finding and is that repo's to change
(§Consequences).

### 3. Measured on the regenerated stream

Regenerated at `klayout` 0.30.14 (`amp` byte-identical; `core`, `startup`, `top`
changed), top stream `sha256:eeebb2819201…`. Extraction of record
`20261208T004239Z-bffb6a1` (`sim/pex-run.sh`, exit 0, 20 cards / 27 units,
`parasitics_carried: true`, `params_not_carried: {}`):

| Resistor | Schematic card | Extracted card | `leff = (b+1)·l + (2/κ·w + ps)·b` | vs nominal |
|---|---|---|---|---|
| R1 | `w=2u l=647.0u b=0` | `w=2u l=38.028u b=15 ps=0.408u` | 647.0004 µm | **+0.00007 %** |
| R2 | `w=2u l=85.1u b=0` | `w=2u l=12.048u b=5 ps=0.4u` | 85.0988 µm | **−0.0014 %** |
| RPU | `w=1u l=1411.3u b=0` | `w=1u l=42.657u b=31 ps=0.412u` | 1411.3095 µm | **+0.0007 %** |

Against the superseded cards (`l` = 40.055 / 13.85 / 43.704) the same arithmetic
gives +5.0 / +12.7 / +2.4 %, as #286 stated.

### 4. What verifies it

- **Items 2 and 3 re-attested.** `python3 -I attest/make-item2-envelope.py --check`
  passes (the rerun reproduces the committed stream byte for byte) and the
  manifest's item-2/3 `content_hash` moved to `eeebb281…`. `klt drc --deck
  sg13cmos5l` (`klayout-tools==0.8.0`, `klayout==0.30.12`) is `clean`, 0
  violations, on `core`, `startup` and `top`. `klt erc` on the production spec
  reports the same ten `erc.missing_tie` findings as on the superseded stream —
  the spec-declaration gap `layout/README.md` attributes to #167 — and nothing
  new.
- **A new offline suite**, `sim/tests/test-layout-serpentine.sh` (inventoried
  under item 10), needing only bash and python3: the plan and geometry for
  R1/R2/RPU and for leg counts 1, 2, 3, 5, 7; #173's construction as a known-bad
  control that fails by the measured +5.0 / +12.7 / +2.4 %; and the committed
  extraction of record's `rppd`/`rhigh` cards checked against the schematic
  cards, with the superseded #173-fold extraction as the effective-length
  negative control. Both comparisons require matching model/width group
  counts and one check each for R1, R2 and RPU. Both reject an RPU width of
  2 µm. The two-stripe case also checks the bounds of the single top link.
- **Area** (`klt stats`, `layout/area.json`): top bbox 248.0 × 134.467 µm =
  33 351.8 µm² (was 135.514 µm, 33 607.5 µm²); drawn area 21 159.00 µm² raw /
  21 059.64 µm² merged (was 21 252.47 / 21 153.10). The Area row stays
  `target-only`.

#### LVS on the base and regenerated streams

Ran `klt lvs` 0.10.0 with `engine: klayout-runset`, KLayout 0.30.12 and the
unmodified `ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs` from PDK
`f7bca32694fe3d58be0cc7d9df4b9f5db7161a14`. The layout top was
`sg13cmos5l_bandgap_top`. The reference was the committed
`design/sg13cmos5l/netlist/bandgap_top.spice`, identical on base and head.
Both streams returned `mismatch` (exit 3) with the top circuit present
only on the layout side. Selecting the reference top `bandgap_top` explicitly
gave the same result. The runset reader does not turn the simulator's
`XM`, `XQ` and `XR` subcircuit calls into its native device cards.

For a second pass, staged the reference with `cm5_stage_dut` from
`sim/runner-lib.sh`. In the scratch copy, removed the leading `X` from the
primitive `XM`, `XQ` and `XR` cards and wrote the existing PNP area and
perimeter expressions as `a=2p p=6u`. Then ran the same strict LVS request
against that copy, with reference top `sg13cmos5l_bandgap_top`. The two
reports had identical mismatch details and net correspondence.

| Stream | Committed schematic | Native-card diagnostic |
|---|---|---|
| Base `41ed4a5`, GDS `7222dd7e542c…` | `mismatch`, layout-only top | `mismatch`, 15/20 devices matched, 22 findings |
| Regenerated GDS `eeebb2819201…` | `mismatch`, layout-only top | `mismatch`, 15/20 devices matched, 22 findings |

The diagnostic left the three folded resistors unpaired on both sides of
both comparisons. On both streams it also reported two PNP connectivity
differences, 11 net findings (including the two schematic `SUB!` nets
without counterparts) and three reference-only pin findings. In the fresh
runset-emitted layout netlists, the device terminal lists were identical.
The only card differences were the three extracted resistor `l` values
in §3. The PEX records name the corresponding terminal nets
`vref/e3/vss` (R1), `sns2/e2/vss` (R2) and `vdd/det/vss` (RPU) on both
streams.

The clean LVS criterion remains open under [#29](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/29),
and T1 item 4 remains `unmet / no_evidence` in the signoff record. The
device inventory in §3 establishes device counts. The earlier curated
[extraction record](../../sim/pex-bandgap-top/records/20261123T211655Z-3e72491.json)
counts two `rppd` devices and zero `pnpMPA` devices.

### 5. The post-layout deltas: the TC rows pass again

The five item-7 deltas were re-run on the regenerated stream
(`sim/pex-delta-run.sh`, `klt pex --engine klayout-runset --deck sg13cmos5l
--flatten-schematic`, `--backend batch --wait-for-capacity 600`, `klt` 0.10.0, PDK
pin `f7bca326…`, commit `bffb6a1`): envelopes
`20261208T010819Z-bffb6a1.<bench>.json`, cited by the manifest for item 7. All
**SIMULATED**, both legs over the item-5 grids on the Spot batch fleet, models
staged from the pinned libraries on every leg:

| Row | Post-layout | Worst / range, extracted leg | Schematic leg, same grid | Before (#173's fold, 0025 §4) |
|---|---|---|---|---|
| `tc_box` | **pass 15/15** | **28.07 … 40.67 ppm/°C** (max at `bcs`/3.63 V) | 29.14 … 39.19 | **fail 15/15**, 117.0 … 129.5 |
| `tc_endpoint` | **pass 15/15** | **26.72 … 40.35 ppm/°C** (max at `bcs`/3.63 V) | 28.00 … 38.76 | **fail 15/15**, 116.6 … 129.0 |
| `vref_nominal` | pass 45/45 | settle residual 4.9 nV | 7.4 nV | pass 45/45 |
| `iq` | pass 45/45 | **19.59 … 41.02 µA** (−0.2 … +0.2 % vs schematic) | 19.55 … 41.09 µA | 17.5 … 36.7 µA, −10.2 … −10.7 % |
| `startup_self_starting` | pass 45/45 | ratio 0.008897, \|Δsns\| 0.494 mV, headroom 0.701 V | 0.008897, 0.494 mV, 0.701 V | pass |
| `startup_time` | pass 45/45 | 102 µs at `wcs`/2.97 V/−40 °C | 100 µs | pass |
| `psrr_dc` | fail 24/45 | **55.21 dB** at `wcs`/2.97 V/125 °C (> 60) | 55.25 dB, 24/45 fail | fail 23/45, 56.06 dB |

Closed-loop `vref` (`closed-loop-vref-pvt`, typ / 3.30 V / 27 °C): **1.19695 V**
against 1.19696 V on the schematic leg, **−0.001 %**; over the 45-point grid the
shift runs −0.06 % … +0.06 % (extracted span 1.18941 … 1.19998 V against the
schematic's 1.18874 … 1.20039 V). The TC rows move −3.7 … +3.9 % (`tc_box`) and
−4.6 … +4.3 % (`tc_endpoint`) against the schematic leg — parasitics, within the
ratified < 50 ppm/°C at every unit.

The schematic leg reproduces the item-5 envelopes value for value (all 1,485
schematic-side values), re-derived by `sim/tests/test-pex-device-inventory.sh`
on every CI run. `psrr_dc`'s miss is unchanged in kind and within 0.11 dB of the
schematic leg's own: decision record
[`0015`](0015-psrr-dc-attribution.md)'s finding, not a layout effect, and no
bound is edited. Item 7 therefore still grades `unmet` / `check_failed` — on
`psrr_dc` alone now, the TC finding of 0025 §4 being closed.

Two launch rounds before this one (`20261208T004318Z`, `20261208T005559Z`) were
refused by the fleet's shared vCPU budget (`batch_no_capacity`: 320, then 304
vCPU already running against `BATCH_MAX_VCPU=224`); no grid was run locally, and
the refused submits left nothing committed.

## Alternatives considered

- **Compensate the leg length and keep #173's construction** (#286's option 2).
  Model-consistent — the runset would report `l = h = 38.028` — but the drawn
  conductor's centreline would then be `(b+1)·h + b·ps = 614.6 µm`, 5 % shorter
  than the nominal it is drawn to be, to cancel a term the model counts because
  the corners sit inside `l`. The PCell construction draws 642.6 µm of centreline
  (−0.7 %) for the same model value: the drawing and the model agree on what is
  drawn, instead of the drawing being bent to fit the model.
- **Carry the schematic's `b=0` cards forward by hand.** Forbidden by #32's
  Out of Scope for the extracted netlist. It would discard the fold parameters
  measured on the layout.
- **Change the leg count or the floorplan.** Not needed: the PCell construction
  keeps #173's x-footprint and comes out within 0.2 µm of #173's fold in y (R1
  40.028 against 40.055, R2 14.048 against 13.85, RPU 43.657 against 43.704).
- **A staircase variant** (each stripe shifted by `w` per pair, links beyond the
  far end), probed first from a misreading of the PCell loop. The runset reports
  `l = l_s` there, so it is model-consistent by a different arithmetic, but it is
  not what the PCell draws, and it grows the block by `(b+1)/2·w` in y. Rejected
  once the loop was re-traced (`ypos1 = ypos2` resets to the stripe's own end).

## Consequences

- The three folded resistors extract to PDK-convention serpentine cards whose
  model `leff` is the schematic's `l` within 0.002 %, and the item-7 deltas on
  the regenerated stream pass the TC rows at every unit (§5): post-layout
  `tc_box` 28.07 … 40.67 ppm/°C and `tc_endpoint` 26.72 … 40.35 against the
  ratified < 50, `vref` within 0.06 % of the schematic leg over the grid. Item 7
  stays `unmet` / `check_failed` on `psrr_dc` alone.
- The manifest's item-7 citation moves to the five `20261208T010819Z-bffb6a1`
  envelopes; the 0025 deltas stay committed as the superseded stream's
  evidence.
- Items 2 and 3 are re-attested on `eeebb281…`; the superseded stream is preserved
  at `sim/pex-bandgap-top/superseded/7222dd7e542c-bandgap_top.gds` and the seven
  records that named the live path now name it (`layout.relocated_by`), by the
  rule [`0022`](0022-pnpmpa-base-tie-contacts.md) set.
- `layout/_klayout_builder_base.py` is unchanged, so the SG13G2 port's
  `layout/common.py` still draws #173's construction; the SG13G2 model carries
  the same `leff`, the SG13G2 runset the same `calc_res_params` and the SG13G2
  PCell the same body loop (diffed at the pin), so the finding is filed on
  `2AMLogic/sg13g2-bandgap` as
  [#907](https://github.com/2AMLogic/sg13g2-bandgap/issues/907) and not changed
  from here.
- Friction protocol: that a device's drawn geometry and its schematic card can
  disagree under the PDK model while the device inventory reports `match` is a
  tool gap, filed generically as
  [klayout-tools#9409](https://github.com/2AMLogic/klayout-tools/issues/9409)
  (a device-parameter delta at extraction time).
- No spec row, bound, model card or extracted netlist is edited.
