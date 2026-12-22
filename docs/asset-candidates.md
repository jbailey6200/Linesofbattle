# Asset candidates (task 0.6 prep)

These are the Creator Store candidates from bible 8B.2 to 8B.5 and 10B.8. I looked them up on 2026-12-21 with Roblox's public web APIs, without logging in:

- `apis.roblox.com/toolbox-service/v1/items/details`
- `economy.roblox.com/v2/assets/<id>/details`
- `toolbox-service/v1/marketplace/10` (search by creator)

None of them has been opened in Studio yet. Every one stays a candidate until `tools/assetcheck.luau` and the intake steps in `tools/intake/README.md` pass it. Only then does it get a row in `docs/licenses.md`.

**Column meanings**

- **Kind**: all of them are Models (asset type 10). The MeshParts column counts what is inside, as the store reports it.
- **Tris**: the store's triangle count for the whole model. For a pack, that is every item in it added together.
- **Budget**: the near-LOD budget per item from bible 8B.1 (hat 300, weapon 400, horse 2,500).
- **Votes**: up / down (up %).
- **Updated**: when the asset was last updated.
- Every candidate is free unless the table says otherwise.

## Horses (8B.5)

| Id | Name | Creator | Updated | Votes | Scripts | MeshParts | Anims | Tris | Notes |
|---|---|---|---|---|---|---|---|---|---|
| 3381058398 | horse rigged and animated | BlckBrryJam | 2019-07-05 | 37 / 13 (75%) | 0 | 21 | 1 | 4,547 | Description: "Free to use! But please give credit!" It lists idle, walk, trot, canter and gallop animations. 21 parts, Motor6D-style rig. It is **1.8 × over the 2,500-triangle budget**. |
| 101755068593529 | Rigged Mount Pack x8 Animated Horse Wolf Saddle | Lukami_th | 2026-11-27 | 0 / 0 | 0 | 8 | 0 | 64,655 (8 mounts) | **Paid: US$4.99.** Skinned MeshParts with bones and 4 KeyframeSequences each (idle, walk, run, eat). It has a Seat. About 8,000 triangles per mount. **Out**: paid, and over budget. |
| 4924115616 | Animatable Horse | louistr2000 | 2020-04-20 | 0 / 0 | 0 | 0 | 0 | 86 | A rig made of parts with no meshes (1 decal). Very cheap; could be the far or mid LOD, or an option C horse. |
| 7915666367 | Horse (Animator edition) | swallila | 2021-11-06 | 0 / 0 | 0 | 0 | 0 | 1,854 | "Version of my horse model for animators." A rig only, under budget, with 2 decals. Needs our own gaits (pose tables). |
| 9846597451 | Cavalry Horse | 222elysian | 2025-07-15 | 0 / 0 | 0 | 2 | 0 | 5,736 | 2 MeshParts (probably a skinned body plus tack). 2.3 × over budget. |

**Best horse pick: try 3381058398 first, and keep 7915666367 as the fallback.**

- **Why 3381058398:**
  - It is the only free candidate that is rigged and comes with the full set of gaits.
  - It is the only one with real votes (75% of 50).
  - It has no scripts.
  - Its license is stated: free with credit. We add it to the game description and `docs/licenses.md`.
- **Its two risks, for intake to settle:**
  - **Triangles:** at 4,547, 154 horses come to about 700,000 triangles. The near tier needs a lighter version. The bible allows at most 40 near horses on phones, and mid and far use simpler meshes anyway.
  - **Animations:** the store reports 1 Animation object but no KeyframeSequences. A Roblox animation only plays in a game whose owner owns it. Unless the KeyframeSequences are inside the model, we write the gaits as pose tables (bible 8B.5).
- **Why 7915666367 as the fallback:** it is under budget (1,854 triangles) and is made for animating, so pose tables fit it.
- **Why 4924115616 too:** at 86 triangles it is a cheap mid/far LOD horse, or a horse for option C.

## Weapons (8B.2)

