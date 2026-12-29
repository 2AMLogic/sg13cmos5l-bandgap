"""The PDK-convention serpentine for the SG13CMOS5L poly resistors (issue
#286) -- planning and core geometry as pure arithmetic, no ``klayout``.

Why this module exists
----------------------
``_klayout_builder_base.fold_plan`` / ``poly_res_core_geometry`` (issue
#173, shared with ``sg13g2-bandgap``'s ``layout/common.py`` through #211)
draw a fold whose legs are *full-height boxes that already contain the
corner squares*, with the links filling the gap between two legs inside
their own y-extent. That conserves ``area / w`` exactly, but it is not the
convention the PDK's own ``rppd``/``rhigh`` PCells draw, and it is not the
convention the PDK's LVS runset and compact model agree on. Measured on the
pinned PDK (``f7bca326…``, decision record 0026), post-layout:

* ``GeneralNTerminalExtractor.calc_res_params``
  (``tech/lvs/rule_decks/custom_extractor.lvs``) reports
  ``l = min(edge length adjacent to a port edge) + w`` once ``b > 0``,
  ``b = (corners of the PolyRes body not touching a port) / 4``,
  ``ps = min notch of the body``. On the #173 fold that ``l`` is the full
  leg height ``h`` -- the corner squares are inside it.
* ``resistors_mod.lib`` (``rppd`` and ``rhigh`` alike) values a fold as
  ``leff = (b+1)*l + (2/kappa*weff + ps)*b``, ``kappa = 1.85`` -- one bend
  term per link, on top of ``l``.

So every bend was counted twice, once inside ``l`` and once in the bend
term: +5.0 % / +12.7 % / +2.4 % in ``leff`` for R1 / R2 / RPU, which is
the post-layout ``vref`` -2.66 % and TC 34 -> 124 ppm/degC of #32's delta.

``rppd_code.py`` / ``rhigh_code.py`` draw it differently: every stripe
spans the same ``[0, l]`` (their loop resets ``ypos1`` to the previous
stripe's own end), and each bend is a ``(2w + ps) x w`` link placed
*beyond* that span -- above the top end for an even link index, below the
bottom end for an odd one. The corner squares belong to the link, not to
``l``. Measured with the pinned runset on probe drawings of exactly that
construction (both parities, ``b`` = 1 .. 31): ``w`` is the stripe width,
``l = l_stripe + w``, ``b = stripes - 1``, ``ps`` is the gap. The PCell's
own ``CbResCalc`` label uses ``l_stripe`` directly and therefore disagrees
with the runset-fed model by ``(b+1)*w / leff``; that is a PDK-internal
inconsistency, recorded in 0026, not resolved here.

This module plans *that* construction so the parameters the runset will
report reproduce the schematic's straight-bar nominal under the model::

    legs * (l_stripe + w) + (legs - 1) * (2/kappa * w + ps)  ==  l_nominal

within +-0.1 %, which is the acceptance criterion of #286. ``l_stripe`` is
rounded to the 5 nm manufacturing grid (:data:`GRID_NM`); the residual is at
most ``legs * GRID_NM / 2`` and is returned as ``leff_rel_err`` for a test to
assert rather than trust.

The gap rule is ``sg13g2-bandgap``'s (d829662, decision record 0030): the
smallest multiple of the grid at or above the floor that divides the nominal
length into whole-nanometre legs. Where that differs from the #173 gap, R1 and
RPU are wider than the #173 footprint.
"""

from __future__ import annotations

from itertools import pairwise

#: ``kappa`` of ``resistors_mod.lib``'s ``rppd`` and ``rhigh`` subcircuits
#: (PDK pin ``f7bca326…``): the bend term is ``2/kappa * weff + ps``.
RES_SERP_KAPPA = 1.85

NM_PER_UM = 1000

#: Manufacturing grid (issue #343, decision record 0030). The gap is a multiple
#: of it and the stripe length is rounded to it, so with an on-grid ``w`` and
#: origin every stripe and link vertex lands on the grid.
GRID_NM = 5


