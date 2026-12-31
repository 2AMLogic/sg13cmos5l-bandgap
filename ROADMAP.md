# Roadmap

A CMOS bandgap voltage reference on IHP SG13CMOS5L, ported from
`sg13g2-bandgap`'s SG13CMOS5L branch; the PDK and the tools are the variable,
not the design. The deliverable is the klayout-tools T1 checklist graded by
`klt signoff` on all eleven items against the ratified Target column of
[`spec/target-spec.md`](spec/target-spec.md), with every simulated figure
labelled as simulated and traceable to a committed testbench and corner. Each
gap the SG13CMOS5L deck or `klt` shows on the way is filed on klayout-tools,
never routed around, and each finding on the circuit goes to `sg13g2-bandgap`,
where the block is designed once.

Status as of 2026-12-21, `main` @ `db9dceb`.

This file says what comes next and why. The verdict of record stays
[`manifests/sg13cmos5l-bandgap.signoff.json`](manifests/sg13cmos5l-bandgap.signoff.json),
per-row evidence stays in [`spec/target-spec.md`](spec/target-spec.md) and
[`characterization/report.md`](characterization/report.md), and the
label-derived queue stays in [`WORK_PLAN.md`](WORK_PLAN.md), which is a
generated snapshot of the tracker and not direction. Where the signoff record
or the spec disagree with this file, they win. Tracker: #5 (its checklist table
was derived on 2026-10-17 and predates everything below).

## Where it stands

`klt signoff` at the `klt` 0.10.9 pin grades **8 of 11** T1 items `met`.

