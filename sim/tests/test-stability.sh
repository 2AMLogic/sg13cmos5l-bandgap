#!/usr/bin/env bash
# Offline stability bench tests. Check the loop opening, verdicts and committed records,
# then exercise collection and restart with a fake PDK and fleet. Run: bash sim/tests/test-stability.sh
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=../runner-lib.sh
source "${root}/sim/runner-lib.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
cm5_stage_dut test-stability "${root}" "${work}"
python3 -I - "${root}" "${CM5_DUT}" <<'PY'
import json, sys
from pathlib import Path

root, staged = Path(sys.argv[1]), Path(sys.argv[2])
sys.path.insert(0, str(root / "sim/tools"))
import stability as s

fails = []
def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)

bench = json.load(open(root / "sim/closed-loop-stability/bench.json"))

opened = s.open_schematic(staged.read_text())
check("schematic: the amplifier drives `drive`",
      "Xx2 sns2 sns1 vss drive vdd bandgap_amp" in opened)
check("schematic: core and startup stay on fb",
      "Xx1 vdd vss fb sns1 sns2 vref bandgap_core" in opened
      and "Xx3 vdd vss sns1 fb bandgap_startup" in opened)

try:
    s.check_extraction(root, bench)
    bound = True
except ValueError as exc:
    print("     %s" % exc)
    bound = False
check("extracted: netlist and envelope bind to the current top GDS", bound)
old = dict(bench,
           extracted_envelope="sim/pex-bandgap-top/envelopes/20261210T162931Z-c7eaba5.closed-loop-psrr.json",
           extracted_netlist="sim/pex-bandgap-top/extracted/20261210T162502Z-c7eaba5.spice")
for inputs, message in ((old, "current top GDS"),
                        (dict(bench, extracted_netlist=old["extracted_netlist"]), "PEX envelope")):
    try:
        s.check_extraction(root, inputs)
        check("extracted: rejects mismatched " + message, False)
    except ValueError as exc:
        check("extracted: rejects mismatched " + message, message in str(exc))

source = (root / bench["extracted_netlist"]).read_text()
opened = s.open_extracted(source)
def on(net):
    return sorted(t[0] for t in (l.split() for l in opened.splitlines())
                  if t and t[0].startswith("X$") and net in t[1:5])
changed = [(a.split(), b.split()) for a, b in zip(source.splitlines(), opened.splitlines()) if a != b]
check("extracted: three device cards and the header change", len(changed) == 4)
check("extracted: `drive` has the two output drains and the tail gate", len(on("drive")) == 3)
check("extracted: fb keeps three mirror gates and the startup drain", len(on("fb")) == 4)
for bad in (source.replace(" d1 fb ", " d9 fb "), source.replace("tail fb", "tail fbx")):
    try:
        s.open_extracted(bad)
        check("extracted: a missing driver is refused", False)
    except ValueError:
        check("extracted: a missing driver is refused", True)

ac = lambda **m: s.ac_verdict(m, {})
one = dict(crossover_hz=1e6, gain_above_crossover_db=0.0)
check("ac: one crossing, positive margin", ac(phase_margin_deg=45.0, **one) == ("1", "stable"))
check("ac: one crossing, negative margin", ac(phase_margin_deg=-69.0, **one) == ("1", "unstable"))
check("ac: a second crossing is reported, not graded",
      ac(crossover_hz=1e6, gain_above_crossover_db=3.0, phase_margin_deg=45.0)
      == (">=2", "undetermined"))
check("ac: no crossing is reported", s.ac_verdict(
    {"crossover_hz": None},
    {"crossover_hz": ["[tian_metric_unavailable] (no_falling_crossing)"]}) == ("0", "undetermined"))
check("ac: a failed run is not a crossing count",
      s.ac_verdict({"crossover_hz": None}, {}) == (None, "undetermined"))

