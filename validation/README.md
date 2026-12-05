# Validation

Run commands from the source root. Use a disposable mission and destination folder for installation and conversion checks.

| Check | Command or fixture | Pass condition |
| --- | --- | --- |
| Desktop build | `.\Build.ps1` | Produces the Windows executable |
| Recorder installation | `.\recorder\tests\Test-Install.ps1` | Preflight, repeat installation, local edits, backup handling and remote execution checks pass |
| Recording and conversion | `node producer/tests/smoke.cjs` on a PC with Arma 3 and Node | Selects the requested round, preserves samples and gestures, verifies the PBO, and handles invalid or duplicate destinations |
| Timeline bookmarks | `node producer/tests/bookmarks.cjs` (Windows PowerShell and Node, no Arma 3) | Converts a synthetic recording and checks that `bookmarks.sqf` lists the player death and vehicle kills and skips AI infantry |
| Packaged application | `powershell.exe -STA -File validation/Desktop-Smoke.ps1 -ToolkitDirectory "<extracted app folder>" -Recording "<test RPT>"` | App buttons install, export and convert a mission, then install the replay and verify the server mod and key |
| Retail capture | `recorder/tests/RecorderSmoke.VR`; then `node recorder/tests/check-capture.cjs "<RPT>" "<decoded.aar.gz>"` | Compare expected actor state, equipment, vehicle state and writer output against the decoded log |
| Retail playback | `viewer/tests/prepare-observed-replay.cjs` and `viewer/tests/observe.sqf` | Stage a converted VR fixture in a new test mission. Inspect its RPT for completed playback checks and failures |
| In-game menus | `validation/replay-ui-probe.sqf` | Append to the client init of an isolated VR replay fixture with the actor and seat timings specified in the probe. Look for `DR_UI_DONE`, pass records and zero failure records |

Run the retail recording checks once with vanilla Arma and again with the supported server preset. Include a connected client when exercising ownership or network delivery. A local conversion test measures the producer; it cannot measure server frame time or multiplayer transfer.

Before distributing, inspect both ZIP inventories. Keep recordings, generated missions, local profiles, previous test results, repository metadata and private signing keys outside the download. Retain the component licenses and the viewer's public signature key.
