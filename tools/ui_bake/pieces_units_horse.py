"""The shared walking horse and the knight on it (docs/design/unit-ages-build-plan.md 2, step 3), style A of the unit
ages portfolio (approved): a side-view horse facing right with its ground line at y 58 of the 64 px box, coat colours as
parameters, drawn by `horse`; `bridle`, `reins` and `girth` are the tack. The knight has no weapon: the steel gauntlet
holds the reins. The lancer (couched lance, pennon) and the hussar (shabraque, fur cap, sabre) of step 5 go on the same
horse, with their far signs; `sign_horse` (the far sign of the knights) lives here too.
"""
from __future__ import annotations

import math

import numpy as np

from .figure_paint import COUNTRY, FigurePainter, Tint, mix_hex, tt
from .pieces_units_ages import LACE
from .unit_palette import BLACK, DC, WHITE

DUN, MANE_C, LEO, FUR = "#dcb679", "#2b211b", "#dba24c", "#5a3d2a"  # the hussar's horse, mane, pelisse and cap
HAIR = DC["hair"]
LIFT = 1.6  # the horse's body and head ride this high above its planted hooves (a walking step)

BODY = ("M36.6 31.4 C38.2 25.6 41.6 18.6 47.2 15.2 L51.4 21.6 L49.6 26.4 C48.8 30.0 48.0 33.4 47.0 37.2 "
        "C47.4 41.4 45.6 45.0 42.0 46.2 C38.0 47.6 30.0 48.0 24.0 46.2 C21.0 45.4 19.0 46.4 16.0 46.2 "
        "C11.6 45.4 10.2 40.0 11.8 35.6 C13.2 32.0 16.6 30.8 20.0 31.0 C25.0 31.4 31.0 34.2 36.6 31.4 Z")
HEAD = ("M47.2 16.2 Q49.4 14.4 51.8 16.6 L56.8 24.6 Q58.9 26.9 58.3 29.0 Q57.4 31.2 55.2 30.6 L53.4 28.9 "
        "Q51.6 29.2 50.0 27.8 Q47.2 25.0 47.4 20.4 Z")
TAIL = ("M13.6 33.8 C8.0 32.6 5.2 37.6 6.2 43.6 C6.8 48.4 5.2 51.6 3.2 54.6 C8.2 54.8 11.4 50.4 11.2 45.4 "
        "C11.0 41.4 11.8 39.2 14.4 38.2 Z")
MANE = ("M47.4 14.8 C42.0 17.2 38.0 24.0 36.2 31.2 L39.4 32.0 Q39.2 29.0 41.6 28.4 Q41.0 25.6 43.6 24.6 "
        "Q43.4 21.8 46.0 20.8 Q46.4 18.4 48.8 17.6 Z")
# joints as (x, y, width): top (inside the body), knee or hock, mid cannon, fetlock, pastern end
NEAR_FORE = [(42.0, 40.6, 5.6), (48.4, 47.2, 3.5), (48.0, 50.4, 2.1), (46.8, 53.0, 2.9), (45.6, 54.4, 2.4)]
FAR_FORE = [(39.4, 41.6, 5.0), (37.2, 48.8, 3.4), (36.5, 52.2, 2.1), (36.0, 54.8, 2.9), (36.5, 56.0, 2.5)]
NEAR_HIND = [(18.2, 39.6, 7.8), (12.4, 48.4, 3.7), (13.0, 52.0, 2.2), (13.8, 54.8, 3.0), (14.6, 56.0, 2.6)]
FAR_HIND = [(22.0, 40.6, 6.4), (21.6, 48.4, 3.5), (23.2, 51.8, 2.2), (24.6, 54.8, 2.9), (25.4, 56.0, 2.5)]


def limb(p: FigurePainter, pts: list, i0: int = 0) -> np.ndarray:
    sd: np.ndarray | None = None
    for i in range(i0, len(pts) - 1):
        (x0, y0, w0), (x1, y1, w1) = pts[i], pts[i + 1]
        dx, dy = x1 - x0, y1 - y0
        n = math.hypot(dx, dy)
        nx, ny = -dy / n, dx / n
        q = p.poly([(x0 + nx * w0 / 2, y0 + ny * w0 / 2), (x1 + nx * w1 / 2, y1 + ny * w1 / 2),
                    (x1 - nx * w1 / 2, y1 - ny * w1 / 2), (x0 - nx * w0 / 2, y0 - ny * w0 / 2)])
        for s in (q, p.circle(x0, y0, w0 / 2), p.circle(x1, y1, w1 / 2)):
            sd = s if sd is None else np.minimum(sd, s)
    assert sd is not None
    return sd


