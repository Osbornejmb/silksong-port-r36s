# Hollow Knight: Silksong on R36S

An unofficial, experimental port for **R36S running 64-bit ArkOS**. You need your own copy of **Silksong for Linux from GOG, version `1.0.29315`**, and about **24 GB of free space** on the card. Newer game versions are unverified. A clean first launch on the R36S still needs testing.

## Install

1. Download [silksong.zip](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.1/silksong.zip) and extract it into the card’s `ports/` folder.
2. Copy your GOG Linux installer (`.sh`) or extracted game folder into `ports/silksong/gamedata/`. Keep your original copy elsewhere because setup may remove the staged files.
3. Open **Hollow Knight - Silksong** from **Ports**. Keep the handheld powered on while it patches the game offline. The game starts when setup finishes.

If setup stops, check `ports/silksong/patchlog.txt` and relaunch after resolving the error. Saves are in `ports/silksong/data/`.

Thanks to Wild1walker for [PortMaster Unity](https://github.com/wild1walker/portmaster-unity). [Port license](LICENSE) · [Upstream license](LICENSE.portmaster-unity)
