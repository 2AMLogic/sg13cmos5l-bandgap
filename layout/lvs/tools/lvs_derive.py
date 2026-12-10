#!/usr/bin/env python3
"""The top-cell LVS reference layout/lvs/run-lvs.sh stages at run time (issue #290, decision
record 0028). Stdlib only. Nothing here touches design/: it reads the committed item-1 netlist
and writes a derived copy under sim/build/ (gitignored).

    mkdir -p sim/build/lvs
    python3 -I layout/lvs/tools/lvs_derive.py reference \
        --source design/sg13cmos5l/netlist/bandgap_top.spice \
        --out sim/build/lvs/bandgap_top.reference.spice

WHY. In the item-1 netlist the three poly resistors' body terminals sit on `sub!`, xschem's
global-net marker. That is not a SPICE `.global`, so each leaf subcircuit has a local net there
(decision record 0014, for simulation). The layout ties the resistor bulks to the substrate,
which the `pSD` collector rings bring out as `vss`. Against the bare netlist the reference and
the layout are therefore two circuits on one net: reference `SUB!`, layout `VSS`. The LVS
reference states the tie the layout draws: in the derived copy the body terminal of R1, R2 and
RPU is on the `vss` port of its own subcircuit (`bandgap_core`, `bandgap_startup`), which the
top already passes its `vss` to, so the three bodies reach the top-level `vss` net.

The derived copy differs from the item-1 netlist in exactly three tokens, the body terminal of
the three cards, and in nothing else: no `.global`, no tie device, no reworded card, no line
added or dropped. Every other connection and parameter is the item-1 netlist's.

The item-1 netlist is not edited: `design/` is held byte for byte to the pinned source
(decision records 0006, 0027). A tie stated in the schematic itself is `sg13g2-bandgap`'s to
make, by migration under its own record.

What cannot state it instead, measured on the committed stream with the klayout-tools #9437
fix (commit c506347f762c): the runset's `implicit_nets` switch (`connect_implicit`) joins
same-named LAYOUT nets and leaves the reference alone -- with `SUB!`, `sub!` or `VSS` the
report equals the untied one -- and `klt lvs` refuses `request.hints` on the
`klayout-runset` engine and offers `reference.source_cards` as `"open"` only. The reference
the runset reads has to carry the tie itself.

The netlist is refused, and nothing written, unless it is the shape the tie is defined on:
each card found once in its subcircuit with its body on `sub!`, `vss` a port of that
subcircuit, the top passing its own `vss` to it, and no other card naming `sub!`. A migrated
netlist that moves any of those is a new decision, not a derivation.

Exit 0 = written (a JSON summary on stdout); 2 = usage; 3 = the netlist is not the expected
shape (named reason on stderr); 4 = the source cannot be read or the copy not written.
"""
import argparse
import hashlib
import json
import re
import sys

#: (subcircuit, instance, model, body-terminal net in the item-1 netlist, port it is tied to).
TIES = (
    ("bandgap_core", "XR2", "rppd", "sub!", "vss"),
    ("bandgap_core", "XR1", "rppd", "sub!", "vss"),
    ("bandgap_startup", "XRPU", "rhigh", "sub!", "vss"),
)
BODY = 2  # a 3-terminal resistor card is `name node node body model ...`: the body is node 2
TOP_HEAD_RE = re.compile(r"^\*+\.subckt\s+(\S+)\s*(.*?)\s*$", re.IGNORECASE)  # xschem's `**.subckt`
TOP_FOOT_RE = re.compile(r"^\*+\.ends\b", re.IGNORECASE)
SUBCKT_RE = re.compile(r"^\.subckt\s+(\S+)\s*(.*?)\s*$", re.IGNORECASE)
ENDS_RE = re.compile(r"^\.ends\b", re.IGNORECASE)
KV_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*\s*=")
# The converter treats a semicolon or a standalone dollar sign as an inline comment.
INLINE_COMMENT_RE = re.compile(r";|(?<!\S)\$(?!\S)")


def _fail(reason, detail):
    print("lvs_derive: %s: %s" % (reason, detail), file=sys.stderr)
    sys.exit(3)


def _tokens(card):
    """(text, start, end) per whitespace-delimited token of a card; a `{...}` expression is one."""
    out, start, depth = [], None, 0
    for i, ch in enumerate(card):
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth = max(0, depth - 1)
        if ch.isspace() and depth == 0:
            if start is not None:
                out.append((card[start:i], start, i))
                start = None
        elif start is None:
            start = i
    if start is not None:
        out.append((card[start:], start, len(card)))
    return out


