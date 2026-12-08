#!/usr/bin/env python3
"""The three T1-item-7 derivations sim/pex-run.sh and sim/pex-delta-run.sh make at run time
(issue #32, decision record 0025). Stdlib only; not an operator entry point. Nothing here
touches design/ or a bench's committed files: every subcommand reads a file sim/runner-lib.sh
or a bench already staged under sim/build/ and writes a derived copy beside it.

    python3 -I sim/tools/pex_derive.py stage-dut --staged <cm5_stage_dut output> --out <file> \
        --pins <klt header order> [--global NET ...]
    python3 -I sim/tools/pex_derive.py deck --in <rendered deck> --out <file> --dut-line "<line>"
    python3 -I sim/tools/pex_derive.py request --src <bench request> --out <file> \
        --netlist <deck> --pins <klt header order>

WHY. `klt pex` in testbench mode reuses the bench deck's positional `Xdut ...` line on both
legs, so the schematic DUT and the extracted netlist must declare the same `.SUBCKT` pins in
the same order. The extracted header is the runset engine's: the three declared block pins
plus the four internal nets the benches probe, in klt's own alphabetical order, spelled the
way `--rename-declared-pins` leaves them. The schematic side gets the same interface here:

  stage-dut  re-headers the staged DUT's root wrapper with that pin list, promotes each probe
             pin that is internal to a leaf subcircuit to a pin of that leaf (appended to its
             header and to its one root call -- a name binding, not a circuit change), and
             declares the given nets `.global`, so `klt pex --flatten-schematic` keeps them
             global when it inlines the leaves. Electrically the result is the item-5 bench's
             own circuit; the PEX delta's schematic leg reproduces the item-5 envelope values.
  deck       swaps the rendered deck's `Xdut vdd vref vss ...` line for the pex instantiation.
  request    points a bench's committed `klt sim` request at that deck and rewrites its
             `v(xdut.<pin>)` / `v(xdut.<leaf>.<pin>)` probes to the deck-level pin names, so
             one expression addresses the same net on both legs.

Exit 0 = written (a JSON summary on stdout); 2 = usage; 3 = the input is not the expected
shape (named reason on stderr, nothing written).
"""
import argparse
import json
import re
import sys

DUT_INCLUDE_RE = re.compile(r"^\s*\.(?:include|inc)\s+", re.IGNORECASE)
SUBCKT_RE = re.compile(r"^\.subckt\s+(\S+)(.*)$", re.IGNORECASE)
ENDS_RE = re.compile(r"^\.ends\b", re.IGNORECASE)
KV_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*\s*=")
#: `v(xdut.pin)` or `v(xdut.<leaf instance>.<pin>)` in a measurement expression or .meas card.
PROBE_RE = re.compile(r"\bv\(\s*xdut\.(?:[A-Za-z_][\w$]*\.)?([A-Za-z_][\w$]*)\s*\)")


def _fail(reason, detail):
    print("pex_derive: %s: %s" % (reason, detail), file=sys.stderr)
    sys.exit(3)


def _split(card):
    """A card's tokens with `{...}` expressions kept whole."""
    toks, buf, depth = [], "", 0
    for ch in card:
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth = max(0, depth - 1)
        if ch.isspace() and depth == 0:
            if buf:
                toks.append(buf)
                buf = ""
            continue
        buf += ch
    if buf:
        toks.append(buf)
    return toks


def _nodes(card):
    """The positional node tokens of an X call or a device card (name, then nodes, then model)."""
    toks = [t for t in _split(card)[1:] if not KV_RE.match(t)]
    return toks[:-1]


def _cards(lines):
    """(index, card) for every non-blank, non-comment, non-continuation line."""
    out = []
    for i, raw in enumerate(lines):
        card = raw.split(";", 1)[0].strip()
        if card and not card.startswith(("*", "+")):
            out.append((i, card))
    return out


