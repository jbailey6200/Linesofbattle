# Step-0 performance test place (bible 8.1, task 0.2)

A separate place that answers one question before any soldier code is written: which soldier tech runs a full battle on a cheap phone.

## Build

From the repo root:

```
rojo build tools/perftest/default.project.json -o tools/perftest/perftest.rbxl
```

`perftest.rbxl` is not committed (`*.rbxl` is ignored); rebuild it whenever the scripts change.

## What is in it

- A flat 1,600 x 1,200 field with 5,000 anchored prop parts (trees, fences, houses, rocks), built by the server script.
- 16 regiments (8 a side) in Line, laid out by the real `Sim/Formations` module, marching 18 s, halting and firing every 20 s, with closing ranks as men fall.
- One `workspace:BulkMoveTo` per frame for every option, from a single RenderStepped loop.
- Options (bible 8.1):
  - **A**: R6 rig with a Humanoid (state machine off, every state but None disabled), anchored root, Shirt and Pants. 8 moving parts per soldier.
  - **B**: the same R6 rig with an AnimationController and no Humanoid; colored parts only. 8 moving parts per soldier.
  - **C**: 7 anchored parts, no joints, posed from cached offsets. 7 moving parts per soldier.
- Near soldiers (under 120 studs, at most 300) swing their arms and legs while marching.

## Buttons

`A` `B` `C` switch the option, `250` `500` `1000` switch the count (the whole army is rebuilt; the first 2 s after a rebuild are not counted). `Cam` cycles 4 camera views. `Smoke` turns volley smoke on and off. `Rec 3m` runs the 3-minute Gate 0 capture: 95th-percentile frame time, average fps and peak memory, also printed to the output (`[PerfTest] ...`). On a phone, open the developer console (type `/console` in chat) to read and copy it.

## Not in it yet

Horses (154, task 0.6), real uniforms (Shirt and Pants templates are empty, `Rigs.SHIRT_TEMPLATE`), 16 different looks with real clothing, the 3 terrain regions and the camp region for the memory test. See `docs/decisions.md` D9.

## Running it on devices (Jeremy)

1. Open `perftest.rbxl` in Studio, press Play, check the overlay works.
2. File > Publish to Roblox as a **new private experience** (not the game's own experience).
3. Play it on the low-end Android, the iPhone and the PC. For each option and count, wait 10 s, then press `Rec 3m` and note the result line. That fills the 3 x 3 x 3 table for task 0.3.
