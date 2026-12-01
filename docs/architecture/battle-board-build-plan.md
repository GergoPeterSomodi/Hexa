# Battle board build plan: battles played day by day on a board (issue 437, with 438)

Technical director, 2026-11-25; the owner's answers added up to 2026-11-30. **Status: a proposal; nothing starts before the
owner's go; no build task before the mockups (BB0) are approved. No question of section 9 is open:** the owner answered 2 and
4 on 2026-11-25; 1 on 2026-11-26 and 2026-11-27 (watch only, confirmed on 2026-11-30); and 3, 6 and 7 on 2026-11-30 (the
computer may pull out when losing badly; one click a round; typically about 10 rounds, cap about 15, men lost about as
today). 5, 8, 9 and 10 were not asked: their recommendations stand as defaults. Builds
`docs/architecture/battle-board-build-spec.md` ("the spec").

**When it runs.** After the moves build (issue 432, `docs/design/moves-in-the-month.md`; the owner's answer 6: decide 432
before the board; confirmed on 2026-11-25: moves ships first, and until the board exists battles are fought automatically). Group A may start once the moves build's spec is approved, because it touches only the fight and the
season's battles phase; group B and the later groups wait until the moves build has merged its walk and its `Battles.engage` call at idle
(the spec's section 3.6; the moves build has since merged, and spec 1.4 lists what its code changed). Before M9.5 and M9.
The split of the fight changes no balance number: with default orders every fight is today's (the spec's done-when 2).
**Two changes to the numbers come after that proof, and before group B:** BB16 adds the computer's mid-battle withdrawal
(spec R49) switched off, and BB15 retunes battles to about 10 rounds (spec 1.3, D24), switches the rule on with its tuned
number and measures balance once. The build changes the save format (spec R45).

**Task IDs** are `BB0` to `BB16` (BB16 was added on 2026-11-30 and sits between BB2 and BB15 in the order). **The sizes
below were set before the watch-only cut** (no fills, targets or stance switch) and are not re-estimated; BB1, BB4, BB6 and
BB9 should come out smaller, and BB15 is not sized yet.

**Superseded on 2026-11-30 by section 0** (the owner: "It should be simpler like eu4 and eu5 battles"). Sections 1 to 9
are the plan for the richer board and stay as the record; where section 0 differs, section 0 wins. The owner's plan in
plain words is `docs/design/battle-window-plan.md`.

---

## 0. The simpler window (2026-11-30): the build that replaces sections 1 to 6

**The owner's answers it builds on** (2026-11-30): watch only; Withdraw from round 2; Auto; one click a round; about 10
rounds, cap 15, men lost as today; the computer pulls out at 30 % when it cannot win; flee stays at 10 %; "simpler like eu4
and eu5"; a wider front; "12 is ok" (`stack_limit` 8 to 12); the approved simple mockup (`battle-simple.html`, the session's
mockups folder): a window centred over the map, company tiles with type signs and two bars, front and back rows facing each
other, reserve strips; "No need to add the projectile but rather for the cannons like a gunpowder thing when it's fired"
(that last wish is withdrawn: **the owner decided on 30 November 2026 that cannons have no effect**).
Defaults the owner did not object to: Save waits until a battle ends; End season stops at the player's battles.
**Added on 2026-12-01:** an ordered withdrawal is allowed only when the army can reach a hex of its own land to fall back
to (the owner: "Your own land"). So Withdraw is greyed also deep in enemy land, with the reason "no hex of your own to
fall back to"; the computer's pull-out (BB16) takes the same check. Standing Withdraw orders and beaten armies are as
before (spec, the amendment of 2026-12-01).

