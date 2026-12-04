# Map system step 1: trees, hills and peaks as connected objects (2026-12-04)

Branch `map-system`, base `map-pieces-pilot` b69044f. Answers the owner's verdict on the pilot: whole-hex stamps do not
fit together, so woods and mountains are no longer stamped per hex. They are objects placed in map space from the hex
data. Towns and goods fields stay as pictures for now (steps 2 and 3).

## Switch

- `graphics/map_art_next` (bool, default false; renamed from `graphics/map_pieces_pilot`, the one switch now turns on the
  new objects and the town and field pictures). Read when a map opens (`PilotPiecesLayer.begin`).
- Off: the fill is `MapCells.fill_hex` alone and no node is made. The test `test_switch_off_fill_is_the_plain_fill`
  checks every hex is byte-identical to `MapCells.fill_hex`.
- On: the ground relief layer and the six tree wedges are blanked on every land hex (`PilotPieces.blank_ground`) and
  `MapArtNextLayer` draws the objects instead.

## Design

| Part | File | What it does |
|---|---|---|
| Objects (pure) | `godot/core/views/map_scatter.gd` (`MapScatter`) | `objects(map, state)`: trees, hills, interior peaks and crest peaks, STRIDE 6 floats each (x, y, kind, variant, scale, tint), map px |
| Sprites (shell) | `godot/shell/mapview/map_art_sprites.gd` (`MapArtSprites`) | Draws every sprite in code once per process: 8 kinds x 3 variants, 96 px canvas, 2 px ink outline, two-tone faces lit from the upper left |
| Layer (shell) | `godot/shell/mapview/map_art_next.gd` (`MapArtNextLayer`) | One MultiMeshInstance2D node per sprite in use, instances sorted by y, colour per instance for tint |
| Hook | `godot/shell/mapview/pilot_pieces.gd` (`PilotPiecesLayer`) | Owns the art layer; begin() builds it when the switch is on; the fill blanks the ground relief and trees |
| Pilot rules | `godot/core/views/pilot_pieces.gd` | Woods and mountain stamps removed; towns and fields only (13 files) |

### How the scatter works

- **Trees and hills** are a jittered lattice in map px (cell 22 px, jitter 35 % of a cell, so no two points of
  neighbour cells touch). A lattice point is kept when a hash is below the density at that point.
- **Density** is continuous: the pull-weighted mean of the field over the point's hex and its six neighbours, with the
  pull `(1 - (d/78)^2)^2`. A hex's middle is pure, the border is a blend, so no hex edge appears in the density (the
  test `test_the_density_has_no_hex_border` checks the step per pixel across every border).
- **Density by cover:** woods 0.9, farmland 0.14 (sparse groves), grassland 0.10, marsh 0.05, rock 0.04, tundra 0.03,
  snow and sand 0. Above 1800 m no tree. Hills on relief 3 (0.45) and 4 (0.55).
- **Shore:** a hex with sea beside it keeps 30 % of its density; trees thin out at the coast.
- **Species** by height and coast: olive on coastal farmland and grassland below 400 m, cypress on coastal woods,
  conifer above 1300 m or on rock and snow, and a hashed mix of broad and conifer from 700 m.
- **Exclusions** (`blocked`): no tree or hill within the hex's half width (52 px) of a built hex's centre, and none within
  12 px of a river or road edge (roads of quality 2 and up), so the canopy stops short of the water and the track.
- **Peaks on the crest:** every crest edge between two land hexes gets peaks every 24 px along the edge, jittered 4 px
  off the line, size by the height (a line from one hex's height to the other's). Kind by the higher relief, as the
  code tiles pair them: relief 6 snow, 5 rock, 4 green. Skipped next to built hexes.
