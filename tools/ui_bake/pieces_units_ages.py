"""Arquebusiers, musketeers, culverins and demi-cannons (docs/design/unit-ages-build-plan.md 2, steps 4 and 6), style A of
the unit ages portfolio (approved): the same 64 px box with the ground at y 58 as the four looks of today, drawn with the
same painter. `man` is the foot soldier of `pieces_units.d_man` with the extra options of the ages (hats, slashed
clothes, cloak, bandolier, flask, ruff, boots); it is a separate function so that pikemen and crossbowmen stay pixel for
pixel what they were. The far signs of the four looks are drawn here (24 px box, white), and `d_banner` lives here too
because the figures of both files use it.
"""
from __future__ import annotations

import math

import numpy as np

from .figure_paint import COUNTRY, FigurePainter, Tint, mix_hex, tt
from .unit_palette import BLACK, DC, WHITE

C = COUNTRY
LACE = "#f4efe2"
EMBER = "#e0502c"
HAIR = DC["hair"]
BRZ, BRZD = "#b9843a", "#8f5f24"  # the demi-cannon's heavy bronze, lit and dark


def d_banner(p: FigurePainter, x: float, top: float, d: int) -> None:
    """A swallow-tailed banner in the country's colour on a pole from the ground at y 57 (the mockup's dBanner)."""
    p.dl(x, 57.0, x, top, 1.5, DC["dwood"])
    p.fill(p.circle(x, top - 1.0, 1.6), DC["gold"])
    p.fill(p.poly([(x + 0.8, top + 0.6), (x + 13.0, top + 0.6), (x + 10.0, top + 5.0), (x + 13.0, top + 9.4), (x + 0.8, top + 9.4)]), tt(COUNTRY))
    if d > 1:
        p.ln(x + 1.4, top + 1.8, x + 11.0, top + 1.8, 0.8, DC["gold"], 0.9)
        p.fill(p.circle(x + 5.6, top + 5.0, 1.6), DC["vellum"], ink=False)


def ring(p: FigurePainter, cx: float, cy: float, r: float, hw: float, colour, ink: bool = True) -> None:
    p.fill(np.abs(p.circle(cx, cy, r)) - hw * p._tf[2], colour, ink=ink)


def wheel(p: FigurePainter, cx: float, cy: float, r: float, n: int, d: int) -> None:
    """A spoked wheel: wood rim with an iron tyre, spokes, hub (the mockup's dWheel)."""
    for i in range(n):
        a = 2 * math.pi * i / n + 0.2
        p.ln(cx, cy, cx + math.cos(a) * r, cy + math.sin(a) * r, 1.3 if d > 1 else 1.9)
        p.ln(cx, cy, cx + math.cos(a) * (r - 0.6), cy + math.sin(a) * (r - 0.6), 0.6 if d > 1 else 0.9, DC["wood"])
    ring(p, cx, cy, r, 1.5, tt(DC["wood"]))
    if d > 1:
        ring(p, cx, cy, r + 1.0, 0.5, DC["gunmetal"], ink=False)
        p.hl(cx - r * 0.7, cy - r * 0.7, cx - r * 0.1, cy - r * 0.98, 0.9, WHITE, 0.35)
    p.fill(p.circle(cx, cy, r * 0.26), tt(DC["wood"]))
    if d > 1:
        p.dot(cx, cy, r * 0.09)


def arm(p: FigurePainter, x1: float, y1: float, x2: float, y2: float, slashed: bool = False, d: int = 2) -> None:
    p.dl(x1, y1, x2, y2, 3.8, C)
    if slashed and d > 1:
        for t in (0.3, 0.65):  # vellum slashes on the puffed sleeve
            x, y = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
            p.ln(x - 0.9, y - 0.9, x + 0.9, y + 0.9, 0.9, DC["vellum"])
    p.fill(p.circle(x2, y2, 1.9), DC["skin"])


# ---------------------------------------------------------------- the foot soldier of the ages

