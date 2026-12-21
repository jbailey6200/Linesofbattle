# Step-0 perf test: first look on Jeremy's PC (task 0.2)

**Run:** 2026-12-21, in Studio Play (one local client), `tools/perftest/perftest.rbxl` built from commit 96a9db9.
- Overview camera, smoke on, the 5,000-part map.
- Each option and count ran for about 30 s. The numbers are the overlay's rolling window, sampled every 6 s.

**How to read these numbers:**
- **PC only, inside Studio.** Studio caps the frame rate at 60 fps, so "60 fps, p95 about 18 ms" means the cap was hit. 18 ms is normal frame pacing at the cap; the work done in a frame is less than that.
- **Memory** is `Stats:GetTotalMemoryUsageMb()` read inside Studio. That figure includes Studio itself and the edit copy of the place, and it drifted from 2,500 MB down to 800 MB during the session, whichever option was running. **Don't use it for Gate 0**; take memory from a published-game run on each device.
- **Moving parts** goes up and down with the march cycle. Halted regiments move nothing, and the dead stop moving.
- **This is not Gate 0.** Gate 0 is the low-end Android with horses (bible 8.1). Its numbers will be very different.

## Results

| Option | Soldiers | fps (rolling) | p95 frame (ms) | Moving parts (range) | Parts per soldier |
|---|---|---|---|---|---|
| A (R6 + Humanoid, Shirt/Pants) | 250 | 60.0 | 17.9–18.3 | 1,344–1,680 | 8 |
| A | 500 | 60.0 | 17.8–18.0 | 3,328–3,632 | 8 |
| A | 1,000 | 59.5–60.0 | 18.1–19.5 | 6,552–7,760 | 8 |
| B (R6 + AnimationController) | 250 | 60.0 | 17.6–18.0 | 1,624–1,800 | 8 |
| B | 500 | 60.0 | 17.9–18.3 | 3,368–3,712 | 8 |
| B | 1,000 | 53.7–55.5 | 20.4–21.4 | 6,688–7,360 | 8 |
| C (7 anchored parts, BulkMoveTo) | 250 | 60.0 | 17.9–18.1 | 1,435–1,582 | 7 |
| C | 500 | 60.0 | 17.8–18.1 | 2,954–3,465 | 7 |
| C | 1,000 | 44.7–49.1 | 23.4–26.5 | 5,852–6,552 | 7 |

**3-minute capture (Rec 3m), option A × 1,000:** p95 **19.2 ms**, average **59.4 fps**, peak memory 850 MB (a Studio figure), **PASS** against the 33 ms mark.

## What it says so far

1. **Option A is the cheapest of the three at 1,000 soldiers**, which is the opposite of the bible's guess.
   - A moves 1 anchored root per soldier, and the engine carries the 7 jointed limbs with it.
   - C moves all 7 parts from Lua and works out a CFrame for each one, every frame: 7,000 CFrames.
   - B costs more than A. Its likely cause is the per-model AnimationController / Animator overhead, but that is not proven.
2. **All three hold the 60 fps cap up to 500 soldiers on this PC.**
3. **Option C needs work before it's a fair contender.** Ideas:
   - Update only the root per soldier and weld the limbs, which makes it A without a Humanoid.
   - Merge each soldier into 1–2 MeshParts.
   - Update far soldiers at 5–10 Hz (bible 8.2).
   
   Any of these changes what C costs.
4. **The rigs look right.**
   - Arms and legs swing opposite each other while marching.
   - The dead lie where they fell.
   - Closing ranks narrows the line as men die.

## Fix made during this run

- The army used to stand up only once a regiment was under 50% strength. Over a 3-minute capture that meant fewer than 1,000 soldiers were moving by the end, which made the test easier than real play.
- It now stands up under 80% (`RESET_SHARE` in `tools/perftest/src/client/Army.luau`).
- I rebuilt and retested it at 1,000 for 2 minutes: 59.2–60.2 fps, p95 18.0–21.1 ms, no errors.

## Still to do for Gate 0

- Publish the test place privately (Jeremy).
- Run the 3 options × 3 counts on the low-end Android, the iPhone and the PC as a real client, and take memory from those runs.
- Add the 154 horses (the horse is now in `src/replicated-assets/Assets/Horses/horse_basic.rbxm`) and real Shirt/Pants templates, then measure again.

## Ragdolls (added 2026-12-21)

The perf test has a **Rag** button: with it on, each volley's dead ragdoll (the game's cannonball ragdoll, src/client/Render/Ragdoll.luau) under the same budget as the game, 16 at once on PC and 8 on phones, frozen after 6 s. The overlay shows "ragdolls N/cap active, M so far".

Option A × 1,000, ragdolls on, 40 s on this PC: 59.8 to 60.1 fps, p95 18.5 to 19.0 ms, 10 to 15 active at a time, 77 started. No measurable cost on PC; the phone run will tell.
