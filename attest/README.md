# T1 attestation inventories

This directory holds one `klt signoff --attest` inventory per attested T1 item:
`item1.json` (design sources), `item8.json` (characterization report),
`item9.json` (testbenches shipped) and `item10.json` (repo hygiene), plus `make-item2-envelope.py` for item 2. Every
envelope they produce lands in `../evidence/` and is cited by
`../manifests/sg13cmos5l-bandgap.json`.

**Everything below is about item 9 unless a heading says otherwise**; item 1 and
item 8 have their own sections at the end, item 10's regeneration command is in
`../manifests/README.md`, and item 2's is in `../layout/README.md`.

## Item 9 (testbenches shipped)

- `item9.json`: the inventory. Lists every committed bench, the cold-start command and the pins
  (PDK name and revision, klt, ngspice, OSDI build commit).
- `../evidence/item9.json`: the envelope `klt signoff --attest 9` produced from it, cited by
  `manifests/sg13cmos5l-bandgap.json`.

### Cold-start invocation

Item 9 runs the smoke bench with the PDK and simulator pinned in `item9.json`
and the built `psp103.osdi` model. From the repo root, use

```
CM5_ITEM9_INVENTORY=attest/item9.json sim/smoke/run_smoke.sh
```

This is one single-corner local `ngspice` run (typ / 27 C / 3.3 V). The 45-point closed-loop grid
(`sim/closed-loop-vref-pvt/`) is inventoried as a bench but is not the cold start: it goes to the
batch fleet through `klt sim`.

### Append-only records

Each attestation run executes `run_smoke.sh`, which writes one new `sim/smoke/records/*.json`.
Those records are append-only evidence: commit the new one with the regenerated envelope, never
edit or delete an existing one. The envelope does not hash the records, so they do not cause drift.

### Regenerating

```
uvx --from "klayout-tools==0.10.9" klt signoff --attest 9 --inventory attest/item9.json -o evidence/item9.json
```

Then update the `content_hash` for item 9 in the manifest to the inventory's sha256 (printed as
`inventory:`), and regenerate the signoff record as in `manifests/README.md`.
Any change to the inventory or to an inventoried bench byte changes the hashes.

`--update-tool-pin` records a change to the klt pin. The 0.10.0 → 0.10.9
update produced `sim/smoke/records/20261221T042642Z-2ac15f6.json`. That run
measured ngspice 47 while the inventory still declared 46.

The current envelope uses klt 0.10.9 and ngspice 47. Its cold-start record is
[`20261221T050243Z-e2d1ab2.json`](../sim/smoke/records/20261221T050243Z-e2d1ab2.json).
Put both pinned executables on `PATH` for re-attestation. The smoke runner
checks the ngspice version reported by klt and by the executable on `PATH`
against the inventory before writing the record.

### What CI skips

