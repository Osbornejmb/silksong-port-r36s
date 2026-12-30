#!/bin/bash
# Runs inside the virtual handheld (test.sh puts it there). Prints PASS or FAIL for every check, exits 1 if any failed.
# SHORT=1: stop before the slow parts.
P=/mnt/SDCARD/Roms/ports; G=$P/silksong; L="$P/Hollow Knight - Silksong.sh"; M=/root/master; N=/root/new; OUT=/root/out
export XDG_DATA_HOME=/mnt/SDCARD/Persistent/portmaster SCREENS=$OUT/screens.log SHOTS=$OUT
export UA_EGL_PBUFFER=1 ANDROID_WINDOW_SIZE=640x480 EGL_PLATFORM=surfaceless SDL_AUDIODRIVER=dummy SDL_VIDEODRIVER=dummy UA_VIRTUAL_PAD=1
fails=0
ok() { echo "  PASS  $1"; }
bad() { echo "  FAIL  $1"; fails=$((fails + 1)); }
check() { local name=$1; shift; if "$@" > /dev/null 2>&1; then ok "$name"; else bad "$name"; fi; }
saw() { check "screen says: $1" grep -qF -- "$1" "$SCREENS" "$SCREENS.new"; }
# The animated screen shows the text of a small file: write down every change of it.
watch_screen() { local old='' now; while :; do now=$(cat /tmp/silksong-loading.*/status 2>/dev/null | paste -sd'|'); [ -z "$now" ] || [ "$now" = "$old" ] || { echo "$now"; old=$now; }; sleep 0.1; done; }
not() { ! "$@"; }
title() { echo; echo "== $1"; }
finish() { echo; [ $fails = 0 ] && echo "ALL PASSED" || echo "$fails FAILED"; [ $fails = 0 ]; exit; }

# Put the installed game back as it was at the start, with a small stand-in for the game itself.
reset() {
  pkill -9 -x ua_host; rm -rf $G/setup $G/save-backup* $G/.native-ui.* /tmp/silksong-update-error $G/data $G/managed-alpha4 $G/zram.log
  cp -R $M/data $M/managed-alpha4 $G/; cp $M/Silksong.apk $M/port.env $G/; touch $G/.silksong-alpha4 $G/.setup_done; stand_in
}
stand_in() { printf '#!/bin/bash\necho "GAME STARTED"\nenv | grep -E "^(UA_|LD_PRE|SILK)" > /tmp/game-env; cat /proc/sys/vm/swappiness /proc/swaps > /tmp/game-system\n' > $G/ua_host; }
release() { cp -R $N/. $G/; stand_in; }    # what extracting a new ZIP does
launch() { : > $SCREENS; watch_screen > $SCREENS.new & local w=$!; timeout -k 5 ${1:-120} bash "$L" > /dev/null 2>&1; kill $w; wait $w 2>/dev/null; }
started() { grep -q 'GAME STARTED' $G/log.txt; }
same_saves() { diff -r $M/data/external/default "$1/default"; }

# The VM has 2 GB. Hold 1 GB back so everything up to the real game runs with as much memory as a 1 GB handheld.
# The real game gets it all: here the CPU draws the graphics, which needs far more memory than a real GPU.
pkill -9 -x ua_host; swapon /swapfile 2>/dev/null; sync; echo 3 > /proc/sys/vm/drop_caches; echo 512 > /proc/sys/vm/nr_hugepages
title "about 1 GB of memory"
check "$(awk '/MemTotal/{t=$2} /HugePages_Total/{h=$2} END{print int(t/1024-h*2)}' /proc/meminfo) MB usable" grep -q 'HugePages_Total: *512' /proc/meminfo

title "new release over an installed game"
reset; release; mkdir $G/.native-ui.99999.abcd; launch
check "game starts" started
check "saves are copied and identical" same_saves $G/save-backup
check "leftover update folder is gone" not test -e $G/.native-ui.99999.abcd
check "setup folder is removed" not test -e $G/setup

