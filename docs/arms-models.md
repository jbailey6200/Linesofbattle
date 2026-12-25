# Arms models: the real piece behind each one

`tools/arms/build_arms.py` builds every item. Each outline was read in inches off a side-on photo of one real piece
and the finished model was laid back over that photo. The photos belong to their owners and stay out of this repo.
All pieces share one scale: 55.25 in is 5.6 studs. In a man's hands they are drawn larger (`ArmsKit.SIZE`,
`ArmsKit.gunSize`), short guns a little more than long ones.

`tools/arms/check_arms.py` looks for loose parts, open edges and inside-out faces in the finished files: run it after
every change to a model. On Dec 24 it found parts that did not touch the rest on most guns; all 36 files pass now.
Of the first 13, nine changed and were uploaded again the same day: the six guns, side_sabre, side_heavy_sword, eq_cartridge_box.

| Item | Real piece | Length | Photo | Triangles |
| --- | --- | --- | --- | --- |
| wpn_musket_line | India Pattern "Brown Bess" | 55.25 in | Smithsonian AF*35635D | 1,080 |
| wpn_musket_light | French An IX dragoon musket (model read from its fittings) | 55.8 in | Curtius Museum, Liège, Wikimedia Commons | 1,190 |
| wpn_musket_short | British 1796 heavy dragoon carbine | 41 in | Collectors Firearms AL6966 | 1,066 |
| wpn_musket_long | French 1777 corrected An IX "Charleville" | 59.6 in | International Military Antiques | 1,250 |
| wpn_rifle | Baker rifle, pattern 1800 | 45.75 in | International Military Antiques | 1,214 |
| wpn_rifle_long | Kentucky rifle by John Spitzer, about 1810 | 63.9 in | Walters Art Museum 51.1434 | 1,200 |
| side_bayonet | Brown Bess socket bayonet | 17 in blade | Smithsonian AF*67974M | 186 |
| side_sword_bayonet | Baker sword bayonet | 21 in blade shown | with the Baker rifle | 320 |
| side_sabre | British light cavalry sabre, 1796 | 33 in blade | Wikimedia Commons | 470 |
| side_heavy_sword | British heavy cavalry sword, 1796 | 35 in blade | "Svenska palascher" plate, Wikimedia Commons | 768 |
| eq_cartridge_box | British 60 round pouch, 1804 | | looked at, not traced | 584 |
| eq_boots | Hessian boots | | from descriptions, not traced | 608 |
| eq_drill_book | A calf-bound drill manual of the time | | from descriptions, not traced | 284 |

## The second set (uploaded privately Dec 24)

Several real models of each type, `tools/arms/catalog.py`. Smithsonian numbers are National Museum of American
History, all CC0. The pennons on the lances are drawn, not traced. Two rows were added at the end of the finish
pictures (maple, ivory): the first 13 models look the same with either version.

