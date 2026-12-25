# Architecture

- `src/shared/Sim`: the battle, pure Luau, 10 ticks a second, no engine calls; the specs run it in Lune.
- `src/server-storage/Balance.luau`: secret battle numbers. `src/shared/Config`: everything clients may read.
- `src/server/Services`: `init()` wires, `start()` runs. MatchService runs the round, BattleService the tick, ReplicationService the snapshots, OrderService player orders, OfficerService the player's character. DataService (session lock in `Util/SessionStore`), ProgressionService, EconomyService (the only writer of gold), ShopService, PurchaseService and LobbyService run the camp.
- `src/client/Controllers` draw snapshots; clients never decide a battle result.
- Workspace attribute `GameMode`: "TakeAndHold" gives the camp (unless `Lobby` = false), "UnitTest" the testing ground, none the old Standard loop. Inside the camp `MatchMode` is the vote's winner.
- Bots in the camp are `Sim/SimpleBots`. AIPlanner, AIPolicy, HoldPlanner, HorsePlan and Odds are the AI Jeremy shelved on Dec 23; they run only with the camp off.
- Snapshots are unreliable and may arrive late or not at all (`Net/SnapshotOrder`); deaths and FullState are reliable. A FullState goes to everyone when a regiment comes back whole.
- CampaignService runs a campaign battle in place of the vote's (docs/campaigns.md). TutorialService is still a stub.