**As built, BB4** (what BB6, BB9 and BB9b build on): the window sets `Game.hosts_battles`; a walk that opens a live
battle says `live` and emits `battle_live`; `battle_day {hex, stance?}` and `battle_auto {hex}` fight it and answer
`{day, ended, record}`; each round emits `battle_day`; `BattleLive.live`, `blocked` (the guard's words) and
`record_so_far` are the reads.

**Main choices.**
1. **One new window, `BattleWindow`** (a `Screen`, centred over the shaded map, the mockup's layout), for live battles
   **and** for the review of finished ones. It is built first as the review (step 1: no rule change, today's records), so
   the owner uses it early; the openers that open the dock today open it; the dock (`BattleDock`) is deleted in step 6.
2. **No saving inside a battle.** Save and the autosave wait until it ends; a live battle is held in memory: no
   `battle/2`, no saved `season_stage`, no rebuild, no save at a dawn.
3. **One luck stream** (spec D2): while a battle is live nothing else may act.
4. The End-season battles wait in `Battles.fight_all` (the battles and `march_on` phases); the computer's at-once walks
   into the player's army wait for the battles phase (BB18).
5. **Up to 12 a side and a front of 3, 5 or 7 lanes** (spec 1.5, 1.6): `GameDefs.stack_limit` 12 and the width rules W1
   to W6 land together as **the first change of any number**, after the split and the width seam are proved identical to
   today on 3 lanes.
6. **The length retune comes after the width**, measured with it on, and adds one rule: a company leaves the line under
   `rout_morale` (start 200), which keeps the bigger army's reserve counting (spec 1.6).
7. **Effects:** a short pulse on the tiles that strike. **No cannon effect** (no muzzle flash, no powder smoke; the
   owner, 30 November 2026), no projectiles, nothing for crossbows. Instant under reduce motion.

**Cut, with the reason:**

| Cut | Was | Why |
|---|---|---|
| The board of the first mockup: matchup words (Strong, Even, Weak), triangle legend, round card with explanations | BB6 mostly, spec R24 to R27, D16 | The owner found it too busy; the approved mockup keeps per-tile losses, a hover card per tile and a few modifier signs (kept, BB23) |
| Shared widgets moved out of the dock; the dock's live mode | BB8, the earlier BB9 | One new window does both jobs; the dock is deleted |
| Save at any dawn and in the End-season wait; the rebuild | BB4 and BB5 parts, spec D3, D7, R8, R11, R22 (saved part), R45 | A battle lasts a minute and Auto ends it; the largest new risk |
| The five-mockup gate | BB0 | The owner approved the simple mockup |
| Openers for a live battle (army panel, Town tab row, badge, task flag) | BB10, spec R42 | The window opens itself; the finished-battle openers are redirected in BB24 |
| Options "Your battles: Auto"; the lone-garrison exception; the walk replay before a waited battle | spec D17, D19, R43, R44's first REPLAY | The End-season question and Auto cover it; later polish |
| The `orders` soak suite | BB12 | AI-only soak games have no player |
| From the width design: rotation, the unshaken second rank, guns at their own column, width techs and a general's trait, a joiner widening a fight | `battle-size-and-frontage.md` 4.1 to 4.3 | Rotation runs lines of pikemen to the cap (spec 1.5); the rest is not needed for "more units fight" |

**The tasks** (S about half a day of one worker, M a day, L two days; each done-when includes the checks of section 2's
preamble). Steps are the owner plan's steps.

| Step | ID | Size | Task | Done when |
|---|---|---|---|---|
| 1 | BB3 | S | **The perf baseline**, as section 2, plus the AI turn (`ai_orders` mean and p95) and the save size of the `ai` soak | the medians in the pull request |
| 1 | BB23 | M | **What the window reads** (`core/views/battle_view.gd`, pure) | Per side: men by type (foot, crossbows, horse, guns), front morale, killed this round and in total; per company: men of full, morale, the day's loss, lane and row (front, back: the reserve's first `width` companies, ranged first; reserve strip: the rest), routed ("Ran"); broken and empty lanes; the day's modifier signs from the hit's own factors (horse in the open or rough, pikes against horse, flank, veteran or elite, crossing, river, uphill, walls, pulling out); the hover lines of a company (kind, men, morale, attack, defence, strong and weak against, this round); fog as `of` (P: a witness given a company key) |
| 1 | BB24 | L | **The battle window, for finished battles** (art director reviews against the mockup) | New `shell/screens/battle_window.gd` and `.tscn` and widgets in `shell/screens/battle/` (company tile: type sign, men bar, morale bar, loss tag; reserve strip with "Ran N"; header; result card); the mockup's layout at 1280 x 720 and both UI scales, 3, 5 and 7 lanes (tested with fixture records); Fight round steps the record one day, Auto to its end, Esc closes; every opener of the dock (`war_requests.gd` `open_battle`, badges, log, Military page, army panel) opens the window; the hover rule (each tile, sign and number explains itself); no `Color(` literal; text 15 or larger |
| 1 | BB25 | S | **Strike pulse** | A pulse on striking tiles, 0.6 s a round, none under reduce motion; nothing for crossbows or guns (cannons have no effect: the owner, 30 November 2026); no projectile |
| 2 | BB1 | M | **The fight's split and Withdraw from any round from the second** (spec R1, R2, R5 to R7) | The 500-seed digests of the unsplit code committed first, on a frozen copy of today's numbers; equal after the split (P: one extra draw a day); Withdraw on days 2, 3 and 7; a standing day-2 Withdraw gives M7's frames; the record's `orders` replay (P) |
| 2 | BB19 | L | **The front of any width, held at 3** (spec 1.5, W1 to W6) | `combat_state.gd` (lanes sized by the input's `width`; `centre()`, `order()`), `combat_day.gd`, `combat_hit.gd`, `combat_input.gd`, `battles.gd` `input_of` (W2), `war_def.gd` and `war.tres` (`width_max` **3**, `width_steps`, ground caps), `battle_record.gd` (lanes of 3, 5 or 7), `battle_view.gd`; BB1's 500 digests equal (P: a rule change that moves a 3-lane battle); W2's table (P each row); a 7-lane fixture battle replays from its record; old records load |
| 2 | BB20 | L | **Twelve a side, 5 and 7 lanes on** (systems designer signs) | `game_defs.tres` `stack_limit` 12, `war.tres` `width_max` 7; before and after on today's other numbers: the `ai` and `europe` soaks (army sizes, AI turn mean and p95, men lost to hunger, wars and peaces, land shares, invariants), battle length and attacker-win curves for 3 to 12 companies a side on each width, save size and time; bands, odds words, soak and AI ranges re-pinned, every moved pin listed; the tests that name 8 (`test_military.gd`, `test_walk_room.gd`, `test_ai_queue.gd` and the others of spec 1.6) updated; an AI rule for 12-stacks only if hunger or the AI turn moves past spec 1.6's limits |
| 3 | BB4 | L | **The live battle at idle** | As before: `BattleLive` in memory in a runtime field of `Game`, not saved, not digested; the player's own walk opens it instead of `fight_now`; `battle_day {hex, stance?}` and `battle_auto {hex}` (spec R14, R15, R17); the guard refuses every other action, End season and Save (spec R10); the end through `BattleEnd.apply`; replay of a log with `battle_day` at idle gives the same digest |
| 3 | BB6 | S | **`BattleView.of_live`** | BB23's model of the live battle from its frames so far, same fog (spec R28) |
| 3 | BB9 | M | **The window's live mode** | Opened by `Events.battle_live`; the footer **Fight round** (Enter) and **Auto** (Shift+A) send the actions; one act a click; the round's effects then the new dawn; Esc and close ask "Fight the rest automatically?"; the result card names the end; map actions refused under the window |
| 3 | BB9b | S | **Withdraw** | Shift+W; greyed on round 1 and with no retreat, its reason as tooltip, its price from `WarDef` (spec R29); the result card names a withdrawal or "Milan pulled out" |
| 4 | BB16 | S | **The computer pulls out**, switched off | Spec R49 as amended; tested with 300 on a test `WarDef`; with 0 the digests and the soak's quick suite as BB20 left them |
| 4 | BB15 | L | **Battles of about 10 rounds** (systems designer signs) | Spec 1.3a, 1.5 and 1.6: start at hits x0.36, fire x0.2, flat drains x0.2, `morale_per_loss` 4, `battle_days` 15, `ai_withdraw_morale` 300, and the new `rout_morale` 200 (a lane company under it routs; `CombatDay.morale`); length, men lost, how battles end, and the attacker-win curve for 1 to 4 extra companies on 3, 5 and 7 lanes, before and after; the curve rises with the margin (no plateau); re-pinned once; **the odds words are fitted again** with the new length (spec 1.6a): extra companies on a front held at 3 lanes (walls and storming, marsh, snow, mountains) no longer lift the word where they do not lift the win share, and Poor in hills and woods wins as its word says (about 60 % today) |
| 5 | BB2 | M | **`fight_all` that can wait** | As before: stops at a battle the hook wants, goes on when called again; with no hook the season digests equal (P: a step that fights two) |
| 5 | BB18 | S | **The computer's at-once attacks on you wait for the battles phase** | As before: AI-only games unchanged; AI tests green |
| 5 | BB7 | L | **The End-season wait and question** | As before (spec R44 without saving and the first REPLAY, R47, R19, R23); the window opens at each wait; Save greyed with the guard's words |
| 6 | BB26 | S | **The dock deleted** | `battle_dock.gd`, `.tscn`, its tests and goldens removed; no reference left (`check_scripts`, the UI checks) |
| 6 | BB11 | S | **The monkey** | Fight round, Withdraw, Auto and Esc on a live battle; nothing but the battle actions while live; Withdraw enabled exactly when the check allows; never a live battle without the window |
| 6 | BB13 | S | **Perf rows** | `fight_ms` for 12 against 12 on 7 lanes and `battle_day_ms` within the budget set from BB15's baseline; the window's open and round step in `perf_ui` |
| 6 | BB14 | M | **Pictures, read-me, playtest list** | Against the approved mockup at 3, 5 and 7 lanes; README in plain words (the window, the width, 12 a side, Withdraw, Auto, the computer pulling out) |

**Total: 20 tasks, 6 L, 5 M, 9 S: about 21.5 worker-days.** Order: step 1 (BB3, BB23, then BB24 and BB25), step 2 (BB1,
BB19, then BB20), step 3 (BB4, then BB6, BB9 and BB9b), step 4 (BB16, then BB15), step 5 (BB2 and BB18, then BB7), step 6.
Step 1 needs no core rule change and may run beside step 2.

**Proved unchanged before each number moves.**
1. Step 1 changes no rule: the season and soak digests are untouched; `BattleView`'s old keys keep their values.
2. BB1: the 500-seed digests (frames, end, luck state) are recorded from the unsplit code first and come back after the
   split; the fixture keeps a frozen copy of today's numbers for good.
3. BB19: the same 500 digests with `width_max` 3 (a planning probe found 0 of 400 battles different); the soak's quick
   suite unchanged.
4. BB20 is the first change of any number (`stack_limit`, `width_max`): measured before and after, re-pinned once.
5. BB16 lands switched off: digests as BB20 left them.
6. BB15 is the second and last change of numbers: measured, re-pinned once. `test_combat_bands.gd` is edited by BB20 and
   BB15 only.
7. BB2 with no hook and BB18 in AI-only games: digests unchanged.

**Saves.** No format bump for any of it: `stack_limit` is data (old saves hold at most 8 a hex and load); a record's input
gains `width` (3 when absent) and its lanes take that length; records gain `orders` (empty when absent). Records grow with
the longer battles and wider lanes (spec 1.6 estimates the save about a fifth bigger); BB15 measures it. A live battle is
never saved.

**Reviews.** The technical director reads BB1, BB19, BB4 and BB7; the systems designer measures and signs BB20 and BB15 and
reads BB18's effect on the AI; the art director reviews BB24, BB25 and signs BB14; the code reviewer reads every task.

---

## 1. Groups, effort, order

S is about half a day of one worker, M a day, L two days.

| Group | Ships | Tasks | Effort |
|---|---|---|---|
| **Gate. The mockups** | five mockups approved by the owner (spec Appendix B) | BB0 | 1 M |
| **A. The fight's seam** | the split of `Combat` with orders, the identity proved over 500 seeds; the battles phase sliced; the perf baseline | BB1, BB2, BB3 | 1 L, 1 M, 1 S |
| **A2. The new numbers** | the computer's withdrawal, then battles of about 10 rounds with it on, measured and pinned once | BB16, then BB15 | 1 S, BB15 not sized |
| **B. The live battle** | `battle/2`, `BattleLive`, the two actions, the guard, the wait in the phase | BB4 | 1 L |
| **C. Saves, views, widgets** | the save and the replay; `BattlePlan`, `BattleMatchup`, `BattleRound`, `of_live`; the dock's parts as shared widgets | BB5, BB6, BB8 | 1 L, 2 M |
| **D. The flow and the board** | Session's wait, the BATTLE state, the Options entries and the End-turn question; the board screen (a window over the map) | BB7, BB9 | 2 L |
| **E. Openers, soak, perf** | every way in; the `orders` soak suite; the perf rows | BB10, BB12, BB13 | 2 M, 1 S |
| **F. Proofs and finish** | the monkey; pictures, goldens, docs | BB11, BB14 | 2 M |

**Total without BB15: 16 tasks: 5 L, 8 M, 3 S**, about 19.5 worker-days; about 11 working days end to end (each group as long
as its longest task), plus reviews and the owner's playtest (an upper figure after the watch-only cut).

```
owner's go, mockups approved (BB0)
  -> A:  BB3 (S, first: today's baseline)  BB1 (L)  BB2          (identical to today)
  -> A2: BB16 (the computer's rule, switched off: still identical)
         -> BB15 (the 10-round retune, the rule on and tuned: the first change of any number)
  -> moves build merged (walk and engage at idle): done
  -> B:  BB4 (L)
  -> C:  BB5  BB6 (L)  BB8
  -> D:  BB7 (L)  BB9 (L)
  -> E:  BB10  BB12 (S)  BB13
  -> F:  BB11  BB14   -> the owner plays the checklist of section 5

Critical path: BB1 -> BB2 -> BB16 -> BB15 -> BB4 -> BB6 -> BB9 -> BB10 -> BB11 -> BB14
```

A group starts when every task of the group before it is merged (BB16 and BB15 run one after the other). Inside a group no two tasks touch one file and no task
calls code another task of its group writes. Shared fixtures have one owner: `tests/core/combat_fixture.gd` BB1 (it gains
the 500-seed digest fixture); a new `tests/core/board_fixture.gd` (player armies next to enemy armies at war, three
battles by hex index, an assault, a narrow ground, a lone garrison) BB4; `tests/core/fog_fixture.gd` is only read. New
`Tokens` entries: none expected (the dock's tokens serve); if the mockup needs one, BB8 adds it.

---

## 2. Tasks

*Sonnet* builds the core, the views, the flow, the board, the openers and the soak suite; *Haiku* builds the perf rows,
the monkey and the pictures. The technical director (Opus) reads BB1, BB2 and BB4 before they merge (the luck seam).
**Every task's done-when includes: lint (`python tools/lint_godot.py godot`), check_scripts, GUT, both UI `--check`s and
`build_tile_tabs.gd --check` green; `test_combat_bands.gd` and the AI tests unchanged and green (BB15 alone moves them, and
every later task keeps them as BB15 left them); no planted fault (P) of an
edited test deleted without a replacement; no game window opened without the owner's go.** Paths without a prefix are
under `godot/`; `tools/`, `docs/`, `README.md` at the repository root.

### Gate

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB0 | M, the planning session's designer (Sonnet), the art director and the creative director review | **The mockups** | artifact pages, linked from the spec's Appendix B (no repository file) | drawn on 2026-11-30, review and approval to come: MK1 and MK3 to MK6 made (MK2, the line-up choosers, is dropped) at 1280 x 720 with a 2x crop, one battle throughout, code-drawn look, Studiolo tokens; reviewed; **approved by the owner**, his choices written into the spec (D4, D19, D23; D1, D5, D18 and D24 are decided) |

### Group A (parallel)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB1 | L, Sonnet (technical director reads) | **The fight's split and the Withdraw order** | edit `core/systems/combat.gd`, `combat_day.gd` (withdraw `>=`), `combat_state.gd` (the day's orders); new `core/systems/combat_orders.gd`; edit `core/state/battle_record.gd` (`orders`, `battle-record/2`); edit `tests/core/combat_fixture.gd`; new `tests/core/test_combat_split.gd`, `test_combat_orders.gd`; edit `test_combat.gd`, `test_combat_props.gd`, `test_combat_hostile.gd` | **First commit:** the 500-seed digests (frames, end, luck state) recorded from the unsplit code, on today's numbers, into the fixture, with a frozen copy of those war numbers. Then spec R1, R2 and R5 to R7 (the computer sides of R1 come with BB16): the digests equal after the split (P: one extra draw a day); each refusal of R6 (P each); Withdraw on days 2, 3, 7; the record's orders replay (P); `test_combat_bands.gd` untouched by this task and green; `fight_ms` measured once, within 5 % of BB3's baseline |
| BB2 | M, Sonnet (technical director reads) | **The battles phase sliced, the battle hook** | edit `core/systems/battles.gd` (`season_begin`, `season_step`, `season_end`; `season` built on them), `core/game/season.gd` (`run_phase(&"battles")` through the steps); new `core/game/battle_orders.gd`, `core/game/log_battle_orders.gd`; edit `core/game/game.gd` (`battle_orders` field only); new `tests/core/test_battle_phase.gd`; edit `test_battles.gd`, `test_season.gd` | Spec R18, R19 (the base hook and the log hook on a synthetic log), R21: the sliced phase equals the atomic one on the war rig's seasons (digest, P: a step that fights two); storms engage once (P); hex order kept (P); no behaviour change: the soak's quick suite gives the same digests as before |
| BB3 | S, Haiku | **The perf baseline** | none changed; numbers in the pull request | `fight_ms`, `battles_ms`, `battle_view_ms`, `season_ms`, `save_ms`, `load_ms` (`perf_core`) and `battle_dock_open_ms`, `dock_day_step_ms` (`perf_ui`) run twice on master before BB1, the medians in the pull request as the baseline BB1 is held to |

### Group A2, the new numbers (after A; BB16, then BB15)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB16 | S, Sonnet (technical director reads) | **The computer pulls out** | edit `core/systems/combat_orders.gd` (`computer`), `core/systems/combat.gd` (the computer sides of `fight`, its `orders`), `core/systems/battles.gd` (`_fight` names the computer sides and keeps the orders in the record), `core/defs/war_def.gd` and `data/defs/war.tres` (`ai_withdraw_morale`, **0**: off); edit `tests/core/test_combat_orders.gd`, `test_combat_split.gd`, `test_war_defs.gd`, `test_battles.gd` | Spec R49, tested with a test `WarDef` that sets 300: not at round 2, at round 3, the threshold boundary, no retreat, the player's side never, computer against computer, no draw (P each); a record with the computer's withdrawal replays equal (P); with the committed 0 the 500-seed digests and the soak's quick suite are unchanged |
| BB15 | not sized, Sonnet (systems designer measures and signs) | **Battles of about 10 rounds, and the computer's number** | edit `data/defs/war.tres` (hit bases, flat morale drains, `battle_days` about 15, `ai_withdraw_morale`), `data/defs/units/*.tres` (`fire_permille`), `core/defs/war_def.gd` (`MAX_BATTLE_DAYS`), `core/state/battle_record.gd` (`MAX_DAYS` and its load checks), the odds words' bands, `tests/core/test_combat_bands.gd`, `test_combat_props.gd`, `test_war_defs.gd`, `test_combat_split.gd` (a second set of digests on the new numbers) and the other pins it moves, `tools/soak_ranges.gd` | Spec 1.3 and R49: the pace and the computer's withdrawal number tuned together (start at 300); the mean and spread of battle length from `war_report.gd` and `probe_calibrate.gd` before and after, in the pull request; the typical battle near 10 rounds with the rule on, few at the cap of about 15; men lost per battle near today's; how battles end (withdrew by the rule or by standing order, broke, wiped, cap) and the share where the side that pulled out had the higher front morale; bands, odds words, soak and AI ranges measured again and signed; every moved pin listed with the reason; the frozen-number identity still green; the save format checked (more frames a record); the new perf baseline recorded |

### Group B (after A, and after the moves build's walk and engage at idle are merged)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB4 | L, Sonnet (technical director reads) | **The live battle** | edit `core/state/battle.gd` (`battle/2` fields, `to_dict`, `from_dict`, `digest_text`); new `core/systems/battle_live.gd`; edit `core/game/actions.gd` (`battle_day`, `battle_auto`), `core/game/game.gd` (`season_stage`, `check` asks `BattleLive.guard`, digest), `core/game/season.gd` (`end_check` refuses with a live battle), `core/systems/battles.gd` (`season_step` waits through the hook; the moves build's `fight_at` call, if it added one, now calls `BattleLive.fight_at`); edit `tests/core/invariants.gd`, `test_owns.gd`, `test_no_other_writers.gd`, `test_invariants.gd`; new `tests/core/board_fixture.gd`, `test_battle_live.gd`, `test_battle_actions.gd`, `test_battle_season_wait.gd` | Spec R8 to R17, R20, R22, R46, R49 (the computer's order in `play_day`, never the player's side): the guard over every name of `Actions.NAMES` (P); input and luck frozen on day 1 (P); rebuild equals and the mismatch ends a draw (P); one function plays a day (P); the pair property over 200 seeded orders (nothing, Withdraw, illegal ones); the wait draws nothing (P); the AI march into the player's army fights nothing before the phase (P; with a standing march of the movement phase if the moves build's computer at-once march is not merged yet); D17's lone garrison fought at once; `season_stage` has one writer |

### Group C (after B, parallel)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB5 | M, Sonnet | **Saves and replay** | edit `core/systems/battles.gd` (the `battles/2` body: its cross-checks of a live battle), `core/game/snapshot.gd` (`season_stage`), `core/game/save_file.gd` (FORMAT, OLDEST_FORMAT), `core/game/replay.gd` (`LogBattleOrders` in `end_season`, the index after it); new `tests/core/test_battle_save.gd`; edit `test_replay.gd`, `test_save_file.gd`, `test_war_save.gd` | Spec R8's load checks (P each), R23, R45: byte-equal save, load, save at idle day 3 and in the wait at days 0 and 2 (P); the previous format refused quietly (P); a log with battle orders at idle and in season replays to the same digest (P: a doubled record); the FORMAT number agreed with the moves build (D20) and written in the pull request |
| BB6 | L, Sonnet | **The board's read models** | new `core/views/battle_plan.gd`, `battle_matchup.gd`, `battle_round.gd`; edit `core/views/battle_view.gd` (`of_live`; the round in the dock's model); new `tests/core/test_battle_plan.gd`, `test_battle_matchup.gd`, `test_battle_round.gd`, `test_battle_door.gd`; edit `test_battle_view.gd` | Spec R24 to R30 and section 5: the Withdraw option agrees with `CombatOrders.check` (P); no coming enemy order (P); matchup words against the hit's factors over every branch pair and both fights (P); per-lane losses add up (P); prices follow a changed `WarDef` (P); `{}` for a witness (P); the door scan (P each); `battle_plan_ms` measured once headless, number in the pull request |
| BB8 | M, Sonnet | **The dock's parts as shared widgets** | new `shell/screens/battle/battle_field.gd`, `tug_bar.gd`, `day_log.gd`, `dice_row.gd`, `regiment_card.gd` and their tests; edit `shell/screens/battle_dock.gd` (uses them) | A refactor with no change to the dock: `test_battle_dock.gd` unchanged and green, the dock's goldens identical; the widgets take plain dictionaries (the dock's model), not the game; `RegimentCard` per spec R38's lines from `BattleMatchup.legend` read through the model; no `Color(` literal; the dock under 640 lines after |

### Group D (after C, parallel)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB7 | L, Sonnet | **The wait in Session, the BATTLE state, the Options entries, the End-turn question** | edit `shell/autoload/session.gd` (`BATTLE_ACTIONS`, `waiting_battle`, the wait in `finish_step`, `battle_waiting` from `drain`, the resume on load), `shell/autoload/events.gd` (`battle_waiting`, `battle_day_fought`), `shell/app/season_flow.gd` (BATTLE, the two replays, `open_board`, `battle_done`, the report count), new `shell/app/board_hook.gd`, edit `shell/app/settings.gd`, `shell/screens/options.gd` (the `battles` entry; the row "Battles at End turn" shown, built hidden by the moves build's MV21), `core/views/battles_at_end.gd` (`count` and `available`, from MV21), `shell/screens/auto_battles_ask.gd` (Yes sends `battle_auto`, No opens the board; MV21's widget), `shell/screens/pause_menu.gd` (Save allowed in BATTLE; the autosave skipped); edit `tests/shell/test_season_flow.gd`, `test_options.gd`, the settings test, `test_auto_battles_prompt.gd` (MV21's); new `tests/shell/test_battle_wait.gd`, `test_battle_prompt.gd` | Spec R43, R44, R47 with a fake board callable: the state walk RUNNING, REPLAY, BATTLE, RUNNING, REPLAY, DECISIONS, REPORT (P: a report before the battle); act refuses everything but the battle actions in the wait (P); save in the wait then load resumes at the waited battle without re-running movement (P); the Options' Auto sends `battle_auto` at idle and the hook wants nothing (P); the End-turn question: Yes sends `battle_auto` for each waiting battle in hex order, No opens the board, the box keeps the answer and Options sets it back to ask, no question with a count of 0 or with `auto` (P each) |
| BB9 | L, Sonnet | **The board** | new `shell/screens/battle_board.gd`, `.tscn`, `shell/screens/battle/orders_strip.gd` (the footer), `round_card.gd`, `result_card.gd` and their tests; edit `shell/screens/screen_ids.gd` (`battle_board`), `shell/input/bindings.gd` (the board's actions); new `tests/shell/test_battle_board.gd`, `test_board_tips.gd`, `test_board_sizes.gd` | Spec R31 to R33, R36 to R41 and R48 on the approved mockup (a window over the map and the dock column, no dock changed while it is up; no footer button for the other battles; watch only): opened in its tests by `open_live` on a fixture battle; Next round sends no order (P); Withdraw disabled on round 1 and sends the withdrawal from round 2 (P); Esc asks (P); the hover walk (P); every label 15 or more and inside the viewport at the four sizes and both themes (P); keys (P: Space reaching End season); reduce motion |

### Group E (after D, parallel)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB10 | M, Sonnet | **Every way in** | edit `shell/app/war_requests.gd` (`battle_waiting` and a live battle's `open_battle` push the board; the camera glide; the finished one the dock), `shell/app/app.gd` or `game_requests.gd` (the flow's `open_board` callable), `shell/panels/army_war.gd` ("Open the board"), `shell/panels/tile_tabs/land_facts.gd` (the live row), `shell/map/war_marks.gd` (a live badge), `core/views/reminders_war.gd` (the task flag line "Finish the Battle of X"); edit `tests/shell/test_army_panel.gd`, `test_town_tab.gd`, `test_war_marks.gd`, `test_task_flag.gd`; new `tests/shell/test_battle_flow.gd` | Spec R42 and the flow end to end headless: a march into an enemy army opens the board; three days and Auto; End season with a computer attack shows the walk, then the board, then the report; save in the wait and load; the Options' Auto; each opener reaches the board for a live battle and the dock for a finished one (P) |
| BB12 | S, Sonnet (systems designer reads) | **The `orders` soak suite** | edit `tools/soak.gd` (`--suite=orders`, a seeded random `BattleOrders` for one country: Withdraw on a random round, Auto sometimes), the nightly workflow's suite list | Spec 7.3: invariants every season on 10 seeds of 40 seasons; each game's log replays to its digest; the `ai`, `passive` and `europe` suites give the digests BB15 recorded (P: a planted extra draw in `play_day` fails the identity check); its war ranges in the pull request, read by the systems designer |
| BB13 | M, Haiku | **The perf rows** | edit `tools/perf_core.gd`, `tests/perf_core_budget.json`, new `tools/ui/perf_ui_board.gd`, edit `tests/perf_ui_budget.json`, `tools/ui/perf_ui.gd` | Spec 8: every new row added and within its limit; the "as today" rows within 5 % of BB15's baseline; both tables in the pull request; a row past its limit takes the spec's fallback in this task |

### Group F (after E, parallel)

| ID | Size, who | Task | Files | Done when |
|---|---|---|---|---|
| BB11 | M, Haiku | **The monkey** | new `tests/shell/monkey_board.gd`; edit `tests/shell/test_ui_monkey.gd` | Spec 7.4: invariants green on 3 seeds (one thin), counters above 0; a failure prints its replay line |
| BB14 | M, Haiku (art director signs) | **Pictures, goldens, docs** | new `tools/ui/shot_ui_board.gd`; the regenerated goldens of the army panel, the Town tab's battle row and the dock; edit `README.md` (the board, watching and Withdraw, Auto, the keys, the Options entries, the End-turn question), `godot/README.md`, `CLAUDE.md` (the Godot port rules' list where it names the battle dock), `docs/architecture/ui-and-controls-spec.md` (bindings), `docs/design/ui-family-audit.md` (status: section 4 built, the amendments of spec Appendix A), `docs/architecture/m7-build-spec.md` is **not** edited (spec Appendix A is the record) | Spec 7.5: **the owner is asked before the windowed run**; pictures at the three sizes signed against the approved mockups; changed goldens reviewed side by side; README in plain words matching spec R29's prices and R41's keys (watching, Withdraw, Auto) |

---

## 3. Tests that move

The full table is spec 7.2; by task:

- **BB1:** `test_combat.gd`, `test_combat_props.gd`, `test_combat_hostile.gd` call `fight` through the split and gain one
  hostile case per refusal; `test_combat_bands.gd` is **not edited by BB1**: it is the identity's witness.
- **BB2:** `test_battles.gd` (the phase through begin, steps and end), `test_season.gd` (the sliced battles phase equals
  the atomic one; PHASES unchanged).
- **BB16:** `test_combat_orders.gd` (the computer's rule), `test_combat_split.gd` (unchanged digests with the rule off, a
  record with the computer's withdrawal), `test_war_defs.gd`, `test_battles.gd`.
- **BB15:** the bands, the props' day cases, the war defs, the soak and AI ranges and every other pin the retune and the
  computer's rule move.
- **BB4:** `invariants.gd`, `test_invariants.gd` (the live battle rules), `test_owns.gd`, `test_no_other_writers.gd`.
- **BB5:** `test_replay.gd`, `test_save_file.gd`, `test_war_save.gd`.
- **BB6:** `test_battle_view.gd` (`of_live`).
- **BB7:** `test_season_flow.gd` (BATTLE), `test_options.gd` and the settings test.
- **BB8:** `test_battle_dock.gd` unchanged and green (the refactor's proof).
- **BB10:** `test_army_panel.gd`, `test_town_tab.gd`, `test_war_marks.gd`, `test_task_flag.gd`.
- **BB11:** `test_ui_monkey.gd` gains the board monkey.
- **Unchanged after BB15, must stay green:** every AI test, `test_ai_determinism.gd`, `test_combat_bands.gd`, the soak's `ai`,
  `passive`, `europe` suites (BB15's digests), `test_fog_views.gd`, `test_tile_*.gd`, `monkey_m7.gd`, `monkey_tile.gd`.

---

## 4. Monkey and performance

**Monkey (BB11).** `MonkeyBoard` adds one step and its invariants to the fog monkey (spec 7.4): marches into enemy armies,
legal and illegal orders (Withdraw on any round), Next round, Withdraw, Auto, Esc and both answers, saves and loads at
random dawns, End seasons that
bring the computer's attacks, the End-turn question answered both ways, the Options' entries switched. Invariants each frame: nothing but the battle actions while a
battle is live; Withdraw enabled exactly when the check allows it; the board shows the plan's numbers; the rebuilt
luck equals the world's; days 0 to `battle_days` and at most one order a side a day; the player's side never leaves by the
computer's rule; save and load give the same digest and plan; the board
inside the viewport; no board without a live or waited battle. Counters `board_days`, `board_autos`, `board_saves`,
`season_waits`, `board_withdraws`, `computer_withdraws` above 0.

**Perf.** BB3 records the baseline on today's numbers and BB15 a new one after the retune; BB1 measures `fight_ms` and BB6 `battle_plan_ms` once each so the seams are chosen on
numbers; BB13 adds every row of spec 8 and runs all. A row more than 5 % slower than the baseline, or past its limit, takes
the spec's fallback in BB13's pull request.

---

## 5. Reviews and the owner's playtest

- **The code reviewer** reads every task; for BB1 it checks the digest fixture was made before the first code change (the
  commit order) and that `fight` has no second path; for BB4 the guard against every action name; for BB5 the byte-equal
  saves; for BB8 that the dock's goldens are identical.
- **The technical director** reads BB1, BB2 and BB4 before they merge (the luck seam), and reads this spec's section 3.6
  side by side with the moves build spec **before group A starts**: the computer's battles must not be fought at engage.
- **The systems designer** measures and signs BB15 (the pace and the computer's number together), then reads BB12's ranges
  and confirms the bands and the soak did not move after BB15.
- **The art director** reviews BB0's mockups and signs BB14's pictures; **the creative director** reviews BB0's mockups for
  fun (light to run, readable to watch, Withdraw's price clear) before the owner sees them.
- **Pull requests say what changes for the player:** BB16 changes nothing yet (the rule is off); BB15 makes every battle
  longer (about 10 rounds) and lets the computer pull out when it is losing badly; otherwise nothing the player sees changes
  before BB9; BB10 turns the board on;
  BB5 makes older saves unreadable (said in its pull request and in the changelog of the release).

**The owner's playtest** (Windows, fresh user folder):

1. New game, Italy 1480, play as Savoy at war with Milan. March an army onto a Milanese army (the moves build's confirm
   appears first). A board window opens over the map at once: both armies, the odds word, the matchup words. The line-up is
   automatic; Withdraw is greyed on the first round with its reason.
2. Press Next round: the round card says what each lane lost and why ("your pikes held their knights: +25 %"); the dice
   show. One click, one round. Watch a few rounds; count how many a battle takes (the aim is about 10). In some battle Milan
   should pull out when it is losing badly (never before the third round), and the result card says so.
3. Hover every icon and number on the board: each explains itself; hover a regiment for its card.
4. From the second round, hover Withdraw (it names the price first), then choose it: the army leaves at the end of that round
   paying it.
5. Start another battle and press Auto to the end (one click): the result card at once; "Review in the dock" opens its days.
6. Press Esc in a battle: "Fight the rest automatically?"; Keep fighting returns to the board.
7. Save on round 3, quit, load: the same dawn; Next round gives the same round each time you reload (the dice are fixed by
   the save).
8. Press End season with your army next to Milan's: Milan's march plays, then the question "Fight your N battles
   automatically?" appears (No: the board opens inside the season; save there, load, finish it; the report counts your
   battles). With two battles, Yes runs both on Auto. Tick "Don't ask again" once and see the answer kept; Options' "Battles at
   End turn" sets it back to "Ask me".
9. Options: "Your battles: Auto": the next battle is only a toast with "Review" and the End turn asks nothing.
10. Look at BB14's signed pictures.

---

## 6. Definition of done

1. The spec's done-when items 1 to 6 hold.
2. BB1 to BB16 merged; CI green with the nightly `perf_core`, `perf_ui` and the soak (with `orders`) within limits; the
   `ai`, `passive` and `europe` soak digests unchanged up to BB16 and, after BB15, as BB15 recorded them.
3. Issue 437 closed by BB14's pull request, with the approved mockups and the signed pictures linked; issue 438's battle
   part marked done in the audit.
4. The owner has played section 5.

---

## 7. Risks

| Risk | Where it shows | Answer |
|---|---|---|
| The split changes the luck draws and moves every battle | BB1 | the 500-seed digest fixture from the unsplit code is the first commit; BB1 does not edit the bands test |
| The 10-round retune moves the balance of every war | BB15 | one data-led task after the split's proof, measured before and after; the systems designer signs it |
| The computer pulls out so often that its armies rarely flee, or leaves while it is the better off | BB15 | the number tuned with the length; the pull request reports how battles end; a rule change goes back to the owner |
| The identity proof is lost when the numbers change | BB15 | the proof runs on a frozen copy of today's numbers with no computer side |
| The moves build fights the computer's battles at engage, breaking hex order and the bands | BB4, BB12 | spec 3.6 read side by side before group A; `test_battle_season_wait.gd`'s P; the soak identity |
| A live battle with no board soft-locks the game | BB7, BB10 | the guard's words name the battle; the task flag and the badge open the board; the monkey's invariant |
| The save in the season wait is a new path | BB5, BB7 | saves at days 0 and 2 of a wait in the tests; one resume function; a damaged stage refused |
| Two FORMAT bumps in one release (moves and board) | BB5 | D20: one bump when both ship together, agreed in BB5's pull request |
| The board is too big for 1280 x 720 with 8 companies a side | BB9 | R39's test with a full battle; the mockup at that size first |
| The triangle words read wrong | BB6 | computed from the hit's own factors, tested over every pair |
| Battles tire the player (about 10 clicks a battle) or watching feels passive | playtest | Auto, the End-turn question (Yes: all on Auto), the Options' Auto, D17 (the owner chose one click a round) |
| Windowed runs needed for pictures | BB14 | the owner's go first; every other task is headless |
| The owner wants orders after all | later | version 1 is watch only (Q1 answered); the packages of `battle-orders.md` stay as later work on the same seam (spec Appendix C) |

---

## 8. Defaults taken (none blocks the build; the owner may change any before group D)

| Default | Alternative |
|---|---|
| Withdraw from the second round keeps today's price and conditions, and the army leaves at the end of that round (D10) | leaving at once, before the round is fought |
| One click a round (R33, R36; owner answer 2026-11-30) | the rounds play by themselves |
| One luck stream with the guard (D2) | a per-battle stream (re-bases the bands, the soak and the AI tests) |
| End-turn battles fought in the battles phase, the season pausing at yours (D6) | fight them at the start of your next turn (an asymmetry with the computer's battles) |
| Saving allowed in the End-turn pause (D7) | Save disabled until the season ends |
| Withdraw offered every round from the second with a retreat (D10) | Withdraw only at the end of day 2 (today's code) |
| Auto plays default orders and never withdraws the player's army (D11) | Auto may pull your army out by the computer's rule |
| A lone garrison's battle is fought at once and reported (D17) | the board opens anyway |
| Witnesses see a battle only when it is over (D14) | a live view for witnesses |
| The board's text 15 logical or larger everywhere, lane labels included (R39) | 14 for lane labels |
| The computer keeps its input stance and usual picks, and pulls out after round 2 when losing badly (D9, R49; owner answer 2026-11-30) | it only leaves by a defender's standing Withdraw |
| Matchup words and the triangle legend stay on the board (question 8, not asked) | drop them |
| The board is a window over the shaded map, not the dock in live mode (owner answer 2026-11-25; D5, R48) | the dock in live mode, 420 px on the left |
| Several battles in one End turn: one question before they run, Yes all on Auto, No the board, with a "Don't ask again" box and an Options row (owner answer 2026-11-25; D18, D23, R47); each board keeps "Auto this one" | an "Auto the rest" button on each board |

---

## 9. Questions for the owner (design and scope only)

Questions 2 and 4 were answered on 2026-11-25, question 1 on 2026-11-26 and 2026-11-27 (confirmed 2026-11-30), and
questions 3, 6 and 7 on 2026-11-30. Questions 5, 8, 9 and 10 were not asked: **their recommendations stand as defaults.** None
is open; they are all kept below as the record.

**Answered on 2026-11-26 and 2026-11-27** (the former question 1, the orders of v1): version 1 is **watch only**: no
stances, no fills, no targets, no presets; the line-up is automatic; the player watches the rounds and may withdraw from the
second round; Auto stays one click; the board is still a window; battles should aim for about 10 rounds. The order packages
of `docs/design/battle-orders.md` are not chosen for v1 (spec D1, D10, D11, D24; Appendix C).

- **2. The board's place (mockup MK1). ANSWERED 2026-11-25: (b), a board window over the shaded map, like the Python battle
  panel.** The dock in live mode is dropped; the finished-battle dock stays the review (spec D5, R48).
- **3. May the computer withdraw in the middle of your battles too? ANSWERED 2026-11-30: (b),** the computer may pull out
  when losing badly: after round 2, when its morale is very low, in every battle it fights (computer against computer too),
  at the same price and with the same need of a hex to fall back to; the number is tuned with the length retune and battle
  balance is measured again (spec D9, R49; tasks BB16 and BB15). The question as asked: You may leave from the second round; today the computer
  leaves only by a defender's standing Withdraw at round 2. Options: (a) no, it keeps M7's fixed stance (results stay as
  measured); (b) a simple rule (leave when its front morale is under 30 % after the second round). **Recommend (a) for v1**
  and (b) after your playtest; (b) changes the measured bands.
- **4. Several of your battles in one End turn. ANSWERED 2026-11-25.** The owner's words: "Auto all battles at the end of turn
  is a hit. Ask before it runs all, with a notification that can be turned off." So the "Auto the rest" button idea is
  replaced: at End turn, when you have battles to fight, the game asks once "Fight your N battles automatically?" (Yes: all
  on Auto; No: play them on the board), with a "Don't ask again" box and an Options row that turns it back on; each board
  keeps its own "Auto this one" (Auto to the end). Spec D18, D23, R47; the setting and the widget are built earlier, by the
  moves build's MV21, and stay dormant until this build.
- **5. An Options entry "Your battles". NOT ASKED: the recommendation (a) is the default.** Options: (a) Play on the board (default) or Auto; (b) no entry, the board always
  opens; (c) three values with "ask only when the odds are not Hopeless or Overwhelming". **Recommend (a):** your rule is
  "play my battles, Auto one click away"; the entry costs little and helps a long war. (The End-turn question has its own row,
  "Battles at End turn": spec D23.)
- **6. How do the rounds advance while you watch? ANSWERED 2026-11-30: (a), one click a round.** (a) One click a round (Next round, or Enter). (b) They play by
  themselves, about a second each, with Pause, Next and Withdraw. **Recommend (a)** for v1: nothing moves while you decide
  whether to leave; (b) if ten clicks feel heavy in the playtest.
- **7. What exactly does "about 10 rounds" mean, and when is it done? ANSWERED 2026-11-30: (a),** typically about 10
  rounds, cap about 15, men lost about as today. The retune is its own task before the board (BB15); it now runs after the
  split's identity proof, not before it. (a) A typical battle ends near 10 rounds, with a cap
  around 15; the retune is its own task before the board (BB15), by smaller hits and daily morale drains, so a battle costs
  about the men it costs today. (b) Every battle ends by round 10 at the latest (a cap of 10). (c) Retune after the board.
  **Recommend (a)** (spec 1.3).
- **8. Matchup words and the triangle legend on a watch-only board? NOT ASKED: (a) is the default.** (a) Keep them: they explain who is winning and why.
  (b) Drop them, since nothing can be changed. **Recommend (a).**
- **9. A battle where you cannot withdraw** (an army with no hex to fall back to). **NOT ASKED: (a) is the default.** (a) It opens on the board like any other;
  only a lone garrison is fought at once. (b) Every battle without a Withdraw is fought at once and reported.
  **Recommend (a):** watching is the point of v1.
- **10. Withdraw ends the battle with one click. Ask first? NOT ASKED: (a) is the default.** (a) No extra box: the price is in the hover. (b) A short
  confirm naming the price. **Recommend (a)** (spec R36); (b) if the playtest shows misclicks.
