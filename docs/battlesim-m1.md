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