def hoof(p: FigurePainter, pts: list, col: str, planted: bool = True) -> None:
    (x0, y0, _), (x1, y1, _) = pts[-2], pts[-1]
    if planted:
        p.fill(p.poly([(x1 - 1.5, y1 - 0.4), (x1 + 1.3, y1 - 0.6), (x1 + 2.5, 58.0), (x1 - 1.7, 58.0)]), col)
        return
    dx, dy = x1 - x0, y1 - y0
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    nx, ny = -uy, ux

    def at(a: float, b: float) -> tuple[float, float]:
        return (x1 + ux * a + nx * b, y1 + uy * a + ny * b)
    p.fill(p.poly([at(-0.4, -1.4), at(-0.4, 1.4), at(2.4, 1.9), at(2.4, -2.3)]), col)


def horse(p: FigurePainter, coat: str, hair: str, d: int, points: str | None = None, hoofc: str = "#7d7163", dapple: bool = False,
          chanfron: bool = False, blaze: bool = False, sock: bool = False) -> None:
    """Walking horse in side view facing right, ground at y 58. points: colour of the lower legs and muzzle."""
    far = mix_hex(coat, BLACK, 0.3)
    shade = mix_hex(coat, BLACK, 0.2)
    lite = mix_hex(coat, WHITE, 0.14)
    low = points or coat
    lowfar = mix_hex(low, BLACK, 0.3)
    # far legs
    for pts, planted in ((FAR_HIND, True), (FAR_FORE, True)):
        hoof(p, pts, hoofc, planted)
        p.fill(limb(p, pts), far)
        if points:
            p.fill(limb(p, pts, 1), lowfar, ink=False)
    with p.push(0.0, -LIFT):
        # tail
        p.fill(p.path(TAIL), tt(hair, 0.10, 0.18))
        if d > 1:
            p.line_path("M11.6 36.2 C8.4 37.4 8.2 42.0 8.8 45.4 C9.2 48.6 8.0 51.0 6.4 52.8", 0.7, BLACK, 0.4)
    # near legs
    hoof(p, NEAR_HIND, hoofc, True)
    p.fill(limb(p, NEAR_HIND), coat)
    hoof(p, NEAR_FORE, hoofc, False)
    p.fill(limb(p, NEAR_FORE), coat)
    with p.push(0.0, -LIFT):
        # far ear, body with neck
        p.fill(p.poly([(48.6, 16.0), (50.2, 11.8), (51.4, 16.8)]), far)
        body = p.path(BODY)
        p.fill(body, coat)
        with p.push(-1.0, -2.6):
            up = p.path(BODY)
        p.fill(np.maximum(body, -up), shade, ink=False)
        with p.push(1.6, 2.4):
            dn = p.path(BODY)
        if d > 1:
            p.fill(np.maximum(np.maximum(body, -dn), p.circle(24.0, 33.0, 14.0)), lite, ink=False)
        if dapple and d > 1:
            dc = mix_hex(coat, BLACK, 0.16)
            for (x, y, r) in ((15.6, 36.4, 1.5), (19.2, 38.6, 1.6), (15.4, 40.6, 1.4), (22.6, 36.2, 1.3), (19.4, 42.6, 1.3),
                              (42.0, 37.6, 1.5), (44.0, 41.0, 1.3), (40.4, 41.4, 1.2), (43.4, 33.4, 1.2)):
                p.fill(np.maximum(body, np.abs(p.circle(x, y, r) + 0.35) - 0.35), dc, ink=False, alpha=0.55)
    # near legs joined to the body: cover the seam, then the lower leg colour
    for pts in (NEAR_HIND, NEAR_FORE):
        p.fill(np.maximum(limb(p, pts[:2]), p.circle(pts[0][0], pts[0][1], pts[0][2] * 0.95) ), coat, ink=False)
        p.fill(limb(p, pts[:2]), coat, ink=False)
        if points:
            p.fill(limb(p, pts, 1), low, ink=False)
        elif sock and pts is NEAR_HIND:
            p.fill(limb(p, pts, 2), "#eee6d6", ink=False)
    with p.push(0.0, -LIFT):
        if d > 1:
            # muscle hints: haunch, stifle, shoulder, elbow
            p.line_path("M21.0 33.4 C24.4 36.6 24.2 41.6 20.6 44.6", 0.8, BLACK, 0.38)
            p.line_path("M38.6 33.0 C37.4 36.4 38.4 40.6 41.6 42.6", 0.8, BLACK, 0.38)
            p.line_path("M47.0 36.6 C45.8 37.8 44.4 38.2 43.2 38.0", 0.7, BLACK, 0.32)
            # joints: a short crease at knee and hock
        # mane on the near side of the neck
        p.fill(p.path(MANE), tt(hair, 0.10, 0.16))
        # head
        head = p.path(HEAD)
        p.fill(head, coat)
        with p.push(-1.2, -1.6):
            hu = p.path(HEAD)
        p.fill(np.maximum(head, -hu), shade, ink=False)
        if points:
            p.fill(np.maximum(head, -p.circle(51.0, 21.6, 7.4)), mix_hex(points, coat, 0.25), ink=False)
        if blaze and d > 1:
            p.fill(np.maximum(head, np.abs(p.seg(52.0, 17.6, 57.2, 26.0, 1.3))), "#f0e8d8", ink=False)
        # near ear, forelock
        p.fill(p.poly([(47.0, 16.6), (47.6, 11.4), (50.0, 15.4)]), coat)
        p.fill(p.path("M47.6 15.2 Q50.6 15.2 52.4 19.4 Q50.2 18.4 48.2 18.8 Z"), hair, ow=None if d < 2 else 1.2)
        if d > 1:
            p.fill(p.ell(52.3, 21.4, 1.05, 1.2), "#17110d", ink=False)
            p.dot(52.6, 21.0, 0.35, "#ffffff")
            p.fill(p.ell(57.2, 27.6, 0.55, 0.85), "#17110d", ink=False)
            p.line_path("M55.0 29.4 Q56.6 29.6 57.8 28.9", 0.6, "#17110d")
            p.line_path("M50.0 27.4 Q48.8 25.0 49.4 22.4", 0.7, BLACK, 0.35)
        if chanfron:
            p.fill(p.path("M49.6 16.4 Q51.2 15.4 52.6 17.2 L58.0 25.8 Q58.6 27.4 57.2 27.6 L54.6 25.6 L50.6 21.8 Q49.2 19.6 49.6 16.4 Z"),
                   tt(DC["steel"], 0.12, 0.2), ow=None if d < 2 else 1.2)
            if d > 1:
                p.fill(p.ell(52.3, 21.4, 0.9, 1.0), "#17110d", ink=False)
                p.fill(p.circle(51.2, 17.6, 0.9), DC["gold"], ow=0.8)