def _split(card):
    """(positional tokens, `k=v` parameter tokens): a call's nodes end at its model name."""
    toks = _tokens(card)
    first_kv = next((i for i, t in enumerate(toks) if KV_RE.match(t[0])), len(toks))
    return toks[:first_kv], toks[first_kv:]


def _words(tokens):
    """A token list's texts as written."""
    return [t[0] for t in tokens]


def _fold(tokens):
    """A token list's texts lower-cased: SPICE names are case-insensitive, as the runset's reader takes them."""
    return [t[0].lower() for t in tokens]


def _ports(header_tail):
    return [p for p in header_tail.split() if not KV_RE.match(p)]


def _parse(lines):
    """The netlist as the tie needs it: `circuits` keyed by lower-cased name, `top` (the
    commented-out wrapper xschem leaves, its name, ports and card lines) and `cards`, every
    active card in file order as (line index, uncommented text)."""
    circuits, stack, cards = {}, [], []
    top = {"name": None, "ports": None, "card_lines": set(), "head": None, "foot": None, "inside": False}
    for i, raw in enumerate(lines):
        # Parse the active prefix. The edit offsets still address the original line.
        card = INLINE_COMMENT_RE.split(raw, maxsplit=1)[0].strip()
        if not card:
            continue
        if card.startswith("+"):
            _fail("CONTINUATION_UNSUPPORTED", "line %d continues a card; expected single-line cards" % (i + 1))
        m = TOP_HEAD_RE.match(card)
        if m:
            if top["head"] is not None:
                _fail("TOP_BLOCK_UNEXPECTED", "line %d is a second commented-out top block" % (i + 1))
            top.update(head=i, name=m.group(1), ports=_ports(m.group(2)), inside=True)
            continue
        if TOP_FOOT_RE.match(card):
            if top["foot"] is not None:
                _fail("TOP_BLOCK_UNEXPECTED", "line %d is a second commented-out top end" % (i + 1))
            top.update(foot=i, inside=False)
            continue
        if card.startswith("*"):
            continue
        m = SUBCKT_RE.match(card)
        if m:
            name = m.group(1)
            if name.lower() in circuits:
                _fail("SUBCKT_REDEFINED", name)
            if stack:
                _fail("SUBCKT_NESTED", "%s opens inside %s" % (name, circuits[stack[-1]]["name"]))
            circuits[name.lower()] = {"name": name, "ports": _ports(m.group(2)), "cards": []}
            stack.append(name.lower())
            continue
        if ENDS_RE.match(card):
            if not stack:
                _fail("SUBCKT_UNBALANCED", "line %d ends a subcircuit that never opened" % (i + 1))
            stack.pop()
            continue
        cards.append((i, card))
        if stack:
            circuits[stack[-1]]["cards"].append((i, card))
        elif top["inside"]:
            top["card_lines"].add(i)
    if stack:
        _fail("SUBCKT_UNBALANCED", ", ".join(circuits[k]["name"] for k in stack))
    if top["head"] is None or top["foot"] is None or top["foot"] < top["head"]:
        _fail("TOP_BLOCK_UNEXPECTED",
              "want exactly one commented-out top block, a `**.subckt` line closed by one `**.ends`")
    return circuits, top, cards


def _top_calls(name, pins, port, top, cards):
    """Verify the path from each instance of the tied leaf to the top's ground."""
    calls = []
    for i, card in cards:
        if not card.lower().startswith("x"):
            continue
        positional, _ = _split(card)
        words = _fold(positional)
        if name.lower() not in words[1:]:
            continue
        if words[-1] != name.lower():
            _fail("CALL_UNEXPECTED", "cannot identify the model of the call naming %s on line %d" % (name, i + 1))
        if i not in top["card_lines"]:
            _fail("CALL_OUTSIDE_TOP", "line %d calls %s outside the top block" % (i + 1, name))
        actuals = words[1:-1]
        instance = positional[0][0]
        if len(actuals) != len(pins):
            _fail("CALL_PIN_COUNT", "%s passes %d pins to %s, expected %d" % (instance, len(actuals), name, len(pins)))
        passed = actuals[pins.index(port)]
        if passed != port:
            _fail("TIE_NOT_PASSED", "%s passes %s to the %s pin of %s" % (instance, passed, port, name))
        calls.append(instance)
    if not calls:
        _fail("SUBCKT_NOT_INSTANTIATED", "the top block does not call %s" % name)
    return calls


