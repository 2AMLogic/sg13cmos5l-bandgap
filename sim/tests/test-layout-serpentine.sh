#!/usr/bin/env bash
# Layout test for the PDK-convention serpentine (issue #286, decision record 0026):
# the folded poly resistors R1 / R2 / RPU must draw so that the (w, l, b, ps) the
# PDK's LVS runset measures off them reproduce each resistor's nominal l (647.0 /
# 85.1 / 1411.3 um, the straight-bar l the schematic carried until decision record 0027)
# under the PDK compact model, leff = (b+1)*l + (2/kappa*w + ps)*b, kappa = 1.85. Needs
# bash, Python and KLayout (0.30.14 in CI, the same pin as item 2). No PDK or klt.
#
#   bash sim/tests/test-layout-serpentine.sh
#
# Three layers, so a regression is caught wherever it shows:
#
#   1. The plan and the geometry (layout/serpentine.py, pure Python): for each
#      resistor's own (w, l, legs), the model's leff on the parameters the runset
#      will report is within +-0.1 % of the nominal; the geometry is the PCell's own
#      construction (aligned stripes, w-thick links beyond the stripe span, one bend
#      per link); the pitch is the pinned one. The regenerated leaf and top GDS
#      files are checked for every PolyRes vertex on the 5 nm grid (issue #343,
#      record 0030), with the old 1 nm plan and 1 nm placement shifts as
#      known-bad controls. The runset's two
#      geometry-reading steps are re-derived from the box list by serpentine.py's
#      own replica of calc_res_params, validated against the pinned runset in 0026.
#   2. Known-bad control: #173's construction -- full-height legs that already
#      contain the corner squares -- fails the same check by the measured +5.0 % /
#      +12.7 % / +2.4 %, so a plan that drifted back to it cannot pass quietly.
#   3. The committed extraction of record (sim/pex-run.sh): the rppd/rhigh cards of
#      the newest extract-only record's netlist equal the schematic cards on w, l, b
#      and ps -- the cards carry the serpentine parameters since decision record 0027,
#      the equality the PDK LVS runset compares -- and each card's model length is the
#      nominal within the same bound; and the superseded #173-fold extraction, which
#      stays committed append-only, differs from the schematic cards and misses the
#      nominal by the same margins. This binds
#      the real artifact -- a generator edit that regressed the convention would
#      move the extracted cards and fail here even if layers 1 and 2 were edited to
#      match.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fails=0

python=(python3)
if ! python3 -I -c 'import klayout.db' 2>/dev/null; then
  python=(uv run --no-project --with klayout==0.30.14 python3)
fi

if ! "${python[@]}" -I - "${root}" <<'PY'
import glob
import io
import json
import os
import re
import runpy
import shutil
import sys
import tempfile
from collections import defaultdict
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

import klayout.db as kdb

root = sys.argv[1]
sys.path.insert(0, os.path.join(root, "layout"))
import common_sg13cmos5l
from serpentine import (NM_PER_UM, RES_SERP_KAPPA, model_leff_um, serpentine_core_geometry,
                        serpentine_plan, runset_res_params)

TOL = 1e-3          # #286's +-0.1 %
GAP_MIN = 0.4       # common_sg13cmos5l.RES_FOLD_GAP_UM
fails = []


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + detail))
    if not ok:
        fails.append(name)


def leff_rel(params):
    leff = model_leff_um(params["w"], params["l"], params["b"], params["ps"])
    return leff / params["nominal"] - 1.0


# w, l, legs as layout/sg13cmos5l-bandgap_{core,startup}/generate.py draw them, and the
# pitch of the 5 nm gap rule (sg13g2-bandgap d829662; decision record 0030).
RESISTORS = [
    ("R1", 2.0, 647.0, 16, 2.44),
    ("R2", 2.0, 85.1, 6, 2.4),
    ("RPU", 1.0, 1411.3, 32, 1.54),
]
X0, Y0 = 180.0, 15.0

