#!/usr/bin/env bash
# sg13cmos5l-bandgap -- closed-loop vref bench runner (issue #14, Part of #5). Cold-start:
#
#   source sim/env.sh && sim/closed-loop-vref-pvt/run.sh   # prerequisites: sim/README.md
#
# One corner (typ / 27 C / 3.30 V), one `klt sim --backend local` unit. Reads the DUT
# netlist from design/sg13cmos5l/netlist/ (migrated from the commit in reuse.lock.json, record 0006),
# then writes sim/closed-loop-vref-pvt/records/<UTC timestamp>-<short git sha>.json and
# never overwrites an existing record. Scratch: sim/build/closed-loop-vref-pvt/
# (gitignored). Figures are SIMULATED. The 45-point grid is NOT run here: see README.md.
#
# Exit: 0 record with vref_v; 2 deck template not renderable (a leftover @@placeholder@@);
# 3 missing prerequisite; 4 record exists; 5 simulation or measurement failed (a record stating
# the failure is written); 6 source netlist or pin missing/refused.
set -euo pipefail

BENCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SIM_DIR="$(cd "${BENCH_DIR}/.." && pwd)"
REPO_DIR="$(cd "${SIM_DIR}/.." && pwd)"
TAG="closed-loop-vref-pvt/run.sh"

# shellcheck source=../env.sh
source "${SIM_DIR}/env.sh" || { echo "${TAG}: sim/env.sh refused; see the error above." >&2; exit 3; }

# shellcheck source=../runner-lib.sh
source "${SIM_DIR}/runner-lib.sh"
cm5_gate "${TAG}" ngspice klt python3 sha256sum git
# psp103 for the MOS devices; r3_cmc for rppd/rhigh (sim/pdk.json lists it as built by the OSDI step).
cm5_osdi_gate "${TAG}" psp103 r3_cmc

cm5_pinned_source "${TAG}" "${REPO_DIR}"

WORK="${SIM_DIR}/build/closed-loop-vref-pvt"
rm -rf "${WORK}"; mkdir -p "${WORK}"

cm5_stage_dut "${TAG}" "${REPO_DIR}" "${WORK}"

DECK="${WORK}/deck.cir"
# The same renderer the grid uses, with bench.json's `deck_substitutions` for @@VDD@@ (issue
# #258). Line 1 is a generated `*` comment on purpose (issue #19): `klt sim` `.include`s this
# deck into a top deck of its own, so a SPICE title line here would be parsed as a netlist
# element -- a bare title line failed the first run with "Unable to find definition of
# model" (an S-prefix switch instance with no model) before any analysis started.
cm5_render_deck "${TAG}" "${BENCH_DIR}/vref.cir.tmpl" "${BENCH_DIR}/bench.json" "${WORK}" "${DECK}"

# One point of the committed 45-point request: same model sections, analysis and measurements,
# narrowed to the request's own `typ` corner bundle at 27 C / 3.30 V. Only `netlist`, the three
# corner axes and `timeout_s` change -- the PDK-relative section libraries and the
# `$PDK_ROOT/...` osdi_preload entries are taken from the request file verbatim, so this probe
# and the batch grid read the same models (issue #30).
python3 -I - "${BENCH_DIR}/request-45pt.json" "${WORK}/request.json" "${DECK}" <<'PY'
import json, sys
src, dst, deck = sys.argv[1:]
r = json.load(open(src))
r["netlist"] = deck
typ = [p for p in r["corners"]["process"] if p["name"] == "typ"]
if len(typ) != 1:
    sys.exit("request-45pt.json has no single 'typ' process bundle to narrow to")
r["corners"] = {"process": typ, "supply_v": {"Vvdd": [3.3]}, "temperature_c": [27]}
r["options"]["timeout_s"] = 300  # one unit, run locally: generous where the grid's is per-unit
r.pop("batch", None)             # the job-ceiling check is a batch-only concern
json.dump(r, open(dst, "w"), indent=2)
PY

cm5_record_path "${TAG}" "${REPO_DIR}" "${BENCH_DIR}/records"

KLT_RC=0
klt sim --backend local --format json -o "${WORK}/out" "${WORK}/request.json" > "${WORK}/envelope.json" 2>"${WORK}/klt.err" || KLT_RC=$?

