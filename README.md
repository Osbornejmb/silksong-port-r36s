# Hollow Knight: Silksong on R36S

An unofficial, experimental port for **R36S running 64-bit ArkOS**. You need your own copy of **Silksong for Linux from GOG, version `1.0.29315`**. Newer game versions are unverified.

**Latest prerelease:** [v0.1.0-alpha.3](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.3)

## Upgrade from alpha.2

1. Back up your saves in `ports/silksong/data/`.
2. Download [silksong.zip](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.3/silksong.zip) and extract it over the existing installation in the card’s `ports/` folder. Allow file replacement and keep the existing `silksong` folder.
3. Open **Hollow Knight - Silksong** from **Ports**. The patch runs once and keeps your converted textures and saves. If it stops, check `ports/silksong/log.txt`.

## Fresh install

Allow about **24 GB of free space** for conversion. A full clean install of alpha.3 on the R36S is still unverified.

1. Download [silksong.zip](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.3/silksong.zip) and extract it into the card’s `ports/` folder.
2. Copy your GOG Linux installer (`.sh`) or extracted game folder into `ports/silksong/gamedata/`. Keep your original copy elsewhere because setup may remove the staged files.
3. Open **Hollow Knight - Silksong** from **Ports**. Keep the handheld powered on while it patches the game offline. The game starts when setup finishes.

If setup stops, check `ports/silksong/patchlog.txt` and relaunch after resolving the error. Saves are in `ports/silksong/data/`.

Thanks to Wild1walker for [PortMaster Unity](https://github.com/wild1walker/portmaster-unity). [Port license](LICENSE) · [Upstream license](LICENSE.portmaster-unity)
