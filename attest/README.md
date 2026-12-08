# T1 attestation inventories

Each inventory is the input of `klt signoff --attest <item>` and the thing its envelope
pins by hash. Item 8 is at the end of this file; everything between here and there is
item 9.

## Item 9: testbenches shipped

- `item9.json`: the inventory. Lists every committed bench, the cold-start command and the pins
  (PDK name and revision, klt, ngspice, OSDI build commit).
- `../evidence/item9.json`: the envelope `klt signoff --attest 9` produced from it, cited by
  `manifests/sg13cmos5l-bandgap.json`.

### Cold-start invocation

From the repo root, on a host with the pinned PDK, ngspice >= 43 and `psp103.osdi` (`sim/README.md`):

```
source sim/env.sh && sim/smoke/run_smoke.sh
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
uvx --from "klayout-tools==0.10.0" klt signoff --attest 9 --inventory attest/item9.json -o evidence/item9.json
```

Then update the `content_hash` for item 9 in the manifest to the inventory's sha256 (printed as
`inventory:`), and regenerate the signoff record as in `manifests/README.md`.
Any change to the inventory or to an inventoried bench byte changes the hashes.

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
(`psrr_dc`; both `tc` rows post-layout), which are gaps, and why.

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
uvx --from "klayout-tools==0.10.0" klt signoff --attest 8 --inventory attest/item8.json -o evidence/item8.json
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
