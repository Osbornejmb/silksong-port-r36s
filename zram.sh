#!/bin/sh

if [ "$(id -u)" -eq 0 ]; then
    as_root() { "$@"; }
else
    as_root() { sudo -n "$@"; }
fi

write_sysfs() { printf '%s\n' "$1" | as_root tee "$2" >/dev/null; }

device=
active=0
hot_added=0
configured=0
case "${SILKSONG_ZRAM_MIB:-512}" in 768) size_mib=768 ;; *) size_mib=512 ;; esac
cleanup() {
    [ -n "$device" ] || return 0
    if [ "$active" -eq 1 ] && ! as_root swapoff "/dev/$device"; then
        printf '[zram] Could not disable temporary swap. Reboot to clear it.\n' >&2
        return 1
    fi
    if [ "$hot_added" -eq 1 ]; then
        write_sysfs "${device#zram}" /sys/class/zram-control/hot_remove
    elif [ "$configured" -eq 1 ]; then
        write_sysfs 1 "/sys/block/$device/reset"
    fi
}

run_without_swap() {
    cleanup
    trap - EXIT INT TERM
    printf '[zram] Continuing with existing system memory.\n'
    exec "$@"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [ ! -d /sys/block/zram0 ] && [ ! -r /sys/class/zram-control/hot_add ]; then
    as_root modprobe zram || printf '[zram] Kernel module could not be loaded.\n' >&2
fi

if [ -r /sys/class/zram-control/hot_add ]; then
    index=$(as_root cat /sys/class/zram-control/hot_add) || run_without_swap "$@"
    case "$index" in ''|*[!0-9]*) run_without_swap "$@" ;; esac
    device="zram$index"
    hot_added=1
else
    for sys in /sys/block/zram*; do
        [ -r "$sys/disksize" ] || continue
        [ "$(cat "$sys/disksize")" = 0 ] || continue
        device=${sys##*/}
        break
    done
fi

if [ -z "$device" ]; then
    printf '[zram] No unused zram device is available.\n' >&2
    run_without_swap "$@"
fi

for attempt in 1 2 3 4 5; do
    [ -b "/dev/$device" ] && break
    sleep 1
done
if ! [ -b "/dev/$device" ] ||
   ! write_sysfs "$((size_mib * 1048576))" "/sys/block/$device/disksize"; then
    printf '[zram] Could not configure temporary compressed swap.\n' >&2
    run_without_swap "$@"
fi
configured=1
if ! as_root mkswap "/dev/$device" || ! as_root swapon "/dev/$device"; then
    printf '[zram] Could not start temporary compressed swap.\n' >&2
    run_without_swap "$@"
fi
active=1
printf '[zram] Temporary %s MiB compressed swap active on %s.\n' "$size_mib" "$device"
cat /proc/swaps
"$@"
status=$?
cat /proc/swaps
exit "$status"