rules = bench["verdict_rules"]
tran = lambda e, l: s.tran_verdict({"early_pp_v": e, "late_pp_v": l}, rules)
check("tran: decay", tran(1e-6, 1e-8) == "stable")
check("tran: growth", tran(1e-6, 1e-5) == "unstable")
check("tran: sustained oscillation", tran(1.0, 1.0) == "unstable")
check("tran: neither", tran(1e-6, 8e-7) == "undetermined")
check("tran: missing", tran(None, None) == "undetermined")

import tempfile
def classify(diagnostics, remote=None):
    d = Path(tempfile.mkdtemp(dir=staged.parent))
    corner = {"corner_id": "c", "measurements": [{"name": "late_pp_v", "value": None}],
              "diagnostics": diagnostics}
    (d / "stdout.json").write_text(json.dumps({"corners": [corner],
                                               "environment": {"remote": remote or {}}}))
    (d / "stderr").write_text("")
    return s.collection(d)
check("collection: an unavailable measurement is a completed run", classify([]) == "collected")
for code in ("orphaned", "budget_exceeded", "timeout_budget_unreachable"):
    check("collection: %s is skipped work" % code, classify([{"code": code}]) == "skipped")
    check("collection: %s beside a lost shard may have a live job" % code,
          classify([{"code": code}, {"code": "lost_shard"}]) == "skipped-open")
check("collection: an unrun count alone is incomplete",
      classify([], {"unrun_units": 1}) == "partial")

# Every committed record re-derives from its envelopes.
for path in sorted((root / "sim/closed-loop-stability/records").glob("*.json")):
    rec = json.load(open(path))
    env = {k: s.points(json.load(open(root / v["file"]))) for k, v in rec["envelopes"].items()}
    rows = s.reduce_points(env["ac"], env["tran"], env.get("tran_half"), rec["verdict_rules"])
    check("%s re-derives from its envelopes" % path.name,
          rows == rec["points"] and s.summarise(rows) == rec["summary"])
    check("%s covers %s" % (path.name, "1 point" if rec["dut"] == "control" else "45 points"),
          len(rows) == (1 if rec["dut"] == "control" else 45))

print("%d failure(s)" % len(fails))
sys.exit(1 if fails else 0)
PY

# Drive the public runner against a fake fleet. Only a resumed call with the original
# on-disk job identities can collect those jobs again.
bench="${root}/sim/closed-loop-stability"
export FLEET="${work}/fleet"
export PDK_ROOT="${work}/pdk"
export PATH="${work}/bin:${PATH}"
mkdir -p "${work}/bin" "${FLEET}"
tech="${PDK_ROOT}/ihp-sg13cmos5l/libs.tech/ngspice"
mkdir -p "${tech}/models" "${tech}/osdi"
touch "${tech}/models/cornerMOShv.lib" "${tech}/osdi/"{psp103,r3_cmc}.osdi
python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["revision"])' \
  "${root}/sim/pdk.json" > "${PDK_ROOT}/.pdk-revision"

fixture="${bench}/envelopes/20261229T024701Z-8783e50.extracted"
ln -s "${fixture}.ac.json" "${FLEET}/ac.json"
ln -s "${fixture}.tran.json" "${FLEET}/pulse.json"
python3 -I - "${FLEET}" <<'PY'
import json, sys
from pathlib import Path
fleet = Path(sys.argv[1])
ac = json.loads((fleet / "ac.json").read_text())["environment"]["remote"]
pulse = json.loads((fleet / "pulse.json").read_text())["environment"]["remote"]
(fleet / "receipt").write_text(json.dumps({"job_id": ac["job_id"]}))
(fleet / "map").write_text(json.dumps({"shards": [{"job_id": job, "state": "collected"}
                                                  for job in pulse["job_ids"]]}))
