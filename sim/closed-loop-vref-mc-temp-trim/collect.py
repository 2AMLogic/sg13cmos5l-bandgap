#!/usr/bin/env python3
"""Gather every unit's v(vref) curve from a `klt sim` run into one committed file (#340).

    python3 -I sim/closed-loop-vref-mc-temp-trim/collect.py ENVELOPE OUT.curves.json.gz

ENVELOPE is the committed envelope; its `artifacts.waveform` paths must still exist, so run
this on the host that ran sim/mc-run.sh, before the scratch directory is removed. A unit
with no waveform is left out, and analyze.py reports it as excluded. A waveform whose sweep
is not -40..125 C in 1 C steps is an error. Values are copied unrounded.
"""
import gzip
import json
import sys


def curve(path):
    with open(path) as f:
        w = json.load(f)
    names = [v["name"] for v in w["variables"]]
    i = names.index("v(vref)")
    temps = [p[0] for p in w["points"]]
    if len(temps) != 166 or any(abs(t - (-40 + n)) > 1e-6 for n, t in enumerate(temps)):
        sys.exit("%s: sweep is not -40..125 in 1 C steps" % path)
    return [p[i] for p in w["points"]]


def main():
    envelope_p, out_p = sys.argv[1:]
    with open(envelope_p) as f:
        envelope = json.load(f)
    units = []
    for c in envelope["corners"]:
        path = (c.get("artifacts") or {}).get("waveform")
        if path:
            units.append({"supply": c["supply_v"]["Vvdd"], "sample": c["monte_carlo"]["sample_index"],
                          "seed": c["monte_carlo"]["seed"], "vref_v": curve(path)})
    if not units:
        sys.exit("no unit in %s has a waveform" % envelope_p)
    units.sort(key=lambda u: (u["supply"], u["sample"]))
    doc = {"label": "SIMULATED", "temperature_c": list(range(-40, 126)), "units": units}
    # mtime=0 and no file name in the header: the same curves give the same bytes.
    with open(out_p, "xb") as raw, gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0) as z:
        z.write(json.dumps(doc, separators=(",", ":")).encode())
    print("%d curves -> %s" % (len(units), out_p))


if __name__ == "__main__":
    main()
