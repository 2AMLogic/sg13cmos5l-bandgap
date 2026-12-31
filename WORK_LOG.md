# Work Log

Chronological record of merged PRs and closed issues, maintained by the Guide
triage agent. Newest first.

## Archives

- [2026-10](work_log/WORK_LOG_2026-10.md)

## Entries

### 2026-12-31

- **PR #347**: sim: share the Monte Carlo deck fixture with the temperature benches
- **Issue #342** (closed): Share the existing Monte Carlo SPICE fixture with the temperature benches

### 2026-12-29

- **PR #344**: chore(loom): resync installed Loom to v0.20.203
- **PR #341**: sim: test finite-step PTAT trim on per-die vref(T) curves
- **PR #339**: feat(sim): run both loop-gain grids of the stability bench; shard the pulse grids to the fleet ceiling (issue #331)
- **PR #336**: sim(mc-temp): per-die vref(T) Monte Carlo results, is one-point trim enough (#332)
- **PR #337**: Audit the four CMOS5L bandgap streams with native maximal DRC
- **PR #338**: chore(loom): resync installed Loom to v0.20.200
- **PR #335**: chore(loom): resync installed Loom to v0.20.199
- **Issue #340** (closed): Test the regulator’s 8 mV trim proposal on per-die PTAT curves
- **Issue #332** (closed): Run the per-die temperature Monte Carlo and decide if one-point trim is enough
- **Issue #333** (closed): Run the pinned PDK's sg13cmos5l_maximal.drc runset on sg13cmos5l-bandgap_{core,amp,startup,top}.gds with a negative control

### 2026-12-28

- **PR #330**: chore(loom): resync installed Loom to v0.20.196

### 2026-12-26

- **PR #327**: chore(loom): resync installed Loom to v0.20.187
- **PR #326**: chore(loom): resync installed Loom to v0.20.186
- **Issue #320** (closed): Decide whether to drop the uncalled serpentine planner from layout/_klayout_builder_base.py (179 lines, diverges from the pinned copy)

### 2026-12-25

- **PR #325**: chore(loom): resync installed Loom to v0.20.184
- **PR #323**: sim: add per-die vref(T) Monte Carlo bench (#318)
- **PR #322**: sim: closed-loop stability bench for the committed bandgap (#319)
- **Issue #319** (closed): Measure loop stability of the committed bandgap over the 45-point PVT grid
- **Issue #318** (closed): Measure per-die vref over temperature: does a one-point trim at 27 C remove the spread?

### 2026-12-24

- **PR #315**: chore(loom): resync installed Loom to v0.20.176

### 2026-12-22

- **PR #313**: chore(loom): resync installed Loom to v0.20.165
- **PR #311**: chore(loom): resync installed Loom to v0.20.164

### 2026-12-21

- **PR #310**: docs: align the README status with the five post-layout comparisons
- **PR #308**: docs: refresh the roadmap to 2026-12-21
- **PR #307**: feat(layout): name top ports on the runset text layer and grade ERC ties through their contacts
- **Issue #309** (closed): Bring the README maturity statement up to date with the five post-layout comparisons
- **Issue #36** (closed): T1 item 11 (power delivery): klt erc supply spec for bandgap_top (vdd, vss, substrate ties) plus LVS supply pairing
- **Issue #99** (closed): Share one deck fixture per distinct supply stimulus: the grid benches' five templates carry three distinct card bodies

### 2026-12-17

- **PR #304**: Bump Repo Skills 0.26.1 -> 0.29.20

### 2026-12-16

- **PR #302**: chore(loom): resync installed Loom to v0.20.144
- **PR #300**: chore(loom): resync installed Loom to v0.20.136

### 2026-12-13

- **PR #298**: chore(loom): resync installed Loom to v0.20.125

### 2026-12-10

