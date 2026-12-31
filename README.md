# sg13cmos5l-bandgap

A CMOS bandgap voltage reference on
[IHP SG13CMOS5L](https://github.com/IHP-GmbH/IHP-Open-PDK), the CMOS-only,
reduced-metal-stack sibling of IHP's SG13G2 130 nm open PDK — designed by AI
agents driving [klayout-tools](https://github.com/2AMLogic/klayout-tools) and
the open-source xschem + ngspice flow.

**Status: specification ratified (issue #2); the schematic is now simulated
across the full PVT corner grid (issue #30,
[`0011`](spec/decision-records/0011-corner-verification-pvt-grids.md)) — seven
of the eleven spec rows carry measured corner evidence, one ratified Target
(PSRR @ DC) is missed on that evidence, and the untrimmed accuracy row also
carries a seeded, controlled Monte Carlo (issue #31,
[`0016`](spec/decision-records/0016-statistical-mc-sections-and-window.md))
measured at **±5.6 % (3σ)** by a mechanism this PDK only partly provides,
while the trimmed line remains a declared gap. The layout is committed and DRC
clean with the deck's coverage limits disclosed
([`layout/README.md`](layout/README.md)); the assembled top matches its
schematic in LVS (20 / 20 devices, 13 / 13 nets, 3 / 3 pins) and its supply
ERC is clean, while the three standalone leaf LVS compares still mismatch
([`0029`](spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)).
Five post-layout comparisons are committed, one per PVT bench, each the
extracted netlist re-run against its own schematic leg over the whole grid:
four pass at every point and PSRR @ DC misses its ratified Target at 24 of 45
points, the schematic's own miss
([`characterization/report.md`](characterization/report.md),
[`manifests/sg13cmos5l-bandgap.signoff.json`](manifests/sg13cmos5l-bandgap.signoff.json)).
All five comparisons used the preserved top GDS `eeebb2819201…`. The
#343 repair changed the resistor cards and parasitics, so the current top
`e29b7cae…` still needs all five comparisons.
Nothing is measured in silicon here.** The work
starts from the SG13CMOS5L branch already carried in
[sg13g2-bandgap](https://github.com/2AMLogic/sg13g2-bandgap), not from a
blank page.

**Built agent-native.** Every specification, decision record, testbench, and
line of documentation here is produced by AI agents working from a ratified
spec and an append-only evidence trail — not human-authored work that agents
merely assisted with. Verification is the product: every claim traces to a
recorded result under PVT corners. Where the agents hit friction with the
open-source tooling — most often
[klayout-tools](https://github.com/2AMLogic/klayout-tools) — that friction is
filed as a public issue against the tool itself, so the fix benefits everyone
using SG13CMOS5L, not just this repo.

## Why this block, on this PDK

This is a **port, not a new design.** The bandgap is the fleet's most mature
block — [gf180-bandgap](https://github.com/2AMLogic/gf180-bandgap),
[sky130-bandgap](https://github.com/2AMLogic/sky130-bandgap) and
[sg13g2-bandgap](https://github.com/2AMLogic/sg13g2-bandgap) — so the spec
structure, the verification harness and the decision-record trail are known
quantities. The PDK is the variable, not the design.

SG13CMOS5L differs from SG13G2 in exactly the ways that matter to a
reference:

- **No HBT.** The SG13G2 core is built around the `npn13G2` SiGe HBT, which
  SG13CMOS5L does not offer. The only bipolar device is the parasitic
  `pnpMPA`, whose model card puts its current gain near unity. The core
  therefore follows the grounded-collector parasitic-PNP shape of the gf180
  and sky130 bandgaps, as `sg13g2-bandgap`'s decision record 0004 already
  argued.
- **No MIM capacitor.** Compensation and filtering use MoM or MOS
  capacitors only.
- **Shared front-end devices.** The MOS, `pnpMPA` and resistor models are
  the same as SG13G2's, so the device-level reading done in `sg13g2-bandgap`
  carries over directly; what changes is the back-end metal stack.

The klayout-tools SG13CMOS5L deck is young. Part of this canary's job is to
find what it cannot check yet and file those gaps upstream — never to route
around them.

## Inherited from sg13g2-bandgap

`sg13g2-bandgap` is the master for this block by lineage. Its SG13CMOS5L
branch — `spec/porting-plan-sg13cmos5l.md`, decision records 0004 and 0005,
`design/sg13cmos5l/`, the `sim/sg13cmos5l-*` benches and the
`layout/sg13cmos5l-*` cells — is the starting point. It is **pinned**, not
migrated: [`reuse.lock.json`](reuse.lock.json) names the commit
([`0002`](spec/decision-records/0002-sg13g2-bandgap-branch-reuse.md)), so the
block is designed once. Sibling commits read: [`spec/porting-plan.md`](spec/porting-plan.md).

## Target specification (RATIFIED, targets only; see issue #2)

Ratified by [`spec/decision-records/0001-target-spec-ratification.md`](spec/decision-records/0001-target-spec-ratification.md);
binding conditions, planned testbenches, the PVT box, model files and
per-row evidence status are in [`spec/target-spec.md`](spec/target-spec.md).
Port parity: the row shapes mirror `sg13g2-bandgap`'s ratified table; the
values that depend on the bipolar device are derived here, not copied. Every
row below is a *target*, not a result; `spec/target-spec.md`'s Status column
says which rows now have SG13CMOS5L evidence and what it measured. **Nothing
in the table below is edited by a measured result** — a measurement is
evidence against a row, never a new ratified number.

| Parameter | Fallback | Target | Stretch |
|---|---|---|---|
| Output reference | nominal set by the core's TC-null point, untrimmed line only | nominal at the TC-null point; untrimmed line (3σ) from the device-mismatch Monte Carlo on this core; trimmed line with a 1-point trim at 27 °C | tighter trimmed line |
| Trim | none (untrimmed line only) | 1-point @ 27 °C, magnitude only; range and resolution derived from this core's Monte Carlo | — |
| Temp coefficient (−40…125 °C) | < 100 ppm/°C | < 50 ppm/°C | < 20 ppm/°C |
| PSRR @ DC | > 50 dB | > 60 dB | > 70 dB |
| Supply | 3.3 V ±10% (HV devices) | 3.3 V ±10% (HV devices) | 1.2 V (LV devices) |
| Iq | < 100 µA | < 50 µA | < 20 µA |
| Startup | self-starting | self-starting, < 1 ms | — |
| Area | budget set after the first assembled floorplan | budget set after the first assembled floorplan | — |
| Signoff | DRC clean, every LVS gap attributed to a filed klayout-tools issue | DRC + LVS clean | — |

Measured against those targets (all **simulated**, batch fleet, worst case
over the corner grid — see `spec/target-spec.md` for the binding corner and
the cited envelope of each).

**Not all of these figures describe the current circuit.** The #343 layout
repair changed the resistor cards and parasitics
([`0030`](spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md)). Every row of
the next table has been re-simulated on it (the schematic grids). The Monte
Carlo figures below, and every post-layout figure, were simulated on the netlist from
before the repair and are not results for the current circuit until #343's
re-runs land:

| Row | Fallback | Target | Worst measured | Target verdict |
|---|---|---|---|---|
| Temp coefficient, box | < 100 ppm/°C | < 50 ppm/°C | 40.626 ppm/°C | met |
| Temp coefficient, endpoint | < 100 ppm/°C | < 50 ppm/°C | 40.307 ppm/°C | met |
| PSRR @ DC | > 50 dB | > 60 dB | 55.235 dB | **not met** (fallback met) |
| Iq | < 100 µA | < 50 µA | 41.007 µA | met |
| Startup | self-starting | self-starting, < 1 ms | 100 µs, 45/45 self-starting | met |

The untrimmed-line (3σ) row is now measured too, by the statistical Monte Carlo
bench `sim/closed-loop-vref-mc` (issue #31,
[`0016`](spec/decision-records/0016-statistical-mc-sections-and-window.md)):
9 points × 300 seeded draws, a deterministic zero-spread control that reproduces
the corner grid exactly, and a known-bad control the statistics detect.

| Row | Target | Measured (SIMULATED) |
|---|---|---|
| Output reference, untrimmed line | untrimmed line (3σ) from the device-mismatch Monte Carlo | mean 1.19485 V, σ 22.27 mV → **mean ± 3σ = ±5.59 %**, about 13× the 10.53 mV corner envelope |

It is **not** a ratified number and **not** the full device-mismatch Monte Carlo
the Target names: `pnpMPA` has no per-instance mismatch model in this PDK, so the
bipolar matching term — normally the dominant one — cannot be sampled at all, and
the MOS mismatch sections are gated behind an instance parameter no `klt sim`
request can set. The spread that *is* measured is dominated by resistor mismatch,
which `cornerRES.lib res_stat` does sample per instance. The row is therefore
declared `ratified: false` and T1 item 6 grades `partial_coverage`, never `met`.

On the **Trim** row's condition — "a trim is ratified only if the untrimmed MC
shows a trimmable offset" — the result is **indicated, not demonstrated**, and it
does not edit the row. What is measured: the spread is device-drawn and large
(±67 mV pooled at 3σ, ±87 mV at the worst point), and it comes from a resistor
ratio rather than drift. What argues against the simple reading, also measured:
per-point σ scales with temperature — 15.7/16.3/15.0 mV at −40 °C,
20.2/19.8/21.5 mV at 27 °C, 27.3/28.2/29.0 mV at 125 °C, by supply, about 1.8×
across the range — which is the signature of a gain error on the PTAT term rather
than of a temperature-independent offset. That campaign draws new dice at every
point, so it could not follow one die over temperature.

A second campaign did (issues #318, #332,
[`sim/closed-loop-vref-mc-temp/`](sim/closed-loop-vref-mc-temp/README.md)): one
−40…125 °C sweep per die, 300 dice at each of three supplies, with an **ideal**
correction fitted once at 27 °C (SIMULATED). A PTAT-shaped correction removes
about 98 % of the σ at both endpoints, and 300 of 300 dice at each supply stay
inside the [1.18945, 1.19998] V evidence window over the whole sweep. A constant
offset or an output scaling removes only 72–76 % and leaves 55–57 % inside;
untrimmed, 9–11 % are inside. The PTAT margin is thin: at 3.63 V the lowest die
is 57 µV above the window's edge and the 3σ residual bound, 7.65 mV, exceeds the
7.51 mV the window allows below the trim target. The window is not a spec limit,
bipolar and MOS pair mismatch are not sampled, and no trim network exists, so the
trimmed-line row and the Trim sweep itself remain unevidenced.

Maturity ladder: tooling resolved → spec ratified → schematic simulated
across PVT → layout DRC/LVS-clean → post-layout re-verification → shuttle
seat → measured silicon. **Current position: post-layout re-verification,
reached and not cleared.** The layout rung is held by the assembled block
only: all four cells are DRC clean, the top matches in LVS and its supply ERC
is clean, and the three standalone leaf LVS compares still mismatch
([`0029`](spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)).
On the post-layout rung each of the five PVT benches has been re-run on the
extracted netlist against its own schematic leg: `vref_nominal`, `iq`,
`startup_self_starting`, `startup_time`, `tc_box` and `tc_endpoint` pass at
every point, and `psrr_dc` misses its ratified Target at 24 of 45 points, the
schematic leg's own 24. That is why T1 item 7 grades `unmet` /
`check_failed` and the rung is not cleared
([`characterization/report.md`](characterization/report.md),
[`manifests/sg13cmos5l-bandgap.signoff.json`](manifests/sg13cmos5l-bandgap.signoff.json));
the figures were measured on the preserved top GDS `eeebb2819201…` (see
*Post-layout verification* under Reproduce). The untrimmed accuracy row's
statistical evidence remains schematic-only, and nothing is measured in
silicon.

## Tool flow

- **Design and simulation**: xschem + ngspice, SG13CMOS5L models (installed
  inside a combined IHP-Open-PDK checkout, because the shared device
  symbols and models link to the SG13G2 tree).
- **Layout, DRC, LVS, extraction**: klayout-tools (`klt`).

## Reproduce

Every figure the repo produces is **simulated**, and each record names its
corner and testbench — except the assembled-top area (`layout/area.json`) and
the post-layout extraction of record (`sim/pex-run.sh`), which are
**layout-derived** and labelled as such: they come from geometry and deck
coefficients, not from a simulator. All commands run from the repo root; the
full cold start (PDK pin, ngspice, OSDI build) is in
[`sim/README.md`](sim/README.md) and is not repeated here.

- **Smoke bench** (models load and converge, typ / 27 °C / 3.3 V): after the
  cold start, `source sim/env.sh && sim/smoke/run_smoke.sh`.
- **Closed-loop `vref` bench, single corner** (typ / 27 °C / 3.30 V, local):
  `source sim/env.sh && sim/closed-loop-vref-pvt/run.sh`.
  Prerequisites: [`sim/closed-loop-vref-pvt/README.md`](sim/closed-loop-vref-pvt/README.md).
  First measured figure: `vref` = **1.19696 V** (simulated, typ / 27 °C /
  3.30 V, closed loop, settled), record
  `sim/closed-loop-vref-pvt/records/20261113T100202Z-4bfcd8b.json`; it is the
  27 °C point, not the TC-null nominal ([`0009`](spec/decision-records/0009-output-reference-nominal-first-measured.md)).
- **The five PVT grids** (T1 item 5): `source sim/env.sh && sim/grid-run.sh <bench>`
  for each of `closed-loop-vref-pvt`, `closed-loop-vref-pvt-boxtc`,
  `closed-loop-psrr`, `closed-loop-iq`, `closed-loop-startup`. Each submits its
  committed request to the Spot batch fleet and appends a raw `klt sim` envelope
  plus a record. Grids never run as a local `ngspice` loop. What each bench
  grades, and why: [`sim/README.md`](sim/README.md) §PVT grids and each bench's
  own README.
- **Post-layout verification** (T1 item 7): `source sim/env.sh && sim/pex-run.sh`
  extracts the committed top GDS through the PDK's own LVS runset with the
  curated deck's parasitics merged on, at the pinned `klt` version, and exits 0
  when the extracted netlist holds the design's 20 cards / 27 units (`pnpMPA`
  included). `source sim/env.sh && sim/pex-delta-run.sh <bench>` then re-runs one
  item-5 bench on both legs over its grid on the fleet and appends a `klt pex`
  delta envelope and record. Five such deltas are committed, one per item-5
  bench, and item 7 grades **`unmet` / `check_failed`** on them: four pass —
  the TC rows at every unit, since the folded resistors were redrawn in the
  PDK's own serpentine convention
  ([`0026`](spec/decision-records/0026-pdk-serpentine-fold-convention.md),
  [#286](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/286)) — and
  `psrr_dc` still misses its Target at 24 of 45, the schematic's own miss.
  **Which layout they measured:** all five ran on the
  [preserved top GDS](sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds)
  (`sha256:eeebb2819201…`). Adding three port texts produced the pre-repair
  stream `sha256:c5e5000437a3…` with an equivalent extraction
  ([`0029`](spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md) §6).
  The #343 repair produced `sha256:e29b7cae…`. Its
  [extraction](sim/pex-bandgap-top/records/20261229T204315Z-81b5556.json)
  has different resistor cards and parasitics. All five deltas need fresh
  schematic and extracted runs.
  Each cited delta, its verdict and the GDS hash it was measured on are listed
  under item 7 (`citations_graded`) in
  [`manifests/sg13cmos5l-bandgap.signoff.json`](manifests/sg13cmos5l-bandgap.signoff.json);
  the per-row post-layout figures are in
  [`characterization/report.md`](characterization/report.md). What that does
  and does not establish:
  [`sim/pex-bandgap-top/README.md`](sim/pex-bandgap-top/README.md) and
  [`0025`](spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md).
- **Signoff record** (T1 grading): regenerate it as described in
  [`manifests/README.md`](manifests/README.md).
- **Offline checks** (no PDK, no ngspice, no network): `pnpm -s test` runs every
  suite in `sim/tests/` in order and stops at the first failure; `pnpm -s check:ci`
  is the same entry point under the name the CI/role docs use. Without node,
  run one suite directly, e.g. `bash sim/tests/test-env-pdk-store.sh`.

## T1 status

The T1 evidence tier is graded by `klt signoff`, not restated here. The
verdict of record is
[manifests/sg13cmos5l-bandgap.signoff.json](manifests/sg13cmos5l-bandgap.signoff.json);
see [manifests/README.md](manifests/README.md) for how it is regenerated.

Item 5 (full corner verification) is `unmet` / `check_failed`, blocked by two
distinct things the report names separately. Four of the eleven declared spec
rows are named **gaps** with no evidence at all. And one row that does have
evidence, `psrr_dc`, **misses its ratified Target** at 24 of its 45 points, so
it is a failed row rather than a covered one. Every other covered row is
**derived** from the envelopes' own `spec_row` tags. The grids are graded at
the ratified Target column throughout; see
[`0011`](spec/decision-records/0011-corner-verification-pvt-grids.md) §2 and §5.

Item 7 (post-layout verification) is `unmet` / `check_failed` on five **cited**
`klt pex` delta envelopes, one per item-5 bench (decision records
[`0025`](spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md) and
[`0026`](spec/decision-records/0026-pdk-serpentine-fold-convention.md)). The
extraction holds the design's own 20 device cards / 27 units — `pnpMPA`
included, through the PDK's own LVS runset at the `klt` 0.10.0 pin — and each
bench was re-run on both legs over its whole grid, the schematic leg reproducing
the item-5 envelopes bit for bit. Post-layout, `vref_nominal`, `iq`,
`startup_self_starting`, `startup_time`, `tc_box` and `tc_endpoint` pass at
every point — the TC rows at 28–41 ppm/°C against 27–41 on the schematic leg —
and `psrr_dc` still misses its Target at 24 of 45, the schematic leg's own 24.
The first delta run found the TC rows at 117–130 ppm/°C and attributed it to the
folded poly resistors' PDK serpentine parameters
([#286](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/286)): #173's fold
drew the corner squares inside the legs, so the PDK runset-plus-model path
counted every bend twice. The resistors are now drawn in the PDK's own
serpentine convention (decision record
[`0026`](spec/decision-records/0026-pdk-serpentine-fold-convention.md)), and
their extracted cards value at the schematic's `l` within 0.002 %. The item-1
cards say the same since decision record
[`0027`](spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md),
which restated them as drawn and re-ran this evidence on them. No bound is
edited and no extracted card is hand-edited to make a row pass. The earlier
extraction-only state is recorded in
[`0012`](spec/decision-records/0012-post-layout-pex-extraction-gap.md).

## Repo layout

```
spec/          ratified spec + decision records + porting plan
design/        schematics / netlists (xschem)
sim/           testbenches + PVT corner results (ngspice)
manifests/     T1 block manifest, signoff record
attest/        attestation inventories (signoff inputs)
evidence/      generated per-item evidence records
layout/        GDS + DRC/LVS reports (klayout-tools driven)
measurements/  silicon characterization (empty until tape-out)
```

## License

Apache License 2.0 — see [LICENSE](LICENSE).
