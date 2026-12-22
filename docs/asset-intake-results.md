# Asset intake results (task 0.6), 2026-12-21

I ran this in Studio, in my own empty Baseplate. A second window, a local `intake.rbxl`, was used to save the results. The four Merge places and `lines_.rbxl` were not touched.

## 1. `tools/assetcheck.luau` as written (InsertService:LoadAsset)

| Id | Kind | Result |
|---|---|---|
| 3381058398 | horse | load failed: "Requester does not have permission for Asset." |
| 7915666367 | horse | load failed (same) |
| 4924115616 | horse | load failed (same) |
| 9846597451 | horse | load failed (same) |
| 8587336685 | musket | load failed (same) |
| 8431554325 | hat | load failed (same) |
| 8277354730 | hat | load failed (same) |
| 11164591248 | hat | load failed (same) |
| 10949899913 | coat | **loaded**: 0 scripts, 7,719 parts / 5,756 MeshParts, 0 sounds, 0 animations. Mesh triangles unreadable (see below). Already in Jeremy's inventory. |

As expected, LoadAsset only loads what the logged-in account owns. To get past that, I inserted the five horses and the musket kit with **Studio's own insert** (the toolbox path, the same as dragging from the Toolbox; nothing was bought). Then I ran the same checks on what was inserted.

**Triangles:** `AssetService:CreateEditableMeshAsync` refuses every mesh we don't own ("no permission to load asset"). So assetcheck's triangle estimate only covers plain parts, and the store's triangle figures in `docs/asset-candidates.md` stay the reference.

## 2. Checks on the inserted assets

| Id | What it is | Size (studs, W × H × L) | Classes inside | Scripts | Danger hits | Attachments | Animations |
|---|---|---|---|---|---|---|---|
| **3381058398** horse rigged and animated | 21 MeshParts on 22 Motor6Ds, Humanoid rig | 2.2 × 9.5 × 13.4 | MeshPart 21, Part 2, Motor6D 22, Humanoid, Animator, **KeyframeSequence 5** (68 keyframes, 510 poses), Animation 1 | 0 | none | none | **walk 2.0 s, idle 5.0 s, trot 1.0 s, canter 1.0 s, gallop 0.6 s** as KeyframeSequences in `AnimSaves`, plus one Animation pointing at the creator's own id |
| 7915666367 Horse (Animator edition) | parts and unions, Humanoid rig | 8.6 × 6.4 × 2.8 | Part 4, UnionOperation 5, Motor6D 8, Decal 2 | 0 (Studio marked it for sandboxing, but none were found) | none | none | none |
| 4924115616 Animatable Horse | 9 plain parts | 5.0 × 4.1 × 2.0 | Part 9, Motor6D 8, 1 KeyframeSequence (1 keyframe, a pose) | 0 | none | none | 1 pose only |
| 9846597451 Cavalry Horse | 2 MeshParts + 54 parts, no rig | 12.4 × 6.6 × 4.4 | MeshPart 2, Part 54, Model 5 | 0 | none | none | none |
| 8587336685 ACS 2.0.1 Napoleonic Muskets | 5 ACS tools (musket, rifle, pistol, bayonet charge, sabre) + gun models | 1.3 × 10.2 × 9.3 | MeshPart 53, UnionOperation 39, Part 14, Sound 59, ParticleEmitter 15, Tool 5, ModuleScript 10 | 10 ModuleScripts (`ACS_Settings`, `ACS_Animations` × 5): settings tables | **none** (no `require(<number>)`, `getfenv`, `loadstring`, `HttpService`, purchase or teleport calls, or encoded strings) | Muzzle, Chamber, NVAim (ACS) | none |

**The horse has KeyframeSequences.** Jeremy can publish these from his own account so they play in the game (`tools/intake/README.md` step 4). We don't have to write the gaits by hand. The loop flag is off on all 5; set it when publishing (or with `track.Looped = true` in code).

## 3. Cleaned and saved (README step 3)

| File | Built from | What was done | Attachments added |
|---|---|---|---|
| `src/replicated-assets/Assets/Horses/horse_basic.rbxm` | 3381058398 | The Humanoid is replaced by an AnimationController + Animator, and the stray Animation is removed. The 5 KeyframeSequences are kept in `AnimSaves`. Root and head are hidden. All parts have CanCollide, CanTouch and CanQuery off. Only the root is anchored, and every limb is Massless. The pivot is on the ground under the root, facing −Z (hooves at y = 0). | `SaddleAttachment` on Torso (just behind the withers, y 6.47), `HitchAttachment` on Torso (chest front, y 4.75) |
| `src/replicated-assets/Assets/Weapons/wpn_musket_early.rbxm` | 8587336685, `GunModels.Musket` | Only the 9 visible MeshParts are kept (stock, metal, furnishings, lock, ramrod, strap). Every ACS script, tool, sound, particle, union and attachment is dropped. The parts are welded to `Body`. Colors and materials only, no textures. 6.6 studs long, lying along Z. | `RightGripAttachment` on Body at the lock; the pivot is there too |