- **PR #297**: feat(lvs): tie the top-cell LVS reference's poly-resistor bodies to vss, derived from the item-1 netlist at run time
- **PR #296**: fix(sim): record a refused Monte Carlo shard beside its envelope
- **PR #294**: feat(design): migrate the restated serpentine resistor cards so LVS can pair R1, R2 and RPU
- **Issue #290** (closed): LVS: tie the top-cell reference poly-resistor bodies to VSS
- **Issue #295** (closed): sim/mc-run.sh leaves a dangling envelope when the fleet refuses a shard (batch_no_capacity)
- **Issue #291** (closed): LVS: the item-1 resistor cards describe straight bars (l, b=0) while the layout now draws PDK-convention serpentines the runset measures as (l, b, ps) — model-equivalent, never parameter-equal, so the resistors cannot pair under the PDK's exact compare (the LVS half 0026 §4 left to #29)

### 2026-12-08

- **PR #293**: chore(loom): resync installed Loom to v0.20.112
- **PR #292**: feat(lvs): commit klt lvs reports for all four cells and cite the top for T1 item 4
- **PR #288**: fix(layout): draw the folded poly resistors in the PDK's serpentine convention — post-layout TC passes again (issue #286)
- **PR #95**: feat(design): attest T1 item 1 on a normalized netlist-freshness gate
- **PR #289**: feat: aggregate the per-row bandgap characterization report and attest T1 item 8
- **Issue #29** (closed): T1 item 4 (LVS clean): klt lvs of bandgap_top against its schematic netlist, with rppd and pnpMPA gaps attributed
- **Issue #286** (closed): layout: the folded poly resistors double-count every bend under the PDK serpentine model — post-layout vref −2.7 %, TC 34 → 124 ppm/°C
- **Issue #26** (closed): T1 item 1 (design sources): attest the pinned SG13CMOS5L core/amp/startup/top schematics and derived netlists (or migrate them under decision record 0002)
- **Issue #33** (closed): T1 item 8 (characterization report): aggregated per-row bandgap characterization with evidence links

### 2026-12-07

- **PR #287**: feat(sim): run the T1 item-7 post-layout delta through the PDK runset and cite it (issue #32)
- **PR #285**: chore(loom): resync installed Loom to v0.20.108
- **PR #283**: docs(sim): annotate the four remaining envelope-citing bench READMEs
- **PR #284**: test(sim): compare the full shared request body across the four MC campaigns
- **PR #282**: chore(loom): resync installed Loom to v0.20.103
- **PR #279**: chore(loom): resync installed Loom to v0.20.101
- **PR #281**: refactor(sim): move the item-7 record writer out of the heredoc
- **PR #277**: docs: restate psrr-op worst case to 55.248 dB, re-attest item 9
- **Issue #32** (closed): T1 item 7 (post-layout verification): klt pex re-run of the closed-loop row benches on the extracted bandgap_top
- **Issue #107** (closed): sim: annotate the other four envelope-citing bench READMEs for the documented-figure checker
- **Issue #278** (closed): Collapse the four Monte Carlo campaign requests into one base request plus per-campaign deltas in bench.json
- **Issue #280** (closed): Call the PEX record writer directly from the offline fixtures
- **Issue #114** (closed): docs: the closed-loop PSRR worst case is now printed two ways — 55.248 dB in the bench README, 55.249 dB in seven other documents

### 2026-12-05

- **PR #161**: docs: add decision record 0019 — the declared spec_rows.5 set is eleven, not nine
- **PR #271**: chore(loom): resync installed Loom to v0.20.92
- **PR #270**: docs: add decision record 0023 — item 9 narrows 13 to 10
- **Issue #126** (closed): Decision record 0017 §1 states the drafted (pre-#98) inventory figures its own §3 supersedes
- **Issue #108** (closed): spec: decision record 0011 §5 reports the declared row set as nine; the manifest declares eleven, and the same paragraph implies seven
- **PR #263**: chore(loom): resync installed Loom to v0.20.87

### 2026-12-04

- **Issue #168** (closed): psrr_dc design iteration: bench a candidate amplifier change against the measured mechanism (record 0015) on the 45-point grid, without touching the committed design
- **PR #268**: sim(psrr-cand): record six batch grids and complete candidate comparison
- **PR #266**: feat(sim): bench the mirror-loaded amplifier and measure its unstable response
- **Issue #256** (closed): Validate the Monte Carlo negative control before writing a successful yield record
- **PR #257**: fix: check the yield report's premise before writing the run record
- **Issue #258** (closed): Use the shared deck renderer for the local Vref probe so ampersands survive in include paths
- **PR #260**: fix(sim): render the local Vref probe deck with the shared renderer
- **PR #254**: chore(loom): resync installed Loom to v0.20.84

