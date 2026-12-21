# Audit repro scripts (Dec 21, commit 1196d2d)

Each script reproduces one or two findings and prints what happened. They read the game code and change nothing.
Run from the repo root: `lune run tools/audit-dec21/T2.luau`.

T1, T22 routed charger; T2, T17 repeated charge orders; T4 spent regiment; T6 firing into a friend's melee;
T7 marching through the enemy; T8 unreachable move; T9 square timing; T10 morale cap and stale volley;
T11 melee flanks; T13 clock after a hitch; T14 waypoints; T15 hold fire after leaving; T16 tick time;
T18 melee id bias (none found); T20 battery Target order; T23 reload pose clock; T3, T5 AI checks (no finding).