PY
cat > "${work}/bin/klt" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ "$1" != --version ]] || { echo 'klt test'; exit 0; }
[[ "$*" == *'--backend batch'* ]]
mode=fresh
for arg in "$@"; do [[ "${arg}" != --resume ]] || mode=resume; done
while [[ "$1" != -o ]]; do shift; done
dir="$2"; run="${dir##*/out-}"
mkdir -p "${dir}"
echo "${run} ${mode}" >> "${FLEET}/calls"
# Bound a regression that tries to launch forever, even with the stubbed sleep.
(( $(wc -l < "${FLEET}/calls") <= 5 )) || { echo 'unexpected extra submission' >&2; exit 1; }
# Variants of the pulse envelope: every corner lost, or 30 skipped by the worker.
variant() {
  python3 -I - "${FLEET}/pulse.json" "$1" <<'PY'
import json, sys
e, kind = json.load(open(sys.argv[1])), sys.argv[2]
hit = [] if kind == "complete" else [c for c in e["corners"]
       if kind == "lost" or any(d.get("code") == "lost_shard" for d in c.get("diagnostics") or [])]
for c in hit:
    c["diagnostics"] = [{"code": "lost_shard" if kind == "lost" else "orphaned", "message": "x"}]
    for m in c.get("measurements") or []:
        m["value"] = None
if kind == "orphaned":
    e["environment"]["remote"]["unrun_units"] = len(hit)
if kind == "complete":
    for c in e["corners"]:
        c["diagnostics"] = []
    for k in ("unrun_units", "unlaunched_shards"):
        e["environment"]["remote"].pop(k, None)
print(json.dumps(e))
PY
}
case "${run}" in
  ac)
    if [[ "${SCENARIO}" == refused && ! -e "${FLEET}/refused" ]]; then
      touch "${FLEET}/refused"
      echo 'klt: waiting for capacity' >&2
      echo '{"error":{"code":"batch_concurrency_cap"}}' >&2
      exit 1
    fi
    if [[ "${SCENARIO}" == unknown* ]]; then
      # A prior refusal in progress output does not describe the final paid launch.
      echo 'prior refusal: {"code": "batch_no_capacity"}' >&2
      if [[ "${SCENARIO}" == unknown-timeout ]]; then
        echo 'klt-sim-unconfirmed: paid launch command timed out' >&2
      else
        echo '{"error":{"code":"batch_launch_unknown","job_id":"klt-sim-unconfirmed"}}' >&2
      fi
      if [[ "${SCENARIO}" == unknown-receipt ]]; then
        if [[ "${mode}" == fresh ]]; then
          echo '{"job_id":"klt-sim-unconfirmed","launch_outcome_unknown":true}' > "${dir}/batch-receipt.json"
        else
          grep -q klt-sim-unconfirmed "${dir}/batch-receipt.json"
        fi
      else
        echo '{}' > "${dir}/checkpoint.json"  # A corner checkpoint alone has no paid job ID.
      fi
      exit 1
    fi
    if [[ "${mode}" == resume ]]; then cmp "${FLEET}/receipt" "${dir}/batch-receipt.json"; fi
    cp "${FLEET}/receipt" "${dir}/batch-receipt.json"
    cat "${FLEET}/ac.json" ;;
  tran|tran-half)
    if [[ "${SCENARIO}" == orphaned ]]; then variant orphaned; exit 4; fi
    if [[ "${SCENARIO}" == shrink && "${mode}" == resume ]]; then
      if [[ ! -e "${FLEET}/shrunk" ]]; then
        touch "${FLEET}/shrunk"; variant lost; exit 4
      fi
      echo 'failed to collect the recorded shards' >&2
      exit 1
    fi
    if [[ "${SCENARIO}" == down ]]; then exit 1; fi
    if [[ "${mode}" == fresh ]]; then
      sha256sum "$3" > "${dir}/request.sha256"
      cp "${FLEET}/map" "${dir}/batch-shards.json"
    else
      cmp "${FLEET}/map" "${dir}/batch-shards.json"
      if ! sha256sum --check --status "${dir}/request.sha256"; then
        echo '{"error":{"code":"resume_fingerprint_mismatch"}}' >&2
        exit 1
      fi
      if [[ "${SCENARIO}" != restart && "${SCENARIO}" != complete ]]; then
        echo 'failed to collect the recorded shards' >&2
        exit 1
      fi
    fi
    if [[ "${SCENARIO}" == complete ]]; then variant complete; exit 0; fi  # every shard done
    cat "${FLEET}/pulse.json"
    exit 4 ;;
  *) echo "unexpected grid: ${run}" >&2; exit 1 ;;