### 2026-12-03

- **PR #247**: fix(sim/tests): move the corner lib check into the validated corners walk
- **Issue #245** (closed): Remove the duplicate model-library walk that aborts both offline bench suites

### 2026-12-02

- **PR #240**: refactor(sim/tests): consolidate bench.json, placeholder, record and corners checks into bench_checks
- **Issue #238** (closed): Deduplicate post-#192 bench-check blocks across test-grid-benches.sh and test-mc-bench.sh

### 2026-11-30

- **PR #226**: test(sim/tests): reword the fifth #220 CASES row's stale comment
- **Issue #225** (closed): sim/tests: the fifth #220 CASES row's comment describes a fixture-loop re-read that #215 already removed
- **PR #224**: fix(sim/tests): report a non-JSON bench.json as FAIL, not a traceback
- **Issue #220** (closed): sim/tests: an unreadable (non-JSON) bench.json still ends test-grid-benches.sh (fixture-only closed-loop-psrr-op) and test-mc-bench.sh on a traceback at their bare load
- **PR #221**: fix(sim/tests): fail by name on a bench.json whose top level is not an object
- **Issue #215** (closed): sim/tests: a bench.json that is not a JSON object ends both bench suites on a traceback (.get on the top level, before any shape guard)
- **PR #223**: fix(sim): read the pex envelope's provenance null-tolerantly
- **Issue #219** (closed): sim/pex-run.sh reads provenance.deck with the .get("deck", {}) form PR #216 removed, and deck=null is committed in 28 of 31 envelopes
- **PR #218**: fix(sim/tests): fail by name on an absent grid bench.json spec_rows
- **Issue #214** (closed): sim/tests: an absent grid bench.json spec_rows still ends test-grid-benches.sh on a traceback (cited-envelope block re-subscripts it)
- **PR #217**: fix(sim/tests): fail by name on a wrong-typed kind, criteria, osdi or stat_scale_params
- **PR #216**: fix(sim): null-tolerant environment reads, shared append-only guard
- **Issue #211** (closed): sim/tests: a wrong-typed kind, criteria, osdi or stat_scale_params passes the bench suites silently (their value is never read)
- **Issue #210** (closed): sim/mc-yield.sh keeps two inline append-only loops, and grid-run.sh reads `environment` without the `or {}` guard mc-run.sh uses

### 2026-11-29

- **PR #212**: fix(sim/tests): fail by name on a wrong-typed grid bench.json value
- **PR #209**: test(sim/tests): pin a non-string bench.json testbench as FAIL-by-name
- **Issue #207** (closed): sim/tests: pin a wrong-typed `testbench` as a CASES row (fixed by #206, unpinned)
- **Issue #205** (closed): sim/tests: a wrong-typed grid bench.json value still tracebacks (bench, deck_substitutions, spec_rows, expected_failure)
- **PR #208**: refactor(sim): share deck, osdi and append-only runner plumbing
- **PR #206**: fix(sim/tests): report a wrong-typed bench.json value as FAIL by name
- **Issue #203** (closed): Deduplicate shared runner plumbing across sim/grid-run.sh, sim/mc-run.sh, and sim/pex-run.sh into sim/runner-lib.sh and cm5_record.py
- **Issue #202** (closed): sim/tests: a wrong-typed bench.json, yield-limits or spec_row value still tracebacks (.get on non-dict, unhashable)
- **PR #201**: fix(sim/tests): report a wrong-typed request value as FAIL, not a traceback
- **Issue #197** (closed): sim/tests: a wrong-typed container or leaf in a bench request still tracebacks (.get on non-dict, type coercion)
- **PR #188**: chore: resync installed Loom surfaces

### 2026-11-28