for name, w, l, legs, pitch_173 in RESISTORS:
    plan = serpentine_plan(w, l, legs, GAP_MIN)
    geom = serpentine_core_geometry(X0, Y0, w, legs, plan)
    rep = dict(runset_res_params(geom, w, legs, plan), nominal=l)
    tag = "%s (w=%s l=%s legs=%d)" % (name, w, l, legs)

    check("%s: plan leff within +-0.1 %% of nominal (%+.5f %%)" % (tag, 100 * plan["leff_rel_err"]),
          abs(plan["leff_rel_err"]) <= TOL, "leff %r vs nominal %r" % (plan["leff_um"], l))
    check("%s: runset-replica params are the PCell convention's "
          "(l = leg + w, b = legs-1, ps = gap)" % tag,
          abs(rep["l"] - (plan["leg_len_um"] + w)) < 1e-9 and rep["b"] == legs - 1
          and abs(rep["ps"] - plan["gap_um"]) < 1e-9 and rep["w"] == w,
          "replica %r vs plan leg %r gap %r" % (rep, plan["leg_len_um"], plan["gap_um"]))
    check("%s: model leff on the replica's params within +-0.1 %% (%+.5f %%)"
          % (tag, 100 * leff_rel(rep)), abs(leff_rel(rep)) <= TOL, "%r" % rep)

    stripes = geom["core"][:legs]
    links = geom["core"][legs:]
    top = Y0 + plan["leg_len_um"]
    aligned = all(abs(s[1] - Y0) < 1e-9 and abs(s[3] - top) < 1e-9 for s in stripes)
    check("%s: %d aligned stripes, each leg_len long" % (tag, legs),
          aligned and all(abs(s[3] - s[1] - plan["leg_len_um"]) < 1e-9 for s in stripes))
    links_ok = len(links) == legs - 1 and all(
        abs(lk[3] - lk[1] - w) < 1e-9                                   # w thick
        and (abs(lk[1] - top) < 1e-9 if i % 2 == 0 else abs(lk[3] - Y0) < 1e-9)  # beyond the span
        and abs(lk[0] - stripes[i][0]) < 1e-9
        and abs(lk[2] - stripes[i + 1][2]) < 1e-9  # [x_i, x_{i+1}+w]
        for i, lk in enumerate(links))
    check("%s: %d w-thick links beyond the stripe span, even i on top / odd i below"
          % (tag, legs - 1), links_ok, "%r" % links[:3])
    gaps = {round(stripes[i + 1][0] - stripes[i][2], 9) for i in range(legs - 1)}
    check("%s: stripe gap is ps = %s um, at or above the %s um floor"
          % (tag, plan["gap_um"], GAP_MIN),
          gaps == {plan["gap_um"]} and plan["gap_um"] >= GAP_MIN, "%r" % gaps)
    check("%s: x-footprint is the pinned one (pitch %s um, width %s um)"
          % (tag, pitch_173, round((legs - 1) * pitch_173 + w, 3)),  # noqa: E501 -- keep
          abs(plan["pitch_um"] - pitch_173) < 1e-9
          and abs(plan["width_um"] - ((legs - 1) * pitch_173 + w)) < 1e-9,
          "pitch %r width %r" % (plan["pitch_um"], plan["width_um"]))
    check("%s: y-extent is leg_len + 2w, bottom links reach y0 - w" % tag,
          abs(geom["y_bot"] - (Y0 - w)) < 1e-9 and abs(geom["y_ext_top"] - (top + w)) < 1e-9)
    check("%s: end B on the bottom row (even leg count)" % tag,
          geom["ports"] == ((X0, Y0), (X0 + (legs - 1) * plan["pitch_um"], Y0)),
          "%r" % (geom["ports"],))

# ---- manufacturing grid in the GDS the generators actually emit -------------------------
def off_grid(*coords_um):
    for coord_um in coords_um:
        nm = coord_um * NM_PER_UM
        nearest = round(nm)
        if abs(nm - nearest) > 1e-6 or nearest % 5:
            return True
    return False


