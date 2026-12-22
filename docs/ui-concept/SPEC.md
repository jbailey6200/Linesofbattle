# Battle HUD: "belt plate" concept (Dec 21)

Pictures: hud-pc.png and hud-phone.png. The scene behind the HUD is a rough drawing. Only the HUD is the design.

Idea: orders are the brass oval plates soldiers wore on their white crossbelts, sitting on a strip of whitened leather. Our own look, not another game's round icon set.

| Token | Value |
|---|---|
| Pipeclay (belt, light text) | #ECE5D3 |
| Brass / dark brass | #CFA24A / #6B4C1A |
| Black lacquer (panels) | #15171A at 88% |
| Side colors | red #97302B, blue #2B4476, or the player's own color |
| Titles and numbers | Bodoni (Enum.Font.Bodoni) |
| Labels | Garamond (Enum.Font.Garamond), semibold, 14 pt minimum on a real phone |

## PC (measured on a 1600 x 900 screen, scale from there)
- Order belt, bottom center: Follow Z, Halt X, Fire F, Hold fire H, Charge C. Key above each plate, name below.
- Formation strip, bottom right: Line, Column, Square. The current one is filled pipeclay.
- Regiment card, bottom left: name, men left, the two ranks drawn man by man (a man who falls leaves a gap), morale, reload.
- Top center: tickets for each side, clock between them.
- Pointing at an enemy shows its name, men left and whether it is in range. It disappears when you point away.

## Phone
- No belt. Plates sit in an arc around the jump button, 56 px or larger, with names and no keys.
- Card top left, formations top right. Keep Roblox's move stick and top bar clear.

## Behavior
- Press: the plate dips 3 px and the red enamel fills for the active order. Under 0.1 s.
- Fire is red only while a volley is loaded; otherwise dark, with the reload bar showing why.
- An order that can't be given is dimmed and says why in a few words on press ("Too far to charge").
- On the grass: glowing ordered line with an arrow for facing, field-of-fire edges, dashed at far range. Fade them out about 2 s after the order.
- Nothing else on screen. No tutorial text or lists over the view.

btn_*.png: 512 x 512 transparent plates. If they can't be uploaded yet, build the plate from UI shapes with a UIGradient and keep the name label.
