#!/bin/bash
# make-vm.sh <installed silksong folder> <PortMaster folder>
# Builds the virtual handheld in ~/silksong-lab (or $SILKSONG_LAB). Both folders are only read. See README.md.
set -e
here=$(cd "$(dirname "$0")" && pwd)
lab=${SILKSONG_LAB:-$HOME/silksong-lab}
aavmf=${AAVMF:-/usr/share/AAVMF}      # the virtual machine's UEFI, from the package qemu-efi-aarch64
image=https://cloud.debian.org/images/cloud/trixie/latest
name=debian-13-genericcloud-arm64.qcow2
export PATH=$PATH:/usr/sbin:/sbin
stop() { echo "$1" >&2; exit 1; }

[ $# = 2 ] || stop "Usage: make-vm.sh <installed silksong folder> <PortMaster folder>"
game=$(cd "$1" && pwd); portmaster=$(cd "$2" && pwd)
[ "$(uname -m)" = aarch64 ] || stop "This needs a 64-bit ARM computer, such as a Raspberry Pi 5."
[ -e /dev/kvm ] || stop "This needs KVM (/dev/kvm)."
for tool in qemu-system-aarch64 qemu-img mkfs.vfat mcopy curl ssh-keygen; do
  command -v $tool > /dev/null || stop "$tool is missing. See README.md for the packages."
done
[ -f "$aavmf/AAVMF_CODE.no-secboot.fd" ] || stop "No UEFI files in $aavmf. Install qemu-efi-aarch64."
for f in .setup_done .silksong-alpha4 ua_host port.env silksong.ini zram.sh Silksong.apk managed-alpha4/Assembly-CSharp.dll; do
  [ -s "$game/$f" ] || [ -f "$game/$f" ] || stop "$game/$f is missing. Use a copy that has been set up and started once."
done
[ -f "$portmaster/portmsg.aarch64" ] || stop "$portmaster has no portmsg.aarch64. Is this the PortMaster folder?"
# PortMaster writes down what it found out about a handheld. The virtual one says it is that handheld.
device=$(ls "$portmaster"/device_info_*.env 2>/dev/null | head -1)
[ -n "$device" ] || stop "No device_info_*.env in $portmaster. Open PortMaster once on the handheld and copy the folder again."
[ ! -e "$lab/disk.qcow2" ] || stop "$lab already has a virtual handheld. Stop it and delete that folder first."

mkdir -p "$lab"; cd "$lab"
cp "$here/vm.sh" "$here/portmsg" .

echo "== Debian"
if [ ! -f base.qcow2 ]; then
  curl -fL --progress-bar -o base.part "$image/$name"
  sum=$(curl -fsSL "$image/SHA512SUMS" | awk -v n="$name" '$2 == n { print $1 }')
  [ -n "$sum" ] && echo "$sum  base.part" | sha512sum -c --quiet || stop "The download is damaged. Run this again."
  mv base.part base.qcow2
fi
qemu-img create -q -f qcow2 -b base.qcow2 -F qcow2 disk.qcow2 8G
cp "$aavmf/AAVMF_VARS.fd" vars.fd
cp "$aavmf/AAVMF_CODE.no-secboot.fd" code.fd

echo "== card"
# What a card would hold, without the leftovers. 600 MB stay free: enough for every test, and quick to fill up.
skip=(--exclude=./gamedata --exclude=./managed-alpha3 --exclude=./managed-speed --exclude=./setup --exclude=./donor
  --exclude='./save-backup*' --exclude='./.native-ui.*' --exclude='._*' --exclude=.DS_Store)
size=$(tar -C "$game" "${skip[@]}" -cf - . | wc -c)
truncate -s $((size / 1048576 + 600))M card.img
mkfs.vfat -F 32 -n CARD card.img > /dev/null

# cloud-init reads this small disk at the first start and lets our key in
[ -f key ] || ssh-keygen -q -t ed25519 -N '' -f key
cat > user-data <<E
#cloud-config
disable_root: false
users:
  - name: root
    ssh_authorized_keys: ["$(cat key.pub)"]
E
printf 'instance-id: handheld1\nlocal-hostname: handheld\n' > meta-data
rm -f seed.img; truncate -s 2M seed.img; mkfs.vfat -n CIDATA seed.img > /dev/null; mcopy -i seed.img user-data meta-data ::

echo "== first start"
./vm.sh start
./vm.sh run 'cloud-init status --wait > /dev/null; bash -s' <<'E'
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# Mesa draws with the CPU here
apt-get install -y -qq --no-install-recommends libegl1 libegl-mesa0 libgles2 libgbm1 libgl1-mesa-dri libsdl2-2.0-0 procps psmisc > /dev/null
mkdir -p /mnt/sdcard /root/master; ln -sfn /mnt/sdcard /mnt/SDCARD
echo "/dev/disk/by-label/CARD /mnt/sdcard vfat defaults,umask=000 0 0" >> /etc/fstab
mount /mnt/sdcard
fallocate -l 476M /swapfile; chmod 600 /swapfile; mkswap -q /swapfile
mkdir -p /mnt/sdcard/Roms/ports/silksong/gamedata /mnt/sdcard/Persistent/portmaster/PortMaster
E

echo "== PortMaster"
tar -C "$portmaster" --exclude='./libs*' --exclude=./config --exclude=./resources --exclude=./pylibs --exclude=./themes \
  --exclude=./runtimes --exclude=./exlibs --exclude='*x86_64*' --exclude='*armhf*' --exclude='._*' -cf - . |
  ./vm.sh run 'tar -C /mnt/sdcard/Persistent/portmaster/PortMaster --no-same-owner -xf -'
./vm.sh run 'cat > /mnt/sdcard/Persistent/portmaster/PortMaster/device_info.txt' < "$device"
./vm.sh run 'cd /mnt/sdcard/Persistent/portmaster/PortMaster && mv portmsg.aarch64 portmsg.real && cat > portmsg.aarch64' < portmsg

echo "== the game, $((size / 1048576)) MB"
tar -C "$game" "${skip[@]}" -cf - . | ./vm.sh run 'tar -C /mnt/sdcard/Roms/ports/silksong --no-same-owner -xf -'
# /root/master is how the installed game looked at the start. Every test begins from it.
./vm.sh run 'cd /mnt/sdcard/Roms/ports/silksong && cp -R ua_host port.env zram.sh silksong.ini Silksong.apk managed-alpha4 data /root/master/ && sync'
# The log of the real first setup, which a test plays back
if grep -q 'setup finished' "$game/patchlog.txt" 2>/dev/null; then
  awk '/^=== .* setup ===/ { text = "" } { text = text $0 "\n" } /setup finished/ { last = text } END { printf "%s", last }' "$game/patchlog.txt" |
    ./vm.sh run 'cat > /root/replay.txt'
else
  echo "No finished setup in patchlog.txt, so the test of the first setup is left out."
fi
./vm.sh stop
echo "Ready: $lab"
