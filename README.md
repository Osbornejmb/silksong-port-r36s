# Silksong on R36S

Experimental, unofficial PortMaster port for **Hollow Knight: Silksong, GOG Linux build 1.0.29315**, on a 64-bit R36S running ArkOS. The prototype ran on the R36S from a preconverted installation. The fresh-install flow still needs a handheld test.

## Install on ArkOS

**Game version:** Use GOG Linux build `1.0.29315`, the only build tested on the R36S. GOG also lists the newer Linux build `1.0.30000` (Patch 5). Its compatibility with this port is unverified. [GOG installer listing](https://www.gogdb.org/product/1558393671#downloads) · [Team Cherry’s Patch 5 announcement](https://www.teamcherry.com.au/blog/silksong-patch-5)

[Download the experimental installer pre-release](https://github.com/Osbornejmb/silksong-port-r36s/releases/tag/v0.1.0-alpha.1). Archive integrity and donor extraction are verified. A clean first-launch test on the R36S is still pending. GitHub’s **Code → Download ZIP** contains the source checkout.

1. Download [silksong.zip](https://github.com/Osbornejmb/silksong-port-r36s/releases/download/v0.1.0-alpha.1/silksong.zip) and extract it into the card's `ports` folder. Keep `Hollow Knight - Silksong.sh` beside the `silksong` directory.
2. Put a copy of your GOG Linux installer (`.sh`) or extracted Linux game in `ports/silksong/gamedata/`. Keep the original outside that folder. Setup can consume the staged copy.
3. Allow around **24 GB** of free space for conversion. The ZIP already contains the two Unity donor APKs.
4. Open **Hollow Knight - Silksong** from Ports. The Silksong offline setup screen shows the active stage while the patcher converts the game, then launches it when setup completes. If setup stops, check `ports/silksong/patchlog.txt`. Relaunch to resume after fixing the reported issue.

```text
ports/
  Hollow Knight - Silksong.sh
  silksong/
    gamedata/   ← your GOG Linux installer or extracted game
    donor/      ← included in the port ZIP
```

Saves are stored in `ports/silksong/data/`. Keep a backup of that folder before reinstalling.

## Build the ZIP

On Linux or WSL with Docker, run the following from this checkout:

```bash
git clone https://github.com/wild1walker/portmaster-unity.git
git -C portmaster-unity checkout 0562d07184674ef83a27f80892ff1ce8f6aba992
git -C portmaster-unity submodule update --init --recursive
git -C portmaster-unity apply "$PWD/portmaster-unity.patch"
bash package-first-launch.sh ./portmaster-unity /path/to/donors ./out
```

The packaging script validates the archive before placing it in `out/silksong.zip`. Package builders supply the two [Unity donor APKs](DONOR.md). Players supply their own game files.

## License and acknowledgments

The original Silksong port code, including the offline setup screen and packaging scripts, is available under the [MIT License](LICENSE). The port builds on PortMaster Unity. Its MIT license requires us to retain the upstream copyright and permission notice when we redistribute substantial portions of its code. [PortMaster Unity license](LICENSE.portmaster-unity)

Thank you to Wild1walker for creating PortMaster Unity and sharing the tools that made this R36S port possible. [PortMaster Unity](https://github.com/wild1walker/portmaster-unity)
