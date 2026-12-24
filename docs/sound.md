# Sound

Every sound is a named slot in `src/client/Sound/SoundBank.luau`. To replace one, change its one `ids` line to `"rbxassetid://<number>"`; several ids take turns at random. An empty list is silent and safe. For each new clip: add its row to `docs/licenses.md`, and give "lines" permission to use it before the id goes in, or Studio refuses to save the place.

Nobody has listened to any of this yet: volumes, reaches and the built-in stand-ins were chosen on paper.

## How it works

- `SoundPlayer`: 28 sounds at once (14 on a touch device), each with its own limit, shortest gap and reach. A more important sound takes the place of a less important one. An unknown name, an empty slot or a clip that won't load is silent; clips that won't load are named once in the output.
- Volume: SoundGroup "Battle" follows the player's Sound setting, "Buttons" the Buttons setting; 0 is mute.
- From the overhead view, the player hears from 70 studs over the field, not from up at the camera.
- `SoundRules`: how many, how often, which. Tested in `tests/Sound.spec.luau`.
- `BattleSound`: the hooks. `UiSound.play(name)`: buttons and panels.

## Clips still needed (empty slots)

| Slot | Clip to find |
|---|---|
| chargeHorse | cavalry charge call on a bugle, about 3 s |
| chargeFoot | 20 to 40 men yelling as they go in, about 3 s, a drum roll under it is welcome |
| shout | one man's shout or grunt in a fight, 2 to 4 different clips |
| hoofWalk, hoofTrot, hoofGallop | loops: a troop of horses on grass at each gait (one clip may serve all three) |
| battleStart | short drum roll or bugle call, 2 to 3 s |
| cheer | crowd of men cheering, 3 to 5 s |
| wind | loop, 30 s or longer: light wind over fields, a few birds |
| campFire | loop, 10 s or longer: a camp fire crackling |
| ballDirt | short dry thud in soil |
| ballWhiz | chosen: 77736455292000 and 76818267001119; "lines" needs permission first |

## Every sound

"Stand-in" is a file built into the Roblox client; check it in Studio.

| Slot | Plays when | Clip now |
|---|---|---|
| musketNear / Mid / Far | a volley: 1 crack for one aimed shot, up to 6 for a full line (4 on a phone); by distance: under 150, 400, beyond | store: 130729359112925, 129944384098631 |
| cannonNear / Mid / Far | a gun, shell or canister (no unit has one yet) | stand-in: impact_explosion_03, bass |
| ballWhiz | a ball passes within 6 studs of the camera | EMPTY |
| ballDirt | a miss strikes the ground close by | EMPTY |
| reload | a regiment within 60 studs is loading: a quiet click now and then | stand-in: snap |
| marchDrum, marchFeet | loops at the nearest marching foot, within 160 studs | store: 1842279455, 86035037107172 |
| hoofWalk / Trot / Gallop | loops at the nearest moving horse, by its speed | EMPTY |
| hoofBeat | single beats, only while that gait's loop is empty | stand-in: collide |
| horseFall | a rider and his horse go down | stand-in: collide, slow |
| steel, thrust, butt | a blow lands in a fight within 170 studs: uneven, more often with more men | stand-in: swordslash, swordlunge, collide |
| shout | with about one blow in four | EMPTY |
| fall | about one in three of the men who fall near you, quiet | stand-in: collide, slow |
| chargeFoot, chargeHorse | a charge is ordered | EMPTY |
| unsheath | the same moment: the officer's sword | stand-in: unsheath |
| impact | a charge strikes home (with dust, and a shake when near) | stand-in: impact_explosion_03, fast |
| killTick | with each kill skull | stand-in: clickfast |
| countdown | each of the last 5 seconds: before the march out, of deployment, of the battle | stand-in: button |
| battleStart | the battle begins | EMPTY |
| victory, defeat | the result, for a player who fought | stand-in: victory, bass (slow) |
| cheer | with victory | EMPTY |
| respawn | your regiment is back on the field | stand-in: unsheath, slow |
| stake | light infantry's stakes go in: four knocks | stand-in: collide |
| flagUp, flagDown | at a point's pole, as its banner starts to move | stand-in: swordlunge, slow |
| pointTaken, pointLost | your banner reaches the top; your banner comes off the pole | stand-in: electronicpingshort, normal / slow |
| wind | loop, on the field | EMPTY |
| campFire | loop, at the camp's fire | EMPTY |
| uiClick, uiConfirm, uiDeny, uiCoin, uiReward, uiStar, uiOpen, uiClose | `UiSound.play("click")` and so on, from the panels | stand-in |

Not done: music, birds as their own sound, voices for orders other than the charge, vibration.

## Effects that come with them

- Charge: brown dust along the clash (8 puffs, 4 on a phone) and a camera shake of up to 0.4 studs for half a second within 130 studs. Off with the Shake setting, and with Roblox's reduced motion.
- Hoof dust from a trot up, within 180 studs; a puff of dust and a few sparks with blows that are heard.
- Smoke setting off: 40% of the smoke, gone in under half the time.
- Particles born per second are capped: 700, or 200 on a phone (`src/client/Render/VfxRules.luau`). The banks of smoke have their own pool of 40.
- SideColors setting on: the red side's banners at the points are orange.