| # | Item | Verdict | Evidence or gap |
|---|---|---|---|
| 1 | Design sources | **met** | `evidence/item1.json`, on the normalized freshness gate of record [`0024`](spec/decision-records/0024-item1-netlist-freshness-gate.md) (#26) |
| 2 | Layout | **met** | `evidence/item2.json`; top GDS regenerated from `layout/*/generate.py` (record `0007`, #27) |
| 3 | DRC clean | **met** | `layout/sg13cmos5l-bandgap_top/drc.json`, `clean`, with the deck's coverage limits disclosed in [`layout/README.md`](layout/README.md) (#28) |
| 4 | LVS clean | **met** | `layout/lvs/top.json`, `match` on the `klayout-runset` engine; the citation carries a `partial_coverage` qualification, 42 deck device classes `declared_not_recognized` (#29, records `0027`, `0028`, `0029`) |
| 5 | Corner verification | unmet / `check_failed` | Five `klt sim` envelopes. Seven of the eleven declared rows are graded; six pass and `psrr_dc` fails its Target at 24 of 45 points. Four rows are declared gaps (#30, records `0011`, `0019`) |
| 6 | Monte Carlo | unmet / `partial_coverage` | `klt yield` report cited, sample size sufficient, negative control detected. The untrimmed-line figure is unratified and the trimmed line is a declared gap (#31, record `0016`) |
| 7 | Post-layout | unmet / `check_failed` | Five `klt pex` delta envelopes. Four benches pass on the extracted leg; `psrr_dc` misses at 24 of 45, the schematic's own miss (#32, records `0025`, `0026`) |
| 8 | Characterization report | **met** | `evidence/item8.json` over [`characterization/report.md`](characterization/report.md) (#33) |
| 9 | Testbenches shipped | **met** | `evidence/item9.json` (#34) |
| 10 | Repo hygiene | **met** | `evidence/item10.json` (#35) |
| 11 | Power delivery | **met** | `layout/sg13cmos5l-bandgap_top/erc_report.json` plus item 4's LVS report (#36, records `0020`, `0029`) |

The closed-loop schematic simulations use two revisions. The box-TC, PSRR, Iq
and startup grids have been rerun with the repaired resistor cards of [decision record 0030](spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md).
TC worst is 40.626 ppm/°C box at `bcs` / 3.63 V (< 50, met).
Iq meets the < 50 µA Target at all 45 points, worst 41.007 µA at
`bcs` / 3.63 V / 125 °C. Startup settles in 100 µs worst case at
`wcs` / 2.97 V / −40 °C (< 1 ms, met). `vref` measures 1.19692 V at typ / 27 °C / 3.30 V (45/45 settled; not yet
cited, pending the Monte Carlo rerun whose window reads that grid).
**PSRR @ DC misses** its > 60 dB Target at 24 of 45 points, worst 55.235 dB
at `wcs` / 2.97 V / 125 °C; the Fallback (> 50 dB) is met at all 45.

The other figures below come from the earlier schematic (decision record
`0027`) and await reruns under #343. The
untrimmed line is simulated at mean 1.19485 V, σ 22.272 mV (±5.59 % at 3σ,
2700 draws), by a mechanism the PDK only partly provides, so it is evidence and
not a ratified number. Nothing is measured in silicon.

The three unmet items come down to three independent causes, and none is
startable in this repository today:

- **`psrr_dc`** fails items 5 and 7. Its mechanism is attributed (record
  [`0015`](spec/decision-records/0015-psrr-dc-attribution.md)) and a candidate
  amplifier change was benched (#168,
  [`sim/closed-loop-psrr-cand/`](sim/closed-loop-psrr-cand/README.md)): it
  clears 60 dB at 45 of 45 points, worst 63.879 dB, but the loop is unstable at
  the worst corner (−69.4° simulated phase margin), so it is not adopted.
- **The statistical and trim rows** keep items 5 and 6 unmet by design. The
  design contains no trim network, `pnpMPA` has no per-instance mismatch model
  in this PDK, and the MOS mismatch sections are gated behind an instance
  parameter no `klt sim` request can set (README, record `0016`).
- **The `supply` row** keeps item 5 unmet on its own. Its Target is met by
  construction (HV device rating, inherited), not by a result. Every item-5
  bench sets the supply itself, so running the ratified 2.97 / 3.30 / 3.63 V
  axis exercises that input and cannot verify the row (record
  [`0011`](spec/decision-records/0011-corner-verification-pvt-grids.md) §2).
  The gap stays with `psrr_dc` passing and the mismatch and trim rows closed.
  It is owned by the tracker #5 and has no work issue
  (`characterization/report.md`).

Before the #343 layout repair changed the resistor cards and parasitics, the
design's loop was stable at all 45 points on the schematic and on the extraction
by the loop-gain rule (SIMULATED, 2026-12-29,
[`sim/closed-loop-stability/`](sim/closed-loop-stability/README.md), #331):
phase margin at least 31.60° schematic and 32.98° extracted, gain margin at
least 7.93 dB and 6.88 dB, both worst at `wcs` / 3.63 V / −40 °C. The supply-pulse
collections returned 30 of 45 schematic points and 15 of 45 extracted points.
All 45 agree with the stable loop-gain verdict. The other pulse points and both
half-step grids had no result at collection. The loop-gain result does not
depend on them. The spec has no stability row, so nothing is graded, and this is
not a result for the current circuit: both legs have to be re-run (#343) before
it serves as the baseline for the #265 stability check. Finishing the pulse grids
stays open on #331.

The README's opening status paragraph and maturity-ladder line trail the signoff
record: they still say no schematic-vs-extracted delta is producible and place
the block at "schematic simulated across PVT", while items 4, 7, 8 and 11 carry
the evidence above.

## Now

Nothing is dispatchable: the tracker holds no `loom:issue` and no open pull
request. The one open work issue is blocked (see Blocked and waiting). The
single item below is a seed with no issue yet.

1. **Bring the README status paragraph and maturity-ladder line up to the
   signoff record.** No issue yet. Done when both agree with
   `manifests/sg13cmos5l-bandgap.signoff.json` and `evidence/item10.json` is
   regenerated, since the README is in the item-10 hygiene inventory.

## Next

- **Adopt the source-approved PSRR revision (#265, `loom:important`).** Starts
  when its blocker clears. Done when the design source pin moves to the
  accepted upstream revision, the netlists, layout, LVS reference and
  extraction are regenerated, DRC and LVS are re-verified, the item-5 grids and
  item-7 deltas are re-run with per-row binding corners recorded, loop
  stability is verified on the schematic and the extraction, and the affected
  attestations and the signoff record are refreshed. Relaxing the row is not an
  option agents hold (`0011`, rejected alternatives).

## Later

- **A device-mismatch Monte Carlo that samples the bipolar and MOS pairs.**
  First question: can the `mm_ok`-gated mismatch sections be reached from a
  `klt sim` request, and does the PDK carry any per-instance `pnpMPA`
  mismatch model at all? Record `0016` reports no to both at the current pins.
- **Trim network and the trimmed-line and Trim rows.** The per-die question is
  answered on simulated curves (#332,
  [`sim/closed-loop-vref-mc-temp/`](sim/closed-loop-vref-mc-temp/README.md)):
  an ideal PTAT-shaped correction fitted at 27 °C keeps 300 of 300 dice per
  supply inside the evidence window over −40…125 °C, with little margin at
  3.63 V; an ideal offset or output scaling keeps only 55–57 %. Next question:
  what trim element gives a PTAT-shaped step, at what range and resolution? The
  numeric trimmed-line limit and the trim design are still to be ratified.
- **Area budget.** The spec sets it "after the first assembled floorplan"; that
  floorplan exists (`layout/area.json`, 248.0 × 134.345 µm bounding box,
  33 317.56 µm²). No budget is ratified. A spec decision, not agent work.
- **1.2 V LV-device supply stretch.** Needs an LV-flavour re-derivation of the
  core and amplifier (`spec/target-spec.md`).

## Blocked and waiting

- **#265** waits on
  [sg13g2-bandgap#875](https://github.com/2AMLogic/sg13g2-bandgap/issues/875):
  a stable revision accepted and merged by the circuit owner, with its commit
  and the disposition of the amplifier NMOS resize in
  [sg13g2-bandgap#435](https://github.com/2AMLogic/sg13g2-bandgap/pull/435)
  recorded on #265 before any layout or evidence is regenerated.
- **Item 5 `met`** waits on more than #265. Its four declared gaps (the
  untrimmed line, the trimmed line, Trim, and `supply`) keep it unmet after
  `psrr_dc` passes, which record `0011` §5 calls the intended outcome.
- **Item 6 `met`** waits on mismatch models and a request route this PDK pin
  and `klt sim` do not provide, and on a trim network the design does not have.
- **Item 7 `met`** waits on #265. `psrr_dc` is its only failing citation and
  it declares no gap rows, so it grades `met` if the adopted revision passes
  `psrr_dc` on the extracted netlist as well as the schematic and the other
  four extracted benches still pass. A pass on the schematic alone leaves item
  7 unmet.
- **#74** is a standing digest issue, not work. **#5** is the tracker.

## Not planned

- A redesign of the core. The block is designed once in `sg13g2-bandgap`; a
  cell changes here only by a pinned reference or a migration with a decision
  record ([`CLAUDE.md`](CLAUDE.md)).
- Adopting the benched amplifier candidate as it stands. It is unstable at the
  worst corner, and compensation is tracked at the source.
- Regenerating the item-1 netlists at the current design revision to make a
  byte compare pass (record `0024`).
- A PSRR frequency point, or any row whose evidence would rest on MoM
  capacitor spread: the models carry none, so such a row is
  `insufficient-evidence` (`spec/target-spec.md`).
- Routing around a deck gap. A device the SG13CMOS5L deck cannot check or
  extract is filed on klayout-tools, not waived.
- Evidence above T1, or silicon characterization: the pinned `klt signoff`
  reports the higher tiers as `tier_not_supported`, and `measurements/` holds
  scratch notes only, which no T1 item may cite.

## Open direction questions

1. Item 5 cannot grade `met` while the untrimmed-line, trimmed-line, Trim and
   `supply` rows are declared gaps, even after `psrr_dc` passes. Item 7 can:
   `psrr_dc` is its only failing citation. If #265 makes `psrr_dc` pass on the
   schematic and on the extracted netlist, and every other verdict holds, item
   7 becomes the ninth item `met`. If it passes on the schematic only, item 7
   stays unmet and the count stays at eight. Is T1 on all eleven items still
   the goal for this canary? If not, is the accepted end state on this PDK
   nine of eleven, with `psrr_dc` passing on both, or eight of eleven, with
   `psrr_dc` passing on the schematic alone?
2. Where is the trim network designed: at the source in `sg13g2-bandgap` and
   adopted here like #265, or in this repository with a decision record?
3. What area budget is ratified, now that the assembled floorplan measures
   33 317.56 µm²?
4. Does the 1.2 V LV-device stretch belong to this repository or to
   `sg13g2-bandgap`, and is it wanted at all before the Target column closes?
5. While #265 waits on the source, should this repository file work on the
   Later items, or stay idle apart from upkeep?
