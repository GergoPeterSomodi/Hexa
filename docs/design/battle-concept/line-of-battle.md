# Line of Battle: owner-supplied concept for the battle system upgrade

Status: IDEA, saved 2026-12-03 at the owner's request ("don't need to copy exactly, but save this for the battle
system upgrade"). Not agreed, not planned, not a spec. It came from an outside assistant, with an AI-made mockup
(`line-of-battle-mockup.webp`). Hexa already has a live battle window (M7/#437) and battle board plans; this is
raw material to mine when the battle system is upgraded. Before building any of it: compare with the live window,
ask the owner what to keep, and plan it as a normal release batch.

## What the concept is

A turn-based tactical battle in rounds, on a 3-lane x 4-row field (Left / Centre / Right; Enemy Back, Enemy Front,
clash line, Player Front, Player Back) plus a Reserves pool per side. Battles pause between rounds so neighbouring
armies can reinforce from the strategic map. A round takes 20-30 seconds. The engine is headless and deterministic
(seeded RNG, `seed + round`), and every round emits an ordered event log used by both the battle log and the
animation.

Mockup: dark wood-and-brass frame, painted hex terrain with a river and stone bridge, a golden 3x3 grid, unit figures
with strength (green) and morale (cyan) bars, a Reserves column on the left, a Battle Log on the right, six order cards
along the bottom, Withdraw / Auto / Execute Turn buttons, and a gold RECON banner on top.

## Rules in the concept

- Width W comes from terrain (plains 12-20, river crossing 10, hills/woods 10, mountains 8). Lanes: left =
  floor(W*0.25), centre = ceil(W*0.5), right = the rest. Each row's width costs must fit the lane cap.
- Holding an unbroken lane for 2+ rounds gives its front row +25 % defence (entrenchment).
- Each regiment has Strength (0-1000) and Morale (0-4). At 0 morale it routs to the rear.
- Roster (width / row / fire / shock / flank reach): pikemen-line infantry 1 / front / medium / medium / 1 lane;
  heavy cavalry 2 / front / low / very high / 2 lanes; crossbowmen 1 / front or back / high / low / 1; bombards
  2 / back / very high / none / 1; light cavalry-scouts 1 / front / medium / high / 3 lanes (boost recon, screen
  retreats).
- Six secret orders, locked at the same time by both sides: Echelon (focus one lane, +30 % fire and shock there, -15 %
  defence in the others; countered by Defence), Defence in depth (front takes -25 % damage, routers swap with fresh
  reserves; counters Bombardment), Bombardment (+40 % morale damage from back rows, front cannot advance; counters
  Pike Square), Pincer (cavalry +1 flank reach, +35 % shock on flanks; counters Bombardment and Echelon), Pike Square
  (cancels enemy flank bonuses, +50 % shock against cavalry, +40 % damage taken from guns; counters Pincer), Feigned
  Retreat (centre pulls back; if the enemy chose Echelon or Pincer, the flanks fire a free +35 % crossfire; counters
  both).
- Recon: delta = general recon skill - enemy general manoeuvre; if delta + d6 >= 5 the enemy's order category and
  focused lane are leaked to the RECON banner.
- Damage per step: stat x (strength / max)^0.6 x order x terrain x flank x exposure. Fire splits 65 % strength / 35 %
  morale; shock splits 45 % / 55 %. Unopposed front units hit the neighbouring lane at x1.25. A lane whose front row is
  empty is breached; units facing it hit the back row at x2.0 and breached back-row units lose offensive power.
- Pulling a healthy front unit back to Reserves costs 0.25 morale (free under Defence).

## Round order

1 take in reinforcements from adjacent map tiles; 2 deploy from reserves, run recon; 3 lock orders; 4 fire phase;
5 shock and flank phase (square / feint counters resolve here); 6 clean-up: rout 0-morale units, breach flags,
entrenchment counter, pursuit check when someone withdraws or has nothing left.

## Computer commander (priority order)

1 withdraw if own average morale < 0.35 and enemy > 1.80 (screen with cavalry); 2 plug a breach with pikemen from
reserve; 3 answer leaked intel (Pincer -> Pike Square or Defence; Bombardment -> Echelon on the weak flank or Pincer;
Echelon -> Feigned Retreat or Defence); 4 no intel: 2+ bombards and good morale -> Bombardment, cavalry >= 30 % and
an open flank -> Pincer, entrenched and hurting -> Defence, else Echelon at the enemy's weakest lane; 5 fill empty
slots pikemen -> cavalry -> missile / guns.

## Event log the UI would read

INTEL_REVEALED, ORDERS_LOCKED, DAMAGE_APPLIED (phase, source, target, lane, strength and morale loss, modifiers,
flank / exposed flags), COUNTER_TRIGGERED, REGIMENT_ROUTED, LANE_BREACHED.

## Art and layout notes (from the concept)

Top bar: battle name, round, terrain, width, crests, manpower, morale meters, gold RECON banner. Centre: painted
terrain plate with golden grid, figures with bars, curved arrows for open flanks. Left: draggable reserve cards.
Right: one-line battle log with hover for the maths. Bottom: six order cards (keys 1-6), Withdraw, Auto, Execute
(Space). Colours: strength green #2FB380, morale cyan #38BDF8, flank amber #F59E0B, exposed red #D94848, gold #C8A45D,
panel brown #1F1914. Asset list: five terrain plates, five unit figures and cards, six order illustrations, panel
and button frames, a balance JSON.

## Suggested milestones in the concept

1 headless engine and tests; 2 computer commander and a 100-battle balance run; 3 the interactive window; 4 polish,
arrows, previews, animation, reinforcement hooks to the strategic map.

## Notes for us

- The three ages and the unit triangle in Hexa (infantry, missile, cavalry, artillery) differ from this roster;
  decide how the orders map onto them.
- Existing pieces to reuse: the live battle window (#437), the battle board plans, ReplayPlan timing, the Style A
  unit figures, the two-fog rules (no facts about unexplored land).
- Recon and secret orders add hidden information; check against the owner's "plain words, no edge-case rules" taste.