| Id | Name | Creator | Updated | Votes | Scripts | Tris | Notes |
|---|---|---|---|---|---|---|---|
| 8587336685 | ACS 2.0.1 Napoleonic Muskets | Emoji222OfficerEmoji | 2022-10-29 | 6 / 4 (62%) | 10 | 9,447 (5 tools) | Built for ACS, a weapon framework, so its scripts are framework code. **Keep only the meshes.** About 1,900 triangles per musket, over the 400 budget. |
| 4805759342 | Musket | PeachArchitect | 2020-03-22 | 186 / 14 (93%) | **123** | 211,800 | This is a whole weapon kit, not one musket: 20 tools and 359 sounds. **Flag: heavy script load. It looks like a kit lifted out of a game, and has the highest backdoor risk.** Use the mesh only, or skip it. |
| 8998926596 | musket | ThePlayboxBois | 2022-03-03 | 70 / 20 (78%) | 10 | 13,399 | One tool. Use the mesh only. Over budget. |
| 18718683494 | [ACS 2.0.1/RCM] Flintlock Pistol | Uangker | 2024-07-30 | 9 / 1 (90%) | 3 | 13,731 | ACS framework. Use the mesh only. |
| 9632424040 | Flintlock Pistol | LagLordd | 2022-05-15 | 8 / 2 (80%) | 0 | 1,460 | Clean. Better than 18718683494 for an officer prop. |
| 248956191 | Cavalry Sabre | CaptainZane01 | 2015-05-16 | 0 / 0 | 2 | 538 | Tool with scripts; strip them. |
| 5016688709 | Cavalry Sabre | Hosp_italis | 2020-05-11 | 5 / 5 (56%) | 0 | 2,347 | Clean, but heavy. |
| 3381134223 | Improved Cavalry Sabre for TGW | sovietapples | 2019-06-28 | 0 / 0 | 3 | 5,387 | **Flag: named for "TGW", apparently another game or group. Skip it**, as 8B.1 says. |
| 14889159431 | Lance | Red_turtle2022 | 2023-09-26 | 0 / 0 | 0 | 1,842 | Clean. |
| 843061969 | Lance | Chrothium | 2017-05-29 | 0 / 0 | 6 | 696 | Tool scripts; strip them. Close to budget. |
| 3161055531 | Light Cannon and Limber | pineycone1995 | 2019-05-09 | 0 / 0 | 0 | 564 | Clean and very light. |
| 3160348195 | Medium Cannon and Limber | pineycone1995 | 2019-05-09 | 0 / 0 | 0 | 564 | Clean. Same family as the light cannon, so the two match. |
| 15457038560 | Napoleonic Era Cannon | bald_rice | 2023-11-25 | 0 / 0 | 0 | 1,964 | Clean. |
| 11535465072 | Snare Drum | Dzyev | 2022-11-12 | 7 / 3 (73%) | 0 | 9,112 | A modern drum ("Yamaha SZF Series"): wrong era and far over budget. Build our own instead. |

**Musket pick:** take the meshes from 8587336685. They are the only set made as period muskets, in 5 variants. Delete every ACS script. All three musket candidates are over the 400-triangle budget, so at near LOD a musket is either decimated or built from parts (bible 8B.7 allows 3 to 8 parts). This needs your call once intake has measured each one.

## Hats (8B.4)

