# Map art standard: one density, one palette, one ink, one light

Every picture on the close map (zoom 1.25 to 2.0) and the middle map (0.4 to 1.25) meets the numbers below, whoever made
it: the tileset bake, the pieces kit, the field and line code, or an image model. Rules marked **[now]** are true in the
code on 2026-12-04 (read from the source or measured on the atlases); **[new]** rules are proposals for the owner. The
pieces rule book (`pieces/GUIDE.md`) and the blend spec (`map-blend-spec.md`, branch `unique-fields`) stay; where they
disagree with this page, this page wins once approved.

## 1. Density: texels per map px

A hex is **104 x 102 map px** (`MapTiles.CELL`) [now]. On screen: 52 px wide at 50 %, 104 at 100 %, 208 at 200 %.

| Kind | Today [now] | Standard [new] |
|---|---|---|
| Ground textures (blend) | 2 texels a map px (1,024 px over 512 map px), mipmaps, crisp 50-200 % | keep |
| Sprite atlases (trees, relief, pieces, coast, marks) | 1 texel a map px: soft or stair-stepped at 200 %. Trees and relief: **2 texels a map px, mipmaps on [now]** (2x masters drawn at layer scale 0.5); pieces and the rest still 1 texel [now] | **2 texels a map px** for every standing thing (trees, relief, buildings, bridges); mipmaps on |
| Flat ground detail sprites (coast tiles, old ground tiles) | 1 texel a map px | 1 texel allowed only for pictures with no ink and no edge sharper than 2 map px; retire with the blend |
| Code-drawn (fields, rivers, roads, borders, army discs) | vector, antialiased, crisp at any zoom | keep; but line widths follow section 3 |
| "Half" texture quality | 0.5 texel a map px | 1 texel a map px (half of the master) |

Why 2: with mipmaps, a 2-texel master is 1 texel a screen px at 200 % (mip 0) and at 100 % (mip 1, from its own 2x
downsample) and at 50 % (mip 2), so every zoom is crisp and nothing is magnified [new].

**Drawing rule [new]:** a code-drawn sprite is drawn at 4x and box-filtered down to the 2x master (today: pieces 2x, marks
4x, trees and relief 1x with `pygame.draw` and no antialiasing). No sprite is drawn at 1x again.

**Memory [now, measured]:** trees plus relief per season are now about 15.7 M texels at 2x (the 1x masters had 2.4 M
and 1.8 M). One season's atlas set is about 110 MB with mipmaps at full quality (BPTC, 1 byte a texel; it was 76 MB
without mipmaps before the 2x trees and relief). All at 2x would be about 400 MB a season: too much. Hence 2x for
standing things only (trees, relief, the pieces' standing bands); see owner decision D1.

## 2. Size classes (map px at 100 %, the drawn object without its shadow)

| Class | Box (w x h) | Examples | Master px (2x) |
|---|---|---|---|
| S | up to 12 x 12 | a tree crown (9), a house (8), an animal, a stook | 24 x 24 |
| M | up to 40 x 30 | a hill, a village cluster, a field plot, a bridge | 80 x 60 |
| L | up to 104 x 60 | a walled town, a castle, a harbour | 208 x 120 |
| XL | up to 236 x 150 | a ridge tile (spans its neighbours, `R_W x R_H` [now]) | 472 x 300 |

Tallest standing thing in a hex: 20 px (keep, cathedral, lighthouse) [now, GUIDE 5]. Standing things stay 3 px inside
the hex, ground work 10 px [now, GUIDE 1]. Atlas pages at most 4,096 x 4,096 [now: 4,062 widest].

## 3. Ink and edges

- **One ink colour: `INK` (52, 44, 46)**, never black [now for pieces; new for relief (48,66,42 / 56,50,46), fields
  (41,33,20 at 40 %) and trees (rim 38,60,38)]. Greens may keep a dark-green rim (38, 60, 38) instead of ink [now].
- **Weights, in map px (texels = x2 at the master):** 0.5 for small things (houses, roofs, boats, field edges); 1.0 for
  the outer line of a mass wider than 20 px (walls, hills, ridges); **1.5 at most**, only a ridge's crest line (today
  2.0) [new]. Opaque, antialiased; no ink at 40 % alpha.
- **Flat ground shapes** (fields, plots, pans, ponds) get no ink: a 1 px edge of their own colour x 0.80 [now GUIDE;
  new for `field_draw.gd`]. No soft halo wider than 1 map px (today fields: 2.5 px at 30 %) [new].
