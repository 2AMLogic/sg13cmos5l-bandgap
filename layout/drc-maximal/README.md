# SG13CMOS5L maximal DRC audit

The four bandgap streams have **zero markers** under the pinned PDK's native maximal runset
(issue #343). klt reports a marker-free run as `coverage_unknown`, not `clean`, because a
declared category does not show that its rule executed. This supplemental audit uses the same
four GDS streams as the curated reports. T1 item 3 cites the curated top report, which grades
clean on its 21 checked rules and lists 24 as inapplicable.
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

The control returned `violations` and the four design runs `coverage_unknown` with no marker.
The design tops are named `sg13cmos5l_bandgap_<cell>`. Each
gzip file contains the full klt JSON, including every marker and all 271 declared RDB
categories. These declarations alone cannot establish execution or applicability. klt records
finding-producing IDs under `coverage.checked` and carries `unmeasured_rule_execution` under
`coverage.unknown`. The control demonstrates execution of `Act.c`.

| RDB rule or family | [Core](core.json.gz) | [Amp](amp.json.gz) | [Startup](startup.json.gz) | [Top](top.json.gz) | [Control](control.json.gz) |
|---|---:|---:|---:|---:|---:|
| Act.c | 0 | 0 | 0 | 0 | 1 |
| **All markers** | **0** | **0** | **0** | **0** | **1** |

### What was cleared (issue #343)

The first audit (#337, at `4e95508`) found these. The repairs are from
`2AMLogic/sg13g2-bandgap` (decision record
[`0030`](../../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md)).

| Before: rule (top count) | Cause | Repair |
|---|---|---|
| `OffGrid.*` (1,050) | serpentine planned in whole nm | gap and stripe on the 5 nm grid; R1/R2/RPU cards restated |
| `Rppd.b`, `pSD.n` (176), `Rhi.c` (159) | implant drawn flush with the poly | one implant mask enclosing body, bends and heads by 0.18 um |
| `Sal.b/c/d/e` (552) | per-stripe silicide block, wide heads, close contacts | merged block with 0.2 um extension, stripe-width heads, contacts 0.2 um out |
| `pSD.b` (35) | Q2 collector rings 0.10 um apart | Q2 pitch 6.0 to 6.25 um |
| `LU.a` (6), `Act.d` (2) | one small tie per long well | more well ties, 0.36 um islands |
| `M1.d` (core leaf only, 1) | undersized `fb` pad | pad 0.40 x 0.24 um |

The `Sal.d` markers that the first audit left unclassified cleared with the stripe-width heads.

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