if [ -f $N/setup/SilksongSpeed.dll ]; then
title "faster copy of the game code"
reset; rm -rf $G/managed-speed; release; launch 300
check "game starts" started; saw "2 APPLYING PATCHES"
check "the copy is there" test -s $G/managed-speed/SilksongSpeed.dll
check "the normal code did not change" diff -r $M/managed-alpha4/Assembly-CSharp.dll $G/managed-alpha4/Assembly-CSharp.dll
check "the game uses the copy" grep -q 'UA_MONO64_MANAGED=.*managed-speed' /tmp/game-env
grep '^wrote\|^FAIL\|^ok .*silksong-speed' $G/log.txt | cut -c1-110
echo 'export SILKSONG_SPEED=0' >> $G/port.env; launch
check "SILKSONG_SPEED=0 uses the normal code" grep -q 'UA_MONO64_MANAGED=.*managed-alpha4' /tmp/game-env
release; echo 'export SILKSONG_SPEED=1' >> $G/port.env
printf '#!/bin/sh\necho called >> "$(dirname "$0")/asmpatch-calls"\nexit 1\n' > $G/setup/asmpatch
rm -f $G/setup/asmpatch-calls; launch
check "the failing patcher ran" test "$(wc -l < $G/setup/asmpatch-calls)" = 1
check "a failed patch still starts the game" started
check "the patch inputs are kept for retry" test -s $G/setup/SilksongSpeed.dll
check "with the normal code" grep -q 'UA_MONO64_MANAGED=.*managed-alpha4' /tmp/game-env
launch
check "the failing patcher is retried at the next launch" test "$(wc -l < $G/setup/asmpatch-calls)" = 2
check "the retry still starts the game" started
fi

if [ -f $N/memory.sh ]; then
title "memory settings"
reset; release; swapoff -a; before=$(cat /proc/sys/vm/swappiness /proc/sys/vm/page-cluster); launch 300
check "own compressed swap: swappiness 200 in the game" grep -qx 200 /tmp/game-system
check "only one compressed swap" test "$(grep -c zram /tmp/game-system)" = 1
check "values are back" test "$before" = "$(cat /proc/sys/vm/swappiness /proc/sys/vm/page-cluster)"
n=$(cat /sys/class/zram-control/hot_add); echo 256M > /sys/block/zram$n/disksize; mkswap /dev/zram$n > /dev/null; swapon /dev/zram$n; launch
check "system with compressed swap: a second one is added" test "$(grep -c zram /tmp/game-system)" = 2
check "and is gone after" test "$(grep -c zram /proc/swaps)" = 1
swapoff -a; echo $n > /sys/class/zram-control/hot_remove; swapon /swapfile; launch
check "swap file on the card: swappiness stays" not grep -qx 200 /tmp/game-system
echo 'export SILKSONG_MEMORY=0' >> $G/port.env; launch
check "SILKSONG_MEMORY=0: Unity's memory blocks stay" not grep -q UA_BOOT_CONFIG /tmp/game-env
fi