Both files load in a Rojo build: `ReplicatedStorage.Assets.Horses.horse_basic` and `ReplicatedStorage.Assets.Weapons.wpn_musket_early`. All 21 horse mesh ids survive, and there are 0 scripts. Each model carries `SourceAssetId`, `Creator` and `Licence` attributes.

**Notes for M1:**
- **The horse is big next to an R6 soldier:** withers about 6.8 studs against a 5-stud man, and 13.4 studs from nose to tail. The bible's 2 × 5 footprint won't fit. Either scale it (`Model:ScaleTo(0.75)` keeps the joints; keyframe position offsets are tiny), or widen cavalry spacing. Decide when the first rider sits on it.
- **The musket grip** is at the lock, with the musket lying along Z. Its rotation against the R6 `RightGripAttachment` needs a real check, with a soldier holding it, in M1.

## 4. Toolchain changes this run forced

- **Rojo 7.4.4 → 7.7.1.** Studio now saves MeshPart meshes as the new `Content` type. Rojo 7.4.4 silently dropped them, so every horse mesh came out empty in a Rojo build. 7.7.1 keeps them; this was checked on the built place.
- **Lune 0.8.9 → 0.11.2.** 0.8.9 can't read current Studio place files ("Decompression failed"). The tests pass on 0.11.2 (29/29).
- **New:** `tools/intake/extract.luau` writes each cleaned asset from a saved intake place to its `.rbxm`.

## 5. Not done, and why

- **Hats (8431554325, 8277354730, 11164591248) and the coat pack:** not cleaned. The brief limited step 3 to the horse and the musket.
- **The other 3 horses:** inspected only. 7915666367 is the fallback rig (parts and unions, under budget). 4924115616 is a 9-part block horse for far LOD.

## 6. Second run, 2026-12-21 (after Jeremy got some assets)

`InsertService:LoadAsset` still refuses every candidate except the Borodino pack ("Requester does not have permission for Asset"), even after "Get". It seems to load only assets owned by the account in a way the toolbox "Get" doesn't cover. That is not needed any more: intake uses Studio's insert (D13).

| Saved | From | Notes |
|---|---|---|
| `Assets/Hats/hat_bicorne_athwart.rbxm` | 8431554325 | 1 MeshPart, 3.59 × 1.35 × 2.14 studs. `HatAttachment` 0.35 above its bottom. Triangles (store): 808, vs the 300 budget (2.7×) |
| `Assets/Hats/hat_tricorne.rbxm` | 8277354730 | one of the pack's 3 identical meshes, 3.32 × 1.16 × 1.62. Triangles (store): about 6,970 (23× the budget) |
| `Assets/Hats/hat_shako_stovepipe.rbxm` | 11164591248 | "9eChasseur": shako, plate, chinstrap, chords, company ball, battalion dot (covers dropped), welded, attached at the pack's own head point. Triangles: about 1,300 per hat on the pack average (4.4×); the per-mesh count is unreadable from Studio |
| `Assets/Coats/coat_borodino_line.rbxm` | 10949899913 | 17 mesh pieces from the pack's first figure, stored relative to each limb (Torso, arms, legs) |

**The EddieOff1c1al packs have no Shirt or Pants at all.** Each figure is an R6 rig with 3D mesh pieces (coat skirts, lapels, belts, cuffs, gaiters) and textured sub-models welded on its limbs: 5,756 MeshParts and 13,044 Textures for 191 figures, about 30 pieces a figure. So the bible's 9B.3 plan (tinted classic shirt templates) doesn't apply to them; see D26.

Triangle counts can't be read in Studio for meshes we don't own (EditableMesh refuses them), so the hat numbers above are the store's.

## Second intake, 2026-12-21 (Jeremy now owns the packs)

`InsertService:LoadAsset` now loads 4 of the 48 candidates: the four EddieOff1c1al uniform packs
(10949899913 as before, plus 11326199539, 12488727148, 11780670985). The horses, muskets and hats
still refuse ("no permission"). The three new packs went through intake in a local place built from
`tools/intake/place.project.json` (`build/intake.rbxl`), with `tools/intake/coatpieces.luau` and
`tools/intake/extract.luau`.

| Pack | Figures | Scripts | Looks (torso colour signature × count) |
|---|---|---|---|
| 11326199539 Irish & Swiss | 30 | 0 | 6 looks: white/maroon/black ×8, white/maroon/grey ×4, white/green/orange ×7, green/white/orange ×5, white/green ×3, white/maroon ×3 |
| 12488727148 Austrian | 23 | 0 | 16 looks, 1-3 figures each (white coats with gold, bronze or green; black; brown) |
| 11780670985 Grenadiers | 119 | 0 | 7 looks: white/black/bronze ×72, white/black/grey ×36, 4 others |