def polyres_vertices(layout):
    # Read the PDK's PolyRes.drawing layer. Its boxes are exactly the stripes and
    # links. The recursive iterator includes the real instance transform of each
    # shape, including top placements, and dtrans keeps fractional coordinates.
    layer = layout.find_layer(128, 0)
    if layer is None:
        return
    shapes = layout.top_cell().begin_shapes_rec(layer)
    while not shapes.at_end():
        polygon = shapes.shape().dpolygon.transformed(shapes.dtrans())
        for point in polygon.each_point_hull():
            yield point.x, point.y
        for hole in range(polygon.holes()):
            for point in polygon.each_point_hole(hole):
                yield point.x, point.y
        shapes.next()


def off_grid_vertices(vertices):
    return [(round(x * NM_PER_UM, 6), round(y * NM_PER_UM, 6))
            for x, y in vertices if off_grid(x, y)]


def generate(layout_dir, cell):
    name = f"sg13cmos5l-bandgap_{cell}"
    directory = layout_dir / name
    with redirect_stdout(io.StringIO()):
        runpy.run_path(str(directory / "generate.py"), run_name="__main__")
    layout = kdb.Layout()
    layout.read(str(directory / f"{name}.gds"))
    return layout


# Each unmerged stripe and link is a four-vertex box. Assert coverage so that
# missing geometry or an empty layer cannot pass the grid test.
vertex_counts = {name: 4 * (2 * legs - 1) for name, _, _, legs, _ in RESISTORS}
core_vertices = vertex_counts["R1"] + vertex_counts["R2"]
startup_vertices = vertex_counts["RPU"]

check("known-bad fractional coordinate: 2440.5 nm is off grid", off_grid(2.4405))

with tempfile.TemporaryDirectory() as tmp:
    layout_dir = Path(tmp) / "layout"
    shutil.copytree(Path(root) / "layout", layout_dir,
                    ignore=shutil.ignore_patterns("*.gds", "__pycache__"))

    core = generate(layout_dir, "core")
    generate(layout_dir, "amp")  # the assembly reads this leaf too
    startup = generate(layout_dir, "startup")
    top = generate(layout_dir, "top")
    for name, layout, expected in (("core", core, core_vertices),
                                   ("startup", startup, startup_vertices),
                                   ("top", top, core_vertices + startup_vertices)):
        vertices = list(polyres_vertices(layout))
        bad = off_grid_vertices(vertices)
        check(f"{name} GDS: all {expected} PolyRes vertices on the 5 nm grid",
              len(vertices) == expected and not bad,
              f"{len(vertices)} vertices; {len(bad)} off grid, e.g. {bad[:3]} nm")

    # Give the top instance the same 1 nm shift as a CORE_DX regression.
    instance = next(i for i in top.top_cell().each_inst()
                    if i.cell.name == core.top_cell().name)
    instance.transform(kdb.DCplxTrans(1, 0, False, 0.001, 0))
    bad = off_grid_vertices(polyres_vertices(top))
    check("known-bad top GDS: a 1 nm core instance shift moves R1 and R2 off grid",
          len(bad) == core_vertices, f"{len(bad)} off grid, expected {core_vertices}")

    draw_rppd = common_sg13cmos5l.draw_rppd

    def draw_shifted_r1(b, name, w_um, l_um, x0, y0, *args, **kwargs):
        # Match the leaf regression: only the y argument of the R1 draw moves.
        y0 += 0.001 if name == "R1" else 0
        return draw_rppd(b, name, w_um, l_um, x0, y0, *args, **kwargs)

    with patch.object(common_sg13cmos5l, "draw_rppd", draw_shifted_r1):
        shifted_core = generate(layout_dir, "core")
    for name, layout in (("core", shifted_core), ("top", generate(layout_dir, "top"))):
        bad = off_grid_vertices(polyres_vertices(layout))
        check(f"known-bad {name} GDS: a 1 nm shift at the R1 draw moves it off grid",
              len(bad) == vertex_counts["R1"],
              f"{len(bad)} off grid, expected {vertex_counts['R1']}")

