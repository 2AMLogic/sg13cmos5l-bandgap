# 0029: Name the top's ports on the runset's text layer, grade every ERC tie through its contacts, and pin `klt` 0.10.9 for LVS, ERC and signoff

- **Status**: ratified, effective when the PR for issue #36 merges
- **Extends**: decision record [`0020`](0020-migrate-erc-supply-spec.md) (the
  ERC supply spec's tie split), [`0022`](0022-pnpmpa-base-tie-contacts.md)
  (the contacted base rings) and [`0028`](0028-lvs-reference-substrate-tie.md)
  (the top's LVS reference tie). Supersedes nothing: 0020's tie populations,
  0022's geometry and 0028's reference are kept as they are. It moves the
  `klt` pin [`0025`](0025-item7-pex-delta-via-pdk-runset.md) §6 set at 0.10.0,
  for signoff, LVS, ERC and DRC only.
- **Date**: 2026-12-21
- **Decided by**: Loom Builder agent, issue #36, under the curated scope
  recorded there

## Context

T1 item 4 (LVS clean) graded `unmet` / `check_failed` and item 11 (power
delivery, structural) `unmet` / `no_evidence` on three causes, none of them
the circuit ([`0028`](0028-lvs-reference-substrate-tie.md) §Context,
[`layout/lvs/README.md`](../../layout/lvs/README.md)):

- klayout-tools#9437: at `klt` 0.10.0 the `subckt-call` conversion for
  `sg13cmos5l.lvs` drops the `pnpMPA` cards and misreads the poly-resistor
  cards, so the reference has 17 devices against the layout's 20. The fix
  (klayout-tools#9448) merged 2026-12-08 and is in every release from 0.10.1.
- klayout-tools#9438: the PDK's own LVS runset reads net names from
  `Metal1.text` (8/25) (`metal1_text = labels(8, 25)`), and this layout names
  its ports on `Metal1.pin` (8/2), the curated `sg13cmos5l` deck's layer. The
  runset therefore extracts the top with zero pins and its strict-port mode
  fails an otherwise-correct compare with `port.name_mismatch` on every port.
  0028's tied diagnostic paired all 20 devices and 13 nets and stopped exactly
  there. The diagnostic was never the cited report: a diagnostic cannot be.
- The ERC half: #169 (0020) committed a clean supply report, but on the
  pre-0022 stream, with the production spec's `pnpMPA` base-well tie keyed on
  the #240 `nSD` marker that 0022 then removed. On the repaired stream that
  form reports ten "no tap contact drawn" findings, and
  [`0022`](0022-pnpmpa-base-tie-contacts.md)'s measurement graded the repaired
  stream with a *contact-qualified* probe spec that never reached production.

The release prerequisite cleared on 2026-12-20: v0.10.9 is published and
contains both #9448 and #9456.

## Decision

**1. The top's external ports are named on both net-name layers.**
`Builder.port_label` (`layout/common_sg13cmos5l.py`) writes the same text at
the same point on `Metal1.pin` (8/2) and on `Metal1.text` (8/25), a new
`L_METAL1_TEXT` entry in the layer table. Only `bandgap_top`'s three external
ports use it (`vdd`, `vss`, `vref`, at the points their 8/2 labels already
occupied); every leaf-internal net name stays on 8/2 alone, so the curated
deck's extraction and the ERC run's net naming are unchanged. No geometry
moves.

**2. `klt` is pinned at 0.10.9 for `klt signoff`, `klt lvs`, `klt erc` and
`klt drc`.** `.github/workflows/signoff.yml`, `layout/lvs/run-lvs.sh`
(`KLT_PIN`), the ERC report and the four DRC reports move together; klayout
stays at 0.30.14, the writer the streams are measured to reproduce under. The
item-7 `klt pex` runners keep 0.10.0, the build their committed envelopes were
produced at (`sim/pex-bandgap-top/pex.json`, `klt_pin`).

**3. The ERC spec's `pnpMPA` base-well tie is keyed on the contact.**
`pnp_base_well_tap_vss` keeps its population (the gate-free `NWell` islands,
`well_excludes: ["5/0"]`) and narrows its tap with `tap_requires: ["6/0"]`,
the form 0022's measurement graded: a tap is a `Cont` on `Activ` inside the
well, not the `nSD` marker the repaired stream no longer draws.

**4. Every tie reaches `Metal1` only through a drawn `Cont`.** All three
`ties[]` entries carry `"through": "Cont"`. Measured (§5): without it the
join is plan-view overlap, the substrate entry's tap welds the emitter nets
into the `vss` cluster of the tie graph, and *no* tie population can report a
missing contact -- not the ten base rings of the contact-less superseded
stream, not a deleted base-ring, collector-ring or well-tap contact on the
committed stream.

**5. The ERC run names the curated deck.** `klt erc … --deck sg13cmos5l`.
The deck's `nbulay` isolation layer is what makes the substrate path between
the two supplies *evaluated* (`erc.supply_short.substrate` in
`erc_coverage.checked`); without it `klt` 0.10.9 discloses the question as
`substrate_isolation_undecidable` and `klt signoff` grades item 11 `unmet`
with that reason, however clean `erc_status` reads (§4). The deck also carves
the `rppd` and `rhigh` bodies out of the gate role. No `isolation_boxes` or
`common_native_substrate` is asserted: the deck measures what an assertion
would only claim.

**6. `klt lvs` requests carry no field the tool rejects.** 0.10.9 refuses an
unknown top-level field with exit 1 and no report;
`layout/lvs/requests/top.json` loses its `_comment` (its text was and is in
[`layout/lvs/README.md`](../../layout/lvs/README.md)).

**7. The pre-label stream is preserved and the item-7 evidence is relocated,
not re-run.** The change to the stream is three texts. `eeebb281…` is kept at
`sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds` and the twelve
item-7 records that measured it name that copy with a `relocated_by` note,
by the rule 0022 set: preserve the measured bytes, repoint, disclose. §6
measures that the extracted circuit is the same.

**8. Scope of the Signoff evidence.** T1 items 3, 4 and 11 are met for the
assembled block. The spec requires DRC, LVS and ERC on every cell and the top.
All four DRC reports are clean, but the three standalone leaf LVS reports
mismatch and the only supply ERC report covers the top. The full Signoff
Target therefore remains partially evidenced.

## Measured

Host tools: `klt` 0.10.9 (`af4268097dde`, `uvx --from klayout-tools==0.10.9`),
klayout module 0.30.14, KLayout application 0.30.12 for the runset engine,
PDK `ihp-sg13cmos5l` at `f7bca326…`, runset `sha256:0d91cb6e…`.

### 1. The stream

Regenerated leaves-first with klayout 0.30.14; a second regeneration and
`attest/make-item2-envelope.py --check` are byte-identical.

| Stream | Before | After |
|---|---|---|
| `bandgap_top` | `eeebb281920105093b170cc4f01de58464ff6a557c3eeaf8d6b486a229c85ba9` | `c5e5000437a39be11c0af04e286b5dbcd05394273aabee028edd5fbd863a2134` |
| `core`, `amp`, `startup` | `fd430fca…`, `f277d985…`, `485a63ec…` | identical |

Flattened and merged, every one of the thirteen layers the old stream draws
is geometrically identical in the new one; the 8/2 texts are the same 80; the
new stream adds exactly three texts on 8/25, at (90.25, 65), (165.25, 67.5)
and (225, 78) µm, the points of the existing 8/2 port labels, each on
`Metal1` the assembly already draws. The first 197 196 bytes of the two files
are identical and the new stream is 120 bytes longer. `layout/area.json`
(`klt stats`) keeps every measurement.

### 2. LVS at the release pin

`layout/lvs/run-lvs.sh --run` at `klt` 0.10.9; `--check` reads all four
`fresh`.

| Report | `status` | devices matched / layout / reference | nets matched / layout / reference | pins matched / layout / reference | findings | `power_connectivity` |
|---|---|---|---|---|---|---|
| `top.json` | **`match`** | **20 / 20 / 20** | **13 / 13 / 13** | **3 / 3 / 3** | 0 | `unchecked` |
| `core.json` | `mismatch` | 5 / 8 / 8 | 5 / 8 / 9 | 0 / 0 / 6 | 13: 3 `device.connectivity`, 4 `net.unmatched`, 6 `pin.unmatched` | `unchecked` |
| `amp.json` | `mismatch` | 5 / 9 / 9 | 4 / 10 / 9 | 0 / 0 / 5 | 16: 4, 7, 5 | `unchecked` |
| `startup.json` | `mismatch` | 1 / 3 / 3 | 1 / 6 / 6 | 0 / 0 / 4 | 11: 2, 5, 4 | `unchecked` |

The top's `net_correspondence` pairs the three ports by name (`vdd`/`VDD`,
`vss`/`VSS`, `vref`/`VREF`, `pin: true`) and the ten internal nets
(`$23`/`FB`, `$4`/`SNS1`, …). `reference_conversion.native_cards` is `true`
on all four reports, and the reference census is whole: `PNPMPA` 3, `RPPD` 2,
`RHIGH` 1 beside the 14 MOS, against 0.10.0's 17 devices. `power_connectivity`
is `unchecked` because the flat extraction declares no instance-level power
pin: "does not apply", never `mismatch`.

The leaves now show the #9437 fix and still mismatch on the hierarchy
boundary and nothing else: a leaf draws no substrate tap, so its NMOS bulks
float and its resistor bodies sit on `SUB!` apart from `VSS` while the
schematic says `S = B = vss` and ties them there — `device.connectivity` on
every such device and `net.unmatched` on `SUB!`, `VSS` and their neighbours
are the errors. Their ports are not on the runset's text layer either, which
at this state klt reports as a warning (`warnings[]`: 0 pins extracted
against the declared ports) and which the strict-port compare would fail once
the first difference is gone (§3). They stay committed and uncited.

The requests' `reference.device_map` (0028's workaround for the generic
`nfet`/`pfet` classes the 0.10.0 conversion wrote) is no longer load-bearing
at 0.10.9: a scratch run of the top request without it is `match` with the
same census and `device_map: null`. The four requests keep it, unchanged.

### 3. What carries the `match`

Scratch copies under `/tmp`, same runset and pin, nothing written to the
checkout.

| Stream / reference | `klt lvs` |
|---|---|
| Committed stream, staged reference | `match`, 3 / 3 pins |
| The three 8/25 texts removed | `mismatch`: 20 / 20 devices and 13 / 13 nets still matched, 0 pins, 3 `port.name_mismatch` + 3 `pin.unmatched` -- klayout-tools#9438 exactly |
| The `vdd` text renamed `vdda` | `mismatch`: `Port mismatch 'vdda' vs. 'VDD'` |
| Committed stream, bare item-1 netlist (untied, 0028's control) | `mismatch`: 16 / 20 devices, 9 / 13 nets, 3 / 3 pins; `X1.E2`, `X1.SUB!`, `X3.SUB!` with no counterpart |
| `vdd` bus severed between the `amp` and `core` risers | `mismatch`: 14 layout nets, 2 / 3 pins |

Each of the four causes is necessary and the four together are sufficient.

### 4. ERC: the deck decides whether item 11 can be `met`

`klt erc` 0.10.9 on the committed stream with the production spec, with and
without `--deck sg13cmos5l`, each cited to `klt signoff` 0.10.9 beside
`layout/lvs/top.json`:

| Run | `erc_status` | `erc.supply_short.substrate` | item 11 |
|---|---|---|---|
| no `--deck` | clean | `inapplicable`, `substrate_isolation_undecidable` ("--deck naming the PDK family, so the isolation layers can be measured") | `unmet` / `substrate_isolation_undecidable` |
| `--deck sg13cmos5l` | clean | `checked`, not by assertion | **`met`**: `power_connectivity_status: unchecked`, `supply_nets: [vdd, vss]`, `substrate_continuity: {checked: true, by_assertion: false}` |

With the deck: `vdd` and `vss` each one island of one, zero findings, the
three `erc.missing_tie` identities and `erc.supply_short` in
`erc_coverage.checked`, nothing `skipped`, `inapplicable` or asserted;
`provenance.substrate_bodies` names `vsubs` reached by `substrate_tap_vss`
alone beside the twelve drawn wells, so no supply reaches the substrate body
the other one taps. `provenance.devices` carves `rppd` (1449.712 µm²) and
`rhigh` (1407.796 µm²) from `GatPoly`. Deck `sha256:fabcfa52…`.
`klt erc --check` and `--check --rerun`: `match`.

### 5. Every tie is falsifiable only through its contacts

The production spec with the 0029 tie key, both joins, `--deck sg13cmos5l`,
0.10.9. Scratch copies delete one contact population of the committed stream.

| Stream | overlap join (`through` omitted) | `through: "Cont"` on all three |
|---|---|---|
| committed | clean | clean |
| superseded `4e4e4f85fa08…` (no base-ring contacts) | **clean** | **10 × `erc.missing_tie` on `pnp_base_well_tap_vss`** |
| committed, 240 base-ring contacts deleted | **clean** | 10 × `pnp_base_well_tap_vss` |
| committed, 480 collector-ring contacts deleted | **clean** | 1 × `substrate_tap_vss` |
| committed, 2 MOS well-tap contacts deleted | **clean** | 2 × `nwell_tap_vdd` |
| committed, `vdd` bus severed | 1 × `erc.unconnected_net`, `vdd` 2 islands | the same |

The same overlap-join column at 0.8.0 and 0.10.0, and the same `through`
column at 0.10.0: the key, not the release. `ties[].through` did not exist
when 0020's spec was written -- `klt` 0.8.0 rejects it as an unknown field
(exit 1, no report) -- so the spec could not have carried it. The mechanism,
read off the tie graph: with the substrate entry present, the `vss` cluster of
the overlap-joined graph is `e2,e3,in_n,in_p,sns1,sns2,vref,vss` -- the
substrate entry's tap is the collector rings' diffusion, and on this stream
ten `Metal1` shapes cross a collector ring's diffusion with no contact into
it: the three emitters' escape routes (`e2` over eight rings, `e3`, `sns1`),
0.105 µm² each, where each passes over its own device's ring through the
ring's gap. The overlap join welds the emitter nets to `vss`; every base
well's emitter contacts are then "on `vss`", and a base ring with no contact
is invisible. With `through`, the same shapes stay apart, as they are
electrically. The two-tie probe spec 0022 measured with never had the
substrate entry, which is why its control worked and the production spec's
did not.

### 6. Nothing simulated moves

The item-7 extraction of record re-taken at `klt` 0.10.0 through
`sim/runner-lib.sh`'s own `pex` arguments: on the preserved `eeebb281…` stream
it reproduces `sim/pex-bandgap-top/extracted/20261210T162502Z-c7eaba5.spice`
byte for byte (`sha256:22268b89…`). On the committed stream the extracted
netlist has the same 47 device cards, the same 13 nets and the same
`.SUBCKT` header, and differs in three added `* pin vdd`, `* pin vref`,
`* pin vss` comment lines and the numbering of the anonymous nets: with the
pin comments dropped, all 74 lines are identical up to `$N`. The item-1
netlist, every deck fixture and the five item-5 / five item-7 envelopes are
untouched. `sim/tests/test-pex-device-inventory.sh` re-derives every relocated
record and passes.

## Alternatives considered

- **Label every net on 8/25, as `layout/common.py` does for SG13G2.** Three
  port texts carry the `match` (§2, §3); the other 77 names would change what
  the curated deck's extraction and the item-7 envelopes read for no gain.
- **The runset's `ignore_top_ports_mismatch` switch.** It turns the strict-port
  compare off: the port check would be waived, not met.
- **A `common_native_substrate: true` or `isolation_boxes` assertion instead of
  `--deck`.** It would grade item 11 `met` on the caller's word where the deck
  measures the isolation.
- **Keeping the overlap join on the substrate entry.** Measured dead: no
  missing-contact control fails under it (§5).
- **Re-running the item-7 deltas on the new stream.** A fleet campaign to look
  for a change §6 shows is not there; the records keep the bytes they measured.
- **Leaving the characterization report and the spec's Signoff prose on
  "LVS `mismatch`".** The report claims to be current; it is refreshed.

## Consequences

- T1 items 4 and 11 now grade `met`, bringing the total to 8 of 11. Items 5, 6 and 7 stay
  `unmet` for the reasons their own records give.
- Not claimed: that the leaves are LVS-clean (they are not cited); port
  accessibility (provisional, not cited); IR-drop/EM (`klt power`, outside
  item 11); that the item-7 figures were measured on the committed stream (they
  were measured on `eeebb281…`, preserved, electrically the same circuit).
- Disclosed, not hidden: `erc_coverage.layers_in_stream_without_declaration`
  reads `["8/25", "63/0"]` under the deck (the unfiltered list without it adds
  `28/0`, `44/0`, `111/0`, `128/0`); DRC's `layers_in_stream_without_rules`
  gains `8/25` beside `8/2`.
- `sg13g2-bandgap` owns the cells by lineage and carries the same port-layer
  limitation on its SG13CMOS5L branch; the finding is filed there
  ([sg13g2-bandgap#937](https://github.com/2AMLogic/sg13g2-bandgap/issues/937)),
  not migrated here.
- The overlap-join masking of §5 is filed generically as tool friction,
  [klayout-tools#10103](https://github.com/2AMLogic/klayout-tools/issues/10103):
  a through-less tie can silence its siblings' `erc.missing_tie` with no
  disclosure in `erc_coverage`.
