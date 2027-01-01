# layout/lvs — T1 item 4 (LVS), issue #29; `match` on the top since issue #36

`klt lvs` reports for the four committed cells, each comparing the cell's
GDS with its item-1 schematic netlist, plus the requests that produced them
and the runner that regenerates and freshness-checks them. **The top report
is `match`** — 20 of 20 devices, 13 of 13 nets, 3 of 3 pins, zero findings —
and T1 item 4 grades **`met`** on it (`manifests/sg13cmos5l-bandgap.signoff.json`,
`klt` 0.10.9); item 11 cites the same report for its LVS half. The three
leaf reports are `mismatch` on their hierarchy boundary, committed and not
cited. Nothing was edited to make the top match: the request surface, the
stated tie and three port texts are the only things between the committed
netlists and the runset ([decision record 0029](../../spec/decision-records/0029-top-port-texts-and-contact-qualified-erc-ties.md)).
The reports are against the committed stream of `e29b7cae…` (top), the one
items 2, 3 and 11 cite, run for issue #343 at `klayout-tools==0.10.9` on the netlists of
[decision record 0030](../../spec/decision-records/0030-adopt-maximal-drc-repairs-and-grid-cards.md)
and the reference decision record
[`0028`](../../spec/decision-records/0028-lvs-reference-substrate-tie.md) stages. The leaf
reports' counts and finding categories are unchanged by #343. The frozen diagnostics below
were run on earlier streams and netlists, preserved under `sim/pex-bandgap-top/superseded/`.

Four causes stood between the layout and a `match`, and each is closed by
the thing that owned it:

| Cause | Closed by | Where |
|---|---|---|
| #291 — the resistor cards described straight bars the serpentine layout does not draw | decision record [`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md): the cards carry the extracted `(l, b, ps)` | `design/sg13cmos5l/netlist/` |
| #290 — the resistor body net `sub!` untied to `vss` in the item-1 netlist | decision record [`0028`](../../spec/decision-records/0028-lvs-reference-substrate-tie.md): the top's reference is staged with the tie stated | below, "The top's reference" |
| klayout-tools#9437 — the `subckt-call` conversion for `sg13cmos5l.lvs` lost the `pnpMPA` and misread the resistors | klayout-tools#9448, verified at the project pin of 0.10.9 | `run-lvs.sh`, `.github/workflows/signoff.yml` |
| klayout-tools#9438 — the runset reads port names from `Metal1.text` (8/25), the layout wrote them on `Metal1.pin` (8/2) | the top generator names its three ports on both layers | `../sg13cmos5l-bandgap_top/generate.py`, `../common_sg13cmos5l.py` |

## The route

`"engine": "klayout-runset"`: the PDK's own KLayout LVS runset,
`ihp-sg13cmos5l/libs.tech/klayout/tech/lvs/sg13cmos5l.lvs` at the revision
`sim/pdk.json` pins (`f7bca326…`), `sha256:0d91cb6e…` — the digest
`klt signoff` lists under `pinned_runsets`, so the grader accepts the
engine (`klt signoff --describe-grader`). It is the route
`spec/target-spec.md` §Signoff names for this block: the curated deck
declares no `pnpMPA` class, and the runset recognises every family the
design draws. The three leaves compare their committed netlist byte for byte
(`design/sg13cmos5l/netlist/<cell>.spice`, the item-1 evidence). The top
compares a copy of its netlist staged at run time, with the three
poly-resistor body terminals tied to `vss` and every other byte the item-1
file's (next section). Both are read with `reference.form: "subckt-call"` so
klt converts the xschem `X` cards into the runset's dialect and promotes the
commented-out `**.subckt` wrapper xschem leaves at the top of every export,
renaming the top to the layout cell's name. Pin: `klayout-tools==0.10.9`
(`run-lvs.sh`, `manifests/README.md`), which converts with native cards
(`reference_conversion.native_cards: true` on every report); KLayout
application 0.30.12, klayout module 0.30.14.