- **PR #198**: fix(sim/tests): name a malformed bench request as FAIL, not a traceback
- **PR #193**: test: share bench-validation checks between the grid and MC suites
- **PR #196**: fix(sim): sort the MC placeholder loop and correct the grid header's control count
- **PR #191**: docs: point install-once Loom surfaces at 2AMLogic/loom
- **Issue #194** (closed): sim/tests: a malformed committed request still tracebacks instead of printing FAIL at two remaining sites
- **Issue #192** (closed): Deduplicate shared bench-validation logic in test-grid-benches.sh and test-mc-bench.sh
- **Issue #195** (closed): sim/tests: MC suite's placeholder PASS lines emit in set-iteration order, and the grid header's CM5_DUT_PINS control count is stale
- **Issue #189** (closed): Install-once Loom surfaces still point at rjwalters/loom after the org move to 2AMLogic

### 2026-11-24

- **PR #185**: ci: pin klayout alongside klt in the signoff job
- **PR #182**: attest: measure item 2 regenerated hash by rerunning the generators
- **Issue #184** (closed): Pin klayout for the item-2 fresh-rerun check in signoff.yml
- **Issue #67** (closed): Remove the tautological --regenerated default from attest/make-item2-envelope.py: the item-2 regeneration claim is true by construction

### 2026-11-23

- **PR #183**: layout: keep pnpMPA collector bottom contacts clear of side columns
- **PR #181**: spec: index decision record 0021 and require every record in the README index
- **PR #179**: sim: drop the unread model_files inventory from pdk.json
- **PR #178**: chore: stop vendoring the T1 checklist — the pinned klayout-tools release selects it
- **PR #175**: fix(layout): draw the pnpMPA base tie as real geometry and drop its nSD markers (DR-0022)
- **Issue #180** (closed): spec/README.md's decision-record list omits 0021-remove-vendored-tiers-checklist.md (landed unindexed in #178)
- **Issue #177** (closed): layout(pnpMPA): collector-ring bottom contact row overlaps side columns at corners (20 non-square Cont polygons)
- **Issue #170** (closed): pnpMPA base rings carry zero contacts: the base tie does not exist as drawn (draw_pnpmpa cont_array underflow at w=1u l=2u)
- **Issue #81** (closed): Remove the vendored manifests/design-evidence-tiers.md: byte-identical to the checklist bundled in the pinned klayout-tools wheel
- **Issue #66** (closed): Remove the unread model_files table from sim/pdk.json: fifth copy of the PVT section list, with a host-dependent column

### 2026-11-21

- **PR #174**: docs(layout): add SG13CMOS5L layer numbers section to layout README
- **Issue #172** (closed): Dangling cross-reference: layout/README.md has no "SG13CMOS5L layer numbers" section
- **PR #171**: measure: pnpMPA base-tie probe — ring-free runset recognition succeeds; base rings carry zero contacts (#166)
- **Issue #166** (closed): Scratch probe: does bandgap_top without the ten pnpMPA base-ring nSD shapes derive pnpMPA on the PDK runset and still grade its base tie? (decision record 0018 reopen condition)

### 2026-11-20

- **PR #169**: feat(layout): migrate the ERC supply spec, split ties per well population, commit the clean klt 0.8.0 report
- **Issue #167** (closed): T1 item 11, ERC half: migrate the klt erc supply spec for bandgap_top, declare ties per well population, and commit the report (does not wait on the item-4 LVS report)

### 2026-11-19

- **PR #163**: docs(spec): complete the decision-record index in spec/README.md
- **Issue #162** (closed): spec: spec/README.md's decision-record list names 5 of 16 records — complete it or say it is a highlights list
- **PR #157**: docs: name each closed-loop PSRR bench's raw values in sim/README
- **PR #155**: docs: classify worst-case row in per-corner table as extremum
- **Issue #156** (closed): sim/README.md:423 quotes one bench's raw value for a two-bench comparison
- **Issue #153** (closed): sim/README.md: say whether an extremum row inside a per-corner table is a cell or an extremum before #107 annotates closed-loop-psrr-op

### 2026-11-18

