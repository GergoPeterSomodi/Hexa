"""The ground textures of the blended close map (docs/design/map/map-blend-spec.md 3.4 and 8.2, 8.4): turns the image model's
swatches (batch ground-1: grassland-1.png, farmland-1.png, ... one picture a cover) into eight seamless, evenly lit textures
the game loads as one Texture2DArray (godot/shell/mapview/ground_textures.gd).

Per swatch: crop to a square and resize to SIZE (1024); even out the brightness (a slow light slope is divided away); make it
seamless by a mirror blend of the edges (each border band is mixed with its own mirror image, so the two sides of every edge
are the same pixels); write the grain (stones and tufts high, hollows low) into the alpha channel, which the shader reads to
let grass creep between stones. With --detail (the default of the bake) the picture is not used for its colour: its fine
light is turned into a detail map centred on 1.0 (+/- DETAIL_AMP at the strongest) and multiplied into the cover's own flat
colour (FLAT, today's tiles colours), so the hue and the brightness of each cover are the tiles' and the picture gives grain.
Writes <cover>.png, manifest.json (a sha of every texture and the swatch it came from) and provenance.json (where the pictures
come from) into the output folder.

    python tools/map_bake/ground_tex.py --src C:/hxr/gemini/out/ground-1 --out godot/assets/map/ground --detail
    python tools/map_bake/ground_tex.py --check            # the manifest matches the files and every texture has a source entry

Needs numpy and pygame (no PIL). A cover without a swatch is skipped (the game then uses a flat colour for it).
"""
import argparse
import hashlib
import json
import os
import sys
from pathlib import Path

os.environ.setdefault("SDL_VIDEODRIVER", "dummy")
os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")

import numpy as np
import pygame

COVERS = ["farmland", "grassland", "woods", "marsh", "rock", "snow", "tundra", "sand"]  # MapTiles.COVERS order
SIZE = 1024
TEX_PX = 512                 # map px one texture spans (ground_blend.gdshader tex_px): two texels a map px at 1,024
DETAIL_AMP = 0.10            # --detail: the fine light moves a cover's colour by this share either way at the strongest
DETAIL_SIGMA = 120.0         # --detail: the fine light is the picture less a blur of size / DETAIL_SIGMA (about 8 px at 1,024)
CLEAN_RADIUS = 2            # --detail cleaning: dark strokes and pebble rings up to ~4 texels wide are closed out of the fine light
CLEAN_CLIP = 1.5            # --detail cleaning: no fine dip deeper than this many spreads (the dark outliers are clipped)
CLEAN_SIGMA = 1.0           # --detail cleaning: the fine light is low-passed by this (texels) so no hairline survives
BAND = 0.18                  # width of the mirror-blended border band, a share of the size
SEAM_LIMIT = 1.6             # edge difference over the usual difference of two neighbouring columns
# Today's baked summer ground colours (tools/worldmap/tileset_bake/flat_tiles.py), the target of --match-palette.
FLAT = {"farmland": (178, 198, 98), "grassland": (146, 186, 86), "woods": (112, 164, 78), "marsh": (128, 162, 98),
        "rock": (170, 156, 130), "snow": (172, 160, 138), "tundra": (150, 160, 112), "sand": (234, 216, 162)}
SOURCE = "Gemini image generation via Antigravity, batch ground-1"
DATE = "2026-12-04"
SCHEMA = "hexa-godot/ground-tex/1"
ROOT = Path(__file__).resolve().parents[2]


def load(path):
    """The picture as float RGB (h, w, 3) in 0..255, alpha dropped."""
    surf = pygame.image.load(str(path))
    return pygame.surfarray.array3d(surf).swapaxes(0, 1).astype(np.float64)


def square(img, size):
    """The middle square of the picture, resized to size x size."""
    h, w = img.shape[:2]
    s = min(h, w)
    y0, x0 = (h - s) // 2, (w - s) // 2
    crop = np.ascontiguousarray(img[y0:y0 + s, x0:x0 + s]).clip(0, 255).astype(np.uint8)
    if s == size:
        return crop.astype(np.float64)
    surf = pygame.surfarray.make_surface(crop.swapaxes(0, 1))
    surf = pygame.transform.smoothscale(surf, (size, size))
    return pygame.surfarray.array3d(surf).swapaxes(0, 1).astype(np.float64)


def blur(plane, sigma):
    """Gaussian blur by the Fourier transform: wraps at the edges, which is right for a tile."""
    h, w = plane.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    kernel = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(plane) * kernel))


def luminance(img):
    return img @ np.array([0.2126, 0.7152, 0.0722])


