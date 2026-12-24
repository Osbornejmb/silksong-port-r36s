# Sourced by the Silksong launcher. The renderer is PortMaster's generic message API.
# Setup takes over an hour. Warn when the battery is below 50% and not charging, then carry on.
# Handhelds that do not report a battery are skipped.
silksong_setup_battery() {
    local supply level
    for supply in "${1:-/sys/class/power_supply}"/*; do
        [ "$(cat "$supply/type" 2>/dev/null)" = Battery ] || continue
        [ "$(cat "$supply/status" 2>/dev/null)" = Discharging ] || continue
        level=$(cat "$supply/capacity" 2>/dev/null)
        case "$level" in ''|*[!0-9]*) continue ;; esac
        [ "$level" -lt 50 ] || continue
        silksong_setup_screen "Battery at $level%" 'Setup can take over an hour. Please plug in the charger. Starting in 15 seconds.'
        sleep 15
        return
    done
}

silksong_setup_screen() {
    local phase=$1 message=$2
    pm_message "$(printf 'SILKSONG  /  OFFLINE SETUP\n\n%s\n%s\n\nKeep the handheld powered on.' "$phase" "$message")" || true
}

silksong_setup_run() {
    local script="$GAMEDIR/setup/patchscript" line status
    if [ ! -f "$script" ]; then
        silksong_setup_screen 'Setup files missing' 'Extract a fresh copy of silksong.zip into Ports.'
        return 1
    fi
    export GAMEDIR DEVICE_ARCH controlfolder
    silksong_setup_screen '01 / Preparing game files' 'Checking the GOG build and available space.'
    # The loop reads from <( ) and not from a pipe: a pipe would run it in a subshell, and the
    # launcher could then never close the last message (its portmsg PID would be lost).
    status=1
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            SETUP_STATUS:*)
                status=${line#SETUP_STATUS:} ;;
            '== '*"Unity's Android player"*)
                silksong_setup_screen '02 / Preparing the runtime' 'Reading the bundled Unity donors.' ;;
            '== '*"converting the game"*)
                silksong_setup_screen '03 / Converting for R36S' 'Preparing textures, shaders and sound. This is usually the longest stage.' ;;
            '== '*"packing the game for the player"*)
                silksong_setup_screen '04 / Building the installation' 'Packaging the converted files.' ;;
            '== '*"installing"*)
                silksong_setup_screen '04 / Building the installation' 'Installing and checking the game files.' ;;
            PATCH_FAIL_MSG:*)
                silksong_setup_screen 'Setup paused' "${line#PATCH_FAIL_MSG:}" ;;
        esac
    done < <(bash "$script"; printf '\nSETUP_STATUS:%s\n' "$?")
    if [ "$status" -eq 0 ] && [ -f "$GAMEDIR/.setup_done" ]; then
        pm_message_end
        return 0
    fi
    return 1
}