def bridle(p: FigurePainter, d: int, col: str | None = None) -> None:
    col = col or DC["dwood"]
    if d > 1:
        p.ln(49.4, 18.6, 55.2, 29.2, 0.8, col, 0.95)       # cheek strap
        p.ln(53.8, 29.6, 56.8, 25.0, 0.8, col, 0.95)       # noseband
        p.ln(49.4, 18.6, 51.6, 17.2, 0.8, col, 0.95)       # browband
        p.fill(p.circle(55.4, 29.5, 0.8), DC["gold"], ow=0.7)


def reins(p: FigurePainter, d: int, hx: float, hy: float, col: str | None = None) -> None:
    if d > 1:
        p.line_path(f"M{hx} {hy} Q{(hx + 55.4) / 2} {max(hy, 29.5) + 3.4} 55.4 29.6", 0.85, col or DC["dwood"], 0.95)
    else:
        p.ln(hx, hy, 55.4, 29.6, 1.0, col or DC["dwood"], 0.9)


def girth(p: FigurePainter, d: int, x: float = 35.4) -> None:
    if d > 1:
        p.ln(x, 33.0, x + 0.6, 47.2, 1.3, DC["dwood"], 0.9)


# ---------------------------------------------------------------- the knight
def fig_knights(p: FigurePainter, d: int) -> None:
    horse(p, "#9c5a30", "#2a1e17", d, hoofc="#3a2c22", chanfron=True, sock=True)
    with p.push(0.0, -LIFT):
        _fig_knights_rest(p, d)