if [ -f $N/pace.so ]; then
title "frame pacing"
reset; release; launch 300
check "pace.so is loaded, the game may run at 60" grep -c 'LD_PRELOAD=.*pace.so\|UA_FRAME_RATE=60' /tmp/game-env
echo 'export UA_PACE=0' >> $G/port.env; launch
check "UA_PACE=0: not loaded" not grep -q LD_PRELOAD /tmp/game-env; check "and 30 as before" grep -q 'UA_FRAME_RATE=30' /tmp/game-env
D=$XDG_DATA_HOME/PortMaster/device_info.txt; cp $D /tmp/device_info; sed -i 's/^DEVICE_NAME=.*/DEVICE_NAME="R36S"/' $D; release
echo 'unset SILKSONG_R36S_PACE' >> $G/port.env; launch 300
check "R36S: own graphics profile" grep -qx 'SILKSONG_R36S=1' /tmp/game-env
check "R36S: pace.so is off by default" not grep -q 'LD_PRELOAD=.*pace.so' /tmp/game-env
check "R36S: default keeps 30 FPS" test "$(grep -cx 'UA_PACE=0\|UA_FRAME_RATE=30' /tmp/game-env)" = 2
echo 'export SILKSONG_R36S_PACE=1' >> $G/port.env; launch
check "R36S: the leak fix is on" grep -q 'LD_PRELOAD=.*pace.so' /tmp/game-env
check "R36S: no pacing, 30 as before" test "$(grep -cx 'UA_PACE=1\|UA_FRAME_RATE=30' /tmp/game-env)" = 2
check "R36S: job threads as before" not grep -q UA_UNITY_ARGS /tmp/game-env
echo 'export SILKSONG_R36S_PACE=0' >> $G/port.env; launch
check "R36S: SILKSONG_R36S_PACE=0 turns them off" not grep -q LD_PRELOAD /tmp/game-env
cp /tmp/device_info $D
fi

[ -z "$SHORT" ] || { reset; finish; }

title "another release later"
echo changed > $G/data/external/default/user9.dat; release; launch
check "new copy has the new save" test -f $G/save-backup/default/user9.dat
check "old copy is kept" same_saves $G/save-backup-old
launch; check "normal launch works" started
check "normal launch makes no copy" test -f $G/save-backup/default/user9.dat -a ! -f $G/save-backup-old/default/user9.dat

title "game code gets patched again by the real tool"
reset; release; rm $G/.silksong-alpha4; launch
check "game starts" started; saw "UPDATING QUICK MAP"
check "no error" not test -e /tmp/silksong-update-error

title "game code rebuilt from Silksong.apk"
reset; release; rm -rf $G/.silksong-alpha4 $G/managed-alpha4 $G/data/external/il2cpp; launch
check "game starts" started; check "patched code is there" test -s $G/managed-alpha4/Assembly-CSharp.dll

title "update files are missing"
reset; rm $G/.silksong-alpha4; launch
saw "update files are missing. Extract the port ZIP again."; check "game does not start" not started

title "map file is missing"
reset; release; rm $G/.silksong-alpha4 $G/setup/SilksongQuickMap.dll; launch
saw "The map file is missing from setup"; rm -rf $G/setup; release; launch; check "works after extracting again" started

title "damaged Silksong.apk"
reset; release; rm -rf $G/.silksong-alpha4 $G/managed-alpha4 $G/data/external/il2cpp; echo junk > $G/Silksong.apk; launch
saw "Could not unpack Silksong.apk"; cp $M/Silksong.apk $G/; launch; check "works with a good file" started

title "power cut in the middle of an update"
reset; release; rm $G/.silksong-alpha4; : > $SCREENS
setsid bash "$L" > /dev/null 2>&1 & 
for i in $(seq 100); do ls -d $G/.native-ui.*/managed > /dev/null 2>&1 && break; sleep 0.1; done
sleep 0.5; pkill -9 -f 'Hollow Knight - Silksong.sh'; pkill -9 asmpatch; pkill -9 -x loading-screen; pkill -9 -f 'sleep 9999'; sleep 1
check "the cut left a folder behind" ls -d $G/.native-ui.*
launch; check "next launch works" started; check "folder is cleaned up" not ls -d $G/.native-ui.*

title "card is full"
reset; release; rm $G/.silksong-alpha4
dd if=/dev/zero of=$P/filler bs=1M > /dev/null 2>&1; launch
saw "could not back up your saves"; check "game does not start" not started
check "real saves untouched" same_saves $G/data/external
rm $P/filler; launch; check "works after freeing space" started

