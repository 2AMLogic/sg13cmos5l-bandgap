#!/usr/bin/env bash
# Offline consistency test for the finite-step trim study sim/closed-loop-vref-mc-temp-trim
# (issue #340). Needs only bash and python3. Run: bash sim/tests/test-mc-temp-trim.sh
# Guarded: the request is #332's plus waveform capture only; the committed analysis is
# recomputed from the committed curves and envelopes; the README carries every table row;
# and the rounding, end codes, saturation and window test are checked on hand-worked values.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

python3 -I - "${root}" "${root}/sim/tests" <<'PY'
import glob, hashlib, importlib.util, json, math, os, subprocess, sys
root = sys.argv[1]
sys.path.insert(0, sys.argv[2])
sys.dont_write_bytecode = True
from bench_checks import CheckRunner, check_deck_path_agreement, check_request_portability

BD = "sim/closed-loop-vref-mc-temp-trim"
checks = CheckRunner(root)
check, load = checks.check, checks.load

meta = load("%s/bench.json" % BD)
check_deck_path_agreement(checks, "closed-loop-vref-mc-temp-trim", meta)
req = load("%s/request-mc-line.json" % BD)
base = load("sim/closed-loop-vref-mc-temp/request-mc-line.json")
check_request_portability(checks, "line", req)
for key in ("corners", "monte_carlo", "analysis", "measurements", "models", "batch"):
    check("request %s is #332's" % key, req[key] == base[key])
added = {k: req["options"].pop(k, None) for k in ("keep_artifacts", "waveforms", "waveform_vectors")}
base["options"].pop("keep_artifacts")
check("request options differ only by waveform capture",
      req["options"] == base["options"]
      and added == {"keep_artifacts": True, "waveforms": True, "waveform_vectors": ["v(vref)"]})
check("trim target is #332's",
      meta["trim_target_v"] == load("sim/closed-loop-vref-mc-temp/bench.json")["trim_target_v"])

spec = importlib.util.spec_from_file_location("trim", os.path.join(root, BD, "analyze.py"))
trim = importlib.util.module_from_spec(spec)
spec.loader.exec_module(trim)


def near(got, want):
    return math.isclose(got[0], want[0], abs_tol=1e-12) and got[1:] == want[1:]


S, R = 0.008, 0.175
for label, args, want in (
        ("rounds to the nearest code", (0.0119, S, R), (0.008, 1, False)),
        ("rounds a tie away from zero", (0.012, S, R), (0.016, 2, False)),
        ("... on both sides", (-0.012, S, R), (-0.016, -2, False)),
        ("ends at code 22 for 175 mV at 8 mV", (0.176, S, R), (0.176, 22, False)),
        ("saturates beyond it", (0.181, S, R), (0.176, 22, True)),
        ("... on both sides", (-0.300, S, R), (-0.176, -22, True)),
        ("continuous is exact inside the range", (0.0119, None, R), (0.0119, None, False)),
        ("continuous clips at the range itself", (-0.2, None, R), (-0.175, None, True)),
        ("unbounded never clips", (0.499, S, None), (0.496, 62, False))):
    got = trim.correction(*args)
    check("correction %s" % label, near(got, want), str(got))
check("an exact multiple gains no extra end code",
      (trim.kmax(0.016, 0.112), trim.kmax(S, 0.175), trim.kmax(0.012, 0.125)) == (7, 22, 11))

# A flat die 10 mV low: the applied term is c * T / T0, smallest at -40 C.
die = {"sample": 7, "vref_v": [1.19 - 0.010] * 166}
out = trim.evaluate([die], 1.19, (1.187, 1.193), 0.008, 0.175)
check("the PTAT factor is taken in kelvin and extrema carry die and temperature",
      math.isclose(out["lowest"]["v"], 1.18 + 0.008 * 233.15 / 300.15)
      and math.isclose(out["highest"]["v"], 1.18 + 0.008 * 398.15 / 300.15)
      and (out["lowest"]["temp_c"], out["highest"]["temp_c"], out["worst"]["sample"]) == (-40, 125, 7)
      and (out["below_window"], out["above_window"], out["kept"], out["clipped"]) == (1, 0, 0, 0),
      str(out))

reports = sorted(glob.glob(os.path.join(root, BD, "analysis", "*.trim.json")))
check("an analysis is committed", bool(reports))
for path in reports:
    with open(path) as f:
        doc = json.load(f)
    name = os.path.basename(path)
    for key, inp in doc["inputs"].items():
        with open(os.path.join(root, inp["path"]), "rb") as f:
            check("%s input %s is the committed file" % (name, key),
                  hashlib.sha256(f.read()).hexdigest() == inp["sha256"], inp["path"])
    proc = subprocess.run([sys.executable, "-I", os.path.join(root, BD, "analyze.py")]
                          + [doc["inputs"][k]["path"] for k in ("curves", "envelope", "prior")],
                          capture_output=True, text=True, cwd=root)

    def differs(a, b):
        if isinstance(a, dict) and isinstance(b, dict) and a.keys() == b.keys():
            return any(differs(a[k], b[k]) for k in a)
        if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
            return any(map(differs, a, b))
        if isinstance(a, float) and isinstance(b, float):
            return not math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-12)
        return a != b

    check("%s is reproduced from the curves" % name,
          proc.returncode == 0 and not differs(json.loads(proc.stdout), doc), proc.stderr[-300:])
    check("%s uses 300 dice at each of three supplies" % name,
          sorted(doc["accounting"]) == ["2.97", "3.30", "3.63"]
          and all(a["usable"] == 300 and not a["excluded"] for a in doc["accounting"].values()))
    old = doc["against_332"]
    check("%s shares #332's die seeds on all 900 units" % name,
          old["units_compared"] == 900 and old["seed_mismatches"] == 0, str(old))
    with open(os.path.join(root, BD, "README.md")) as f:
        readme = set(f.read().splitlines())
    missing = [r for t in trim.tables(doc).values() for r in t if r not in readme]
    check("README.md carries every table row of %s" % name, not missing, str(missing[:3]))

sys.exit(checks.finish("all finite-step trim consistency checks passed"))
PY