def man(p: FigurePainter, o: dict, d: int) -> None:
    """One foot soldier, feet at (0, 0). o: hat (beret, felt), plumed, slashed, cloak, flask, bandolier, ruff, boots,
    beard, moustache, arms (arq or nothing). The face is neutral: two eyes, a short mouth line."""
    hose = DC["hose"]
    if o.get("cloak"):
        # a short cape hanging from the left shoulder, behind the arm (drawn before the body)
        p.fill(p.path("M-7.6 -28.4 Q-11.8 -22 -11.4 -12.6 L-5.0 -13.4 Q-4.6 -22 -2.0 -28.6 Z"), tt(C, 0.1, 0.38))
    if o.get("slashed"):
        # puffed, striped pluderhose
        p.dl(-2.8, -12.0, -3.3, -4.0, 5.4, C)
        p.dl(2.8, -12.0, 3.3, -4.0, 5.4, Tint(shade=0.25))
        if d > 1:
            for x in (-3.6, -2.0, 2.4, 4.0):
                p.ln(x, -11.6, x + 0.2, -4.6, 0.7, DC["vellum"], 0.9)
        p.dl(-3.3, -4.0, -3.3, -2.0, 3.4, hose)
        p.dl(3.3, -4.0, 3.3, -2.0, 3.4, mix_hex(hose, BLACK, 0.2))
    else:
        p.dl(-2.8, -12.0, -3.3, -2.0, 4.2, hose)
        p.dl(2.8, -12.0, 3.3, -2.0, 4.2, mix_hex(hose, BLACK, 0.2))
    if o.get("boots"):
        p.dl(-3.3, -6.5, -3.6, -1.5, 4.8, DC["boot"])
        p.dl(3.3, -6.5, 3.6, -1.5, 4.8, mix_hex(DC["boot"], BLACK, 0.2))
    p.fill(p.ell(-4.0, -0.9, 3.2, 1.6), DC["shoe"])
    p.fill(p.ell(4.2, -0.9, 3.2, 1.6), DC["shoe"])
    p.fill(p.poly([(-7.0, -28.0), (7.0, -28.0), (8.4, -11.0), (-8.4, -11.0)]), tt(C))
    if o.get("slashed") and d > 1:
        for (x0, y0, x1, y1) in ((-4.6, -26.0, -2.6, -21.0), (-1.0, -26.0, 1.0, -21.0), (2.6, -26.0, 4.6, -21.0),
                                 (-5.0, -20.0, -3.0, -15.6), (3.0, -20.0, 5.0, -15.6)):
            p.ln(x0, y0, x1, y1, 0.9, DC["vellum"])
    if o.get("cloak"):
        p.fill(p.path("M-7.6 -28.6 Q-9.6 -22 -9.2 -14.0 L-4.6 -15.0 Q-4.6 -22 -3.0 -28.6 Z"), tt(C, 0.16, 0.3))
        if d > 1:
            p.ln(-7.2, -27.4, -8.4, -15.4, 0.8, DC["gold"], 0.9)
    p.fill(p.rect(-8.4, -14.2, 8.4, -12.0, 0.5), DC["leather"])
    if d > 1:
        p.fill(p.rect(-1.3, -14.4, 1.3, -11.8, 0.3), DC["gold"], ink=False)
    if o.get("flask"):
        # the powder flask on its cord at the hip: a flattened horn with a brass nozzle
        p.ln(-6.0, -26.0, -9.2, -13.0, 0.8, DC["dwood"] if d > 1 else "INK", 0.9)
        p.fill(p.path("M-12.4 -12.6 Q-12.6 -7.0 -9.0 -6.0 Q-6.0 -7.4 -6.8 -12.4 Q-9.6 -14.2 -12.4 -12.6 Z"), tt(DC["leather"], 0.2, 0.2))
        p.fill(p.rect(-10.2, -15.6, -8.4, -12.6, 0.3), DC["gold"])
        if d > 1:
            p.ln(-11.6, -10.0, -7.4, -10.0, 0.7, DC["gold"], 0.9)
    if o.get("bandolier"):
        p.dl(-6.4, -27.6, 7.4, -12.6, 1.5, DC["leather"])
        if d > 1:
            for i in range(1, 5):
                t = i / 5
                x, y = -6.4 + 13.8 * t, -27.6 + 15 * t
                p.fill(p.rect(x - 0.9, y - 0.2, x + 0.9, y + 2.6, 0.4), DC["wood"], ow=0.8)
    if o.get("ruff"):
        p.fill(p.ell(0.0, -28.4, 5.0, 1.6), LACE, ow=1.0 if d > 1 else None)
    p.fill(p.circle(0.0, -33.0, 4.8), tt(DC["skin"], 0.08, 0.12))
    if d > 1:
        p.dot(-1.6, -33.4, 0.6)
        p.dot(1.6, -33.4, 0.6)
        p.ln(-1.0, -30.4, 1.0, -30.4, 0.7, "INK", 0.6)
        if o.get("beard"):
            p.fill(p.path("M-4.5 -31.6 Q-5.0 -25.6 0 -25.8 Q5.0 -25.6 4.5 -31.6 Q2.2 -30.6 0 -30.9 Q-2.2 -30.6 -4.5 -31.6 Z"), HAIR, ink=False)
        if o.get("moustache"):
            p.fill(p.path("M-3.6 -30.8 Q-1.6 -32.4 0 -31.4 Q1.6 -32.4 3.6 -30.8 Q1.6 -31.0 0 -30.4 Q-1.6 -31.0 -3.6 -30.8 Z"), HAIR, ink=False)
    hat = o.get("hat")
    if hat == "beret":
        # the slashed Landsknecht beret, tilted, with a big curling plume
        p.fill(p.path("M-1.4 -40.4 Q-8.4 -49.6 -14.6 -45.2 Q-12.6 -43.6 -12.8 -41.0 Q-8.6 -44.4 -4.4 -38.8 Z"), tt(LACE, 0.0, 0.16))
        if d > 1:
            p.line_path("M-3.0 -40.6 Q-8.0 -46.0 -12.6 -44.0", 0.6, "#b9b3a8", 0.9)
        p.fill(p.path("M-9.0 -36.6 Q-8.6 -42.4 0 -42.6 Q8.4 -42.8 9.4 -38.0 Q6 -36.0 0 -36.0 Q-5 -35.6 -9.0 -36.6 Z"), tt(C, 0.08, 0.3))
        if d > 1:
            for x in (-5.0, -1.4, 2.4, 5.8):
                p.ln(x, -41.2, x + 0.6, -37.4, 0.9, DC["vellum"], 0.9)
    elif hat == "felt":
        if o.get("plumed"):
            p.fill(p.path("M3.0 -41.6 Q8.4 -50.4 14.6 -46.4 Q10.4 -46.0 6.4 -40.2 Z"), tt(LACE, 0.0, 0.18))
        p.fill(p.path("M-5 -36 L-4.4 -43.2 Q0 -45.4 4.4 -43.2 L5 -36 Z"), tt(DC["felt"]))
        p.fill(p.rect(-5.0, -38.0, 5.0, -36.2, 0.0), C, ink=False)
        p.fill(p.ell(0.0, -36.0, 10.2, 2.4), tt(DC["felt"]))
    if o.get("arms") == "arq":
        # the arquebus held raised across the body, the match burning in the serpentine
        wk = 1.0 if d > 1 else 1.4
        sl = bool(o.get("slashed"))
        arm(p, -7.0, -26.0, -5.0, -16.2, slashed=sl, d=d)
        p.dl(-8.4, -13.4, 2.2, -24.6, 3.3, DC["wood"])
        p.dl(1.2, -23.6, 14.6, -39.4, 1.9 * wk, DC["gunmetal"])
        if d > 1:
            p.dot(14.6, -39.4, 0.8)
            p.ln(2.4, -25.0, 4.2, -27.0, 0.8, DC["gold"])
        arm(p, 7.0, -26.0, 4.8, -25.6, slashed=sl, d=d)
        p.fill(p.circle(-0.6, -21.4, 1.0), EMBER, ow=0.8)  # the burning match: the glowing end at the lock


