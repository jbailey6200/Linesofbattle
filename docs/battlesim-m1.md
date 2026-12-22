# battlesim, M1 (task 1.6), 2026-12-21

`lune run tools/battlesim 100` — 100 AI-vs-AI battles per scenario, seeds 1..100, real Sim and
Balance, 15-minute cap. CSV: `build/battlesim.csv` (not committed; rebuild with the command).

| Scenario | Side 1 wins | Side 2 wins | Draws | Avg length | Avg losses (1 / 2) | Tickets within 30% |
|---|---|---|---|---|---|---|
| 1v1 line | 51 | 46 | 3 | 661 s | 56.8 / 56.5 | 42% |
| 2v2 line + horse (mirror) | 44 | 54 | 2 | 900 s (cap) | 47.7 / 43.2 | 52% |
| line + 5 guns v line + horse | 100 | 0 | 0 | 531 s | 11.8 / 107.0 | 0% |

Findings:

- **Regiment id bias, fixed.** The first run of 1v1 gave side 1 (regiment id 1) 69 wins to 29: when
  both lines came into range on the same tick, id 1's volley landed first and id 2 fired with
  fewer men. Volleys of one tick are now aimed first and landed together (Fire.infantry). After
  the fix: 51 / 46, within noise for 100 battles.
- **Mirror 2v2 runs to the 15-minute cap:** with 500 tickets and 240 soldiers nobody runs out, and
  broken regiments rally. Expected until objectives, respawn and ticket drain (M2, 2.3).
- **The battery side won all 100 against line + horse.** Five guns behind a line outrange
  everything here, and the horse charges the line (front, braced) rather than the guns, which sit
  behind it. Balance and AI work for M2 (2.4): the cavalry should look for the guns' flank and the
  guns' cost should match their weight. Not tuned now: 1.6 asks for an AI that fights back.
- The 7.8 gate (both sides within 30% of each other's tickets in 60% of 1,000 full 8v8 battles)
  is an M2 gate; the 1v1 mirror is at 42% now.

## Cavalry balance pass (M2 task 2.4), 2026-12-21

Same command and seeds (1..100 per scenario), after the AI changes in decisions D34 (horse rides
for the guns' flank and charges guns from any side, overrun ×2 on gun crews, guns off the line's
left flank, engaged lines stand and fire, lines measure from the enemy's foot):

| Scenario | Side 1 wins | Side 2 wins | Draws | Avg length | Avg losses (1 / 2) | Tickets within 30% |
|---|---|---|---|---|---|---|
| 1v1 line | 40 | 59 | 1 | 648 s | 57.9 / 56.1 | 49% |
| 2v2 line + horse (mirror) | 45 | 55 | 0 | 897 s | 62.0 / 60.1 | 51% |
| line + 5 guns v line + horse | 27 | 72 | 1 | 674 s | 79.3 / 64.5 | 38% |

- Guns v horse went from 100-0 to 27-72: the horse side now wins most of these. Not tuned to 50/50
  on purpose (Jeremy: don't chase it); the duel swings a lot with small changes (D34). The full
  8v8 7.8 gate (1,000 battles) is still the M2 measure.
- The 1v1 mirror moved from 51/46 to 40/59 with the same seeds; the lines now measure from the
  enemy's foot and stand when engaged, which changes the angles. 100 battles is too few to call
  that a side bias (a 95% band around 50 is about ±10); recheck with 1,000 seeds in M2.

## After the audit fixes, group 1 (charges, routed chargers, render fixes), 2026-12-21

Same seeds 1..100, no balance retuned:

| Scenario | Side 1 wins | Side 2 wins | Draws | Avg length | Avg losses (1 / 2) | Tickets within 30% |
|---|---|---|---|---|---|---|
| 1v1 line | 40 | 59 | 1 | 648 s | 57.9 / 56.1 | 49% |
| 2v2 line + horse (mirror) | 45 | 55 | 0 | 897 s | 62.0 / 60.1 | 51% |
| line + 5 guns v line + horse | 40 | 60 | 0 | 585 s | 71.9 / 72.6 | 18% |

Only the guns-v-horse duel moved (27-72 → 40-60): the AI horse no longer lands repeated or
routed charges.

## After the audit fixes, group 2 (melee contact, formation times, no fire into melee, spent, wrap, morale cap, AI hold fire, waypoints, battery Target, rivers, poses), 2026-12-21

Same seeds 1..100, no balance retuned:

| Scenario | Side 1 wins | Side 2 wins | Draws | Avg length | Avg losses (1 / 2) | Tickets within 30% |
|---|---|---|---|---|---|---|
| 1v1 line | 45 | 55 | 0 | 624 s | 57.7 / 56.2 | 41% |
| 2v2 line + horse (mirror) | 45 | 55 | 0 | 883 s | 62.6 / 59.4 | 47% |
| line + 5 guns v line + horse | 77 | 23 | 0 | 554 s | 53.4 / 92.0 | 17% |

Guns v horse swung back to the guns (40-60 → 77-23). Likely causes: a horse that rides into a line
now stops at contact, squares take 6 s to form (so both sides' horse lands more), guns no longer
fire into their own side's melee, and a regiment hit in the flank no longer wraps. Not retuned, as
asked; the cavalry balance needs another look against these rules.

## Stage 2: morale off, lock-distance charges, range by man, the battery that turns, 2026-12-22

200 seeds each, lock distance 20 / 30 / 40 studs (before range by man and the battery fix):

| Scenario | Lock 20 | Lock 30 | Lock 40 |
|---|---|---|---|
| 1v1 line (side 1 wins) | 91 | 90 | 90 |
| 2v2 line + horse | 94 | 98 | 100 |
| line + 5 guns v line + horse | 146 | 146 | 176 |

The lock distance barely moves AI-v-AI results (the AI doesn't try to dodge a charge); 30 kept.

**The guns+line swing, found (tools/gunsdig):** the AI's battery never fired. It stood facing its
slot's facing (along the gap between the lines) with no enemy in its arc, about 2 kills a battle,
so the scenario came down to whether side 1's line shot up the horse after it rode over the guns
(36 horsemen killed in the battles side 1 won, none in those it lost). Fixed in d7fef30: a standing
battery traverses toward the nearest enemy in range.

**Open item:** with the battery firing (about 31 kills a battle) side 1 wins 18 of 20. Not retuned
(Dec 22: horse and guns aren't in the test scene yet); look again when they are.