set +e
python3 -I - "${WORK}/envelope.json" "${REC}" "${DECK}" "${BENCH_DIR}/vref.cir.tmpl" "${CM5_DUT_FETCHED}" \
  "${NGSPICE_VERSION}" "${CM5_PDK_REVISION}" "${SHA}" "${STAMP}" "${SIM_DIR}/pdk.json" \
  "${SRC_REPO}" "${SRC_COMMIT}" "${KLT_RC}" "${WORK}/klt.err" "${SIM_DIR}/tools" \
  "${CM5_DUT_SHA256}" "${CM5_DUT_SUBCKT}" <<'PY'
import json, sys
(env_p, rec_p, deck_p, tmpl_p, dut_p, ngspice, pdk_rev, sha, stamp, pin_p,
 src_repo, src_commit, klt_rc, klt_err_p, tools_dir,
 staged_dut_sha256, staged_dut_subckt) = sys.argv[1:]
sys.path.insert(0, tools_dir)
from cm5_record import collect, klt_version as get_klt_version, sha256, write_record
pin = json.load(open(pin_p))
klt_version = get_klt_version()
try:
    envelope = json.load(open(env_p))
except Exception:
    envelope = None

NAMES = ("vref_v", "vref_prev_v", "fb_v", "sns1_v", "sns2_v", "vref_settle_v")
values = collect(envelope, NAMES)

SETTLE_V = 1e-3  # settle criterion: |vref(2.0 ms) - vref(1.5 ms)| < 1 mV
reason = None
if int(klt_rc) != 0:
    reason = "klt sim exited %s: %s" % (klt_rc, open(klt_err_p).read()[-400:].strip())
elif not set(NAMES) <= set(values):
    reason = "klt envelope has no value for: %s" % ", ".join(sorted(set(NAMES) - set(values)))
elif abs(values["vref_v"] - values["vref_prev_v"]) >= SETTLE_V:
    reason = "vref not settled: |vref(2.0ms)-vref(1.5ms)| = %.3g V >= %.0e V" % (
        abs(values["vref_v"] - values["vref_prev_v"]), SETTLE_V)

record = {
    "kind": "closed-loop-vref",
    "label": "SIMULATED",
    "status": "failed" if reason else "ok",
    "testbench": "sim/closed-loop-vref-pvt/vref.cir.tmpl",
    "corner": {"process": "typ", "vdd_v": 3.3, "temperature_c": 27},
    "timestamp_utc": stamp,
    "repo_git_sha": sha,
    "pdk_revision": pdk_rev,
    "pdk": {"name": pin["pdk"], "pin_file": "sim/pdk.json"},
    "source_repo": src_repo,
    "source_commit": src_commit,
    "source_path": "design/sg13cmos5l/netlist/bandgap_top.spice",
    "source_file_sha256": sha256(dut_p),
    # The staged DUT is the source wrapped in `.subckt <staged_dut_subckt> vdd vref vss`
    # with its `.end` card dropped, derived by cm5_stage_dut and never committed (decision
    # record 0013). source_file_sha256 still pins the unedited source; this pins what RAN.
    "staged_dut_sha256": staged_dut_sha256,
    "staged_dut_subckt": staged_dut_subckt,
    "simulator": {"ngspice": ngspice, "klt": klt_version, "backend": "local"},
    "deck_sha256": sha256(deck_p),
    "template_sha256": sha256(tmpl_p),
    "osdi_preload": ["psp103.osdi", "r3_cmc.osdi"],
    "settle_criterion": "abs(vref at 2.0 ms - vref at 1.5 ms) < 1 mV; vref_v read at 2.0 ms of a 2 ms transient",
    "measurements": values,
    "klt_envelope": envelope,
}
if reason:
    record["failure_reason"] = reason
else:
    record["vref_v"] = values["vref_v"]
write_record(rec_p, record)
print("closed-loop-vref-pvt/run.sh: wrote", rec_p)
if reason:
    print("closed-loop-vref-pvt/run.sh: FAILED:", reason, file=sys.stderr)
    sys.exit(5)
print("  vref_v = %.6g V (simulated, typ/27C/3.30V, closed loop)" % values["vref_v"])
PY
exit $?