ARQ = {"hat": "beret", "slashed": True, "flask": True, "arms": "arq"}
MUSK = {"hat": "felt", "plumed": True, "cloak": True, "bandolier": True, "ruff": True, "boots": True}


def fig_arquebusiers(p: FigurePainter, d: int) -> None:
    # Two Landsknecht-style shot in slashed beret and puffed, slashed coats; arquebus raised, match burning, flask at hip.
    d_banner(p, 5.0, 3.0, d)
    with p.push(22.0, 58.0):
        man(p, {**ARQ, "moustache": True}, d)
    with p.push(43.0, 58.0):
        man(p, {**ARQ, "beard": True}, d)


def musketeer(p: FigurePainter, d: int, beard: bool = False, fork: bool = True) -> None:
    """One musketeer: broad plumed felt hat, ruff, short cape, bandolier, the heavy musket shouldered (muzzle up behind
    the left shoulder, clear of the banner), the forked rest in the right hand. A moustache, and a chin tuft if `beard`."""
    man(p, MUSK, d)
    wk = 1.0 if d > 1 else 1.4
    p.fill(p.path("M-4.2 -30.2 Q-2.0 -32.6 0 -31.5 Q2.0 -32.6 4.2 -30.2 Q1.8 -30.6 0 -30.0 Q-1.8 -30.6 -4.2 -30.2 Z"), HAIR, ink=False)
    if beard:
        p.fill(p.path("M-1.4 -29.2 L1.4 -29.2 L0 -26.6 Z"), HAIR, ink=False)
    p.dl(-3.8, -15.6, -6.6, -28.6, 3.4, DC["wood"])
    p.dl(-6.4, -27.6, -10.0, -52.0, 2.0 * wk, DC["gunmetal"])
    if d > 1:
        p.dot(-10.0, -52.0, 0.8)
        p.fill(p.rect(-7.6, -31.6, -5.6, -29.4, 0.3), DC["gold"], ow=0.8)
    arm(p, -7.0, -26.0, -4.4, -17.4, d=d)
    if not fork:
        arm(p, 7.0, -26.0, 8.6, -16.0, d=d)
        return
    p.dl(10.0, 1.0, 10.0, -40.0, 1.5, DC["dwood"])
    p.dl(10.0, -40.0, 7.0, -45.0, 1.4, DC["dwood"])
    p.dl(10.0, -40.0, 13.0, -45.0, 1.4, DC["dwood"])
    if d > 1:
        p.fill(p.rect(9.0, -41.0, 11.0, -39.0, 0.3), DC["gunmetal"], ink=False)
    arm(p, 7.0, -26.0, 9.6, -22.0, d=d)