# Known-bad: the plan of record 0026 (gap and stripe in whole nm), at a grid origin.
for name, w, legs, leg, pitch in (("R1", 2.0, 16, 36.028, 2.408), ("R2", 2.0, 6, 10.048, 2.4),
                                  ("RPU", 1.0, 32, 41.657, 1.412)):
    plan = {"leg_len_um": leg, "pitch_um": pitch, "width_um": (legs - 1) * pitch + w}
    boxes = serpentine_core_geometry(X0, Y0, w, legs, plan)["core"]
    check(f"known-bad {name}: the 1 nm plan is off grid", any(off_grid(*box) for box in boxes))

# ---- edge cases: parities, the straight bar, and a plan that cannot be drawn ------------
# odd legs: end B on top; even and odd alike report l = leg + w (measured on probe drawings
# of b = 1, 2, 4 and 15, decision record 0026) and stay within tolerance.
for legs, l in ((2, 60.0), (3, 100.0), (5, 300.0), (7, 400.0)):
    w = 2.0
    plan = serpentine_plan(w, l, legs, GAP_MIN)
    geom = serpentine_core_geometry(X0, Y0, w, legs, plan)
    rep = dict(runset_res_params(geom, w, legs, plan), nominal=l)
    top = Y0 + plan["leg_len_um"]
    want_b = (X0 + (legs - 1) * plan["pitch_um"], top if legs % 2 == 1 else Y0)
    check("legs=%d: end B %s, runset-replica leff within +-0.1 %% (%+.5f %%)"
          % (legs, "on top" if legs % 2 == 1 else "on the bottom", 100 * leff_rel(rep)),
          geom["ports"][1] == want_b and abs(leff_rel(rep)) <= TOL
          and abs(rep["l"] - (plan["leg_len_um"] + w)) < 1e-9 and rep["b"] == legs - 1,
          "%r %r" % (geom["ports"], rep))

    if legs == 2:
        # Both ends are at the bottom, and the only link is above the stripes.
        core = geom["core"]
        bottom = min(box[1] for box in core)
        upper = max(box[3] for box in core)
        # Use pads inside the core's extents so they cannot hide a phantom bottom link.
        bbox = geom["bbox"](core[0], core[1])
        check("legs=2: core, plan and bbox include only the top link",
              bottom == geom["y_bot"] == bbox[1] == Y0
              and upper == geom["y_ext_top"] == bbox[3] == top + w
              and abs(plan["height_um"] - (upper - bottom)) < 1e-9,
              "core y=%r, bbox=%r, planned height=%r"
              % ((bottom, upper), bbox, plan["height_um"]))

plan = serpentine_plan(2.0, 647.0, 1, GAP_MIN)
geom = serpentine_core_geometry(X0, Y0, 2.0, 1, plan)
rep = dict(runset_res_params(geom, 2.0, 1, plan), nominal=647.0)
check("legs=1 is the straight bar: l reported unchanged, b = 0, no links, leff exact",
      {k: v for k, v in rep.items() if k != "nominal"} == {"w": 2.0, "l": 647.0, "b": 0, "ps": 0.0}
      and plan["leff_rel_err"] == 0.0
      and len(geom["core"]) == 1 and geom["ports"] == ((X0, Y0), (X0, Y0 + 647.0)),
      "%r %r" % (rep, geom["ports"]))

try:
    serpentine_plan(2.0, 20.0, 5, GAP_MIN)
except ValueError:
    check("a nominal too short for its leg count is refused, not drawn negative", True)
else:
    check("a nominal too short for its leg count is refused, not drawn negative", False, "no ValueError")

