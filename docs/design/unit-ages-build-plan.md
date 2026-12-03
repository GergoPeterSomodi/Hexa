# Unit looks for the three ages: build plan (issue 519)

Art only. The rules (which unit exists in which age, what it costs, how it fights) stay in issue 492.

## In plain words

- The owner approved Style A (clean ink, flat colour). The picture sheet shows nine looks in three ages: infantry (pikemen, arquebusiers, musketeers), cavalry (knights, lancers, hussars), artillery (bombards, culverins, demi-cannons).
- The game draws four looks today: pikemen, crossbowmen, knights, bombards. Pikemen, bombards and crossbowmen already match Style A and stay as they are. The knight is redrawn (no sword, new horse). Six looks are new: arquebusiers, musketeers, lancers, hussars, culverins, demi-cannons.
- The country colour is only a tint, so Savoy red and Milan blue (and every other country) come from the same picture.
- Nothing new appears in a game until a unit uses the look; the unit lists wait for issue 492. After this work the art is in the game's picture kit, shown in a preview sheet and covered by tests, and the first unit that names a look shows it with no further art work.
- The six new looks cost about 0.42 MB of picture memory at normal size (1.7 MB on sharp screens). The kit is 0.17 MB under its 4 MB limit today. The cheapest honest answer is to raise the limit to 5 MB (20 MB for sharp screens). Details in section 3.
- Needs the owner: section 5 (three questions).

## 1. Figures today, figures new, how a token picks one

| Look | Today | After | Age on the sheet | Unit def that shows it |
|---|---|---|---|---|
| Pikemen (`fig_infantry`) | yes | unchanged | 1 | `pikemen` (era 1) |
| Crossbowmen (`fig_missile`) | yes | unchanged (not on the sheet) | 1 | `crossbowmen` (era 1) |
| Knights (`fig_cavalry`) | yes | redrawn on the new horse | 1 | `knights` (era 1) |
| Bombards (`fig_artillery`) | yes | unchanged | 1 | `bombards` (era 1) |
| Arquebusiers, musketeers | no | new | 2, 3 | none yet |
| Lancers, hussars | no | new | 2, 3 | none yet |
| Culverins, demi-cannons | no | new | 2, 3 | none yet |

How a token picks its figure: every unit def already has a `figure` field (an icon name from `UnitDef.FIGURE_NAMES`) and an `era` field (1 to 3). `ArmyView._figure` takes the kind with the most men on the token and returns that def's `figure`; the other kinds become small discs (`_extra`). `ArmyToken` draws `<figure>_full` or `<figure>_simple` plus the `_tint` layer, and the far form draws `sign_<figure>`.

So the minimal data hook already exists: the figure is chosen by unit kind, through the def's `figure`. No new field is needed for art. Plan: extend `FIGURE_NAMES` from four to ten (new names `fig_arquebusiers`, `fig_musketeers`, `fig_lancers`, `fig_hussars`, `fig_culverins`, `fig_demi_cannons`; keep the four old names so nothing is renamed), fix the validation text ("one of the four figure icons"), and let each new unit def (issue 492) name its look. A token whose main kind is an age 2 unit (for example arquebusiers) shows the arquebusier figure; it does not look at `era`. A mixed army shows the kind with most men and small discs for the rest, as now. "Best unit decides the look" would be a rule change, so it goes to issue 492; it is a one-function change in `ArmyView._figure`.

## 2. Porting Style A into `tools/ui_bake`

The approved sheet was built in layers: a copy of the game's own bake painter (identical to `figure_paint.py`, and its `pieces_units.py` is identical to the game's), then an extended man (hats, plumes, cloak, bandolier, musket arms), then the cavalry redrawn on a new horse. Port only the final functions, flattened, into:

- `pieces_units.py` keeps `KINDS`, the old four, the cell and box constants, and gets the extra options in `d_man` (all off by default, so pikemen and crossbowmen stay pixel-identical; the baked sha of the four old cells proves it).
- New `pieces_units_ages.py`: arquebusiers, musketeers (man parts, feather, musket, banner), culverins, demi-cannons (wheel, ring, barrel, trail).
- New `pieces_units_horse.py`: the shared horse (`horse`, `limb`, `hoof`, `bridle`, `reins`, `girth`, coat parameters for bay, dapple grey and dun) and the three riders: the redrawn knight (caparison, no weapon, hand on the reins), lancer (couched lance), hussar (shabraque, fur cap, sabre). It replaces the current `fig_knights` and `d_horse`.
- Each kind gets a `KINDS` entry: `(name, figure, far sign, small card form)`. Far signs: the scratch bake already has glyphs for arquebus, musket, lance, pistol (hussar) and culverin; the demi-cannon needs its own sign (or the culverin's, if the preview shows them apart).
- Full form is the painter at detail 2 with outline 1.6, simple form at detail 1 with outline 2.5; the tint layer comes from `split_tint` exactly as today, so the country colour is just the modulate, and `check_split_exact` gets a case per new cell.
- Each atlas widens by one 64 px column per kind (`unit_figures`, `unit_figures_tint` to 640 x 128 when all six are in; `unit_signs` to 240 x 24; `figures` to 320 x 32). Order: the old four first, the new six after, so existing icon indices never move.

Scale note: the sheet's "1x" row draws 1 px per box unit; the game's cell uses 0.9 and the token shows it at 57 px, about 0.8 px per unit. Fine detail (musket, hat band) will read a little smaller than the sheet's small row. The preview sheet in step 8 shows the real thing.

## 3. Picture budget (measured)

- Kit today (`ui_kit.json`): 1x 4,026,160 bytes of the 4,194,304 limit (168,144 left); 2x 16,104,640 of 16,777,216 (672,576 left). The 2x kit grows four times as fast, so it hits its limit too; the issue text only mentioned 1x.
- One kind costs, at 1x: figure layer 2 forms x 64 x 64 x 4 = 32,768 bytes, tint layer 32,768, far sign 2,304, card form 4,096, so 71,936 bytes. Six kinds: 431,616 bytes (1x), 1,726,464 bytes (2x). After the build: 1x 4,457,776 (4.25 MB), 2x 17,831,104 (17.0 MB). Over both limits.

| Option | Saves | Verdict |
|---|---|---|
| Raise the limits: 1x to 5 MB, 2x to 20 MB | nothing saved, headroom 0.75 MB (1x) and 3 MB (2x) | Recommended. Only one kit is in memory at a time (`KitTheme` picks 1x or 2x); 4.25 MB of textures is small next to the 8.3 MB menu background already freed in play and next to any phone or browser budget. The download grows only by the PNGs: about 45 KB at 1x and 100 KB at 2x for six more kinds (estimate from today's 28.7 KB and 65.7 KB figure sheets for four kinds). |
| Share the horse between the three cavalry | nothing | Rejected. The coats differ (bay with caparison, dapple grey, dun with shabraque), so the pixels are different; splitting horse and rider into separate sprites would add draw work for no memory gain. |
| Tint layer as a one-channel texture | about 245 KB at 1x | Not enough alone (1x would still be 18 KB over 4 MB) and needs a small shader; keep as a later option. |
| Draw some figures at runtime | n/a | Rejected. The painter is supersampled numpy art; the engine cannot draw it. |
| Smaller cells (48 x 64 for infantry) | about 8 KB a kind | Not worth the layout churn; cavalry and cannons need the full cell. |

Changes for the raise (one small group): `KIT_1X_BUDGET_BYTES` and `KIT_2X_BUDGET_BYTES` in `tools/ui_bake/checks.py` and their message text, `kit_1x_mb` and `kit_2x_mb` in `godot/tests/perf_ui_budget.json`, the tests in `tests/test_bake_ui.py`, and the "4 MB / 16 MB" lines in the architecture docs (m12 spec and the ui style spec).

## 4. Build order (each step is one pull request)

1. Budget raise (section 3). Checks: `python tools/bake_ui.py --check`, `tests/test_bake_ui.py`.
2. Figure list and test hook: extend `UnitDef.FIGURE_NAMES` to ten and its message; new GUT test that every name in `FIGURE_NAMES` has `_full`, `_simple`, `_tint` icons, a sign and a card form in `ui_kit.json`; test that every existing def's `figure` resolves, `ArmyView` gives the main kind's figure and the extras for a mixed army (age 1 and age 2 fixtures built in the test, not in game data). Starts red for the six new names until steps 4 to 7 land, so it lands with step 3 (only the list of names that exist grows per step).
3. Shared horse and redrawn knight (replaces the current knight cell). Checks: bake with `--check`; sha of pikemen, crossbowmen, bombard cells unchanged; edge and split tests; 1x and 2x preview PNG; refresh of the knight in the screenshot goldens (list in the pull request).
4. Arquebusiers and musketeers (adds the `d_man` options, two signs, two card forms, atlas widens). Checks as step 3 plus old four cells still sha-identical.
5. Lancers and hussars on the shared horse. Check the lance tip stays inside the 64 px cell (`check_unit_pieces` edge rule).
6. Culverins and demi-cannons.
7. Far signs and card forms reviewed together on a preview sheet (nine looks, both countries, full, simple, far, card), committed as an image in `docs/design/images`; the owner looks once.
8. Optional, only if the owner wants it: a small age mark on the far token (the mockup's dots). Pure `ArmyToken` drawing from the main kind's def `era`; a token test per era.

Every step: `bake_ui --check`, determinism test (jobs 1 and 2 give the same sha), the touched GUT files (`test_unit_defs`, `test_army_view`, `test_company_card`, the token test), pyflakes on the bake files. GitHub runs the full set.

## 5. Risks and questions

Risks: the sha of the old figures must stay identical when `d_man` gains options (checked in step 4); cavalry is wide, so lance tip and sabre may touch the cell edge (checked in step 5); screenshot goldens change with the knight; the 2x kit crosses 16 MB if the limits are not raised in step 1; one source of truth: after the port the scratch generator is retired and the repo files are the only copy.

Questions only the owner can answer (a player notices them):

1. Memory: may the picture kit grow from 4 MB to about 4.5 MB (limit 5 MB; sharp screens 17 to 20 MB)? Recommended yes; the alternative is dropping detail on the new figures.
2. Do the figures get a little bigger on the map token? On the sheet the small row is 1 px per unit, in the game today 0.8; at 0.8 the musket and hat bands are small. Bigger means the disc, badge and stack layout move (a separate UI step).
3. Should an army show an age mark on the far token (small dots), and should the look follow the army's best unit or its biggest unit? Both can wait for issue 492; the plan builds neither now.