The figures are anchored NPCs: their coat pieces sit under each limb part with no welds, so each
coat is every part under the Torso, arms and legs (the head is left out; parts over 3.2 studs
would be kit, none were found), stored relative to its limb like `coat_borodino_line`.

| Saved | From | Pieces | Notes |
|---|---|---|---|
| `Assets/Coats/coat_swiss_line.rbxm` | 11326199539 | 19 (torso 7, arms 3+3, legs 3+3) | the first white/maroon/black figure |
| `Assets/Coats/coat_austrian_line.rbxm` | 12488727148 | 32 (torso 16, arms 2+2, legs 6+6) | the first white/gold/bronze figure; worn by side 2 for now |
| `Assets/Coats/coat_grenadier.rbxm` | 11780670985 | 39 (torso 17, arms 6+6, legs 5+5) | the most common figure (72 of 119); its grenadier cap is on the head and wasn't taken |

Every saved MeshPart keeps its MeshId (checked with Lune), and every file has 0 scripts and the
SourceAssetId, Creator and Licence attributes. The coat's main colour is re-tinted to the side's
coat colour, as before (D26). Part cost: up to 39 more parts a soldier for the grenadier coat, so
these stay on near soldiers only once the phone numbers say so.

## Jeremy's inventory, second look (Dec 21)

These items were found in Jeremy's Roblox inventory with Studio's asset search; I couldn't see when they were added. Each was inserted into a test window with every script deleted. None is in the game. Part counts are BaseParts. Studio's script tools can't read triangle counts.

**Napoleonic Starter Pack** (10748731996, ChrisCoder100): about 6,700 parts and 2 scripts, in folders. Pictures: docs/screenshots/starter-pack-1.jpg (soldiers, flags, weapons, hats, horses) and starter-pack-2.jpg (buildings, bridge, trees).

| Folder | Pieces (parts each) | Worth using? |
|---|---|---|
| 18e Models | 8 named French figures of the 18e de ligne, R6: Fusilier (27), Grenadier (32), Voltigeur (32), each also in a winter version (24 to 32), plus 2 officers | **Yes.** These are the only figures in any pack that are clearly named French line infantry. Good candidates for side A. |
| Flags | FrenchGreenGrenFlag (40), FrenchRedVoltFlag (40) | Maybe. They are French unit colours, but our rule is our own flag designs, not real nations' flags. |
| Weapons | Musket (19), Flintlock (13), Sabre (4), Rifle (13) | Yes: musket, sabre and rifle meshes (scripts removed) |
| Hats | 18e Fusilier, Grenadier and Voltigeur shakos and officer hats (8 to 10 each) | Yes, matching the 18e figures |
| Equipment | backpack (4), cartridge boxes (4), bayonet and sabre scabbards (3), canteens (1), aiguillette (2) | Yes, as kit pieces |
| Horses | Horse (43), Officer Horse, Polish Officer Horse, Polish Horse, Horse (9 each) | Yes: the 9-part horses look light enough for cavalry |
| Artillery | 6 lb and 12 lb cannon (102 to 106), 5 in. howitzer (102), ammunition chest (43), roundshot and canister piles (21 to 33) | Yes, for the batteries (about 100 parts a gun) |
| Buildings | church (902), town houses (527 to 707), houses (156 to 342), tents (11 to 46) | Maybe for maps; heavy |
| Nature | trees (3 to 4), bushes (1), corn (1) | Yes, cheap |
| Bridge | Bridge (235) | Maybe, for the River Crossing map |
| Particles | smoke, fire, explosions | No: we have our own VFX |
| (DELETE), Rip Bozo, Strasbourg Bonuses, Veneration, Target | label parts, a dummy, group rewards | No. **Flag:** "Veneration" and "Strasbourg Bonuses" look like rewards from a group's own game. Check the creator's page before using anything from this pack. |

**Napoleonic stuff** (6660077455, rafalt12222): 38 R6 figures, a Charleville musket, 40 scripts (deleted), 1,170 parts. Not yet looked at figure by figure.

**New Napoleonic Mesh Hats** (1976811421, CheetahSp33d): 89 parts, 6 scripts (deleted). Hat meshes.

**Napoleonic Flag** (8094124941, CT5461): a flag tool, 24 parts, 4 scripts (deleted).

**ACS 2.0.1 Napoleonic Muskets** (8587336685, Emoji222OfficerEmoji): a gun-kit add-on, 106 parts, 10 scripts (deleted). Its meshes only could be used. The kit itself is not suitable.

**"e"** (14867170695, vividinsecta): 1 R6 figure, 53 parts, no scripts.

**"Model"** (17358496374, vividinsecta): 2 R6 figures, 87 parts, no scripts.
