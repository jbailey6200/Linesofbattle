# Lines of Battle

A Roblox horse-and-musket battle game. You are an officer on the field commanding one regiment (line infantry 40 men, light infantry 20, cavalry 20, artillery 20 with two guns). Battles are always 5 regiments against 5: at most 4 players a side, simple bots fill the rest. Between battles everyone stands in a field camp in the same server. Modes: Take and Hold and deathmatch, by vote. Five maps: Millfield, Rivercross, Ridge, Pinewood and Frozen Lake. Two campaign battles against the AI. Kept private.

**Branch:** `main` holds everything finished (Jeremy, Dec 24: only one thing to change). Start from it and merge back as soon as the check is green.

## Which document to trust

Jeremy's newest ruling wins over all of them, then the numbers in `src/shared/Config`.

- [docs/lobby-design.md](docs/lobby-design.md): camp, round, 5 v 5, bots
- [docs/lobby-panels.md](docs/lobby-panels.md): saving, gold, regiment window, experience, arms, shop
- [docs/take-and-hold.md](docs/take-and-hold.md): the mode's rules
- [docs/guns.md](docs/guns.md), [docs/weapon-stats.md](docs/weapon-stats.md), [docs/campaigns.md](docs/campaigns.md), [docs/sound.md](docs/sound.md): artillery, weapons and packs, the campaign, sound
- [docs/schema.md](docs/schema.md), [docs/remotes.md](docs/remotes.md): saved data and remotes
- [docs/architecture.md](docs/architecture.md): where the code lives
- [docs/decisions.md](docs/decisions.md): Jeremy's rulings and departures from the first plan
- [docs/licenses.md](docs/licenses.md): every asset we didn't make
- Old, for reference only: implementation-plan.md, game-plan.md, ai-decision-tree.md, battlesim-m1.md, phone-check-m1.md

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder (Rojo, Wally, Selene, StyLua, Lune, luau-lsp). Install the matching Studio plugin with `rojo plugin install`.
2. `wally install` to fetch packages into `Packages/` and `ServerPackages/`.
3. `rojo serve` and connect from Studio with the Rojo plugin. Rojo is the source of truth for code: never edit scripts in Studio.

## Checks (the same ones CI runs)

```
selene src tools/perftest tools/netcheck tools/assetcheck.luau
stylua --check src tests tools
lune run tests/run
rojo build build/lobby-uniforms.project.json -o build/lines.rbxl
```

`build/lobby-uniforms.project.json` is the game. `default.project.json` sets no `GameMode`, so it builds the old mode without the camp.

## Performance test place (task 0.2)

```
rojo build tools/perftest/default.project.json -o tools/perftest/perftest.rbxl
```

Open `tools/perftest/perftest.rbxl` in Studio and press Play. See [tools/perftest/README.md](tools/perftest/README.md).