- **Interior peaks** of a range (relief 5 and 6 away from a crest): density 0.22 and 0.30, kind rock or green by relief
  (the code tiles' pairing), and snow where the height is 2000 m or more.

The seed is a whole-number hash of the lattice cell and the mode (no `core/rng.gd`, so replays and digests hold). The
objects are not saved: the save format is unchanged (`SaveFile.FORMAT` not touched).

## What is hand-drawn

Every sprite is drawn by code in `MapArtSprites` (no image file, no Gemini picture): broadleaf crowns (two lobes, three
variants), conifers (three stacked tiers), olive (squat crown and a twisted trunk), cypress (narrow column), hills
(two rounded mounds), and peaks (a main triangle with a shoulder, a snow cap on the snowy kind). All share one ink colour
and one light direction. Mirror and tint vary per object. The crops from `C:/hxr/gemini/cut/woods2/` were not used:
the sprites are simple enough to draw, and it keeps one style.

## Performance (headless, north Italy 21 x 19 = 399 hexes)

Measured with a scratch script (`MapScatter.objects` and `MapArtNextLayer.begin`, not kept in the repo):

- objects: 1366 (trees, hills, interior and crest peaks together; the split by kind was not counted), 8196 floats, 32 KB
- scatter time: about 120 ms cold and warm, after the per-map context and the index arithmetic (was 620 ms)
- draw calls: 22 MultiMesh nodes (one per sprite in use), at most 24
- textures: 24 canvases of 96 px with mipmaps, built on first use

**Risk:** the scatter is linear in the map area. A 300 times larger map (Europe-size) would take on the order of 30 s on
map open. Before any bigger map this needs chunked building (per chunk of the view, as the fill does) or a baked cache.
Not done in step 1; it is the first item of step 2.

Frame cost was not measured (no frame-time counter run on the close map yet); the windowed probes at zoom 1.5 and 3 ran without a visible stall, which is not a measurement.

## Discrepancies found and fixed on the real map

- Cypresses stood on a harbour hex and on the water edge: fixed by the built-hex test on all seven hexes and the shore
  factor.
- Canopies crossed the road and the river by a few px: the gaps are 12 px now.
- Ranges were bare away from the crest: interior peaks added.
- Sprites were drawn upside down (a 2D canvas has y down, the quad's top is its +y): the transform's y axis is flipped.

## Remaining discrepancies (not done)

- **Y-sort across kinds:** each sprite is its own MultiMesh node, so a conifer and a broadleaf on overlapping cells draw
  in node order, not y order. Within one kind the order is by y. One atlas with a shader would fix it.
- **Foothills and scree** at the foot of the ranges: not done. Ranges meet the lowland with a hard line of peaks.
- **Seasons:** no snow line by season; snow is by height (interior) and by relief (crest). Seasons stay as tints.
- **Peaks look plain.** The pyramids have two flat faces and little detail. The old stamps had more life, and the
  owner may find the peaks too stiff.
- **Built hexes:** trees and hills are kept out of a built hex's half width, and with the switch on the old code-drawn
  tree wedges and relief are blanked on every land hex, so a farm or town hex has no hedgerow trees at its centre now.
  Acceptable for step 1; to revisit with the goods fields in step 3.
- **Old assets:** `godot/assets/map/trees/` and `relief/` are no longer used by code; kept for reference, to delete in step 2.
- **Test of the look** is by eye: no automated check of the sprites beyond their pixels (ink present, canvas painted).

## Tests

- `godot/tests/core/test_map_scatter.gd` (11): determinism, the kinds present, sane kinds and sizes, objects inside the
  map box, woods denser than farmland per hex, no density step across a border, no object in a built centre or on a
  river edge (`blocked`), the edge geometry, every crest edge has a peak at its middle, crest peaks on their line.
- `godot/tests/shell/test_map_art_next.gd` (5): switch off builds nothing, switch on draws every object once, every
  sprite paints a good share with ink, instances stand on their base, the textures build.
- `godot/tests/core/test_pilot_pieces.gd` (8) and `godot/tests/shell/test_pilot_pieces.gd` (5): updated for the 13 files
  and the removed stamps; the switch-off identity and the blanking kept.

## Checks (final state)

- Full GUT run (`tools/run_gut.py core shell`): core 255 scripts, 3237 tests, 3234 passing, 1 failing, 2 pending;
  shell 200 scripts, 2262 tests, 2257 passing, 1 failing, 4 pending. Both failures are the known CRLF cases the brief
  allows: `tests/core/test_move_preview.gd` (warning-tone toast, line 608) and `tests/shell/test_odds_card.gd:246`
  (full card fits a 1280x720 window). Both are listed in `docs/notes/roads-rules-out-2026-12-04.md:124-126`.
- `tools/lint_godot.py godot`: 1061 files, 0 findings.
- `godot/tools/check_scripts.gd` (headless): 996 scripts, 0 failed.
- `tools/art_check/check_map_art.py`: no new breaches (the known half-tile items are unchanged).
- Line counts: `map_scatter.gd` 393, `map_art_sprites.gd` 172, `map_art_next.gd` 82, `shell/.../pilot_pieces.gd` 116,
  `core/.../pilot_pieces.gd` 84; all under the 800-line limit.

## Screenshots

`C:/hxr/shots/mapsys/` (windowed probe, one window at a time; all re-rendered on the final state; zoom 1.5 unless said):

- `pilot-on-genoa.png`, `pilot-off-genoa.png`: Genoa, switch on and off.
- `zoom3-on-genoa.png`, `zoom3-off-genoa.png`: the coast with woods and the harbour, zoom 3.
- `pilot-on-alps.png`, `pilot-off-alps.png`: the Alps.
- `pilot-on-milan.png`, `pilot-off-milan.png`: Milan.

## Verdict

- **Woods (Genoa hills):** better than the pilot's clumps and continuous across the hex borders: no hex-shaped edge is
  visible in the tree field, and the forest runs up to the road and the river with a gap. The broadleaf crowns are
  readable at zoom 1.5. Roughly as dense as the old forest, a little more regular.
- **Coast:** trees thin at the shore and stop at the harbour. Better than the old wedges on the coast.
- **Mountains (Alps):** ranges read as ranges and have peaks where the old map had a bare range. But the peaks are
  plainer than the old map's shaded ranges with snow, and the masses are thinner. **Not yet better than today's Alps.**
- **Overall:** the woods and the seams are the step that works. The mountains need a second pass (shape, foothills,
  masses) before the owner should judge the look.

## Owner questions

1. Peaks: do the plain pyramids pass, or should step 1b give them a shaped silhouette and foothills before the look is judged?
2. Snow: by height only (now), or a snow line by season from the climate (step 2)?
3. Switch: one switch for the new objects and the towns and fields (as now), or a separate switch for the objects?
4. Trees next to a town: is the half-hex gap right, or should the town keep its woods on the far side?
5. Perf: a chunked build is needed before any map bigger than this one. Is that step 2's first item?
