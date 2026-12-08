# Hollow Knight: Silksong on R36S

An unofficial Silksong port for the R36S running 64-bit ArkOS. The documented installation uses your own GOG Linux copy of Silksong, build `1.0.29315`.

[Download alpha.6](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.6/silksong.zip) · [Release notes](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.6)

## Fresh install

Extract the release ZIP into the card’s `ports/` folder. Copy the GOG Linux installer or extracted game to `ports/silksong/gamedata/` and open **Hollow Knight - Silksong** from the handheld’s Ports menu. Keep your original installer elsewhere and allow about 24 GB for a fresh conversion.

A contributor also confirmed that their Steam Linux game files passed setup and reached gameplay on a Miyoo Flip running spruceOS 4.6.0. The tested Steam build was `22479045` (app `1030300`, Linux depot `1030303`, manifest `7921642076658611197`). This report covers that exact build and device. [Test report](https://github.com/Osbornejmb/silksong-port-r36s/issues/3#issuecomment-7521989725)

## Upgrade or recover

1. Back up your saves in `ports/silksong/data/`.
2. Extract the alpha.6 ZIP over the existing installation in the card’s `ports/` folder. Allow file replacement and keep your converted files.
3. If you are upgrading from alpha.3, put your original GOG Linux installer (`.sh`) or extracted game files back in `ports/silksong/gamedata/` so the updater can rebuild the full-size map. If you are on alpha.2, upgrade to alpha.3 first, then follow these steps.
4. Open **Hollow Knight - Silksong** from the Ports menu.

If alpha.4 or alpha.5 finished conversion but stopped at “Preparing the Silksong quick-map update,” alpha.6 can read the game assemblies from the existing converted APK and retry the update. If it still stops, include the relevant section of `ports/silksong/log.txt` when reporting the issue.

Full fresh conversion and boot with alpha.6 are still unverified on physical R36S and RG353V handhelds.

## Build

Use a locally patched PortMaster Unity checkout and the [local donor build instructions](DONOR.md). The map helper compiles against the matching Unity managed references supplied by the builder.

```bash
export SILKSONG_UNITY_MANAGED="$UNITY_MANAGED"
export SILKSONG_LETTERBOX_HOST="$LOCAL_ARM64_HOST"
bash port/silksong/package-first-launch.sh "$PATCHED_PMU" "$LOCAL_DONORS" "$BUILD_OUTPUT"
```

## Credits

Thanks to Wild1walker for [PortMaster Unity](https://github.com/wild1walker/portmaster-unity), the runtime and conversion tools used by this port.

[Port license](LICENSE) · [PortMaster Unity license](LICENSE.portmaster-unity)
