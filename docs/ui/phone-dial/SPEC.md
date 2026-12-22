# Phone HUD: the corner dial (Dec 22)

Replaces every floating phone button, the regiment card, the formation strip and the hint line. PC is unchanged. Pictures: 1-ready, 2-loading, 3-position, 4-formation. `gen.js` holds the exact geometry at 844 x 390.

- **Dial**: a lacquer disc (#15171A, 28% see-through, 1.6 px brass rim) hanging off the bottom right corner of the screen. Center 96 px in from the right screen edge and 64 px up from the bottom, radius 152. On short screens (under 380 px high) scale it to 0.9; on tablets cap it at 1.25.
- **Heart** (radius 52): Fire, red enamel. The brass ring round it is the reload; while loading the heart goes dark and shows the seconds left. Dimmed when nothing is in range.
- **Ring**, five equal segments from 203 to 68 degrees, no boxes, only thin divider lines: Position, Follow (becomes Halt while following or marching), formation (shows the current one), Hold fire (filled pipeclay while on), Charge (dimmed when nothing is in reach).
- **Position** turns the dial into Cancel, Closer, Wider, with a green Place in the heart. Drag on the ground lays out the line, and it can be dragged again before Place. Place or Cancel brings the orders back.
- **Formation** turns the ring into Line, Column, Square for one choice; it closes on a choice, a tap elsewhere or after 4 s.
- **Men**: a tab on the dial's left foot, "32 of 40 men".
- **Top**: one strip hanging from the top edge, 304 x 34: red men, clock, blue men.
- **Locked in a charge**: the whole ring dims and the heart says "Engaged"; after 3 s one segment lights, "Fall back".
- Roblox's jump button is hidden on touch, its corner is the dial's. Its thumbstick stays.
- Touch targets: whole segments, 44 px or more on each side. A press fills the segment with pipeclay for 0.1 s.
- Hints show the first time only, as one line above the men tab, never over the middle of the screen.
