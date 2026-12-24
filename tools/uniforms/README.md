# Painted, dyeable line-infantry uniform

One Shirt picture and one Pants picture (`out/`), dyed per regiment. Replaces the pack uniform's
welded cloth pieces. In the game since Dec 23 (`Config/UniformKit`, `Render/UniformKit`).
The set is uploaded: don't upload it again.

- `draw_uniform.py` paints both pictures (its docstring explains the layers).
- `render_sample.py`, `build_kit.py`: Blender previews. Hat, musket and face there are stand-ins.

## Dressing one R15 block man

| Slot | Set |
|---|---|
| coat | `Color` of UpperTorso, LowerTorso, both UpperArms and LowerArms |
| trousers | `Color` of both UpperLegs, LowerLegs and Feet |
| skin | `Color` of Head and both Hands |
| facings | `Shirt.Color3` |
| belts, brass, gaiters | leave `Pants.Color3` white |

If a `BodyColors` object is present it may overwrite the part colours: remove it.

Hat: the pieces under `Head` in `uniform_red_swiss`, which are plain-coloured and so can be dyed.
Keep the body (1.45 x 1.49 x 2.01), its trim (1.45 x 1.44 x 1.67), `Chords`, `Plate` and the two
`Plume`s; leave off the six cockade discs, `Buzz`, the neck tie and the chinscales. That makes about
28 parts a man: 16 body, 5 musket and loading props, 1 moustache, 6 hat.

## Studio test (private; never publish, don't save to "lines")

The first two pictures (lapelled coat, belts painted on) are already up. This is the full set, all private:

- 8 pictures from `out/`: `shirt-` and `pants-` for `line-infantry`, `closed-single`, `closed-double`
  and `greatcoat`, the `-no-belts` ones only.
- 18 items from `game/`, each one FBX (its meshes: 72 in all) and one PNG.

1. Set each MeshPart's `Size` and weld offset from `game/placement.json`; the FBX's own scale and facing
   may come in differently. Each piece gets a SurfaceAppearance with the item's PNG as `ColorMap` and
   `AlphaMode` Overlay, `DoubleSided` on, no collision, no query, massless. `MeshPart.TextureID` won't do:
   it ignores `Color`.
2. Start with one man in the flared shako and `cross-belts`. The plate must face front, the brass must not
   take the dye, and changing `Color` on `cord`, `plume`, `strap` and `felt` must change only that piece.
   If that fails, stop there and report with a picture before uploading the rest.
3. Every item once, front and back, next to `out/variants-front.png` and `out/variants-back.png`. Look for
   skin through hats, straps sunk in the coat, and skirts clipping while a greatcoat man walks and runs.
4. Then regiments: fps marching and in the 3-regiment melee, CPU render ms, part count and memory, against
   the old uniform in the same build and sitting. Baseline from Dec 22: 46 marching, 38 in melee.

## Coat cuts, hats and worn kit

`draw_uniform.py out_dir` paints four cuts (lapels, closed with one button row, closed with two, greatcoat),
with white, black or no belts (none goes under a sash or cuirass). `hats.py` holds the 12 hats, knapsack,
cuirass, sash, double sash, and the greatcoat's collar, hip and two skirts, which weld to the upper legs
so they part and swing as he walks. The game wears the `-no-belts` pictures: cross straps are
the `cross-belts` item, so they have their own dye. What players can colour, by piece name: `strap` (cross
and pack straps), `sash`, `sash_under`, `plume` (feathers), `cord` (hat piping, cords and the tartan's
ground), `tartan`, `tartan_2`, `felt`, `facing`, `coat`, `blanket`. `build_game.py` turns each into the files the game uses, in `game/<name>/`: a light FBX
with one mesh per dye, and one texture. How to set them up in Roblox is in its docstring.
`render_variants.py` and `sheet.py` render those same files, so the pictures show the final models.