def fig_musketeers(p: FigurePainter, d: int) -> None:
    # Two musketeers, the left one without the fork rest (his musket stays clear of the banner).
    d_banner(p, 2.6, 3.0, d)
    with p.push(27.5, 58.0):
        musketeer(p, d, fork=False)
    with p.push(49.5, 58.0):
        musketeer(p, d, beard=True)


# ---------------------------------------------------------------- the guns

def fig_culverins(p: FigurePainter, d: int) -> None:
    # A long slender bronze barrel with dolphins, on a light two-wheeled carriage with a trail.
    d_banner(p, 6.0, 14.0, d)
    p.fill(p.path("M7 57.6 L11 53.0 L36 43.6 L38.4 47.4 L13.6 57.6 Z"), tt(DC["wood"]))
    if d > 1:
        p.ln(13.0, 54.8, 35.6, 46.2, 0.8, BLACK, 0.35)
    p.fill(p.poly([(18.0, 42.6), (19.6, 37.4), (60.4, 30.6), (61.6, 31.4), (61.6, 35.4), (60.4, 36.2), (19.6, 45.4)]), tt(DC["bronze"], 0.18, 0.28))
    p.fill(p.circle(16.6, 41.6, 2.0), tt(DC["bronze"]))
    p.fill(p.ell(61.2, 33.0, 1.6, 3.2), tt(DC["bronze"]))
    for x, y0, y1 in ((25.0, 36.8, 44.4), (41.0, 34.0, 41.4), (53.0, 32.0, 38.6)):
        p.ln(x, y0, x, y1, 1.2 if d > 1 else 1.8, "INK", 0.85)
    if d > 1:
        p.line_path("M30.6 35.2 Q32.6 32.2 34.6 34.6", 1.2)
        p.hl(21.0, 38.6, 58.0, 31.8, 1.0, WHITE, 0.45)
    wheel(p, 34.0, 48.4, 9.4, 12 if d > 1 else 6, d)


