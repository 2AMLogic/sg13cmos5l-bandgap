# pex-bandgap-top — T1 item 7 (post-layout verification)

What T1 item 7 asks for, in the Analog column, is the spec suite **re-run against the
netlist extracted from the layout**, and a `klt pex` JSON report — the per-corner, per-spec-row
schematic-vs-extracted delta — is the only evidence `klt signoff` accepts for it.

**Current extraction (issue #343).** The [extraction of record](records/20261229T204315Z-81b5556.json)
binds the top GDS `e29b7cae…` and schematic `e8305abd…` to the extracted netlist
`3b2a62e4…`. The inventory matches all 20 cards / 27 units. The five delta runs
below predate the new resistor cards and layout. They need reruns on both legs.

**Historical deltas (decision record 0027).** Item 7 grades **`unmet` /
`check_failed`** on these results. Post-layout, the
PSRR row still misses its ratified Target at 24 of 45 — the schematic's own miss, decision
record [`0015`](../../spec/decision-records/0015-psrr-dc-attribution.md)'s. The
temperature-coefficient rows **pass at every unit** on the measured stream (`tc_box`
28.07 … 40.67 ppm/°C against < 50): the first delta run, on the superseded stream, found
them at 117–130 ppm/°C and attributed it to the folded poly resistors' serpentine
convention, which decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md) (issue #286)
repaired. The runs of record are the re-run of decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)
(issue #291), on the same stream with the schematic leg's resistor cards restated as the
layout draws them. Every figure below is **SIMULATED**, with its corner and bench; the
attribution is in "What the delta says", in [`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md)
and, for the superseded stream, in
[`0025`](../../spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md).

| File | Role |
|---|---|
| `pex.json` | The one place the route is recorded: layout, top cell, engine, runset file, the curated parasitic deck, the 25 `--device-param` mappings, the header pin order, the klt pin, and the five delta benches |
| `../pex-run.sh` | The extraction of record: `klt pex --extract-only` at the pinned klt, the device inventory, exit 0 only when the inventory matches **and** parasitics attached |
| `../pex-delta-run.sh <bench>` | One bench's delta: the committed `klt sim` request on both legs over the grid, `--backend batch --wait-for-capacity 600` |
| `../tools/pex_derive.py` | The three run-time derivations that let one deck bind on both legs (below); nothing under `design/` or a bench directory is edited |
| `envelopes/<UTC>-<short sha>.json` | The extraction of record's raw `klt pex --format json` envelope |
| `envelopes/<UTC>-<short sha>.<bench>.json` | One raw delta envelope per item-5 bench. **These five are what `manifests/sg13cmos5l-bandgap.json` cites for item 7** |
| `extracted/<UTC>-<short sha>.spice` | The extracted netlist every envelope's `extraction.netlist_sha256` names (one file per distinct extracted netlist) |
| `records/<UTC>-<short sha>[.<bench>].json` | The repo's own records: hashes of everything that ran, the extraction disclosures, the device inventory, and the per-row reduction of each `delta[]` |
| `superseded/<sha12>-bandgap_top.gds` | Each superseded top stream a committed record measured, preserved byte for byte; the record's `layout.path` names it |
| `superseded/<sha12>-bandgap_top.spice` | Each superseded schematic DUT a committed record measured (the straight-bar netlist before 0027; the off-grid serpentine netlist before 0030), preserved byte for byte; the record's `schematic_dut.path` or `source_path` names it |

Run them:

```bash
source sim/env.sh && sim/pex-run.sh                          # exit 0: extraction + inventory
source sim/env.sh && sim/pex-delta-run.sh closed-loop-startup # one bench; exit 0 pass, 5 fail
```

## The route (decision record 0025)

The 0012 gap is closed by the tool, not worked around here. `klt pex --engine
klayout-runset --deck sg13cmos5l` (klayout-tools#6559 and #6606, first in a PyPI release at
**0.10.0**, the pin everything here ran at):

- the **PDK's own KLayout LVS runset** (`sg13cmos5l.lvs`, PDK pin `f7bca326…`) recognises the
  `pnpMPA` the curated deck declares no class for, and
- `--deck sg13cmos5l` attaches that curated deck's lumped-RC network to the runset devices by
  **geometric net correspondence** — all 13 nets matched, 0 unmatched, 0 disagreements, 27
  parasitic cards attached (`parasitics_carried: true`, which `klt signoff` requires).
- `--device-param` carries every parameter the runset measures onto the cards
  (`params_not_carried: {}`): MOS `w l as ad ps pd` cross-declared as `docs/cli/extract.md`
  prescribes for KLayout's `S G D B` call order, `pnpMPA a p m`, resistors `w l ps b m`.
- `--pins vdd,vss,vref,fb,sns1,sns2,det --rename-declared-pins` gives the header the order
  and spelling the schematic leg is staged with. klt lists pins alphabetically and renames a
  net whose labels contain exactly one declared name, so the layout's joined `fb|out`,
  `in_n|sns1`, `in_p|sns2` come out as `fb`, `sns1`, `sns2` — klayout-tools#7724's remedy for
  pipe-joined names, which no ngspice expression can address. The block's electrical interface is
  unchanged (`vdd`, `vss`, `vref`); `det`, `fb`, `sns1`, `sns2` are verification probe points.

**One deck binds on both legs.** `klt pex` reuses the deck's positional `Xdut` line verbatim on
both sides, and the item-5 decks probe nodes the extraction names differently. For the delta
run only, under `sim/build/`:

1. `cm5_stage_dut` (decision record 0013) wraps the attested DUT as usual; `pex_derive.py
   stage-dut` re-headers that wrapper with the seven-pin list above, promotes `det` — internal
   to `bandgap_startup` — to a pin of that leaf and of its one root call, and declares
   `.global sub!` inside the DUT so `--flatten-schematic` keeps it global when it inlines the
   leaves (decision record 0014's tie would otherwise leave every poly resistor's bulk
   floating on the schematic leg).
2. `klt pex --flatten-schematic` inlines the three leaf subcircuits, so the comparison is flat
   against flat and `model_mismatch` is `null` on all five envelopes.
3. `pex_derive.py deck`/`request` point the bench's own template and committed request at a
   deck whose `Xdut det fb sns1 sns2 vdd vref vss …` line and `v(sns1)`-style probes use the
   pin names.

**Measured, not assumed: the schematic leg is the item-5 circuit.** All **1,485** schematic-side
values across the five delta envelopes (every `(corner, measurement)` pair of the five item-5
grids) are bit-identical to the cited item-5 envelopes' values.
`sim/tests/test-pex-device-inventory.sh` re-derives that offline from the committed files.

## The runs of record

All at `klt` **0.10.0** (`uvx --from "klayout-tools==0.10.0"` — `pex.json`'s `klt_pin`, which stays
there: issue #36 moved only the signoff, LVS, ERC and DRC pin to 0.10.9), pip `klayout` 0.30.14 for the
curated parasitic leg, standalone KLayout **0.30.12** for the runset, PDK pin `f7bca326…`,
runset `sha256:0d91cb6e…`; simulated on the Spot batch fleet (`image_profile: sim`,
ngspice-47, `c7i.4xlarge`), models staged from this host's pinned libraries on every leg
(`options.stage_model_inputs`, the item-5 convention).

Extraction of record and deltas on the stream **`sha256:eeebb2819201…`** (the
#286 redraw, decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md)), commit
`c7eaba5`, 2026-12-10. That was the committed stream until issue #36 gave the top three
`Metal1.text` port texts and nothing else; it is preserved at
`superseded/eeebb2819201-bandgap_top.gds`, the #36 stream was `sha256:c5e5000437a3…`,
and the extraction re-taken on that stream is the same circuit (47 cards, 13 nets,
identical up to three `* pin` comment lines and the anonymous-net numbering — decision
record [`0029`](../../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md) §6),
so nothing here was re-run and every record names the preserved copy with a `relocated_by`
note. The runs, with the schematic DUT of decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)
(`10fb1328…`):

- **Extraction of record `20261210T162502Z-c7eaba5`**: `sim/pex-run.sh` exits 0. 20 devices,
  13 nets, `pnpMPA` 3 cards / 10 units, 27 parasitic cards; the extracted netlist is
  byte-identical to the one the stream has extracted to since
  [`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md)
  (`sha256:22268b89…`), so the layout side of every figure below is that record's.
- **Deltas `20261210T<time>Z-c7eaba5.<bench>.json`**, five `klt pex` runs launched one after
  another:

| Bench (`sim/`) | Rows | Grid | Batch jobs (schematic, extracted) | Status |
|---|---|---|---|---|
| `closed-loop-vref-pvt` | `vref_nominal` | 45 corners × 7 measurements | `klt-sim-82e539af268d`, `klt-sim-6d0340250666` | **pass** 315/315 |
| `closed-loop-vref-pvt-boxtc` | `tc_endpoint`, `tc_box` | 15 units × 166 temperatures × 9 | `klt-sim-8c77547bf1f4`, `klt-sim-01ca326a6ab2` | **pass** 135/135 |
| `closed-loop-psrr` | `psrr_dc` | 45 × 7 | `klt-sim-18a93a2db761`, `klt-sim-8c066c700466` | **fail** 291/315 |
| `closed-loop-iq` | `iq` | 45 × 4 | `klt-sim-cba673521f66`, `klt-sim-31369040b554` | **pass** 180/180 |
| `closed-loop-startup` | `startup_self_starting`, `startup_time` | 45 × 12 | `klt-sim-fdef6f83f864`, `klt-sim-9a52aa7d93bf` | **pass** 540/540 |

The runs decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md) made on this
same stream stay committed, append-only: extraction of record `20261208T004239Z-bffb6a1`
(commit `bffb6a1`, 2026-12-08) and the five deltas `20261208T010819Z-bffb6a1.<bench>`. Their
schematic leg ran the straight-bar cards, on the netlist preserved at
[`superseded/a29624d3bbcc-bandgap_top.spice`](superseded/a29624d3bbcc-bandgap_top.spice), and
their extracted leg is the present one value for value (all 1,485). What the restated cards
changed is therefore read straight off the two sets: only the schematic leg moved.