| Item | Real piece | Length | Photo | Triangles |
| --- | --- | --- | --- | --- |
| wpn_line_potsdam | Prussian "Potsdam" musket, model 1809 | 57 in | International Military Antiques | 1,238 |
| wpn_line_springfield | U.S. musket, model 1795 Springfield | 58 in | Smithsonian AF*43456 | 1,284 |
| wpn_short_paget | British Paget light cavalry carbine | 31 in | International Military Antiques | 1,098 |
| wpn_short_pioneer | Pioneer musket made for the Austrian army | 44.3 in (read from its 29 in barrel) | International Military Antiques | 1,134 |
| wpn_short_blunderbuss | Italian blunderbuss, barrel marked Cominazo | 37.25 in | Smithsonian AF*43447 | 1,190 |
| wpn_long_jezail | North African long gun, miquelet lock | 77.5 in | Smithsonian nmah_414375 | 1,432 |
| wpn_light_fowler | Flintlock fowler, about 1815 | 53 in | Smithsonian AF*16086 | 1,076 |
| wpn_rifle_harpers | U.S. rifle, model 1803 Harpers Ferry | 50 in | Smithsonian AF*43474 | 1,150 |
| wpn_rifle_jaeger | Hessian Jaeger rifle | 37.25 in | Smithsonian AF*43473 | 1,206 |
| wpn_rifle_long_double | American swivel-barrel double rifle | 54.25 in | Smithsonian nmah_688963 | 1,168 |
| pist_french | French cavalry pistol, year XIII | 13.8 in | Proantic | 964 |
| pist_sea | British sea service pistol | 15.5 in | Smithsonian AF*43531 | 980 |
| pist_american | U.S. pistol, model 1816 | 15.75 in | Smithsonian AF*43533 | 1,034 |
| pist_duelling | Saw-handled duelling pistol by Richard Hollis | 15.25 in | Smithsonian AF*43546A | 1,068 |
| pist_spanish | Spanish miquelet pistol, about 1800 | 15.75 in | Smithsonian AF*43513 | 984 |
| pist_brass | Brass-barrelled pistol with a spring bayonet | 11.75 in | Smithsonian AF*43544A | 818 |
| side_plug_bayonet | Plug bayonet, ivory grip | 18 in | Smithsonian AF*43411 | 540 |
| side_pioneer_bayonet | The pioneer musket's sword bayonet | 28 in | with that musket | 248 |
| side_sabre_french | French light cavalry sabre, year XI | 34.6 in blade | Proantic | 646 |
| side_cuirassier | French cuirassier sword, year XIII | 45 in (the usual length; the seller gives none) | Proantic | 556 |
| side_sabre_officer | American infantry officer's sabre, 1805 to 1815 | 36.6 in | Smithsonian AF*33676 | 626 |
| side_briquet | French infantry sabre (briquet), year IX to XI | 28.7 in, blade 23.2 in | Blüchermuseum Kaub, museum-digital 7188 | 1,012 |
| eq_briquet_scabbard | its scabbard, leather with brass ends | 24.2 in | the same photo | 272 |
| lance_french | French ball lance, model 1807 | 2.51 m | Bertrand Malvaux | 444 |
| lance_british | British lance, 1821 | 2.75 m | National Army Museum | 628 |

## Clips for the arms (Dec 24)

Made in `tools/anim` (`export.py`, `export_fight.py`, `export_ride.py`), played by `Render/Anim/KeyClips.luau`:

- `KneelKeys`: light infantry in loose order wait, aim and fire from one knee (`SkirmishClips` says who and when).
- `RideKeys`: sabre. The level cuts now land edge first, and the left cuts clear the horse's head and his own chest.
- `LanceKeys`: every sabre clip's twin with a lance, same length and moment of contact. A rider whose blade is a
  `lance_` item plays them (`SoldierFactory.riderClip`). Both lances are in Config/Arms.
- `PistolKeys`: draw, ready, aim, fire, reload, stow on foot; all but reload mounted. `SoldierFactory.sidearm(rig, id)`
  puts the pistol in his hand; `PistolClips` says when a rider draws, fires and puts it back.
- `HandKeys` (`tools/anim/hand.py`): the infantry sabre on foot. It hangs at his left hip and nothing goes on the
  muzzle; for a charge or hand to hand he slings his musket, draws, and plays each musket clip's twin (`HandClips`).

## Swords drawn bolder, held straight (Dec 25)

Jeremy: "too needly, and holding it wrong. should be straight wit the wrist". All six swords and the scabbard keep their
traced length and curve, but the blade is twice as wide and 3.6 times as thick about its own middle, and the hilt
1.6 times as large out from the guard (`WIDE`, `THICK`, `HILT` in `build_arms.py`). Then: "something about them still is
unnatural": the sword grew out of the flat end of the hand. Now the grip lies in the fist, the blade leaves past the thumb
in line with the hand, the guard is round the knuckles, and the wrist bends toward the line of the forearm. Shoulder,
elbow and wrist are solved together for every key of every sword clip, mounted and on foot (`tools/anim/along.py`);
lances, pistols and bayonets are as they were.