def fig_demi_cannons(p: FigurePainter, d: int) -> None:
    # A heavy bronze gun with dolphin handles on a stout carriage: two big spoked wheels, a powder barrel beside it, no limber.
    d_banner(p, 3.6, 8.0, d)
    # powder barrel
    p.fill(p.path("M52.6 46.4 Q51.0 52.2 52.6 57.8 L61.0 57.8 Q62.6 52.2 61.0 46.4 Z"), tt(DC["wood"]))
    p.fill(p.ell(56.8, 46.4, 4.2, 1.5), tt(DC["dwood"], 0.1, 0.2))
    for y in (48.8, 55.4):
        p.ln(51.9, y, 61.7, y, 1.1, DC["gunmetal"], 0.95)
    wheel(p, 37.6, 44.0, 12.0, 8 if d > 1 else 6, d)  # far wheel
    # carriage: trail from the ground up to the cheeks
    p.fill(p.path("M6.6 57.8 L9.6 52.0 L20.0 42.4 L41.0 35.6 L46.0 37.6 L45.6 43.0 L25.0 49.6 L12.6 58.0 Z"), tt(DC["wood"], 0.12, 0.26))
    if d > 1:
        p.ln(10.4, 55.0, 24.0, 46.4, 0.9, BLACK, 0.35)
        for (x, y) in ((13.2, 53.6), (22.6, 45.2)):
            p.dot(x, y, 0.9, DC["gunmetal"])
        p.fill(p.circle(8.6, 56.0, 1.3), DC["gunmetal"], ow=0.9)
    # barrel: breech low left, muzzle high right
    ux, uy = 0.970, -0.2425
    nx, ny = 0.2425, 0.970
    bx, by, mx, my = 14.0, 37.0, 59.6, 25.6

    def at(t: float, off: float) -> tuple[float, float]:
        return (bx + (mx - bx) * t + nx * off, by + (my - by) * t + ny * off)

    p.fill(p.circle(bx - ux * 3.0, by - uy * 3.0, 2.3), tt(BRZ))
    p.fill(p.poly([at(0, -4.7), at(1, -3.3), at(1, 3.3), at(0, 4.7)]), tt(BRZ, 0.18, 0.26))
    p.fill(p.poly([at(0.0, -5.3), at(0.05, -5.3), at(0.05, 5.3), at(0.0, 5.3)]), tt(BRZD, 0.1, 0.2))
    p.fill(p.poly([at(0.91, -4.4), at(1.02, -4.6), at(1.02, 4.6), at(0.91, 4.4)]), tt(BRZ, 0.2, 0.2))
    p.fill(p.ell(61.0, 25.3, 1.7, 4.4), tt(BRZD, 0.0, 0.2))
    if d > 1:
        p.fill(p.ell(61.3, 25.3, 0.9, 2.6), "#15110e", ink=False)
    for t in (0.2, 0.36, 0.72):
        hw = 4.7 - 1.4 * t
        (x0, y0), (x1, y1) = at(t, -hw), at(t, hw)
        p.ln(x0, y0, x1, y1, 1.3 if d > 1 else 1.9, "INK", 0.9)
        if d > 1:
            p.ln(x0 + 0.9, y0 + 0.2, x1 + 0.9, y1 - 0.4, 0.6, WHITE, 0.35)
    if d > 1:
        (x0, y0), (x1, y1) = at(0.08, -2.6), at(0.88, -1.8)
        p.hl(x0, y0, x1, y1, 1.1, WHITE, 0.45)
    # dolphins: two lifting handles on top
    for t0 in (0.40, 0.54):
        (x0, y0), (x1, y1) = at(t0, -(4.3 - 1.4 * t0)), at(t0 + 0.09, -(4.2 - 1.4 * t0))
        p.fill(p.polyline(f"M{x0:.2f} {y0:.2f} Q{x0 + 0.6:.2f} {y0 - 4.0:.2f} {x1:.2f} {y1:.2f}", 1.5), BRZD, ow=1.3)
    wheel(p, 32.6, 45.2, 12.6, 10 if d > 1 else 6, d)  # near wheel


