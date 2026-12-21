# Lines of Battle

Roblox line-infantry battles, 8 v 8 regiments with AI filling empty slots. Working name in the docs: "Regiments".

- Spec: [docs/implementation-plan.md](docs/implementation-plan.md) (the build spec) and [docs/game-plan.md](docs/game-plan.md).
- Departures from the spec: [docs/decisions.md](docs/decisions.md).

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder (Rojo, Wally, Selene, StyLua, Lune, luau-lsp). Install the matching Studio plugin with `rojo plugin install`.
2. `wally install` to fetch packages into `Packages/` and `ServerPackages/`.
3. `rojo serve` and connect from Studio with the Rojo plugin. Rojo is the source of truth for code: never edit scripts in Studio.

## Checks (the same ones CI runs)

```
selene src tools/perftest
stylua --check src tests tools
lune run tests/run
rojo build default.project.json -o build/game.rbxl
```

## Performance test place (task 0.2)

```
rojo build tools/perftest/default.project.json -o tools/perftest/perftest.rbxl
```

Open `tools/perftest/perftest.rbxl` in Studio and press Play. See [tools/perftest/README.md](tools/perftest/README.md).