def _gap_nm(l_nm: int, legs: int, gap_min_nm: int) -> int:
    """The smallest multiple of :data:`GRID_NM` at or above ``gap_min_nm`` for
    which ``(l - (legs - 1) * g)`` divides by ``legs`` -- the rule of
    ``sg13g2-bandgap``'s ``layout/serpentine.py`` (d829662), so both ports draw
    the same pitch."""
    if legs == 1:
        return gap_min_nm
    start = -(-gap_min_nm // GRID_NM) * GRID_NM
    for g in range(start, start + legs * GRID_NM, GRID_NM):
        remainder = l_nm - (legs - 1) * g
        if remainder > 0 and remainder % legs == 0:
            return g
    raise ValueError(
        f"no multiple-of-{GRID_NM}nm gap >= {gap_min_nm / NM_PER_UM}um divides "
        f"l={l_nm / NM_PER_UM}um into {legs} whole-nm legs"
    )


def serpentine_plan(w_um: float, l_um: float, legs: int, gap_min_um: float) -> dict:
    """Plan a ``w_um x l_um`` resistor as a PDK-convention serpentine of
    ``legs`` aligned stripes; see the module docstring for the convention.

    ``legs == 1`` is the straight bar: ``l_stripe == l_um``, no links, and the
    runset reports ``l`` unchanged (``b = 0``).

    Returns ``legs``, ``bends`` (``legs - 1``), ``leg_len_um`` (``l_stripe``),
    ``gap_um`` (``ps``), ``pitch_um``, ``width_um`` (the core's x-extent),
    ``height_um`` (its y-extent, links included), ``link_um`` (``w``),
    ``reported_l_um`` (what the runset writes as ``l``), ``nominal_um``,
    ``leff_um`` (the model's) and ``leff_rel_err`` (``leff / nominal - 1``).
    """
    if legs < 1:
        raise ValueError(f"legs must be >= 1, got {legs}")
    w_nm = round(w_um * NM_PER_UM)
    l_nm = round(l_um * NM_PER_UM)
    gap_min_nm = round(gap_min_um * NM_PER_UM)
    if w_nm <= 0 or l_nm <= 0:
        raise ValueError(f"w_um/l_um must be positive, got w={w_um} l={l_um}")

    gap_nm = _gap_nm(l_nm, legs, gap_min_nm)
    bends = legs - 1
    if legs == 1:
        leg_nm = l_nm
    else:
        # (legs) * (leg + w) + bends * (2/kappa * w + gap) = l, solved for leg.
        exact_nm = (l_nm - bends * (2.0 / RES_SERP_KAPPA * w_nm + gap_nm)) / legs - w_nm
        leg_nm = round(exact_nm / GRID_NM) * GRID_NM
    if leg_nm <= 0:
        raise ValueError(f"{legs} legs of l={l_um}um gives a {leg_nm / NM_PER_UM}um stripe")

    leff_nm = legs * (leg_nm + (w_nm if legs > 1 else 0)) + bends * (
        2.0 / RES_SERP_KAPPA * w_nm + gap_nm
    )
    return {
        "legs": legs,
        "bends": bends,
        "leg_len_um": leg_nm / NM_PER_UM,
        "gap_um": gap_nm / NM_PER_UM,
        "pitch_um": (w_nm + gap_nm) / NM_PER_UM,
        "width_um": ((legs - 1) * (w_nm + gap_nm) + w_nm) / NM_PER_UM,
        "height_um": (leg_nm + min(bends, 2) * w_nm) / NM_PER_UM,
        "link_um": w_nm / NM_PER_UM,
        "reported_l_um": (leg_nm + (w_nm if legs > 1 else 0)) / NM_PER_UM,
        "nominal_um": l_nm / NM_PER_UM,
        "leff_um": leff_nm / NM_PER_UM,
        "leff_rel_err": (leff_nm - l_nm) / l_nm,
    }


def model_leff_um(
    w_um: float, l_um: float, b: int, ps_um: float, kappa: float = RES_SERP_KAPPA
) -> float:
    """``resistors_mod.lib``'s ``leff`` for a reported ``(w, l, b, ps)``, at
    ``weff == w`` (``dw_*_par`` is 0 in every ``stat`` corner section)."""
    return (b + 1) * l_um + b * (2.0 / kappa * w_um + ps_um)


def serpentine_core_geometry(x0: float, y0: float, w_um: float, legs: int, plan: dict) -> dict:
    """The marked core of :func:`serpentine_plan`'s serpentine as boxes.

    ``(x0, y0)`` is leg 0's lower-left corner. ``legs`` vertical stripes all
    span ``y in [y0, y0 + leg_len]`` at ``x in [x0 + i*pitch, +w]``; link
    ``i`` (between stripes ``i`` and ``i+1``) is ``w`` thick and spans
    ``x in [x_i, x_{i+1} + w]``, placed beyond the top end for an even ``i``
    and beyond the bottom end for an odd one -- ``rppd_code.py``'s own
    ``Box(xpos1, ypos1, xpos2, ypos2)`` for its "res bend".

    Returns ``leg_x`` (``i -> x0 + i*pitch``), ``core`` (the stripes then the
    links, as ``(x0, y0, x1, y1)`` boxes), ``y_top`` (the stripes' top),
    ``y_bot`` (the core's lowest y, bottom links included), ``y_ext_top`` (its
    highest y, top links included), ``ports`` (each free end's ``(x, y)`` --
    the left end of the edge a terminal head attaches to) and ``bbox``
    (``(end_a_pad, end_b_pad) -> (x0, y0, x1, y1)``, the footprint once both
    terminal pads are drawn).
    """
    leg_len = plan["leg_len_um"]
    pitch = plan["pitch_um"]
    y_top = y0 + leg_len

    def leg_x(i: int) -> float:
        return x0 + i * pitch

    core: list[tuple[float, float, float, float]] = [
        (leg_x(i), y0, leg_x(i) + w_um, y_top) for i in range(legs)
    ]
    for i in range(legs - 1):
        if i % 2 == 0:
            core.append((leg_x(i), y_top, leg_x(i + 1) + w_um, y_top + w_um))
        else:
            core.append((leg_x(i), y0 - w_um, leg_x(i + 1) + w_um, y0))
    y_bot = min(box[1] for box in core)
    y_ext_top = max(box[3] for box in core)

    def bbox(
        end_a_pad: tuple[float, float, float, float],
        end_b_pad: tuple[float, float, float, float],
    ) -> tuple[float, float, float, float]:
        return (
            min(end_a_pad[0], end_b_pad[0], x0),
            min(end_a_pad[1], end_b_pad[1], y_bot),
            max(end_a_pad[2], end_b_pad[2], x0 + plan["width_um"]),
            max(end_a_pad[3], end_b_pad[3], y_ext_top),
        )

    ports = ((x0, y0), (leg_x(legs - 1), y_top if legs % 2 == 1 else y0))
    return {
        "leg_x": leg_x,
        "core": core,
        "y_top": y_top,
        "y_bot": y_bot,
        "y_ext_top": y_ext_top,
        "ports": ports,
        "bbox": bbox,
    }


def runset_res_params(geom: dict, w_um: float, legs: int, plan: dict) -> dict:
    """Re-derive ``(w, l, b, ps)`` from :func:`serpentine_core_geometry`'s
    output the way ``calc_res_params`` reads the drawn body -- a pure-Python replica of
    the two geometry-reading steps, validated against the pinned runset on
    the probe drawings of decision record 0026, so a test can check the
    convention without the PDK:

    * ``w``: every body edge shared with a terminal head has the stripe
      width (the heads attach to the stripes' free ends only).
    * ``l``: the shortest merged-polygon edge meeting a port edge, ``+ w``
      when the body has bends. A stripe's outer edge runs on into the link
      beyond its far end; its inner edge stops at the stripe's own end.
    * ``b``: one bend per link; ``ps``: the gap between two stripes.
    """
    core = geom["core"]
    eps = 1e-9

    def union(spans):
        out = []
        for s0, s1 in sorted(spans):
            if out and s0 <= out[-1][1] + eps:
                out[-1][1] = max(out[-1][1], s1)
            else:
                out.append([s0, s1])
        return out

    def minus(a, b):
        out = []
        for s0, s1 in a:
            cuts = [s0, s1]
            for t0, t1 in b:
                if s0 < t0 + eps and t0 < s1 - eps:
                    cuts.append(t0)
                if s0 < t1 - eps and t1 < s1 - eps:
                    cuts.append(t1)
            cuts.sort()
            out += [
                [c0, c1] for c0, c1 in pairwise(cuts)
                if not any(t0 - eps <= c0 and c1 <= t1 + eps for t0, t1 in b)
            ]
        return out

    def side(x, y_touch, left):
        """The merged boundary's vertical edge at ``x`` on the side a box
        with its ``left``/other edge there presents, at ``y_touch``: what
        ``dev.edges`` carries once the boxes are one polygon -- a side another
        box abuts is interior and not an edge at all."""
        def spans(edge_index):
            return [
                (min(bx[1], bx[3]), max(bx[1], bx[3]))
                for bx in core
                if abs(bx[edge_index] - x) < eps
            ]

        mine, theirs = spans(0 if left else 2), spans(2 if left else 0)
        for s0, s1 in minus(union(mine), union(theirs)):
            if s0 - eps <= y_touch <= s1 + eps:
                return s1 - s0
        return 0.0

    raw = min(side(px, py, True) for px, py in geom["ports"])
    raw = min(raw, min(side(px + w_um, py, False) for px, py in geom["ports"]))
    bends = legs - 1
    gaps = {round(core[i + 1][0] - core[i][2], 9) for i in range(legs - 1)}
    return {
        "w": w_um,
        "l": raw + (w_um if bends > 0 else 0.0),
        "b": bends,
        "ps": min(gaps) if gaps else 0.0,
    }