The requests also carry `reference.device_map`, naming each MOS flavour's
runset class (`sg13_hv_pmos`, `sg13_hv_nmos`). At 0.10.0 it was a necessary
workaround: without it the conversion wrote the generic `pfet`/`nfet` and
nothing paired (klayout-tools#9437). At 0.10.9 it is no longer load-bearing —
a scratch run of the top request without it is `match` with the same census
and `device_map: null` — and the requests keep it unchanged. `klt lvs` 0.10.9
refuses a request carrying a field it does not know (exit 1, no report), so
`requests/top.json` carries no `_comment`: the note it used to hold is this
file.

## The top's reference: the substrate tie

Decision record
[`0028`](../../spec/decision-records/0028-lvs-reference-substrate-tie.md)
(issue #290). The item-1 netlist puts the body terminal of R1, R2 and RPU on
`sub!`, xschem's global-net marker. That is not a SPICE `.global`, so each
leaf subcircuit has a local net there. The layout ties those bulks to the
substrate, which the `pSD` collector rings bring out as `vss`. Against the
bare netlist the two differ on that one net, and it is the last topology
difference ("What a `match` needs, measured", below).

`layout/lvs/tools/lvs_derive.py reference` derives the reference the top
request names, and `layout/lvs/run-lvs.sh` runs it before every check and
every run:

```
mkdir -p sim/build/lvs
python3 -I layout/lvs/tools/lvs_derive.py reference \
    --source design/sg13cmos5l/netlist/bandgap_top.spice \
    --out sim/build/lvs/bandgap_top.reference.spice
```

The copy differs from the item-1 netlist in exactly three tokens:

| Line | Card, subcircuit | Item-1 netlist | Staged reference |
|---|---|---|---|
| 26 | `XR2`, `bandgap_core` | `XR2 sns2 e2 sub! rppd …` | `XR2 sns2 e2 vss rppd …` |
| 29 | `XR1`, `bandgap_core` | `XR1 vref e3 sub! rppd …` | `XR1 vref e3 vss rppd …` |
| 67 | `XRPU`, `bandgap_startup` | `XRPU vdd det sub! rhigh …` | `XRPU vdd det vss rhigh …` |

`vss` is a port of both subcircuits, and the top passes its own `vss` to each
(`Xx1 vdd vss …`, `Xx3 vdd vss …`), so the three bodies reach the top-level
`vss` net. No `.global`, no tie device, no other change; `design/` is never
edited (`sha256:10fb1328…` in, `sha256:fd6cba37…` out).

The copy is staged under `sim/build/` (gitignored) and never committed. It is
derived again from the committed netlist each time, so a netlist change moves
its hash and with it the top report. The top report therefore records
`reference: sim/build/lvs/bandgap_top.reference.spice` and that copy's
SHA-256, not the item-1 file's. What binds the two is mechanical:
`sim/tests/test-lvs-substrate-tie.sh` derives the copy and asserts the hash
both top reports record, that the copy differs in those three tokens and
nothing else, and that the request, the runner and the reports agree. The
derivation refuses any netlist that is not the shape the tie was decided on —
a body already elsewhere, another card on `sub!`, a leaf or a top without
`vss`, a top that passes another net, a renamed card, a changed model, a
fourth node, or a live top block. The generator requires single-line cards.
It checks the pin count and ground connection of every call to the core and
startup, including calls with trailing SPICE comments. Calls to either leaf
outside the top wrapper are refused.

What cannot state the tie instead, measured with the #9437 fix: the runset's
`implicit_nets` switch joins same-named **layout** nets (`SUB!`, `sub!` and
`VSS` each leave the report identical to the untied one); `request.hints` is
refused on `"engine": "klayout-runset"`; `reference.source_cards` offers
`"open"` only; and `.global sub!` plus `Vsub sub! vss dc 0`, decision record
[`0014`](../../spec/decision-records/0014-substrate-net-global.md)'s
simulation tie, fails in the runset's reader (`Not a known element type:
'V'`). Filed as
[klayout-tools#9731](https://github.com/2AMLogic/klayout-tools/issues/9731).

## Results (committed reports, 2026-12-21, `klt` 0.10.9)

| Report | `status` | devices matched / layout / reference | nets matched / layout / reference | pins matched / layout / reference | errors | `power_connectivity` |
|---|---|---|---|---|---|---|
| `top.json` | **`match`** | **20 / 20 / 20** | **13 / 13 / 13** | **3 / 3 / 3** | 0 | `unchecked` |
| `core.json` | `mismatch` | 5 / 8 / 8 | 5 / 8 / 9 | 0 / 0 / 6 | 3 `device.connectivity`, 4 `net.unmatched` | `unchecked` |
| `amp.json` | `mismatch` | 5 / 9 / 9 | 4 / 10 / 9 | 0 / 0 / 5 | 4 `device.connectivity`, 7 `net.unmatched` | `unchecked` |
| `startup.json` | `mismatch` | 1 / 3 / 3 | 1 / 6 / 6 | 0 / 0 / 4 | 2 `device.connectivity`, 5 `net.unmatched` | `unchecked` |

The top's `net_correspondence` has thirteen rows: the three ports paired by
name (`vdd`/`VDD`, `vss`/`VSS`, `vref`/`VREF`, `pin: true`) and the ten
internal nets (`$23`/`FB`, `$4`/`SNS1`, `$6`/`SNS2`, `$5`/`X1_E2`,
`$2`/`X1_E3`, `$27`/`X2_D1`, `$24`/`X2_D2`, `$25`/`X2_PN`, `$34`/`X2_TAIL`,
`$26`/`X3_DET`). The reference census is whole — `PNPMPA` 3, `RPPD` 2,
`RHIGH` 1, `sg13_hv_nmos` 6, `sg13_hv_pmos` 8 against the layout's
`pnpMPA` 3, `rppd` 2, `rhigh` 1 and the same 14 MOS — where the 0.10.0
report's reference had 17 devices and no `pnpMPA` row.

`power_connectivity.status` is `unchecked` on all four, by the runset
engine's rule: it is derived from subcircuit instances that declare a
supply-named pin, and a flat extraction has none (`instance_count: 0`).
Per the T1 item-4 text that reads as "does not apply here", never as
"verified" — and it is **not `mismatch`**, which is the second half of the
item's pass rule. Item 11 accepts it too: without a place-and-route
citation it reads the supply pairing from `net_correspondence`, where both
declared supplies stand paired by name.

### What carries the top's `match`

Each row is one change to the committed top compare, on scratch copies under
`/tmp` with the same runset and pin; nothing was written to the checkout.

| Stream / reference | `klt lvs` 0.10.9 |
|---|---|
| Committed stream, staged reference | **`match`**, 3 / 3 pins |
| The three `Metal1.text` port texts removed | `mismatch`: 20 / 20 devices and 13 / 13 nets still matched, 0 pins — 3 `port.name_mismatch` errors (`$19` vs. `VDD`, `$18` vs. `VREF`, `$1` vs. `VSS`) and 3 `pin.unmatched` warnings, klayout-tools#9438 exactly |
| The `vdd` text renamed `vdda` | `mismatch`: `Port mismatch 'vdda' vs. 'VDD'` |
| Committed stream, the bare item-1 netlist instead of the staged reference | `mismatch`: 16 / 20 devices, 9 / 13 nets, 3 / 3 pins; `X1.E2`, `X1.SUB!`, `X3.SUB!` with no counterpart |
| `vdd` bus severed between the `amp` and `core` risers | `mismatch`: 14 layout nets, 2 / 3 pins |

The port texts are three labels on `Metal1.text` (8/25) at the points of the
existing `Metal1.pin` (8/2) port labels, each on `Metal1` the assembly
already draws (`../sg13cmos5l-bandgap_top/generate.py`, "Port names, on two
layers"). The runset reads net names only from its own text layers
(`metal1_text = labels(8, 25)`, `connect(metal1_con, metal1_text)`) and
nothing from 8/2; the curated deck the reverse. The stream differs from the
pre-#36 one `eeebb281…` by those three texts and nothing else — every layer
geometrically identical, the first 197 196 bytes of the two files the same —
and `eeebb281…` is preserved at
`../sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds` for the
diagnostics below and the item-7 evidence.

### The leaves

A leaf layout carries no substrate tap: the tie is made at the top through
the core's `pSD` collector rings. Inside a leaf, then, the NMOS bulks float
(`amp` extracts sources on `$2` and bulks on `$1`), and R1, R2 and RPU's
bodies sit on the substrate net while the bare item-1 netlist puts them on
`sub!` — `nets '$1' / 'SUB!' were paired but their connectivity differs`,
`reference net 'VSS' has no counterpart` — because decision record 0028
states the tie for the top's reference only. Those are each leaf report's
errors (`device.connectivity` on every NMOS and `pnpMPA`, `net.unmatched` on
their nets). A leaf also names no port on the runset's text layer; at this
state klt reports that as a warning (`warnings[]`: the runset extracted 0
pins against the declared ports; `pin.unmatched` on each) and the strict-port
compare would fail it once the first difference is gone — measured on the
top above. The leaf reports are committed so the per-cell record exists and
are not cited: a list citation is `met` only if every member is.

## History: how the `match` was reached

The attribution below is kept as recorded, because it is what the two
committed diagnostic reports measure and what closed each cause. Its
"committed stream" is the pre-#36 stream `eeebb281…`, whose bytes are
preserved at `sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds`;
`sim/tests/test-lvs-resistor-pairing.sh` and
`sim/tests/test-lvs-substrate-tie.sh` bind every diagnostic to that copy by
hash, and the cited report to the committed stream.

### Attribution, as recorded on 2026-12-10

Measured on the 0.10.0 reports of that date and on scratch probes that remove one
cause at a time (probes are evidence of mechanism, not citable artifacts:
scratch copies of the top GDS and of hand-written references under `/tmp`,
nothing written to the checkout).

**klayout-tools#9437 — the `subckt-call` conversion for `sg13cmos5l.lvs` (closed on the top: #9448, `klt` 0.10.9).**
The native-card conversion #7836/#7855 gave `sg13g2.lvs` is keyed on that
file name; `sg13cmos5l.lvs` includes the same reader but gets the generic
path. Three consequences, read row for row off the 0.10.0 `top.json` and
off a scratch run of the reference `klt` 0.10.0 hands the runset: MOS `X`
cards become `nfet`/`pfet` (worked around with `device_map`, above, which is
why the 14 MOS pair); the poly-resistor cards are written as
`RPU vdd det vss 0 rhigh L=42.657U W=1U`, without `ps` and `b`, so a pair the
runset makes is graded `MatchWithWarning` — the reference reads `ps=0`,
`b=0` against the layout's `0.412` and `31` — and R1 and R2 make none, each
having a terminal on a net that holds a `pnpMPA` the reference has lost:
`device.unmatched` ×4 on the resistors, `rppd` ×2 on the layout (18, 19) and
`RPPD` ×2 on the reference (`X1.1`, `X1.2`); and the `pnpMPA` `X` cards are
dropped by the runset's reader with **no finding**: `device.unmatched` ×3 on
the layout's `pnpMPA` (15–17), nothing on the reference side, no
`reference.unresolved_subckt_call`, and `device_census.reference` without a
`pnpMPA` row while `.layout` has 3. The 10 `net.unmatched` rows
(`$1`/`VSS`, `$18`/`VREF`, `$19`/`VDD`, `$25`/`X3.DET`, `$4`/`SNS1`,
`$6`/`SNS2`, and the orphaned `$2`, `$5`, `X1.E2`, `X1.E3`) are that gap's
cascade: every one of those nets touches a device the reference lost or
misread. In `core.json` the three `device.connectivity` rows on the PMOS are
the same cascade.

**klayout-tools#9438 — the port-label layer (closed on the top: the port texts, decision record 0029).** The layout labels its ports
on `Metal1.pin` (8/2), the curated deck's convention (`layout/README.md`);
the runset reads `Metal1.text` (8/25). So every report has
`counts.pins.layout == 0` and the reference ports as `pin.unmatched`
warnings. On a pair that mismatches elsewhere that is all it amounts to;
on a pair whose topology matches, the runset's strict-port mode fails it
outright, one `port.name_mismatch` per port (measured: `Port mismatch '$19'
vs. 'VDD'`, …). Under this engine the stream could therefore never `match`
as labelled — which is what the port texts change.

**#291 — the resistor cards, migrated (decision record
[`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md)).**
Until 0027 the cards said `l=647.0u b=0` against a layout that extracts
`R1 rppd w=2u l=38.028u b=15 ps=0.408u`, and the runset compares `w`, `l`,
`ps`, `b`, `m` exactly, so the resistors could not pair however they were
read. The cards now carry the extracted `(l, b, ps)`, and the diagnostic
below shows the three pairs. On the release route R1 and R2 still read
`device.unmatched` (#9437): the card is right, the conversion is not.

**#290 — `sub!` untied in the item-1 netlist (closed, decision record
[`0028`](../../spec/decision-records/0028-lvs-reference-substrate-tie.md)).**
The resistors' body terminals sit on `sub!`, which is xschem's global marker,
not a SPICE `.global`, and nothing in the netlist ties it to `vss` (decision
record [`0014`](../../spec/decision-records/0014-substrate-net-global.md),
for simulation). The layout ties the resistor bulks to the substrate, which
the `pSD` collector rings tie to `vss`. The top's reference now states that
tie ("The top's reference", above). With the #9437 fix it was what stood
between every device paired with differing connectivity and all 20 devices
and 13 nets matched.

