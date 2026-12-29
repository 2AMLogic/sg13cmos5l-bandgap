# SG13CMOS5L maximal DRC audit

The assembled bandgap has **1,980 markers** under the pinned PDK's native maximal runset. The
largest group is 1,050 vertex markers on geometry off the 5 nm grid. Other findings include
undersized well taps, excessive tie spacing, and insufficient resistor-mask enclosure. This
supplemental audit uses the same four GDS streams as the curated reports. T1 item 3 cites the
curated top report, which grades clean on its 21 checked rules and lists 24 as inapplicable.
[Curated DRC scope](../README.md#drc-t1-item-3)

## Reproduce

Run from the root of a Git checkout. The native run needs bash, jq, gzip, sha256sum, the
combined PDK checkout specified by `sim/pdk.json`, and the following two KLayout installs. The
Python package reads the streams for klt. The standalone application executes the Ruby deck.
[PDK cold start, step 1](../../sim/README.md#cold-start)

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install klayout-tools==0.10.9 klayout==0.30.14
klayout -b -v                 # KLayout 0.30.12 on PATH, or set KLT_KLAYOUT_BINARY
layout/drc-maximal/run.sh
```

The runner sources `sim/env.sh` and checks the maximal file's SHA-256 **before** invoking DRC.
Each envelope records the input and deck hashes, selected top, switches, klt version, standalone
version and binary hash, and Python module version. The runner validates all five fresh
envelopes before publishing them. A genuine klt exit 3 with findings is a successful audit run.
A tool error, wrong fingerprint or failed control exits nonzero. Runtime and memory readings in
the preserved deck logs can vary between runs.

To check the committed results offline, run the following with stock Python 3. The check
rehashes the four design streams and the control and checks the runset fingerprint, complete
category set, tool versions, switches, per-rule counts and expected control finding. To inspect
a report, decompress the JSON directly.

```bash
python3 -I sim/tests/check-drc-maximal.py
gzip -dc layout/drc-maximal/top.json.gz | jq '{top, status, violation_count, rule_counts}'
```

### Deck and control

The deck is `ihp-sg13cmos5l/libs.tech/klayout/tech/drc/rule_decks/sg13cmos5l_maximal.drc` at
IHP-Open-PDK commit `f7bca32694fe3d58be0cc7d9df4b9f5db7161a14`, SHA-256
`e793b434ff6a2fc0fd44a3bbad3688ca6019aa89bdb8367632a848d1b6586bf9`. This file supplies
supplementary FEOL, BEOL, filler, recommended, latch-up and off-grid checks. The PDK's driver
runs the main rule tables, density and optional antenna decks separately. Those runs are outside
this audit. [Maximal
file](https://github.com/IHP-GmbH/IHP-Open-PDK/blob/f7bca32694fe3d58be0cc7d9df4b9f5db7161a14/ihp-sg13cmos5l/libs.tech/klayout/tech/drc/rule_decks/sg13cmos5l_maximal.drc)
· [PDK
driver](https://github.com/IHP-GmbH/IHP-Open-PDK/blob/f7bca32694fe3d58be0cc7d9df4b9f5db7161a14/ihp-sg13cmos5l/libs.tech/klayout/tech/drc/run_drc.py)

| Switches passed to every run | Effect in this file |
|---|---|
| `run_mode=deep`, `threads=1` | Hierarchical checks, one thread |
| `fillerRules=true`, `latchUpRules=true` | Enable the filler and latch-up sections |
| `no_recommended=false` | Enable recommended rules |
| `no_offgrid=true` | **Enable** off-grid checks. This file sets `offGridRules` to the result of comparing the option to the string `true`. |

The separate control GDS was written with timestamps disabled. It contains two boxes in
`short_extension`, in integer nm at 1 nm DBU. Activ (1/0) spans (0, 0)–(1000, 1000). GatPoly
(5/0) spans (100, −300)–(300, 1300). The left drain/source extension is 0.10 µm against the 0.23
µm minimum. The control produced exactly one `Act.c` marker. On the same bytes the pinned
curated deck returned clean. [Control stream](short-extension.gds) · [Two-box
precedent](https://github.com/2AMLogic/klayout-tools/issues/10705)

## Results

All five runs returned `violations`. The design tops are named `sg13cmos5l_bandgap_<cell>`. Each
gzip file contains the full klt JSON, including every marker and all 271 declared RDB
categories. These declarations alone cannot establish execution or applicability. klt records
finding-producing IDs under `coverage.checked` and carries `unmeasured_rule_execution` under
`coverage.unknown`. The control demonstrates execution of `Act.c`. The design streams have zero
markers for `Act.c`, `Cnt.f`, `Gat.a3` and `Gat.a4`.

| RDB rule or family | [Core](core.json.gz) | [Amp](amp.json.gz) | [Startup](startup.json.gz) | [Top](top.json.gz) | [Control](control.json.gz) |
|---|---:|---:|---:|---:|---:|
| Act.c | 0 | 0 | 0 | 0 | 1 |
| Act.d | 1 | 1 | 0 | 2 | 0 |
| LU.a | 3 | 3 | 0 | 6 | 0 |
| OffGrid.* | 340 | 0 | 710 | 1,050 | 0 |
| Rppd.b and pSD.n | 176 | 0 | 0 | 176 | 0 |
| Rhi.c | 0 | 0 | 159 | 159 | 0 |
| Sal.b | 76 | 0 | 122 | 198 | 0 |
| Sal.c | 124 | 0 | 188 | 312 | 0 |
| Sal.d | 8 | 0 | 4 | 12 | 0 |
| Sal.e | 24 | 0 | 6 | 30 | 0 |
| pSD.b | 35 | 0 | 0 | 35 | 0 |
| M1.d | 1 | 0 | 0 | 0 | 0 |
| **All markers** | **788** | **4** | **1,189** | **1,980** | **1** |

### Geometry and hierarchy

- **Grid.** The top counts are Cont 12, EXTBlock 182, GatPoly 186, Metal1 10, PolyRes 182,
  SalBlock 182, nSD 114 and pSD 182. One example is the core resistor vertex (45.000, 56.048)
  µm, on five coincident layers. The stripe planner uses integer nm. The startup contacts and
  metal at the resistor end inherit off-grid positions. The 10 startup Metal1 points also
  resolve to vertices of the merged metal. As a switch cross-check, setting `no_offgrid=false`
  and `latchUpRules=false` on a scratch top run removed exactly these 1,050 markers and the six
  `LU.a` markers. The other 924 persisted. [Stripe planner](../serpentine.py)
- **Shared N-well ties.** The `Act.d` boxes are centered at (22.50, 59.15) µm in core and
  (52.00, 39.00) µm in amp. Each `draw_well_tap` island measures 0.34 × 0.34 = 0.1156 µm²
  against 0.122 µm². The six `LU.a` markers identify PMOS diffusion beyond the 20 µm reach of a
  tie inside its well. For example, the core's far mirror leg spans x = 175–185 µm and shares
  the well tapped at x = 22.50 µm. Enlarging a tap to meet the area rule alone would leave the
  tie-distance finding to address. [Well-tap geometry](../common_sg13cmos5l.py) · [Core
  placement](../sg13cmos5l-bandgap_core/generate.py) · [Amp
  placement](../sg13cmos5l-bandgap_amp/generate.py)
- **Resistor implants.** The helper stamps the same body rectangles on GatPoly, PolyRes,
  EXTBlock, pSD and SalBlock, adding nSD on the high-value resistor. This gives zero implant
  enclosure at the common outer edges where 0.18 µm is required. `Rppd.b` and `pSD.n` each emit
  the same derived enclosure operation's 88 markers in core. `Rhi.c` checks the pSD/nSD
  enclosure for the startup resistor (159 markers). These counts include multiple IDs for the
  same geometry. [Resistor construction](../common_sg13cmos5l.py)
- **Silicide block.** The core's 0.400 µm gap between fold edges at x = 47.0 and 47.4 µm, and
  startup's 0.412 µm gap at x = 1.000 and 1.412 µm, are below the `Sal.b` minimum of 0.42 µm.
  Flush SalBlock and poly edges also miss the 0.20 µm `Sal.c` extension. At the core head near
  (45, 44) µm, the nearest contact edge at y = 43.88 µm leaves 0.12 µm against `Sal.e`'s 0.20
  µm. The **12 `Sal.d` markers remain unclassified**. They localize to the head/body junctions
  (eight core, four startup, emitted at assembly level on top). Isolate a head with its derived
  `GatPoly_res` edges and compare to the pinned PCell before deciding which edge is unrelated
  and what to change.
- **Q2 collector implant.** The eight cells of the Q2 row have seven neighboring pairs. The
  first pair of pSD rings ends at x = 126.70 and begins at x = 126.80 µm. The 0.10 µm gap is
  below `pSD.b`'s 0.31 µm. The pattern repeats every 6 µm and produces five markers per gap. [Q2
  placement](../sg13cmos5l-bandgap_core/generate.py)
- **Leaf port context.** The only leaf marker to disappear in the assembly is `M1.d`. The
  standalone core's `fb` pad at (−8.38, 59.90)–(−7.98, 60.10) µm measures 0.080 µm² against
  0.090 µm². The top route joins that pad. The merged Metal1 polygon containing its center
  measures 2.241 µm² in the assembled GDS. [Feedback
  routing](../sg13cmos5l-bandgap_top/generate.py)

### Follow-up evidence

The pinned curated top checks basic Activ, GatPoly, Metal1 and NWell rules. It lists seven
stream layers without rules (8/2, 8/25, 28/0, 44/0, 63/0, 111/0 and 128/0). The two 8/* entries
carry labels. The native markers also expose omissions on layers for which the curated deck has
*some* rules. Separate fixtures reproduce the missing Activ area, Metal1 grid and SalBlock
spacing checks. A 0.34 µm square on Activ, for example, is clean under curated DRC and fires one
native `Act.d`. The tool tracker records these fixtures and the earlier `Act.c` disclosure work.
[klayout-tools#11846](https://github.com/2AMLogic/klayout-tools/issues/11846) ·
[klayout-tools#10705](https://github.com/2AMLogic/klayout-tools/issues/10705)

A separate native run on the **source repository's own top GDS** at
`3d93d8cfc2d84f8cab6ef4080ca25a5d73810365` produced 750 markers with identical settings. It
reproduced the tap, latch-up, resistor-mask and Q2 findings, with 18 `Sal.b` markers and zero
off-grid markers. The lineage issue records the source SHA-256, counts and reproducer. This
port's top has 1,050 more grid markers and 180 more `Sal.b` markers than that source snapshot.
[sg13g2-bandgap#1013](https://github.com/2AMLogic/sg13g2-bandgap/issues/1013)
