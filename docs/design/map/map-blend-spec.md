# Map blend spec: one continuous landscape at the close zoom

Technical director, 2026-12-04. **Status: a proposal for the owner. Nothing is built.**

**In one line.** At the close zoom the ground stops being one patch a hex: it becomes one painted landscape that
flows across hex borders, with the same objects standing on it, and every town, wood and range gets its own look
from a recipe the map decides once. The zoomed-out parchment map stays exactly as it is.

The owner's verdict this answers (2026-12-04): the art direction of today's map is fine; the tiles are not blended
together; the continuous-ground mockup of the ridge "looks cool"; the parchment stays; only the close zoom (and maybe
the middle zoom) changes. The owner's addendum the same day: **variety is a hard requirement** (section 4) and **the
look is decided by the map generator** (section 5).

Words used here: a **cover** is a hex's ground kind (farmland, grassland, woods, marsh, rock, snow, tundra, sand).
A **splat** is "how much of each cover shows at one pixel". A **recipe** is the list of look choices of one hex
(town form, wall, field style, tree mix, variant seed). A **chunk** is a block of hexes drawn and cached together.

---

## 1. Goal and non-goals

### Goal

1. No hard hex edge in the ground at the close zoom: covers fade into each other over a soft, uneven band.
2. The same facts as today: a player still reads each hex's cover, relief, town and works at a glance.
3. Never repetitive: no two neighbouring hexes show the same picture (section 4, with a test that counts it).
4. The look is stable: the same map always looks the same, on every machine, in every session.
5. It holds the frame budget on a Europe-size map and scales to an Earth-size one (section 6).
6. It sits behind a setting. Until the owner says so, master looks as it does today.

### Non-goals

- **The parchment map is not touched**: `ParchmentMap`, `ParchmentLabels`, the switch zoom, the Goods mode.
- **No game rule changes.** Terrain, movement, yields, sight: nothing reads the blend.
- **No save format change.** `SaveFile.FORMAT` stays 9. The look is never saved (section 5).
- **No 3D.** The owner's decision of 2026-11-15 stands: a 2D map, put together by code, at every zoom. What is new is
  that some source pictures are painted by an image model instead of drawn by a script; the game still places every
  one of them by rule. `godot/CREDITS.md` says today that all map art is drawn in code, so this needs the owner's
  word (question 1).
- **No new renderer rules.** Layers as in `CLAUDE.md`; `core/` has no engine calls; a script over 800 lines needs a
  reason; `map_scene.gd` (799 lines) and `mode_overlay.gd` (796) are not grown.
- **Not in this spec:** the shoreline as meshes, water animation, the river and road restyle (M14 Map look II keeps
  them). The data modes (Relief, Yields, Food, Supply) keep their colours.

### What is there today (read in the code)

| Part | Where | What it does |
|---|---|---|
| Ground | `TileMapView` layer `ground`, tiles `ground/<cover>/<band>/<variant>` (`MapTiles.ground`) | One 172 x 170 tile a hex, opaque in the hex, a lobed fringe of 34 px beyond it. Covers are ranked: a higher one always lies over a lower one |
| Slope | layers `shade` (multiplied) and `light` (added) | Already smooth: the weights of all hexes add up to 1 at every pixel |
| Objects | layers `relief`, `trees0`..`trees5`, `piece_*`, `addon*`, `crossing*` | One baked tile a hex and layer, sorted by depth |
| Tint, veil, fog | `ModeOverlay` (z 80, one quad, a shader that finds the hex of each pixel) | Owner tint 14 %, sight veil 25 %, deep fog flat fill: **all with exact hex edges** |
| Fog facts | `MapModes.discovered_bytes`, `Knowledge` | The viewer's discovery, one byte a hex |
| Chunks | `TileMapView.CHUNK` 128 x 64 cells, 64 x 32 on a big map | One `TileMapLayer` a chunk and layer |

**Why the reference pictures look like patches** (read from the code and the pictures; the first probe of section 9
proves it by switching one layer off at a time):

1. The ground is one colour a hex. Each hex picks its own height band and variant, so two grassland hexes differ in
   tone, and the join is a lobed outline, not a fade. The ranking makes the spill one-way.
2. The owner tint and the sight veil are laid over the ground hex by hex with a sharp edge. In `close-1.png` the
   pale and dark hexes in open country are most likely these, not the ground.
3. The fringe is the same few lobed shapes on every hex.

So blending the ground alone is not enough: the veil and the tint must get a soft edge too (section 7).

---

## 2. The layers

```
 z    layer                      what                                          changes when
 ---  -------------------------  --------------------------------------------  ---------------------------
 90   marks, reach, tokens ...   unchanged                                     (as today)
 85   borders, castle areas      unchanged lines                               owners, discovery
 80   ModeOverlay                owner tint, sight veil, deep fog              owners, sight, discovery
                                 NEW: soft edges while the blend is on
 70   OBJECT LAYER   (NEW)       ScatterLayer: trees, hills, peaks, scree,     town level, works, siege,
                                 fields, houses, walls: one sprite each,       discovery, decor density
                                 in bands sorted by depth, one chunk at a time
 60   shadows                    soft shadows of the objects                   with the objects
 50   rivers, roads              unchanged lines                               (as today)
 30   coast                      unchanged tiles                               (as today)
 20   sea                        unchanged tiles                               (as today)
 10   slope shade and light      unchanged (already smooth)                    (as today)
  0   GROUND LAYER   (NEW)       GroundBlend: one quad, one shader.            discovery (texels),
                                 Per pixel: which hexes are near, how much     season (uniforms)
                                 of each cover, which painted texture
 ---
      under it all, in core:     GroundSplat (weights, fog-masked covers)      pure functions, no engine
                                 HexLook (recipes), MapScatter (object lists)
```

