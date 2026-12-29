#!/bin/sh
# memory.sh start|stop: memory settings that suit Silksong, only while it runs. The launcher calls it as root.
# start writes the system's own values to /tmp/silksong-memory.was. stop puts them back.
here=$(dirname "$(readlink -f "$0")")
was=/tmp/silksong-memory.was
card=$(lsblk -no PKNAME "$(df "$here" | awk 'NR == 2 { print $1 }')" 2>/dev/null)

# True when every swap is compressed memory. A swap file on the card is slow, so then the game should not swap more.
only_zram() { awk 'NR > 1 { n++; if ($1 !~ /zram/) other = 1 } END { exit !(n && !other) }' /proc/swaps; }

settings() {
  if only_zram; then
    # Move what the game seldom touches to compressed memory, one page at a time, so its files can stay in memory.
    if [ "${SILKSONG_R36S:-0}" = 1 ]; then
      echo "/proc/sys/vm/swappiness 133 100"
    else
      echo "/proc/sys/vm/swappiness 200"
    fi
    echo "/proc/sys/vm/page-cluster 0"
  fi
  # Preserve the firmware value when requested for storage troubleshooting.
  read_ahead=${SILKSONG_SD_READ_AHEAD_KB:-32}
  case $read_ahead in
    *[!0-9]*) ;;
    *) [ -z "$card" ] || echo "/sys/block/$card/queue/read_ahead_kb $read_ahead" ;;
  esac
  # Some kernels keep up to 32 MB for tracing, which the game does not use. (4 KB for each CPU core)
  echo "/sys/kernel/debug/tracing/buffer_size_kb 4"
}

# A second compressed swap of 512 MB. The system's own can run full, and then the game is closed.
# It takes memory only as it fills. When zram.sh already made one for the game, that is enough.
swap_on() {
  [ "$SILKSONG_ZRAM_WRAPPED" != 1 ] && only_zram && [ ! -f $was.swap ] || return 0
  [ -r /sys/class/zram-control/hot_add ] || return 0
  n=$(cat /sys/class/zram-control/hot_add) || return 0
  echo "$n" > $was.swap
  for i in 1 2 3 4 5; do [ -b "/dev/zram$n" ] && break; sleep 1; done
  if echo $((512 * 1024 * 1024)) > "/sys/block/zram$n/disksize" && mkswap "/dev/zram$n" > /dev/null && swapon "/dev/zram$n"; then
    echo "[memory] 512 MB more compressed swap on zram$n"
  else
    swap_off
  fi
}

swap_off() {
  [ -f $was.swap ] || return 0
  n=$(cat $was.swap)
  if grep -q "^/dev/zram$n " /proc/swaps; then swapoff "/dev/zram$n" || return 1; fi
  echo "$n" > /sys/class/zram-control/hot_remove && rm -f $was.swap
}

case $1 in
start)
  if [ ! -d /sys/kernel/debug/tracing ] && mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null; then
    touch $was.debugfs
  fi
  settings | while read -r file value fallback; do
    [ -w "$file" ] || continue
    old=$(cut -d' ' -f1 "$file")
    if ! echo "$value" > "$file" 2>/dev/null; then
      # Older kernels cap swappiness at 100.
      [ -n "$fallback" ] && echo "$fallback" > "$file" 2>/dev/null || continue
      value=$fallback
    fi
    echo "$file $old"
    echo "[memory] $file: $old to $value" >&2
  done > $was.new
  # started twice without a stop: the first list has the system's own values
  [ -f $was ] || mv $was.new $was
  swap_on ;;
stop)
  if [ -f $was ]; then
    while read -r file value; do echo "$value" > "$file"; done < $was
  fi
  rm -f $was $was.new
  [ ! -f $was.debugfs ] || { umount /sys/kernel/debug; rm -f $was.debugfs; }
  swap_off ;;
esac
