# Gun models: the real piece behind each one

Jeremy, Dec 24: "model our cannon to be identical to real 6lb horse artillery ... a couple of cannon options"; the
American model 1841 was turned down as "maybe too late", so every gun here served in the Napoleonic Wars. Later that day:
"Make some for some larger guns and one for a mortar", "Model + animation check/change" (which guns was left to us).

`tools/guns/build_guns.py` builds the pieces in inches (0.09 studs an inch: a 60 in wheel is 5.4 studs, to a
soldier's hairline). `assemble.py` holds how they fit, `drill_guns.py` and `drill_mortar.py` the crews' drills (`crew.py` solves them), `make_config.py build` writes the
game files (`tools/guns/game`, `Config/GunKit`, `Render/Anim/GunKeys*`). Nothing is copied from anyone's mesh or
drawing; photos and drawings were only looked at and measured, and stay out of this repo. The guns differ in looks only.

| Gun | Read from a source | Read off photos, or estimated |
| --- | --- | --- |
| British light 6-pounder, Royal Horse Artillery | Barrel 5 ft, 6 cwt; block trail and the two-box limber as on the Woolwich model of about 1825 | Every carriage and limber measure, off photos of that model |
| French Year XI 6-pounder (1803) | Barrel 180 cm, calibre 95.8 mm | Carriage and limber, off photos of the captured guns at Waterloo and the Invalides |
| Austrian cavalry 6-pounder (Liechtenstein system) | Barrel, wheel and carriage off a scaled drawing of the 1752 6-pounder; trail 2 ft longer, 51 in wheels (Vienna inches), five men on a stuffed bench, spike limber with no chest (Smola, 1827) | The bench's shape, the foot rails and the limber's size |
| British 9-pounder (1805) | Barrel 5 ft 11.4 in, calibre 4.2 in, 13.5 cwt, 8 horses | The barrel's outline (the 6-pounder's, thickened to the weight), the wider carriage; its limber is the 6-pounder's |
| French 12-pounder, Gribeauval | 18 calibres of 121 mm, 985 kg, a crew of 15 | Carriage, wheels, rings and dolphins off photos of the An 2 gun at the Invalides; its limber is the 6-pounder's |
| French 12-inch mortar, Gribeauval's bed, Gomer's chamber | Tube 81 cm, calibre 324.8 mm; its drill | Tube outline, cheeks, timbers and bolts off two photos at the Invalides; platform, bar and hook |
| Austrian 12-pounder (Liechtenstein system, 1753) | Barrel 16 shot of 11.4 cm long, about 814 kg, its outline, all off a scaled sheet; planks 27 calibres long; 51 in wheels (Vienna inches) | The carriage's shape (the 6-pounder's, heavier), its iron and the wedge; its limber is the 6-pounder's |
| Russian half-pood unicorn (1805), called a 20-pounder | Bore 152 mm, 155 cm over all, 762 kg | Outline, dolphins and the whole carriage off photos of the 1805 foot unicorn and 12-pounder in St Petersburg; the limber's chest (it held 8 rounds) |
| Russian 12-pounder "of the smaller proportion" (1805, cast 1812) | Bore 121 mm, 172 cm, 479 kg | Outline off a side view of that gun; it stands on the unicorn's carriage, which is our simplification |
| British 10-inch land service mortar, iron | 2 ft 9 in long, 16 cwt (Adye's pocket book) | Tube and bed off a photo of a later one (1856) of the same length class at Greenwich; the big quoin ahead off the 13-inch at Fort George; grey paint |
| British 5 1/2 inch mortar, brass, 1794 (the "Royal", or 24-pounder) | Tube 1 ft 4 1/4 in long (Adye); 82 x 40 x 56 cm on its black wooden block | Outline, straps, rings and chains off the photo of the one at Greenwich; its drill is ours, after the big mortars' |

Sources: [coulborn.com, the Woolwich model](https://www.coulborn.com/),
[RCA Museum, 6-pounder of 1796](https://en.rcamuseum.com/sbml-6-pounder-j-h-king-1796-uk/),
[Canon de 6 système An XI](https://en.wikipedia.org/wiki/Canon_de_6_syst%C3%A8me_An_XI) and Wikimedia Commons photos,
[Smola on the Austrian cavalry gun](https://www.napoleon-series.org/military-info/organization/Austria/Artillery/c_Smola.html),
[Kronoskaf, Liechtenstein cannon](https://www.kronoskaf.com/syw/index.php?title=Austrian_Liechtenstein_Cannon).
[Britain's 9-pounder](https://www.napoleon-series.org/military-info/organization/c_britisharty1808.html),
[Canon de 12 Gribeauval](https://en.wikipedia.org/wiki/Canon_de_12_Gribeauval),
[Mortier de 12 Gribeauval](https://en.wikipedia.org/wiki/Mortier_de_12_Gribeauval),
[the French mortar drill](https://www.napoleon-series.org/military-info/organization/c_mortars.html).
[My Seven Years' War, scaled sheets of the Prussian and Austrian 12-pounders](https://crogges7ywarmies.blogspot.com/2012/09/prussian-7yw-artillery-scale-drawings.html),
[Arakcheyev system](https://en.wikipedia.org/wiki/Arakcheyev_artillery_system), [a half-pood unicorn at Christie's](https://www.christies.com.cn/lot/lot-5797799),
Wikimedia Commons photos from the Artillery Museum in St Petersburg,
[Adye, The Bombardier and Pocket Gunner](https://www.gutenberg.org/cache/epub/73283/pg73283-images.html),
[Greenwich, 24-pounder mortar of 1794](https://www.rmg.co.uk/collections/objects/rmgc-object-36829) and [10-inch mortar](https://www.rmg.co.uk/collections/objects/rmgc-object-36820).
The loading steps follow [this drill](https://www.napoleon-series.org/military-info/Warof1812/2009/Issue12/c_Artillery.html).

After a change to a model run `python tools/arms/check_arms.py <full path of the .fbx>`: no loose parts. A wheel's 112 open
edges are meant: the wood's outer face and the tyre's inner one lie against each other and are left out.

## In the game

- `GunDrill.plan` says where gun, limber, team and men are; `Guns.draw` puts them there; `GunState` feeds it.
- The 6-pounders share one drill, made at the British gun; `GunKit.guns[...].reach` moves the men for a longer barrel or
  trail. The 9-pounder, the 12-pounder and the mortar have their own (`GunKit.guns[...].drill`): a longer staff and one
  more stroke of it, a kick of 2.2 and 3 studs (1.6 for a 6-pounder), run up again in two heaves. The 12-pounder takes
  two of the guards for its ropes (places 8 and 9). The bigger sponge and round are the same meshes, scaled (`tools`).
- The mortars' beds stand loose on their platforms and slide straight back, front down. Adye's pocket gunner of 1804 gives
  a 10-inch iron land service mortar 2 ft 10 in of recoil (3 lb charge), a 13-inch 4 ft 2 1/2 in; Griffiths has them run up
  again after every round, to a plank nailed to the platform beside the bed; Roberts (1860s) says the recoil forces the bed
  downwards. Ours slide about half a foot, so the crew keeps its place.
- The mortar (6 men, no team): bed run forward, tube upright, sponge, powder, ram, two men lower a bomb from a bar, tube
  down to 45 degrees, aim by a plumb line, prime, fire with hands over the ears. The whole takes 20 s; `GunDrill`
  stretches it to the real reload, and it should not be much shorter than 15 s.
- The Austrian 12-pounder has eight men like the French one, the unicorn six; the Russian 12-pounder uses the unicorn's
  drill, its men moved by `reach`. The 10-inch mortar has the 12-inch one's drill fitted to it (`drill_mortar.MORTARS`);
  the little one has four men and its own (`drill_royal.py`, 13 s): one shell by hand, the tube fixed at 45 degrees.
  It is also carried: `lift` and `lower` (6 s each) and `carry`, a march on the spot played by the ground covered. The men bend from the waist: their legs are too short to squat. Pictures
  and films of a mortar's crew without Studio: `tools/guns/crew_render.py`.
- Four horses a gun, not the real six or eight: the drivers ride the near ones. The Austrian bench takes four of the crew.
- In action the team stands behind with its heads to the rear, so the chest is near the gun, and the second mounted
  man runs up the rounds. A real battery kept its limbers further back.