The superseded stream's runs stay committed, append-only, on the stream preserved at
[`superseded/7222dd7e542c-bandgap_top.gds`](superseded/7222dd7e542c-bandgap_top.gds):
extraction of record `20261207T225049Z-50b6cad` (commit `50b6cad`, 2026-12-07, exit 0, 20
devices) and the five deltas `20261207T225206Z-50b6cad.<bench>` of decision record
[`0025`](../../spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md) — on which
`vref-pvt-boxtc` failed 105/135 and `psrr` 292/315. Their resistor cards are the #173-fold
ones of Finding 1.

The temperature-coefficient bench's row binds "all 5 corners × 3 supplies" with the
temperature axis swept *inside* each unit (decision record 0011), so its grid is 15 units, not
45 corners — the same 15 units its item-5 envelope has. Every delta envelope's five
extractions reproduce the extraction of record byte for byte (all five name
`extracted/20261208T004239Z-bffb6a1.spice`, the first committed copy of those bytes; the
extraction of record wrote its own, `extracted/20261210T162502Z-c7eaba5.spice`, which is the
same file content).

## The device inventory

`sim/tools/pex_device_inventory.py` tallies the leaf devices each side instantiates, expanding
the schematic export's hierarchy per physical instance. Against the extraction of record:

| Model | Schematic DUT (cards / units) | Extracted (cards / units) | Extracted parameters |
|---|---|---|---|
| `sg13_hv_pmos` | 8 / 8 | 8 / 8 | `w=10u`/`20u`, `l=1u`, `as=ad=4p`/`8p`, `ps=pd=20.8u`/`40.8u` |
| `sg13_hv_nmos` | 6 / 6 | 6 / 6 | `w=10u`/`2u`, `l=1u`/`0.5u` |
| `rppd` | 2 / 2 | 2 / 2 | R1 `w=2u l=38.028u b=15 ps=0.408u`, R2 `w=2u l=12.048u b=5 ps=0.4u` |
| `rhigh` | 1 / 1 | 1 / 1 | RPU `w=1u l=42.657u b=31 ps=0.412u` |
| `pnpMPA` | 3 / 10 | 3 / 10 | `a=2p p=6u`, `m=1`/`1`/`8` |
| **total** | **20 / 27** | **20 / 27** | |

