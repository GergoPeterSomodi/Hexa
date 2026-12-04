#!/usr/bin/env python3
"""Check-only art test for the map atlases (docs/design/map/map-art-standard.md, section 12).

It reads every map atlas under godot/assets/tiles (the full set of each season, and the half set in tiles/half) and
measures the numbers the standard can measure from the picture and its .import file:

- density: texels per map px, from the draw scale of the atlas's layer in TileMapView (`draw` in ATLASES: 1.0 for flat
  pictures, 0.5 for trees and relief, whose masters are 2x; the half set's layers are drawn at 2x more), so the full
  set gives 1.0 or 2.0 and the half set 0.5 or 1.0; the target is 2.0 for the standing things and the ground (section 1),
  1.0 for the flat detail (coast, shade, marks) and 1.0 for every half picture (the half row of section 1);
- partial-alpha edge share of the silhouette, at least 25 % for the standing things (section 12);
- ink on the outer ring (section 3): the share of ring pixels within 40 (RGB) of INK or the green rim, median over the
  sprites. Gated for trees and relief (always inked); printed only for the pieces (flat pieces have no ink, and no
  manifest tags the standing ones yet). The ink WIDTH is not measured;
- saturation caps (section 5): ground p95 <= 0.55, standing things p95 <= 0.65; ground value p50 in 0.55 to 0.85;
- mipmaps on for every map atlas (`mipmaps/generate=true` in its .import, section 7), off for every UI kit picture;
- page size at most 4,096 px a side (section 2).

Only NEW breaches fail. The breaches found on the atlases as they are today are listed in known_breaches.txt (one
"kind/name: rule" key per line); a breach whose key is in that list is reported but does not fail the run. A key that
no longer breaches is reported as "fixed: remove it" (it does not fail either). Remove a line when its breach is fixed.

Usage (run from the repository root, with the hexa venv that has pygame and numpy):
    python tools/art_check/check_map_art.py              # print every breach; exit 1 only on a new one
    python tools/art_check/check_map_art.py --all        # also print the measured table
    python tools/art_check/check_map_art.py --write-known  # rewrite known_breaches.txt from today's breaches
"""

import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

os.environ.setdefault("SDL_VIDEODRIVER", "dummy")

import numpy as np  # noqa: E402
import pygame  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TILES = ROOT / "godot" / "assets" / "tiles"
UI_KIT = ROOT / "godot" / "assets" / "ui"
KNOWN = Path(__file__).resolve().with_name("known_breaches.txt")

SEASONS = ["autumn", "spring", "summer", "winter_frost", "winter_mild", "winter_snow"]
INK = np.array([52, 44, 46], dtype=float)
GREEN_RIM = np.array([38, 60, 38], dtype=float)
INK_TOLERANCE = 40.0  # RGB distance from INK or the green rim for a ring pixel to count as ink
INK_SHARE_MIN = 0.5
EDGE_SHARE_MIN = 0.25
SAT_OBJECT_MAX = 0.65
SAT_GROUND_MAX = 0.55
VALUE_GROUND_RANGE = (0.55, 0.85)
PAGE_MAX = 4096

# name -> (is standing thing, density target in texels per map px at full quality, ink rule, saturation cap)
#   ink rule: "gate" (the outer ring is INK or the green rim: a breach below 50 % of the ring; trees and relief are
#   standing things, always inked), "info" (measured and printed, not gated: the pieces atlas holds flat pieces with
#   no ink, and no manifest tags the standing ones yet), or "" (no rule: flat ground and marks).
#   draw: the layer scale of the atlas at full quality (TileMapView._scale_for: 0.5 for trees and relief, whose
#   TileSets have 2x cells; 1.0 for the rest). Density = 1 / draw, and the half set's layers are drawn at 2x more.
ATLASES = {
    "ground": {"standing": False, "density": 2.0, "draw": 1.0, "ink": "", "sat": SAT_GROUND_MAX, "ground": True},
    "shade": {"standing": False, "density": 1.0, "draw": 1.0, "ink": "", "sat": None, "ground": False},
    "coast_0": {"standing": False, "density": 1.0, "draw": 1.0, "ink": "", "sat": None, "ground": False},
    "coast_1": {"standing": False, "density": 1.0, "draw": 1.0, "ink": "", "sat": None, "ground": False},
    "marks": {"standing": False, "density": 1.0, "draw": 1.0, "ink": "", "sat": None, "ground": False},
    "trees": {"standing": True, "density": 2.0, "draw": 0.5, "ink": "gate", "sat": SAT_OBJECT_MAX, "ground": False},
    "relief": {"standing": True, "density": 2.0, "draw": 0.5, "ink": "gate", "sat": SAT_OBJECT_MAX, "ground": False},
    "pieces_0": {"standing": True, "density": 2.0, "draw": 1.0, "ink": "info", "sat": SAT_OBJECT_MAX, "ground": False},
    "pieces_1": {"standing": True, "density": 2.0, "draw": 1.0, "ink": "info", "sat": SAT_OBJECT_MAX, "ground": False},
    "pieces_2": {"standing": True, "density": 2.0, "draw": 1.0, "ink": "info", "sat": SAT_OBJECT_MAX, "ground": False},
}
HALF_DENSITY_TARGET = 1.0