# ---- 2. known-bad control: #173's construction fails by the measured margins ----------------
# Legs of full height h with the links filling the gap INSIDE the legs' y-extent (the
# pre-#286 fold_plan), at the (h, gap) that construction drew for each resistor. The runset
# reads l = h there, and the model counts every bend twice.
for name, w, l, legs, h, gap, want_pct in (("R1", 2.0, 647.0, 16, 40.055, 0.408, 5.0),
                                           ("R2", 2.0, 85.1, 6, 13.85, 0.4, 12.7),
                                           ("RPU", 1.0, 1411.3, 32, 43.704, 0.412, 2.4)):
    pitch = w + gap
    lx = [X0 + i * pitch for i in range(legs)]
    core = [(x, Y0, x + w, Y0 + h) for x in lx]
    core += [((lx[i] + w, Y0 + h - w, lx[i + 1], Y0 + h) if i % 2 == 0 else (lx[i] + w, Y0, lx[i + 1], Y0 + w))
             for i in range(legs - 1)]
    old = {"core": core, "ports": ((X0, Y0), (lx[-1], Y0))}
    plan = {"pitch_um": pitch, "leg_len_um": h}
    rep = dict(runset_res_params(old, w, legs, plan), nominal=l)
    rel = 100 * leff_rel(rep)
    check("known-bad %s: #173's fold reads l = h and misses nominal by %+.1f %% (measured %+.1f %%)"
          % (name, rel, want_pct),
          abs(rep["l"] - h) < 1e-9 and abs(rel - want_pct) < 0.05 and abs(rel) > 100 * TOL,
          "%r -> %+.3f %%" % (rep, rel))

# ---- 3. the committed extraction of record, card for card --------------------------------
NUM = r"([0-9.]+)([a-z]*)"
SCALE = {"": 1.0, "u": 1e-6, "m": 1e-3, "k": 1e3, "meg": 1e6, "g": 1e9, "n": 1e-9, "p": 1e-12, "f": 1e-15}


def si(tok):
    v, suf = re.fullmatch(NUM, tok).groups()
    return float(v) * SCALE[suf]


def resistor_cards(path):
    """Every `X... <rppd|rhigh> k=v ...` card, with dimensions in um."""
    cards = []
    with open(os.path.join(root, path), encoding="utf-8") as fh:
        for line in fh:
            tok = line.split()
            if not tok or not tok[0].startswith("X"):
                continue
            # three nodes (two terminals + bulk), then the model name
            model_at = [i for i, t in enumerate(tok[1:6], 1) if t in ("rppd", "rhigh")]
            if len(model_at) != 1:
                continue
            m = model_at[0]
            kv = dict(t.split("=", 1) for t in tok[m + 1:] if "=" in t)
            cards.append({"name": tok[0][1:], "model": tok[m],
                          "w": si(kv["w"]) * 1e6, "l": si(kv["l"]) * 1e6,
                          "b": int(float(kv.get("b", "0"))), "ps": si(kv.get("ps", "0u")) * 1e6})
    return cards


# legs each resistor is folded into (generate.py's R1_LEGS / R2_LEGS / RPU_LEGS), and each
# resistor's own (w, nominal l): the straight-bar card of records 0006..0026, which 0026's
# drawing and 0027's restated card each reproduce under the compact model.
LEGS = {"R1": 16, "R2": 6, "RPU": 32}
NOMINAL = {"R1": (2.0, 647.0), "R2": (2.0, 85.1), "RPU": (1.0, 1411.3)}


def group_by_model_and_width(cards):
    groups = defaultdict(list)
    for card in cards:
        groups[card["model"], card["w"]].append(card)
    return groups


def pair_resistors(cards, schematic):
    extracted_groups = group_by_model_and_width(cards)
    schematic_groups = group_by_model_and_width(schematic)
    extracted_counts = {key: len(group) for key, group in extracted_groups.items()}
    schematic_counts = {key: len(group) for key, group in schematic_groups.items()}
    if extracted_counts != schematic_counts:
        raise ValueError("model/width counts: extracted %r, schematic %r"
                         % (extracted_counts, schematic_counts))

    # Within each model/width group, pair by descending effective length (R1 > R2).
    pairs = []
    for key in sorted(schematic_groups):
        ext = sorted(extracted_groups[key],
                     key=lambda c: -model_leff_um(c["w"], c["l"], c["b"], c["ps"]))
        sch = sorted(schematic_groups[key], key=lambda c: -c["l"])
        pairs.extend(zip(ext, sch))
    return pairs