`difference.status: "match"`. Every extracted parameter equals the schematic card's own,
resistors included since decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)
restated the cards as drawn (before it, the straight-bar cards differed in `l`, `b` and `ps`
while the model valued both at the schematic's `l` within 0.002 %, decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md) §3).
`sim/tests/test-pex-device-inventory.sh` re-derives the inventory from the two committed
netlists and the per-row reduction of every delta record from its envelope on every CI run;
`sim/tests/test-layout-serpentine.sh` re-checks the resistor cards, card against card, and
their model length against the nominal.

## What the delta says

A delta row's `status` is the extracted-side measurement's own verdict against the bench's
ratified limits, the same limits the item-5 grids are graded at. No bound is edited. Relative
deltas on near-zero quantities (the `vref_start_v`, `vref_settle_v`, `iq_settle_a` residuals)
are quoted in the records but mean nothing; their absolute values do.

| Row | Post-layout verdict | Worst case, **SIMULATED**, extracted leg | Schematic leg, same grid |
|---|---|---|---|
| `vref_nominal` | **pass** 45/45 | settle residual 9.6 nV at `sf`/3.63 V/−40 °C (< 1 mV), `closed-loop-vref-pvt` | 16.0 nV |
| `tc_endpoint` | **pass** 15/15 | **40.35 ppm/°C** at `bcs`/3.63 V (< 50), 26.72 … 40.35, `closed-loop-vref-pvt-boxtc` | 40.18 ppm/°C, 15/15 pass |
| `tc_box` | **pass** 15/15 | **40.67 ppm/°C** at `bcs`/3.63 V (< 50), 28.07 … 40.67, `closed-loop-vref-pvt-boxtc` | 40.52 ppm/°C, 15/15 pass |
| `psrr_dc` | **fail** 24/45 | **55.21 dB** at `wcs`/2.97 V/125 °C (> 60), `closed-loop-psrr` | 55.23 dB, 24/45 fail |
| `iq` | **pass** 45/45 | **41.02 µA** at `bcs`/3.63 V/125 °C (< 50 µA), `closed-loop-iq` | 41.01 µA |
| `startup_self_starting` | **pass** 45/45 | `v(det)/v(vdd)` 0.008897 at `wcs`/3.63 V/125 °C (≤ 0.2); \|sns1−sns2\| 0.494 mV at `bcs`/2.97 V/125 °C (≤ 20 mV); fb headroom 0.701 V at `bcs`/3.63 V/125 °C (≥ 0.05 V), `closed-loop-startup` | 0.008897, 0.493 mV, 0.701 V |
| `startup_time` | **pass** 45/45 | **102 µs** at `wcs`/2.97 V/−40 °C (< 1 ms), `closed-loop-startup` | 100 µs |

Behind them, the closed-loop `vref` itself (ungraded; `closed-loop-vref-pvt`, typ / 3.30 V
/ 27 °C): **1.19695 V** on the extracted leg against 1.19697 V on the schematic leg,
**−0.001 %**; over the 45-point grid the shift runs −0.004 % to +0.000 %, and the extracted
span is 1.18941 V … 1.19998 V against the schematic's 1.18945 V … 1.19998 V. `iq` moves
+0.02 % to +0.05 %; the TC rows +0.37 % to +0.77 % against the schematic leg — parasitics,
inside the ratified bound at every unit.

**What the restated cards changed, and one attribution they revise.** The extracted leg is
the same as it was in decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md)'s deltas, value
for value, because the layout and the extracted netlist did not move; the schematic leg did.
On the straight-bar cards the two legs differed by −0.06 % to +0.06 % in `vref` and by −4.6 %
to +4.3 % in the TC rows, and 0026 §5 read that as parasitics. It was the cards: the
extracted leg has carried the serpentine cards since the redraw, and with both legs on them
the difference is the −0.004 % to +0.000 % and +0.37 % to +0.77 % above. The cause is in the
compact model, which values each bend with the corner's effective width:
`leff = (b+1)·l + (2/κ·w_eff + ps)·b` with `w_eff = w + dw_*_par` (`resistors_mod.lib` at
the pin), and `cornerRES.lib` sets `dw_rppd_par` to +0.03 µm at `bcs` and −0.03 µm at `wcs`
(`dw_rhigh_par` ±0.04 µm). A straight-bar card has no bend term; at `bcs` the serpentine's
adds 752 ppm to R1, 1906 ppm to R2 and 950 ppm to RPU in `leff` (and subtracts them at
`wcs`), so R1/R2, the ΔV_BE gain, falls 0.115 % at `bcs`: `vref` sits lower there and the
PTAT term that tracks temperature is smaller, which is the TC rows' 39.19 → 40.52 ppm/°C.

