# Two-client check (M1 task 1.3)

A place with the whole game plus a small harness, to check that two clients see the same battle.

```
rojo build tools/netcheck/default.project.json -o build/netcheck.rbxl
```

Open `build/netcheck.rbxl` in Studio (Edit mode) and run in the command bar:

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "NetCheck"))
```

It starts a server and 2 clients. The server records its own battle for ticks 400..440, each client reports what it decoded from the snapshots in that window, and the result is `PASS ...` when both clients got snapshots and every regiment's position (within the 0.05-stud step) and strength matches. The harness scripts do nothing unless the test arguments are `"NetCheck"`.

Last run: 2026-12-21, PASS (41 of 41 ticks compared on each client, 0 mismatches).
