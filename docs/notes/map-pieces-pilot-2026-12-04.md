# Map pieces pilot (2026-12-04)

Branch `map-pieces-pilot`, base master 517a698. An opt-in pilot: painted pictures (Gemini, round 2 woods and towns,
round 1 fields and mountains) stand on the close map where the code-drawn trees, relief, settlements and goods fields
would be. Default off: with the switch off the map fills exactly as before.

## Switch

- Setting `graphics/map_pieces_pilot` (bool, default false, `page: ""`, so no options row yet; set it in the settings
  file to try it). It is read when a map opens (`PilotPiecesLayer.begin`), not live: toggling needs a new map open.

## What hooks where

| Piece | File | What it does |
|---|---|---|
| Choice rules (pure) | `godot/core/views/pilot_pieces.gd` | `picture_of(map, state, hex)`: town by level, goods field by family (hash for the rest), mountain by relief and height band, woods by cover; `blank()` clears the replaced layers (relief, six tree wedges, piece layers); `files()` lists the 29 pictures. |
| Sprites (shell) | `godot/shell/mapview/pilot_pieces.gd` (`PilotPiecesLayer`, a child of `View`) | `begin()` reads the switch, builds one Sprite2D per picture hex (bottom centre on `MapTiles.cell_centre`, width = share of a hex, mirror by hash, linear mipmap filter), y-sorted, and returns the fill callable that blanks the replaced layers. |
| Fill hook | `godot/shell/map/map_scene.gd` `_setup` | the `begin_fill` provider is `_pilot.begin(...)` (one line, plus one `@onready`). map_scene.gd is exactly 800 lines. |
| Scene | `godot/shell/map/map_scene.tscn` | node `View/PilotPieces` with the script. |
| Ordering | `godot/shell/app/app.gd` | `configure(_settings)` now runs before `add_child`, so `_ready` opens the map with the settings (before, the first fill saw no settings and the pilot stayed off). |
| Setting | `godot/shell/app/settings_schema.gd` | `graphics/map_pieces_pilot`. |
| Assets | `godot/assets/map/{settlements,trees,fields,relief}/` (29 PNGs, long side at most 256 px, mipmaps on), `manifest.json`, `provenance.json` | cut from `C:/hxr/gemini/cut/{towns2,woods2,fields,mountains}` by `C:/hxr/tools/cut_sheet.py` (woods also choked at the edges). |
| Probe | `godot/tools/probes/probe_pieces_pilot.gd` | windowed screenshot tool; not run this session (see below). |
| Tests | `godot/tests/core/test_pilot_pieces.gd` (9), `godot/tests/shell/test_pilot_pieces.gd` (5) | rules, determinism, files on disk with mipmaps, switch-off identity with `MapCells.fill_hex`, blanking, sprite placement. |

## Screenshots

Zoom 1.5, real north Italy map, windowed probe, one window at a time. Files in `C:/hxr/shots/pieces/`:

- `pilot-on-genoa.png`, `pilot-off-genoa.png` (Genoa at hex 8,13)
- `pilot-on-milan.png` (Milan at hex 9,9; no OFF picture of Milan made)
- `pilot-on-alps.png`, `pilot-off-alps.png` (the highest hex, 6,6: mountain area)

Verdict from the pictures:

- Towns: read well at one hex; the walled towns sit right. In the Alps shot the walled towns repeat too often, so a
  map full of them looks like a stamp pattern.
- Mountains: too heavy. The snowy peaks are much larger and higher in contrast than the flat code-drawn hills, and they
  overlap their neighbours. They clash with the flat ground.
- Fields: the round plots read as stickers on the green. Their own tan edge does not match the ground, and they cover roads.
- Woods: the clumps are sparse next to the code-drawn forest on the Genoa hills, so the forest reads thinner.
- No mauve seams visible at this zoom.

Not done: no screenshot of a wood-heavy area and no scaling pass; the sizes are one hex (fields, woods) and 1.2 hex
(mountains).

## Known problems (to check on the first real look)

- Woods 2, 3 and 5 still show a faint mauve line along the bottom edge after the choke; the other six are clean.
- Fields and mountains are round 1 pictures; `cut/README.md` already notes a mauve edge on mountains 1 and 2.
- Woods and towns are drawn at full hex width with bottom-centre anchoring, so a piece overlaps the hex below. Not checked.
- Sprite count: one Sprite2D per picture hex; not measured on a full map.
- The picture size is 1 texel a map px at 104 px per hex (the standard asks 2 texels for standing things); the art test
  was not run.
- Only woods hexes (cover `woods`) get a wood picture; woods wedges on farmland stay code-drawn.
- Farmland with no goods family keeps its code-drawn art; timber, castles, mines and harbours keep theirs.

## Owner questions

1. Does the pilot's look (sizes, the clumps on the hex, the towns) fit the close map, or do the pictures need a smaller
   share of the hex?
2. Shall goods fields replace only farmland hexes, or also grassland?
3. Hash variants or variants by the map seed? (Now: by hex only; `MapTiles.pick` takes no seed.)
4. Should the switch get an options row, and should it apply live?

## Licence and credit (TODO)

The pictures are AI-made (image model, outside the repo). Owner to decide the licence and the credit line. TODO owner:
write the credit line and licence for the Gemini map pictures in `godot/CREDITS.md`; `godot/assets/map/provenance.json`
holds the licence field as a TODO.
