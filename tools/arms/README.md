# Arms: models, finishes and the private Studio test

- `build_arms.py` builds the models (docs/arms-models.md names the real piece behind each one).
- `make_config.py build` writes `game/` (one FBX an item, one PNG a finish) and `src/shared/Config/ArmsKit.luau`.
- `src/client/Render/ArmsKit.luau` puts them in the men's hands. With no ids it does nothing: the old musket stays.

## Upload (private; never publish)

All 36 models and 7 pictures are uploaded (Dec 24, two batches, each on Jeremy's yes for that batch). Upload nothing again unless its model changes and Jeremy says yes.

1. Upload every `game/*.fbx` as a Model and every `game/fin_*.png` as an Image, private.
2. Read the one MeshId out of each model and write `tools/arms/meshids.json`:
   `{"meshes": {"wpn_rifle": "rbxassetid://..."}, "finishes": {"fin_plain": "rbxassetid://..."}}`
3. `python tools/arms/make_config.py` (or fill the ids into `Config/ArmsKit.luau` by hand), build, and look.

## Look for

1. Line man standing, aiming, firing: lock on his right side, butt down, muzzle where the old one was, bayonet
   socket round the barrel with its blade to one side. If a gun lies on its side or points back, look at the
   pose, or at `ArmsKit.gunSize` for its size (`TURN` is gone).
2. The reload: the ramrod goes into the muzzle. The rifle is shorter than the musket the clip was made for, so its
   ramrod may show past the muzzle: note how much.
3. Rider: sword in the fist, edge down. Light infantry carry the Baker rifle.
4. A mesh that comes in at another size is fine: the config sets `Size`.
5. fps in 5v5 beside the old musket (the old one is 2 parts and more triangles; ours is 1 part, about 1,100).