- **PR #152**: docs: restate closed-loop PSRR worst case to conservative rounding at unratified sites
- **PR #149**: ci: add the merge_group trigger to the required-check workflow(s)
- **Issue #148** (closed): Merge queue: add the merge_group trigger to the required-check workflow(s)
- **Issue #135** (closed): post-verdict.sh: the final head.sha read has no timeout, so one hung connection stalls a verdict indefinitely
- **PR #146**: docs: ratify DR-0018 — keep the #240 nSD rings, disclose runset-engine pnpMPA blindness
- **Issue #145** (closed): PDK runset cannot recognise the committed layout's pnpMPA devices: the #240 nSD rings sit in bjt_derivations.lvs's pnp_exclude, so pnp_b derives empty

### 2026-11-17

- **PR #141**: chore(loom): resync installed Loom to v0.19.1306
- **PR #140**: sim: check decision-record numbering for prefix collisions and H1 mismatches
- **Issue #123** (closed): spec: two decision records now claim the number 0016; record-number uniqueness is unguarded after five renumbers
- **PR #138**: spec: scope the vref-mc re-take "only ... differ" claim (issue #124)
- **Issue #124** (closed): spec/target-spec.md: scope the vref-mc re-take "only ... differ" claim (8 ungraded one-LSB values fall outside it)

### 2026-11-16

- **PR #120**: sim: re-take the vref-mc campaign on the wrapped-DUT staging; fix its internal-node probes
- **PR #133**: chore(loom): resync installed Loom to v0.19.1302
- **Issue #115** (closed): Re-take the closed-loop-vref-mc campaign on the wrapped-DUT staging (post-#83/#84 arrangement)

### 2026-11-15

- **PR #131**: test: assert bench.json deck_template and testbench resolve to the same file
- **Issue #119** (closed): sim: no check asserts bench.json's `deck_template` and `testbench` resolve to the same file (both bench suites)
- **PR #128**: fix: sign-aware left boundary in documented-figure literal presence
- **Issue #127** (closed): sim: literal_present accepts a sign-flipped figure (a positive printed literal is satisfied by its negative in prose)
- **PR #125**: fix: admit a sentence-ending period in documented-figure literal presence
- **Issue #121** (closed): sim: boundary-aware literal presence rejects a figure that ends a sentence
- **PR #111**: sim: share one deck fixture across grid benches on an identical supply stimulus
- **PR #118**: fix: checker accounts every decimal, rounds keyed cells to nearest, matches literals boundary-aware
- **PR #117**: test: require the ratified PVT axes on check 8's reference bench
- **PR #102**: chore: drop the ten expired .gitkeep placeholders under the grid benches
- **PR #82**: sim: measure the untrimmed line (3σ) with a controlled Monte Carlo and cite it for T1 item 6
- **Issue #113** (closed): sim: documented-figure coverage summary understates the unverified set, and bound rounding is applied to non-extent keyed_to values
- **Issue #109** (closed): Check 8's reference bench has no presence guard on supply_v / temperature_c
- **Issue #97** (closed): Remove the ten expired .gitkeep placeholders under the five grid benches' evidence directories
- **Issue #31** (closed): T1 item 6 (Monte Carlo): closed-loop vref mismatch MC (N >= 300 per point) as klt yield evidence for the untrimmed-line row
- **PR #112**: docs: state the declared spec-row denominator as eleven, not nine
- **PR #110**: sim: commit the documented-figure checker with claim annotations (cell, count, range, pct_change, extremum)
- **Issue #105** (closed): README.md and manifests/README.md say "four of the nine declared rows" are gaps; the manifest declares eleven
- **Issue #103** (closed): sim: commit the documented-figure checker and extend it to prose counts, percentage summaries and rounding

### 2026-11-14

