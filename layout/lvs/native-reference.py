#!/usr/bin/env python3
"""Transliterate the item-1 netlist into the card dialect the PDK LVS runset reads natively.

    layout/lvs/native-reference.py [--netlist PATH] [-o OUT]      # stdout when -o is absent

`klt lvs --engine klayout-runset` reads a reference through the runset's own SPICE reader,
which turns only `M`, `C`, `R`, `Q`, `L` and `D` cards into devices. The xschem export keeps
every device as an `X` call, so at the klt 0.10.0 pin the cited route needs
`reference.form: "subckt-call"` to convert them, and that conversion is keyed on the
`sg13g2.lvs` file name (klayout-tools#9437): under `sg13cmos5l.lvs` a poly-resistor card
keeps a positional `0` that the reader takes as the substrate terminal, and the resistors
never pair whatever their parameters say. This script writes the same netlist in the native
dialect so the resistor cards can be compared on their own. It computes nothing: every card
is copied, and the edits are the ones a reader of the PDK symbols would make by hand.

  1. the commented-out top block xschem leaves (`**.subckt bandgap_top vdd vss vref`, and
     the `**.ends` that closes it) becomes a live `.subckt` / `.ends` pair;
  2. an `X` card whose model is one of the five device classes the design draws loses its
     leading `X` (`XR2 ... rppd ...` becomes `R2 ... rppd ...`), terminals and parameters
     untouched;
  3. an `X` card calling one of the subcircuits the file itself defines is kept as written;
  4. a `pnpMPA` card's area and perimeter, which the xschem symbol states as expressions
     the runset reader cannot parse, are spelled as the PDK's extracted netlist spells them:
     `a={ 1u * 2u }` is `a=2p` and `p={ ( 1u + 2u ) * 2 }` is `p=6u`.

Anything else is refused (exit 2) naming the line: an `X` card naming neither a device
class nor a subcircuit of this file, a `pnpMPA` area or perimeter spelled some other way,
a file without exactly one top block, or a device card already in the native dialect. A
refusal is the point: a card this script does not recognise must not reach LVS as an
unresolved call that the reader drops without a finding.
"""

import argparse
import re
import sys

TOP_HEAD = "**.subckt bandgap_top vdd vss vref"
TOP_FOOT = "**.ends"
TOP_NAME = "bandgap_top"
DEVICE_CLASSES = ("sg13_hv_pmos", "sg13_hv_nmos", "pnpMPA", "rppd", "rhigh")
# The pnpMPA symbol's area and perimeter expressions for w = 1u, l = 2u, as SPICE suffixes.
PNP_SPELLING = {
    "a={ 1u * 2u }": "a=2p",
    "p={ ( 1u + 2u ) * 2 }": "p=6u",
}
# A card's tokens, with a `name={ ... }` expression kept whole.
TOKEN = re.compile(r"\S*?\{[^}]*\}|\S+")


class Refused(Exception):
    pass


def model_of(tokens):
    """The model token of a card: the last bare token, before any `name=value`."""
    bare = []
    for tok in tokens:
        if "=" in tok:
            break
        bare.append(tok)
    return bare[-1] if bare else None


def spell_pnp(line, tokens, lineno):
    """Rewrite a pnpMPA card's `a=` / `p=` expressions in place; refuse any other spelling."""
    seen = set()
    for tok in tokens:
        if not tok.startswith(("a=", "p=")):
            continue
        if tok not in PNP_SPELLING:
            raise Refused("line %d: a pnpMPA area or perimeter is spelled %r, not one of %s"
                          % (lineno, tok, ", ".join(sorted(PNP_SPELLING))))
        if line.count(tok) != 1:
            raise Refused("line %d: %r occurs %d times" % (lineno, tok, line.count(tok)))
        seen.add(tok[0])
        line = line.replace(tok, PNP_SPELLING[tok])
    if seen != {"a", "p"}:
        raise Refused("line %d: a pnpMPA card must state both its area (a=) and its perimeter (p=)" % lineno)
    return line


def transliterate(text):
    lines = text.split("\n")
    heads = [i for i, l in enumerate(lines) if l.strip() == TOP_HEAD]
    foots = [i for i, l in enumerate(lines) if l.strip() == TOP_FOOT]
    if len(heads) != 1 or len(foots) != 1 or foots[0] < heads[0]:
        raise Refused("want exactly one %r followed by one %r; found %d and %d"
                      % (TOP_HEAD, TOP_FOOT, len(heads), len(foots)))
    subcircuits = {l.split()[1] for l in lines if l.startswith(".subckt ")}
    out = []
    for i, line in enumerate(lines):
        if i == heads[0]:
            out.append(".subckt" + line.strip()[len("**.subckt"):])
            continue
        if i == foots[0]:
            out.append(".ends %s" % TOP_NAME)
            continue
        tokens = TOKEN.findall(line)
        if line[:1] == "X":
            model = model_of(tokens[1:])
            if model in DEVICE_CLASSES:
                line = line[1:]
                if model == "pnpMPA":
                    line = spell_pnp(line, tokens[1:], i + 1)
            elif model not in subcircuits:
                raise Refused("line %d: X card names neither a device class nor a subcircuit of this file: %s"
                              % (i + 1, line))
        elif line[:1] in ("M", "Q", "R") and model_of(tokens[1:]) in DEVICE_CLASSES:
            raise Refused("line %d: device card is already in the native dialect: %s" % (i + 1, line))
        out.append(line)
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser(description="Write the item-1 netlist in the LVS runset's native card dialect.")
    ap.add_argument("--netlist", default="design/sg13cmos5l/netlist/bandgap_top.spice")
    ap.add_argument("-o", "--output")
    args = ap.parse_args()
    try:
        with open(args.netlist, encoding="utf-8") as fh:
            result = transliterate(fh.read())
    except Refused as exc:
        print("native-reference.py: %s is not a netlist this script transliterates: %s" % (args.netlist, exc),
              file=sys.stderr)
        sys.exit(2)
    except OSError as exc:
        print("native-reference.py: cannot read %s: %s" % (args.netlist, exc), file=sys.stderr)
        sys.exit(2)
    if args.output:
        with open(args.output, "w", encoding="utf-8") as fh:
            fh.write(result)
    else:
        sys.stdout.write(result)


if __name__ == "__main__":
    main()