With the setting off, layers 0 and 70 are today's `TileMapLayer`s and nothing new is made.

---

## 3. The ground layer

### 3.1 The choice: a shader over one byte a hex

| Option | What | For | Against |
|---|---|---|---|
| **A. Shader, weights worked out per pixel (recommended)** | One texture of one byte a hex holds the cover. The shader finds the hexes near each screen pixel and blends | Sharp at every zoom; one texel to change a hex; cost depends on the screen, not the map; nothing to cache | The weight rule lives twice (core and shader); a picture test must pin them together |
| B. Images painted on the CPU, one a chunk | Core paints the blended ground into images | One home for the rule | A chunk of 64 x 32 hexes is 6,656 x 2,448 px: 65 MB each. Too much memory and too slow to redraw |
| C. Stored weight maps (a few texels a hex) | Classic terrain splat maps, smoothed by the graphics card | Simple shader | Blurry or blocky edges at 200 % zoom; eight covers need two textures; every change rewrites a patch |

**A is chosen.** The same pattern is already in the game: `ModeOverlay`'s shader mirrors `MapModes.hex_at_px`.

### 3.2 The splat map: its content and size

- `GroundSplat.cover_bytes(game, viewer) -> PackedByteArray`: one byte a hex, **already masked by the fog in core**:
  the cover id 0 to 7, `SEA` 253 for water, `UNKNOWN` 254 for a hex the viewer has not discovered.
