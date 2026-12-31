# Block manifests

`sg13cmos5l-bandgap.json` is the block manifest graded by `klt signoff`
against the T1 checklist. Its `evidence` map gains one
citation per checklist item as artifacts land (item 1: `evidence/item1.json`,
see below and `attest/README.md`; item 2: `evidence/item2.json`,
written by `attest/make-item2-envelope.py`, see `layout/README.md`; item 5: a
**list** of five `klt sim` envelopes, see below; item 8:
`evidence/item8.json`, produced from `attest/item8.json`, see below; item 9:
`evidence/item9.json`, see `attest/README.md`; item 10: `evidence/item10.json`,
produced from `attest/item10.json`; item 11: a **list** of two parts, the `klt erc`
supply report and item 4's `klt lvs` report, see below).

> **All five item-5 citations use the repaired schematic (issue #343).** The
> 45-point Vref grid supplies the reporting window for the next item-6 run.
> Signoff records open evidence gaps for items 6 and 7. The December 10
> yield report, five post-layout comparisons and ungraded studies are historical.
> DRC, LVS, ERC and extraction use the repaired layout. [Decision record 0030](../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md)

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

Item 5 (full corner verification) cites five grid envelopes. Each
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

## Item 7: five post-layout comparisons pending

Item 7 accepts `klt pex` deltas. The manifest declares all seven rows in
`spec_rows.7`, with an evidence gap for each while #343 tracks the five reruns.
The December 10 archive remains in
[`sim/pex-bandgap-top/`](../sim/pex-bandgap-top/README.md). Vref, temperature
coefficient, Iq and startup passed on that extraction. PSRR missed its Target
at 24 of 45 points on both legs.

Cite each new delta for the rows its bench measures and remove the corresponding
gap entries in the same change. The offline PEX test re-derives archived and
current records against their own inputs. For live citations it also checks
the schematic, top GDS and extracted-netlist hashes against the current design.
The staged deck and PEX schematic live under `sim/build/`, so the record beside
the envelope supplies their provenance.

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

## Item 6: Monte Carlo evidence pending

The manifest declares both statistical rows in `spec_rows.6`. Issue #343
tracks the untrimmed-line rerun. The trimmed line requires a trim network.
Decision record [`0016`](../spec/decision-records/0016-statistical-mc-sections-and-window.md)
accounts for the statistical rows and their limits.

The [December 10 run](../sim/closed-loop-vref-mc/README.md) keeps its original
populations and reporting window. Use the current Vref reporting window for the
rerun. When citing the new `klt yield` report, pin its committed sample-set
hash and remove the untrimmed-line evidence gap. Keep `ratified: false` on the
row. The spec ratifies the method and the PDK only partly provides the device
mismatch models it calls for.

The offline Monte Carlo test checks that a live yield citation uses the current
reporting window and that its sample set binds the nominal and inflated
campaigns measured on the current schematic. The earlier reports remain
verifiable against their own inputs.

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
fails otherwise). Its `uncited_rows` entries name the issues responsible for
the four rows without current evidence. Commands, and why the freshness commands are the offline suites:
`attest/README.md`.