def reference(args):
    try:
        with open(args.source, encoding="utf-8", newline="") as fh:
            text = fh.read()
    except (OSError, UnicodeDecodeError) as exc:
        print("lvs_derive: cannot read %s: %s" % (args.source, exc), file=sys.stderr)
        return 4
    # Split on "\n" alone and rejoin the same way, so every other byte of the item-1 file, a
    # trailing newline included, survives into the copy.
    lines = text.split("\n")
    circuits, top, cards = _parse(lines)
    edits, ties = {}, []
    for name, instance, model, source_net, port in TIES:
        circuit = circuits.get(name.lower())
        if circuit is None:
            _fail("SUBCKT_MISSING", "no .subckt %s" % name)
        pins = [p.lower() for p in circuit["ports"]]
        if port.lower() not in pins:
            _fail("TIE_PORT_MISSING", "%s does not declare %s as a port" % (circuit["name"], port))
        found = [(i, card) for i, card in circuit["cards"] if _fold(_split(card)[0])[:1] == [instance.lower()]]
        if not found:
            _fail("INSTANCE_MISSING", "no %s card in %s" % (instance, circuit["name"]))
        if len(found) > 1:
            _fail("INSTANCE_AMBIGUOUS", "%d %s cards in %s" % (len(found), instance, circuit["name"]))
        i, card = found[0]
        positional, _ = _split(card)
        words = _fold(positional)
        if len(words) < 2 or words[-1] != model.lower():
            _fail("MODEL_UNEXPECTED", "%s on line %d is a %s card, expected %s"
                  % (instance, i + 1, words[-1] if len(words) > 1 else "(no model)", model))
        nodes = positional[1:-1]
        if len(nodes) != BODY + 1:
            _fail("CARD_UNEXPECTED", "%s on line %d has %d nodes, expected %d"
                  % (instance, i + 1, len(nodes), BODY + 1))
        body = nodes[BODY]
        if body[0].lower() != source_net.lower():
            _fail("BODY_NOT_ON_SOURCE_NET", "%s's body terminal on line %d is on %r, expected %r"
                  % (instance, i + 1, body[0], source_net))
        # Tied to the port as the subcircuit's own header spells it, not as the table does.
        tied = circuit["ports"][pins.index(port.lower())]
        edits[i] = (body[1], body[2], tied)
        calls = _top_calls(name, pins, port, top, cards)
        if port.lower() not in (p.lower() for p in top["ports"]):
            _fail("TIE_PORT_MISSING", "the top block does not declare %s as a port" % port)
        ties.append({"circuit": circuit["name"], "instance": instance, "model": model, "line": i + 1,
                     "from": body[0], "to": tied, "through": calls})

    def after(i, card):  # the card as the copy will carry it
        start, end, tied = edits.get(i, (None, None, None))
        return card if start is None else card[:start] + tied + card[end:]

    # Every card of the file is rescanned on its post-tie text, the three edited ones included,
    # so a `sub!` that would still reach the runset is a refusal here and not an unmatched net
    # in a report.
    for source_net in sorted({t[3] for t in TIES}):
        for i, card in cards:
            for word in _words(_tokens(after(i, card))):
                if word.lower() == source_net.lower():
                    _fail("SOURCE_NET_REMAINS", "%r is still on line %d, which the tie does not cover: %s"
                          % (word, i + 1, card))
    for i, (start, end, tied) in edits.items():
        offset = len(lines[i]) - len(lines[i].lstrip())
        lines[i] = lines[i][:offset + start] + tied + lines[i][offset + end:]
    out = "\n".join(lines)
    try:
        with open(args.out, "w", encoding="utf-8", newline="") as fh:
            fh.write(out)
    except OSError as exc:
        print("lvs_derive: cannot write %s: %s" % (args.out, exc), file=sys.stderr)
        return 4
    print(json.dumps({
        "kind": "lvs-reference", "source": args.source, "out": args.out,
        "source_sha256": hashlib.sha256(text.encode("utf-8")).hexdigest(),
        "reference_sha256": hashlib.sha256(out.encode("utf-8")).hexdigest(),
        "top": top["name"], "top_pins": top["ports"], "ties": ties,
    }, indent=2, sort_keys=True))
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description="The T1-item-4 LVS reference derivation (issue #290)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("reference", help="tie the poly-resistor bodies of the item-1 top netlist to vss")
    r.add_argument("--source", required=True, help="the committed item-1 netlist, never written")
    r.add_argument("--out", required=True, help="the derived reference, under sim/build/")
    r.set_defaults(fn=reference)
    args = ap.parse_args(argv)
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