def check_cards(label, cards, want_ok):
    schematic = []
    for leaf in ("bandgap_core.spice", "bandgap_startup.spice"):
        schematic.extend(resistor_cards(os.path.join("design/sg13cmos5l/netlist", leaf)))
    try:
        pairs = pair_resistors(cards, schematic)
    except ValueError as exc:
        check("%s: matching model/width groups" % label, False, str(exc))
        return
    paired_names = sorted(sc["name"] for _, sc in pairs)
    complete = paired_names == sorted(LEGS)
    check("%s: matching model/width groups cover R1, R2 and RPU once each" % label,
          complete, repr(paired_names))
    if not complete:
        return
    # The schematic card is the reference since decision record 0027: it carries the serpentine
    # (l, b, ps), so a right extraction equals it on w, l, b and ps -- the equality the PDK LVS
    # runset compares -- and that one card's model length is the nominal.
    for c, sc in pairs:
        name = sc["name"]
        legs = LEGS[name]
        w_nom, l_nom = NOMINAL[name]
        same = all(abs(c[k] - sc[k]) < 1e-9 for k in ("w", "l", "b", "ps"))
        # Each card's own model length against the nominal: the extracted card's is what the
        # post-layout simulation consumes, the schematic card's what the schematic leg does.
        rel = 100 * (model_leff_um(c["w"], c["l"], c["b"], c["ps"]) / l_nom - 1.0)
        rel_sc = 100 * (model_leff_um(sc["w"], sc["l"], sc["b"], sc["ps"]) / l_nom - 1.0)
        shape_ok = (c["b"] == legs - 1
                    and GAP_MIN - 1e-9 <= c["ps"] < GAP_MIN + 5 * legs / NM_PER_UM)
        card_ok = sc["w"] == w_nom and sc["b"] == legs - 1
        if want_ok:
            check("%s %s: card equals the schematic card on w l b ps, b = %d, ps at or above "
                  "the floor, and the model length is the nominal within +-0.1 %% (%+.4f %%)"
                  % (label, name, legs - 1, rel),
                  same and shape_ok and card_ok and abs(rel) <= 100 * TOL and abs(rel_sc) <= 100 * TOL,
                  "card %r vs schematic %r -> %+.4f %% / %+.4f %%" % (c, sc, rel, rel_sc))
        else:
            check("%s %s: card differs from the schematic card and misses the nominal by the "
                  "#173 margin (%+.4f %%)" % (label, name, rel), not same and rel > 2.0,
                  "card %r vs schematic %r -> %+.4f %%" % (c, sc, rel))

    mutated = [dict(c, w=2.0) if sc["name"] == "RPU" else c for c, sc in pairs]
    mutation_check = "%s: changing RPU's extracted width from 1u to 2u is rejected" % label
    try:
        pair_resistors(mutated, schematic)
    except ValueError:
        check(mutation_check, True)
    else:
        check(mutation_check, False, "pairing accepted the mutated width")


records = sorted(glob.glob(os.path.join(root, "sim/pex-bandgap-top/records/*.json")))
live = [json.load(open(p)) for p in records]
live = [r for r in live if r.get("mode") == "extract-only" and r.get("status") == "ok"]
check("an extraction of record with a matching device inventory exists", bool(live))
if live:
    rec = live[-1]
    check_cards("extraction of record %s" % os.path.basename(rec["envelope"]).split(".")[0],
                resistor_cards(rec["extracted_netlist"]), True)
old = "sim/pex-bandgap-top/extracted/20261207T225049Z-50b6cad.spice"
if os.path.exists(os.path.join(root, old)):
    check_cards("superseded #173-fold extraction 20261207T225049Z-50b6cad",
                resistor_cards(old), False)
else:
    check("superseded #173-fold extraction 20261207T225049Z-50b6cad stays committed (negative control)", False, old)

sys.exit(1 if fails else 0)
PY
then
  fails=$((fails + 1))
fi

echo
if [[ ${fails} -eq 0 ]]; then
  echo "All checks passed."
  exit 0
fi
echo "${fails} check(s) failed."
exit 1