def _fig_knights_rest(p: FigurePainter, d: int) -> None:
    bridle(p, 1)
    # caparison: livery cloth over barrel, chest and rump, dagged hem, legs and tail showing
    hem = [(47.4, 46.6), (45.0, 49.4), (42.4, 47.2), (39.6, 50.2), (36.6, 47.8), (33.6, 50.6), (30.6, 48.0), (27.6, 50.6),
           (24.6, 48.0), (21.6, 50.6), (18.6, 48.0), (15.6, 50.2), (12.8, 47.4), (10.6, 48.6)]
    cap = ("M37.4 30.4 C39.4 31.2 44.6 33.6 47.9 36.8 " + " ".join(f"L{x} {y}" for x, y in hem) +
           " C9.4 43.0 9.6 37.6 11.2 34.8 C13.0 31.2 16.6 30.2 20.0 30.4 C25.0 30.8 31.0 33.6 37.4 30.4 Z")
    capsd = p.path(cap)
    p.fill(capsd, COUNTRY)
    with p.push(-1.2, -3.0):
        cu = p.path(cap)
    p.fill(np.maximum(capsd, -cu), Tint(shade=0.26), ink=False)
    if d > 1:
        p.line_path("M" + " L".join(f"{x} {y - 1.9}" for x, y in hem[:-1]), 0.9, DC["gold"])
        p.line_path("M38.0 31.6 C40.4 32.6 44.4 34.6 46.8 37.2", 0.9, DC["gold"])
        # cross on the rump
        p.fill(p.rect(17.0, 35.2, 19.6, 44.2, 0.2), DC["vellum"])
        p.fill(p.rect(13.8, 38.4, 22.8, 41.0, 0.2), DC["vellum"])
        p.fill(p.rect(17.2, 38.6, 19.4, 40.8, 0.0), DC["vellum"], ink=False)
        # fold lines in the cloth
        p.line_path("M41.6 36.0 C41.0 40.0 41.4 43.4 42.2 46.4", 0.7, BLACK, 0.3)
        p.line_path("M25.6 35.6 C25.0 40.0 25.0 44.0 24.6 47.2", 0.7, BLACK, 0.3)
    # the lifted knee pushes out from under the cloth
    with p.push(0.0, LIFT):
        p.fill(limb(p, NEAR_FORE, 1), "#9c5a30")
        p.fill(limb(p, [(45.4, 45.4, 4.0), NEAR_FORE[1]]), "#9c5a30", ink=False)
        hoof(p, NEAR_FORE, "#3a2c22", False)
    # saddle cantle and bow
    p.fill(p.path("M24.0 33.6 Q23.4 29.6 26.0 29.0 L27.2 33.8 Z"), tt(DC["leather"]))
    p.fill(p.path("M35.4 33.4 Q36.4 29.4 38.4 29.6 L38.2 33.6 Z"), tt(DC["leather"]))
    # rider leg
    p.dl(31.0, 33.0, 33.6, 40.5, 4.4, DC["steel"])
    p.dl(33.6, 40.5, 32.0, 46.0, 3.4, DC["steel"])
    p.fill(p.ell(33.2, 46.6, 2.6, 1.4), DC["shoe"])
    reins(p, d, 38.8, 29.4)
    # body, shield, helm, plume
    p.fill(p.poly([(26.5, 19.5), (35.5, 19.5), (36.5, 33.5), (25.5, 33.5)]), tt(COUNTRY))
    p.fill(p.path("M22.8 22.5 L31.2 22.5 L31.2 29 Q31.2 34.6 27 37 Q22.8 34.6 22.8 29 Z"), tt(DC["vellum"], 0.05, 0.16))
    p.fill(p.rect(25.8, 22.6, 28.2, 36.0, 0.0), COUNTRY, ink=False)
    p.fill(p.rect(22.9, 26.6, 31.1, 29.0, 0.0), COUNTRY, ink=False)
    p.fill(p.path("M27.4 9.6 Q31.5 6.8 35.6 9.6 L35.8 19.6 L27.2 19.6 Z"), tt(DC["steel"]))
    p.ln(30.4, 13.6, 35.6, 13.6, 1.2)
    p.fill(p.path("M28 8.8 Q23.6 2.6 17.8 5.2 Q23.2 6.6 27.4 10.6 Z"), COUNTRY)
    if d > 1:
        for (x, y) in ((33.6, 16.4), (34.8, 16.4), (33.6, 17.6), (34.8, 17.6)):
            p.dot(x, y, 0.45)
        p.hl(28.8, 11.0, 28.6, 18.0, 1.0)
    # rein arm: no weapon, the hand low on the reins
    p.dl(34.5, 22.0, 38.2, 28.8, 3.6, DC["steel"])
    p.fill(p.circle(38.8, 29.4, 2.0), "#9aa3ae")


