# Characterization report: `sg13cmos5l-bandgap` (T1 item 8)

One aggregated, current artifact for every row of `spec/target-spec.md`: the
SIMULATED value, the corner it is bound to, the verdict against the ratified
Fallback / Target / Stretch columns, and the evidence record the verdict rests
on. It is the deliverable of T1 item 8 (klayout-tools
`docs/design-evidence-tiers.md`) and is graded by `klt signoff --attest 8` from
the inventory `attest/item8.json` (`attest/README.md`).

> **Simulation evidence predates the current layout (issue #343).** The layout and the
> R1/R2/RPU cards changed under decision record
> [`0030`](../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md).
> DRC, LVS, ERC and the extraction of record were re-run. **Only the schematic `closed-loop-iq`
> grid was re-run** (45/45 pass on the current netlist, cited for item 5). Every other
> SIMULATED figure here (the rest of item 5, items 6 and 7, and the ungraded benches) was
> measured on the previous netlist and layout. Those verdicts stand for that previous circuit
> only until the runs listed in issue #343 are done.
>
> **Later grids, recorded but not yet cited (2026-12-31).** Three more item-5 grids were run on
> the current netlist (simulated, 45-point PVT grid, batch backend): `closed-loop-vref-pvt`
> (45/45 pass), `closed-loop-startup` (45/45 pass) and `closed-loop-psrr` (**fail**, 21/45 pass;
> worst 55.2 dB at `wcs/2.970V/125C` against > 60 dB). Their records are
> `20261231T07422*-71455e0.json` under each bench. The figures, citations and signoff below
> have not been updated to them.

- **Evidence as committed on `main` at `41ed4a5` (2026-12-08), re-run at
  `c7eaba5` (2026-12-10) on the migrated netlist of decision record
  [`0027`](../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md).**
  The Signoff row alone was refreshed for issue #36 (decision record
  [`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)):
  the top's LVS compare reached `match` on the stream with runset-readable port
  texts, and no electrical figure moved.
  This report aggregates evidence that already exists; it adds no measurement,
  simulation or layout change of its own. Every figure below is quoted from the
  envelope or record it cites, never re-derived here.
- **Every value is SIMULATED** (ngspice on the batch fleet, PDK
  `ihp-sg13cmos5l` at `f7bca32`, `psp103` + `r3_cmc` OSDI). None is silicon.
- **Nothing is softened.** `psrr_dc` **misses its ratified Target** at more than
  half the grid, and still at 24/45 post-layout; three rows
  are declared gaps with no evidence. Each is stated where it sits, and again in
  [Declared gaps and misses](#declared-gaps-and-misses).

## How to read this report

**Verdict vocabulary** (`spec/target-spec.md` §Rows in detail): a row is graded
against its **Target** column; Fallback and Stretch are reported beside it. A
row whose Target column is a method, not a number, has no bound to grade and its
value is *recorded*. `target-only` means no bench exists; `measured, partial
mechanism` means a statistical bench ran with its controls but by a mechanism the
PDK only partly provides, so the figure is evidence, not coverage.

**Rounding.** Item-5 figures carry a `figure:` annotation that
`sim/tools/check-documented-figures.py` re-derives from the cited envelope on
every CI run (`sim/documented-figures.json`). That checker prints an extremum as
a conservative bound — a minimum floored, a maximum ceilinged at the printed
precision — so a worst case here can differ from a nearest-rounded figure stated
elsewhere by one printed digit. Item-6 and item-7 figures are quoted from the
`klt yield` report and the `klt pex` delta envelopes; that checker reads
`klt sim` envelopes only, so those are not machine-checked.

**The evidence here is the re-run on the migrated netlist** (decision record
[`0027`](../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)).
With the R1, R2 and RPU cards restated as the serpentines the layout draws, the
schematic-leg `tc_endpoint` is 40.185 ppm/°C, `tc_box` 40.519 and the PSRR worst
case 55.234 dB, where the straight-bar cards gave 38.759, 39.186 and 55.249 dB;
no verdict moved and no bound is edited. `spec/target-spec.md`'s preamble and
row table keep the figures they carry from the straight-bar evidence and are not
rewritten here; what moved, and why, is recorded in 0027.

**Capacitor-dependent rows.** The first accuracy budget uses no compensation or
filter capacitor, so no row's evidence depends on MoM or MOS capacitor value or
spread and no row is `insufficient-evidence` on that ground (`spec/target-spec.md`,
"Capacitor rows"); if one is added, every row that depends on it becomes
`insufficient-evidence`, never a pass, until a sensitivity sweep exists.

## Conditions

| Bench | Grid | Units |
|---|---|---|
| `sim/closed-loop-vref-pvt`, `-psrr`, `-iq`, `-startup` | 5 process corners × −40/27/125 °C × 2.97/3.30/3.63 V | 45 points each |
| `sim/closed-loop-vref-pvt-boxtc` | 5 corners × 3 supplies, `TEMP` swept −40…125 °C in 166 points inside each unit | 15 units |
| `sim/closed-loop-vref-mc` (`line` campaign) | statistical section at typ, 3 supplies × 3 temperatures, seeded mismatch draws | 9 points × 300 draws |
| `sim/pex-bandgap-top` (item 7) | each of the five item-5 benches re-run on the extracted `bandgap_top` and on its schematic leg | 45 / 15 units per bench |

Process labels `typ`, `bcs`, `wcs`, `sf`, `fs`. Corner ids are written
`process/supply/temperature`, e.g. `wcs/2.970V/125C`.

## Summary

Schematic leg is the item-5 evidence; post-layout is the item-7 delta on the
extracted `bandgap_top`. Verdicts are against the ratified Target column unless
marked Fallback or Stretch.

<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json","kind":"cell","measurement":"vref_v","corner":"typ/3.300V/27C","anchor":"`vref_nominal`","printed":{"value":"1.19697","unit":"V"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"extremum","measurement":"tc_endpoint_ppm_per_c","extremum":"max","subset":{},"anchor":"`tc_endpoint`","printed":{"value":"40.185"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"extremum","measurement":"tc_box_ppm_per_c","extremum":"max","subset":{},"anchor":"`tc_box`","printed":{"value":"40.519"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","subset":{},"status":"fail","anchor":"`psrr_dc`","printed":{"value":"24/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"anchor":"`psrr_dc`","printed":{"value":"55.234","unit":"dB"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"anchor":"`iq`","printed":{"value":"41.007","unit":"uA"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"count","subset":{},"status":"pass","anchor":"`startup_self_starting`","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"t_settle_s","extremum":"max","subset":{},"anchor":"`startup_time`","printed":{"value":"0.0001"}} -->

| Row | Row id | SIMULATED (schematic leg) | Binding corner | Schematic verdict | Post-layout |
|---|---|---|---|---|---|
| Output reference, nominal | `vref_nominal` | **1.19697 V** | `typ`/3.30 V/27 °C | recorded; no numeric Target | pass, 45/45 |
| Output reference, untrimmed line (3σ) | `vref_untrimmed_line_3sigma` | mean 1.19485 V, σ 22.272 mV; mean ± 3σ = [1.12803 V, 1.26166 V] (±5.59 %) | pooled, 2700 draws | `measured, partial mechanism`; **not a ratified number** | not run post-layout |
| Output reference, trimmed line | `vref_trimmed_line` | none | — | `target-only`; declared gap | — |
| Trim | `trim` | none | — | `target-only`; declared gap | — |
| Temp coefficient | `tc_endpoint` | **40.185 ppm/°C** | `bcs`/3.63 V, 27 °C unit | **met** (< 50) | pass, 15/15 units |
| Temp coefficient | `tc_box` | **40.519 ppm/°C** | `bcs`/3.63 V, 27 °C unit | **met** (< 50) | pass, 15/15 units |
| PSRR @ DC | `psrr_dc` | **24/45 points FAIL**; worst 55.234 dB | `wcs`/2.97 V/125 °C | **Target NOT met**; Fallback met | **FAIL**, 24/45 |
| Supply | `supply` | none (met by construction) | — | declared gap | — |
| Iq | `iq` | **41.007 µA** worst | `bcs`/3.63 V/125 °C | **met** (< 50 µA) | pass, 45/45 |
| Startup | `startup_self_starting` | 45/45 pass on three criteria | every point | **met** | pass, 45/45 |
| Startup | `startup_time` | **0.0001 s** (100 µs) | `wcs`/2.97 V/−40 °C | **met** (< 1 ms) | pass, 102 µs worst |
| Area | — (no Row id) | 33 317.56 µm² footprint; **no budget ratified** | `bandgap_top` | `target-only` | — |
| Signoff | — (no Row id) | DRC clean on all four cells. On `bandgap_top`, LVS matches 20/20 devices, 13/13 nets and 3/3 pins, and supply ERC is clean. | Every leaf and the top | **Partially evidenced**. T1 items 3, 4 and 11 are met for the assembled block. | — |

## Rows in detail

### Output reference, nominal — `vref_nominal`

**Binding conditions:** typ sections, 27 °C, 3.30 V, closed loop with the real
amplifier. The row's Target is the TC-null point, a method, so no numeric accuracy
bound exists; what is recorded is the row's own quantity, settled.

<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json","kind":"cell","measurement":"vref_v","corner":"typ/3.300V/27C","printed":{"value":"1.19697","unit":"V"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json","kind":"range","measurement":"vref_v","subset":{},"printed":{"min":"1.18945","max":"1.19998","unit":"V"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json","kind":"count","measurement":"vref_settle_v","subset":{},"predicate":{"op":"<","value":0.001,"unit":"V"},"printed":{"value":"45/45"}} -->

| Quantity | SIMULATED | Corner or set | Verdict |
|---|---|---|---|
| `vref` at the binding point | **1.19697 V** | `typ/3.300V/27C` | recorded; settled |
| `vref` over the 45-point grid | 1.18945 V … 1.19998 V | `wcs/2.970V/125C` … `bcs/3.630V/-40C` | the grid span (10.53 mV wide); **not** the untrimmed line, which is the 3σ row below |
| settle criterion `vref_settle_v` < 1 mV | 45/45 | every point | pass |

**Evidence:** `sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json`
(`klt sim`, 45/45 pass; record `sim/closed-loop-vref-pvt/records/20261210T161702Z-c7eaba5.json`).
**Post-layout (item 7):** `sim/pex-bandgap-top/envelopes/20261210T162539Z-c7eaba5.closed-loop-vref-pvt.json`,
pass 45/45; the extracted-leg `vref` is 1.19695 V at the binding point against the
schematic leg's 1.19697 V (−0.001 %), and sits −0.004 % to +0.000 % from the
schematic leg over the grid. `klt signoff` grades item 5 `unmet` / `check_failed`
on `psrr_dc` only; this row is covered.

### Output reference, untrimmed line (3σ) — `vref_untrimmed_line_3sigma`

**Binding conditions:** mismatch Monte Carlo at each of 45 corner points. What ran
is the ratified supply and temperature axes in full and **no process axis**, since
statistical sections exist only at typ.

| Quantity | SIMULATED | Verdict |
|---|---|---|
| draws | 2700 (9 points × 300), seed 20261113 | sample size sufficient |
| mean `vref` | **1.19485 V** | `measured, partial mechanism` |
| σ | **22.272 mV** | |
| mean ± 3σ | **[1.12804 V, 1.26167 V]**, i.e. **±5.59 %** | about 13× the 10.53 mV deterministic corner envelope |
| empirical 0.135 / 99.865 percentiles | 1.12261 V / 1.27083 V | normality **rejected** (Anderson–Darling A² = 3.05 vs 0.787), so these are quoted beside the parametric window |
| controls | zero-spread: σ exactly 0.0 at all nine points; known-bad 3× σ: `detected` | |

**This is NOT the full device-mismatch Monte Carlo the Target names, and the figure
is NOT a ratified number.** `pnpMPA` has no per-instance mismatch model in this
PDK, so the Q1/Q2/Q3 matching term — the dominant untrimmed-offset term of any
bandgap — is not sampled; the MOS `*_mismatch` sections are gated on an instance
parameter no `klt sim` request can set. The spread is resistor-mismatch dominated
(σ 18.76 mV from `cornerRES.lib res_stat` alone, against 1.442 mV global `pnpMPA`
and 0.032 mV global HV MOS; `sim/closed-loop-vref-mc/envelopes/20261210T171259Z-f1eb53d.families.json`).
The min/max the `klt yield` report is computed against is an evidence-reporting
window quoted from the item-5 envelope, not a bound the spec ratifies; the report
declares no `target_yield`, so its status is `reported` and it makes no yield
claim. The row is declared `ratified: false` under `spec_rows."6"` and `klt signoff`
grades item 6 **`unmet` / `partial_coverage`**, never `met`.

**Evidence:** `sim/closed-loop-vref-mc/yield/20261210T171731Z-6733e7a.line.yield.json`
(`klt yield`, status `reported`; sample set `…6733e7a.line.samples.json`; campaign
record `sim/closed-loop-vref-mc/records/20261210T171731Z-6733e7a.line.json`).
**Post-layout:** not run; the item-7 deltas are deterministic grids.

### Output reference, trimmed line — `vref_trimmed_line`

**Binding conditions:** the untrimmed row's conditions after a modelled 1-point trim
at 27 °C. **`target-only`; declared gap, uncited in `attest/item8.json` (owner:
tracker #5).** The design contains no trim network, so no trim-domain Monte Carlo
exists. Not stated as a number until measured. `ROADMAP.md` lists the trim
network under *Later* with a spec question first: whether the untrimmed result shows
a trimmable offset.

### Trim — `trim`

**Binding conditions:** 27 °C, all corners and supplies, monotonic, range covering
the worst per-die offset from the untrimmed Monte Carlo. **`target-only`; declared
gap, uncited in `attest/item8.json` (owner: tracker #5).** A trim is ratified only
if the untrimmed Monte Carlo shows a trimmable offset; if it does not, this row falls
back to "none". On that condition the untrimmed result is *indicated, not
demonstrated* (`README.md`).

### Temp coefficient (−40…125 °C) — `tc_endpoint`, `tc_box`

**Binding conditions:** endpoint method **and** box method both reported; all 5
corners × 3 supplies; closed loop. Each unit is a 166-point DC sweep of `TEMP`.

<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"extremum","measurement":"tc_box_ppm_per_c","extremum":"max","subset":{},"anchor":"`tc_box`","printed":{"value":"40.519","corner":"bcs/3.630V/27C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"count","measurement":"tc_box_ppm_per_c","subset":{},"predicate":{"op":"<","value":20},"anchor":"`tc_box`","printed":{"value":"0/15"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"extremum","measurement":"tc_endpoint_ppm_per_c","extremum":"max","subset":{},"anchor":"`tc_endpoint`","printed":{"value":"40.185","corner":"bcs/3.630V/27C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"count","measurement":"tc_endpoint_ppm_per_c","subset":{},"predicate":{"op":"<","value":20},"anchor":"`tc_endpoint`","printed":{"value":"0/15"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json","kind":"count","subset":{},"status":"pass","anchor":"15/15","printed":{"value":"15/15"}} -->

| Row | SIMULATED worst | Binding corner | Target < 50 ppm/°C | Fallback < 100 | Stretch < 20 |
|---|---|---|---|---|---|
| `tc_box` | **40.519 ppm/°C** | `bcs/3.630V/27C` | **met** | met | met at 0/15 |
| `tc_endpoint` | **40.185 ppm/°C** | `bcs/3.630V/27C` | **met** | met | met at 0/15 |
| both methods | 15/15 units pass | 5 corners × 3 supplies | pass | | |

The base-current error term of `pnpMPA` (`bf ≈ 1.10`) is a named line item and is
inside both figures.

**Evidence:** `sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json`
(`klt sim`, 15/15 pass against the ratified Target bound).
**Post-layout (item 7):** `sim/pex-bandgap-top/envelopes/20261210T162741Z-c7eaba5.closed-loop-vref-pvt-boxtc.json`
— pass 15/15 units: `tc_box` 28.07–40.67 ppm/°C and `tc_endpoint` 26.72–40.35 ppm/°C
on the extracted leg, against the schematic leg's 27.90–40.52 / 26.51–40.18, so both
rows are inside the ratified Target (< 50) post-layout. The earlier extracted-leg
miss (116.97–129.52 / 116.57–129.03 ppm/°C at every unit, issue #286, decision record
0025) was the folded poly resistors' serpentine convention; the layout was redrawn in
the PDK's convention (decision record 0026) and the deltas re-run, with no bound edited.
The superseded stream's deltas stay committed beside these.

### PSRR @ DC — `psrr_dc`

**Binding conditions:** DC, all 5 corners × 3 temperatures × 3 supplies; closed
loop. Two DC operating points per corner and a 0.1 V supply secant. **This row
fails its ratified Target.**

<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","subset":{},"status":"pass","printed":{"value":"21/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","subset":{},"status":"fail","printed":{"value":"24/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"printed":{"value":"55.234","unit":"dB","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"extremum","measurement":"psrr_db","extremum":"max","subset":{},"printed":{"value":"68.321","unit":"dB","corner":"bcs/3.630V/27C"}} -->

**SIMULATED: 21/45 points pass, 24/45 FAIL the ratified Target bound > 60 dB.** Worst
case **55.234 dB** at `wcs/2.970V/125C`; best 68.321 dB at `bcs/3.630V/27C`. The
failing points are every one at 2.97 V and most of those at 3.30 V; none at 3.63 V:

<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","measurement":"psrr_db","subset":{"supply_v":2.97},"predicate":{"op":"<=","value":60,"unit":"dB"},"anchor":"2.97","printed":{"value":"15"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","measurement":"psrr_db","subset":{"supply_v":3.3},"predicate":{"op":"<=","value":60,"unit":"dB"},"anchor":"3.30","printed":{"value":"9"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","measurement":"psrr_db","subset":{"supply_v":3.63},"predicate":{"op":"<=","value":60,"unit":"dB"},"anchor":"3.63","printed":{"value":"0"}} -->

| Supply | Points at or below 60 dB | Of |
|---|---|---|
| 2.97 V | 15 | 15 |
| 3.30 V | 9 | 15 |
| 3.63 V | 0 | 15 |

<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","measurement":"psrr_db","subset":{},"predicate":{"op":">","value":50,"unit":"dB"},"anchor":"Fallback","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","subset":{},"status":"fail","anchor":"Target","printed":{"value":"24/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json","kind":"count","measurement":"psrr_db","subset":{},"predicate":{"op":">","value":70,"unit":"dB"},"anchor":"Stretch","printed":{"value":"0/45"}} -->

| Column | Bound | SIMULATED | Verdict |
|---|---|---|---|
| Fallback | > 50 dB | met at 45/45 points | met (reported, not graded) |
| Target | > 60 dB | 24/45 points FAIL | **NOT met** |
| Stretch | > 70 dB | met at 0/45 points | not met |

This is a **failing row** of T1 item 5 (`failed_rows: ["psrr_dc"]`): the miss is
recorded, not accommodated, and no bound is edited. What limits it is attributed in
decision record 0015 (the mirror's output conductance against the amplifier's rail
tracking); the design response is issue #265. DC only — no frequency point is
specified or simulated, and any future one would depend on capacitor values and be
`insufficient-evidence` until a sensitivity sweep exists.

**Evidence:** `sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json`
(`klt sim`, status `fail`, 24 failing).
**Post-layout (item 7):** `sim/pex-bandgap-top/envelopes/20261210T162931Z-c7eaba5.closed-loop-psrr.json`
— still **failing, 24/45** points at or below 60 dB; worst 55.209 dB at
`wcs/2.970V/125C` (the schematic leg also misses 24, worst 55.234 dB).

### Supply — `supply`

**Binding conditions:** 2.97 / 3.30 / 3.63 V on HV devices. Target **met by
construction** (HV device rating, inherited), not by a result. Stretch (1.2 V on LV
devices): `target-only`; it needs an LV-flavour re-derivation of the core and
amplifier.

Every item-5 envelope did run this exact supply axis, so the grid exercised the
ratified window; but no measurement in them establishes the row, and asserting
coverage from a supply value the request itself set would be circular. The row is
therefore a **declared gap, uncited in `attest/item8.json` (owner: tracker #5)** —
the same reason it is a gap under `spec_rows.5`.

### Iq — `iq`

**Binding conditions:** assembled, self-biased block; all 5 corners × 3
temperatures × 3 supplies; settled.

<!-- figure: {"envelope":"../sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"anchor":"worst","printed":{"value":"41.007","unit":"uA","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json","kind":"extremum","measurement":"iq_a","extremum":"min","subset":{},"anchor":"best","printed":{"value":"19.581","unit":"uA","corner":"wcs/2.970V/-40C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json","kind":"count","subset":{},"status":"pass","anchor":"Target","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json","kind":"count","measurement":"iq_a","subset":{},"predicate":{"op":"<","value":20,"unit":"uA"},"anchor":"Stretch","printed":{"value":"2/45"}} -->

| Quantity | SIMULATED | Corner or set | Verdict |
|---|---|---|---|
| `iq_a` worst | **41.007 µA** | `bcs/3.630V/125C` | Target < 50 µA **met**; Fallback < 100 µA met |
| `iq_a` best | 19.581 µA | `wcs/2.970V/-40C` | — |
| settled | 45/45 pass (drift of \|i(Vvdd)\| over the last 0.5 ms below 1 pA at every point) | every point | Target |
| Stretch | met at 2/45 points | | < 20 µA not met at the worst corner |

**Evidence:** `sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json` (`klt sim`,
45/45 pass against the ratified Target bound).
**Post-layout (item 7):** `sim/pex-bandgap-top/envelopes/20261210T164421Z-c7eaba5.closed-loop-iq.json`,
pass 45/45, 41.02 µA worst at `bcs/3.630V/125C`
(measured on the previous extraction, before issue #343).

### Startup — `startup_self_starting`, `startup_time`

**Binding conditions:** release from `vdd` = 0; all 5 corners × 3 temperatures × 3
supplies; time to settle inside the band. `t_settle_s` is measured from the release
at `vdd` = 0 (so it includes the 200 µs ramp) to a ±1 % band on the settled `vref`.

<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"t_settle_s","extremum":"max","subset":{},"anchor":"worst","printed":{"value":"0.0001","corner":"wcs/2.970V/-40C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"t_settle_s","extremum":"min","subset":{},"anchor":"best","printed":{"value":"0.00007","corner":"bcs/3.630V/-40C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"det_release_ratio","extremum":"max","subset":{},"anchor":"det_release_ratio","printed":{"value":"0.0089","corner":"wcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"dvsns_v","extremum":"max","subset":{},"anchor":"dvsns_v","printed":{"value":"0.493","unit":"mV","corner":"bcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"extremum","measurement":"fb_headroom_v","extremum":"min","subset":{},"anchor":"fb_headroom_v","printed":{"value":"0.700","unit":"V","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json","kind":"count","subset":{},"status":"pass","anchor":"45/45","printed":{"value":"45/45"}} -->

| Quantity | SIMULATED worst | Corner | Criterion | Verdict |
|---|---|---|---|---|
| `t_settle_s` worst | **0.0001 s** (100 µs) | `wcs/2.970V/-40C` | Target < 1 ms | **met** |
| `t_settle_s` best | 0.00007 s (74 µs) | `bcs/3.630V/-40C` | — | — |
| `det_release_ratio` | 0.0089 | `wcs/3.630V/125C` | ≤ 0.2 (startup released) | pass |
| `dvsns_v` | 0.493 mV | `bcs/2.970V/125C` | ≤ 20 mV (loop closed) | pass |
| `fb_headroom_v` | 0.700 V | `bcs/3.630V/125C` | ≥ 0.05 V (`fb` not railed) | pass |
| all 45 points | 45/45 pass | every point | Target | pass |

The Fallback column carries no time, so `< 1 ms` is the only numeric bound graded.
The qualitative "self-starting" both columns share is graded on the three criteria
above, from the inherited source bench.

**Evidence:** `sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json`
(`klt sim`, 45/45 pass).
**Post-layout (item 7):** `sim/pex-bandgap-top/envelopes/20261210T165425Z-c7eaba5.closed-loop-startup.json`,
pass 45/45, `t_settle_s` 102 µs worst at `wcs/2.970V/-40C`.

### Area — no Row id

**Binding conditions:** the whole `bandgap_top` cell. Fallback and Target are both
"budget set after the first assembled floorplan"; **no budget number is ratified**,
so the row is `target-only` and the footprint below is a derived figure, not a
target. T1 item 2 (Layout) grades the cell, not corner verification.

| Quantity | Value | Source |
|---|---|---|
| bounding box | 248.0 × 134.345 µm | `layout/area.json` |
| footprint | 33 317.56 µm² | `layout/README.md`, decision record 0030 |
| merged drawn area | 25 054.20 µm² | `layout/area.json` |

**Evidence:** `evidence/item2.json` (T1 item 2 `met`: the committed
`layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds`, reproducibly generated).
What budget to ratify is a spec decision (`ROADMAP.md`, *Later*).

### Signoff — no Row id

**Binding conditions:** `klt drc`, `klt lvs`, `klt erc` on every cell and on the
top. The assembled block meets T1 items 3, 4 and 11.

| Column | Requirement | State | T1 item |
|---|---|---|---|
| Fallback | DRC clean, every LVS gap attributed to a filed klayout-tools issue | DRC **clean**. LVS `match` on the top and on the block's two supplies (below); the three leaf compares are `mismatch` on their documented hierarchy boundary — a leaf carries no substrate tap, so its bulks and resistor bodies sit apart from `vss` — and name no port on the runset's text layer either; each finding is attributed in `layout/lvs/README.md`, none waived. The two klayout-tools gaps this row used to carry are closed on the top: #9437 by the native-card conversion fix in `klt` 0.10.9 and #9438 by naming the top's ports on the runset's text layer (decision record [`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)); both causes the design owned were closed earlier, #291 by decision record [`0027`](../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md) and #290 by decision record [`0028`](../spec/decision-records/0028-lvs-reference-substrate-tie.md) | 3 `met`, 4 `met` |
| Target | DRC + LVS clean | **Partially evidenced**. All four DRC reports are clean. Top LVS matches and top ERC is clean. Standalone LVS reports `mismatch` for `amp`, `core` and `startup`. ERC evidence covers only the top. | 3, 4 and 11 `met` on the assembled block |

