# Battle upgrade plan: what to take from "Line of Battle"

Game designer, 2026-12-04. **Status: a proposal. Design only; nothing is built before the owner's go.** It compares the
owner's saved concept (`docs/design/battle-concept/line-of-battle.md` and its picture) with the battle window and fight
that are live in `godot/`, and says what to adopt, adapt or drop. The owner's note on the concept: "don't need to copy
exactly".

**Read with:** `battle-window-plan.md` (the live window's plan), `battle-orders.md` (the earlier study of orders),
`battle.md` (the owner's approved lanes, phases and card ideas), `battle-size-and-frontage.md`,
`docs/architecture/battle-board-build-spec.md` and `-plan.md` (called "the board plan" here).

## The short answer

- **We already have most of the concept's engine.** Lanes, front and back rows, a reserve, fire then hand-to-hand then
  flanks, morale and running away, broken lanes, pursuit losses, Withdraw, Auto, a seeded fight that replays from its
  record. They have other names, and they run today.
- **What is really new is one thing: a choice each round.** Both sides secretly pick a battle plan, the plans are shown
  when the round is fought, and one plan can beat another. Today the player only watches.
- **Recommendation:** add that choice as a small layer on the live window. Start with **three plans that follow the
  unit triangle the player already knows** (pikes beat horse, horse beats shot and guns, shot and guns wear down
  pikes), plus a plain "Hold the line" that is exactly today's fight. Take the concept's look where it helps reading
  (three named wings, a reserve column, a short battle log, order cards, a quiet ground picture), drawn in Hexa's own
  style, not the dark wood and brass of the picture.
- **Drop** the parts that are rules a player would not notice or that need things Hexa does not have (unit widths,
  entrenchment counters, generals' skill rolls, a fifth unit kind).

---

## 1. What is live today

Read from the code on this branch (`godot/core/systems/combat*.gd`, `battles.gd`, `battle_live.gd`,
`season_battles.gd`, `godot/core/views/battle_*.gd`, `godot/shell/screens/battle_window.gd` and
`shell/screens/battle/`, numbers in `godot/data/defs/war.tres`).

| Part | What it does today |
|---|---|
| Start | Your army walks into an enemy army, or the computer walks into yours at End season. The window opens over the map. Nothing else can be done until the battle is decided. Save waits. |
| Field | A front of **3, 5 or 7 lanes**, set from both armies' size and the ground (narrow ground and storming a castle 3, hills and woods at most 5). One company holds a lane. Up to 12 companies a side. |
| Rows | Front row, back row (guns and crossbows shown first), a reserve strip, and "Ran N" for companies that ran. The back row is a display; in the rules everything behind the front is the reserve. |
| Line-up | Automatic: foot in the centre, horse on the wings, crossbows and guns last. An empty lane is filled from the reserve; the company that steps up is shaken that round. |
| A round | One die a side (x0.7 to x1.4). Guns and crossbows fire. If a side's centre is empty its reserve is hit. Each lane fights the lane opposite. A company with nobody opposite strikes the enemy's side at +25 %. Morale falls with the men lost. |
| Unit triangle | Pikes against horse +25 % both ways; horse strong on open ground (x1.4) and weak on rough ground and walls; guns strong against walls (x2). Veteran and Elite ranks +10 % and +20 %. |
| Ground | The defender gets the ground's cover. The attacker is hurt by uphill (all battle), a pass and a river (round 1). |
| Ending | A front under 10 % morale flees (15 % of its men and all its guns lost); a broken centre or half the lanes broken ends it; Withdraw; or the last round (8 today). |
| Your orders | **Fight round** (Enter), **Withdraw** from round 2 (needs a hex of your own land; costs 5 % of the men, 10 % as attacker; morale to 25 %), **Auto** (fights the rest). Nothing else: the attacker is always on "attack", the defender on "hold". |
| The computer | Gives no order in battle. (Its pulling out at 30 % morale and the retune to about 10 rounds are planned in the board plan, tasks BB16 and BB15, and are not built: battles end after about 3 to 4 rounds today.) |
| What you see | Company tiles with a type sign, a men bar, a morale bar and the round's loss; a pulse on tiles that strike; signs under the dice that name what helped ("Horse +40 %", "Flank +25 %"); a hover card on every tile, sign and number; a result card. No battle log in the window, no ground picture, no unit figures. |
| Fog | A side of the battle sees both armies exactly. A witness sees the front lines and totals only. Anyone else sees nothing. The enemy's order for the coming round is never shown. |
| Replays and saves | A battle is kept as a record: its starting armies, the luck state before round 1, each round's orders and results. Fighting the record again gives the same battle. A battle being fought is held in memory and never saved. Save format 9. |

---

## 2. The concept beside what we have

| Concept idea | In Hexa today | Verdict |
|---|---|---|
| 3 lanes (Left, Centre, Right) with several regiments in each | 3, 5 or 7 lanes, one company each | **Same thing, other shape.** Our wide front already does the concept's "width from terrain". |
| Rows: enemy back, enemy front, clash line, your front, your back | Front row, back row, clash line | **Have it.** |
| Reserves pool, shown as cards | Reserve strip (a line of text and small tiles) | **Have it**; the concept's look is better. |
| Regiment strength 0 to 1,000 and morale | Men (of 500 a company) and morale 0 to 100 % | **Have it.** |
| Rout at 0 morale | Companies run; "Ran N" | **Have it.** |
| Fire phase, then shock and flank phase | Fire, back line, hand-to-hand, flanks | **Have it.** |
| Unopposed unit hits the next lane at x1.25 | Flank strike at +25 % | **Have it**, same number. |
| Breach: empty lane, back row hit at x2, "Exposed" | Broken lane; a broken centre shocks the side and opens its reserve to hits | **Have it under another name.** The red "Exposed" tag is new and good. |
| Pursuit when a side withdraws or runs | Fleeing costs 15 % and the guns; withdrawing 5 % or 10 % | **Have it**; cavalry plays no part in it yet. |
| Withdraw, Auto, Execute turn (Space) | Withdraw, Auto, Fight round (Enter or Space) | **Have it.** |
| Seeded, headless, replays the same | Yes, from the record | **Have it.** |
| An event log each round that the log and the animation read | The traced replay: every hit with its reasons, each dawn's line-up | **Have it under another name.** No log is shown in the window. |
| Hover for the maths | Hover cards on every tile, sign and number | **Have it.** |
| **Six secret orders, locked by both sides at once, that counter each other** | Nothing. Stance is fixed. | **New.** The heart of the concept. |
| **Order cards along the bottom (keys 1 to 6)** | Three buttons | **New look.** |
| **Recon banner: a chance to learn the enemy's order** | Nothing | **New.** |
| **Dragging units from the reserve to a lane** | Automatic line-up | **New.** Studied before in `battle-orders.md` (fills, presets) and left for later. |
| **Entrenchment: +25 % after holding 2 rounds** | The defender's ground cover and the "hold" stance | **New rule**, close to what cover already does. |
| **Painted terrain plate with a river and a bridge** | A plain dark field; the header names the ground | **New look.** |
| Unit width (cavalry and guns take 2 places) | One company, one lane | **Conflict.** |
| Light cavalry as a fifth unit kind | Four kinds | **Conflict** with "no new unit kinds". |
| Recon from generals' skills | No generals in the Godot game yet | **Cannot be built as written.** |
| Dark wood and brass frame, painted figures, green and cyan bars | Parchment and brown kit, Style A flat ink figures, kit colours | **Conflict** with Hexa's style. |
| Battles pause so neighbours can reinforce from the map | A battle is decided before anything else can act | **Conflict** with the live flow (one luck stream, no save in battle). |

One more thing the concept does not know: the owner approved **battle cards** on 2026-11-11 (`battle.md`, rounds 3
to 9): a hand drawn from techs, command points, and cards named Pike square, Feigned retreat, Grand battery, Knightly
charge, Dig in. The concept's six orders are the same ideas with a simpler frame: a fixed hand, one card a round, no
points. Section 8, question 3 asks whether the simple frame replaces the deck.

And one thing that pulls the other way: on 2026-11-30 the owner asked for battles "simpler like eu4 and eu5" and chose
watch only. The concept adds a decision every round. The plan below keeps the simple window as the base (Enter still
fights a round with no other click) and adds the choice on top.

---

## 3. Idea by idea: adopt, adapt or drop

### 3.1 Three lanes by rows: ADAPT (keep our lanes, name three wings)

Keep the 3, 5 or 7 lanes; they already make bigger armies count. Group them into three named **wings** so the field
reads like the concept's picture and so a plan can say "the wings" or "the centre":

| Lanes | Left wing | Centre | Right wing |
|---|---|---|---|
| 3 | 1 | 1 | 1 |
| 5 | 1 | 3 | 1 |
| 7 | 2 | 3 | 2 |

On narrow ground the right wing is closed, as today. A wing is a label and a frame on the field; the fight is still
lane against lane. **Drop** unit widths: "a company holds a lane" is easier to see than "cavalry costs 2".

### 3.2 Reserves: ADOPT the look

Move the reserve from a strip of text to a **column of small cards on the left** (yours below, the enemy's above),
with "Ran N" under each. The rule does not change.

### 3.3 Secret orders and the rock-paper-scissors cycle: ADAPT (the main new feature)

**What the player does.** Before each round you pick one **plan**. The enemy picks at the same moment and you do not
see it. Fight round shows both plans face up, then the round is fought. If you pick nothing, last round's plan stands,
so Enter alone still plays the battle.

**Three plans and a plain one, not six.** Six orders with a web of nine "counters" is a table to memorise. Inside the
concept there is a clean triangle (Pike Square beats Pincer, Pincer beats Bombardment, Bombardment beats Pike Square),
and it is the **same triangle as Hexa's units**. So the player learns one thing once:

| Plan | In plain words | It helps | Beats | Loses to | Needs |
|---|---|---|---|---|---|
| **Stand firm** (the pikes' plan) | Close ranks and take the blow | Your front loses 20 % fewer men hand to hand | Charge | Bombard | nothing |
| **Charge** (the horse's plan) | The horse rides in on the wings | Your horse and your flank strikes hit 25 % harder | Bombard | Stand firm | a horse company in the line |
| **Bombard** (the guns' plan) | Fire first, close later | Your guns and shot hit 40 % harder | Stand firm | Charge | a company that shoots |
| **Hold the line** | No special plan | Nothing: today's fight | nobody | nobody | nothing |

**One rule for "beats":** if your plan beats theirs, their plan's help is lost this round and all your hits are 25 %
harder. That is the whole cycle. The window says it in a sentence: "Stand firm beat Milan's Charge."

A plan you cannot use (no horse, no guns) is greyed with the reason. Both armies are in plain sight, so reading the
enemy's army is part of the guess: an enemy with no guns will not Bombard.

All numbers above are **starting values** for the balance run (section 7), kept as named numbers in `war.tres`.

**Left for later, as extra plans earned from techs** (they are the owner's approved cards under simpler rules): Mass on
a wing (the concept's Echelon), Feigned retreat, Dig in. They wait until the first three are balanced.

### 3.4 Recon and the intel banner: ADAPT, in a later step

A banner over the field that sometimes tells you the enemy's plan before you pick is a good moment ("Scouts: Milan is
massing its horse"). The concept's rule needs generals' skills, which the Godot game does not have. A plain rule
instead: **the side with more horse companies scouts.** Each round it has an even chance to learn the enemy's plan
before choosing. The same rule holds for the computer. Generals can add to it when they exist.

Fog: the banner only ever names the enemy's plan in this battle. It says nothing about land, armies or places the
player has not discovered.

### 3.5 Deployment by dragging: ADAPT, in a later step

A **line-up step before round 1**: the automatic line-up is shown as the default, and you may drag two companies to
swap them, or pick one of three ready line-ups (Horse on the wings, Pikes in front, Guns behind a wall of pikes).
Enter accepts the default. The computer keeps the automatic line-up.

During the battle the line stays automatic. The concept's "pull a healthy unit back for 0.25 morale" is **dropped**:
our tests on 2026-11-30 showed that swapping tired companies drags pike lines out to the last round.

### 3.6 Entrenchment: DROP for now

A hidden counter ("held 2 rounds, +25 %") is a rule most players never notice, and the defender's ground cover and
Stand firm already reward holding. It can come back later as the plan card **Dig in**.

### 3.7 Breach and the exposed back row: ADOPT the look, keep our rule

We have the rule (broken lanes, a broken centre opens the reserve). Add what the concept shows: a red **Exposed** tag
on the tiles behind a broken lane, a curved arrow from the company that strikes a flank, and a log line ("Milan's
right wing broke"). No rule change.

### 3.8 Pursuit: ADAPT, small and optional

Today a fleeing side always loses 15 %. Give horse a job after the battle: **the side with more horse left does
better in the chase** (the winner's chase takes 20 % instead of 15 % when it has more horse; only 10 % when the loser
has more, because its horse screens the retreat). This also helps knights, the weakest unit in our frontage study.

### 3.9 Withdraw and Auto: KEEP as they are

Both exist and the owner set their rules. One addition: with plans in the game, **Auto lets the computer's rule pick
your plans** for the rest of the battle. It still never pulls your army out.

### 3.10 Order cards: ADOPT

Plans are shown as **cards along the bottom** (keys 1 to 4): a small Style A picture, the name, and two lines ("Beats
Charge. Loses to Bombard."). The chosen card is lifted and outlined. The card frame is the parchment card of the kit.
The pictures change with the age (section 4).

### 3.11 The battle log from the round's events: ADAPT

We do not need a new event log in the engine: the traced replay already holds every hit with its reasons. Add a
**short log on the right**: at most three lines a round, the most important first (plans shown, a wing broken, a
company ran, the biggest blow), each with a hover for the numbers. The owner found the first detailed board too busy,
so the log is short by rule and the signs under the dice stay as they are.

### 3.12 The terrain plate: ADAPT

A **quiet ground picture behind the tiles**, flat two-tone in the map's parchment palette: one plate each for open
ground, hills, woods, marsh, mountains, snow and castle walls, with a river band across the middle when the attacker
crosses one. It is the look of the battle hex itself, so it shows nothing the player has not seen. It must stay pale
enough that tiles and bars read first. This is a change from the owner's earlier "a small map is not worth it"; it is
a backdrop, not a map, and it is its own small step that can be left out.

### Summary

| Idea | Verdict | Step (section 7) |
|---|---|---|
| 3 lanes by rows | Adapt: three named wings over our lanes | 1 |
| Reserves | Adopt the look | 1 |
| Breach and "Exposed" | Adopt the look | 1 |
| Battle log | Adapt: three lines a round | 1 |
| Terrain plate | Adapt: flat and quiet | 2 |
| Secret orders and the cycle | Adapt: three plans on the unit triangle, plus Hold the line | 3, 4 |
| Order cards | Adopt | 4 |
| Withdraw and Auto | Keep; Auto picks plans | 4 |
| Recon banner | Adapt: more horse scouts | 5 |
| Deployment drag | Adapt: a line-up step before round 1 | 6 |
| Pursuit | Adapt: horse counts in the chase | 7 |
| Entrenchment | Drop for now (later the card Dig in) | none |
| Unit widths, a fifth unit kind, pulling units back mid-battle, pausing for reinforcements | Drop | none |

---

## 4. The roster: four unit kinds, three ages, no new kind

| Concept unit | Hexa kind | Age 1 | Age 2 | Age 3 | What happens to its special rule |
|---|---|---|---|---|---|
| Pikemen, line infantry | Infantry | Pikemen | Arquebusiers | Musketeers | Front row, as today |
| Heavy cavalry | Cavalry | Knights | Lancers | Hussars or cuirassiers | "Takes 2 places" dropped; strong on open ground, as today |
| Light cavalry, scouts | Cavalry (no new kind) | the same | the same | the same | Its two jobs go to all horse: scouting (3.4) and the chase (3.8) |
| Crossbowmen | Missile | Crossbowmen | as issue 492 decides | as issue 492 decides | Front or back, shoots from behind, as today |
| Bombards | Artillery | Bombards | Culverins | Demi-cannons or field guns | Back row; "takes 2 places" dropped |

The Godot game has the four age 1 units today; the age 2 and 3 units and their rules are issue 492, and their Style A
looks are issue 519. Nothing here needs a unit that is not already planned.

**The plans across the ages.** A plan is tied to a kind of unit, not to one unit, so it works in every age. Only the
card's name line and picture change:

| Plan | Age 1 card | Age 2 card | Age 3 card |
|---|---|---|---|
| Stand firm | Pike square | Pike and shot | Musket line |
| Charge | Knightly charge | Lance charge | Sabre charge |
| Bombard | Bombardment | Grand battery | Rolling volley |

Bombard helps every company that shoots, whatever its age, so when infantry gets firearms (issue 492) the plan grows
with it and no rule changes. The unit triangle is untouched: the plans add to it, they do not replace it.

---

## 5. How it fits the code

Layers as in `docs/architecture/godot-architecture.md`. The design leans on two seams that exist: **orders** (a side's
orders for a round, kept in the record and replayed) and **factors** (every multiplier of a hit is named, and the
window's signs are made from those names).

**Core, rules**

| File | Change |
|---|---|
| `godot/core/defs/war_def.gd`, `godot/data/defs/war.tres` | The plans table and its named numbers (help per plan, the "beats" bonus, what each plan needs, scouting chance, chase numbers). Validated like the other numbers. |
| `godot/core/systems/combat_orders.gd` | A second order beside the stance: `plan`. `check` refuses a plan the side cannot use, in words. Later a `line_up` order for round 1. |
| `godot/core/systems/combat_state.gd` | Each side's plan of the round, and who beat whom. |
| `godot/core/systems/combat_hit.gd` | The plans' multipliers, added in `factors` and `hit` through the same function, so signs and maths cannot drift. |
| `godot/core/systems/combat_commander.gd` (new) | The rule that picks a plan for a side: for the computer and for Auto. Pure; its luck through `core/rng.gd`; it may read both armies and the plans of rounds already fought, never the other side's pick for this round. |
| `godot/core/systems/combat.gd` | `fight` and `_run` ask the commander for both sides; `replay` and `trace_days` use the record's orders, as today. |
| `godot/core/systems/battle_live.gd` | `battle_day {hex, stance?, plan?}`; the computer's side gets the commander's pick; a read for the scouting hint. |
| `godot/core/systems/combat_day.gd` | Step 6: `deploy` honours a line-up given for round 1. Step 7: the chase numbers in `flight`. |
| `godot/core/state/battle_record.gd` | Orders may carry `plan` (today only a stance is accepted). |
| `godot/core/game/save_file.gd` | See "Saves" below. |

**Core, views**

| File | Change |
|---|---|
| `godot/core/views/battle_window_view.gd` | Wings, the plan cards (name, beats, loses to, allowed or the reason), the plans shown for rounds fought, the scouting hint, the log lines. It is 532 lines; the new parts go to a new `battle_plans.gd` and `battle_log_view.gd`. |
| `godot/core/views/battle_signs.gd` | One `SIGNS` entry per plan factor ("Stand firm -20 %", "Beaten plan"). |
| `godot/core/views/battle_tiles.gd` | The wing of a lane, the `exposed` mark, the flank arrow's two ends. |
| `godot/core/views/log_lines_war.gd` | Nothing for the season log in the first steps. |

Fog in the views: a side reads its own plan for the coming round and never the enemy's (unless the scouting hint was
earned, by the rules); both plans of rounds already fought; a witness reads no plans at all, as it reads no stances
today.

**Shell**

| File | Change |
|---|---|
| `godot/shell/screens/battle_window.gd` | The new layout (section 6). It is 798 lines against the 800 limit, so it is **split first, as its own task with no behaviour change**. |
| `godot/shell/screens/battle/` | New: `plan_cards.gd` (the card row), `battle_log.gd` (the right column), `reserve_column.gd` (from `reserve_strip.gd`), `intel_banner.gd`, `ground_plate.gd`, later `line_up.gd`. Edited: `battle_board.gd` (wing frames, Exposed tag, arrows), `battle_footer.gd`, `battle_words.gd` (hover cards for plans), `battle_effects.gd` (the two plan cards turning face up), `battle_live_play.gd` (sends the plan). |
| `godot/shell/input/bindings.gd` | Keys 1 to 4 for the plans. |
| `tools/ui_bake/`, `godot/assets/ui/kit/` | Card pictures (Style A figures that exist) and the ground plates. |

**What stays as it is:** the lanes and the width rules, the phases of a round, morale and running, how a battle ends
and is settled (`battle_end.gd`, `battle_retreat.gd`), the End-season wait (`season_battles.gd`, the hook), the record
and its replay, "no save inside a battle", the review of finished battles, the odds card before an attack, and every
opener of the window.

**Saves.** A finished battle's record gains a plan per side and round. Old saves have no plans, which reads as "Hold
the line", so they load and replay as before. But the loader of today's build refuses an order it does not know, so
an older build must not open a newer save: **format 9 becomes 10** in step 3. The migration `_upgrade_9` changes
nothing in the data; the reason on file is "battle records carry a plan per round". A battle being fought is still
never saved.

---

## 6. The interface and the look

**Style.** Parchment and brown, the Studiolo kit, Style A figures (clean ink, flat colour), the kit's own colours for
bars and tones (no new colour literals), text 15 px or larger, every tile, card, sign and number explains itself on
hover. Not taken from the concept picture: the dark wood and brass frame, painted realism, gold filigree, the green
and cyan bar colours.

**Layout at 1280 x 720.** The window grows from 860 x 578 to about 1200 x 660, still centred over the shaded map.

```
+--------------------------------------------------------------------------------------------+
| BATTLE OF ALESSANDRIA            Round 3 of 15                  [Farmland - 5 lanes]   [x] |
+--------------------------------------------------------------------------------------------+
| [crest] Savoy  3,452  types   [====62 %====]  dice and signs  [====48 %====]  Milan [crest]|
|                         [ Scouts: Milan is massing its horse ]                             |
+-----------+----------------------------------------------------------------+---------------+
| MILAN     |      LEFT WING   |        CENTRE          |   RIGHT WING       | BATTLE LOG    |
| reserve   |  back   [tile]   | [tile] [tile] [tile]   |  [tile]            | Round 2       |
| cards     |  front  [tile]   | [tile] [tile] [tile]   |  [tile] EXPOSED    | Stand firm    |
| Ran 1     |  - - - - - - - - - plans shown here - - - - - - - - - - - - -  | beat Charge   |
| SAVOY     |  front  [tile]   | [tile] [tile] [tile]   |  [tile]            | Milan's right |
| reserve   |  back   [tile]   | [tile] [tile] [tile]   |  [tile]            | wing broke    |
| cards     |            (quiet ground plate behind the tiles)               | ...           |
+-----------+----------------------------------------------------------------+---------------+
| [1 Hold the line] [2 Stand firm] [3 Charge] [4 Bombard]     [Withdraw] [Auto] [Fight round]|
+--------------------------------------------------------------------------------------------+
```

- **Title and header:** as today (`battle_header.gd`, `side_block.gd`), plus the scouting banner in the kit's notice
  style, shown only when a hint was earned.
- **Field:** today's company tiles, grouped by a thin frame and a label per wing. At the clash line, the two plans of
  the round just fought, face up, and the sentence when one beat the other. A broken lane's back tile gets the red
  Exposed tag.
- **Tiles:** a Style A figure of the unit (its age shows) in place of the type sign on the field, the two bars and the
  loss tag as today; type signs stay on the small reserve cards. (Question 4.)
- **Footer:** the plan cards on the left, the three buttons on the right. Fight round stays the bright button and
  stays on Enter and Space.
- **Small screens and scale:** at the larger UI scale the log folds to a button and the reserve column to today's strip.

**Brief for three mockups** (1280 x 720, for the image model; each gets the live window's screenshot, the UI kit sheet
and the Style A unit sheet as references, with the instruction "this style, not the concept picture's"):

1. **"Pick your plan."** Round 3 on farmland, 5 lanes, Savoy against Milan, age 1 units as figures on the tiles. The
   whole new layout: three wing frames, reserve column with four cards and "Ran 1", a log with two rounds, the scouting
   banner, the pale farmland plate. Four plan cards; Stand firm is chosen (lifted, outlined); Bombard is greyed with
   its hover card open ("No company that shoots"). Shows: does the screen stay calm with everything on it.
2. **"The plans are shown."** The same battle a moment after Fight round, drawn with **type-sign tiles instead of
   figures**, so the owner can compare the two tile looks. Both plan cards face up at the clash line, the line "Stand
   firm beat Milan's Charge", loss tags on the tiles, one enemy lane broken with the Exposed tag and a flank arrow, the
   new log lines, the signs under the dice. A river band on the plate. Shows: is it clear why the round went this way.
3. **"The small cases."** Three panels on one sheet. (a) The line-up step before round 1 on 7 lanes: a company being
   dragged, the three ready line-ups as buttons, "Enter: keep this line-up". (b) A castle storm on 3 lanes with the
   walls plate and the garrison in the centre. (c) The card sheet: the three plans in each of the three ages (nine
   cards) plus Hold the line, in normal, chosen and greyed states. Shows: the ages on the cards, and the narrow cases.

---

## 7. Steps, sizes, tests, risks

Sizes: S about a day, M two or three days, L four to six, with reviews. Each step ends with something to see or play.

| Step | What you get | Size | Changes a rule? | Safe to ship alone? |
|---|---|---|---|---|
| 0 | The three mockups and the owner's answers. The window's script split (no behaviour change). | S | no | yes |
| 1 | **The new look, no new rule:** bigger window, three wings, reserve column, Exposed tag and flank arrow, the short log, figures on tiles if chosen. | M | no | **yes** |
| 2 | **Ground plates** behind the field. | S to M | no | **yes**, or left out |
| 3 | **Plans in the fight, switched off.** The order, the numbers, the commander rule, the record, save format 10. Every battle is still fought on Hold the line. | L | no (proved) | yes: nothing visible changes |
| 4 | **Plans on.** The cards, the reveal, the signs and log lines, the computer picks plans, Auto picks yours. The balance run, together with the open retune to about 10 rounds and the computer's pulling out (BB15, BB16), so the numbers are pinned once. | L | **yes** | yes, after the balance run and a playtest |
| 5 | **Scouting banner.** | S to M | yes | yes |
| 6 | **Line-up before round 1.** | M | yes (player only) | yes |
| 7 | **Horse in the chase.** Age pictures on the cards, the read-me, the playtest list. | S to M | yes | yes |

About five to six weeks of work end to end. Steps 1 and 2 can run beside step 3. If only one thing is built, build
step 1; if two, steps 3 and 4.

**Tests**

- **Proved unchanged:** after step 3 the 500 fight digests on file, the season digests and the quick soak are equal
  (a planted change to a Hold-the-line fight must be caught).
- **Rules:** each plan's help and each "beats" pair on fixture armies; a plan the side cannot use is refused in words;
  the order of a round replays from the record; a finished battle's replay gives its own frames.
- **Fair play:** the commander's pick is the same whatever the other side picked this round (it cannot peek); the view
  of a coming round holds no enemy plan unless the scouting rule gave it; a witness reads no plans; nothing in the
  window names land the viewer has not discovered.
- **Balance run (systems designer signs):** 1,000 battles per pairing of armies on 3, 5 and 7 lanes. Targets: no plan
  wins more than 60 % against a commander that mixes; a player who always wins the guess gains about as much as two
  extra companies, not more; always pressing Enter (Hold the line) against the computer wins 40 to 50 % with even
  armies; battle length and men lost stay in the bands of the retune.
- **Saves:** a format 9 save loads, plays a season and replays its old battles; a format 10 save is refused by the
  format 9 loader with the normal message.
- **Window:** layout at 1280 x 720 and both UI scales on 3, 5 and 7 lanes; keys 1 to 4; a greyed card cannot be
  chosen; the monkey plays cards, Fight round, Withdraw, Auto and Esc; pictures against the approved mockups.
- **Speed:** rows in the core speed table for a 12 against 12 fight with plans and for one round; the window's open
  and round step in the UI speed table.

**Risks**

- **One plan is always best.** Then the choice is fake. The balance run's first target is there to catch it, and
  "beats" is one shared number so it can be tuned in one place.
- **The computer is predictable.** If it always Bombards with two guns, the player wins every guess. The commander
  mixes: it weighs what its army is good at, what the enemy cannot do, and what the enemy did before, then draws. A
  test checks that it does not play one plan more than about 60 % of the time with a mixed army.
- **The computer is too clever or too dull.** Too clever feels like cheating; the "cannot peek" test and the reveal
  on screen answer that. Too dull makes plans a free bonus for the player; the "two extra companies" cap limits it.
- **Replays and determinism.** The commander's draw comes from the world's one luck stream, in a fixed place in the
  round. From step 4 every battle's luck moves once, so soak ranges and pinned bands are re-pinned once, with the
  retune. The record keeps both sides' plans, so a replay never asks the commander again.
- **Speed on the large map.** A plan pick is a few sums per round and battle; the cost is the longer battles of the
  retune, already measured in the board plan. The computer's turn on the Europe map is slow today, so step 4 measures
  the computer's turn before and after, and plans are not allowed to add more than 1 %.
- **More clicks.** About ten rounds a battle. Enter alone keeps the last plan, Auto ends it, and the End-season
  question still offers to fight all battles automatically.
- **It drifts from "simpler like eu4".** Three plans, one rule for "beats", no points, no hand, no drag in battle. If
  the playtest of step 4 says it is too much, plans can be chosen once before the battle instead (question 1, b).
- **A busy screen.** The first detailed board was cut for this. Mockup 1 is the check; the log and the plate are the
  first things to go.
- **Three ages.** Plan cards and figures must not wait for issue 492: step 4 ships with age 1 pictures and the others
  follow the units.

---

## 8. Questions for the owner

1. **Do you want to choose something each round, or keep watching?**
   (a) Pick one plan a round; if you pick nothing the last plan stands. (b) Pick one plan before the battle and keep
   it. (c) Stay watch only and take just the new look.
   **Recommended: (a).** It is the concept's best idea, and Enter alone still plays the battle.
2. **How many plans to start with?**
   (a) Three that follow the unit triangle (Stand firm, Charge, Bombard) plus a plain Hold the line. (b) All six of
   the concept.
   **Recommended: (a).** One triangle to learn, the same as the units. More plans can come from techs later.
3. **You approved a card deck earlier (cards drawn from techs, command points, a hand of five). Should these plan
   cards take its place for now?**
   (a) Yes: plans are the cards; techs add new plans later. (b) No: build plans now and the deck later as well.
   **Recommended: (a).** Two card systems in one battle would be too much.
4. **Unit figures or type signs on the battle tiles?**
   (a) Style A figures on the field, so the ages show in battle; signs on the small reserve cards. (b) Signs
   everywhere, as today. Mockups 1 and 2 show one each.
   **Recommended: (a)**, if mockup 1 stays readable on 7 lanes.
5. **A ground picture behind the field?**
   (a) A pale, flat picture of the ground (farmland, hills, woods, walls, a river band). (b) The plain field of today.
   **Recommended: (a)**, as its own small step that can be dropped if it hurts reading.
6. **A scouting hint?** Sometimes a banner tells you the enemy's plan before you pick.
   (a) Yes: the side with more horse has an even chance each round. (b) Yes, but wait for generals. (c) No.
   **Recommended: (a)**, built after plans are balanced. It gives horse a second job.
7. **Placing your companies before round 1?**
   (a) Yes, later: the automatic line-up is the default, you may swap companies or pick a ready line-up. (b) No, keep
   it automatic.
   **Recommended: (a)**, as a later step; it is the least needed part.

## 9. The owner's answers (2026-12-04)

1. Plan each round; **the last plan stands** if nothing is picked (recommended option a).
2. "Don't know": take the recommendation: three plans on the unit triangle plus Hold the line.
3. Yes: plan cards take the place of the earlier card deck; techs add plans later.
4. Ok: Style A figures on the field tiles, type signs on the reserve cards (mockups 1 and 2 compare the two looks).
5. Ok: a pale flat ground plate behind the field, as a small step that can be dropped.
6. The scouting hint: build it so that **everyone gets hints** (not only the side with more horse), and raise an issue
   that it needs developing, with leaders and specialist units such as scouts in mind (issue below).
7. Ok: placing companies before round 1 comes later; the automatic line-up stays the default.
