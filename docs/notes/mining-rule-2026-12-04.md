# Mining rule, 2026-12-04

## Revision (owner decision, same day): add-only

The owner ruled that the 1480 start must stay exactly as on master. Two rules now exist side by side:

- **The map generator keeps the old rule**: a mine or quarry at stage 3 needs a town within two hexes. The search in
  `WorldImprove` (`_domain_of`) calls `ImproveRules.cell_allowed(..., generator = true)`.
- **The player's rule is the new one**: a mine or quarry at stage 3 needs no town (it keeps the stage-2 place rule).
  The player's upgrades (`upgrade_check`, `build_check`, `build_options`) and the improve card use the default
  (`generator = false`). `violations()` uses the default too: the old rule's worlds satisfy the relaxed one.
- **Measured**: the 1480 start with the current code equals master's start. A state dump of `Game.new_scenario` / the
  economy fixture game (seed 1480, no pin) has the same digest, the same `main_use` and `level` rows, the same goods rows
  and the same by-family and by-level counts on master cfb5b02 and on this branch.
- **Effect for the player**: mines and quarries at stage 3 can be reached only by upgrading a stage-2 mine or quarry
  that already stands within two hexes of a place. A new stage-3 mine or quarry is still not built on a hex with no town.
  Generated worlds are unchanged.
- **Tests**: the fixture pin is removed (`economy_fixture.gd`, `economy_districts_1480.gd`, the pinned flags of the
  AI, people and insights fixtures) and the test re-pins that existed only because of the pin are reverted to master.
  What is still new: `test_world_improve_cells.gd` (the player's rule, and the generator's rule for the same hex),
  `test_refill_close.gd` (the refill invariant), `test_world_improve.gd` line for the smelter (generator flag), and the
  refill order in `season.gd`. The top-stage bound in `test_world_improve.gd` is master's, unchanged.

The sections below are the first version of this note. Where they say the 1480 goods were pinned, or that a test was
re-pinned for the pin, they are superseded by this revision.

## What changed

- **The rule.** Mines and quarries at stage 3 no longer need a town within two hexes. They keep the stage-2 place rule
  (a place within two hexes), the terrain, height and pair rules, and the costs. Non-mining families are unchanged.
  Code: `godot/core/systems/improve_rules.gd` (`cell_allowed`, `cell_reason`: the `town > 2 and not mining` test).
- **Card text.** `godot/core/views/improve_card_parts.gd`: `_reach_lines` drops the town line for mines and quarries at
  stage 3, and `_reach_words` gives them the place text.
- **Refill invariant fix.** `godot/core/game/season.gd`: `Military.refill` now runs before `StatsSystem.season` (it was
  in `ready_units`, after the stats step). Regression test `godot/tests/core/test_refill_close.gd`: fails on master
  (19650 vs 19700 and 99900 vs 99850), passes on this branch.
- **Tests.** New `godot/tests/core/test_world_improve_cells.gd` (cell rules for the mine and quarry change). Re-pins
  listed below. Spec text tidied in `docs/architecture/m4-build-spec.md` (the reach paragraph).

## The refill invariant bug

The stats step read the garrison and unit totals before `Military.refill` had put the season's men back, so the
invariant (stock plus field equals the total) broke by one refill's worth. Moving the refill ahead of the stats step
restores it. The test reproduces the break on the master copy and passes after the move.

## Fixture pin and why

The goods districts of the 1480 game are the output of the improvement search, which moved with the rule. The economy
tests' pinned numbers (4.15 and the people and AI tests built on them) stand on the master set, so the 1480 games now
pin the goods districts to master's set:

- `godot/tests/fixtures/economy_districts_1480.gd` holds the set, one triple per district (index, family, level),
  generated from a state dump of master cfb5b02. The first pin lacked the vineyard at (7, 12), index 259; it is in now.
  The pinned worktree dump equals the master dump (digest, by family, by level, goods rows).
- `godot/tests/core/economy_fixture.gd`: `new_scenario(d, seed, pinned)` and `pin_goods(g)`. `game()` pins unless
  `pinned` is false. `PeopleFixture.genoa` and `AiFixture.watch` take the same flag and route through it.
- Only seed 1480 is pinned. The shell app (`Session.new_scenario`) cannot be pinned without a production hook, so the
  shell tests that need master's districts pin the game they hold (see below).

A game that a replay rebuilds (`Replay.run` calls `Game.new_scenario` with no pin) must be unpinned on the live side,
or the digests differ. Those games are unpinned.

## Every re-pin, with reason

Pinned-fixture callers that were changed to `pinned = false` (replayed games; both sides must be the same game):

| File | What | Reason |
|---|---|---|
| core/test_army_regroup.gd | `test_replay_gives_the_same_digest` game | replayed by `Replay.run` |
| core/test_war_savoy.gd | `_g` game | replayed |
| shell/test_army_multiselect.gd | merge and split game | replayed |
| core/test_replay.gd | `_armies_played`, `_grown` (PeopleFixture.genoa), `_ai_played` (AiFixture.watch) | replayed |
| core/test_muster.gd | `test_replay_of_a_played_game_stays_equal` | replayed |
| core/test_barracks.gd | `_played` | replayed |
| core/test_barracks_build.gd | `_game` | replayed |
| core/test_capitals.gd | `_game` | replayed (transfer test) |
| core/test_capitals_war.gd | `_game` | replayed |
| core/test_queue_loss.gd | `_game` | replayed |
| core/test_recruit_queue.gd | `_game` | replayed |

Direct generator calls that now pin the goods set (the test's game must match the economy numbers):

| File | What | Reason |
|---|---|---|
| core/test_economy.gd | `before_all` game and `test_district_output_uses_...` game | direct `Game.new_scenario` (unpinned) against 4.15 numbers |
| core/test_economy_season.gd | `before_all` game | same |
| core/test_season_summary.gd | `_g` (before_all) and `_rich_game` | same |
| core/test_military.gd | `_started` helper | compared with `EconomyFixture.game()`, so it is pinned too |

Expectations re-pinned to the unpinned world (the shell app plays the generator's own districts):

| File | What | Reason |
|---|---|---|
| shell/test_app_flow_m4.gd | card action `upgrade` at (5, 15) becomes `build` | the mine-rule search leaves (5, 15) unbuilt in the unpinned game, so the card offers a build; the test still checks the card opens and no work begins |
| shell/test_five_questions.gd, test_app_flow_m45.gd, test_study_readonly.gd | reference `InsightsFixture.genoa_1483(false)` | the app's game is unpinned, so the reference is too |
| shell/test_work_marks.gd | `EconomyFixture.pin_goods(game)` after `Session.new_scenario` | the test needs a Genoa piece to upgrade, which exists only in master's set |
| core/test_world_improve.gd | top-stage bound | re-pinned to a fifth (measured 10/59, 7/58, 3/58, 9/54 on seeds 1, 2, 3, 1480) |

No assertion was loosened: each change picks the game the test means, or the action the world offers.

## Player-visible effect

- Mines and quarries can now reach stage 3 on any hex that has a place within two hexes, whether or not a town is
  near. More hills and rock hexes can become stage-3 mining districts, and the card for them no longer asks for a town.
- The share of goods reaching stage 3 has not been measured in this branch yet. The only measured numbers are the
  top-stage counts above.

## Open

- Share of goods reaching stage 3 (above): needs a measurement, master against this branch, over several seeds.
- Shell-app tests that need master's districts pin their own game; a hook in `Session.new_scenario` would be cleaner
  but is production code, so it was not added here.