def saddle_cloth(p: FigurePainter, d: int, x0: float = 22.8, x1: float = 38.2, y0: float = 32.4, y1: float = 41.6) -> None:
    p.fill(p.poly([(x0 + 0.8, y0), (x1 - 0.8, y0), (x1, y1), (x0, y1)]), tt(COUNTRY))
    if d > 1:
        p.ln(x0 + 0.4, y1 - 1.0, x1 - 0.4, y1 - 1.0, 0.9, DC["gold"])


def feather(p: FigurePainter, x: float, y: float, ang: float, ln: float, w: float, col: object) -> None:
    ca, sa = math.cos(ang), math.sin(ang)
    nx, ny = -sa, ca
    pts = [(x, y), (x + ca * ln * 0.5 + nx * w, y + sa * ln * 0.5 + ny * w), (x + ca * ln, y + sa * ln),
           (x + ca * ln * 0.5 - nx * w, y + sa * ln * 0.5 - ny * w)]
    p.fill(p.poly(pts), col)


# ---------------------------------------------------------------- the lancer
def fig_lancers(p: FigurePainter, d: int) -> None:
    horse(p, "#cfcbc2", "#77726a", d, points="#8f8a82", hoofc="#3a3632", dapple=True)
    with p.push(0.0, -LIFT):
        _fig_lancers_rest(p, d)


def _fig_lancers_rest(p: FigurePainter, d: int) -> None:
    c = COUNTRY
    bridle(p, d)
    girth(p, d)
    saddle_cloth(p, d)
    p.dl(31.0, 33.0, 33.6, 40.5, 4.4, DC["steel"])
    p.dl(33.6, 40.5, 32.0, 46.0, 3.4, DC["boot"])
    p.fill(p.ell(33.2, 46.6, 2.6, 1.4), DC["shoe"])
    reins(p, d, 37.0, 30.6)
    p.fill(p.poly([(26.5, 19.5), (35.5, 19.5), (36.5, 33.5), (25.5, 33.5)]), tt(c))
    p.fill(p.poly([(27.2, 20.2), (35.0, 20.2), (35.6, 28.8), (31.2, 31.0), (26.8, 28.8)]), tt(DC["steel"]))
    if d > 1:
        p.ln(31.1, 20.8, 31.1, 30.0, 0.7, WHITE, 0.5)
    p.fill(p.path("M24.6 12.8 Q22.0 4.0 15.0 3.6 Q19.0 6.6 20.6 11.0 Q22.0 12.6 24.6 12.8 Z"), tt(LACE, 0.0, 0.16))
    p.fill(p.circle(32.4, 15.4, 3.8), tt(DC["skin"], 0.08, 0.12))
    p.fill(p.path("M25 15.4 Q26.6 8.4 33.6 9.4 Q37.4 10.4 36.8 13.4 L33 12.8 Q29.6 13.2 27.4 16.4 Z"), tt(DC["steel"]))
    p.fill(p.path("M27.6 10.6 Q30.6 5.4 35.2 9.6 Z"), tt(DC["steel"]))
    if d > 1:
        p.dot(34.4, 15.2, 0.55)
        p.fill(p.rect(27.0, 13.6, 29.0, 19.0, 0.6), tt(DC["steel"]), ow=1.0)
    # the lance couched under the arm, passing the near side of the horse's neck, a pennon in the country's colour
    p.dl(12.0, 33.4, 62.4, 13.6, 2.2, DC["wood"])
    if d > 1:
        p.fill(p.poly([(36.0, 23.6), (40.6, 21.8), (40.8, 25.0), (37.4, 26.2)]), tt(DC["steel"]), ow=1.0)
    p.fill(p.poly([(50.0, 18.0), (62.4, 13.6), (59.4, 20.4), (56.4, 18.2), (53.2, 22.6)]), tt(c))
    p.fill(p.poly([(62.8, 13.4), (59.4, 13.8), (61.6, 10.8)]), DC["steel"])
    p.dl(34.4, 22.0, 38.6, 24.4, 3.6, DC["steel"])
    p.fill(p.circle(38.8, 24.0, 1.9), DC["leather"])


