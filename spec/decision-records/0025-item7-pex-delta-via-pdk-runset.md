# 0025: T1 item 7's delta runs through the PDK runset with the block's probe nets as pins — the spec suite is re-run post-layout, and the TC rows fail on the folded resistors

- **Status**: ratified, effective when the PR for issue #32 merges
- **Date**: 2026-12-07
- **Decided by**: Loom Builder agent, issue #32 (supersedes
  [`0012`](0012-post-layout-pex-extraction-gap.md) §1–§4; 0012's extraction
  records stay committed as history)
- **Numbering note**: 0024 is claimed by the in-flight PR #95 (issue #26) on its
  own branch; this record takes the next free number so the two cannot collide
  on merge. The gap is permanent and correct.

## Context

[`0012`](0012-post-layout-pex-extraction-gap.md) committed item 7's evidence as an
extraction and no delta, because the curated `sg13cmos5l` deck declares no bipolar class and
the extracted `bandgap_top` netlist lacked the core's three `pnpMPA` devices. Three upstream
gates it named have since closed, and the `klt` pin moved to the first PyPI release that
carries them:

- klayout-tools#5481 delivered `klt extract --engine klayout-runset`; #6559 put the same
  engine on `klt pex`, and #6606 let `--deck <curated>` attach that deck's lumped-RC parasitics
  to the runset devices by geometric net correspondence — the shape `klt signoff` grades
  (`parasitics_carried: true`; a bare runset leg is refused as `no_parasitics`).
- #7786 fixed net correspondence withholding parasitics from every net touching a poly
  resistor; #7787 fixed the merged leg's top subcircuit being written with zero pins.
- #6930 cut **0.10.0**, the first release with all of the above.

Re-measured on this host at that pin before any design work: `klt pex --engine
klayout-runset --deck sg13cmos5l --device-param …` on the committed stream extracts **20
device cards / 27 units**, `pnpMPA` 3 cards / 10 units, all 13 nets matched, 27 parasitic
cards attached, `params_not_carried: {}`, `model_mismatch: null` once the schematic is
flattened. The device inventory now matches; what remained was this repo's own work.

Two things still stood between that extraction and a `klt pex` **testbench-mode** delta, and
both are about names rather than devices:

1. **The extracted header's pins.** klt lists the declared pins alphabetically and, with
   `--rename-declared-pins`, renames a promoted net whose component labels contain exactly one
   declared name. The layout labels the amplifier-output net twice (`fb` at the core's pin,
   `out` at the amplifier's), and the sense nodes likewise (`sns1`/`in_n`, `sns2`/`in_p`), so
   the curated extractor joins them as `fb|out`, `in_n|sns1`, `in_p|sns2`. ngspice cannot
   reference a node whose name contains `|` in any expression form (measured: `v(a|b)`,
   `v("a|b")` and `vector("a|b")` all fail) — and the startup bench's graded criteria are taken
   on exactly those nodes. klayout-tools#7724 records the same harm and the remedy §2 uses.
2. **`det` is internal.** It sits inside `bandgap_startup` on the schematic leg
   (`v(xdut.xx3.det)`) and is a flat top-level net on the extracted leg.

## Decision

### 1. The route is the PDK runset with the curated deck merged on, and every measured parameter carried

`sim/pex-run.sh` (the extraction of record) and `sim/pex-delta-run.sh` (one bench's delta)
both run `klt pex --engine klayout-runset --deck-file <PDK>/…/sg13cmos5l.lvs --deck
sg13cmos5l --top sg13cmos5l_bandgap_top` at the `klt` 0.10.0 pin, with one `--device-param`
per parameter the runset measures (`sim/pex-bandgap-top/pex.json`): MOS `W`/`L`/`AS`/`AD`/`PS`/
`PD` onto `w`/`l`/`as`/`ad`/`ps`/`pd`, cross-declared as `docs/cli/extract.md` prescribes for
KLayout's `S G D B` call order onto a subcircuit declared `d g s b`; `pnpMPA` `A`/`P`/`m` onto
`a`/`p`/`m`; `rppd`/`rhigh` `w`/`l`/`ps`/`b`/`m`. `--pdk`/`--pdk-root` are never passed: the
runset engine refuses both by name. The extraction of record exits 0 only when the device
inventory matches **and** `parasitics_carried` is `true`; an extraction that attached no
parasitic card is NOT GRADEABLE by name.

### 2. The probe nets become pins, and the schematic leg is staged with the same header

`--pins vdd,vss,vref,fb,sns1,sns2,det --rename-declared-pins`. The four extra names are the
nets the item-5 benches measure; declaring them renames the joined nets to `fb`, `sns1`,
`sns2` and promotes all four, so the extracted header reads
`.SUBCKT sg13cmos5l_bandgap_top det fb sns1 sns2 vdd vref vss` and every net name is
SPICE-clean. The block's electrical interface is unchanged — `vdd`, `vss`, `vref` — the rest are
verification probe points.

On the schematic side, `sim/tools/pex_derive.py stage-dut` takes `cm5_stage_dut`'s output
(decision record 0013) and, for the delta run only, under `sim/build/`: re-headers the root
wrapper with that seven-pin list; promotes `det` to a pin of `bandgap_startup` and of its one
root call (a name binding, not a circuit change); and declares `.global sub!` inside the DUT
so `klt pex --flatten-schematic` keeps it global when it inlines the leaves — the flattener
honours only a global the DUT file declares, and a prefixed `Xx1.sub!` would leave every poly
resistor's bulk floating on the schematic leg (decision record 0014's tie lives in the deck).
`pex_derive.py deck` swaps the rendered deck's `Xdut vdd vref vss …` for `Xdut det fb sns1 sns2
vdd vref vss …`, and `pex_derive.py request` points the bench's committed `klt sim` request at
that deck with its `v(xdut.<pin>)`/`v(xdut.<leaf>.<pin>)` probes rewritten to the deck-level pin
names. Nothing under `design/` or a bench directory is edited; the item-5 benches keep their
decks, requests and envelopes.

**Measured, not assumed.** Across the five delta envelopes, all **1,485** schematic-side
values (every `(corner, measurement)` pair of the five item-5 grids) are bit-identical to the
cited item-5 envelopes' values. `sim/tests/test-pex-device-inventory.sh` re-derives that from
the committed files on every CI run.

### 3. Item 7 is cited from the five delta envelopes, all five, and grades what they say

`manifests/sg13cmos5l-bandgap.json` cites, for item 7, the list of five `klt pex` envelopes
`sim/pex-bandgap-top/envelopes/20261207T225206Z-50b6cad.<bench>.json`, each with the rows its
bench's graded measurements tag. `klt signoff` grades every member (`citations_graded`: three
`met`, two `unmet`) and the item **`unmet` / `check_failed`**. That is the intended outcome,
not an oversight: the grids are graded at the ratified Target column, and two rows miss it
post-layout.

The extraction of record (`20261207T225049Z-50b6cad`) is not itself cited: an `--extract-only`
report renders item 7 `nothing_checked`. Its job is to establish that the delta compares like
with like — the same 20 cards / 27 units as the schematic DUT — which
`sim/tools/pex_device_inventory.py` measures on every run. All six extractions (the record's
and the five delta runs') are byte-identical, so the delta records name the one committed
netlist.

### 4. What the deltas say, and what is done about it

**SIMULATED**, both legs over the item-5 grids on the Spot batch fleet (`--backend batch
--wait-for-capacity 600`, ngspice-47, models staged from the pinned libraries on every leg),
`klt` 0.10.0, PDK pin `f7bca326…`, commit `50b6cad`:

| Row | Post-layout | Worst, extracted leg | Schematic leg, same grid |
|---|---|---|---|
| `vref_nominal` | pass 45/45 | settle residual 27 nV, `wcs`/2.97 V/−40 °C | 7.4 nV |
| `tc_endpoint` | **FAIL** 15/15 | **129.03 ppm/°C**, `bcs`/3.63 V | 38.76 ppm/°C, pass |
| `tc_box` | **FAIL** 15/15 | **129.52 ppm/°C**, `bcs`/3.63 V | 39.19 ppm/°C, pass |
| `psrr_dc` | fail 23/45 | **56.06 dB**, `wcs`/2.97 V/125 °C | 55.25 dB, 24/45 fail |
| `iq` | pass 45/45 | **36.73 µA**, `bcs`/3.63 V/125 °C | 41.09 µA |
| `startup_self_starting` | pass 45/45 | ratio 0.00938, \|Δsns\| 0.439 mV, headroom 0.684 V | 0.00890, 0.494 mV, 0.701 V |
| `startup_time` | pass 45/45 | **102 µs**, `wcs`/2.97 V/−40 °C | 100 µs |

Closed-loop `vref` (typ / 3.30 V / 27 °C, `closed-loop-vref-pvt`): **1.16518 V** against
1.19696 V on the schematic leg, **−2.66 %** (−2.05 … −3.55 % over the grid).

**The TC miss is attributed, and it is a layout finding, not a spec one.** The runset
measures the serpentine resistors as R1 `w=2u l=40.055u b=15 ps=0.408u`, R2 `w=2u l=13.85u
b=5 ps=0.4u`, RPU `w=1u l=43.704u b=31 ps=0.412u`; the PDK model values a folded resistor as
`leff = (b+1)·l + (2/κ·w_eff + ps)·b`, κ = 1.85. `(b+1)·l + b·ps` reproduces each schematic
nominal `l` to the digit (647.0, 85.1, 1411.3 µm — the fold's length conservation holds), but
the model adds `b·2/κ·w`: **+5.0 %, +12.7 %, +2.4 %** in effective length, because this fold's
leg boxes already contain the corner squares while the PDK's own `rppd` PCell draws them as
separate links. R1/R2 is the ΔV_BE gain ratio, so the PTAT term falls against the CTAT V_BE:
the −2.66 % and the 34 → 124 ppm/°C are this. Filed as issue #286 with the measurements; the
fold construction is shared with `sg13g2-bandgap`'s `layout/common.py`. Fixing it is a layout
change (items 2 and 3 re-attest, these deltas re-run), not an item-7 edit.

**No bound is edited, no extracted card is hand-edited, and no row is relaxed.** The three
passing benches are cited beside the two failing ones because a single passing citation would
render item 7 `met`, which is the cherry-pick this record forbids. `psrr_dc`'s post-layout
miss (23 of 45; the schematic leg's 24) is decision record 0015's finding, moved by −0.6 …
+2.1 dB, not a parasitic effect.

### 5. The disclosures the runset route makes are stated, not papered over

- `body_bias: "not_assessed"`, counts `null`: the runset engine never runs the floating-body
  check — a statement that nothing was measured, never a measured zero. On the committed
  netlist every `sg13_hv_pmos` body is on `vdd` and every `sg13_hv_nmos` body on `vss` (the
  fourth node of all 14 MOS cards), so the condition that would make the resimulation
  physically wrong is not present; the claimant reads it, as item 7's note requires.
- `instance_params_not_carried`: `sg13_hv_nmos`/`sg13_hv_pmos`: `m`, `ng` — the runset measures
  neither for a MOS, and the schematic cards set them to the PDK subcircuits' own defaults
  (`1`), so nothing differs electrically. Every measured parameter is carried.
- `substrate_return`: `vsubs`, `runset: null`, 1e12 Ω tie — the ground capacitors return to a
  separate substrate node DC-tied to SPICE ground; its connection to a runset device body is
  unverified, and `klt signoff` carries that on the citation.
- The merged leg's parasitic model is coarser than the curated engine's own star: one series
  `R` into one ground `C` per matched net, devices attached to the net directly, so no wire
  resistance sits in a signal path. `extraction.model` is quoted verbatim in every record.
  The deltas above are device-geometry and net-capacitance effects.
- The curated parasitic deck's own content hash is not reported on a merged leg
  (`provenance.deck` is the runset's); the `klt` pin is what pins that deck, since it ships
  inside the klt build.

### 6. The klt pin moves to 0.10.0 everywhere it is recorded

`sim/pex-bandgap-top/pex.json`, `manifests/README.md`, `.github/workflows/signoff.yml`, and
`attest/item9.json`'s tool pin (whose `--check` fails on a pin mismatch, so the item-9 envelope
is re-attested on a provisioned host and a new smoke record is committed with it). Items 9 and
10 are re-attested at the new pin and the signoff record regenerated from the new citation;
the Hermit suggestion to drive the CI install literal from `pex.json` is not taken, because the
CI pin is the grader's for every item, not item 7's alone.

## Alternatives considered

- **`--measure-command` with a per-leg node map** (`sim/pex-bandgap-top/README.md`'s earlier
  route). It hands each leg its own deck, so the joined names would have needed no pin
  promotion — but `klt pex` then computes `model_mismatch` against a hierarchical reference
  (non-null on hierarchy alone), the envelope carries no `testbenches[]`/`sides` evidence, and
  the harness would own the 45-point submission on both legs. Testbench mode with the probe
  nets as pins keeps every disclosure `klt pex` makes and the batch submission in one place.
- **Quoting the joined names in the probes.** No ngspice expression form addresses a node
  containing `|` (measured), so the graded startup criteria could not have been taken on the
  extracted leg at all.
- **Marking the internal-node measurements `sides: "schematic"`.** `dvsns_v`,
  `det_release_ratio` and `fb_headroom_v` are `startup_self_starting`'s graded criteria; a
  schematic-only row is `skipped`, which would leave that row unverified post-layout while
  reading as covered.
- **Hand-renaming the extracted netlist's nets.** Forbidden by #32's Out of Scope and
  unnecessary: the rename is `klt pex`'s own (`--rename-declared-pins`), applied to declared
  labels.
- **Carrying only `w`/`l` for the resistors, or the schematic's straight-bar parameters.** A
  delta over default- or mis-sized devices is not a post-layout delta (`docs/cli/extract.md`),
  and a hand-edited extracted netlist is not evidence. The resistor parameters are carried as
  measured; what they do to the rows is the finding, filed (#286) rather than tuned away.
- **Citing one passing envelope.** Item 7 would read `met` on `closed-loop-startup` alone; the
  manifest cites all five so the TC and PSRR misses are in the report.
- **Keeping the extraction-only citation beside the deltas.** It renders `nothing_checked` and
  says nothing the deltas do not; the extraction of record stays committed as the device-set
  proof and is cited nowhere.

## Consequences

- T1 item 7 is graded from real post-layout evidence for the first time in this repo:
  `unmet` / `check_failed`, with `tc_box`, `tc_endpoint` and `psrr_dc` the failing rows.
  `t1_met_count` stays 4; the `klt` pin is 0.10.0.
- The 0012-era extraction records (`20261113T123950Z-8422e4d`, `20261123T113843Z-2e66606`,
  `20261123T211655Z-3e72491`) stay committed, append-only, as the history of the curated-deck
  gap; their three-pin netlists are still checked against `sim/runner-lib.sh`'s wrapper and the
  runset-era netlist against `pex.json`'s `pins` (`sim/tests/test-grid-benches.sh`, check 6).
- The folded-resistor finding is now the blocker on item 7 (#286). A repaired stream
  regenerates the GDS (items 2/3 re-attest), `sim/pex-run.sh` and the five delta runs re-run,
  and the manifest's item-7 citation moves to the new envelopes; nothing in this record's
  route changes.
- `sim/pex-delta-run.sh` is the template for any future item-7 delta: a bench added to
  `pex.json`'s `delta.benches` with a probe outside the pin set is refused by name.
- One generic tool observation from this run, not blocking, is filed under the friction
  protocol as klayout-tools#9391 rather than worked around: a merged runset leg's `provenance.deck` is the runset's,
  so the curated parasitic deck that supplied the R/C cards carries no content hash in the
  envelope (the `klt` pin is what pins it here). The model binding the `klt sim` envelopes
  carry is available for a delta leg from the runner side — each leg's
  `sides.<side>.environment.remote.runner_model_inputs` equals the item-5 envelope's staged set
  hash for hash under the pinned PDK stamp, which `sim/tests/test-pex-device-inventory.sh`
  asserts — but the client-side `staged_model_inputs` list is not surfaced on a `klt pex`
  envelope. The joined-name remedy this record uses (`--pins … --rename-declared-pins`) is
  klayout-tools#7724's.