- **Lines:** rivers 3.4 / 4.6 / 6.5 px with a 1 px edge of `RIVER_EDGE` each side; roads 1.3 / 2.5 / 3.4 px [now].
  Country borders 2.4 px [now] are the heaviest line on the map; nothing else may reach that.
- **The UI family on the map** (army tokens, selection, plates, labels) may use the Kit's heavier ink (1.5 to 2 px,
  dark brown) and stronger colours: it must read as "game piece", not landscape [now, kept on purpose].

## 4. Light and shadow

- **One light, from the upper left: `MapTiles.LIGHT_DIR` = (-0.898, -0.439)** [now]. Lit face on the left, shade on
  the right; two tones per surface, shade = lit x 0.74 (relief today) [now]; no third tone except the small spot on round
  crowns [now GUIDE 3].
- **Contact shadow:** one ellipse to the lower right, (30, 50, 30) at 18 % (alpha 46) [now: trees, pieces,
  `shadow_cover.gdshader`]. Fields use (26, 20, 10) at 22 % [now] and move to the common value [new]. Shadow length
  0.3 x the object's height, offset (+0.6, +0.3) of that length [new].
- **Slope shading** on the ground may be soft (it is light, not a shape) but moves value by at most 12 % either way
  [new]; nothing else on the map is airbrushed.

## 5. Palette

All colours are picked from named ramps (`lit / shade / ink-or-rim`). A piece's pixels, ink and shadow excepted, are
within 6 OKLab ΔE of a ramp colour after the normalise step [new].

| Ramp | lit | shade | edge |
|---|---|---|---|
| grassland | 146,186,86 | 108,138,64 | - |
| farmland | 178,198,98 | 132,146,72 | - |
| woods ground | 112,164,78 | 83,121,58 | - |
| marsh | 128,162,98 | 95,120,72 | - |
| rock ground | 170,156,130 | 126,115,96 | - |
| tundra | 150,160,112 | 111,118,83 | - |
| sand | 234,216,162 | 173,160,120 | - |
| hills / green ridge | 132,166,86 | 92,128,70 | 52,44,46 |
| rock ridge | 172,162,138 | 122,114,100 | 52,44,46 |
| high ridge | 182,170,150 [now, as baked] | 122,114,106 [now, as baked] | 52,44,46 |
| snow | 242,245,250 | 204,212,230 | 52,44,46 |
| broadleaf (summer) | 96,158,72 / spot 130,186,92 | 70,128,60 | rim 38,60,38 |
| conifer | 66,120,70 | 46,92,58 | rim 34,56,40 |
| roof tile / thatch / slate | 204,94,62 / 198,168,104 / 112,116,132 | 160,70,50 / 158,128,78 / 82,86,102 | ink |
| plaster / stone | 240,228,196 / 214,202,174 | 226,210,170 / 176,164,140 | ink |
| crops (fields) | wheat 200,176,104; green 152,176,98; ploughed 160,132,100 | x 0.80 | own x 0.80 |
| river / road | 74,146,206 / 226,206,152 | 44,92,140 / 128,100,66 | - |

Ground covers: the lit values are today's flat tile colours (`flat_tiles.py`, `ground_tex.py FLAT`) [now]; shade = x 0.74
[new]. **Saturation (HSV) caps [new]:** ground 0.55 (measured: grass 0.54, rock 0.24); objects 0.65 (measured p95 0.63
to 0.69); accents (roofs, flags, dye vats) 0.80 on under 5 % of a piece; water 0.65; the UI family is exempt.
**Value:** ground 0.55 to 0.85 (measured p50 0.64 to 0.80) [now]. **Hue match [new]:** a relief or object that stands on a
cover keeps its lit tone within 15 degrees of hue and 0.10 of saturation of that cover (today the high ridge is a flat
grey, sat 0.12, on a warmer rock ground, sat 0.24, and reads as pasted on).

## 6. Seamless ground

Ground textures: square, power of two, mirror-blended edges, column difference at the seam under 1.6 x the usual
neighbour difference (`SEAM_LIMIT`), slow light divided away, mean colour = the cover's lit value, luminance p5 to p95
spread at most 25 (measured 13 to 22) [now, `ground_tex.py`]. Grain only, no drawn outlines: no dark rings round stones
and no hairline strokes darker than shade x 0.9 (today the image model's pebbles and grass strokes show as dark lines,
another style) [new]. Sprites that cross a hex edge overlap 3 px (`OVER`) [now].

## 7. Import settings [new unless marked]

