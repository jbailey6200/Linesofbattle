# Painted, dyeable line-infantry uniform

One Shirt picture and one Pants picture (`out/`), dyed per regiment. Replaces the pack uniform's
welded cloth pieces. Nothing in `src/` uses this yet: it is waiting on the Studio test below.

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

Upload only `out/shirt-line-infantry.png` and `out/pants-line-infantry.png`, as private images.

1. One man, close up, front and back. Does the half-transparent shading blend over the part colour?
   Do the belts (Pants) show through the gaps in the Shirt? Do folds and cuffs line up at the
   elbow, knee and waist? If any answer is no, stop and report with a picture.
2. Coat, facings, trousers, plume and hat in three schemes, `LOOKS` in `render_sample.py`.
3. Only then the regiments: fps marching and in the 3-regiment melee, CPU render ms, part count and
   memory, against the same build with the old uniform measured in the same sitting.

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
