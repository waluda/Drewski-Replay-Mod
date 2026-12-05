# Changes in this fork

This fork of [businessdrewski-hash/Drewski-Replay-Mod](https://github.com/businessdrewski-hash/Drewski-Replay-Mod) starts at upstream commit `7b17b2e`. This file lists every change since then, why it was made, and how to merge upstream cleanly.

None of these changes have been run in Arma 3 yet. The recorder installer test (`recorder/tests/Test-Install.ps1`) passes. Re-record and re-convert to see any of them: old recordings do not carry the new data, and converted replays embed their playback scripts.

## Summary

| Change | Commits | Needs a new recording |
| --- | --- | --- |
| Vehicle paint (texture source) is recorded and restored | `48fb6ad` | Yes |
| Hand-set vehicle skin textures are recorded and restored | `8135e7e`, `a6f7033` | Yes |
| Player-built and Zeus-placed objects, with lamp and fire state | `53cd1df` | Yes |
| Script errors in the new code cannot stop recording; event-driven scan | `17d50d5` | Yes |
| Timeline bookmarks for player deaths and destroyed vehicles | "Add timeline bookmarks" | No: re-convert only |
| Kill feed overlay and a converter test for bookmarks | "Add kill feed" | No: re-convert only |
| README fork notice | `4cb86d5` | No |

## 1. Vehicle paint

**Problem:** vehicles with random `TextureSources` (for example the Van_02 high-top) were respawned by class name during playback and rolled a new colour each time.

**Fix:**
- `recorder/payload/bellum/replay-capture.sqf`: the vehicle's applied texture source (from `BIS_fnc_getVehicleCustomization`) is written to slot 25 of the visual row, once per object. This slot was unused for non-infantry.
- `producer/runtime/replay/actors.sqf`: non-infantry actors re-apply it with `BIS_fnc_initVehicle` when it differs from what is applied, and only if the class defines that source.

## 2. Hand-set skin textures

**Problem:** liveries and decals applied with `setObjectTexture` are not part of any texture source.

**Fix:**
- `replay-capture.sqf`: `getObjectTextures` is written to slot 24 of the visual row as a plain array of strings (one per hidden selection). An array longer than 1200 characters is skipped. The first version used a `|`-joined string and was replaced because an array needs no separator or placeholder.
- `actors.sqf`: after the texture source is applied, only the entries that differ from the vehicle's current textures are set with `setObjectTexture`. Empty entries are skipped.
- The converter parser, the state page writer and the in-game `parseSimpleArray` all handle nested string arrays with literal backslashes and doubled quotes. The producer's SQF data reader was checked with Node on a sample row.

## 3. Player-built and Zeus-placed objects

**Behaviour:** `Static` and `Thing` objects (fortifications, crates, mines, lamps, fireplaces) created after recording starts are recorded when they appear and removed when deleted.

**How it works:** it reuses the vehicle entity pipeline, so there is no new data format.
- `replay-capture.sqf`: `BAR_fnc_placedObjects` finds the objects. It skips logic and effect objects, dropped weapons and local-only objects (`netId` "0:0"). On the server the first scan builds a baseline of netIds already present, so mission-start objects are not duplicated with the scenery snapshot. On clients only Zeus clients scan, since only they can own what they place. The scan is triggered by an `EntityCreated` handler, with a 15 s safety-net scan for objects created on other machines.
- `recorder/payload/bellum/server.sqf`: the server's entity list includes the placed objects, and its filter accepts objects flagged `BAR_isPlaced`. Removal produces the normal `gone` row.
- Visual slot 26 carries `inflamed` for non-infantry (it was unused). Lamp state uses the existing `isLightOn` slot.
- `actors.sqf`: lamps are restored with `switchLight` and fireplaces with `inflame`.
- `producer/runtime/replay/hud.sqf`: objects that are not `AllVehicles` get no name label, so props do not clutter the screen.
- Switch: `BAR_recordPlacedObjects = false` in the mission turns the feature off. It is on by default.

**Not covered:** scripted `#lightpoint` and particle effects, and chemlights or flares lying on the ground, are not enumerable objects. Flares and illumination shots, vehicle lights and wreck fire and smoke already worked before this fork.

## 4. Error containment

The new capture and playback code runs inside `isNil { ... }`, so an error loses only that field and not the loop around it.
- `BAR_fnc_visualExtras` (texture source, skin textures, fire) and the playback paint and lamp blocks are contained this way.
- `BAR_fnc_placedSafe` wraps placed-object discovery. After five faults it sets `BAR_recordPlacedObjects = false` and logs `Drewski Replay Mod: placed-object capture disabled after repeated script errors` once.

## 5. Timeline bookmarks

**Behaviour:** the replay timeline shows a coloured tick for each player death (red) and each destroyed vehicle (amber). Press `[` and `]` to jump to the previous or next event, or pick one from the new **Events** list in the Tab controls. A jump seeks to 5 seconds before the event and shows its text. Hover a tick for the text.

**How it works:**
- `producer/rpt/MissionExporter.cs`: every `killed` row is remembered with its victim and killer ids. At the end of the export, `BuildBookmarks` writes `replay/bookmarks.sqf` with `[time ms, id, name, class, kind, killer name, side]` rows. AI infantry deaths are left out, and the list is capped at 3000. This only needs a re-conversion of the existing RPT, not a new recording.
- `producer/export.cjs`: the new file is added to the files copied into the PBO.
- `producer/runtime/replay/bookmarks.sqf` (new): loads and filters the list (placed props that raised a `killed` row are dropped using `isKindOf "AllVehicles"`), draws up to 60 ticks above the timeline bar for the visible window, builds the Events list, and implements the jumps. Replays converted before this change have no file, so the feature stays empty and idle.
- Hooks: `bootstrap.sqf` loads the module before `hud.sqf`; `hud.sqf` builds the ticks and updates them when the window changes; `camera.sqf` handles the `[` and `]` keys (DIK 26 and 27); `navigation.sqf` and the HUD hint mention the keys. All calls run through `isNil`, so an error cannot interrupt playback.

**Kill feed:** while playing, the last five events from the previous 8 seconds are listed at the top right (red for players, amber for vehicles), for example "Alice killed by Bob". It follows seeks, is hidden with the HUD (`H`), and uses control 360. Names are escaped for structured text.

**Test:** `producer/tests/bookmarks.cjs` (with `Stage-Export.ps1`) builds a small synthetic recording and runs only the decoder and exporter, so it needs Windows PowerShell and Node but no Arma 3. It checks that `bookmarks.sqf` lists the player death and the vehicle kills, and skips AI infantry. It runs in CI and is listed in `validation/README.md`.

**Limits:** killers are only known when the recorder logged one (`BAR_id` of the killer). Who killed whom is not checked for friendly fire. Only the first 300 events appear in the list; ticks and the `[` and `]` keys cover all of them.

## 6. Installer digests

`recorder/upgrade-hashes.json` lists the digests of earlier payload files so the installer treats them as upgradable instead of "customized". Each change to `replay-capture.sqf` or `server.sqf` added the previous version's digest. Do the same for any further payload edit.

## Files changed

| File | Changes |
| --- | --- |
| `recorder/payload/bellum/replay-capture.sqf` | Visual extras, placed-object discovery, safe wrapper, `EntityCreated` trigger, capture-loop hook |
| `recorder/payload/bellum/server.sqf` | Placed objects in the entity list and filter |
| `producer/runtime/replay/actors.sqf` | Paint, skin, lamp and fire restore |
| `producer/runtime/replay/hud.sqf` | No labels for props; bookmark ticks and hint |
| `recorder/upgrade-hashes.json` | Previous digests of the two payload files |
| `producer/rpt/MissionExporter.cs` | Collects kills and writes `replay/bookmarks.sqf` |
| `producer/export.cjs` | Includes `bookmarks.sqf` in the PBO |
| `producer/runtime/replay/bookmarks.sqf` | New: loads bookmarks, draws ticks, event list, kill feed and jump keys |
| `producer/tests/bookmarks.cjs`, `producer/tests/Stage-Export.ps1` | New: converter test for the bookmark file |
| `.github/workflows/check.yml`, `validation/README.md` | Run and document the bookmark test |
| `producer/runtime/replay/bootstrap.sqf` | Loads the bookmarks module |
| `producer/runtime/replay/camera.sqf` | `[` and `]` keys |
| `producer/runtime/replay/navigation.sqf` | Key guide text |
| `README.md` | Fork notice and change list |

## Merging upstream

- Add the upstream remote once: `git remote add upstream https://github.com/businessdrewski-hash/Drewski-Replay-Mod.git`.
- `recorder/payload/**` has mixed CRLF and LF line endings on purpose (`-text` in `.gitattributes`), and the installer compares file digests. Edit those files byte-exactly. Do not normalise line endings.
- Conflicts are most likely in the two payload files and `actors.sqf`. After resolving, add the previous digest of any changed payload file to `upgrade-hashes.json` and rerun `recorder\tests\Test-Install.ps1`.
- Visual row slots 24, 25 and 26 are used by this fork for non-infantry. If upstream starts using them for vehicles, move the fork's data to new slots.
- The fork uses timeline control IDs 118 and 300-360, and keys `[` and `]`. Check upstream for clashes when merging `hud.sqf` and `camera.sqf`.

## How to check these changes in game

1. Record a short round with a high-top van, a custom-painted vehicle, a placed lamp or fireplace and a few Zeus-placed objects.
2. Convert it and watch it. The van keeps its colour, skins and placed objects appear and disappear at the right times, and lamps and fires are in the recorded state.
3. Look in the server RPT for the line about placed-object capture being disabled. If it appears, something failed repeatedly.
4. For bookmarks, convert a recording with a few player deaths. The replay RPT should log `Drewski Replay Mod: N timeline bookmarks`, red ticks should sit above the timeline, and `[` and `]` should jump between them.
