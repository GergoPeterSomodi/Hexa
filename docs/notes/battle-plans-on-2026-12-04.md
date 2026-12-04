# Battle plans on (battle upgrade step 4), 2026-12-04

Branch `battle-plans`, worktree `C:/hxr/bplayon`, base master 517a698. Not committed; the planning session commits.

## What is built

- Each round a side plans one of four plans: Hold the line (default), Stand firm (pikes), Charge (horse), Bombard (shot and guns). The last plan stands if nothing is picked; Auto uses the last plan.
- The unit triangle: Stand firm beats Charge, Charge beats Bombard, Bombard beats Stand firm. Hold the line beats nothing and loses to nothing.
- The computer picks deterministically from the record and the state (`CombatCommander.pick`), with no luck stream beyond step 3.
- Plans replace the card deck. Each round's plans are kept in the record (two entries per side per round). Save format stays 10.
- A plan a side cannot use (Charge with no horse, Bombard with no shot) is greyed with its reason.
- The reveal: "X beat Y's Z." / "Neither plan beat the other." / "X and Y both held the line.", shown at the top of that round in the short log.
- Window: four cards along the bottom, keys 1 to 4, between rounds only. Code-first kit style; picture slots are empty (`picture` is null).

### Files

- Core (no engine calls): `godot/core/systems/combat_plans.gd` (`switched_on` now true), `godot/core/defs/battle_plan_def.gd` (NAMES, name_of, beats_of, loses_to), `godot/core/views/battle_plans.gd` (new: cards, card, fought_plan, maths, plans_of_day, reveal, shown), `godot/core/systems/battle_live.gd` (PLAN in orders, plan_state), `godot/core/views/battle_signs.gd` (plan signs), `godot/core/views/battle_window_view.gd` (reveal line).
- Shell: `godot/shell/screens/battle/battle_plan_card.gd` and `battle_plan_row.gd` (new), `godot/shell/screens/battle/battle_footer.gd` (ROW_LEFT 654, again and done hidden at init), `godot/shell/screens/battle/battle_words.gd` (of_plan hover card), `godot/shell/screens/battle_window_ui.gd`, `godot/shell/screens/battle_window.gd` (pick, keys 1 to 4, Fight round sends the pick), `godot/shell/screens/battle/battle_live_play.gd` (fight takes a plan).
- Tool: `godot/tools/war_report.gd` (`--plans=on|off`).
- Tests: new `godot/tests/core/test_battle_plans_on.gd` (10) and `godot/tests/shell/test_battle_plan_cards.gd` (6). Edited: `tests/core/test_battle_live.gd`, `tests/core/test_battle_width.gd`, `tests/core/test_battle_window_view.gd`, `tests/core/test_ai_war_aims.gd`, `tests/shell/test_battle_window_live.gd`, `tests/shell/test_battle_window.gd`.

## Test results

- Full suite (`tools/run_gut.py core shell`, run1), before the fixes below: core 3228 tests, 3222 passing, 4 failing, 2 pending; shell 2258 tests, 2253 passing, 1 failing, 1 pending.
- Of those 5 failures, 2 are the known CRLF ones (`test_move_preview.gd` in core, `test_odds_card.gd` in shell). The other 3 were caused by plans on and are fixed (below). The three fixed files pass when run alone: `test_battle_width` 13/13, `test_battle_window_view` 26/26, `test_ai_war_aims` 18/18. The full suite was not re-run after these fixes.
- Lint: `tools/lint_godot.py godot`: 1056 files, 0 findings. `godot/tools/check_scripts.gd`: 991 scripts, 0 failed.

## Test changes and why (no balance number re-pinned)