# ---------------------------------------------------------------- the hussar
def fig_hussars(p: FigurePainter, d: int) -> None:
    horse(p, DUN, MANE_C, d, points="#33271f")
    with p.push(0.0, -LIFT):
        _fig_hussars_rest(p, d)


def _fig_hussars_rest(p: FigurePainter, d: int) -> None:
    c = COUNTRY
    bridle(p, d)
    girth(p, d)
    # pointed shabraque in the livery colour
    p.fill(p.poly([(23.0, 32.2), (38.0, 32.2), (38.6, 40.4), (27.0, 41.2), (18.6, 46.0), (21.6, 37.6)]), tt(c, 0.1, 0.3))
    if d > 1:
        p.line_path("M20.4 44.0 L27.2 40.0 L37.8 39.2", 0.9, DC["gold"])
    # leopard-skin pelisse hanging behind the back from the far shoulder
    p.fill(p.path("M28.4 19.2 Q21.0 20.4 19.4 28.6 Q18.8 33.8 21.2 37.8 L27.6 35.6 Z"), tt(LEO, 0.1, 0.18))
    if d > 1:
        for (sx, sy) in ((23.6, 23.4), (21.6, 27.2), (24.8, 28.0), (21.4, 31.6), (24.6, 32.6), (22.8, 35.4), (26.2, 24.6)):
            p.dot(sx, sy, 0.85, "#3a2410")
        p.line_path("M20.6 30.0 Q20.4 34.0 22.0 36.6 L26.8 35.0", 1.2, "#f6eeda")
    p.dl(31.0, 33.0, 33.8, 40.0, 4.2, Tint(shade=0.3))
    p.dl(33.8, 40.0, 32.4, 46.0, 3.4, DC["boot"])
    p.fill(p.ell(33.6, 46.6, 2.6, 1.4), DC["shoe"])
    reins(p, d, 38.0, 31.4)
    # dolman with gold frogging and a gold sash
    p.fill(p.poly([(26.5, 19.5), (35.5, 19.5), (36.5, 33.5), (25.5, 33.5)]), tt(c))
    if d > 1:
        for y in (23.2, 25.6, 28.0):
            p.ln(29.6, y, 35.2, y, 0.9, DC["gold"], 1.0)
            p.dot(29.6, y, 0.7, DC["gold"])
    p.fill(p.rect(25.4, 30.4, 36.6, 33.0, 0.5), DC["gold"], ow=1.0 if d > 1 else None)
    p.fill(p.poly([(25.2, 18.6), (35.6, 19.0), (35.8, 21.4), (25.0, 22.4)]), LEO)
    if d > 1:
        p.dot(27.4, 20.4, 0.7, "#3a2410")
        p.dot(30.6, 20.6, 0.7, "#3a2410")
        p.dot(33.6, 20.2, 0.7, "#3a2410")
    p.fill(p.circle(32.4, 15.4, 3.8), tt(DC["skin"], 0.08, 0.12))
    if d > 1:
        p.dot(34.5, 14.9, 0.55)
        p.fill(p.path("M33.4 16.8 Q35.6 16.0 37.2 18.6 Q35.2 17.8 33.4 18.0 Z"), HAIR, ink=False)
    # kalpak: livery bag falling behind, fur cap, short plume
    p.fill(p.path("M30.0 5.6 Q25.4 6.2 24.4 12.8 L27.6 12.4 Q28.0 8.8 31.4 7.4 Z"), c)
    if d > 1:
        p.fill(p.circle(25.8, 13.4, 1.1), DC["gold"], ow=0.9)
    feather(p, 35.0, 6.4, -1.32, 5.6, 1.5, tt(LACE, 0.0, 0.16))
    p.fill(p.path("M27.8 13.4 Q27.2 5.4 32.4 5.0 Q37.6 5.2 37.2 12.8 Q32.6 11.2 27.8 13.4 Z"), tt(FUR, 0.12, 0.3))
    if d > 1:
        for (fx, fy) in ((29.6, 8.6), (32.0, 7.0), (34.6, 8.2), (31.0, 10.2), (35.0, 10.6)):
            p.ln(fx, fy, fx + 0.7, fy + 1.2, 0.7, "#8a6a4a", 0.9)
    # sword arm: the upper arm down, the forearm forward, the fist at the hip; the sabre blade up and forward
    p.dl(34.0, 22.4, 35.2, 27.8, 3.6, tt(c))
    p.fill(p.path("M41.2 28.1 Q46.6 22.0 47.2 11.6 Q43.4 20.8 39.3 26.2 Z"), tt(DC["steel"], 0.2, 0.1))
    p.dl(38.6, 25.9, 41.9, 28.6, 1.6, DC["gold"])
    p.dl(38.4, 30.0, 39.2, 28.8, 1.5, DC["gold"])
    p.dl(35.2, 27.8, 38.8, 28.4, 3.4, tt(c))
    if d > 1:
        p.ln(37.0, 26.9, 36.8, 29.8, 0.8, DC["gold"], 1.0)
        p.line_path("M41.2 25.6 Q44.6 20.6 46.2 15.0", 0.5, WHITE, 0.8)
    p.fill(p.circle(39.4, 28.4, 1.9), DC["skin"])