esac
STUB
printf '#!/bin/sh\necho ngspice-47\n' > "${work}/bin/ngspice"
printf '#!/bin/sh\nexit 0\n' > "${work}/bin/sleep"
cat > "${work}/bin/date" <<'STUB'
#!/bin/sh
if [ "$1" = -u ]; then echo "${TEST_STAMP}"; else exec /bin/date "$@"; fi
STUB
chmod +x "${work}/bin/"*

runner_fixture() {
  repo="${work}/$1"
  target="${repo}/sim/closed-loop-stability"
  mkdir -p "${target}"
  cp "${bench}"/*.cir.tmpl "${bench}"/*.json "${bench}/run.sh" "${target}"
  ln -s "${root}/sim/"{env.sh,pdk.json,runner-lib.sh,tools,pex-bandgap-top} "${repo}/sim/"
  ln -s "${root}/layout" "${repo}/layout"
  git init -q "${repo}"
  git -C "${repo}" -c user.name=test -c user.email=test@example.org commit -qm fixture --allow-empty
  : > "${FLEET}/calls"
}

invoke() {
  local rc=0 want="${4:-5}"
  SCENARIO="$1" TEST_STAMP="$2" CM5_SUBMIT_DEADLINE="$3" \
    bash "${target}/run.sh" extracted > "${work}/runner.log" 2>&1 || rc=$?
  if [[ "${rc}" != "${want}" ]]; then cat "${work}/runner.log" >&2; exit 1; fi
}

for state in unknown-receipt unknown-no-receipt unknown-timeout; do
  runner_fixture "${state}"
  invoke "${state}" first 4102444800
  grep -q klt-sim-unconfirmed "${work}/runner.log"
  invoke "${state}" second 4102444800
  calls='ac fresh'
  [[ "${state}" != unknown-receipt ]] || calls+=$'\nac resume'
  diff -u <(echo "${calls}") "${FLEET}/calls"
  echo "ok   ${state}: one fresh AC submission across two invocations"
done

runner_fixture partial
invoke refused first 4102444800
diff -u <(printf '%s\n' 'ac fresh' 'ac fresh' 'tran fresh' 'tran resume') "${FLEET}/calls"
cmp "${FLEET}/pulse.json" "${target}"/envelopes/first-*.extracted.tran.json
python3 -I - "${target}"/records/first-*.extracted.json <<'PY'
import json, sys
record = json.load(open(sys.argv[1]))
assert record["envelopes"]["tran"]["status"] == "error"
assert record["summary"]["tran_verdict"] == {"stable": 15, "undetermined": 30}
assert set(record["envelopes"]) == {"ac", "tran"}
PY
echo 'ok   confirmed refusal retries and a failed resume preserves all 15 pulse measurements'

: > "${FLEET}/calls"
invoke restart second 0
diff -u <(printf '%s\n' 'ac resume' 'tran resume') "${FLEET}/calls"
cmp "${FLEET}/pulse.json" "${target}"/envelopes/second-*.extracted.tran.json
echo 'ok   restart collects the five original pulse shard IDs'

# Changed inputs while shards are unresolved: stop before klt, and publish nothing stale.
sed -i 's/"timeout_s": 900/"timeout_s": 901/' "${target}/request-tran.json"
: > "${FLEET}/calls"
invoke restart changed 0
grep -q 'inputs differ' "${work}/runner.log"
diff -u <(echo 'ac resume') "${FLEET}/calls"
if compgen -G "${target}/envelopes/changed-*.extracted.tran.json" > /dev/null; then
  echo 'FAIL changed inputs published a stale pulse envelope' >&2
  exit 1
fi
echo 'ok   changed inputs do not dispatch over unresolved shards or publish stale measurements'

# A changed rendered deck must not replace an unconfirmed AC receipt with a second launch.
runner_fixture changed-deck
invoke unknown-receipt first 4102444800
printf '.param restart_probe=1\n' >> "${target}/ac.cir.tmpl"
invoke unknown-receipt second 4102444800
grep -q 'inputs differ' "${work}/runner.log"
diff -u <(echo 'ac fresh') "${FLEET}/calls"
echo 'ok   a changed deck does not launch beside an unconfirmed AC job'

# An all-lost response must not displace measured corners, within or across invocations.
all_measured() {
  python3 -I - "$1" <<'PY'
import json, sys
record = json.load(open(sys.argv[1]))
assert record["summary"]["tran_verdict"] == {"stable": 15, "undetermined": 30}, record["summary"]
PY
}
runner_fixture shrink
rm -f "${FLEET}/shrunk"
invoke shrink first 4102444800
all_measured "${target}"/records/first-*.extracted.json
rm -f "${FLEET}/shrunk"
: > "${FLEET}/calls"
invoke shrink second 0
cmp "${FLEET}/pulse.json" "${target}"/envelopes/second-*.extracted.tran.json
echo 'ok   an all-lost retry keeps the 15 measured pulse corners'

# Worker-skipped corners are incomplete: exit 5, evidence kept, no retry and no half step.
runner_fixture orphaned
invoke orphaned first 4102444800
diff -u <(printf '%s\n' 'ac fresh' 'tran fresh') "${FLEET}/calls"
all_measured "${target}"/records/first-*.extracted.json
grep -q 'worker skipped' "${work}/runner.log"
echo 'ok   worker-skipped corners exit 5 with the partial evidence retained'

# An earlier runner's state has no input record. This is the state the base runner leaves after
# a launch timeout: nothing may be dispatched beside it, and its job ID must survive.
runner_fixture upgrade
legacy="${repo}/sim/build/closed-loop-stability/extracted/out-ac"
mkdir -p "${legacy}"
receipt='{"job_id":"klt-sim-base","state":"launching","launch_outcome_unknown":true}'
echo "${receipt}" > "${legacy}/batch-receipt.json"
invoke restart first 4102444800
grep -q 'earlier runner' "${work}/runner.log"
[[ ! -s "${FLEET}/calls" ]]
diff -u <(echo "${receipt}") "${legacy}/batch-receipt.json"
echo 'ok   an inherited unconfirmed receipt is preserved and nothing is launched beside it'

# A completed grid does not block the next deck, and stays reusable for its own inputs.
runner_fixture completed
invoke complete first 4102444800 0
cp "${target}/tran.cir.tmpl" "${work}/tran.cir.tmpl.orig"
printf '.param restart_probe=1\n' >> "${target}/tran.cir.tmpl"
: > "${FLEET}/calls"
invoke complete second 4102444800 0
diff -u <(printf '%s\n' 'ac resume' 'tran fresh' 'tran-half fresh') "${FLEET}/calls"
cp "${work}/tran.cir.tmpl.orig" "${target}/tran.cir.tmpl"
: > "${FLEET}/calls"
invoke complete third 4102444800 0
diff -u <(printf '%s\n' 'ac resume' 'tran resume' 'tran-half resume') "${FLEET}/calls"
echo 'ok   a changed deck runs after a completed grid, and the original replays'

# A first collection that fails after a restart still publishes what is already on disk.
runner_fixture interrupted
invoke partial first 0
: > "${FLEET}/calls"
invoke down second 0
diff -u <(printf '%s\n' 'ac resume' 'tran resume') "${FLEET}/calls"
cmp "${FLEET}/pulse.json" "${target}"/envelopes/second-*.extracted.tran.json
all_measured "${target}"/records/second-*.extracted.json
echo 'ok   a failed first collection after restart keeps the 15 measured pulse corners'