def stage_dut(args):
    lines = open(args.staged).read().splitlines()
    pins = args.pins
    if len(set(pins)) != len(pins):
        _fail("PINS_NOT_UNIQUE", " ".join(pins))
    cards = _cards(lines)
    top = args.top.lower()
    defs, stack = {}, []
    for i, s in cards:
        m = SUBCKT_RE.match(s)
        if m:
            name = m.group(1)
            key = name.lower()
            if key in defs:
                _fail("SUBCKT_REDEFINED", name)
            defs[key] = {"name": name, "header_i": i, "header": s,
                         "pins": [p for p in m.group(2).split() if not KV_RE.match(p)],
                         "body": [], "end_i": None}
            stack.append(key)
            continue
        if ENDS_RE.match(s):
            if stack:
                defs[stack.pop()]["end_i"] = i
            continue
        if stack:
            defs[stack[-1]]["body"].append(s)
    if stack:
        _fail("SUBCKT_UNBALANCED", ", ".join(defs[k]["name"] for k in stack))
    if top not in defs:
        _fail("ROOT_WRAPPER_UNEXPECTED", "no .subckt %s in the staged DUT" % args.top)
    root = defs[top]
    current = root["pins"]
    leaves = {k: v for k, v in defs.items() if k != top}
    root_x = [(s, _split(s)) for s in root["body"] if s[0].upper() == "X"]

    edits = {}
    promoted, exposed = [], []
    for pin in pins:
        if pin in current:
            continue
        if any(pin in _nodes(s) for s, _ in root_x):
            exposed.append({"pin": pin, "how": "root-level net declared as a root pin"})
            continue
        owners = [d for d in leaves.values() if pin not in d["pins"]
                  and any(pin in _nodes(c) for c in d["body"] if not c.startswith("."))]
        if not owners:
            _fail("PROBE_UNRESOLVED", "%s is neither a root-level net nor internal to a leaf" % pin)
        if len(owners) > 1:
            _fail("PROBE_AMBIGUOUS", "%s is internal to %s" % ", ".join(d["name"] for d in owners))
        leaf = owners[0]
        calls = [(s, toks) for s, toks in root_x if toks[-1].lower() == leaf["name"].lower()]
        if len(calls) != 1:
            _fail("PROBE_AMBIGUOUS", "%s is in %s, which the root calls %d times" % (
                pin, leaf["name"], len(calls)))
        call_s, toks = calls[0]
        call_line_i = [i for i, s in cards if s == call_s and i > root["header_i"]]
        if len(call_line_i) != 1:
            _fail("PROBE_AMBIGUOUS",
                  "the root call %r appears %d times" % (call_s, len(call_line_i)))
        edits[leaf["header_i"]] = leaf["header"] + " " + pin
        edits[call_line_i[0]] = " ".join(toks[:-1] + [pin, toks[-1]])
        promoted.append({"pin": pin, "leaf": leaf["name"]})
    edits[root["header_i"]] = ".subckt %s %s" % (args.top, " ".join(pins))
    out = []
    for i, raw in enumerate(lines):
        out.append(edits.get(i, raw))
        if i == root["header_i"]:
            out.extend(".global %s" % g for g in args.global_nets)
    with open(args.out, "w") as f:
        f.write("\n".join(out) + "\n")
    return {"kind": "pex-staged-dut", "top": args.top, "root_pins": pins,
            "source_root_pins": current, "promoted": promoted, "exposed": exposed,
            "globals": list(args.global_nets)}


def deck(args):
    lines = open(args.infile).read().splitlines()
    hits = [i for i, raw in enumerate(lines) if raw.strip() == args.old_dut_line]
    if len(hits) != 1:
        _fail("XDUT_LINE_UNEXPECTED",
              "want exactly one %r, found %d" % (args.old_dut_line, len(hits)))
    includes = [i for i, raw in enumerate(lines) if DUT_INCLUDE_RE.match(raw)]
    if len(includes) != 1:
        _fail("DUT_INCLUDE_UNEXPECTED", "want exactly one .include, found %d" % len(includes))
    lines[hits[0]] = args.dut_line
    with open(args.out, "w") as f:
        f.write("\n".join(lines) + "\n")
    return {"kind": "pex-deck", "old_dut_line": args.old_dut_line, "dut_line": args.dut_line}


def request(args):
    r = json.load(open(args.src))
    r["netlist"] = args.netlist
    pins = set(args.pins)
    node_map = {}

    def rewrite(s):
        def sub(m):
            name = m.group(1)
            if name not in pins:
                _fail("PROBE_NOT_A_PIN", "v(xdut.%s) names a net outside the pex pin set" % name)
            node_map[name] = "v(%s)" % name
            return "v(%s)" % name
        return PROBE_RE.sub(sub, s)

    def walk(m):
        for key in ("expr", "spice"):
            if isinstance(m.get(key), str):
                m[key] = rewrite(m[key])

    for m in r.get("measurements", []):
        walk(m)
    for step in r.get("analysis_steps", []) or []:
        for m in step.get("measurements", []):
            walk(m)
    leftover = [m.get("name") for m in r.get("measurements", [])
                if any("xdut." in str(m.get(k)) for k in ("expr", "spice"))]
    if leftover:
        _fail("PROBE_UNREWRITTEN", "measurements still name xdut.*: %s"
              % ", ".join(map(str, leftover)))
    with open(args.out, "w") as f:
        json.dump(r, f, indent=2)
        f.write("\n")
    return {"kind": "pex-request", "source_request": args.src, "netlist": args.netlist,
            "node_map": node_map, "measurement_count": len(r.get("measurements", []))}


def main(argv=None):
    ap = argparse.ArgumentParser(description="T1-item-7 PEX derivations (issue #32)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("stage-dut", help="derive the PEX schematic DUT from the staged DUT")
    s.add_argument("--staged", required=True)
    s.add_argument("--out", required=True)
    s.add_argument("--top", default="sg13cmos5l_bandgap_top")
    s.add_argument("--pins", nargs="+", required=True,
                   help="the extracted .SUBCKT header's pin order, verbatim")
    s.add_argument("--global", dest="global_nets", nargs="*", default=[])
    s.set_defaults(fn=stage_dut)

    d = sub.add_parser("deck", help="swap the rendered deck's DUT instantiation line")
    d.add_argument("--in", dest="infile", required=True)
    d.add_argument("--out", required=True)
    d.add_argument("--old-dut-line", default="Xdut vdd vref vss sg13cmos5l_bandgap_top")
    d.add_argument("--dut-line", required=True)
    d.set_defaults(fn=deck)

    q = sub.add_parser("request", help="derive a bench request for klt pex")
    q.add_argument("--src", required=True)
    q.add_argument("--out", required=True)
    q.add_argument("--netlist", required=True)
    q.add_argument("--pins", nargs="+", required=True)
    q.set_defaults(fn=request)

    args = ap.parse_args(argv)
    print(json.dumps(args.fn(args), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
