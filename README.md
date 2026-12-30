# Hollow Knight: Silksong on R36S

An unofficial Silksong port for the R36S. Alpha.9 supports Linux Silksong 1.0 and 1.1 (Sea of Sorrow) from Steam or GOG. Use your own copy of the game.

[Download alpha.9](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.9/silksong.zip) · [Release notes](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.9)

## What changed in alpha.9

- **Silksong 1.1 support.** One ZIP detects 1.0 or 1.1 and selects the matching Unity player. The converter keeps the base and Sea of Sorrow map textures sharp. The Windows donor builder accepts a local PortMaster Unity checkout.
- **Animated patcher.** The animated screen still shows setup, save backup, map update, and speed-patch progress. If setup stops, it switches to PortMaster's message screen so the full error is visible.
- **Conversion and startup.** Fixed video shader packing on Windows and corrected the setup free-space estimate. Threaded presentation is restored for the centered R36S picture, with one synchronous retry if the display thread fails to start.
- **R36S memory and frame pacing.** The contact-memory fix can run with frame pacing disabled. The port detects Unity 1.1's built-in contact cleanup, checks physical memory at room changes, and limits JIT warm-up to startup. A shader cache, a faster buffer upload path, and less SD logging reduce avoidable work. Low remains the default.
- **Quick map and backgrounds.** The quick map fits active room art within the screen margins. Clambite Cove was recentered and Sharpshoal Reef enlarged. Backgrounds redraw while the camera moves to avoid visible jumps.

In a 170-second Dark Lace run on an R36S, Silksong 1.1 averaged **29.0 FPS on Low**, with three frames of at least 250 ms.

## Handhelds reported tested

- **R36S** (64-bit ArkOS)
- **Miyoo Flip** (spruceOS 4.6.0)
- **RG353V** (64-bit dArkOS)

The RG353V report covers an earlier build. On a Miyoo Flip, clean alpha.9 installs of Silksong 1.0 and 1.1 both worked: setup, a new game, saving and starting again. Only the first area was played. The FPS result above is from the R36S.

## Fresh install

Extract the release ZIP into the card’s `ports/` folder. Copy the GOG Linux installer, extracted GOG game files, or Steam Linux game files to `ports/silksong/gamedata/` and open **Hollow Knight - Silksong** from the handheld’s Ports menu. Keep your original installer elsewhere and allow about 24 GB for a fresh conversion.

The first launch converts the game on the handheld. With alpha.9 this took 89 minutes for 1.0 and 109 minutes for 1.1 on a Miyoo Flip. R36S setup time is unverified. Plug in the charger. The setup screen shows stages, elapsed time and available conversion counts. If interrupted, launch again to resume where possible. See `ports/silksong/patchlog.txt` for details.

Setup may use up extracted game files in `gamedata/`. Original archives and installers are kept, along with unrelated files beside the game. Remove the installer yourself after setup if you need the space. There is no `keep_installers` option.

**Select + Start** quits the game.

### Get the Linux files from Steam

Open the Steam console (`steam://open/console`) and run one of these. Steam prints the folder it downloads to. Copy everything in it to `ports/silksong/gamedata/`.

| Game version | Command |
|---|---|
| 1.1 (Sea of Sorrow) | `download_depot 1030300 1030303` |
| 1.0 | `download_depot 1030300 1030303 7921642076658611197` |

### Move from 1.0 to 1.1

This is a new setup that keeps your saves. A save that was used in 1.1 does not work in 1.0 any more, so keep a copy.

1. Copy `ports/silksong/data/` to a safe place outside the card.
2. In `ports/silksong/`, delete everything except `data/`.
3. Extract the alpha.9 ZIP into `ports/`, then follow the fresh-install instructions with your 1.1 files.

## Upgrade or recover

### Before you start

Copy `ports/silksong/data/` from your card to a safe place. This folder holds your saves.

The port copies existing saves to `ports/silksong/save-backup/` before applying an update and keeps the previous copy in `save-backup-old/`. Updating existing saves requires the system `flock` command. Fresh installs and empty save folders do not require it. If a backup rotation was interrupted, the next launch needs `flock` to recover it.

To restore a copy, close the game, back up your current `data/` folder, then copy the backup's `default` folder into `ports/silksong/data/external/`.

If you’re on **alpha.2**, [download alpha.3](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.3/silksong.zip) and unzip it into the card’s `ports/` folder. Choose **Replace** if asked and keep the existing `silksong` folder. Open the game from the Ports menu. Once it reaches the title screen, quit and follow the alpha.9 steps below as an alpha.3 user.

### Install alpha.9

1. Back up `ports/silksong/data/` before updating.
2. Download [alpha.9](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.9/silksong.zip) and extract it into `ports/`. Choose Replace if asked and keep the existing `silksong` folder.
3. From alpha.3, keep the original GOG installer or extracted game files in `ports/silksong/gamedata/` for the map update. From alpha.4 through alpha.8, reuse your existing converted files when keeping the same game version.
4. Launch **Hollow Knight - Silksong**, let preparation finish and check that your save loads.

The setup animation covers preparation, save backups, map updates and speed patching. If SDL cannot start, PortMaster's message screen is used instead.

