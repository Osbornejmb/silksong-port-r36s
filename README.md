# Hollow Knight: Silksong on R36S

An unofficial Silksong port for the R36S. Use your own GOG Linux copy (build `1.0.29315`) or Steam Linux game files (build `22479045`).

[Download alpha.7](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.7/silksong.zip) Â· [Release notes](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.7)

## Handhelds tested

- **R36S** (64-bit ArkOS)
- **Miyoo Flip** (spruceOS 4.6.0)
- **RG353V** (64-bit dArkOS)

## Fresh install

Extract the release ZIP into the cardâ€™s `ports/` folder. Copy the GOG Linux installer, extracted GOG game files, or Steam Linux game files to `ports/silksong/gamedata/` and open **Hollow Knight - Silksong** from the handheldâ€™s Ports menu. Keep your original installer elsewhere and allow about 24 GB for a fresh conversion.

The first launch converts the game on the handheld. It took about 80 minutes on a Miyoo Flip, so plug in the charger. If it gets interrupted, open the game again and it continues where it stopped.

Setup may use up the extracted game files in `gamedata/`. Original archives and unrelated files beside the game are kept. After setup, you can remove the installer yourself to free space.

**Select + Start** quits the game.

## Upgrade or recover

### Before you start

Copy `ports/silksong/data/` from your card to a safe place. This folder holds your saves.

The port also copies your saves to `ports/silksong/save-backup/` the first time you open it after an update, and keeps the copy before that in `save-backup-old/`. To go back to a copy, put its `default` folder into `ports/silksong/data/external/`.

If youâ€™re on **alpha.2**, [download alpha.3](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.3/silksong.zip) and unzip it into the cardâ€™s `ports/` folder. Choose **Replace** if asked and keep the existing `silksong` folder. Open the game from the Ports menu. Once it reaches the title screen, quit and follow the alpha.7 steps below as an alpha.3 user.

### Install alpha.7

1. [Download alpha.7](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.7/silksong.zip) and unzip it into your cardâ€™s `ports/` folder. Choose **Replace** if asked. Leave your existing `silksong` folder on the card so the update can reuse the game files already there.
2. **From alpha.3:** Put your original GOG Linux installer (the `.sh` file) or extracted GOG game files into `ports/silksong/gamedata/`. The update uses these files to rebuild the map. **From alpha.4, alpha.5 or alpha.6:** If the first setup already finished preparing your game files, go straight to step 3.
3. Open **Hollow Knight - Silksong** from the Ports menu. Let the update finish, then check that your existing save loads.

If alpha.4 or alpha.5 stopped at **Preparing the Silksong quick-map update**, follow the same steps. Alpha.6 can retry that step using the game files already on your card. If it gets stuck again, include the last few lines of `ports/silksong/log.txt` in your report.

## Common problems

| What happens | What to do |
|---|---|
| Setup asks for the game files | Check that the installer or the game folder is inside `ports/silksong/gamedata/`. |
| Setup says the copy was built with another Unity version | The port only works with the two builds listed at the top. |
| Setup says there is not enough space | Free up space on the card and open the game again. |
| Setup files are missing | Extract the release ZIP into `ports/` again. Your saves and converted files stay. |

If that does not help, open an issue with your handheld, its system version and these two files from `ports/silksong/`:

- `patchlog.txt` for a problem during setup
- `log.txt` for a problem in the game

## Settings

Edit `ports/silksong/port.env` with a text editor. Extracting a new release puts the original file back.

- `ASMPATCH_HK_TEXT=1.25` is the text size. A higher number makes text bigger.
- `ASMPATCH_HK_BLUR=half` is the background blur. `off` removes it.

## Build

Use a locally patched PortMaster Unity checkout and the [local donor build instructions](DONOR.md). The map helper compiles against the matching Unity managed references supplied by the builder.

```bash
export SILKSONG_UNITY_MANAGED="$UNITY_MANAGED"
export SILKSONG_LETTERBOX_HOST="$LOCAL_ARM64_HOST"
bash port/silksong/package-first-launch.sh "$PATCHED_PMU" "$LOCAL_DONORS" "$BUILD_OUTPUT"
```

## Credits

Thanks to Wild1walker for [PortMaster Unity](https://github.com/wild1walker/portmaster-unity), the runtime and conversion tools used by this port.

[Port license](LICENSE) Â· [PortMaster Unity license](LICENSE.portmaster-unity)