# ---------------------------------------------------------------- the far-zoom signs (24 px box, white)
def sign_horse(p: FigurePainter) -> None:
    p.fill(p.path("M5.2 22.6 L6.2 17.2 C6.4 13.2 8.2 10 10.8 7.6 L11.2 2.6 L13.8 5.4 L15.8 3.2 L16.6 6.4 C19.2 8.2 21 10.8 "
                  "21.8 13.6 C22.2 15.2 20.8 16.6 19.2 15.8 L15.8 14 C14.6 14.8 14.4 16.2 15.4 17.8 L18.4 22.6 Z"), WHITE, ink=False)
    p.cut(p.circle(15.6, 9.0, 1.2))


def sign_lance(p: FigurePainter) -> None:
    # the horse head with a lance and pennon across it
    with p.push(-3.6, 4.0, 0.84):
        sign_horse(p)
    p.cut(p.seg(20.4, 23.0, 20.4, 3.0, 4.6))
    p.fill(p.seg(20.4, 23.0, 20.4, 4.0, 2.0), WHITE, ink=False)
    p.fill(p.poly([(20.4, 0.4), (22.4, 4.6), (18.4, 4.6)]), WHITE, ink=False)
    p.fill(p.poly([(19.4, 5.0), (8.0, 5.6), (11.4, 8.0), (7.4, 10.4), (19.4, 10.0)]), WHITE, ink=False)  # the swallow-tailed pennon


def sign_sabre(p: FigurePainter) -> None:
    # the horse head with a sabre raised across its chest: the blade up and forward, the hilt low
    with p.push(-4.2, -2.2, 0.84):
        sign_horse(p)
    blade = p.polyline("M9.4 19.6 Q17.0 17.4 21.8 4.8", 2.4)
    guard = p.seg(6.4, 17.6, 12.4, 21.6, 2.2)
    p.cut(np.minimum(np.minimum(blade, guard), p.seg(9.4, 19.6, 5.4, 22.6, 2.8)) - 1.5 * p._tf[2])
    p.fill(blade, WHITE, ink=False)
    p.fill(guard, WHITE, ink=False)
    p.fill(p.seg(9.4, 19.6, 5.2, 22.8, 2.8), WHITE, ink=False)  # the grip