def density_of(name: str, half: bool) -> float:
    """Texels per map px of one atlas as drawn: 1 / (layer scale). The half set's layers are drawn at 2x."""
    return 1.0 / (ATLASES[name]["draw"] * (2.0 if half else 1.0))


def load_rgba(path: Path) -> np.ndarray:
    surface = pygame.image.load(str(path))
    return np.frombuffer(pygame.image.tobytes(surface, "RGBA"), dtype=np.uint8).reshape(
        surface.get_height(), surface.get_width(), 4)


def saturation_value(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    f = rgb.astype(np.float32) / 255.0
    top = f.max(axis=-1)
    bottom = f.min(axis=-1)
    sat = np.where(top > 0, (top - bottom) / np.maximum(top, 1e-9), 0.0)
    return sat, top


def touches(mask: np.ndarray) -> np.ndarray:
    """Pixels with a 4-neighbour inside mask (a False border outside the picture)."""
    padded = np.pad(mask, 1, constant_values=False)
    return padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]


def sprite_rects(season_dir: Path, half: bool) -> dict[str, list[tuple[int, int, int, int]]]:
    """Each tile's (x, y, w, h) on its atlas, from the season's index.json: origin = at * (region + separation)."""
    index = json.loads((season_dir / "index.json").read_text(encoding="utf-8"))
    scale = 0.5 if half else 1.0
    out: dict[str, list[tuple[int, int, int, int]]] = {}
    for source in index["sources"]:
        rw, rh = source["region"]
        sep = source["separation"]
        rects = []
        for tile in source["tiles"]:
            col, row = tile["at"]
            rects.append((round(col * (rw + sep) * scale), round(row * (rh + sep) * scale),
                          round(rw * scale), round(rh * scale)))
        out[source["name"]] = rects
    return out


def measure(rgba: np.ndarray, rects: list[tuple[int, int, int, int]], rules: dict, density: float) -> dict:
    """The measured numbers of one atlas: per sprite (the median over the sprites), and the colour statistics
    of all its solid pixels. Pixels of a sprite that is empty are skipped."""
    height, width = rgba.shape[:2]
    out = {"width": width, "height": height, "page_ok": max(width, height) <= PAGE_MAX,
           "density": density, "sprites": 0}
    edge_shares: list[float] = []
    ink_shares: list[float] = []
    sat_hist = np.zeros(1001, dtype=np.int64)
    value_hist = np.zeros(1001, dtype=np.int64)
    for x, y, w, h in rects:
        if w <= 0 or h <= 0 or x + w > width or y + h > height:
            continue
        crop = rgba[y:y + h, x:x + w]
        alpha = crop[..., 3]
        silhouette = alpha > 8
        if not silhouette.any():
            continue
        out["sprites"] += 1
        edge_shares.append(float((silhouette & (alpha < 247)).sum()) / float(silhouette.sum()))
        solid = alpha >= 247
        if solid.any():
            sat, value = saturation_value(crop[..., :3][solid])
            sat_hist += np.bincount(np.round(sat * 1000).astype(np.int64), minlength=1001)[:1001]
            value_hist += np.bincount(np.round(value * 1000).astype(np.int64), minlength=1001)[:1001]
        if rules["ink"]:
            ring = (alpha >= 128) & touches(~silhouette)
            if ring.any():
                colours = crop[..., :3][ring].astype(float)
                near = np.minimum(np.linalg.norm(colours - INK, axis=-1), np.linalg.norm(colours - GREEN_RIM, axis=-1))
                ink_shares.append(float((near <= INK_TOLERANCE).mean()))
    out["edge_share"] = float(np.median(edge_shares)) if edge_shares else 0.0
    out["ink_share"] = float(np.median(ink_shares)) if ink_shares else 0.0
    out["sat_p95"] = hist_percentile(sat_hist, 95)
    out["value_p50"] = hist_percentile(value_hist, 50)
    return out


def hist_percentile(hist: np.ndarray, pct: float) -> float:
    total = int(hist.sum())
    if total == 0:
        return 0.0
    index = int(np.searchsorted(np.cumsum(hist), total * pct / 100.0))
    return index / 1000.0