| Asset | Filter | Mipmaps | Compression |
|---|---|---|---|
| Sprite atlases | linear with mipmaps (set `rendering/textures/canvas_textures/default_texture_filter`, or per layer) | on | VRAM BPTC (desktop) [now], premultiplied alpha, fix alpha border [now] |
| Ground array | linear mipmap, repeat [now] | on [now] | lossless today; VRAM when the size is final |
| UI family | linear | off [now] | lossless [now] |

The map layers set linear with mipmaps per layer (`tile_map_view.gd` `_new_layer`) and the art test checks that every map atlas has mipmaps on [now]; shrinking to 50 % without them skips texels.

## 8. Seasons and fog

- A season changes **colours only**, by ramp: the same shapes, new lit/shade values (tiles: one atlas set a season;
  ground: `cover_mul` uniforms) [now]. Shape changes are allowed only for winter: bare twigs, snow caps, snow roofs [now].
- Fog and veil are **one overlay** over every map layer (`mode_overlay.gdshader`: veil (28, 20, 13) at 45 %, deep fog
  flat (61, 54, 45)) [now]. No piece bakes its own darkening, haze or fog [new]. The UI family stands above the veil.

## 9. Names and folders [new]

`godot/assets/map/<family>/<name>_<variant>.png` at the 2x master, with `manifest.json` (sha, size class, ramp, source)
and `provenance.json` (who or what made it, date, licence) per folder, as `godot/assets/map/ground/` does today [now].
Families: `ground`, `relief`, `trees`, `settlements`, `castles`, `bridges`, `fields`, `goods`, `coast`. Names lower case,
cover or level first (`hills_low_0.png`, `town_3_a.png`). Sources made by image models stay outside the repo.

## 10. AI-made art (image models)

1. **Reference board** with the prompt: the swatch board (section 12) at 100 %, the family's ramp, the size class box,
   "flat two tones, light from the upper left, thin dark ink, no gradients, no texture inside shapes".
2. **Normalise** (section 11) to the master size and the ramp.
3. **Review gate:** the art director looks at the piece on the swatch board at 50/100/200 % beside its neighbours, and
   the art test passes. Then the owner. Nothing goes in on the model's colours.

## 11. The normalise step: `tools/map_bake/normalise.py` [new]

```
python tools/map_bake/normalise.py IN.png --family relief --class M --out godot/assets/map/relief/hills_low_0.png
python tools/map_bake/normalise.py --check godot/assets/map        # every file meets the numbers; exit 1 if not
```
1. **Size fit:** trim to the alpha box, scale with area filtering (never up) to the class box at 2x; refuse a source
   smaller than the master.
2. **Alpha clean:** alpha under 8 to 0, over 247 to 255; colour of clear pixels bled from the nearest solid pixel (no
   dark or white fringe); edge band 1 to 2 texels of partial alpha.
3. **Palette snap:** each solid pixel to the nearest ramp colour in OKLab (lit, shade, spot, ink); report the share
   moved more than 6 ΔE.
4. **Ink check:** the outer ring is `INK` (or the green rim) and 1 to 3 texels wide at 2x; added if missing.
5. **Light check:** the left half of the silhouette is lighter than the right by 5 % or more; a shadow, if any, lies
   lower right.
6. Writes the PNG, its manifest line and a before/after strip for review.

## 12. Swatch board and the art test [new]

- **Probe:** `godot/tools/probes/probe_art_swatch.gd`: one scene, every family's pieces in a row on each ground cover,
  three columns at 50, 100 and 200 %, one row per season and one under the veil; saves one PNG a run. The board is the
  reference picture for section 10 and the art director's review page.
- **Test:** `godot/tests/core/test_art_standard.gd` (plus `normalise.py --check` in the bake tests) fails when a piece
  breaks a number: texel density (region size / class size = 2.0), mipmaps and filter in the `.import`, partial-alpha
  edge share at least 25 % of the silhouette (measured today: trees 10 %, relief 4 %, pieces 47 to 68 %), ink colour on
  the outer ring, saturation and value caps, hue match to the cover, shadow to the lower right, and every line width in
  `edge_lines.gd`, `field_draw.gd` and `border_lines.gd` within section 3.

## What to build first

1. The art test in check-only mode (section 12) on today's atlases, to list every breach; no art changes.
2. Mipmaps and the mipmap filter for the map atlases (section 7): one import change, cures the 50 % shimmer.
3. Trees and relief redrawn at 4x down to a 2x master, ink `INK`, crest 1.5 px (sections 1, 3): the worst mismatch.
4. Fields to the common ink, shadow and 1 px halo (sections 3, 4); ground textures without dark strokes (section 6).
5. `normalise.py` and the swatch board, then the pieces' standing bands at 2x; every new or AI-made piece goes through both.