**Evidence:** `layout/sg13cmos5l-bandgap_top/drc.json` (`klt drc`, status `clean`,
0 violations, with its deck coverage disclosed: 7 layers in the stream without
rules and 24 rules skipped under the `sg13cmos5l` deck).
`layout/lvs/top.json` (`klt lvs`, `"engine": "klayout-runset"`, the PDK's own
runset at the pinned revision, klt 0.10.9, status `match`: 20 of 20 devices,
13 of 13 nets and 3 of 3 pins matched, `power_connectivity` `unchecked`, which
for a flat extraction reads as "does not apply", never "verified").
`vdd`/`VDD`, `vss`/`VSS` and `vref`/`VREF` are each paired by name in the
report's `net_correspondence`, which with the clean `klt erc` supply report
beside it is what T1 item 11 grades (`met`). The two
[diagnostic](../layout/lvs/diagnostics/top-9437.json) reports
([tied](../layout/lvs/diagnostics/top-9437-tied.json)) stay committed as the
history of how the `match` was reached: on the pre-label stream, the untied
one takes the item-1 netlist (16 of 20 devices matched, the resistors paired
with identical `w l ps b m` and their body nets differing) and the tied one
the reference decision record 0028 stages (20 of 20 devices and 13 of 13
nets, leaving only the three strict-port findings of klayout-tools#9438).

## Declared gaps and misses

Nothing is dropped from this report or from `attest/item8.json`. In the inventory a
row with no evidence is an `uncited_rows` entry that names the issue owning it, so
the gap is visible to the grader rather than removed from the row set.

| Row | Kind | State | Owner |
|---|---|---|---|
| `psrr_dc` | **Target miss** | 24/45 grid points below > 60 dB, worst 55.234 dB; Fallback met at all 45; still 24/45 post-layout | #265 (design response); attribution in decision record 0015 |
| `vref_untrimmed_line_3sigma` | unratified figure | measured by a partial mechanism; `ratified: false`; item 6 `partial_coverage` | bipolar and MOS mismatch sampling, `ROADMAP.md` *Later* |
| `vref_trimmed_line`, `trim` | declared gap, no bench | needs a trim network the design does not contain | #5 (tracker); `ROADMAP.md` *Later* |
| `supply` | declared gap, no result | Target met by construction; asserting it from the request's own supply would be circular | #5 (tracker); the LV stretch is `ROADMAP.md` *Later* |
| Area | no ratified budget | footprint derived; budget is a spec decision | #5 (tracker) |

The three `uncited_rows` entries name the T1 tracker #5: no dedicated work issue
exists for any of them as of this report, and `ROADMAP.md` files the trim network
and the LV supply stretch as spec questions before any bench could.

## Evidence index

Every envelope below is cited in `manifests/sg13cmos5l-bandgap.json` for the item
named. The eleven `klt sim`, `klt yield` and `klt pex` envelopes are exactly what
`attest/item8.json` cites; the last four are what the id-less Area and Signoff rows
point at. The Signoff citations establish DRC, LVS and supply ERC for the assembled
block. The full row still lacks passing leaf LVS and leaf ERC reports.

| Evidence | Produced by | Item | Rows |
|---|---|---|---|
| `sim/closed-loop-vref-pvt/envelopes/20261210T161702Z-c7eaba5.json` | `klt sim` | 5 | `vref_nominal` |
| `sim/closed-loop-vref-pvt-boxtc/envelopes/20261210T161932Z-c7eaba5.json` | `klt sim` | 5 | `tc_endpoint`, `tc_box` |
| `sim/closed-loop-psrr/envelopes/20261210T162056Z-c7eaba5.json` | `klt sim` (status `fail`) | 5 | `psrr_dc` |
| `sim/closed-loop-iq/envelopes/20261229T235500Z-ee36f9d.json` | `klt sim` | 5 | `iq` |
| `sim/closed-loop-startup/envelopes/20261210T162244Z-c7eaba5.json` | `klt sim` | 5 | `startup_self_starting`, `startup_time` |
| `sim/closed-loop-vref-mc/yield/20261210T171731Z-6733e7a.line.yield.json` | `klt yield` (status `reported`) | 6 | `vref_untrimmed_line_3sigma` |
| `sim/pex-bandgap-top/envelopes/20261210T162539Z-c7eaba5.closed-loop-vref-pvt.json` | `klt pex` | 7 | `vref_nominal` |
| `sim/pex-bandgap-top/envelopes/20261210T162741Z-c7eaba5.closed-loop-vref-pvt-boxtc.json` | `klt pex` | 7 | `tc_endpoint`, `tc_box` |
| `sim/pex-bandgap-top/envelopes/20261210T162931Z-c7eaba5.closed-loop-psrr.json` | `klt pex` (status `fail`) | 7 | `psrr_dc` |
| `sim/pex-bandgap-top/envelopes/20261210T164421Z-c7eaba5.closed-loop-iq.json` | `klt pex` | 7 | `iq` |
| `sim/pex-bandgap-top/envelopes/20261210T165425Z-c7eaba5.closed-loop-startup.json` | `klt pex` | 7 | `startup_self_starting`, `startup_time` |
| `evidence/item2.json` | `attest/make-item2-envelope.py` | 2 | Area |
| `layout/sg13cmos5l-bandgap_top/drc.json` | `klt drc` | 3 | Signoff |
| `layout/lvs/top.json` | `klt lvs` (status `match`) | 4, 11 | Signoff |
| `layout/sg13cmos5l-bandgap_top/erc_report.json` | `klt erc` (supply spec, `erc_status` `clean`) | 11 | Signoff |

## Grading and regenerating

`attest/item8.json` lists this report, the eleven Row ids of `spec_rows.5`, the
envelope(s) each row rests on, the three uncited rows and, per cited envelope, the
freshness command that re-derives it offline. `klt signoff --attest 8` writes
`evidence/item8.json`, which `manifests/sg13cmos5l-bandgap.json` cites for item 8;
CI re-runs it with `--check`, so an edit to this report or to any cited envelope
without re-attesting fails the build. The Area and Signoff rows have no Row id and
are outside the inventory's row set. Item 2 supplies the layout evidence for
Area. Items 3, 4 and 11 supply the assembled block's Signoff evidence. Commands: `attest/README.md`.