| Id | Name | Creator | Updated | Votes | Scripts | MeshParts | Tris | Notes |
|---|---|---|---|---|---|---|---|---|
| 8277354730 | Tricornes | Wintericus | 2021-12-18 | 0 / 0 | 0 | 3 | 20,901 | About 7,000 triangles per hat: **23 × over the 300 budget.** |
| 5050862519 | Tricorne | martyrpops | 2020-05-18 | 0 / 0 | 2 | 0 | 3,112 | Strip the scripts. Over budget. |
| 109448432383240 | Tricorne | Captain_VulcanII | 2025-05-23 | 0 / 0 | 0 | 6 | 3,742 | Clean, but over budget. |
| 8431554325 | Napoleonic Bicorne | CT5461 | 2022-01-02 | 0 / 0 | 0 | 1 | 808 | Clean and a single mesh, the closest hat to budget (2.7 ×). |
| 8541201095 | Old Guards Bearskin Pack | therealcandycatxd | 2022-01-15 | 0 / 0 | 0 | 18 | 4,628 | Clean, about 260 triangles per part. |
| 110203283509069 | Bearskins | AMON_948404830384 | 2024-09-28 | 0 / 0 | 0 | 35 | 37,479 | Heavy. |
| 11164591248 | French shakos | alexandraIVSOV | 2022-10-04 | 0 / 0 | 0 | 2,642 | 308,791 | A huge pack. Pull out single shakos only. |
| 14416887619 | russian shakos | madnobot | 2023-08-13 | 0 / 0 | 0 | 41 | 6,780 | Clean. |
| 15076794996 | Russian hussar 18e | spike2281_ru | 2023-10-15 | 0 / 0 | 3 | 150 | 31,659 | Comes with 9 animations, 27 sounds and 3 scripts. **Flag: looks like a character lifted from a game.** Use it as a reference only. |

**Hat budget warning:** none of the free hats meets the 300-triangle near budget. Either the budget moves to about 1,000 triangles for the hats we use, or hats get decimated or rebuilt. That is a Gate 0 / M5 decision, and the step-0 test will show what the triangles actually cost.

## Coats (8B.3): EddieOff1c1al

The creator has 12 public models. These are the uniform packs; all are free, have no scripts, and are NPC packs (R6 figures with Shirt and Pants):

| Id | Name | Updated | Votes | Tris | Use |
|---|---|---|---|---|---|
| 13361403897 | 18th Century uniforms | 2023-05-06 | 0 / 0 | 162,334 | `coat_long` (1700 to 1750) |
| 11723441390 | 18th Century French Units NPC Kit | 2022-12-03 | 0 / 0 | 93,187 | `coat_long`, `coat_regimental` |
| 10886364129 | French Revolutionary Wars NPC pack | 2022-09-11 | 10 / 0 (100%) | 804,660 | `coat_regimental`, `coat_artillery` ("you'll have to color the coats") |
| 10949899913 | Bloody Borodino 1812 NPC pack | 2022-09-18 | 19 / 1 (96%) | 799,633 | `coat_short`, `coat_dragoon` |
| 11326199539 | Bloody Borodino 1812 Irish & Swiss Expansion Kit | 2022-10-20 | 10 / 0 (100%) | 721,155 | extra cuts |
| 12488727148 | Bloody Austerlitz 1805 Austrian NPC Pack | 2023-02-14 | 0 / 0 (83%) | 407,026 | `coat_short` |
| 11780670985 | Bloody Austerlitz 1805 Grenadiers NPC Pack | 2022-12-09 | 0 / 0 | 853,937 | grenadier figures |
| 11771978938 | Bloody Austerlitz 1805 Voltigeurs NPC Pack | 2022-12-08 | 0 / 0 | 740,758 | `coat_light` |

The triangle counts are for whole packs of figures, hats and gear included. What we want from these packs is the **Shirt and Pants templates**, which cost no triangles.

**Flag (low):** "Bloody Borodino" and "Bloody Austerlitz" look like the creator's own series names. A search of Roblox games found no game with those names. Before using a template, check that the creator's own profile or description does not say it was taken from another game.

## Map kit (10B.8)

