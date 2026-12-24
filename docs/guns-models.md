# Gun models: the real piece behind each one

Jeremy, Dec 24: "model our cannon to be identical to real 6lb horse artillery ... a couple of cannon options"; the
American model 1841 was turned down as "maybe too late", so every gun here served in the Napoleonic Wars.

`tools/guns/build_guns.py` builds the pieces in inches (0.09 studs an inch: a 60 in wheel is 5.4 studs, to a
soldier's hairline). `assemble.py` holds how they fit, `crew.py` the crew's drill, `make_config.py build` writes the
game files (`tools/guns/game`, `Config/GunKit`, `Render/Anim/GunKeys`). Nothing is copied from anyone's mesh or
drawing; photos and drawings were only looked at and measured, and stay out of this repo. The guns differ in looks only.

| Gun | Read from a source | Read off photos, or estimated |
| --- | --- | --- |
| British light 6-pounder, Royal Horse Artillery | Barrel 5 ft, 6 cwt; block trail and the two-box limber as on the Woolwich model of about 1825 | Every carriage and limber measure, off photos of that model |
| French Year XI 6-pounder (1803) | Barrel 180 cm, calibre 95.8 mm | Carriage and limber, off photos of the captured guns at Waterloo and the Invalides |
| Austrian cavalry 6-pounder (Liechtenstein system) | Barrel, wheel and carriage off a scaled drawing of the 1752 6-pounder; trail 2 ft longer, 51 in wheels (Vienna inches), five men on a stuffed bench, spike limber with no chest (Smola, 1827) | The bench's shape, the foot rails and the limber's size |

Sources: [coulborn.com, the Woolwich model](https://www.coulborn.com/),
[RCA Museum, 6-pounder of 1796](https://en.rcamuseum.com/sbml-6-pounder-j-h-king-1796-uk/),
[Canon de 6 système An XI](https://en.wikipedia.org/wiki/Canon_de_6_syst%C3%A8me_An_XI) and Wikimedia Commons photos,
[Smola on the Austrian cavalry gun](https://www.napoleon-series.org/military-info/organization/Austria/Artillery/c_Smola.html),
[Kronoskaf, Liechtenstein cannon](https://www.kronoskaf.com/syw/index.php?title=Austrian_Liechtenstein_Cannon).
The loading steps follow [this drill](https://www.napoleon-series.org/military-info/Warof1812/2009/Issue12/c_Artillery.html).

After a change to a model run `python tools/arms/check_arms.py <full path of the .fbx>`: no loose parts. A wheel's 112 open
edges are meant: the wood's outer face and the tyre's inner one lie against each other and are left out.

## In the game

- `GunDrill.plan` says where gun, limber, team and men are; `Guns.draw` puts them there; `GunState` feeds it.
- The clips are made at the British gun. `GunKit.guns[...].reach` moves the men for a longer barrel or trail.
- Four horses a gun, not the real six: the drivers ride the near ones. The Austrian bench takes four of the crew.
- In action the team stands behind with its heads to the rear, so the chest is near the gun, and the second mounted
  man runs up the rounds. A real battery kept its limbers further back.
