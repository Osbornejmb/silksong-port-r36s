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
    setup_phase=$phase
    if declare -F silksong_loading_status >/dev/null && silksong_loading_status "$phase" "$message"; then
        last_screen=$SECONDS
        return 0
    fi
    # A message that is replaced while it is still starting can hang PortMaster, so leave 2 s between them.
    while [ $((SECONDS - ${last_screen:--2})) -lt 2 ]; do sleep 0.2; done
    last_screen=$SECONDS
    setup_phase=$phase
    pm_message "$(printf 'SILKSONG  /  OFFLINE SETUP\n\n%s\n%s\n\nKeep the handheld powered on.' "$phase" "$message")" || true
}

# Show how far a long stage is, at most once a minute because every update redraws the screen.
silksong_setup_progress() {
    local phase=$1 what=$2 done=$3 total=$4
    local interval=60
    [ "${silksong_loading_active:-0}" != 1 ] || interval=2
    [ $((SECONDS - ${last_progress:--60})) -ge "$interval" ] || return 0
    silksong_setup_screen "$phase" "$what: $done of $total"
    last_progress=$SECONDS
}

silksong_setup_run() {
    local script="$GAMEDIR/setup/patchscript" line status last_screen setup_phase
    local setup_fd read_status pending= started=$SECONDS last_progress=-60 last_activity=$SECONDS
    # The two lines the setup tools print while they work:
    #   [  425.0s] textures: resources.assets: 2 -> 0 MB (4/2073)
    #     1200/2221 (330 s)
    local texture_line='\] textures: .*\(([0-9]+)/([0-9]+)\)$'
    local packing_line='^ +([0-9]+)/([0-9]+) \([0-9]+ s\)$'
    if [ ! -f "$script" ]; then
        silksong_setup_screen 'Setup files missing' 'Extract a fresh copy of silksong.zip into Ports.'
        return 1
    fi
    export GAMEDIR DEVICE_ARCH controlfolder
    silksong_setup_screen '01 / Preparing game files' 'Checking your copy of the game and the free space.'
    # The loop reads from <( ) and not from a pipe: a pipe would run it in a subshell, and the
    # launcher could then never close the last message (its portmsg PID would be lost).
    status=1
    # Read with a timeout so a quiet subprocess can still update the screen.
    exec {setup_fd}< <(bash "$script"; printf '\nSETUP_STATUS:%s\n' "$?")
    while :; do
        line=
        if IFS= read -r -t 1 -u "$setup_fd" line; then
            line=$pending$line
            pending=
        else
            read_status=$?
            pending=$pending$line
            if [ "$read_status" -le 128 ]; then
                [ -n "$pending" ] || break
                line=$pending
                pending=
            else
                line=
            fi
        fi
        if [[ $line =~ $texture_line ]]; then
            last_activity=$SECONDS
            silksong_setup_progress '03 / Converting the game' 'Textures' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
        elif [[ $line =~ $packing_line ]]; then
            last_activity=$SECONDS
            silksong_setup_progress '04 / Building the installation' 'Packing files' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
        fi
        case "$line" in
            SETUP_STATUS:*)
                status=${line#SETUP_STATUS:} ;;
            '== '*"unpacking "*)
                silksong_setup_screen '01 / Unpacking game files' 'Extracting your game files. This can take several minutes.' ;;
            '== '*"Unity's Android player"*)
                silksong_setup_screen '02 / Preparing the runtime' 'Reading the bundled Unity donors.' ;;
            '== '*"converting the game"*)
                silksong_setup_screen '03 / Converting the game' 'Preparing textures, shaders and sound. This is usually the longest stage.' ;;
            '== '*"packing the game for the player"*)
                silksong_setup_screen '04 / Building the installation' 'Packaging the converted files.' ;;
            '== '*"installing"*)
                silksong_setup_screen '04 / Building the installation' 'Installing and checking the game files.' ;;
            PATCH_FAIL_MSG:*)
                # PortMaster's message has room for the whole reason, and the launcher does not write over it.
                silksong_loading_stop
                silksong_setup_screen 'Setup paused' "${line#PATCH_FAIL_MSG:}" ;;
        esac
        # Prefer a real stage or counter update whenever one is available.
        if [ $((SECONDS - ${last_screen:-0})) -ge 60 ] && [ $((SECONDS - last_activity)) -ge 60 ]; then
            silksong_setup_screen "${setup_phase:-01 / Preparing game files}" "No new stage update. Setup elapsed: $((SECONDS - started)) s."
        fi
    done
    exec {setup_fd}<&-
    if [ "$status" -eq 0 ] && [ -f "$GAMEDIR/.setup_done" ]; then
        [ "${silksong_loading_active:-0}" = 1 ] || pm_message_end
        return 0
    fi
    return 1
}

