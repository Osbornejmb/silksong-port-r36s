# Hollow Knight: Silksong on R36S

An unofficial Silksong port for the R36S running 64-bit ArkOS. It requires your own GOG Linux copy of Silksong, build `1.0.29315`.

[Download alpha.5](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.5/silksong.zip) · [Release notes](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.5)

## Fresh install

Extract the release ZIP into the card’s `ports/` folder. Copy the GOG Linux installer or extracted game to `ports/silksong/gamedata/` and open **Hollow Knight - Silksong** from the handheld’s Ports menu. Keep your original installer elsewhere and allow about 24 GB for a fresh conversion.

## Upgrade or recover

Back up `ports/silksong/data/`, extract the alpha.5 ZIP over the existing port, and open the game. If alpha.4 finished conversion but stalled at the quick-map update, alpha.5 retries using the converted files.

From alpha.3, put the original GOG files back in `gamedata/` before launching so the map atlas can be rebuilt. From alpha.2, upgrade to alpha.3 first.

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