title "card has room for the saves but not the update"
reset; release; rm $G/.silksong-alpha4
free=$(df -m $P | awk 'NR==2{print $4}'); dd if=/dev/zero of=$P/filler bs=1M count=$((free - 15)) > /dev/null 2>&1; launch
saw "Could not copy the game code. Is the card full?"; check "saves were copied" same_saves $G/save-backup
rm $P/filler; launch; check "works after freeing space" started

title "low battery"
source $N/setup/setup-ui.sh; mkdir -p /tmp/ps/bat; echo Battery > /tmp/ps/bat/type
for t in "Discharging 23 1" "Charging 23 0" "Discharging 80 0"; do set -- $t; echo $1 > /tmp/ps/bat/status; echo $2 > /tmp/ps/bat/capacity
  n=$( pm_message() { echo "$1"; }; sleep() { :; }; declare -F silksong_setup_battery > /dev/null && silksong_setup_battery /tmp/ps | grep -ci 'battery at' )
  check "$1 at $2%: $([ $3 = 1 ] && echo warns || echo quiet)" test "${n:-x}" = "$3"; done

if [ -s /root/replay.txt ]; then
title "first setup, playing back the log of the real one"
textures=$(grep -o '\] textures: .*/[0-9]*)$' /root/replay.txt | tail -1 | sed 's|.*/||; s|)||')
files=$(sed -n '/packing the game/,$s|^ *[0-9]*/\([0-9]*\) (.*|\1|p' /root/replay.txt | tail -1)
reset; mv $G $P/silksong.real; mkdir $G; cp -R $N/. $G/; stand_in
printf 'echo "PATCH_FAIL_MSG:Put your game files in gamedata."\nexit 1\n' > $G/setup/patchscript; launch
saw "Put your game files in gamedata."; check "game does not start" not started
cp /root/replay-patchscript $G/setup/patchscript; launch 900
saw "Checking your copy of the game"; saw "03 / Converting the game"; saw "of $textures"; saw "of $files"; check "game starts" started
check "the animated screen stayed on to the end" grep -q "Packing files" $SCREENS.new; cp $SCREENS.new $OUT/setup-screens.log; rm -rf $G; mv $P/silksong.real $G
fi

title "the real game, no swap, so it makes its own compressed memory"
reset; release; U=$N/ua_host; [ -f $U ] || U=$M/ua_host; cp $U $G/ua_host; swapoff -a; echo 0 > /proc/sys/vm/nr_hugepages; rm -f $G/shot* $G/input.req
( timeout -k 20 -s INT 800 bash "$L" > /dev/null 2>&1 ) &
shot() { touch $G/shot.req; sleep 4; mv $G/shot-*.ppm $OUT/$1.ppm 2>/dev/null; }
press() { echo "$1" > $G/x; mv $G/x $G/input.req; }
for i in $(seq 150); do grep -q 'fps\] [12][0-9]' $G/log.txt 2>/dev/null && break; sleep 2; done; sleep 10
check "compressed memory is on" grep -q zram /proc/swaps
shot 1-title
# Press A through the menu into the first save. What the pictures show is for you to check.
for i in $(seq 10); do press "0:a~0.2"; sleep 12; done
shot 2-game; check "the picture changed since the title" not cmp -s $OUT/1-title.ppm $OUT/2-game.ppm
sleep 30; press "0:right~1.5"; sleep 5; shot 3-moved
grep '\[fps\]' $G/log.txt | tail -3 | cut -c1-70
check "game is still running" pgrep -x ua_host
check "saves were copied first" same_saves $G/save-backup
pkill -INT -x ua_host; sleep 8; pkill -9 -x ua_host; sleep 3
check "compressed memory is off again" not grep -q zram /proc/swaps
size1=$(stat -c %s $G/zram.log); stand_in; launch; launch; size2=$(stat -c %s $G/zram.log)
check "zram.log does not grow ($size1 then $size2 bytes)" test "$size2" -lt "$size1"
swapon /swapfile; reset; finish