`cold_start` is `local_only`: GitHub's runner has no PDK, ngspice 43+ or OSDI objects. CI runs
`klt signoff --attest 9 ... --check`, which lists the cold start under `skipped_checks` (`[SKIP]`,
its committed outcome carried through) and still re-hashes every inventoried file. A passing CI
`--check` therefore does not re-prove the cold start; only a provisioned host's `--attest` does.
`bash sim/tests/test-attest-pins.sh` keeps the inventory's PDK and OSDI pins equal to
`sim/pdk.json` and `reuse.lock.json`. Its second assertion covers the *other* inventory: it
fails if any `sim/tests/test-*.sh` suite is absent from every `attest/item10.json`
`checks[].argv`, so a new offline suite cannot be left unattested and therefore unrun by CI
(issue #90). The one exemption is the file itself, which `.github/workflows/signoff.yml` runs
as its own step -- and the test grants that exemption only while the workflow still names it.

### Extending

When a bench lands, add its bench files to `testbenches` (repo-relative, unique, no symlinks),
re-run the regeneration above on a provisioned host, and commit the inventory, envelope,
manifest hash, signoff record and any new smoke record together.

Done once already, for the five item-5 PVT-grid benches (issue #30, decision record 0011): the
inventory carries 10 entries, each bench contributing its **deck template** and its
committed **`klt sim` request** — what the bench is; benches on an identical supply stimulus
share one template, so two grids name `closed-loop-vref-pvt/vref.cir.tmpl` and the
ungraded attribution bench `closed-loop-psrr-op` names `closed-loop-psrr/deck.cir.tmpl`
(decision record 0017). `bench.json` and `sim/grid-run.sh` are
runner plumbing and are deliberately not inventoried, the same convention that already left each
bench's `run.sh` out. The grids themselves are not cold-started here either: they go to the
Spot batch fleet, which a GitHub runner cannot reach any more than it can reach the PDK.

## Item 1 (design sources)

- `item1.json`: the inventory. Lists the four schematics, their three symbols,
  `design/xschemrc`, and — deliberately — the two files that implement the
  freshness gate itself (`design/check-netlist-freshness.sh`,
  `design/tools/netlist_pin_delta.py`). Item 1 binds every `sources` entry by
  hash, so listing the gate there means its tolerance cannot be widened without
  re-attesting and re-pinning the manifest.
- `../evidence/item1.json`: the envelope, 18 checks (10 `present` sources, 4
  `present` derived netlists, 4 `freshness` commands).

The freshness check is **not** a raw `klt netlist --check`. It is
`design/check-netlist-freshness.sh`, one invocation per cell, which re-exports
the schematic with `klt netlist` and compares the result under a normalization
that tolerates exactly two classified differences — xschem's absolute-path
provenance comments and the `mm_ok=1` PDK-pin delta — and nothing else. Why, and
why the netlists are not simply regenerated, is
[`0024`](../spec/decision-records/0024-item1-netlist-freshness-gate.md); how to
run it is `../design/README.md`.

### Regenerating

Needs xschem 3.4.7 and the PDK revision `sim/pdk.json` pins (`sim/env.sh`
refuses any other revision):

```
source sim/env.sh
uvx --from "klayout-tools==0.10.9" klt signoff --attest 1 \
    --inventory attest/item1.json -o evidence/item1.json
```

Then re-pin the item-1 `content_hash` in the manifest to the envelope's
`provenance.input.content_hash` (the input-set digest), and regenerate the signoff record
(`../manifests/README.md`).

### What CI skips

All four `freshness` commands are `local_only`: a GitHub runner has no xschem and
no PDK. CI runs `klt signoff --attest 1 ... --check`, which lists them `[SKIP]`
with their committed outcome carried and still re-hashes every inventoried file.
A green CI run therefore does **not** re-prove the re-export; only a provisioned
host's `--attest` does. What CI *does* re-prove on every push is that the
normalization stayed narrow, via `design/tests/test-netlist-pin-delta.sh`, which
needs only bash and python3.

## Item 8: characterization report

- `item8.json`: the inventory. Names the report (`characterization/report.md`), the eleven
  Row ids of `manifests/sg13cmos5l-bandgap.json` `spec_rows.5`, the envelope(s) each row's
  verdict rests on, the rows with no evidence (`uncited_rows`, each with the issue that
  owns it), and per cited envelope the command that re-proves its freshness.
- `../evidence/item8.json`: the envelope `klt signoff --attest 8` produced from it, cited by
  `manifests/sg13cmos5l-bandgap.json` with the inventory's sha256 as `content_hash`.

The report aggregates evidence that already exists: every envelope it cites is one the
manifest cites for item 5, 6 or 7, and `sim/tests/test-item8-report.sh` (inventoried under
item 10) fails if that stops holding row for row, if a row leaves the inventory, or if the
report stops naming a row or an envelope. The inventory's `description` is the scope
disclosure `klt` carries into the envelope and the tier record: which rows are misses
(`psrr_dc`, on both legs), which are gaps, and why.

### Freshness commands

`envelope_checks` is one command per cited envelope, and it is not the cited verb's own
`--check`: `klt pex` and `klt yield` have none, and `klt sim --check` re-verifies the deck
closure under `sim/build/`, which is gitignored, so it exits 3 from any clean checkout
(`manifests/README.md`). What re-proves each envelope from committed files is the offline
suite that already guards it: `test-grid-benches.sh` for the five `klt sim` envelopes,
`test-pex-device-inventory.sh` for the five `klt pex` deltas and `test-mc-bench.sh` for the
`klt yield` report. Each is a committed script needing only bash and python3, so CI re-runs
them here as well as under item 10. The `--attest` itself re-hashes the report and every
cited envelope, which is the half no suite covers.

### Regenerating

```
uvx --from "klayout-tools==0.10.9" klt signoff --attest 8 --inventory attest/item8.json -o evidence/item8.json
```

Commit the inventory, the envelope, the manifest `content_hash` (the inventory's sha256,
printed as `inventory:`) and the regenerated signoff record together, as for item 9. Any
edit to the report, to a cited envelope or to the inventory needs a re-attestation; CI runs
the same command with `--check`, and the manifest's `content_hash` alone would not catch a
report edit, since it pins only `evidence/item8.json`.

### Figures

The item-5 figures the report prints are re-derived per CI run by
`sim/tools/check-documented-figures.py` from the envelopes the report cites
(`sim/documented-figures.json`). That checker reads `klt sim` envelopes only, so the
item-6 and item-7 figures are quoted from the `klt yield` report and the `klt pex`
deltas and are not machine-checked; the report says so where it says how to read it.
