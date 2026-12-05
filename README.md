# Drewski Replay Mod

> **This is a fork.** It is a personal fork of [businessdrewski-hash/Drewski-Replay-Mod](https://github.com/businessdrewski-hash/Drewski-Replay-Mod), the original project by its author. Changes here are experimental and are not part of the upstream releases. The Steam Workshop mod and the Windows toolkit download linked below belong to the upstream project, not to this fork.
>
> Changes in this fork:
> - Vehicle paint is now recorded and restored, so vehicles with random texture sources (for example the Van_02 high-top) keep their colour during replay. Requires recording with the updated recorder.
> - Hand-set vehicle skin textures (liveries and decals applied with `setObjectTexture`) are recorded and restored too.
> - Player-built and Zeus-placed objects (fortifications, crates, mines, lamps, fireplaces) are recorded when they appear and removed again, with lamp and fire state. Props get no name labels. Set `BAR_recordPlacedObjects = false` in the mission to turn this off.
> - Timeline bookmarks mark player deaths and destroyed vehicles; press `[` and `]` to jump between them, and a kill feed shows events as they happen (converting an existing recording again is enough). Errors in the added code cannot stop recording. The full list of changes, commits and merge notes is in [docs/Fork-changes.md](docs/Fork-changes.md).

Install the recorder into an Arma 3 mission, convert the host's recording and watch each round as a playable scenario.

**[Subscribe to Drewski Replay Mod on Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3850818884)** and enable it in your clan's usual operation preset. Members can use that same preset to watch the replay after the match.

**[Download the Windows toolkit](https://github.com/businessdrewski-hash/Drewski-Replay-Mod/releases/latest/download/Drewski-Replay-Tools-Windows-x64.zip)** and extract the entire ZIP before opening **Drewski Replay Tools.exe**.

- **Hosting a match?** Follow the [server admin guide](docs/Server-admin-guide.md) from installing the recorder through sending the finished replay to your clan.
- **Received a replay?** Follow [Watch a replay on your own PC](docs/Server-admin-guide.md#watch-a-replay-on-your-own-pc). You need the replay PBO, the shared Drewski Replay Mod loaded in Arma 3 Launcher, and the original terrain and content mods.
- **Looking for controls or conversion options?** See the [toolkit guide](docs/Using%20the%20toolkit.md).

## Working on the source

Start with the function map to find the owner of a menu, capture field, conversion step or playback behavior. Use the validation guide to run the matching check.

| Directory | Responsibility |
| --- | --- |
| `app/` | Desktop UI and job selection |
| `recorder/` | Mission installation and live capture |
| `producer/` | Log decoding, animation preparation, mission export and in-game replay scripts |
| `viewer/` | Shared Arma addon, build inputs and engine fixtures |
| `scripts/` | Packaging, runtime setup and installation helpers |
| `validation/` | Test guide, desktop workflow test and replay UI probe |
| `docs/` | User guide, function map, build steps and third-party notices |

[Function map and build steps](docs/Maintenance.md) · [Validation guide](validation/README.md) · [Third-party notices](docs/Third-party%20notices.md)
