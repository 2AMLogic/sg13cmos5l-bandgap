# sim

Simulation environment for the SG13CMOS5L bandgap: the PDK pin, a bring-up smoke bench
(issue #4, T1 item 9), the five PVT-grid benches that carry T1 item 5's corner
verification (issue #30), the statistical Monte Carlo bench behind T1 item 6
(issue #31), the post-layout extraction that carries T1 item 7 (issue #32), and
one **ungraded** attribution bench that says why the `psrr_dc` row misses its Target
(issue #93).

| File | Role |
|---|---|
| `pdk.json` | The pin: IHP-Open-PDK `dev` @ `f7bca326…`, its dated 12/12 section-verification record, OSDI objects, minimum ngspice |
| `env.sh` | Sourced; resolves `PDK_ROOT`/`PDK`, **refuses** unless the install is the pinned revision |
| `smoke/` | `.op`-style smoke deck (one `sg13_hv_nmos`, one `pnpMPA`, typ/27 °C/3.3 V), runner, append-only `records/` |
| `closed-loop-vref-pvt/` | Closed-loop `vref`: the Output-reference-nominal row. 45 points; also keeps `run.sh`, the single-corner local probe behind decision record 0009 |
| `closed-loop-vref-pvt-boxtc/` | Closed-loop `vref` over temperature: the Temp-coefficient row, endpoint **and** box method. 15 units, each a 166-point DC sweep of `TEMP` |
| `closed-loop-psrr/` | PSRR @ DC: two DC solves per point and a 0.1 V supply secant. 45 points |
| `closed-loop-psrr-op/` | **Why that row misses.** The same deck, same secant, plus a third `op` at `Vpsrr` = 0 from which all 14 MOS devices' `vgs`/`vds`/`vdss`/`gm`/`gds`/`ids` are read. 12 points. **Grades nothing** — no `limits`, no `spec_row`, no manifest citation. Decision record 0015 |
| `closed-loop-iq/` | Quiescent supply current, settled. 45 points |
| `closed-loop-startup/` | Release from `vdd` = 0: self-starting **and** the settling time the inherited source bench never extracted. 45 points |
| `closed-loop-vref-mc/` | The statistical Monte Carlo bench: the untrimmed-line (3σ) row and T1 item 6. Four campaigns — the population, a deterministic zero-spread control, a known-bad 3× control, and a per-family attribution sweep — plus the committed `klt yield` report |
| `closed-loop-stability/` | Loop stability of the committed design (issue #319; both loop-gain grids completed under #331): loop gain by dual injection, a supply pulse, and the pulse at half the step, on the schematic and the extracted netlist. **Grades nothing** — the spec has no stability row. Its own `run.sh`, not `grid-run.sh` |
| `grid-run.sh`, `tools/grid_record.py` | The runner stages the DUT, renders the deck and submits the request to the batch fleet for the five item-5 grids, `closed-loop-psrr-op` and the six candidate benches. It calls the private writer to save the envelope and record. |
| | *Staging wraps the DUT*: `cm5_stage_dut` derives `.subckt sg13cmos5l_bandgap_top vdd vref vss` from the attested netlist's commented-out top block, without editing it, so one deck serves both legs of the item-7 delta. Decks instantiate it as `Xdut` and address internal nodes as `v(xdut.…)`. Decision record 0013 |
| `mc-run.sh`, `mc-yield.sh` | The Monte Carlo pair: one campaign to the fleet, then `klt yield-samples` + `klt yield` over two committed envelopes |
| `pex-bandgap-top/` | T1 item 7 (post-layout verification): the extraction of record (`klt pex --extract-only` through the PDK runset, the extracted netlist, the device inventory) and **five `klt pex` delta envelopes**, one per item-5 bench, each the bench's whole grid on both legs. Item 7 grades `unmet` / `check_failed` on them — see below |
| `pex-run.sh`, `pex-delta-run.sh`, `tools/pex_record.py`, `tools/pex_delta_record.py`, `tools/pex_derive.py`, `tools/pex_device_inventory.py` | The item-7 extraction and delta runners, the record writers they call, the run-time derivations that let one deck bind on both legs, and the offline device-inventory comparator |
| `runner-lib.sh`, `tools/cm5_record.py` | Shared by the bench runners: tool/ngspice gates, append-only record path and write, klt-envelope value extraction and grid reduction (record 0008, extended by 0011) |
| `tools/stat_locality.py` | Measures whether a model section varies a device per instance or globally, by instantiating the same device twice and comparing — the question `klt sim`'s own `family_mismatch` report cannot answer for this PDK |
| `ENV-DECISION.md` | Why `env.sh` is this repo's own and the OSDI builder is adopted by pin |

## PVT grids: one runner, the batch fleet, and what it can and cannot prove

Run one grid:

```bash
source sim/env.sh && sim/grid-run.sh closed-loop-psrr      # or any of the five bench directory names
```

Each bench directory carries `bench.json` (the graded criteria and which files to use), a
deck template, and a committed `request-grid.json` (`request-45pt.json` in
`closed-loop-vref-pvt`, whose name decision record 0009 already cites). The deck template is
named by filename, so benches whose supply stimulus is identical share one file:
`closed-loop-iq` and `closed-loop-vref-pvt-boxtc` point at
`closed-loop-vref-pvt/vref.cir.tmpl` (decision record
[`0017`](../spec/decision-records/0017-shared-deck-fixtures.md)). `grid-run.sh` writes
two artifacts per run, both append-only:

- `envelopes/<UTC>-<short sha>.json` — the raw `klt sim --format json` envelope. **This is the
  artifact `manifests/sg13cmos5l-bandgap.json` cites for T1 item 5**; `klt signoff` reads it.
- `records/<UTC>-<short sha>.json` — this repo's own record: the PDK and source pins, the DUT,
  deck, template and request hashes, the per-row verdict with its binding corner, and the name
  of the envelope beside it.

**Grids go to the Spot batch fleet, never to a local `ngspice` loop.** That is the host rule
for any multi-corner request; `grid-run.sh` passes `--wait-for-capacity 600` so a vCPU-budget
refusal waits with backoff instead of failing the step, and a failed submit is recorded and
reported rather than worked around locally. A single corner may still run locally — that is
what `closed-loop-vref-pvt/run.sh` is. `$CM5_GRID_BACKEND` overrides the backend for a
non-dispatch host an operator names.

Every committed request is **host-portable**: `models.pdk` plus PDK-relative per-section corner
libraries (no generated corner bundle, no absolute host path, which `batch` refuses),
`$PDK_ROOT/...` OSDI entries the runner resolves on its own box, and
`options.stage_model_inputs: true`.

### Deck fixture conventions, stated once for the grid benches

The grid benches' deck templates each carry one small circuit section plus that bench's own
fixture note (its full measured story is in the bench's `README.md`); the five explanations
below are shared by every fixture and live here, so a corrected fact has one place to land
and a template edit does not force a re-attestation of four copies of the same prose. The
templates themselves only point here. Since decision record
[`0017`](../spec/decision-records/0017-shared-deck-fixtures.md) a bench on an already-attested
stimulus names the existing fixture in its `bench.json` (`deck_template` and `testbench`)
instead of copying it: `closed-loop-iq` and `closed-loop-vref-pvt-boxtc` run
`closed-loop-vref-pvt/vref.cir.tmpl` unchanged, and the attribution bench `closed-loop-psrr-op`
below runs `closed-loop-psrr/deck.cir.tmpl` the same way.

- **No SPICE title line (issue #19).** `klt sim` writes its own top deck (title
  `* klt sim -- generated corner deck, do not edit`) and pulls the bench deck in with
  `.include`, so line 1 of a template is **not** in title position — it is parsed as a netlist
  element. A bare `sg13cmos5l … bench` title line was read as an `S`-prefix
  (voltage-controlled switch) instance with no model, which failed the whole run with
  "Unable to find definition of model" before any analysis started. Every line of every
  template is therefore a comment or a card, and `grid-run.sh` writes its own leading `*`
  line so the generated deck has an inert line 1 either way (same convention as
  `sim/smoke/smoke.cir`, whose line 1 is a comment).
- **`.options rshunt=1e9 gmin=1e-9` are convergence aids only**, far below any current or
  voltage read here (the values the inherited source closed-loop bench uses). They are not
  what resolves the resistor bulk nodes — the `.global sub!` card below ties those to `vss`
  deliberately (decision record 0014); before it, `rshunt` was the only thing holding them.
- **The substrate tie (issue #83, decision record 0014).** Every fixture declares the
  substrate net `sub!` global (`.global sub!`) and ties it to `vss` through
  `Vsub sub! vss dc 0`. `!` is an xschem global-net marker, not an ngspice one, and the
  migrated netlist carries no `.global` card of its own, so without the card the
  `rppd`/`rhigh` bulk terminals inside `bandgap_core` and `bandgap_startup` stay per-instance
  LOCAL nodes (`xdut.xx1.sub!`, `xdut.xx3.sub!`) — different nodes from the one `Vsub` drives,
  with no deliberate DC path and nothing but `rshunt` resolving them. With the card there is
  one `sub!` net at every hierarchy level, so the 0 V source holds the resistor bulks at
  `vss` as the schematics' `body=sub!` say it should.
- **The staged DUT wrapper (decision record 0013).** `sim/runner-lib.sh`'s `cm5_stage_dut`
  makes the xschem export's commented-out top block live as
  `.subckt sg13cmos5l_bandgap_top vdd vref vss` and drops the final `.end` card, without
  editing the attested source. That cell name and pin order are the layout-extracted
  netlist's, so one deck can be pointed at either leg for the T1 item-7 delta: a flat DUT
  makes `klt pex` fire `flat_dut_mismatch`, and a wrapper in the export's own
  `vdd vss vref` order makes it fire `pin_order_mismatch`. Electrically a no-op — measured,
  not assumed (decision record 0013). Internal nodes are addressed one level down
  accordingly: `v(xdut.fb)`, `v(xdut.sns1)`, `v(xdut.sns2)`, `v(xdut.xx3.det)`.
- **OSDI objects load through the request's `options.osdi_preload`, not a `.control`
  block**: a `.control` block here would land inside the deck `klt sim` `.include`s, not in
  the top deck it generates, so its commands would never run.

### The sixth bench directory: ungraded attribution evidence

`sim/grid-run.sh` takes **one bench directory name** and reads `bench.json` for everything
else, so it is not specific to the five item-5 grids. `closed-loop-psrr-op/` (issue #93,
decision record [`0015`](../spec/decision-records/0015-psrr-dc-attribution.md)) is the first
directory it serves that is **not** one of them, and it is run the same way:

```bash
source sim/env.sh && sim/grid-run.sh closed-loop-psrr-op
```

It exists because `closed-loop-psrr/` records that the ratified PSRR @ DC Target is missed at
24 of 45 points but holds nothing that says why. The attribution bench reads the operating
point that grid solved — its deck's card lines are byte-identical to that bench's (so its
`bench.json` names `../closed-loop-psrr/deck.cir.tmpl`, decision record
[`0017`](../spec/decision-records/0017-shared-deck-fixtures.md)), its first two solves are
that bench's own secant, and it adds a third `op` solve at `Vpsrr` = 0 from which every MOS
device's operating point is recorded.

**It grades nothing, and that is load-bearing.** Its request carries no `limits` and no
`spec_row` tag, `bench.json`'s `spec_rows` is empty, and no `manifests/` item cites it: a bench
that explains a miss must not also be scored as evidence that the miss is smaller, and item 5's
citation list stays at exactly five (`tests/test-grid-benches.sh` asserts it). Its envelope's
`status: pass` means *every declared measurement returned a value at every point*, not that any
bound is met. Its deck template and request **are** item-9 inventoried, on the same terms as
the five grids — it is a shipped testbench.

Two PDK facts it had to work around, both measured: `klt sim --op-lint` cannot address this
PDK's OSDI (PSP103) devices at all, so the per-device quantities are hand-written
`@n.<path>[...]` expressions (filed as generic tool friction at
[`klayout-tools#5637`](https://github.com/2AMLogic/klayout-tools/issues/5637)); and there is no
`vdsat` here, PSP103 calling the saturation voltage `vdss`. See
[`closed-loop-psrr-op/README.md`](closed-loop-psrr-op/README.md).

### What the fleet runner cannot prove (and what staging fixes)

The batch image bakes a SG13CMOS5L tree under `/opt/pdk`, but that tree publishes **no readable
revision stamp**: a grid run with models resolved on the runner comes back with
`worker_environment.pdk.stamp_text: null`, a `pdk stamp unreadable: FileNotFoundError`
diagnostic, `pdk_stamp_comparison.status: "not_comparable"` and a null
`remote.runner_models_lib_sha256`. Nothing in such an envelope ties the models that ran to
`sim/pdk.json`'s pinned revision — the record's `pdk_revision` would only be a statement about
the submitting host.

`options.stage_model_inputs: true` closes most of that: it uploads this host's pinned corner
libraries **and their whole `.include`/`.lib` closure** with the job (15 files for these
benches) and reports their sha256 twice — `environment.staged_model_inputs` as the client sent
them and `remote.runner_model_inputs` as the worker received them. Both lists match in every
committed envelope here, so the model text behind each figure is bound to the pin by hash.

**Residual gap, stated rather than closed**: the OSDI compact-model binaries are the image's,
not the pin's. They are declared as literal `$PDK_ROOT/...`, so they are runner-resolved, not
staged and not hashed. Staging them would need a host-absolute `osdi_preload` path, which would
make every request unportable and uncommittable, so the gap is instead **bounded by
measurement** — and that measurement is reproducible, not just described:

```bash
source sim/env.sh && CM5_GRID_NO_STAGE=1 sim/grid-run.sh closed-loop-vref-pvt
```

turns staging off and writes its artifacts with an `.image-models` suffix, so the same grid
against the fleet image's own PDK tree can be compared value for value with the staged run.
`closed-loop-vref-pvt/envelopes/` holds both:

| Envelope | Models | Job |
|---|---|---|
| `20261113T112115Z-3830083.image-models.json` | resolved on the runner from the fleet image | `klt-sim-eb3c80bdefd3` |
| `20261113T111044Z-3830083.json` | staged from this host's pin (15 files, hashes matched by the worker) | `klt-sim-fbbab809f5c5` |

All **315** measurements (45 points × 7) agree exactly. The image's SG13CMOS5L models and this
pin's are therefore behaviourally identical for these sections — measured, not assumed. That
pair is a provenance cross-check at one commit, not the citation: `manifests/` always cites a
**staged** envelope, because only a staged run binds the models to the pin by hash, and the
cited one is re-taken whenever the deck changes (it is `20261113T135709Z-e36facd.json` since
the DUT wrapper of decision record 0013, whose 315 measurements are in turn bit-identical to
`20261113T111044Z-3830083.json`'s).

The tool-side half of the gap is filed as generic friction at
[`2AMLogic/klayout-tools#5457`](https://github.com/2AMLogic/klayout-tools/issues/5457): a
request that selects corners with per-section corner libraries has **no** `models.lib`, so
`environment.models_lib_sha256` is null by construction and the runner-side comparison #5321
added (`remote.models_lib_comparison`) can only ever report `runner_hash_unavailable` — the
portable multi-family request shape is the one shape whose executed models cannot be attested.
The unreadable image stamp itself is `klayout-tools#5321`/`#5318`, already filed.

Every figure these produce is **simulated**. The smoke circuit is not part of the
design and proves only that the models load and converge.

### Loop stability: a bench with its own runner, three grids, nothing graded

`closed-loop-stability/` (issue #319; both loop-gain grids completed under #331) is not served by
`grid-run.sh`: its loop-gain deck opens the feedback loop at three amplifier terminals
(`tools/stability.py`), so it stages its own DUT and writes its own record.

```bash
source sim/env.sh && sim/closed-loop-stability/run.sh extracted  # or schematic or control
```

Each of `schematic` and `extracted` is three `klt sim` grids over the same 45 points — loop
gain by dual (voltage and current) injection, formed as the Tian return ratio by
`klt sim` (`tian.series_injection`); a 1 µV supply pulse on the closed circuit; and that
pulse again at half the time step — submitted in turn to the fleet, each with
`--wait-for-capacity 600`. The runner keeps klt’s recovery state across invocations and uses
`--resume` for a partial grid. It retries confirmed capacity refusals up to
`CM5_SUBMIT_DEADLINE` and stops on a request-level launch timeout with an unconfirmed outcome. The pulse grids carry
`remote.hosts: 15`: at `timeout_s` 900 the fleet's 3600 s whole-job ceiling refuses 45 units
as one job under `job_ceiling_check: "enforce"`, and 15 jobs of 3 fit it. The batch path for
the two-pass AC ran end to end for the first time under #331 (its runner was `klt` 0.10.0,
`runner_compatibility: match`), and both loop-gain grids completed, 90 of 90 points stable.
The pulse collections returned 10 of 15 schematic shards and 5 of 15 extracted shards.
The local `control` run must reproduce the candidate amplifier at its committed probe
corner. **It grades nothing** — the spec
has no stability row — and its envelope's `status: pass` means every declared measurement
returned a value, not that any bound is met. The verdict rules, the per-point results and
the missing-point list are in [`closed-loop-stability/README.md`](closed-loop-stability/README.md).

## Monte Carlo: the statistical bench, and what the PDK lets it sample

`sim/closed-loop-vref-mc` carries the `vref_untrimmed_line_3sigma` row and T1 item 6.
Run one campaign, then the yield step:

```bash
source sim/env.sh && sim/mc-run.sh zero      # then: line, inflated, families
sim/mc-yield.sh sim/closed-loop-vref-mc/envelopes/<utc>-<sha>.line.json \
                sim/closed-loop-vref-mc/envelopes/<utc>-<sha>.inflated.json
```

`CM5_MC_DRY_RUN=1` renders and validates a campaign without submitting or writing
anything. Campaigns go to the batch fleet exactly as the grids do, split into jobs
sized from the fleet's own ceiling (`batch.job_ceiling_check: "split"`), and write
append-only `envelopes/` and `records/` with the seed, N, the fleet job ids, the
per-point statistics and the control verdict.

**What this PDK can and cannot sample is measured, not assumed.** `cornerPNP.lib`
`stat` and `cornerMOShv.lib` `mos_tt_stat` vary top-level `.param`s, so every
instance shares one draw: they are global statistical variation. The `*_mismatch`
sections are per-instance but gated on the subcircuit parameter `mm_ok` (default
`0`), which the migrated DUT does not set, so they sample exactly zero.
`cornerRES.lib` `res_stat` *is* per-instance, despite its own comment. Reproduce the
whole table in a few seconds:

```bash
source sim/env.sh && python3 -I sim/tools/stat_locality.py
```

The consequence — the bipolar matching term cannot be sampled at all, and statistics
exist only at typ so the process-corner axis collapses — is recorded in
[`0016`](../spec/decision-records/0016-statistical-mc-sections-and-window.md), and
is why the row is declared `ratified: false` under `spec_rows."6"` rather than
covered. The tool half is filed generically as
[`klayout-tools#5486`](https://github.com/2AMLogic/klayout-tools/issues/5486).

`klt yield` needs the `klt_yield_native` extension, which this host's shared `klt`
does not carry and which must not be installed into it. `sim/mc-yield.sh` reaches it
through a throwaway `uvx --from 'klayout-tools[yield]' klt` and records the resolved
version; `$CM5_KLT_YIELD` overrides the command.

## Prerequisites

- `git`, `python3`, `curl`, `dpkg-deb`, `sha256sum`, `klt` (klayout-tools).
- **ngspice ≥ 43.** Ubuntu 24.04's apt `ngspice-42` cannot load the OSDI objects (see
  `ENV-DECISION.md`, finding 2). Observed good: ngspice 46.
- Network access for the steps below. Nothing is installed host-wide; everything goes
  under `sim/build/` (gitignored).

## Cold start

All commands from the repo root.

**Fleet route.** On a fleet host the pinned PDK arrives through the fleet PDK store (2AMLogic/2am
`infra/aws/pdk-store.md`), not a hand copy, so step 1 is skipped. The store tree has no `.git` and
no `.pdk-revision`; `sim/env.sh` accepts its `$PDK_ROOT/ihp-sg13cmos5l/.pdk-store.json` marker when
`name` is `ihp-sg13cmos5l` and `version` equals the pin. Check it with
`bash sim/tests/test-env-pdk-store.sh` (fake trees, no real PDK needed).

```bash
# 1. PDK: a combined checkout at the pinned commit (ihp-sg13cmos5l/ needs the ihp-sg13g2/ sibling).
mkdir -p sim/build && git init -q sim/build/IHP-Open-PDK
git -C sim/build/IHP-Open-PDK fetch --depth 1 https://github.com/IHP-GmbH/IHP-Open-PDK f7bca32694fe3d58be0cc7d9df4b9f5db7161a14
git -C sim/build/IHP-Open-PDK checkout -q FETCH_HEAD

# 2. ngspice >= 43 (skip if `ngspice --version` already says 43 or newer).
#    ngspice-46.tar.gz sha256 (as computed on download) a0d1699af1940b06649276dcd6ff5a566c8c0cad01b2f7b5e99dedbb4d64c19b
(cd sim/build &&
  curl -fsSLO https://downloads.sourceforge.net/project/ngspice/ng-spice-rework/old-releases/46/ngspice-46.tar.gz &&
  tar -xzf ngspice-46.tar.gz && mkdir -p ngspice-obj && cd ngspice-obj &&
  ../ngspice-46/configure --prefix="$PWD/../ngspice-46-install" --with-x=no --disable-debug --enable-osdi --enable-klu=no &&
  make -j2 && make install)
export PATH="$PWD/sim/build/ngspice-46-install/bin:$PATH"

# 3. OSDI build (below), then:
source sim/env.sh              # prints the resolved paths, or a named error
sim/smoke/run_smoke.sh         # one `klt sim --backend local` unit; writes sim/smoke/records/<utc>-<sha>.json
```

### OSDI build

The PDK ships Verilog-A sources but no `.osdi`. Build them with the adopted builder,
pinned in `reuse.lock.json` (`sg13g2-bandgap@66f9d846…`, `sim/tools/build-osdi.sh`):

```bash
git clone -q https://github.com/2AMLogic/sg13g2-bandgap sim/build/sg13g2-bandgap
git -C sim/build/sg13g2-bandgap checkout -q 66f9d846130fc6f06ecaa24b1021c3304496f6b9
export PDK_ROOT="$PWD/sim/build/IHP-Open-PDK" PDK=ihp-sg13cmos5l SG13G2_TOOLS_CACHE="$PWD/sim/build/cache"
sim/build/sg13g2-bandgap/sim/tools/build-osdi.sh        # checksum-verified openvaf-r + libLLVM 21
```

Output lands in `$PDK_ROOT/ihp-sg13cmos5l/libs.tech/ngspice/osdi/` (`psp103`, `psp103_nqs`,
`r3_cmc`, `mosvar`). `cap_cmomi` / `cap_cmomf` are **not** built by it; no bench here needs them yet.

## Refusals

`source sim/env.sh` returns 1 with one of: `PDK_NOT_FOUND`, `SIBLING_MISSING` (no `ihp-sg13g2/`
next to `ihp-sg13cmos5l/`, so shared-model symlinks dangle), `REVISION_UNKNOWN`,
`PDK_REVISION_MISMATCH` (`installed <sha> at <path>, sim/pdk.json pins <sha>`).
Search order for `PDK_ROOT`: `$PDK_ROOT`, `sim/build/IHP-Open-PDK`, `/usr/share/pdk`,
`/usr/local/share/pdk`, `~/share/pdk`, `~/.ciel`, `~/.volare`.

## Records

`sim/smoke/records/*.json` are append-only: `run_smoke.sh` creates a new file per run and
refuses to overwrite one. Each states the simulator version, PDK revision, deck sha256,
corner and testbench, and embeds the `klt sim` envelope. The grid benches' `records/` and
`envelopes/` are append-only on the same terms (`cm5_record_path` refuses an existing path, and
`write_record` opens with `"x"`); a second run in the same UTC second at the same commit is the
only case that collides, and it exits 4 rather than overwriting.

The nine smoke records older than `20261113T165702Z-c786f8f.json` carry
`klt_envelope.environment.netlist_source: "extracted"`. That is a provenance mislabel
(issue #87): `smoke.cir` is a hand-written bring-up deck, so nothing was extracted from a
layout to produce it, and `klt sim` takes the field as the caller's word — the same error
decision record 0011 §8 corrected on the grid benches. The deck is not an xschem export
either, so `run_smoke.sh` now omits the optional field rather than declaring
`"schematic"`, and records from that one on carry no `netlist_source` key at all. The
nine earlier records are not edited — they are append-only, and each carries the
`deck_sha256` of what it actually ran.

## Model section check

`source sim/env.sh && python3 -I sim/tools/check-model-sections.py` statically parses
`cornerPNP.lib`, `cornerMOShv.lib` and `cornerRES.lib` and checks that every section
`spec/target-spec.md` §PVT names exists (plus `cornerPNP.lib` `stat`), naming the defining
file and the `.include` targets it resolves to. Exit 0 = all present, 1 = a section or include
is missing (or a symlink dangles), 2 = no models directory. `--models-dir` overrides
`$CM5_NGSPICE_MODELS`. Mismatch candidates (`mos_*_stat`, `mos_*_mismatch`, `res_stat`,
`res_*_mismatch`) are listed as informational only.

Offline exit-code test (fake models tree, no PDK needed): `bash sim/tests/test-model-sections.sh`.

`REQUIRED` is the checker's own hand-written list, so `bash sim/tests/test-grid-benches.sh`
check 8 ties it to the benches: it imports `REQUIRED` from this file and fails unless the
five grid requests' `corners.process` tables are identical and select exactly those
(corner file, section) pairs, less the non-corner `cornerPNP.lib` `stat` entry. Editing a
request's `section` or a `REQUIRED` entry alone is then a test failure, not a silent
"12/12 required sections found" for sections no bench selects (issue #61).

Finding (**at the pin**, 2026-11-13, issue #15): run against `PDK_ROOT=~/share/pdk`
delivered by the fleet PDK store, whose `ihp-sg13cmos5l/.pdk-store.json` reports version
`f7bca32694fe3d58be0cc7d9df4b9f5db7161a14` so `sim/env.sh` accepts it (#21), the tool exits 0
with **12/12 required sections found, 0 problems**. Every section name `spec/target-spec.md`
§PVT writes resolves verbatim — `cornerPNP.lib` `typ`/`bcs`/`wcs`/`stat`, `cornerMOShv.lib`
`mos_tt`/`mos_ff`/`mos_ss`/`mos_sf`/`mos_fs`, `cornerRES.lib` `res_typ`/`res_bcs`/`res_wcs` —
so **no rename, and the spec text needs no decision record**. `stat` pulls in
`sg13cmos5l_pnpMPA_stat.lib` as the spec says. Negative control at the pin: the same
`cornerPNP.lib` copied to a scratch directory with its `.LIB stat` block deleted, then
`--models-dir` at that copy, exits 1 with `ERROR: cornerPNP.lib section 'stat' not defined`
(11/12). `sim/smoke/run_smoke.sh` passes at the pin on ngspice-47 — record
`sim/smoke/records/20261113T095737Z-66c149b.json`.

All mismatch candidates exist too (`cornerMOShv.lib` `mos_tt_stat` and `mos_*_mismatch`;
`cornerRES.lib` `res_stat`, `res_stat_mismatch`, `res_*_mismatch`) but stay informational:
which of them the Monte Carlo benches use is deliberately **not** decided here.

Second finding — **the store bundle materializes the shared files, and that matters.** An
upstream combined git checkout at this pin carries the SG13G2-shared models as relative
symlinks into `../ihp-sg13g2` (`pdk.json` `variant_of_checkout`); the store bundle ships them
as real files. Read this from the checker's own output, not from the pin file: every section
row carries a `defined_in` realpath — the file that defines the section — and each of its
`.include` targets gets its own `defined_in` realpath, so a path that lands inside
`ihp-sg13g2/` means that install resolves that shared file through a symlink. On the verified
store host every such path stays inside `ihp-sg13cmos5l/`, and that is load-bearing rather
than cosmetic: the store's sibling `ihp-sg13g2` tree is pinned at **v0.3.0, not at this dev
commit**, and `cornerRES.lib`, `sg13g2_moshv_mod.lib` and `resistors_mod.lib` differ in
content between the two trees. Live symlinks on this host would therefore resolve the
SG13CMOS5L models to v0.3.0 content while `env.sh` still reported the `f7bca32` pin.
Materialized copies are what keep the models at the pin. A host that installs a raw combined
git checkout at the same pin instead resolves the same sections and includes through those
symlinks, into whatever revision its own `ihp-sg13g2` holds — where `defined_in` lands
describes the install, not the PDK, which is why the per-file inventory of it that
`pdk.json` used to carry was removed (issue #66) in favour of this live read.

`spec/target-spec.md` §PVT still carries its pre-verification caveat ("not verified at the
`dev` pin") and its unqualified symlink statement; retiring both needs a decision record, so
it is tracked in #62 rather than edited here.

## Documented-figure check

`python3 -I sim/tools/check-documented-figures.py` re-derives the figures that in-scope
documents state, from the committed envelopes those documents cite — the committed version of
the one-off script PR #98 used pre-commit (it caught six transcription errors, and all four
errors the Judge then required sat in prose a per-cell table check never looks at). A figure
is checked only where the document declares it: an HTML comment carrying one JSON annotation
immediately above the block (paragraph, list item, or table) that states it. The prose stays
human-readable; the annotation is the machine-checkable form. For each annotation the checker
re-derives the value from the envelope's full-precision `corners[].measurements[].value`,
rounds **once** to the printed literal's own decimal places, and requires the printed literal
to occur in the covered block as a standalone number — the presence match is boundary-aware,
so a short literal is not satisfied by a longer number containing it (`0` is not satisfied by
the `0` inside `3.30`) while sign-leading literals such as `−68.7` still match, and a figure
may abut a sentence-ending period — a following dot is excluded only when it starts a decimal
fraction (`2.97` still does not match inside `2.970V`). For an unsigned figure the left
boundary is also sign-aware: a preceding `-` blocks the match only when it reads as a sign,
so an unsigned printed value is not satisfied by prose stating its negation (`68.7` does not
match `−68.7`), while a `+` prefix (`+172.9` satisfies `172.9` — the same number, not a flip)
and a digit-preceded range hyphen (`0.40-0.60`) still match. Editing the
prose without the annotation fails, and editing the annotation without the prose fails too.
A second rounding of a rounded value (the PR #98
`got/req` bug) is exactly what this forbids. Extent claims (`range` endpoints, plain
`extremum` values) are bounds, not rounded values, so their comparison is directional: a minimum is
checked against the floored rounding and a maximum against the ceilinged rounding, each at
the printed literal's own decimal places — a printed endpoint may widen the stated range but
never narrow it. `0.37–0.64` printed as `0.4–0.6` is rejected (that literal is the PR #98
defect in its original form); `0.37–0.64`, a conservatively widened `0.3–0.7`, and a maximum
whose ceiling coincides (`68.3298…` → `68.330`) all pass. A degenerate (single-valued) range
that is not exact at the printed precision must print as two straddling literals — each
endpoint is a bound rounded directionally, so 0.125 V at two decimals is `0.12 … 0.13`, never
`0.12 … 0.12` or `0.13 … 0.13`, each of which contradicts one endpoint's rounding; no
committed measurement hits this today, and one surfacing at #107 would be rejected naming
the endpoint's expected literal. An `extremum` whose corner is `keyed_to` another
measurement states that corner's **cell value**, not a bound of anything, so it is compared
against the nearest rounding instead of the directional bound — a floored restatement of a
keyed cell is rejected (issue #113 deliberately reversed the behaviour on that path; no
committed document uses `keyed_to`, so no committed figure changes).

**Scope of the convention.** The conservative-rounding convention applies to unratified
documents (bench READMEs, `README.md`, `ROADMAP.md`). Ratified text stays as recorded and is
never rewritten for it: a ratified record is superseded, never rewritten, so it may print the
nearest rounding of a figure a bench README prints as a bound. The known cases are
`spec/target-spec.md`, `spec/decision-records/0011-corner-verification-pvt-grids.md` and
`spec/decision-records/0015-psrr-dc-attribution.md`, which print the closed-loop PSRR worst
case as `55.249` dB (and `+172.8` µV for its `dvref_v` maximum) where
`sim/closed-loop-psrr-op/README.md` prints the floored `55.248` and ceilinged `+172.9`. Both
come from two benches that agree to ~1e-7 dB (record `0015:203-204`): `closed-loop-psrr`
gives `55.24874687691` dB and `+1.728075273892e-04` V, `closed-loop-psrr-op` gives
`55.24874700214` dB and `+1.728075248977e-04` V; a reader comparing them is seeing two
roundings, not two results.

**A worst-case row inside a per-corner table.** Annotation kind follows the claim the document
makes about a figure, not its position in the table. A row (or cell) the document presents as
the bench's worst case is an extent claim and is annotated plain `extremum` (directional
rounding); the other rows of the same table are `cell` (nearest rounding). Both kinds can stack
above one table, each narrowed to its row by `anchor`. So in the 12-row mechanism table of
`sim/closed-loop-psrr-op/README.md`, the bolded `wcs`/2.970 V/125 °C row prints `55.248` dB
(floored minimum) and `+172.9` µV (ceilinged maximum) as `extremum`, while its 11 siblings print
nearest roundings (`55.858`, `+161.1`, ...) as `cell`. Annotating that row `cell` would be
rejected by the checker, since it requires the nearest `55.249` / `+172.8`; that is the
rounding the #114 ruling restated away at this site. (The annotations themselves are #107's
job; this paragraph only fixes the convention they follow.)

Five annotation kinds, one per claim class: `cell` (one corner's measurement), `count`
(corners satisfying a `predicate`, carrying a `status`, or the subset size; printed `N` or
`N/total`), `range` (min/max over a `subset`, endpoints compared directionally as above),
`pct_change` (change from a `from` corner to
every corner of the subset, or split `per` field with one printed value per group), and
`extremum` (the corner actually holding the min/max, or `keyed_to` another measurement's
extremum; a plain extremum's value rounds toward the conservative side, a keyed cell is
compared at the nearest rounding). `subset` is equality/membership over the four fields an envelope corner carries —
`process`, `supply_v` (mapping; a bare value matches any net, `supply_v.<net>` names one),
`temperature_c`, `corner_id` (glob). Units convert through a small explicit scale table
(V/mV/µV/nV, A/mA/µA/nA, dB, dimensionless) — `dvref_v` is recorded in V and printed in µV.
An optional `anchor` narrows a table-level annotation to the row containing it, so stacked
annotations above one table stay coupled to their own rows. The full schema is the checker's
docstring.

Scope is enumerated by `sim/documented-figures.json`, not globbed; each `envelope` path
resolves relative to its document's directory. The first entry is
`sim/closed-loop-psrr/README.md` (18 annotations); annotating the other four benches is
follow-up #107. Exit 0 = every annotation re-derives and matches, with a coverage summary
that accounts for **every decimal literal** in the document: decimals on annotation lines
plus covered decimals whose literal equals one of the annotations' printed figures
(`printed.value`/`min`/`max`/`values`) count as **asserted**; covered decimals matching no
printed figure are **unasserted inside covered blocks** — the count that tracks #107's
progress across the benches; the rest are **un-annotated**; the three buckets sum to the
document's decimal-literal total (54 = 36 + 9 + 9 for `closed-loop-psrr`). The matching is
by literal text only and cannot attribute per occurrence, so it both over-reports (corner-id
and table-key decimals inside covered blocks — this document's `2.970`/`3.630` corner ids and
`2.97`/`3.30`/`3.63` table keys — count as unasserted though the `printed.corner`/anchor
checks cover them) and under-reports (a covered decimal coinciding with a different
annotation's printed literal — this document's resolution-bullet `0.1` — counts as asserted
though it is a different quantity). All figures are reported, never failed — un-annotated
figures are exit 0 by design, so a bench nobody has annotated yet cannot turn CI red.
Exit 1 =
a mismatch, a malformed annotation, a printed literal absent from its covered block, or a
document / cited envelope missing. Exit 2 = manifest unreadable or bad arguments. Offline by
construction: committed files under the repo root only, no network, no ngspice, no absolute
paths. Fake-tree suite: `bash sim/tests/test-documented-figures.sh` (the four PR #98 error
shapes each asserted to fail naming file + claim + expected value, the exit-code contract,
unit scaling, the keyed nearest-rounding split with both verdicts of the reversal pinned,
boundary-aware literal presence, the degenerate-range straddle, and a real-tree exit-0
assertion plus the real-tree decimal accounting); inventoried under `attest/item10.json`.

## Post-layout verification (T1 item 7): the extraction of record and the five deltas

```bash
source sim/env.sh && sim/pex-run.sh                           # extraction of record; exit 0
source sim/env.sh && sim/pex-delta-run.sh closed-loop-startup  # one bench's delta; exit 0 pass, 5 fail
```

Both runners drive `klt pex --engine klayout-runset --deck sg13cmos5l` at the `klt` 0.10.0
pin (decision record 0025): the PDK's own LVS runset recognises the `pnpMPA` the curated deck
declares no class for (the 0012 gap, klayout-tools#5477/#6559), `--deck` attaches the curated
deck's lumped-RC parasitics to the runset devices by geometric net correspondence
(klayout-tools#6606), and `--device-param` carries every measured parameter onto the cards.
`pex-run.sh` is the extraction of record — `--extract-only`, the device inventory, exit 0 only
when the extracted netlist instantiates the schematic DUT's 20 cards / 27 units **and**
parasitics attached — and writes layout-derived artifacts only. `pex-delta-run.sh <bench>`
re-runs one item-5 bench's committed `klt sim` request on both legs over its whole grid on the
batch fleet (`--backend batch --wait-for-capacity 600`) and commits the envelope, the record
and — unless a byte-identical one is there already — the extracted netlist. **Those five
envelopes are what the manifest cites for item 7**, and every figure in them is SIMULATED.

The one deck binds on both legs because `tools/pex_derive.py` stages the schematic DUT with
the extracted header's pin list (`det fb sns1 sns2 vdd vref vss`: the block pins plus the
probe nets the benches measure, `--rename-declared-pins` spelling), promotes `det` to a
`bandgap_startup` pin, declares `sub!` global inside the DUT so `--flatten-schematic` keeps
it, and rewrites the bench's `v(xdut.…)` probes to the pin names. Nothing under `design/` or a
bench directory is edited. The schematic leg is the item-5 bench's circuit — all 1,485 of its
values are bit-identical to the item-5 envelopes — which `tests/test-pex-device-inventory.sh`
re-derives offline with the inventory and every record's per-row reduction.

The result is **`unmet` / `check_failed`**: `tc_box`/`tc_endpoint` miss the ratified Target at
all 15 units post-layout and `psrr_dc` at 23 of 45, attributed to the folded poly resistors'
PDK serpentine parameters (issue #286). `CM5_PEX_PROBE=typ/3.3/27` narrows a delta run to one
local corner under `sim/build/` for debugging; it is never a citable artifact. Full account,
with every disclosure the runset route makes (`body_bias: not_assessed`,
`substrate_return`, the coarser merged parasitic model): [`pex-bandgap-top/README.md`](pex-bandgap-top/README.md).

## Item 9 attestation

`attest/item9.json` inventories the shipped benches and the documented cold start for T1 item 9;
`evidence/item9.json` is the committed `klt signoff --attest 9` envelope. See `attest/README.md`.
