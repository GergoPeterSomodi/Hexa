# The battle window: plan (issue 437)

2026-11-30. Planning only; nothing is built before your go. The engineering tasks are in
`docs/architecture/battle-board-build-plan.md`, section 0 (it replaces the richer board planned before).

**Your answers this plan builds on:** watch only in the first version; Withdraw from the second round; Auto to the end
one click away; one click a round; battles typically about 10 rounds, at most 15, men lost about as today; the computer may
pull out at 30 % when it has no chance to win; the flee level stays at 10 %; the window of the simple mockup you approved,
centred over the map, with company tiles (a type sign and bars); a wider front; **up to 12 companies a side**; no flying
shots. **Cannons have no effect** (your decision of 30 November 2026, which replaces the earlier gunpowder flash and
smoke): only the companies that strike hand to hand pulse briefly. Taken as agreed, since you did not object: Save waits
until a battle is over, and End season stops when the computer attacks you.

## How a battle plays out

1. Your army walks into an enemy army (or the computer's army walks into yours at End season). The window opens over the
   map. Nothing else can be done until the battle is over.
2. **The width of the front** is set when the battle starts, from the size of both armies: **3, 5 or 7 lanes** (7 when both
   bring about 11 or 12 companies). Never wider than the smaller army can fill, nor than the ground allows: narrow ground
   and storming a castle stay at 3, hills and woods at most 5.
3. Each side's line: the **front** row, the **back** row behind it (guns and crossbows first) and the **reserve** strip
   for the rest. Companies that ran away show as "Ran 2".
4. Each click on **Fight round** (or Enter) plays one round: both sides roll a die, the guns fire, crossbows shoot from
   behind, each pair of companies in the front hits the other, a company with nobody facing it
   strikes the side of the line, and morale falls with the men lost. Each tile shows its losses; small signs under the dice
   say what helped ("Horse +40 %", "Flank +25 %"). Nothing plays by itself.
5. A company whose morale runs low leaves the line; the next one steps up from behind. The line-up is automatic: foot in
   the centre, horse on the wings, guns and crossbows last.
6. From the second round **Withdraw** is open (when you have a hex to fall back to). The round is still fought; your army
   leaves at its end, losing 5 % of its men (10 % when you attacked), and its morale falls to 25 %.
7. **Auto** fights the rest at once. Auto never pulls your army out.
8. The battle ends when a side's front falls under 10 % morale (it flees: 15 % of its men and its guns lost), when a side's
   line breaks with no one left to fill it (its centre, or half its lanes), when a side withdraws, or after round 15.
9. **The computer pulls out** from the second round when its front is under 30 % morale **and** its whole army (men times
   morale) is weaker than yours. It needs a hex to fall back to and pays the price you pay, in every battle it fights.

**A worked example** (the mockup's battle). Milan attacks your 12 companies at Cerano with 12 of its own, on open ground:
7 lanes. Each round costs each side 30 to 60 men. By round 9 Milan's front is at 25 % and its army is the weaker; at the
start of round 10 Milan pulls out, fights that round, and falls back. The result card: "Victory at Cerano. Milan pulled
out, round 10. Men lost: Savoy 331, Milan 1,007." Had it gone badly, Withdraw from round 2 would have saved your army.

**Is a small map worth it? No.** The window sits over the real map with the battle hex beside it, and the header says the
ground ("Open ground, 7 lanes").

## What is built, in order

Each step ends with something you can see or play. Sizes: small is about a day of work, medium two or three, large four to
six, with reviews.

| Step | What you get | Size |
|---|---|---|
| 1. The new window, for battles already fought | Click any battle badge or battle line: the new window opens and you step through its rounds with Fight round and Auto: tiles, bars, losses, signs. Today's battles, 3 lanes. | Large |
| 2. Up to 12 a side, fronts of 5 and 7 | A hex holds 12 companies of a country; big battles fight on 5 or 7 lanes. Battles still fight themselves; you see them in the window. Before anything changes, the new front is proved to give exactly today's battles on 3 lanes. | Large |
| 3. Watch and withdraw in your own attacks | March into an enemy: the window opens live, one click a round, Withdraw from round 2, Auto. | Large |
| 4. Slower battles, the computer pulls out | Battles last about 8 to 11 rounds, and you will see "Milan pulled out". | Large |
| 5. The computer's attacks at End season | The question "Fight your N battles automatically?" now has teeth: No stops the season at each of your battles, in the window, then the season goes on. | Large |
| 6. Finish | The old battle panel removed, pictures for you to check, the read-me, the playtest list. | Small |

About five weeks of work end to end, in that order. You can use the window from step 1 and play live battles from step 3;
battles get their full length in step 4.

## Left for later

- Tired companies swapping with fresh ones (tested: it drags lines of pikemen on to round 15).
- Orders in battle: stances, who stands where, gun targets (the order design stays on file).
- The Strong, Even and Weak words and the round explanations of the first detailed mockup.
- Saving in the middle of a battle (a battle takes a minute; Auto ends it at once).
- An Options setting "Your battles: always Auto"; rounds that play by themselves; watching other countries' battles live;
  showing the enemy's march before the battle (you see it in the season's replay after it).

## Risks

- **Bigger armies everywhere.** With 12 allowed, the computer gathers stacks of 9 to 12 (measured: 6 % of its armies, where
  8 was the top before). Its turn took about 4 % longer and saves grew 2 %. A 12-stack living off the land outside its
  supply starves faster; step 2 measures hunger and wars over long games before the number is kept.
- **Without the wider front, 12 a side would be wasted:** on 3 lanes, 12 against 9 pikemen won no more often than 12
  against 12. On 7 lanes the extra companies count (12 against 9: 73 % on today's rules).
- **After the slowdown, one company more counted almost as much as four more** (about 80 % either way). One rule fixed it
  in the tests: a company leaves the line when its morale falls under 20 %, and the next steps up. Then 8 against 7 wins
  about 74 % and 8 against 5 about 97 % (today 58 % and 76 %): numbers count, more than today. Step 4 tunes it.
- **Not every battle lands on 10 rounds:** lines of pikemen about 10 to 11, mixed armies of 8 to 12 about 7 to 9, small mixed
  armies about 6. Your playtest judges it.
- **Men lost fall a little** when the computer pulls out at 30 % instead of fleeing at 10 %; step 4 tunes it back.
- **The computer's attacks on you move later in the season**, into the battles step, so the window can stop there.
- About 10 clicks a battle may tire in a long war: Auto and the End-season question are the answer; your playtest decides.

## Questions for you

None: your answers settle the plan. If one of the two defaults above (Save waits until a battle ends; End season stops for
your battles) is not what you want, say so before step 3.