## Common problems

| What happens | What to do |
|---|---|
| Setup asks for the game files | Check that the installer or the game folder is inside `ports/silksong/gamedata/`. |
| Setup says the copy was built with another Unity version | Use a supported Linux copy of Silksong 1.0 or 1.1. Check that the port ZIP is alpha.9. |
| Setup says there is not enough space | Free up space on the card and open the game again. |
| Existing-save update says `flock` is required | Use a firmware with `flock` available before updating. Keep your separate `data/` backup. |
| Setup files are missing | Extract the release ZIP into `ports/` again. Your saves and converted files stay. |

If that does not help, open an issue with your handheld, its system version and these two files from `ports/silksong/`:

- `patchlog.txt` for a problem during setup
- `log.txt` for a problem in the game

## Settings

Edit `ports/silksong/port.env` with a text editor. Extracting a new release puts the original file back.

- `UA_PACE=2` shows every picture for two refreshes of the screen, which is an even 30 pictures a second. It also fixes a memory leak. `1` keeps only the leak fix. `0` turns both off. On the R36S, change `SILKSONG_R36S_PACE` instead. It is `1` there, because pacing makes that handheld slower.
- In alpha.9 on R36S, the default JIT warmer stops when a save or new game starts loading, or after 25 seconds. Mono still compiles game code on first use. An explicit `UA_JIT_WARM` setting overrides the port's default policy.
- `UA_AUDIO_RATE=24000` mixes the sound at half the rate, which leaves more power for the picture. Very high sounds are a little duller. Remove the line for full quality.
- `ASMPATCH_HK_TEXT=1.25` is the text size. A higher number makes text bigger.
- `SILKSONG_SPEED=1` uses a copy of the game's code with less loading and fewer freezes. `0` uses the normal one. If disabled during an update, extract the port ZIP again and set it to `1` before launching to prepare the faster copy.
- `SILKSONG_GRAPHICS=1` adds **Graphics Level** to the game's Video menu: Original, Light, Low (the default) and Potato. `0` removes it and keeps the picture as it was before. It needs `SILKSONG_SPEED=1`.
- `ASMPATCH_HK_BLUR=half` is the background blur. `off` removes it.
- `SILKSONG_MEMORY=1` changes a few memory settings of the handheld while the game runs and puts them back after. `0` leaves them alone.

### R36S graphics levels

Low is the default. Original, Light and Low keep the background camera running every frame.

| Level | R36S settings |
|---|---|
| Original | Full size, all effects |
| Light | 512x320, less glow and fewer particles. Heavy rooms drop to 352x220 |
| Low | 352x220, less glow and fewer particles |
| Potato | 256x160, no far background |

Frame rates vary with the room and graphics level.

## Build

From the repository root, set `PATCHED_PMU` to a new local checkout directory, then apply the patch to the pinned revision.

```bash
git clone --recurse-submodules https://github.com/wild1walker/portmaster-unity.git "$PATCHED_PMU"
git -C "$PATCHED_PMU" checkout 1ca7998707acd4c19d72e6593578d90bf51d7c9c
git -C "$PATCHED_PMU" submodule update --init --recursive
git -C "$PATCHED_PMU" apply "$PWD/port/silksong/portmaster-unity.patch"
```

Use a locally patched PortMaster Unity checkout and the [local donor build instructions](DONOR.md). The build needs Bash, Python 3, .NET, unzip, the four donor APKs, matching Unity managed references and the ARM64 letterbox host. The map helper compiles against those references. The speed helper compiles against the game's own code, taken from `ports/silksong/managed-alpha4/` of an installed copy. None of the game's code goes into the ZIP. The packaging script checks its generated setup transformations and verifies the ZIP.

```bash
export SILKSONG_UNITY_MANAGED="$UNITY_MANAGED"
export SILKSONG_GAME_MANAGED="$MANAGED_ALPHA4_OF_AN_INSTALLED_COPY"
bash "$PATCHED_PMU/runtime/build.sh"
export SILKSONG_LETTERBOX_HOST="$PATCHED_PMU/runtime/host/out/arm64/ua_host"
bash port/silksong/package-first-launch.sh "$PATCHED_PMU" "$LOCAL_DONORS" "$BUILD_OUTPUT"
```

`pace.so` needs a C compiler for ARM64 Linux with glibc 2.30 or older. Set it with `AARCH64_CC`, for example `AARCH64_CC="zig cc -target aarch64-linux-gnu.2.28"`.

## Test without a handheld

[A virtual handheld](test/virtual-handheld/README.md) installs a release over a real copy of the game, breaks things on purpose and starts the game. It runs on a 64-bit ARM computer such as a Raspberry Pi 5.

## Credits

Thanks to Wild1walker for [PortMaster Unity](https://github.com/wild1walker/portmaster-unity), the runtime and conversion tools used by this port.

Thanks to [MagicHorse-ui](https://github.com/MagicHorse-ui/silksong-sp-test), whose test build ran Silksong 1.1 first.

[Port license](LICENSE) · [PortMaster Unity license](LICENSE.portmaster-unity)