# ---------------------------------------------------------------- the far-zoom signs (24 px box, white)

def _gun_glyph(p: FigurePainter, x0: float, y0: float, x1: float, y1: float, stock_w: float, barrel_w: float, t_split: float) -> None:
    xs, ys = x0 + (x1 - x0) * t_split, y0 + (y1 - y0) * t_split
    p.fill(p.seg(x0, y0, xs, ys, stock_w), WHITE, ink=False)
    p.fill(p.seg(xs, ys, x1, y1, barrel_w), WHITE, ink=False)


def sign_arq(p: FigurePainter) -> None:
    # the arquebus diagonal, with the burning match curling off the lock and a muzzle flash
    _gun_glyph(p, 3.0, 21.0, 17.6, 6.4, 4.6, 2.4, 0.4)
    p.fill(p.polyline("M9.2 12.6 Q6.0 9.6 8.6 6.6 Q11.2 3.6 8.2 1.6", 1.6), WHITE, ink=False)
    p.fill(p.poly([(21.6, 2.4), (20.2, 5.6), (23.0, 6.2), (19.8, 7.2), (20.8, 10.2), (18.6, 8.0)]), WHITE, ink=False)


def sign_musk(p: FigurePainter) -> None:
    # the long musket lying level on its forked rest
    _gun_glyph(p, 2.6, 9.8, 21.6, 7.0, 4.4, 2.4, 0.3)
    p.fill(p.seg(14.2, 22.0, 14.2, 11.6, 2.4), WHITE, ink=False)
    p.fill(p.polyline("M11.0 6.4 L14.2 11.6 L17.4 6.4", 2.2), WHITE, ink=False)


def sign_culv(p: FigurePainter) -> None:
    # a long thin barrel across the whole cell on a small wheel
    p.fill(p.seg(2.8, 15.4, 21.4, 6.6, 3.2), WHITE, ink=False)
    p.fill(p.seg(2.8, 15.4, 6.4, 13.8, 4.6), WHITE, ink=False)
    p.cut(p.circle(21.4, 6.6, 0.9))
    p.fill(np.abs(p.circle(10.6, 17.6, 4.2)) - 1.1 * p._tf[2], WHITE, ink=False)
    p.fill(p.circle(10.6, 17.6, 1.4), WHITE, ink=False)


def sign_demi(p: FigurePainter) -> None:
    # a short thick barrel over one big spoked wheel, the powder barrel beside it
    p.fill(np.abs(p.circle(9.4, 16.0, 6.2)) - 1.3 * p._tf[2], WHITE, ink=False)
    p.fill(p.seg(9.4, 10.6, 9.4, 21.4, 1.1), WHITE, ink=False)
    p.fill(p.seg(4.0, 16.0, 14.8, 16.0, 1.1), WHITE, ink=False)
    p.fill(p.circle(9.4, 16.0, 1.6), WHITE, ink=False)
    p.cut(p.seg(3.2, 11.8, 17.4, 6.4, 8.4))
    p.fill(p.seg(3.2, 11.8, 17.4, 6.4, 6.6), WHITE, ink=False)
    p.fill(p.circle(3.0, 11.8, 3.3), WHITE, ink=False)
    p.fill(p.ell(18.2, 6.2, 2.2, 4.0), WHITE, ink=False)
    p.cut(p.circle(18.5, 6.1, 1.1))
    p.fill(p.rect(17.4, 14.6, 22.0, 22.0, 0.9), WHITE, ink=False)
    p.cut(p.seg(17.4, 18.3, 22.0, 18.3, 0.8))
