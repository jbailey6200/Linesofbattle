# Phone dial: layout per screen (Dec 22)

All in real pixels inside Roblox's safe area (`ScreenInsets.CoreUISafeInsets`), so the notch is
already outside the area the dial is placed in. Computed by `src/client/UI/Dial.luau`; checked by
`tests/Dial.spec.luau` (dial clear of the thumbstick, Roblox's top-left buttons and the top strip;
every segment's icon and label on screen; segments 44 px or more where the thumb lands).

| Screen | Scale | Dial centre, outer / heart radius | Segment width at mid depth (5 segments) | Clear of the thumbstick by | Dial top below the top strip by | Men tab |
|---|---|---|---|---|---|---|
| 667 x 375 | 0.92 | (579, 316) r 140 / 48 | 44 px | 250 px | 142 px | x 341-452 |
| 844 x 390 | 1.00 | (748, 326) r 152 / 52 | 48 px | 407 px | 140 px | x 490-610 |
| 932 x 430 | 1.00 | (836, 366) r 152 / 52 | 48 px | 494 px | 180 px | x 578-698 |
| 1024 x 768 | 1.25 | (904, 688) r 190 / 65 | 60 px | 485 px | 464 px | x 582-732 |

- Thumbstick modelled as Roblox's: a ring of 60 px (80 on tablets) 40 px in from the left and 30 up,
  plus 30 px of thumb travel. Roblox's buttons: the top-left 180 x 48. Top strip: 304 x 34, centred.
- Short screens (under 380 px high) draw the dial at 0.92, not the design's 0.9: at 0.9 the five
  segments are 43 px wide at mid depth, under the 44 px minimum. Tablets are capped at 1.25.
- Segments narrow toward the heart (28 px at the inner edge at 844 x 390); the whole wedge is the
  touch target, hit by the touch's angle and distance from the centre.
- Text: segment labels 14 px (13 at the smallest scale is lifted to 14), the men count 21, the
  heart's word 17 (25 for the seconds while loading), hints 15.