def mirrored(plane):
    """The plane and its three mirror images as one plane twice the size: it wraps without a seam, so a blur of it has no edge."""
    top = np.concatenate([plane, np.flip(plane, 1)], axis=1)
    return np.concatenate([top, np.flip(top, 0)], axis=0)


def even_out(img):
    """Divide away the slow light slope: twice, by a blur of a sixth and a twelfth of the size, taken on the mirrored picture so
    the edges are not pulled toward the opposite side; the colour mean is kept."""
    out = img
    for share in (6.0, 12.0):
        lum = luminance(out)
        h, w = lum.shape
        low = blur(mirrored(lum), h / share)[:h, :w]
        out = out * np.clip(lum.mean() / np.maximum(low, 1.0), 0.55, 1.8)[..., None]
    out *= img.reshape(-1, 3).mean(0) / out.reshape(-1, 3).mean(0)
    return out.clip(0, 255)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mirror_blend_axis(img, axis):
    """Mix each border band with its mirror image: at the edge the weight is one half, so both sides of the edge get the same
    pixel (the mean of the two), and the weight is gone at the band's inner end."""
    n = img.shape[axis]
    band = max(2, int(n * BAND))
    pos = np.arange(n, dtype=np.float64)
    dist = np.minimum(pos, n - 1 - pos)                    # distance to the nearest edge
    weight = 0.5 * (1.0 - smoothstep(0.0, band, dist))     # 0.5 at the edge, 0 at the band's end
    shape = [1, 1, 1]
    shape[axis] = n
    weight = weight.reshape(shape)
    return img * (1.0 - weight) + np.flip(img, axis=axis) * weight


def seamless(img):
    return mirror_blend_axis(mirror_blend_axis(img, 1), 0)


def seam_ratio(img):
    """How much a wrap-around edge differs, over how much two neighbouring columns (and rows) differ: 1 or less is no seam."""
    edge = (np.abs(img[:, 0] - img[:, -1]).mean() + np.abs(img[0] - img[-1]).mean()) / 2.0
    inner = (np.abs(img[:, 1:] - img[:, :-1]).mean() + np.abs(img[1:] - img[:-1]).mean()) / 2.0
    return float(edge / max(inner, 1e-6))


def grain_of(img):
    """0..1 from how a pixel's light stands out from its surroundings (the grain: stones and tufts high, hollows low)."""
    lum = luminance(img)
    high = lum - blur(lum, img.shape[0] / 170.0)
    spread = max(float(np.std(high)), 1e-3)
    return np.clip(0.5 + high / (4.0 * spread), 0.0, 1.0)


def grey_shift(plane, r, reduce):
    """The max (reduce = np.maximum) or min over a (2r+1) square of a plane, wrapping at the edges."""
    out = plane
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            out = reduce(out, np.roll(plane, (dy, dx), axis=(0, 1)))
    return out


def closed(plane, r):
    """A grey closing: dark features narrower than the square go, the light ones and the broad shapes stay."""
    return grey_shift(grey_shift(plane, r, np.maximum), r, np.minimum)


def detail_colour(img, cover):
    """The cover's own flat colour, lit by the swatch's fine light only: a detail map centred on 1.0 (its mean is 1.0, its
    strongest share DETAIL_AMP either way), so the hue and the brightness are the tiles' and the picture gives the grain.
    The fine light is cleaned first (map-art-standard 6): dark hairlines and pebble rings are closed out, the deepest dips are
    clipped and the rest is low-passed, so the grain is soft and nothing reads as a drawn line."""
    lum = luminance(img)
    fine = lum - blur(lum, img.shape[0] / DETAIL_SIGMA)
    fine = closed(fine, CLEAN_RADIUS)
    fine = np.maximum(fine, -CLEAN_CLIP * max(float(np.std(fine)), 1e-3))
    fine = blur(fine, CLEAN_SIGMA)
    z = np.clip(fine / (3.0 * max(float(np.std(fine)), 1e-3)), -1.0, 1.0)
    detail = 1.0 + DETAIL_AMP * z
    detail /= detail.mean()
    return np.array(FLAT[cover], dtype=np.float64)[None, None, :] * detail[..., None]


def texture(src_path, size, cover=None, detail=False):
    """The finished texture (h, w, 4) uint8 and its numbers, from one swatch."""
    img = square(load(src_path), size)
    if detail and cover in FLAT:
        img = detail_colour(img, cover)
    else:
        img = even_out(img)
    img = seamless(img)
    grain = grain_of(img)
    rgba = np.dstack([img.clip(0, 255).round(), (grain * 255.0).round()]).astype(np.uint8)
    return rgba, {"seam": round(seam_ratio(img), 3), "grain_mean": round(float(grain.mean()), 3),
                  "mean": [int(round(c)) for c in img.reshape(-1, 3).mean(0)]}