- A second byte a hex, `GroundSplat.tone_bytes`: the height tone 0 to 255 (today's five height bands made smooth) and
  0 for `UNKNOWN`. Both go into one RG8 texture, `cols` x `rows`.
- Size: the made-up Europe (494 x 247) is 244 KB. An Earth at 28 km a hex (about 1,430 x 715) is 2 MB. One texel a
  hex is the whole "resolution"; the weights themselves are never stored.

### 3.3 How the weights are worked out

For a point `p` on the map (map px, the hex is 104 x 102, rows 76.5 apart):

1. **Wobble.** `p' = p + WARP_PX * (n1(p), n2(p))`, where `n1`, `n2` are smooth value noise of wavelength
   `WARP_WAVE_PX`, built on the same whole-number hash as `ParchmentShape.hash01`. This makes the borders uneven,
   and differently on every stretch of border.
2. **Near hexes.** Take the hex that holds `p'` and its six neighbours.
3. **Each hex's pull.** With `d` the distance from `p'` to that hex's centre (the squash taken out, so a hex is
   round): `pull = (1 - (d / R)^2)^2` inside `R`, else 0, where `R = 52 + BLEND_PX`. A neighbour starts to show
   `BLEND_PX` before the border and has half the say on the border. Within `52 - BLEND_PX` of its centre a hex is
   pure: **the middle of every hex always shows its own cover**, so the map stays readable.
4. **Unknown and sea.** A neighbour that is `UNKNOWN` or `SEA` pulls with **this hex's own cover and tone**. So
   nothing of an undiscovered neighbour ever shows (section 7), and the land does not fade into the sea (the coast
   tiles draw the shore).
5. **Add up by cover** and divide so the sum is 1. Two neighbours of the same cover give no visible border at all.
6. **A crisp, natural edge.** Each ground texture carries a grain value in its alpha (stones and tufts are "high").
   The shader multiplies each cover's weight by `0.5 + grain` and keeps what is within `EDGE_SOFT` of the strongest.
   Grass then creeps between stones instead of cross-fading like fog. Core tests the weights before this step.

Starting numbers, all in `GroundSplat` as constants and tuned in the first test: `BLEND_PX` 26, `WARP_PX` 14,
`WARP_WAVE_PX` 90, `EDGE_SOFT` 0.2.

The tone is blended with the same weights, so a height change is a slow fade, not a step.

### 3.4 The textures

- **Eight seamless textures**, one a cover, 1,024 x 1,024 px, laid over the map at 2 texels a map px (one texture
  spans about five hexes), so they are sharp at the 200 % zoom. Held as one `Texture2DArray` with mipmaps:
  43 MB plain, less compressed. The "half" texture quality uses 512 px.
- **No visible tiling.** Each cover is sampled twice, at two sizes and offsets, and mixed by slow noise. At most
  three covers meet at a pixel, so at most six texture reads.
- **Seasons are colours, not new textures.** Per season and cover, three numbers (tint, strength, lightness) taken
  from today's baked palettes, set as uniforms. A season change writes no texel and loads no file. Winter: the hex's
  climate (snow, frost, mild) blends the snow texture in by the same weights, so the snow line wanders across the
  country instead of following hex borders. (Option, if the art director finds tinted seasons flat: one more texture
  set for autumn. Decided after the first test.)

### 3.5 Interfaces

```gdscript
# core/views/ground_splat.gd (pure; no engine calls, no luck: whole-number hashes only)
class_name GroundSplat extends RefCounted
const SEA := 253
const UNKNOWN := 254
const BLEND_PX := 26.0
const WARP_PX := 14.0
const WARP_WAVE_PX := 90.0
static func cover_bytes(game: Game, viewer: StringName) -> PackedByteArray  # fog-masked; cached by discovered_key
static func tone_bytes(game: Game, viewer: StringName) -> PackedByteArray
static func warp(px: Vector2) -> Vector2
static func weights_at(covers: PackedByteArray, cols: int, rows: int, px: Vector2) -> PackedFloat32Array  # 8, sum 1
static func weight_rows(covers: PackedByteArray, cols: int, rows: int, rect: Rect2i, step: int) -> PackedByteArray
    # the weights of a patch of the map as bytes (8 a sample): what the tests and the report tool read

# shell/mapview/ground_blend.gd + ground_blend.gdshader
class_name GroundBlend extends Node2D            # one map-sized quad at z 0
func setup(map: MapData, textures: Texture2DArray) -> void
func sync(game: Game) -> void                     # one key compare a frame; writes only the texels that moved
func set_season(season: String) -> void           # uniforms only
func set_debug_weights(on: bool) -> void          # draws the weights as colours (the picture test)
var texel_writes := 0
```

The wiring lives in a new `shell/map/map_scene_look.gd` (`MapSceneLook`, as `MapSceneParchment` does for the
parchment), so `map_scene.gd` gains a few lines at most. `TileMapView` gets one small call to hide its `ground`
layer (it already has `_hidden`).

### 3.6 How it is tested without a screen

- `tests/core/test_ground_splat.gd`: the weights add up to 1; a hex's middle is pure; the weight on the border is
  the same whichever hex you come from; two hexes of one cover give one weight of 1 on their border; the wobble is
  the same on every run; `weight_rows` of a fixture equals a pinned digest.
- `tests/core/test_ground_splat_fog.gd`: section 7's planted-leak cases.
- **Shader against core** (a windowed test, the `gpu` class, never in a headless run): `GroundBlend` draws a fixture
  with `set_debug_weights`; the picture is compared with `weight_rows`, 3 steps of 255 allowed.

---

## 4. The object layer, and variety

### 4.1 One sprite at a time

Today a wood is six baked wedges a hex and a town is one baked picture. In the object layer every tree, hill, peak,
boulder, field, house and wall piece is **its own sprite**, placed by a rule. A forest or a range then runs across
hex borders without a seam, and two towns are never the same picture.

- `MapScatter.of_hex(map, look, facts, hex) -> PackedInt32Array`: the objects of one hex, each `(piece id, x, y,
  scale, tint, flags)` in map px. Pure, in `core/views/`. The same inputs always give the same list.
- **The seed** of every choice is a whole-number hash of `(look seed, hex column, hex row, slot)`. The look seed is a
  hash of the map's id. No call to `core/rng.gd`: the game's luck is never touched, so replays and digests hold.
- **Positions** come from a jittered grid inside the hex that continues into the neighbours (the lattice idea the
  coast already uses), thinned by the recipe's density. Objects keep clear of rivers, roads, the town's footprint
  and the middle of a hex where an army token stands, as the pieces guide already rules (`pieces/GUIDE.md`).

### 4.2 What stands where (rules that exist stay)

| Thing | Rule | Source of the rule |
|---|---|---|
| Trees | By cover and the recipe's tree mix; density by cover (woods full, grassland sparse, farmland hedgerow trees) | `MapTiles` tree rules; guide section 6 |
| Hills | On relief levels 2 and 3, as clusters of 2 to 5 low forms | `MapTiles.relief` |
| Mountains | **Along the crest edges** (`MapData.crest`): peaks stand on the crest line, big ones where the crest runs, a saddle where a road or pass crosses; green, rock or snow by relief level, as today. A built hex keeps peaks only in its back half | The ridge-edge rule, `MapTiles.relief`, issue 370 |
| Scree, boulders, tufts, reeds, pools | By cover (rock, tundra, marsh) and slope | new, small |
| Fields and works | The hex's goods family at **level 0 to 3**: 0 is wild land (no piece); 1, 2, 3 add fields, yard and landmark. Level N is level N-1 plus more; nothing moves | `pieces/GUIDE.md` sections 6 and 8 |
| Towns | Settlement **level 1 to 5** (hamlet, village, town, walled town, city), built from parts by the hex's town form (4.3) | `FamilyIds`, guide section 8 |
| Castles | Level 1 to 3 (tower, castle, fortress) | guide section 8 |
| Seasons | Four seasons and the three winters (snow, frost, mild by `MapData.climate`). Layout never changes with the season | guide section 7 |

### 4.3 Town forms (the owner's addendum, A)

A town is **built from parts** (houses, big houses, churches, towers, wall pieces, gates, keeps, quays, bridges) by
a layout rule, not painted as one picture. That is how one set of parts gives many towns, how a level-up adds houses
without the town jumping, and how winter is one rule instead of a second set of paintings.

| Form | Chosen when | Levels |
|---|---|---|
| Open village (no wall) | default for levels 1 to 3 | 1-3 |
| Sprawl along the road | a road through the hex, flat land | 1-3 |
| Round wall | flat land, no river or coast edge | 4-5 |
| Irregular wall (follows the ground) | hills or highland; a crest edge on the hex | 4-5 |
| Rectangular wall (a planned town) | plain, and the region's style allows it | 4-5 |
| Broken or part wall | a town that fell a level (read from the chronicle), or seed | 3-4 |
| Wall on one side, open to the water | a river or coast edge | 4-5 |
| Hilltop town with a castle | relief 3 or more, or a castle on the hex | 3-5 |
| Market town with sprawl outside the wall | level 5 on a plain, two or more roads | 5 |
| Harbour town | a port on the hex | 3-5 |
| Bridge town | a road crossing a river on one of the hex's edges | 2-5 |

Where several fit, the seed picks among them with weights from the region's style, so the Po plain and the Alps do
not look alike. The round wall may be at most `ROUND_SHARE` (start: 30 %) of the walled towns on a generated map; the
repetition test checks it.

### 4.4 Variety on every terrain

| Kind | What varies (recipe) | Pieces to draw (start) |
|---|---|---|
| Fields | pattern: long strips, blocks, terraces, contour rows, enclosed pastures; angle; hedges or walls | 6 patterns a family, built from strips by rule |
| Woods | density (3 steps), mix (broadleaf, conifer, mixed, with clearings), edge raggedness | broadleaf 8, conifer 6, poplar and cypress 3, olive 3, fruit 3, bush 4 |
| Hills | cluster shape (single dome, chain, pair), size | 8 low, 4 high |
| Mountains | cluster: lone peak, twin, massif, end of a range | green 6, rock 8, snow 8, end caps 4 |
| Scree and stones | amount, where (foot of a slope) | 8 |
| Marsh | pools, reeds, dry islands | pools 6, reeds 6 |
| Coast | unchanged tiles now; small rocks and beach marks on the land side | 6 |
| Town parts | see 4.3 | houses 12, big houses 6, churches 4, towers 4, walls 10, gates 3, keeps 4, harbour 8, bridges 3 |

About 150 pieces, each drawn once for summer. The counts live in one table (`LookKinds`, section 5) and may grow
without code changes.

### 4.5 Anti-repetition rules

1. **Neighbours never match.** The big choices of a hex (town form and layout, hill or peak cluster, field pattern)
   are picked with the three-class rule of the pieces kit (`kit.pick`): the hex grid splits into three classes that
   never touch, each class takes a different slice of the variants, and a hash picks inside the slice. Every such
   kind therefore has **at least three variants**.
2. **Inside a hex, no repeats while variants remain:** small things are dealt like cards, not rolled like dice.
3. **Size:** trees, rocks and hills vary by up to 12 %; peaks by 6 %; buildings never.
4. **Colour:** plants vary by up to 5 % in lightness and 2 % in hue each, plus a slow drift across the map (one
   forest a little bluer, the next a little warmer). Buildings pick among five wall colours.
5. **Mirror and turn:** flat ground marks (fields, tracks) may be mirrored and turned a little. **Standing things are
   never mirrored or turned**: the light comes from the upper left on every piece (design default D10), and a painted
   sprite cannot be re-lit. Variety for them comes from more variants, not from flipping.
6. **Layout stays:** season and level never move a thing; a level-up only adds, a fall only removes.

### 4.6 The repetition test

`godot/tools/look_report.gd` builds the recipes and object lists of the made-up Europe (494 x 247, seed 1480) and
prints a table; `tests/core/test_look_repetition.gd` runs the same counts on a smaller map and fails past a limit.

| Count | Limit |
|---|---|
| Neighbouring hexes with the same big choice (form + layout + variant) | 0 |
| Two identical small sprites (same piece, size step) within 60 px | under 0.5 % of all pairs that close |
| Share of each variant of a kind | between half and twice the even share |
| Longest run of one town form along any line of towns | 3 |
| Round walls among walled towns | at most `ROUND_SHARE` |
| The same hex, built twice | identical lists (same digest) |

---

## 5. The recipes: decided by the map, never saved (the owner's addendum, B)

### 5.1 What a recipe is

`HexLook.recipe(map, looks, hex) -> PackedInt32Array`: for one hex, **from the map alone**: the town form and its
layout number, the wall kind, the field style and angle, the tree mix and density step, the hill or peak cluster,
the colour drift and the variant seed. It reads only that hex's own facts (cover, relief, height, climate, place)
and its own six edges (river, coast, crest, road, crossing): never a neighbour's inside, so fog cannot leak through
it (section 7).

`HexLook.facts(game, viewer, hex)` adds what changes in play: settlement level, goods family and level, a work under
way, a siege the viewer may know of, a fall of level in the chronicle, the season and the winter. `MapScatter` turns
recipe + facts into sprites. So:

- a **level-up** shows the next stage **of the same form**: the walled town grows out of the village that stood
  there, on the same streets;
- a **besieged** town gets siege works and smoke round the same picture; a town that **fell a level** shows gaps and
  rubble for a while (read from the saved chronicle, no new state);
- nothing here is a rule of the game, and nothing is written to the game.

### 5.2 Stored or worked out again? Decision: worked out again

| | Worked out from the map each time (**chosen**) | Stored in the map file or the save |
|---|---|---|
| Save format | **Stays 9.** No migration | A new format, a migration, and old saves refused or patched |
| Map digest | Unchanged, so every save and scenario made so far still opens | Changes: `ScenarioDef.map_digest` and every save's `map_digest` break |
| Random worlds | Free: any map has a look the moment it exists | The generator must write it; older maps have none |
| A better rule later | Ships with the build; an old save simply looks better | Old maps keep the old look for ever, or need a rebuild step |
| Risk | A changed rule changes how an old game's map looks | None of that, at the cost above |

The risk is handled like this: the recipe rule has a version number (`HexLook.RULES`), and
`tests/core/test_hex_look.gd` pins a digest of every recipe of north Italy. A change to the rule fails the test
until someone updates the pin on purpose, and the release notes say "towns may look different". Within one build the
look is fully stable: it is a pure function of the map, and the map is built from the world seed.

This is still "decided by the map generator": the rule is the generator's last step, written once in `core/`, and
run on demand for the chunks on screen instead of for 122,000 hexes at build time. `core/mapgen` cannot hold it
(that folder runs only in tools); it lives in `core/views/` and is called by the build tools too, for the report.

### 5.3 Hand overrides for scenario maps (Europe 1480, issue 453)

A new small resource beside the map: `MapLooks` (`core/defs/map_looks.gd`, file `godot/data/maps/<map id>_looks.tres`).

- `overrides`: a list of `{hex, form, layout, wall, landmark, field, trees}`; any key left out stays the rule's
  choice. Example: Milan is a great round-walled city with a castle on its edge; Venice is a harbour town with no
  wall; Florence is a bridge town.
- `style`: one byte a hex, the region's building style (roof colour set, wall weights, tree mix). Painted by hand
  for a real map; from latitude and height bands for a random one.
- It is **not** part of `MapData`, so the map digest and all saves are untouched, and kioba can add or change a
  city's look without rebuilding the map. `build_map.gd --check` gains a check that every override names a real hex
  with a settlement and a form its level allows.
- The landmark cities of the pieces guide (Venice, Constantinople, Moscow...) become overrides here.

```gdscript
# core/views/hex_look.gd (pure)
class_name HexLook extends RefCounted
const RULES := 1
static func seed_of(map: MapData) -> int
static func recipe(map: MapData, looks: MapLooks, hex: Vector2i) -> PackedInt32Array
static func facts(game: Game, viewer: StringName, hex: Vector2i) -> PackedInt32Array   # fog-masked
static func digest(map: MapData, looks: MapLooks) -> String

# core/views/map_scatter.gd (pure)
class_name MapScatter extends RefCounted
static func of_hex(map: MapData, looks: MapLooks, kinds: LookKinds, recipe: PackedInt32Array,
        facts: PackedInt32Array, hex: Vector2i) -> PackedInt32Array
static func chunk_of(hex: Vector2i) -> Vector2i
static func touched(map: MapData, hexes: Array[Vector2i]) -> Array[Vector2i]            # chunks to rebuild

# core/defs/look_kinds.gd (Resource; written by the bake, checked against the manifest)
class_name LookKinds extends Resource     # per piece kind: variant count, size, foot, min zoom, may mirror
```

---

## 6. Chunks, caching, speed

### 6.1 The ground needs no chunks

It is one quad and one shader: only the pixels on screen cost anything, whatever the size of the map. The only data
is the one-texel-a-hex texture. If a weak graphics card fails the frame rows, the fallback is to paint each ground
chunk once into a texture through a `SubViewport` and draw that; it is specified here but built only if measured.

### 6.2 Object chunks

- **Chunk size: 16 x 8 hexes** (1,664 x 612 map px, about 1,500 sprites in a wood). Small, so one changed town
  costs little; large enough that a 1080p screen at the 100 % zoom shows about six.
- **Bands.** Inside a chunk the sprites are split into bands of 76.5 px (one hex row) **by the y of their foot** and
  sorted by that y. Bands are drawn back to front under one depth-sorted parent, so a peak in front always covers a
  tree behind it, also across chunk borders.
- **One draw call a band:** a `MultiMeshInstance2D` whose instances carry their place in the atlas (a
  `Texture2DArray` of pages) and their tint. Section 9's probe checks this on the Compatibility renderer; the
  fallback is one canvas item a band with plain texture draws.
- **Cached:** a built chunk is its instance buffers in video memory. Nothing is re-made while it does not change.
- **Only what is seen:** chunks are built for the screen plus one chunk around it, a time slice a frame
  (`MapScene.slice_ms`, 5 ms), nearest first; the engine culls the rest. Built chunks are kept up to a cap (start:
  600) and the least recently seen is dropped. Under the parchment nothing is built or drawn.
- **Zoom levels.** Each piece has a smallest zoom at which it shows (tufts and stones leave first, then single trees
  give way to clumps). The shader hides them from one uniform: zooming rebuilds nothing.

### 6.3 What marks what dirty

| Event | Ground | Objects | Cost aimed at |
|---|---|---|---|
| A town or works level changes (`hex_changed`) | nothing | that hex's sprites are worked out again, its bands re-sorted and sent: **one chunk**, or two when the hex lies on a seam | 2 ms (today's `build_action_ms`) |
| A work starts, ends or is cancelled | nothing | the same, one hex | 2 ms |
| A siege starts or ends | nothing | the same, one hex | 2 ms |
| **Owner changes** | nothing | **nothing** (tint and borders are other layers) | 0 |
| Discovery grows | the moved texels | the chunks of the newly known hexes and their neighbours, sliced | texels at once; chunks 5 ms a frame |
| Sight changes only | nothing | nothing (the veil is the overlay's) | 0 |
| Season changes | uniforms | the atlas pages of the season are swapped; no list is rebuilt | under today's `season_swap_ms` (100 ms) |
| Decor density setting | nothing | every built chunk, sliced | 5 ms a frame |
| Zoom, pan | nothing | new chunks come into view | 5 ms a frame |

A town upgrade, step by step: `Improve` queues `hex_changed`; `MapSceneLook` asks `MapScatter.touched([hex])`;
`ScatterLayer.rebuild_hex` replaces that hex's slice of the chunk's list, sorts the touched bands and uploads them.
No other chunk, no ground texel and no label is touched.

### 6.4 Europe-size and Earth-size

| | North Italy | Made-up Europe (494 x 247) | Earth-size (about 1,430 x 715) |
|---|---|---|---|
| Hexes | small | 122,000 | about 1,000,000 |
| Ground texture | under 50 KB | 244 KB | 2 MB |
| Recipes | worked out for chunks on screen only | the same | the same |
| Object chunks in all | few | about 960 | about 8,000, never all built (the cap) |
| Sprites on screen, 1080p, zoom 0.25 | - | about 40,000 (4,100 hexes) | the same: it depends on the screen |
| Video memory | textures 43 MB + atlas | + about 3 MB of buffers | the same cap |

Nothing in the design is "per map": every cost is per screen or per change. That is the point of it.

### 6.5 The budget (rows to add to `godot/tests/perf_budget.json`, measured by a new `godot/tools/perf_blend.gd`)

| Row | Limit | Class |
|---|---|---|
| `blend_frame_worst_ms`, `blend_frame_mean_ms` (panning the made-up Europe at zooms 2, 1, 0.5, 0.25 with the blend on) | 16 / 8, the same as `frame_worst_ms` / `frame_mean_ms` | gpu |
| `blend_setup_ms` (texture and first texels) | 20 | cpu |
| `blend_discovery_ms` (cover and tone bytes cold, the made-up Europe) | 60 | cpu |
| `scatter_hex_ms` (one hex worked out and its chunk sent) | 2 | cpu |
| `scatter_chunk_ms` (one chunk from nothing) | 8 | cpu |
| `scatter_first_ms` (the screen filled at zoom 0.5) | 100, as `fill_first_ms` | cpu |
| `blend_season_ms` | 100, as `season_swap_ms` | cpu |
| `blend_video_mb` | 160 (inside today's 512 a season) | mem |

**The open speed issues this must not make worse, and may help:** 511 (tile view rows fail on the large map: with
the blend on, the `ground` and later the tree, relief and piece layers are no longer filled, so there are fewer
cells to write), 512 (a one-hex land transfer takes 60 to 100 ms: an owner change touches nothing here), 477 (the fog
rebuild after land changes hands: discovery writes texels by key compare, and object chunks are sliced). The existing
rows are measured before and after each phase with the setting off **and** on; the setting off must not move them.

---

## 7. Fog of war

The two-fog decision (`docs/design/two-fog-levels.md`, `fog-build-spec.md` R36, R37): deep fog hides everything of a
hex never discovered; light fog shows the land live and hides only armies. The blend adds three ways a fact could
leak, and closes each **in core, on bytes, where a headless test can see it**:

| Leak | Rule |
|---|---|
| The ground of a known hex takes colour from an unknown neighbour (rock creeping in says "mountains there") | **F1.** An `UNKNOWN` neighbour pulls with the known hex's own cover and tone (3.3 step 4). The shader is never given the real cover of an undiscovered hex |
| A tall thing on an unknown hex pokes into a known one (a peak over the fog edge) | **F2.** `HexLook.facts` returns "nothing" for an undiscovered hex: no sprite is ever made for it. Sprites of a known hex that overhang an unknown one are cut by the fog fill above them |
| The recipe of a known hex is shaped by what lies beyond it | **F3.** A recipe reads its own hex and its own six edges only (5.1). A coast edge is the known hex's own fact, as on the parchment |
| A changed look tells what the viewer may not know | **F4.** In light fog the land is live by the owner's decision: a level-up shows. A siege's look shows only where `Knowledge.siege_access` is not hidden |
| The soft fog edge shows a strip of unknown land | **F5.** The fog fill may only grow: its soft edge eats up to 20 px **into known land**, never the other way |

Tests (`tests/core/test_ground_splat_fog.gd`, `test_hex_look.gd`), each with a planted fault as the fog build does:
on the thin fog fixture, change every undiscovered hex's cover, height, place and level and check that the viewer's
`cover_bytes`, `tone_bytes`, `weight_rows`, recipes and sprite lists do not change by one byte. Discover a hex and
check that only it and its neighbours change.

**The veil and the tint.** With the blend on, `ModeOverlay`'s sight veil and Terrain tint get the same wobbled soft
edge as the ground (the shader gains one branch; "in sight" is the viewer's own knowledge, so nothing leaks). The
data modes and the Owner mode keep exact hex edges: there the hex is the message. **One thing to check on today's
map** (not verified): the slope shade of a known hex is picked from its neighbours' heights, which may already hint
at undiscovered high ground; the first probe looks, and it becomes an issue if so.

---

## 8. The art pipeline

### 8.1 What is painted, and what stays code

| Painted by the image model | Stays code |
|---|---|
| 8 seamless ground textures | Where every sprite goes; every layout |
| Piece sheets: about 150 pieces in 12 sheets (trees, hills, peaks, stones, marsh, houses, churches and towers, walls and gates, keeps, harbour, field strips, bridges), N variants a sheet | Seasons (tints), snow (a rule on the lit tops), shadows, mirror of flat marks |
| The **style sheet** (one page: palette, ink weight, light, three sizes of thing side by side) | Rivers, roads, coast, borders, all marks, the parchment |

Today's code-drawn pieces are the fallback for every kind and the reference for style and size.

### 8.2 Keeping size and style the same across pictures

- **A locked style sheet** is made first, signed by the art director, and given as a reference picture to every job.
  It never changes inside a set; a new one means the whole set is made again.
- **One fixed style text** goes into every prompt through the batch file's `style` field: flat two-tone shading, dark
  brown ink outline of even weight, light from the upper left, slight 3/4 view, the palette by name, plain flat
  background, no text, no border, no ground under standing things.
- **Scale by a grid.** A piece sheet is asked for as a grid of equal cells on a plain background, each thing filling
  its cell to a marked height, with a reference of today's piece at the right size. The cutter then scales by the
  measured height, so a house is 8 px tall at the 100 % zoom whatever the model drew.
- **Ground textures** are asked for as flat, top-down, evenly lit swatches with no large shapes; the bake makes them
  seamless (mirror-blend of the edges), checks the seam, evens out brightness across the swatch and writes the grain
  into alpha.
- **Many, then pick.** Each job is run for more variants than needed; the contact sheet picks.

### 8.3 The batch tool

The studio's Antigravity batch tool (`gemini_batch.py`, kept outside the repository with the sign-in) reads a batch
file: an output folder, the shared `style` text and a list of jobs, each a name, a prompt and reference pictures. It
makes one picture a job, skips jobs whose picture exists (so a run can be repeated), logs failures and goes on, and
stops at 40 jobs a run.

- The batch files are kept in the repository as `tools/map_bake/batches/<set>.json`, with paths relative to the
  repository (a small wrapper fills in the local folders). They are part of the record: the exact prompt of every
  picture.
- Sets: `ground-1` (8 jobs), `style-1` (1), then one set a piece sheet. The owner runs a set in a normal terminal;
  nothing in the game or the tests ever calls the tool.

### 8.4 Cut, pack, manifest

A new bake beside the UI one, with the same habits (`tools/bake_ui.py`: a spec per piece, a manifest with a sha for
every piece, `--check` in the test run, a contact sheet):

- `tools/bake_map_look.py` (the command; `--check`, `--only`, `--sheet`).
- `tools/map_bake/ground_tex.py`: seam fix, evening out, grain to alpha, the 1,024 and 512 px sets.
- `tools/map_bake/sheet_cut.py`: finds each thing in its cell, removes the background, measures foot and height,
  scales to the kind's size, adds the even ink edge where the model's is broken.
- `tools/map_bake/atlas_pack.py`: packs into pages of at most 2,048 px with a 2 px border round each piece, reusing
  `tools/worldmap/tileset_bake/tile_atlas.py` and `tools/ui_bake/png.py`.
- `tools/map_bake/checks.py`: the gates of 8.6 that a machine can run.
- Accepted source pictures: `tools/map_bake/inputs/<set>/`. Output: `godot/assets/map_look/` (`ground_*.png`,
  `pieces_<n>.png`, `map_look.json`), and `godot/data/defs/look_kinds.tres`.
- The manifest, schema `hexa-godot/map-look/1`: for every piece its kind, variant, page, rectangle, foot point, size,
  smallest zoom, whether it may be mirrored, the sha of its pixels and the source file it was cut from.
- In the game, `shell/mapview/look_atlas.gd` (`LookAtlas`) loads the manifest and pages; `build_tileset.gd`'s
  `--check` pattern is copied so a stale atlas fails the test run.

### 8.5 Licence and provenance

`tools/map_bake/provenance.json`, one entry a source picture: the file, its sha, the date, the model's name and
version, the batch file and job name (so the prompt), the reference pictures used, who accepted it, and the terms of
use in force that day. `--check` fails on a source picture with no entry.

- `godot/CREDITS.md` gains a plain line that some map art is made with an image model and finished by the studio's
  tools.
- **Steam asks every game to say if it ships AI-made art.** That is a statement on the store page; it is the
  owner's decision to make it (question 1), and it is better made now than found out at release.
- No prompt names a living artist, a game or a brand. No reference picture is anything but our own art.

### 8.6 The contact-sheet gate

Nothing enters `inputs/` without it. `bake_map_look.py --sheet` writes, for a set: every piece on today's ground at
100 % and 200 %, next to today's code-drawn piece of the same kind; every ground texture tiled 4 x 4 (tiling shows at
once) and blended against every other cover; a 5 x 4 block of hexes as the map would pick them.

| Check | By |
|---|---|
| Light from the upper left, two tones, ink weight within a tolerance, no stray pixels, a clean edge, the foot on the line | machine (`checks.py`) |
| Size within 5 % of the kind's size; palette within a distance of the locked palette | machine |
| A ground seam invisible (edge difference under a limit); no brightness slope; no shape larger than a sixth of the tile | machine |
| Reads at 50 %; belongs to the same hand as its neighbours; no modern or wrong-period detail; nothing that reads as text | art director |
| The block reads as countryside, not wallpaper | art director, then the owner for the first sheet of each kind |

---

## 9. The small first test

**What is built** (and nothing else): the ground layer only, on north Italy, in summer, with the existing objects on
top, behind a setting.

1. **Three probes first** (a day, throw-away tools in `godot/tools/probes/`): (a) screenshots of `close-1` with the
   tint, the veil, the shade and the ground fringe switched off one at a time, to prove where the patches come from;
   (b) `probe_ground_array.gd`: a `Texture2DArray` in a canvas shader on the Compatibility renderer; (c) the frame
   time of a throw-away version of the shader, full screen at 1080p.
2. `ground-1`: the 8 textures and the style sheet through the pipeline of section 8 (the first real run of it).
3. `GroundSplat`, `GroundBlend` and its shader, `MapSceneLook`, the soft veil and tint edge, the tests of 3.6 and 7.
4. The setting **`map/ground_look`**: `tiles` (default) or `blend`, on the Map page and in the Layers popover.

**How it is judged:** four pictures side by side at 1280 x 720, 200 % and 100 % zoom: the two reference views
(`close-1`, `ridge-1`), today against the blend, with mockup A beside them.

- The art director signs: no hex edge can be traced in open country; each hex's cover is still named correctly by
  someone who has not seen the map; it is the same hand as the objects on it.
- The numbers: `blend_frame_*` within the limits; no existing row moves with the setting off.
- The owner looks last and says go, change or stop.

**Rollback:** the default is `tiles`. With it, no new node is made, no new texture is loaded and the goldens are
byte-identical (a test checks that the scene tree is the same). Removing the feature is deleting the new files and
one setting. If the owner says stop after the test, the code can stay dark or go; nothing else depends on it.

---

## 10. Phases

Each phase is its own set of small tasks, ends playable with the setting off unchanged, and ends with a picture for
the owner. A refactor never rides with a behaviour change.

| # | Phase | Size | What | Tests |
|---|---|---|---|---|
| P0 | Probes | S | The three probes of section 9; the numbers written down | none (throw-away) |
| P1 | **The first test** | M | Section 9: ground blend, summer, north Italy, the setting, the pipeline's ground half | `test_ground_splat`, `test_ground_splat_fog`, the shader-against-core picture, `bake_map_look --check`, goldens unchanged with `tiles` |
| P2 | Ground, finished | M | Seasons and the three winters as tints and snow; half quality; the soft fog edge (F5); `perf_blend.gd` and the rows of 6.5 on the made-up Europe; goldens for `blend` | season cases, the fog tests again, the perf rows |
| P3 | Recipes | M | `HexLook`, `MapLooks`, `LookKinds`, `look_report.gd`, the override check in `build_map.gd`. **No picture changes**: it is data and a report | `test_hex_look` (pinned digest, own-hex rule, overrides), `test_look_repetition` on recipes |
| P4 | Nature as sprites | L | `MapScatter`, `ScatterLayer`, trees, hills, peaks along crests, scree, marsh; code-drawn pieces first, painted sheets as they pass the gate | `test_map_scatter` (stable lists, clear of rivers, roads and footprints, crest rule), repetition counts, `scatter_*` rows, fog F2 |
| P5 | Towns and works | L | Town forms from parts, levels 1 to 5, castles, fields and works by family and level 0 to 3, siege and fallen looks, hand overrides for the named cities | form table cases, the additive rule (level N holds level N-1), siege fog F4, repetition limits for towns |
| P6 | Proof and switch | M | The middle zoom's detail levels; the made-up Europe and an Earth-size made-up map measured; the art director's release side-by-side; the default becomes `blend` **on the owner's word** | every row of 6.5, the windowed run on real hardware, a soak with the setting on |

P1 to P2 answer "the tiles are not blended". P3 to P5 answer "never repetitive". Either half is worth shipping alone.
This work is the "ground splat shader" and "trees one by one" items already listed for M14 Map look II; it does not
start before the open bug issues are fixed, and where it sits against M12 and M13 is question 6.

---

## 11. Risks

| Risk | What we do |
|---|---|
| The painted pieces do not match each other or today's art | The locked style sheet, the machine checks, the contact-sheet gate; code-drawn pieces stay as the fallback for any kind that fails |
| The blend makes covers hard to tell apart (a rules problem dressed as art) | The pure middle of every hex; the "name the cover" check in the first test; `BLEND_PX` is one number |
| Two homes for the weight rule drift apart | The shader-against-core picture test; the constants are set as uniforms from `GroundSplat`, never typed twice |
| A weak graphics card cannot run the shader at 60 frames | Measured in P0 before anything is built; the cached-chunk fallback of 6.1; the setting |
| Towns built from parts look mechanical | The first town sheet goes to the owner before the rest is made; hand overrides for the great cities |
| A later change of the recipe rule changes an old game's map | The version number and the pinned digest (5.2); said in the release notes |
| The object layer is a second renderer beside `TileMapView` for a while | One setting switches both; P4 and P5 each remove layers from the old fill; the old layers are deleted only after the default has switched and a release has shipped |
| AI-made art and the store | Question 1, asked now; the provenance file from the first picture |
| Scope creep into rivers, roads and coast | Listed as non-goals; they stay M14 |

---

## 12. Questions for the owner

Only look and scope. Each has a recommendation.

1. **Painted art in the game.** The ground textures (and later the pieces) would be made with an image model and
   finished by our tools. Steam asks games to say so on the store page, and our credits must say so too.
   *Recommended: yes for the ground textures now; decide the pieces after you see the first piece sheet.*
   Other: keep everything code-drawn (the blend still works, the ground stays plainer).
2. **How soft.** Mockup A (one painted landscape) or mockup B (lighter, ink and wash)? *Recommended: A, as you said
   the ridge looks cool; the first test shows it in the real game before anything else is made.*
3. **The fog's edge.** With the blend on, should the edge of the unexplored land and of the "not in sight" shade be
   soft and uneven too, or stay a clean hex line? *Recommended: soft in the Terrain view, clean hex lines in the
   Owner view and the data views.*
4. **Towns.** Built from parts so every town differs and grows in place, or painted whole (fewer, prettier, but the
   same picture comes back and a level-up swaps the whole town)? *Recommended: from parts, with the great cities
   set by hand.* A share of round walls of about 30 % of walled towns: right, or fewer?
5. **The middle zoom.** Should the blend and the new objects also show at the middle zoom, or only close in?
   *Recommended: both, with small things dropping out as you zoom out; judged in P6.*
6. **When.** After the first test: carry on straight to the finished ground (P2), or park it until after the 0.3.0
   release? *Recommended: P1 and P2 now (they are small and answer your comment); P3 to P5 as their own release.*
7. **Seasons.** Are tinted seasons enough for the ground (cheap, instant), or do you want a separately painted
   autumn? *Recommended: tinted; the art director says after P2 whether autumn needs its own set.*
