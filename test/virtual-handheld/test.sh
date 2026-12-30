#!/bin/bash
# test.sh [--short] [--scripts] <release ZIP>: test a release in the virtual handheld.
#   --short     only the update, faster code, memory and frame pacing (no real game)
#   --scripts   use this checkout's launcher and shell scripts instead of the ones in the ZIP
set -e
here=$(cd "$(dirname "$0")" && pwd); port=$here/../../port
lab=${SILKSONG_LAB:-$HOME/silksong-lab}
short=; scripts=
while [ $# -gt 1 ]; do
  case $1 in --short) short=1 ;; --scripts) scripts=1 ;; *) echo "Unknown option: $1"; exit 1 ;; esac; shift
done
[ -f "$1" ] || { echo "Usage: test.sh [--short] [--scripts] <release ZIP>"; exit 1; }

stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
unzip -q "$1" -d "$stage"
mv "$stage/Hollow Knight - Silksong.sh" "$stage/launcher"
rm -rf "$stage/silksong/donor"       # only the real first setup needs these
if [ -n "$scripts" ]; then
  cp "$port/Hollow Knight - Silksong.sh" "$stage/launcher"
  # each script goes where the ZIP has it
  for f in "$port"/silksong/*.sh; do
    name=$(basename "$f")
    for old in "$stage/silksong/$name" "$stage/silksong/setup/$name"; do [ ! -f "$old" ] || cp "$f" "$old"; done
  done
fi
cp "$here/in-vm.sh" "$here/replay-patchscript" "$stage/"

export SILKSONG_LAB=$lab
"$here/vm.sh" start
tar -C "$stage" -cf - . | "$here/vm.sh" run 'cd /root && rm -rf stage new out && mkdir stage out && tar -C stage --no-same-owner -xf - &&
  mv stage/silksong new && mv stage/in-vm.sh stage/replay-patchscript . &&
  mv stage/launcher "/mnt/SDCARD/Roms/ports/Hollow Knight - Silksong.sh"'
out=$lab/results/$(date +%Y%m%d-%H%M%S); mkdir -p "$out"
"$here/vm.sh" run "SHORT=$short bash /root/in-vm.sh" < /dev/null | tee "$out/report.txt" || true
"$here/vm.sh" run 'cp /mnt/SDCARD/Roms/ports/silksong/log.txt /root/out/ 2>/dev/null; tar -C /root/out -cf - .' < /dev/null | tar -C "$out" -xf -
"$here/vm.sh" stop
echo "Report and pictures: $out"
grep -q '^ALL PASSED' "$out/report.txt"