### Finding 1 — the folded poly resistors, as the PDK model values them

**Resolved on the measured stream by decision record
[`0026`](../../spec/decision-records/0026-pdk-serpentine-fold-convention.md) (issue #286):
the resistors are now drawn in the PDK's own serpentine convention and extract to cards the
model values at the schematic's `l` within 0.002 %, and the TC rows pass post-layout
(table above).** The cards and figures in this subsection were measured before that
redraw, on the stream preserved at
[`superseded/7222dd7e542c-bandgap_top.gds`](superseded/7222dd7e542c-bandgap_top.gds); the
finding is kept as it was measured.

The three resistors are serpentine-folded (`layout/common_sg13cmos5l.py`, issue #173: "the fold
conserves the drawn conductor length exactly"). The runset measures the fold as `l` (leg
length), `b` (bends) and `ps` (gap), and the PDK model values a folded resistor as
`leff = (b+1)·l + (2/κ·w_eff + ps)·b`, κ = 1.85. On this layout `(b+1)·l + b·ps` reproduces the
schematic's nominal `l` to the digit — the generator's conservation holds — but the model adds
`b·2/κ·w` on top of it, because the fold's leg boxes already contain the corner squares and the
PDK's own `rppd` PCell draws them as separate `w`-thick links:

| Resistor | Schematic card | Extracted card | `leff` vs nominal |
|---|---|---|---|
| R1 (`rppd`) | `w=2u l=647.0u b=0` | `w=2u l=40.055u b=15 ps=0.408u` | 679.4 µm, **+5.0 %** |
| R2 (`rppd`) | `w=2u l=85.1u b=0` | `w=2u l=13.85u b=5 ps=0.4u` | 95.9 µm, **+12.7 %** |
| RPU (`rhigh`) | `w=1u l=1411.3u b=0` | `w=1u l=43.704u b=31 ps=0.412u` | 1445 µm, **+2.4 %** |

R1/R2 is the ΔV_BE gain ratio, so the +12.7 % against +5.0 % moves the PTAT term down against
the CTAT V_BE: the −2.66 % in `vref` and the TC rows' 34 → 124 ppm/°C are this, consistently.
It is a layout-convention finding against the PDK's serpentine parameter convention, filed as
issue #286 on this repo (the fold construction is shared with `sg13g2-bandgap`'s
`layout/common.py`, issue #211 there). The physical conductor is not longer; what is wrong is
that the PDK's extraction-plus-model path does not reproduce its value. Fixing it is a layout
change (and items 2/3 re-attestation), not an item-7 edit, and no bound or extracted card was
touched to make any row pass.

### Finding 2 — PSRR @ DC, attributed

The extracted leg fails 24 of 45, the same 24 as the schematic leg: every point at 2.97 V,
and 9 of the 15 at 3.30 V (6 pass post-layout, all at 125 °C). Post-layout PSRR
moves by −0.09 … +0.13 dB from corner to corner (best 68.23 dB at `bcs`/3.63 V/27 °C, worst
55.21 dB), so the miss is the schematic's own — what limits it is decision record
[`0015`](../../spec/decision-records/0015-psrr-dc-attribution.md)'s, not parasitics, and
not the resistor convention: on the superseded stream it was the same 23-of-45 shape.

## What the extraction discloses, and what it does not establish

- **`body_bias: "not_assessed"`**, counts `null`. The runset engine never runs the curated
  deck's floating-body check, so this is a statement that nothing was measured, never a
  measured zero. Item 7's own note makes the claimant read it: on the committed netlist every
  `sg13_hv_pmos` body sits on `vdd` and every `sg13_hv_nmos` body on `vss` (the fourth node of
  all 14 MOS cards), so every device body has a DC path and the condition that would make the
  resimulation physically wrong is not present.
- **`instance_params_not_carried`: `sg13_hv_nmos`/`sg13_hv_pmos`: `m`, `ng`.** The runset
  measures neither for a MOS; the schematic cards set `ng=1 m=1`, the PDK subcircuits' own
  defaults, so nothing differs electrically. Every measured parameter is carried
  (`params_not_carried: {}`).
- **`substrate_return`: `vsubs`, `runset: null`, tie 1e12 Ω.** The merged leg's ground
  capacitors return to a separate substrate node DC-tied to SPICE ground; its connection to a
  runset device body is unverified. `klt signoff` carries this on the citation.
- **The merged leg's parasitic model is coarser than the curated engine's own star.** Per
  matched net it writes one series `R` into one ground `C` to `vsubs` (a lossy capacitor;
  devices attach to the net directly), so no wire resistance sits in a signal path and only
  vertical-overlap coupling is modelled. `extraction.model` is quoted verbatim in every record.
  The deltas above are therefore device-geometry and net-capacitance effects, not routing
  resistance.
- **Relative deltas on residuals** (`vref_settle_v` "+27 000 %", `vref_start_v`,
  `iq_settle_a`) are artefacts of dividing by ~0; the records carry both absolute values.

**Established on the 0027 circuit**: that the measured stream extracts with parasitics to the design's own 20
cards / 27 units; that the item-5 suite has been re-run against that netlist over every grid
point on both legs, with the schematic leg reproducing the item-5 evidence bit for bit; and
the per-row post-layout verdicts above. **Not established**: any MoM-capacitor spread (no row
here depends on it).

`klt signoff` grades item 7 from the five delta envelopes, **`unmet` / `check_failed`**
(`failed_citations` names the `psrr` envelope alone), which is what the committed
`manifests/sg13cmos5l-bandgap.signoff.json` carries.

## The superseded runs and their preserved streams

`20261123T211655Z-3e72491`, `20261123T113843Z-2e66606` and `20261113T123950Z-8422e4d`
(envelope, netlist and record each, all retained) are the 0012-era `--extract-only` runs on the
curated deck alone, at `klt` 0.8.0: 17 devices, no `pnpMPA`, `parasitic_integrity` clean,
`body_bias: "biased"`. They measured the streams `sha256:7222dd7e542c…` (issue #177 / #32),
`sha256:7f6e35d5fa145…` (issue #170 / PR #175) and `sha256:4e4e4f85fa08…` (pre-0022). The
runset-era extraction `20261207T225049Z-50b6cad` and the five deltas
`20261207T225206Z-50b6cad.<bench>` (decision record
[`0025`](../../spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md)) measured the
same `7222dd7e…` stream. All three superseded streams are preserved unchanged at
[`superseded/7222dd7e542c-bandgap_top.gds`](superseded/7222dd7e542c-bandgap_top.gds),
[`superseded/7f6e35d5fa14-bandgap_top.gds`](superseded/7f6e35d5fa14-bandgap_top.gds) and
[`superseded/4e4e4f85fa08-bandgap_top.gds`](superseded/4e4e4f85fa08-bandgap_top.gds), and
their records' `layout.path` points there (`layout.relocated_by`), so every hash the records
name still resolves. Any future stream regeneration that supersedes a committed record's
layout pin follows the same rule: preserve the measured bytes, repoint the record, disclose it
in the superseding decision record.

The same rule covers the schematic side. Every record before decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)
measured the straight-bar netlist `sha256:a29624d3…`, preserved byte for byte at
[`superseded/a29624d3bbcc-bandgap_top.spice`](superseded/a29624d3bbcc-bandgap_top.spice);
the fifteen records that named the live path under `design/` now name that copy
(`schematic_dut.relocated_by` on an extraction record, `source_path_relocated_by` on a delta
record), and the offline suites compare each of them with item-5 evidence measured on the
same bytes.

Their records' inventory checks still run (`sim/tests/test-pex-device-inventory.sh` re-derives
every record's inventory, mismatching or not), and their extracted netlists' three-pin headers
are checked against `sim/runner-lib.sh`'s `CM5_DUT_PINS` where the runset-era netlists are
checked against `pex.json`'s `pins` (`sim/tests/test-grid-benches.sh`, check 6).
