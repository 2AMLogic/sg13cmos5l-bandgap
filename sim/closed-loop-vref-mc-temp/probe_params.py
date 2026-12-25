#!/usr/bin/env python3
"""Show that one statistical draw keeps its device parameters across temperature (issue #318).

    source sim/env.sh && CM5_MC_BENCH=closed-loop-vref-mc-temp CM5_MC_DRY_RUN=1 sim/mc-run.sh line
    python3 -I sim/closed-loop-vref-mc-temp/probe_params.py > <record>.json

For each of two seeds, ONE local ngspice process (a single-unit probe, run one after the
other) parses the rendered deck with the statistical sections, dumps every device model
card (`showmod all`) at 27 C, runs the campaign's `dc temp -40 125 1` sweep and dumps the
cards again, then does the same at operating points at -40 C and 125 C. The cards must be
identical within a seed and must differ between the seeds. SIMULATED. Needs ngspice, the
pinned PDK (sim/env.sh) and the deck the dry run above renders.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.dirname(HERE)
SEEDS = (12345, 67890)
STAGES = ("27C_before_sweep", "after_dc_sweep", "op_m40C", "op_125C")


def parse(block):
    """{"<model instance>:<param>": text} out of one `showmod all` dump."""
    out, names = {}, []
    for line in block.splitlines():
        tok = line.split()
        if not tok:
            continue
        if "models" in tok and "(" in line:
            names = []
        elif tok[0] == "model":
            names = tok[1:]
        elif names and len(tok) == len(names) + 1:
            for n, value in zip(names, tok[1:]):
                # showmod truncates long names, so a column index keeps them apart.
                key = "%s#%d:%s" % (n, names.index(n), tok[0])
                while key in out:
                    key += "'"
                out[key] = value
    return out


def run(seed, deck, models, work):
    lines = ["* parameter-hold probe",
             ".lib %s/cornerPNP.lib stat" % models,
             ".lib %s/cornerMOShv.lib mos_tt_stat" % models,
             ".lib %s/cornerRES.lib res_stat" % models,
             ".include %s" % deck,
             ".options seed=%d" % seed,
             ".control"]
    osdi = os.environ["CM5_OSDI_DIR"]
    lines += ["pre_osdi %s/%s.osdi" % (osdi, n) for n in ("psp103", "r3_cmc")]
    steps = (("set temp=27", "op"), ("dc temp -40 125 1",), ("set temp=-40", "op"),
             ("set temp=125", "op"))
    for stage, cmds in zip(STAGES, steps):
        lines += list(cmds) + ["echo @@BEGIN %s" % stage, "showmod all", "echo @@END"]
    lines += [".endc", ".end"]
    path = os.path.join(work, "probe-%d.cir" % seed)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    log = subprocess.run(["ngspice", "-b", path], capture_output=True, text=True,
                         check=True, cwd=work).stdout
    dumps = {}
    for stage in STAGES:
        m = re.search(r"@@BEGIN %s\n(.*?)@@END" % stage, log, re.S)
        if not m:
            sys.exit("no %s dump for seed %d" % (stage, seed))
        dumps[stage] = parse(m.group(1))
    return dumps


def main():
    deck = os.path.join(SIM, "build", "closed-loop-vref-mc-temp", "deck.cir")
    models = os.environ["CM5_NGSPICE_MODELS"]
    with tempfile.TemporaryDirectory() as work:
        dumps = {s: run(s, deck, models, work) for s in SEEDS}
    seeds = []
    for seed, d in dumps.items():
        ref = d[STAGES[0]]
        changed = {st: sorted(k for k in set(ref) | set(d[st]) if ref.get(k) != d[st].get(k))
                   for st in STAGES[1:]}
        seeds.append({"seed": seed, "params_dumped": len(ref),
                      "params_changed_vs_27C": changed})
    a, b = (dumps[s][STAGES[0]] for s in SEEDS)
    diff = sorted(k for k in a if a[k] != b.get(k))
    record = {
        "label": "SIMULATED", "pdk_revision": os.environ["CM5_PDK_REVISION"],
        "deck_sha256": hashlib.sha256(open(deck, "rb").read()).hexdigest(),
        "stages": list(STAGES), "seeds": seeds,
        "params_differing_between_seeds": len(diff),
        "examples_differing_between_seeds": {
            k: [a[k], b[k]] for k in
            [x for x in diff if "xr1:" in x or "xr2:" in x or "xq1:" in x][:40]},
        "held": all(not v for s in seeds for v in s["params_changed_vs_27C"].values())
                and bool(diff) and all(s["params_dumped"] for s in seeds),
    }
    json.dump(record, sys.stdout, indent=2)
    print()
    sys.exit(0 if record["held"] else 1)


if __name__ == "__main__":
    main()
