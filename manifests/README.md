# Block manifests

`sg13cmos5l-bandgap.json` is the block manifest graded by `klt signoff`
against the T1 checklist. Its `evidence` map gains one
citation per checklist item as artifacts land (item 1: `evidence/item1.json`,
see below and `attest/README.md`; item 2: `evidence/item2.json`,
written by `attest/make-item2-envelope.py`, see `layout/README.md`; item 5: a
**list** of five `klt sim` envelopes, see below; item 7: a
**list** of five `klt pex` delta envelopes, see below; item 8:
`evidence/item8.json`, produced from `attest/item8.json`, see below; item 9:
`evidence/item9.json`, see `attest/README.md`; item 10: `evidence/item10.json`,
produced from `attest/item10.json`; item 11: a **list** of two parts, the `klt erc`
supply report and item 4's `klt lvs` report, see below).

> **Simulation evidence predates the current layout (issue #343).** The layout and the
> R1/R2/RPU cards changed under decision record
> [`0030`](../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md).
> DRC, LVS, ERC and the extraction of record were re-run. **The schematic `closed-loop-vref-pvt-boxtc`, `-psrr`, `-iq` and `-startup`
> grids were re-run** on the current netlist and are cited for item 5 (PSRR still misses its Target).
> The `vref-pvt` grid was re-run but is not cited until the item-6
> Monte Carlo, whose window reads it, is re-run too. Every other SIMULATED figure here (items 6 and 7, and the ungraded benches) was
> measured on the previous netlist and layout. Those verdicts stand for that previous circuit
> only until the runs listed in issue #343 are done.

## Item 1: met on a normalized freshness gate

Item 1 (design sources) cites `evidence/item1.json`, the `klt signoff --attest 1`
envelope over `attest/item1.json` (18/18 checks, all four freshness commands
executed on a provisioned host). Its per-netlist freshness check is
`design/check-netlist-freshness.sh`, **not** a raw `klt netlist --check` byte
compare, which cannot pass here: xschem writes the generating checkout's absolute
path into its `** sch_path:` comments, and the PDK revision `sim/pdk.json` pins
emits an `mm_ok=1` instance parameter that the archived pin the committed netlists
were exported at did not.

Exactly those two differences are tolerated; every other byte — device cards,
sizes, nets, multipliers, `.subckt` port order — is compared verbatim, and
`design/tests/test-netlist-pin-delta.sh` holds the negative controls that keep it
that way. Regenerating the netlists would make a byte compare pass and is
deliberately **not** done: `2AMLogic/sg13g2-bandgap` owns these cells by lineage
and ratified keeping the archived-pin bytes (its #405/#406, regeneration deferred
to its #322), and regenerating would orphan every item-5 envelope's
`source_file_sha256` and the item-7 record's `schematic_dut.sha256`. Full
reasoning, including the xschem 3.4.4/3.4.7 port-order finding that this
measurement closes, is in
[`0024`](../spec/decision-records/0024-item1-netlist-freshness-gate.md).

The four freshness commands are `local_only`, so CI lists them `[SKIP]` with
their committed outcome and re-hashes every inventoried file instead. Since
the 0.10.0 pin item-1 input-set binding is in force: the manifest `content_hash` is
the envelope's `provenance.input.content_hash` (the digest over the inventory's
members), so a schematic edit moves it directly as well as drifting that CI step.

## Item 5: five envelopes and a declared row set

Item 5 (full corner verification) is the one list-form citation here. Each
member names the `spec/target-spec.md` row ids it covers, and the manifest
declares the **full** row set under `spec_rows.5`:

| Envelope (under `sim/<bench>/envelopes/`) | Rows |
|---|---|
| `closed-loop-vref-pvt` | `vref_nominal` |
| `closed-loop-vref-pvt-boxtc` | `tc_endpoint`, `tc_box` |
| `closed-loop-psrr` | `psrr_dc` |
| `closed-loop-iq` | `iq` |
| `closed-loop-startup` | `startup_self_starting`, `startup_time` |

Coverage is **derived, not asserted**: each bench tags its graded measurements
with `measurements[].spec_row`, so `klt signoff` checks the envelope for a
passing, `limits`-bearing measurement per named row and reports
`row_coverage.row_sources` as `derived`. A row this manifest named but the
envelope did not tag would be reported `uncovered`, not believed.

Four of the eleven declared rows are **gaps** — the untrimmed-line (3σ),
trimmed-line and Trim rows, and `supply` — and a fifth, `psrr_dc`, is cited by
an envelope that **fails** its ratified Target at 24 of 45 points, so item 5
grades `unmet` / `check_failed` by design (`failed_rows: ["psrr_dc"]`). The Area and Signoff rows of the spec table are
outside item 5. Item 2 supplies layout evidence for Area. Items 3, 4 and 11
supply Signoff evidence for the assembled block. The
reasoning, and why a narrower row set was rejected, is in
[`0011`](../spec/decision-records/0011-corner-verification-pvt-grids.md) §5.

No `content_hash` is pinned on the item-5 citations. A `klt sim` envelope's
`provenance.input` hashes the per-corner **deck**, which `sim/grid-run.sh`
generates under `sim/build/` (gitignored), so a pinned hash would bind the
manifest to a path no reviewer and no CI run has. What pins these envelopes
instead is the record beside each one: the deck, template and request sha256s,
plus the `models_staged` hashes the fleet worker reported back.

## Item 7: five `klt pex` delta envelopes, cited and failing on the evidence

Item 7 (post-layout verification) accepts **only** a `klt pex` report. It is cited as a list of
five delta envelopes, one per item-5 bench under `sim/pex-bandgap-top/envelopes/`
(`20261210T<time>Z-c7eaba5.<bench>.json`), each naming the rows its bench's graded measurements
tag — the same row families item 5 cites:

| Delta envelope (`.closed-loop-…`) | Rows | Post-layout |
|---|---|---|
| `vref-pvt` | `vref_nominal` | pass, 45/45 |
| `vref-pvt-boxtc` | `tc_endpoint`, `tc_box` | **pass**, 15/15 units (28–41 ppm/°C against < 50) |
| `psrr` | `psrr_dc` | **fail**, 24/45 |
| `iq` | `iq` | pass, 45/45 |
| `startup` | `startup_self_starting`, `startup_time` | pass, 45/45 |

Every one was produced by `sim/pex-delta-run.sh` at the 0.10.0 pin (`sim/pex-bandgap-top/pex.json`'s
`klt_pin`, the build the item-7 runners keep) with `klt pex --engine
klayout-runset --deck sg13cmos5l --flatten-schematic` on the Spot batch fleet: the PDK's own
LVS runset recognises the `pnpMPA` the curated deck has no class for, the curated deck's
parasitics are attached by geometric net correspondence, every measured device parameter is
carried, and the schematic leg reproduces the item-5 envelopes bit for bit (1,485 of 1,485
values). `klt signoff` grades each member (`failed_citations` names the `psrr` envelope
alone) and the item **`unmet` / `check_failed`** — which is the finding, not an omission: post-layout
`psrr_dc` still misses > 60 dB at 24 of 45, the same 24 as the schematic leg (decision record
[`0015`](../spec/decision-records/0015-psrr-dc-attribution.md)'s finding, moved ≤ 0.13 dB).
The temperature-coefficient rows, which the first delta run found at 117–130 ppm/°C on the
superseded stream `sha256:7222dd7e542c…` (decision record
[`0025`](../spec/decision-records/0025-item7-pex-delta-via-pdk-runset.md) §4), now pass at
every unit: that miss was the folded poly resistors' serpentine convention (issue #286),
repaired by decision record [`0026`](../spec/decision-records/0026-pdk-serpentine-fold-convention.md)
with the stream regenerated and the deltas re-run, and the five cited here are that run taken
again on the restated resistor cards of decision record
[`0027`](../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md); no
bound is edited and no extracted card is hand-edited to make a row pass. The superseded
stream's five deltas, and `0026`'s, stay committed, append-only, beside them. They
were all measured on the top stream `sha256:eeebb2819201…`, preserved at
`sim/pex-bandgap-top/superseded/` since issue #36 added three port texts to the
committed stream (`sha256:c5e5000437a3…`) and nothing else: the extracted netlist
is the same circuit, measured card for card (decision record
[`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md) §6),
and each record names that copy.

Citing all five, the passing beside the failing, is deliberate: a single passing citation would
render item 7 `met`, which is exactly the cherry-pick this manifest does not do. The extraction
of record beside them (`sim/pex-run.sh`, `20261210T162502Z-c7eaba5`) is the proof the delta
compares like with like — the same 20 device cards / 27 units as the schematic DUT, `pnpMPA` 3
cards / 10 units included — and is not itself cited: an `--extract-only` report renders item 7
`nothing_checked` (klayout-tools#5479). The 0012-era extractions stay committed as the history
of that gap.

No `content_hash` is pinned on the item-7 citations, for the same reason item 5's are not. A
delta envelope's schematic-side inputs are the deck, request and PEX-staged DUT
`sim/pex-delta-run.sh` derives under `sim/build/` (gitignored) from committed files, so a
pinned hash would bind the manifest to a path no reviewer has. What pins them is the record
beside each envelope (`sim/pex-bandgap-top/records/`): the source request and template sha256s,
the derived request and deck sha256s, the staged DUT sha256s, the layout and extracted-netlist
sha256s, and the per-leg batch job ids. `sim/tests/test-pex-device-inventory.sh` re-derives
every record from the files it names on every CI run — the device inventory, the per-row
reduction, and that the schematic leg equals the item-5 evidence value for value — and is
inventoried under item 10.

- The T1 checklist is not vendored here: it is the
  `docs/design-evidence-tiers.md` bundled in the pinned `klayout-tools`
  wheel ([2AMLogic/klayout-tools at the
  v0.10.9 tag](https://github.com/2AMLogic/klayout-tools/blob/v0.10.9/docs/design-evidence-tiers.md)),
  so the pin alone selects it.
- `sg13cmos5l-bandgap.signoff.json` is the verdict of record: the committed
  output of `klt signoff`, pinned to `klayout-tools==0.10.9` since issue #36 (decision
  record [`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)).
  That release includes the `sg13cmos5l.lvs` native-card conversion fix
  (klayout-tools#9448) used for the top LVS report cited by items 4 and 11. The same pin grades `klt lvs`, `klt erc` and `klt drc`
  (`layout/lvs/run-lvs.sh`, `layout/README.md`); the item-7 `klt pex` envelopes
  keep the 0.10.0 build they were measured at (`--attest` since 0.8.0).

## Item 11: the ERC supply report and item 4's LVS report, on one stream

Item 11 (power delivery, structural) is cited as a list of two parts, both with
the top GDS hash as `content_hash`, so neither half can drift from the layout
the other was measured on (issue #36, decision record
[`0029`](../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)):

| Part | Evidence | What it proves |
|---|---|---|
| `erc` | `layout/sg13cmos5l-bandgap_top/erc_report.json` | the supply spec beside it declares `vdd` and `vss` and the three tie populations the stream draws, every tap joined to `Metal1` only through a drawn `Cont`; the run at 0.10.9 with `--deck sg13cmos5l` is clean with the substrate path between the two supplies evaluated |
| `lvs` | `layout/lvs/top.json` — item 4's own report | `match`, with `vdd`/`VDD` and `vss`/`VSS` paired by name in `net_correspondence`, so the supplies took part in the compare |

The LVS half is a participation test that cannot exceed item 4: a SPICE
reference declares its supplies by construction, so "every declared supply
appears paired" is implied by any `match` and destroyed by any `mismatch`.
That is why both items cite one report on one stream, and why no leaf report
is cited here. `klt signoff` reads the ERC spec document off disk and checks
it against the report's `provenance.spec.content_hash`, so a spec edited after
the run grades `stale_evidence`; `layout/README.md` §ERC carries the negative
controls and the coverage disclosure (`layers_in_stream_without_declaration`,
`provenance.deck`). The provisional port-accessibility clause is not opted
into and IR-drop/EM (`klt power`) is outside the item: neither is cited.

## Item 6: one `klt yield` report, a pinned sample set, and an honest `ratified: false`

Item 6 (statistical claims carry Monte Carlo evidence) cites the `klt yield` report
of `sim/closed-loop-vref-mc` and declares the full statistical row set under
`spec_rows.6`. Which rows are statistical, and why the others are not, is accounted
for row by row in
[`0016`](../spec/decision-records/0016-statistical-mc-sections-and-window.md) §4.

| Row | Declared |
|---|---|
| `vref_untrimmed_line_3sigma` | cited, **`ratified: false`** |
| `vref_trimmed_line` | **gap** — needs a trim network this design does not contain |

`ratified: false` is doing real work here. The campaign measured the row's quantity
— 2700 draws, seed recorded, a deterministic zero-spread control, a known-bad control
the statistics **detect**, a sufficient sample size — but two things about it are
unratified: the `min`/`max` the yield is computed against is an *evidence-reporting
window* quoted out of the item-5 envelope rather than a bound the spec ratifies (it
ratifies none for this row), and the device-mismatch mechanism the row names is only
partly reachable at the pin. So item 6 grades **`unmet` / `partial_coverage`**, never
`met`, and that is the intended outcome rather than a thing to fix.

**This citation pins a `content_hash`, where the item-5 ones do not.** A `klt sim`
envelope's `provenance.input` hashes a per-corner deck generated under `sim/build/`
(gitignored), so a pin there would bind the manifest to a path no reviewer has. A
`klt yield` report's freshness pin is instead the **sample-set document** its
`samples` field names — and that document is committed beside the report, carrying
both populations and the sha256 of both source envelopes, so the pin is checkable
from a clean checkout. Its one limit, which `klt yield`'s own docs state: `klt
signoff` does not recursively re-hash the campaigns that document's `derivation`
block names, so editing a source envelope without re-running `sim/mc-yield.sh` would
leave the pin satisfied. `sim/tests/test-mc-bench.sh` re-checks that both named
envelopes are committed, and envelopes are append-only.

**A grading quirk to know before reading the report.** Item 6's `detail` lists
`vref_untrimmed_line_3sigma` under `uncovered_rows` as well as `unratified_rows`,
although the citation resolves and passes its campaign-discipline gates. `klt
signoff`'s item-6 row reader counts only a citation whose report `status` is `pass`,
and a report declaring no `target_yield` is `status: "reported"` — the correct state
for a row that ratifies no yield claim. Declaring a target the campaign is known to
clear would make the row read as covered; that is manufacturing a claim to satisfy a
grader, so it is not done. Filed generically as
[`klayout-tools#5490`](https://github.com/2AMLogic/klayout-tools/issues/5490).

## Regenerating the record

Run from the repo root of a clean checkout on a PDK-free host or container,
as CI does. The pinned LVS runset must be unavailable both via `PDK_ROOT`
and via klt's PDK-store discovery. Unsetting `PDK_ROOT` alone is insufficient
on a host with a discoverable PDK install.

At 0.10.9, the item-4 citation and item 11's LVS citation both disclose
`runset_rehash_status: "unverifiable"` when the runset cannot be read.
This is the committed record's verification scope: the grader checks the
reported runset hash against its known PDK pin, and CI does not independently
rehash the runset file. A PDK-present render omits this field when the live
hash matches, producing different bytes. Use the separate LVS verification
on a provisioned host (`layout/lvs/run-lvs.sh --check`) for live runset checks.

No `--tiers-doc` is passed: the checklist is the
one bundled in the pinned wheel, and the record's `source_doc` names it
canonically as `docs/design-evidence-tiers.md` (a path inside the
klayout-tools distribution, not this repo; `source_doc_content_hash` is the
byte-identity check). Exit 3
means "grader ran, items unmet" and is expected until T1 is reached.

```
env -u PDK_ROOT uvx --from "klayout-tools==0.10.9" klt signoff \
    --manifest manifests/sg13cmos5l-bandgap.json \
    --format json > manifests/sg13cmos5l-bandgap.signoff.json
```

Any change to the manifest, the pinned klayout-tools release (whose bundled
checklist this grades against) or cited evidence must regenerate
the record in the same PR. `.github/workflows/signoff.yml` re-runs the
command with the same pin (0.10.9), accepts exit 0 and 3 only, and byte-compares.

## Item 1 attestation

On a host with xschem 3.4.7 and the pinned PDK:

```
source sim/env.sh
uvx --from "klayout-tools==0.10.9" klt signoff --attest 1 \
    --inventory attest/item1.json -o evidence/item1.json
```

Update the item-1 `content_hash` in the manifest to the envelope's
`provenance.input.content_hash` (the input-set digest, not the inventory file's
own sha256), then regenerate the signoff record above. CI runs the
same command with `--check`.

**Render the record with every cited inventory tracked by git** (`git add` is
enough). `klt signoff` verifies a `scope: "repo"` input against the git index,
not the working tree, so a brand-new, still-untracked `attest/itemN.json`
grades its citation `input_verified: null` locally; CI checks the file out
tracked, renders `true`, and the byte-compare fails on that one field. This is
how PR #289's first CI run failed.

## Item 10 attestation

```
uvx --from "klayout-tools==0.10.9" klt signoff --attest 10 \
    --inventory attest/item10.json -o evidence/item10.json
```

Update the `content_hash` cited in the manifest if the envelope changes, then
regenerate the record. CI runs the same command with `--check`.

## Item 8 attestation

The aggregated per-row characterization report `characterization/report.md` is cited
through the envelope `klt signoff --attest 8` writes from `attest/item8.json`, with
the inventory's sha256 as `content_hash`. Item 8 `met` means the report exists, is
current and names an evidence record for every row it covers; it does **not** mean
the rows pass — `psrr_dc` fails its Target in the report exactly as it does under
item 5, and the miss is printed there. The inventory cites only envelopes this
manifest already cites for items 5, 6 and 7, row for row (`sim/tests/test-item8-report.sh`
fails otherwise), and declares the three rows with no evidence as `uncited_rows` rather
than dropping them. Commands, and why the freshness commands are the offline suites:
`attest/README.md`.