**The leaves have no substrate tap.** `amp` and `startup` draw no `pSD` tie,
so inside each leaf the NMOS bulk is a floating substrate net while the
schematic says `S = B = vss`: `amp` extracts sources on `$2` and bulks on
`$1` ("Connecting nets $2 and $1 is making a better match to net VSS", the
runset's own log), `startup` likewise. The tie is made at the top through
the core's collector rings — the top extraction has every NMOS bulk on
`$1` = `vss` — so this is a property of the hierarchy boundary, not an
open, and it is why the leaf reports are **committed but not cited**: a
standalone leaf compare cannot match, and a list citation is `met` only if
every member is. `core` failed then for the reasons above, not this one; at 0.10.9
its three errors are this tie (`SUB!` against `VSS`), see "The leaves" above.

### Diagnostics with the #9437 fix: the untied control and the tied reference

Two committed reports record the `requests/top.json` compare at klayout-tools
commit `c506347f762c` (the merged
[fix for #9437](https://github.com/2AMLogic/klayout-tools/pull/9448)), using
KLayout 0.30.12 and the pinned runset (`sha256:0d91cb6e…`), on the pre-#36
stream `eeebb281…`, preserved at `sim/pex-bandgap-top/superseded/` (its
bytes, and the diagnostics' recorded hash, are what the two LVS test suites
bind them to). Both record `reference_conversion.native_cards: true`.

| Report | Reference | Devices matched / layout / reference | Nets matched / layout / reference | Findings |
|---|---|---|---|---|
| [`diagnostics/top-9437.json`](diagnostics/top-9437.json), the untied control | The item-1 netlist, `sha256:10fb1328…` | 16 / 20 / 20 | 9 / 13 / 15 | 14 |
| [`diagnostics/top-9437-tied.json`](diagnostics/top-9437-tied.json) | The staged reference, `sha256:fd6cba37…` | **20 / 20 / 20** | **13 / 13 / 13** | 6 |

In the control R1 (`18`/`X1.XR1`), R2 (`19`/`X1.XR2`) and RPU
(`20`/`X3.XRPU`) are paired with `w l ps b m` identical on both sides, and
each carries a `device.connectivity` finding because its body net differs:
the reference nets `X1.SUB!` and `X3.SUB!` — and, on the same cascade,
`X1.E2` — have no counterpart. In the tied report every device and every net
pairs (`$1` with `VSS`, `$5` with `X1_E2`, `$2` with `X1_E3`, …), no finding
names `SUB!`, and what fails is only the strict-port check of
klayout-tools#9438: three `port.name_mismatch` errors (`$1` vs `VSS`, `$18`
vs `VREF`, `$19` vs `VDD`) and the three `pin.unmatched` warnings. Both
reports name the same `klt_git_commit`, reinstall spec, deck hash and
stream; their `provenance.klt_version` strings differ
(`0.10.0.dev1+gc506347f762c` against `0.10.1.dev1212+gc506347f762c`), the
same commit built from two clones.

Two scratch controls, run with `klt` 0.10.0 on the same stream and runset
with native SPICE cards, bracket the resistor pairing in the control
([`0027`](../../spec/decision-records/0027-migrate-restated-serpentine-resistor-cards.md) §2):

| Reference, all on the stream `eeebb281…` | Devices matched / layout / reference | Findings | Resistors |
|---|---|---|---|
| Straight-bar cards (`a29624d3…`), scratch native cards | 15 / 20 / 20 | 22 | 6 × `device.unmatched` |
| Migrated cards with R1's `l` moved 1 nm (38.029 µm), scratch native cards | 15 / 20 / 20 | 19 | R1 and RPU unmatched |

`sim/tests/test-lvs-resistor-pairing.sh` validates the control's device rows
and those two scratch controls; `sim/tests/test-lvs-substrate-tie.sh`
validates the tie. Both check their reports against the preserved stream's
and the committed netlist's hashes. T1 item 4 was `unmet` on #9437 at the
0.10.0 pin and on #9438 until decision record 0029; the manifest cites
`top.json`.

To reproduce the tied report from the repo root with KLayout 0.30.12 on the
preserved stream — the runner stages the reference, or stage it alone with the command under "The
top's reference":

```bash
source sim/env.sh
sed -e "s|\\\${PDK_ROOT}|${PDK_ROOT}|g" \
    -e 's|layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds|sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds|' \
    layout/lvs/requests/top.json \
  | uvx --from 'git+https://github.com/2AMLogic/klayout-tools@c506347f762cd7c81e404d68ed021f5ec78d0458' klt \
      lvs - --expect-deck-hash sha256:0d91cb6e4c4aba974ffb07175614c183faab1cb8c6b7fab483e38d3cfcb5df5c \
      --format json -o /tmp/top-9437-tied.json
```

For the untied control, name the item-1 netlist in place of the staged path:

```bash
source sim/env.sh
sed -e "s|\\\${PDK_ROOT}|${PDK_ROOT}|g" \
    -e 's|layout/sg13cmos5l-bandgap_top/sg13cmos5l-bandgap_top.gds|sim/pex-bandgap-top/superseded/eeebb2819201-bandgap_top.gds|' \
    -e 's|sim/build/lvs/bandgap_top.reference.spice|design/sg13cmos5l/netlist/bandgap_top.spice|' \
    layout/lvs/requests/top.json \
  | uvx --from 'git+https://github.com/2AMLogic/klayout-tools@c506347f762cd7c81e404d68ed021f5ec78d0458' klt \
      lvs - --expect-deck-hash sha256:0d91cb6e4c4aba974ffb07175614c183faab1cb8c6b7fab483e38d3cfcb5df5c \
      --format json -o /tmp/top-9437.json
```

Run 2026-12-21, each command reproduces its committed diagnostic in every
field but `provenance.klt_version` (the dev counter of the build clone) and
`layout.path` (the preserved copy, where the diagnostic records the live
path it ran at). Both exit 3 and write a report with status `mismatch`.

### What a `match` needs, measured

Each row adds one fix to the one above, on scratch copies of the committed
stream. The probes used the migrated resistor values, a body terminal on
`vss` for #290, and port texts copied to 8/25 for #9438.

| Reference / stream | Circuit pair | `klt lvs` |
|---|---|---|
| Straight-bar cards, native dialect | 14 MOS + Q1 matched; resistors unpaired | `mismatch` |
| + resistor cards as migrated (0027) | every device paired, resistor parameters equal | `mismatch`: `X1.SUB!`, `X3.SUB!` have no counterpart |
| + resistor body on `vss` (0028) | **`Match`**, 20/20 devices, 13/13 nets | `mismatch`: 3 × `port.name_mismatch` |
| + port texts on 8/25 | `Match` | **`match`**, 3/3 pins |

Four causes, each necessary, jointly sufficient. The second was removed by
0027, the third by 0028, the first by the `klt` release and the fourth by the
port texts of decision record 0029; "What carries the top's `match`" above
is the same table read as controls on the committed stream at 0.10.9.

## Regenerate and check

From the repo root, on a host with the pinned PDK (`sim/env.sh` resolves it
and refuses any other revision):

```
layout/lvs/run-lvs.sh          # klt lvs --check on each report: 0 fresh, 3 drifted, 4 input unavailable
layout/lvs/run-lvs.sh --run    # regenerate the four reports: 0 all match, 3 otherwise (reports written)
```

`--run` feeds each request under `requests/` to `klt lvs -` from the repo
root with `--expect-deck-hash`, so every path a report echoes is repo-scoped
and a runset bump fails the run instead of re-scoring it. The pin is
`KLT_PIN` (0.10.9), the release `manifests/README.md` grades `klt signoff`
at; `sim/tests/test-lvs-substrate-tie.sh` holds the runner to it. Both modes
first stage the top's reference ("The top's reference", above), so
`run-lvs.sh` is the entry point for the top report: a bare `klt lvs --check
layout/lvs/top.json` exits 4 on a checkout that has not staged the copy,
because the top report records the staged copy's path. The four reports are
overwritten in place, like the `drc.json` beside each cell. `--run` exits 3
today because the three leaves are not `match`; the top is.
The manifest cites `top.json` with the top GDS hash as `content_hash` — the
stream items 2, 3 and 11 cite — so a layout or netlist change re-hashes it
stale under `klt signoff` and in `.github/workflows/signoff.yml` without the
PDK; the `$PDK_ROOT/…` runset token is re-resolved wherever a PDK is
installed and left alone where none is.

## Not claimed

- That the layout was edited to match. The request surface, 0028's staged
  reference and three port texts are all that stand between the committed
  netlists and the runset.
- That the leaves are LVS-clean. They are `mismatch` on their hierarchy
  boundary and not cited.
- That power connectivity is *verified*. `power_connectivity` is
  `unchecked`: a flat extraction has no instance-level power pin to check.
  What item 11 reads is the by-name pairing of `vdd` and `vss` in
  `net_correspondence` — a participation test that cannot exceed item 4's
  own verdict, which is why both cite one report on one stream.
- That the item-7 figures were measured on the committed stream. They were
  measured on `eeebb281…`, preserved, which extracts to the same circuit.
- That ports are accessible at an edge. The provisional port-accessibility
  clause of item 11 is not cited.
