# Decisions and departures

Departures from the bible (`implementation-plan.md`) and from the roblox-game skill, with the reason. The bible's own departures from the skill are in its Part 1.3 and are not repeated here.

## M0 (2026-12-21)

| # | Decision | Why |
|---|---|---|
| D1 | Tool versions: Rokit 1.2.0, Rojo 7.4.4, Wally 0.3.2, Selene 0.27.1, StyLua 0.20.0, Lune 0.8.9, luau-lsp 1.71.0 (latest at setup). All pins in the bible were available. | Bible 2.1 pins. luau-lsp is "latest" in the bible, so it is pinned to what was latest on setup day. |
| D2 | Wally packages: `lm-loleris/profilestore@1.0.3` (server realm, the name in loleris's own ProfileStore repo), `sleitnick/trove@1.8.0`, `sleitnick/signal@2.0.3`, `evaera/promise@4.0.0`. | Checked against the Wally registry and upstream repos on setup day. Many forks exist under other scopes; these are the original authors. |
| D3 | Packages live at `ReplicatedStorage.Packages` and `ServerScriptService.ServerPackages` (Wally's default layout), not under `Shared/Util/`. | The bible's tree lists Trove, Signal and Promise under `Shared/Util/ (Packages)`. Keeping Wally's own folders means `wally install` needs no copying step. |
| D4 | The repo is `jbailey6200/Linesofbattle`, not `regiments`. | Jeremy created it under the game's real name. |
| D5 | `Sim/Rng.luau` is mulberry32 on `bit32`, not Roblox `Random`. | Lune has no `Random`; the same seed must give the same numbers in Lune and in Roblox (bible 12.4 determinism). A reference-vector test pins the stream. |
| D6 | `Formations.layout` returns positions in local regiment space: x along the front (centered), z = depth with 0 at the front rank. Bearers stand 1.25 studs either side of center, one rank step behind the formation's nominal rear rank, in both Line and Column. | The bible says "a lookup table per formation" without numbers. Column bearer placement may move to the middle of the column in M1 if it looks wrong. |
| D7 | Sim modules require siblings with relative string paths, `require("./Vec2")`. No shim. Rules: only `./Name` paths, no `script`/`game` paths, no `init.luau` in `Sim/`. `tests/SimModules.spec.luau` enforces all three plus a no-Roblox-API scan. Selene gets a tiny std extension (`roblox_string_require.yml`) because Selene 0.27's roblox std only types `require(ModuleScript)`. | Roblox's require-by-string resolves `./` from `script.Parent` (creator docs, `LuaGlobals.require`, checked 2026-12-21); Lune 0.8.9 resolves `./` from the file's folder. For flat files those are the same place, so one line works in both. Inside an `init.luau` they differ, hence the no-init rule. |
| D8 | The perf test (tools/perftest) moves anchored root parts of options A and B with `workspace:BulkMoveTo` instead of one `.CFrame` write per soldier. | Same engine effect as a CFrame write, far less Lua-to-engine overhead; the comparison between A, B and C stays fair because all three use it. |
| D9 | The perf test has no horses, no real uniforms (Shirt and Pants have empty templates until free assets are picked in task 0.6), no 3 terrain regions and no camp region yet. | The M0 part 1 brief: horses and uniforms come later. Results from this version are a first read, not Gate 0. |
| D10 | CI is one GitHub Actions job: Selene, StyLua check, Lune tests, both `rojo build`s and `luau-lsp analyze` (Roblox type definitions downloaded in CI). | Bible 2.2 lists these checks; one job keeps the tool install to a single step. The `.rbxl` builds are uploaded as a CI artifact. |
| D11 | Perf test UI text is hard-coded in `tools/perftest`. | It is a tool, not game UI; `Shared/Strings.luau` is for the game. |