def breaches(name: str, kind: str, m: dict) -> list[tuple[str, str]]:
    """The rules one picture breaks, as (rule, measured detail). The rule text is the key in known_breaches.txt, so it
    holds no measured number; the detail is printed only."""
    rules = ATLASES[name]
    found = []
    if not m["page_ok"]:
        found.append(("page size over 4096", f"{m['width']}x{m['height']}"))
    target = HALF_DENSITY_TARGET if kind == "half" else rules["density"]
    if m["density"] < target:
        found.append((f"density below {target:.1f} texel per map px", f"{m['density']:.1f}"))
    if rules["standing"] and m["edge_share"] < EDGE_SHARE_MIN:
        found.append((f"partial-alpha edge share below {EDGE_SHARE_MIN}", f"{m['edge_share']:.2f}"))
    if rules["ink"] == "gate" and m["ink_share"] < INK_SHARE_MIN:
        found.append((f"outer ring ink share below {INK_SHARE_MIN}", f"{m['ink_share']:.2f}"))
    if rules["sat"] is not None and m["sat_p95"] > rules["sat"]:
        found.append((f"saturation p95 above {rules['sat']:.2f}", f"{m['sat_p95']:.2f}"))
    if rules["ground"] and not (VALUE_GROUND_RANGE[0] <= m["value_p50"] <= VALUE_GROUND_RANGE[1]):
        found.append(("ground value p50 outside 0.55 to 0.85", f"{m['value_p50']:.2f}"))
    return found


def mipmaps_on(import_path: Path) -> bool:
    text = import_path.read_text(encoding="utf-8")
    return "mipmaps/generate=true" in text


def collect() -> tuple[list[str], list[dict], dict[str, list[str]]]:
    """Returns (breach keys, one row per measured picture, the measured detail of each key by season)."""
    keys: list[str] = []
    details: dict[str, list[str]] = {}
    rows: list[dict] = []
    seen: set[str] = set()
    for kind, base in (("full", TILES), ("half", TILES / "half")):
        for season in SEASONS:
            folder = base / season
            rects = sprite_rects(TILES / season, kind == "half")
            for name, rules in ATLASES.items():
                path = folder / f"{name}.png"
                if not path.exists():
                    keys.append(f"{kind}/{name}: missing in {season}")
                    continue
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                if digest not in seen:
                    seen.add(digest)
                    m = measure(load_rgba(path), rects.get(name, []), rules, density_of(name, kind == "half"))
                    rows.append({"kind": kind, "name": name, "season": season, **m})
                    for rule, detail in breaches(name, kind, m):
                        key = f"{kind}/{name}: {rule}"
                        keys.append(key)
                        details.setdefault(key, []).append(f"{season} {detail}")
                if not mipmaps_on(Path(str(path) + ".import")):
                    keys.append(f"{kind}/{name}: mipmaps off (.import)")
                    details.setdefault(f"{kind}/{name}: mipmaps off (.import)", []).append(season)
    for path in sorted(UI_KIT.rglob("*.png")):
        import_path = Path(str(path) + ".import")
        if import_path.exists() and mipmaps_on(import_path):
            keys.append(f"ui/{path.name}: mipmaps on (UI kit must stay off)")
    return sorted(set(keys)), rows, details


def known() -> set[str]:
    if not KNOWN.exists():
        return set()
    return {line.strip() for line in KNOWN.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.startswith("#")}


def print_table(rows: list[dict]) -> None:
    print(f"{'kind':5} {'name':9} {'season':12} {'px':>12} {'density':>7} {'edge':>5} {'ink':>5} {'sat95':>6} {'val50':>6}")
    for r in rows:
        dens = f"{r.get('density', 0):.1f}"
        edge = f"{r['edge_share']:.2f}" if "edge_share" in r else "-"
        ink = f"{r['ink_share']:.2f}" if "ink_share" in r else "-"
        sat = f"{r['sat_p95']:.2f}" if "sat_p95" in r else "-"
        val = f"{r['value_p50']:.2f}" if "value_p50" in r else "-"
        print(f"{r['kind']:5} {r['name']:9} {r['season']:12} {str(r['width']) + 'x' + str(r['height']):>12} "
              f"{dens:>7} {edge:>5} {ink:>5} {sat:>6} {val:>6}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--all", action="store_true", help="also print the measured table")
    parser.add_argument("--write-known", action="store_true", help="rewrite known_breaches.txt from today's breaches")
    args = parser.parse_args(argv)
    keys, rows, details = collect()
    if args.all:
        print_table(rows)
        print()
    if args.write_known:
        header = ["# Known breaches of map-art-standard section 12 on the atlases as they are (see check_map_art.py).",
                  "# One key per line; a key listed here is reported but does not fail. Remove a line when it is fixed."]
        KNOWN.write_text("\n".join(header + keys) + "\n", encoding="utf-8")
        print(f"wrote {len(keys)} known breaches to {KNOWN}")
        return 0
    old = known()
    new = [k for k in keys if k not in old]
    stale = sorted(old - set(keys))
    print(f"{len(rows)} pictures measured, {len(keys)} breaches ({len(keys) - len(new)} known, {len(new)} new)")
    for key in keys:
        seen = details.get(key, [])
        shown = f"  [{'; '.join(seen[:4])}{' ...' if len(seen) > 4 else ''}]" if seen else ""
        print(("NEW    " if key in new else "known  ") + key + shown)
    for key in stale:
        print("fixed  " + key + "  (remove it from known_breaches.txt)")
    if new:
        print("art test FAILED: new breaches above")
        return 1
    print("art test ok: no new breaches")
    return 0


if __name__ == "__main__":
    sys.exit(main())
