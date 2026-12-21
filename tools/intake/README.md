# Asset intake (task 0.6, bible 8B.1)

Every free asset goes through these steps before it reaches the game or the perf test place. The candidates and their store data are in [docs/asset-candidates.md](../../docs/asset-candidates.md).

## 0. Look up the store data (no Studio needed)

```
python tools/intake/lookup.py build/assets.json
```

This calls Roblox's public toolbox and economy endpoints only. It never sends a login or cookie. It prints name, creator, votes, scripts, MeshParts and triangles for every id in its list. Update `docs/asset-candidates.md` from the output.

## 1. Put the assets in the inventory (Jeremy, in a browser)

`InsertService:LoadAsset` only loads models that the account logged in to Studio owns. A free model counts once it is in the inventory.

1. Open `https://create.roblox.com/store/asset/<id>` for each id in `ASSETS` at the top of `tools/assetcheck.luau`.
2. Press **Get**. It is free, so no Robux is spent. Skip anything that shows a price: 101755068593529 is US$4.99 and is out.
3. Do this from the same account that publishes the game, so the assets and the game have the same owner.

## 2. Run the check (Studio, Edit mode)

If an asset is not in the inventory, `LoadAsset` fails with "Requester does not have permission". Insert it the Toolbox way instead (drag it in from the Toolbox, or Claude's Studio insert), into `ServerStorage.IntakeInbox`, and run the same checks on it. See [docs/asset-intake-results.md](../../docs/asset-intake-results.md) for the 2026-12-21 run.

1. **File > New**, Baseplate. Use a fresh empty place: never the game place and never `lines_.rbxl`.
2. **Game Settings > Security**: leave HTTP and API access off. The check doesn't need them, and a backdoor can't call out without them.
3. **View > Command Bar**. Paste the whole of `tools/assetcheck.luau` and press Enter.
4. Read the table in the Output window. For each asset it shows:
   - PASS or FAIL
   - the scripts it removed
   - any DANGER lines (`require(<number>)`, `getfenv`, `loadstring`, `HttpService`, purchase prompts, obfuscated strings)
   - parts and MeshParts
   - a triangle estimate
   - sounds, and animations / keyframes
   - missing attachments
5. Copy the Output into a new file `docs/intake/<date>.txt`, or paste it to Claude.

A missing attachment is expected on the first run: most free hats and muskets have none. It turns into a pass in step 3.

## 3. Re-pivot and save (Studio)

For each asset that is kept:

1. Delete everything except the mesh or parts you need: no tools, no sounds, no leftover Models.
2. Add the attachment the SoldierFactory welds by name:
   - **Hat:** `HatAttachment`, at the inside of the crown, matching the R6 head's `HatAttachment`.
   - **Musket or sword:** `RightGripAttachment`, at the grip.
   - **Horse:** `SaddleAttachment` on the back, where the rider sits, and `HitchAttachment` at the front, for limbers.
3. Set the PrimaryPart and pivot to that attachment.
4. Run `tools/assetcheck.luau` again on the cleaned asset, to check it has no scripts and has the right attachment.
5. Save it as `src/replicated-assets/Assets/<Kind>/<catalog id>.rbxm`, for example `src/replicated-assets/Assets/Hats/hat_bicorne_athwart.rbxm`. Rojo maps that folder into `ReplicatedStorage.Assets`. Either right-click > **Save to File**, or put the cleaned models in `ServerStorage.IntakeOut` of a place opened from a local `.rbxl`, save it, and run `lune run tools/intake/extract <that.rbxl>`. The folder comes from the name prefix (`horse_`, `wpn_`, `hat_`, `coat_`).
6. Add its row to `docs/licenses.md`: id, name, creator, link, date, scripts removed, use, licence status.
   - For 3381058398 the creator asks for credit, so its row says so, and the game description credits BlckBrryJam.

## 4. Horse animations (3381058398)

Roblox only plays an animation in a game whose owner owns it.

- If the model has **KeyframeSequences**: assetcheck counts them under "keyframes". Then Jeremy publishes each one from his own account (Animation Editor > Publish to Roblox), and we put the new ids in config.
- If it has only Animation objects that point at someone else's ids: we don't use them. Claude writes the gaits as pose tables instead (bible 8B.5).

## 5. Hand the horse to the perf test (task 0.2)

When a horse passes, it is saved to `src/replicated-assets/Assets/Horses/` and then Claude adds 154 horses to `tools/perftest`. That needs Studio for the final playtest.

## Rules (bible 8B.1)

- Skip anything named after another game: 3381134223 "for TGW" is skipped. Also skip anything whose creator page suggests it was ripped.
- No script from a free model ever ships, even one that looks harmless.
- If assetcheck shows any DANGER line, the whole asset is suspect. Keep only its mesh, and re-check the mesh's parent instances by hand.
