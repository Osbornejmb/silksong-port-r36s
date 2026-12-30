# Virtual handheld

Test the port without touching a real handheld. A small virtual machine gets the installed game, PortMaster and a FAT32 card. The scripts then install a release over the game, break things on purpose and check what the launcher does. At the end the real game starts, and you get pictures of it.

It does not replace a real handheld. The CPU draws the graphics, so it says nothing about:

- frame rate or stutter
- how much memory the game needs on a handheld
- the real graphics driver, screen, sound or buttons

It also does not run the real first setup. It plays back the log of one.

## What you need

- A 64-bit ARM computer with Linux and KVM. This was built on a Raspberry Pi 5 with 8 GB of memory and Debian 13. A PC does not work.
- About 10 GB of free space.
- Two folders copied from the card of a handheld:
  - `ports/silksong`, set up with alpha.4 or newer and started at least once. It can hold your saves. They are copied and the folder is only read.
  - the `PortMaster` folder. Where it is depends on the firmware. Open PortMaster once first, so that it contains a `device_info_*.env` file.
- A release ZIP of the port.

None of the game's files, saves or PortMaster's files belong in this repository.

Install the tools and let your user use KVM. Log out and in after that.

```bash
sudo apt install qemu-system-arm qemu-utils qemu-efi-aarch64 mtools dosfstools curl unzip openssh-client
sudo usermod -aG kvm "$USER"
```

## Build it once

```bash
test/virtual-handheld/make-vm.sh ~/card/ports/silksong ~/card/PortMaster
```

It downloads Debian, makes a card that is nearly full, installs what the game needs and copies everything in. This took 8 minutes on the Raspberry Pi 5. The result is in `~/silksong-lab`. Set `SILKSONG_LAB` to use another folder.

To start over, run `vm.sh stop` and delete that folder.

## Test a release

```bash
test/virtual-handheld/test.sh silksong.zip                     # everything
test/virtual-handheld/test.sh --short silksong.zip             # updates, faster code, memory, frame pacing
test/virtual-handheld/test.sh --scripts silksong.zip           # the ZIP with this checkout's shell scripts
```

`--scripts` tests a change in the launcher or in `port/silksong/*.sh` without building a ZIP. A change in C or C# needs a new ZIP.

Everything takes about 20 minutes, `--short` about 5. Every check prints PASS or FAIL. The report, the log and the pictures go to `~/silksong-lab/results/`. Look at the pictures of the real game yourself:

| File | What it should show |
|---|---|
| `1-title.ppm` | The title screen |
| `2-game.ppm` | The first save, or the start of a new game if there is none |
| `3-moved.ppm` | The same place after walking to the right |

## What it checks

- An update over an installed game: the saves are copied, the game starts and nothing is left behind.
- The game code is patched by the real tool, also from `Silksong.apk`.
- The faster code, the memory settings and frame pacing, and their off switches. Also with the R36S profile.
- Missing update files, a damaged `Silksong.apk`, a power cut in the middle of an update and a full card.
- The low battery warning.
- The screens of the first setup.
- The real game: title, first save, walking and a normal exit.

## Look around by hand

```bash
cd ~/silksong-lab
./vm.sh start
./vm.sh run                                 # a shell inside
./vm.sh run 'tail /mnt/SDCARD/Roms/ports/silksong/log.txt'
./vm.sh stop
```

The game has no window. While it runs, two files in its folder control it:

- `touch shot.req` saves a picture as `shot-*.ppm`.
- Write `0:a~0.2` to another file and rename it to `input.req` to press A for 0.2 seconds. `right`, `back` and the other buttons work the same way.

Both need `UA_VIRTUAL_PAD=1` and the other settings at the top of `in-vm.sh`.

## How it works

| File | What it does |
|---|---|
| `make-vm.sh` | Builds the virtual handheld |
| `vm.sh` | Starts it, stops it and runs commands in it |
| `test.sh` | Copies a release in, runs the checks and brings the results back |
| `in-vm.sh` | The checks. Add yours here |
| `portmsg` | Takes the place of PortMaster's message screen. It writes down every message and lets the real one draw it to a file |
| `replay-patchscript` | Takes the place of the real setup and plays back its log |

- **Virtual machine, not a container.** The kernel of a Raspberry Pi 5 uses memory pages of 16 KB. Handhelds use 4 KB, and so does Debian's kernel in the virtual machine. It also lets the tests change swap and fill up a card safely.
- **2 GB of memory, but 1 GB for most tests.** `in-vm.sh` holds 1 GB back until the real game starts. With only 1 GB the real game was closed, because drawing with the CPU needs much more memory than a graphics chip.
- **A stand-in for the game.** Most checks only care about whether and how the launcher starts the game, so a small script takes the place of `ua_host`. The last test uses the real one.
- **Every test starts from the same copy**, in `/root/master` inside the virtual machine.
- **Paths are those of spruceOS** (`/mnt/SDCARD/Roms/ports`). The launcher finds PortMaster through `XDG_DATA_HOME`.

## Common problems

| What happens | What to do |
|---|---|
| It does not start | Read `console.log`. `Permission denied` for `/dev/kvm` means your user is not in the `kvm` group yet. |
| The card is damaged after a crash | Always use `vm.sh stop`. After a forced stop, build it again. |
| A check for a full card fails | Something else filled or emptied the card. Build it again. |
