# Block manifests

`sg13cmos5l-bandgap.json` is the block manifest graded by `klt signoff`
against the T1 checklist. Its `evidence` map gains one
citation per checklist item as artifacts land (item 1: `evidence/item1.json`,
see below and `attest/README.md`; item 2: `evidence/item2.json`,
written by `attest/make-item2-envelope.py`, see `layout/README.md`; item 5: a
**list** of five `klt sim` envelopes, see below; item 7: one `klt pex`
envelope, see below; item 9:
`evidence/item9.json`, see `attest/README.md`; item 10: `evidence/item10.json`,
produced from `attest/item10.json`).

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
their committed outcome and re-hashes every inventoried file instead. At the
0.8.0 pin that re-hash is what catches a schematic edit: item-1 input-set binding
ships after 0.8.0, so the manifest `content_hash` is the inventory's own sha256
and does not move when a `.sch` does.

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
deliberately not declared under item 5: T1 items 2, 3 and 4 grade them. The
reasoning, and why a narrower row set was rejected, is in
[`0011`](../spec/decision-records/0011-corner-verification-pvt-grids.md) §5.

No `content_hash` is pinned on the item-5 citations. A `klt sim` envelope's
`provenance.input` hashes the per-corner **deck**, which `sim/grid-run.sh`
generates under `sim/build/` (gitignored), so a pinned hash would bind the
manifest to a path no reviewer and no CI run has. What pins these envelopes
instead is the record beside each one: the deck, template and request sha256s,
plus the `models_staged` hashes the fleet worker reported back.

## Item 7: one `klt pex` envelope, cited and failing on purpose

Item 7 (post-layout verification) accepts **only** a `klt pex` report. The citation is
`sim/pex-bandgap-top/envelopes/20261113T123950Z-8422e4d.json`, a
`klt pex --extract-only` run (klayout-tools#3739, closed in the 0.8.0 pin this record is
graded at) of the committed top GDS. It grades **`unmet` / `check_failed`**, and that is the
intended outcome, not an oversight: `--extract-only` has no measurement leg, so `delta` is
`[]` and `status` is `not_checked`.

The reason there is no delta is measured, not asserted. The curated `sg13cmos5l` extraction
deck declares no bipolar device class, so the extracted `bandgap_top` netlist holds 17 devices
against the design's 20 cards / 27 units — the whole difference being the core's three
`pnpMPA` devices. A delta computed against it would compare two different circuits. Every spec
row the item-5 benches grade is therefore `insufficient-evidence` **for item 7**; no item-5 row
and no ratified bound changes. See `sim/pex-bandgap-top/README.md` and decision record
[`0012`](../spec/decision-records/0012-post-layout-pex-extraction-gap.md).

Citing it rather than leaving item 7 `no_evidence` is deliberate, the same rule `psrr_dc`
follows under item 5: evidence that exists and does not establish the item is cited and
reported, never withheld to keep a verdict clean. `klt signoff` reports `citation: null` on
this verdict and gives it the same `check_failed` reason a delta run that ran and failed would
get — a reporting gap filed as
[`klayout-tools#5479`](https://github.com/2AMLogic/klayout-tools/issues/5479).

No `content_hash` is pinned on the item-7 citation, for the same reason item 5's are not. What
pins it is the record beside it (`sim/pex-bandgap-top/records/`), which carries the layout,
extracted-netlist and schematic-DUT sha256s plus the device inventory, and
`sim/tests/test-pex-device-inventory.sh` re-derives that inventory from the committed netlists
on every CI run (it is inventoried under item 10).

- The T1 checklist is not vendored here: it is the
  `docs/design-evidence-tiers.md` bundled in the pinned `klayout-tools`
  wheel ([2AMLogic/klayout-tools at the
  v0.8.0 tag](https://github.com/2AMLogic/klayout-tools/blob/v0.8.0/docs/design-evidence-tiers.md)),
  so the pin alone selects it.
- `sg13cmos5l-bandgap.signoff.json` is the verdict of record: the committed
  output of `klt signoff`, pinned to `klayout-tools==0.8.0` (the first release with `--attest`).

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

Run from the repo root. No `--tiers-doc` is passed: the checklist is the
one bundled in the pinned wheel, and the record's `source_doc` names it
canonically as `docs/design-evidence-tiers.md` (a path inside the
klayout-tools distribution, not this repo; `source_doc_content_hash` is the
byte-identity check). Exit 3
means "grader ran, items unmet" and is expected until T1 is reached.

```
uvx --from "klayout-tools==0.8.0" klt signoff \
    --manifest manifests/sg13cmos5l-bandgap.json \
    --format json > manifests/sg13cmos5l-bandgap.signoff.json
```

Any change to the manifest, the pinned klayout-tools release (whose bundled
checklist this grades against) or cited evidence must regenerate
the record in the same PR. `.github/workflows/signoff.yml` re-runs the
command with the same pin (0.8.0), accepts exit 0 and 3 only, and byte-compares.

## Item 1 attestation

On a host with xschem 3.4.7 and the pinned PDK:

```
source sim/env.sh
uvx --from "klayout-tools==0.8.0" klt signoff --attest 1 \
    --inventory attest/item1.json -o evidence/item1.json
```

Update the item-1 `content_hash` in the manifest to the inventory sha256 it
prints as `inventory:`, then regenerate the signoff record above. CI runs the
same command with `--check`.

## Item 10 attestation

```
uvx --from "klayout-tools==0.8.0" klt signoff --attest 10 \
    --inventory attest/item10.json -o evidence/item10.json
```

Update the `content_hash` cited in the manifest if the envelope changes, then
regenerate the record. CI runs the same command with `--check`.