| Id | Name | Creator | Updated | Votes | Scripts | Tris | Notes |
|---|---|---|---|---|---|---|---|
| 8982580591 | Napoleonic War Starter Pack | RaRadithya | 2022-03-02 | 18 / 2 (90%) | 2 | 669,769 | Comes with 63 sounds and 719 MeshParts. Take only the trees. Strip the scripts. |
| 8092188374 | Mesh Wooden Fence | logoffkid | 2021-11-25 | 93 / 7 (93%) | 0 | 3,436 | Clean. |
| 16528184461 | Wooden Fence | 2races | 2024-02-25 | 19 / 1 (95%) | 0 | 7,552 | Clean. Heavier than 8092188374. |
| 10503808796 | Stone Wall | L2_O8 | 2022-08-06 | 19 / 1 (96%) | 0 | 12 | Clean: one textured block. |
| 8891531269 | Stone Rock Wall | choychoy003 | 2022-02-21 | 48 / 12 (81%) | 1 | 1,478 | Strip the script. |
| 4888337594 | FREE [OLD] FarmHouse. | Furniture_build | 2021-02-16 | 20 / 0 (100%) | 7 | 231,570 | **Too heavy**, and it has scripts. Skip it. |
| 5601398363 | FarmHouse | SpookySquidington | 2020-08-22 | 0 / 0 | 0 | 1,088 | Clean and light. Pick this one. |
| 6761904326 | Windmill village one piece model island | espaho | 2021-05-03 | 94 / 6 (94%) | 0 | 174,942 | A whole island. Pull out the windmill only; probably too heavy. |
| 4477728407 | Church | Sir_IArictus | 2019-12-01 | 94 / 6 (94%) | 0 | 16,120 | Clean. |
| 222836185 | Stone Bridge | Dexhall | 2015-03-04 | 0 / 0 | 0 | 444 | Clean and light. |
| 10703323853 | Stone Bridge | MatiFid | 2022-08-24 | 0 / 0 | 0 | 7,400 | Clean, as one textured mesh. |

## Flags at a glance

- **Skip:**
  - 3381134223: named for another game or group.
  - 101755068593529: paid.
  - 4888337594: far too heavy, and has scripts.
- **High backdoor risk, so use meshes only:**
  - 4805759342: 123 scripts.
  - 15076794996: looks lifted from a game.
  - Every ACS kit: 8587336685, 18718683494.
- **Over the near budget in every category:** muskets, hats and the best horse. Intake measures each one (see the assetcheck triangle estimates), then the budget is either confirmed or raised at Gate 0.

## Re-running the lookup

`python tools/intake/lookup.py out.json` re-runs it (public endpoints only, no login, no cookie).

## Faces (Jeremy Dec 21, one-scene build)

Free Creator Store moustaches used by SoldierFactory (SpecialMesh ids in code; no scripts inside either; one part per man):

| Name | Asset id | Creator | Used as |
|---|---|---|---|
| Large Mustache | 15372617280 (mesh 15372482767, texture 15372482823) | TheCactusOverlord | walrus style |
| Mustache | 15059784032 (mesh 15059729581) | The_ChickenMan08 | curled style |

Looked at and not used: "Walrus Mustache" / "Handlebar Mustache" by The Gottwald Family (described as copies of avatar-shop items), "Mustache_BrushAccessory" (looks like an exported catalog item). Thin and sideburn styles are simple parts (no free piece fitted). Faces are the built-in classic Roblox face (rbxasset://textures/face.png). Triangle counts not measured yet.

## Sounds (Dec 21, hill scene)

Free Creator Store audio. Each one was checked to load and play in a test place (IsLoaded, TimeLength). Audio assets carry no scripts.

| Id | Name | Creator | Length | Use | Licence |
|---|---|---|---|---|---|
| 130729359112925 | Musket Single Shot Close | ruqyv | 2.6 s | each man's shot, near | Free on the Creator Store, public audio |
| 129944384098631 | Musket Single Shot Distant | ruqyv | 3.4 s | shots heard from 150 studs or more | Free on the Creator Store, public audio |
| 1842279455 | Tenor Drum Sounds (b) | APMOfficial | 21.4 s | drum loop while a nearby regiment marches | APM Music library, licensed for use in Roblox experiences |
| 86035037107172 | Footsteps on the grass | tempgz | 6.2 s | feet loop while marching | Free on the Creator Store, public audio |

The cannon sound is still the client's built-in placeholder. The artillery is out of the hill scene anyway.
