# Hollow Knight: Silksong on R36S

An unofficial Silksong port for the R36S running 64-bit ArkOS. It requires your own GOG Linux copy of Silksong, build `1.0.29315`.

[Latest verified release, v0.1.0-alpha.3](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.3)

## Install alpha.3

Extract the release ZIP into the card’s `ports/` folder. Copy the GOG Linux installer or extracted game to `ports/silksong/gamedata/` and open **Hollow Knight - Silksong** from the handheld’s Ports menu. Keep your original installer elsewhere and allow about 24 GB for a fresh conversion.

To upgrade an existing alpha.2 install, back up `ports/silksong/data/`, extract the alpha.3 ZIP over the existing port, and open the game. The upgrade reuses your converted files and saves.

## Port source

The [game launcher](port/Hollow%20Knight%20-%20Silksong.sh) is the script that starts Silksong on the R36S. The package script includes it alongside the setup, upgrade, and game patch code in [port/silksong](port/silksong).

- `port.toml` defines the runtime settings, game version, and conversion steps.
- `setup-ui.sh`, `upgrade.sh`, and `zram.sh` handle setup, upgrades, and temporary swap.
- `SilksongNativeUi.cs`, `SilksongShops.cs`, `QuickMapPatch.cs`, and `SilksongQuickMap.cs` contain the Silksong-specific patches.

## Alpha.4 candidate

The candidate keeps the sharp text and inventory changes and the matched world and UI rendering from alpha.3. Quick maps size to the current region. The Abyss uses a full overview so that its distant upper section remains accessible, with smaller main rooms.

The upgrade from alpha.3, a second launch, and quick-map readability were verified on an R36S. A full fresh install of alpha.4 on the handheld remains unverified.

For the alpha.4 upgrade, back up `ports/silksong/data/` and put the same GOG Linux installer or extracted game in `ports/silksong/gamedata/`. The upgrade reads the original map art and rebuilds that atlas and the game patches locally. It reuses the rest of the existing installation.

## Build

Use a locally patched PortMaster Unity checkout and the [local donor build instructions](DONOR.md). The map helper compiles against the matching Unity managed references supplied by the builder.

```bash
export SILKSONG_UNITY_MANAGED="$UNITY_MANAGED"
export SILKSONG_LETTERBOX_HOST="$LOCAL_ARM64_HOST"
bash port/silksong/package-first-launch.sh "$PATCHED_PMU" "$LOCAL_DONORS" "$BUILD_OUTPUT"
```

[Port license](LICENSE) · [PortMaster Unity license](LICENSE.portmaster-unity)