- **PR #106**: test: guard the whole corners mapping across grid benches (check 8)
- **PR #104**: docs: state committed layout, extraction and silicon status in README
- **PR #98**: sim: attribute the psrr_dc Target miss to the mirror's output conductance against the amplifier's rail tracking
- **Issue #101** (closed): Compare the whole corners mapping in test-grid-benches.sh check 8: supply_v and temperature_c are copied five ways with no guard
- **Issue #94** (closed): README status paragraph says nothing is laid out or extracted, but the layout, DRC and a post-layout extraction are on main
- **Issue #93** (closed): Attribute the PSRR @ DC Target miss: operating-point evidence at the failing 2.97 V and 3.30 V points
- **Issue #90** (closed): Reconcile the two lists of the offline test suite: attest/item10.json misses test-smoke-request.sh, so CI never runs it
- **PR #96**: test: attest test-smoke-request.sh and assert every offline suite is inventoried
- **PR #92**: docs: roadmap as of 2026-11-13
- **Issue #47** (closed): Run sim/smoke/run_smoke.sh once on a toolchain host and diff record keys after runner-lib refactor

### 2026-11-13

- **Issue #87** (closed): Remove the `netlist_source: "extracted"` label from sim/smoke/run_smoke.sh: a hand-written deck declared post-layout
- **PR #89**: sim: drop the false `extracted` provenance label from the smoke request
- **Issue #83** (closed): The decks' `Vsub sub! vss` tie does not reach the DUT: rppd/rhigh bulk nodes are instance-local and held only by rshunt
- **PR #85**: sim: declare `sub!` global so the item-5 decks' Vsub tie reaches the DUT's resistor bulks
- **Issue #80** (closed): Make the item-5 benches runnable on an extracted bandgap_top: .SUBCKT-wrapped DUT and measurements addressable on both legs
- **PR #84**: sim: wrap the staged DUT in .SUBCKT sg13cmos5l_bandgap_top and address bench nodes on both legs
- **Issue #71** (closed): Wire package.json test/check:ci to the four sim/tests suites: the Loom-template stubs report 'No tests configured' and exit 0
- **PR #76**: build: run the sim/tests suites from pnpm test and check:ci
- **PR #79**: sim: commit the item-7 pex extraction and the device inventory that blocks its delta
- **Issue #64** (closed): Remove fetch-era leftovers from the closed-loop vref runner: dead gh gate, scratch copy, stale DUT wording
- **PR #78**: sim: drop the dead gh gate and call the shared pin/stage helpers from the vref probe
- **Issue #61** (closed): Test that the five grid requests' §PVT corner sections agree with each other and with check-model-sections.py REQUIRED
- **PR #77**: test: tie the grid requests' corner sections to the checker's REQUIRED
- **Issue #70** (closed): Remove template-era .gitignore rules for flow/, cocotb, a sim harness and per-corner logs that this repo does not have
- **PR #75**: chore: drop .gitignore rules for a flow, cocotb and sim harness this repo lacks
- **Issue #30** (closed): T1 item 5 (corner verification): 45-point closed-loop benches for the nominal, TC (box and endpoint), PSRR, Iq and startup rows as klt sim envelopes
- **PR #72**: sim: run the five closed-loop PVT grids and cite them for T1 item 5
- **PR #68**: docs(spec): state §PVT section names as verified at the dev pin; record the install-shape hazard
- **PR #65**: sim: drop the vref deck's SPICE title line and record the first closed-loop vref
- **PR #63**: docs(sim): record the PVT corner and mismatch sections as resolved at the pinned PDK revision
- **Issue #62** (closed): Retire the spec PVT caveat: section names are now verified at the dev pin
- **Issue #19** (closed): Record the first closed-loop vref run (sim/closed-loop-vref-pvt/run.sh) on a host with the pinned PDK
- **Issue #15** (closed): Verify the spec's corner and mismatch model sections resolve at the pinned IHP dev revision

### 2026-11-12

- **PR #58**: Bump Repo Skills 0.25.10 -> 0.26.1

### 2026-11-07

- **PR #56**: Bump Repo Skills 0.25.1 -> 0.25.10

### 2026-11-06

- **PR #54**: test: offline exit-code test for check-model-sections.py, attested in item 10
- **Issue #53** (closed): Add an offline test for check-model-sections.py and run it and test-runner-lib.sh in CI

### 2026-11-01

- **PR #51**: Bump Repo Skills 0.24.7 -> 0.25.1