def save_png(rgba, path):
    h, w = rgba.shape[:2]
    surf = pygame.image.frombuffer(rgba.tobytes(), (w, h), "RGBA")
    pygame.image.save(surf, str(path))


def sha_file(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def sha_pixels(rgba):
    return hashlib.sha256(rgba.tobytes()).hexdigest()


def find_source(src_dir, cover, variant):
    path = Path(src_dir) / f"{cover}-{variant}.png"
    return path if path.exists() else None


def bake(src_dir, out_dir, size, variant, detail=False):
    pygame.init()
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    covers, sources = {}, []
    for cover in COVERS:
        src = find_source(src_dir, cover, variant)
        if src is None:
            print(f"{cover}: no swatch {cover}-{variant}.png in {src_dir}: skipped (the game uses a flat colour)")
            continue
        rgba, numbers = texture(src, size, cover, detail)
        if numbers["seam"] > SEAM_LIMIT:
            raise SystemExit(f"{cover}: the seam is still visible (ratio {numbers['seam']} over {SEAM_LIMIT})")
        save_png(rgba, out_dir / f"{cover}.png")
        covers[cover] = {"file": f"{cover}.png", "source": src.name, "source_sha": sha_file(src), "sha": sha_pixels(rgba), **numbers}
        sources.append({"file": src.name, "sha": covers[cover]["source_sha"], "cover": cover})
        print(f"{cover}: {src.name} -> {cover}.png  seam {numbers['seam']}  grain {numbers['grain_mean']}  mean {numbers['mean']}")
    manifest = {"schema": SCHEMA, "size": size, "tex_px": TEX_PX, "mode": "detail-clean" if detail else "evened", "covers": covers}
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n")
    provenance = {"schema": SCHEMA, "source": SOURCE, "date": DATE,
                  "note": "Swatches made by an image model, then made seamless, evened out and given a grain channel by tools/map_bake/ground_tex.py. "
                          "No prompt names an artist, a game or a brand; no reference picture is anything but our own art.",
                  "pictures": sources}
    (out_dir / "provenance.json").write_text(json.dumps(provenance, indent=1) + "\n")
    print(f"{len(covers)} textures, manifest.json and provenance.json in {out_dir}")


def check(out_dir):
    """The manifest matches the files (a sha of every texture's pixels) and every texture has a provenance entry."""
    pygame.init()
    out_dir = Path(out_dir)
    problems = []
    if not (out_dir / "manifest.json").exists():
        print(f"no manifest in {out_dir}: nothing baked yet (the game uses flat colours): ok")
        return 0
    manifest = json.loads((out_dir / "manifest.json").read_text())
    provenance = json.loads((out_dir / "provenance.json").read_text()) if (out_dir / "provenance.json").exists() else {}
    known = {p["file"]: p for p in provenance.get("pictures", [])}
    for cover, entry in manifest.get("covers", {}).items():
        path = out_dir / entry["file"]
        if not path.exists():
            problems.append(f"{cover}: {entry['file']} is missing")
            continue
        surf = pygame.image.load(str(path))
        rgba = np.dstack([pygame.surfarray.array3d(surf).swapaxes(0, 1), pygame.surfarray.array_alpha(surf).swapaxes(0, 1)])
        if sha_pixels(rgba.astype(np.uint8)) != entry["sha"]:
            problems.append(f"{cover}: the pixels of {entry['file']} are not the ones in the manifest")
        if entry["source"] not in known or known[entry["source"]]["sha"] != entry["source_sha"]:
            problems.append(f"{cover}: no provenance entry for {entry['source']}")
    for line in problems:
        print("FAIL " + line)
    print("ground_tex check: " + ("FAILED" if problems else "ok"))
    return 1 if problems else 0


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--src", default="C:/hxr/gemini/out/ground-1", help="the folder of the image model's swatches")
    ap.add_argument("--out", default=str(ROOT / "godot" / "assets" / "map" / "ground"))
    ap.add_argument("--size", type=int, default=SIZE)
    ap.add_argument("--variant", type=int, default=1, help="which swatch of each cover (grassland-<variant>.png)")
    ap.add_argument("--detail", action="store_true", help="the cover's flat colour lit by the picture's fine grain only (see detail_colour)")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args(argv)
    if args.check:
        return check(args.out)
    bake(args.src, args.out, args.size, args.variant, args.detail)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
