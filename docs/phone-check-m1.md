# Phone check for task 1.4 (Jeremy)

Gate for task 1.4: "1 v 1 regiments look right at 30 fps on a phone". This needs a published place, which I can't do (publishing stays with you).

## 1. Build the place (any time)

```
rokit install
wally install
rojo build default.project.json -o build/m1-phone.rbxl
```

## 2. Publish it as a separate private test experience

1. Open `build/m1-phone.rbxl` in Studio. It opens as an unpublished local file.
2. File > **Publish to Roblox As...** > **Create new experience**. Name it something like "Lines test (private)". Do **not** pick the "lines" experience.
3. In the Creator Dashboard for that new experience: Settings > keep it **Private**. Permissions: only you.
4. Studio may ask about API services: they are not needed for this check.

## 3. Play it on the phone

1. Open the Roblox app on the phone, logged in as you, and find the experience under your Creations (or open its page link from the dashboard).
2. Press Play. A prototype battle starts at server boot: two lines march to 120 studs apart and fire. After a few minutes one side runs out of men (the prototype has no end screen yet).

## 4. What to look at

- **Frame rate:** the Roblox menu (top-left) > Performance stats shows fps, or type `/console` in chat and look for fps there. The target is a steady 30 fps or better.
- **Camera:** two-finger drag pans, pinch zooms (40 to 260 studs), twist rotates. On PC: WASD, wheel, Q/E, Space snaps to the red regiment.
- **Soldiers:** both lines standing in two ranks, the bearers behind the center, men stepping up to close ranks as they fall, the dead lying where they fell, legs swinging while they march when the camera is close.
- **Smoke:** each volley leaves a cloud in front of the line that lasts about 12 s.
- **Anything wrong:** stutter, soldiers popping or sliding, the camera fighting you, errors in `/console`.

Tell me the fps you saw (and the phone model), plus anything that looked wrong.

## Known placeholders (not bugs)

- Coats are plain red and blue, with no uniforms, hats or flags yet (customizer, M5). Muskets are sticks held level.
- No sound yet: sound ids are empty until free sounds are picked in asset intake.
- No HUD, orders or labels yet (tasks 1.5 and later); the lines march on their own.