1. `test_battle_width.gd`: the key-list check now compares sorted keys. The dictionary order differed in the full run (the set of keys is the same, and the probe in isolation showed the expected order). Order is not a contract.
2. `test_battle_window_view.gd`: `_random_input(seed, plans := false)`. Only the traced-replay test asks for plans, because it is the one that must meet every plan factor. The dawn test's seeds were found without plans and break with them. The short-log check allows the reveal line (round lines: one reveal plus at most three).
3. `test_ai_war_aims.gd`: the in-reach attack scene is now `near_scene(2)` (was 3). With plans on, the commanded Venetian defender of 3 companies beat the 4-company attacker in that single fight. The test checks that an in-reach attack is fought in the AI's step and that the winner halts. The larger margin keeps that check. It is a scene change, not a balance change.

## Numbers

### Plan win rates (probe, 1000 seeds each, 3 lanes, even armies)

Attacker win % (attacker plan fixed, defender computer commanded, both sides even):

| Army | Hold | Stand | Charge | Bombard | Commander (attacker too) |
|---|---|---|---|---|---|
| mixed | 35.3 | 50.0 | 41.0 | 49.4 | 46.3 |
| horse | 35.0 | 69.0 | 41.1 | 35.0 | 49.0 |
| foot | 33.6 | 37.4 | 33.6 | 57.6 | 44.2 |

Plans-off baseline, same armies, Hold: mixed 47.4, horse 49.2, foot 46.1 (no commander, no plans).

Mean rounds per fight in the probe: mixed 2.6, horse 1.4, foot 3.3.

### War report (seeds 1-300)

- Plans on: 108 battles, attacker won 62, defender 46; assaults 15; mean 2.6 rounds; ends: broke 99, surrendered 1, withdrew 8.
- Plans off: 107 battles, attacker won 59, defender 48; assaults 10; mean 2.6 rounds; ends: broke 105, surrendered 1, withdrew 1.

### Soak (quick)

- AI suite: 3 games, 12 seasons, all ok (worst AI season 327 ms, under the 400 ms range).
- Passive suite: 2 games, 12 seasons, all ok.
- Europe: 1 game, 2 seasons, ok. Its AI season is 19.8 s mean; that is the known issue #440, not judged.
- The soak exit printed ObjectDB and resource leak warnings at engine exit. They are not from this step's changes; not investigated.

## Hold-the-line interpretation (to confirm with the owner)

"Hold the line equals today's digests" is taken as: with plans on and both sides on Hold, the fight equals today's fight with two extra commander draws per round taken out of the random stream (`resolve_day` always draws both). This is tested in `test_hold_the_line_with_plans_on_is_todays_fight_past_the_two_draws` over 40 seeds. The digests of plans-off fights are unchanged.

## Deviations and questions for the owner

1. **Stand firm against horse: 69 % attacker wins** (fixed plan against a commanded defender with horse). This is above the 60 % target. Options: lower `plan_stand_taken_permille` (800), or accept. Not re-pinned.
2. **Hold against the computer: 34-35 %** (target 40-50 %). With plans on, a commanded defender's plans (Stand, Bombard, Charge) give it real bonuses; plans-off Hold is 46-49 %. Accept the shift, or retune the plan numbers? Not re-pinned.
3. **Withdrawals rise from 1 to 8 per 300 seeds** with plans on. Not investigated; check in the playtest.
4. **Short log lines:** a round can now show four lines (the reveal plus up to three), where the old cap was three. Accept, or drop a line?
5. **Card second line:** the card's second line reads "Beats X. Loses to Y." in one sentence. Confirm this matches the wording the owner approved.
6. **Auto uses the last plan** (the brief's rule), not a fresh pick.
7. Hold-the-line identity (above): confirm the interpretation.

## Not built (later steps)

- The 10-round retune (BB15/BB16) and the computer's pull-out.
- Scouting, line-up, and age pictures (later steps).
- Picture slots on the cards are empty by design.

## Screenshots

One windowed run, temporary test removed afterwards:
- `C:/hxr/shots/battle-plans/01-cards-normal.png` (Hold chosen and lifted, Charge and Bombard greyed for the foot side)
- `C:/hxr/shots/battle-plans/02-card-chosen.png` (Stand firm chosen after key 2)
- `C:/hxr/shots/battle-plans/03-reveal-line.png` (after Fight round 1: "Neither plan beat the other." at the top of the battle log)
