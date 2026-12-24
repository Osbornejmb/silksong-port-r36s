# Sourced by the Silksong launcher. The renderer is PortMaster's generic message API.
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
    silksong_setup_screen '01 / Preparing game files' 'Checking your copy of the game and the free space.'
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
                silksong_setup_screen '03 / Converting the game' 'Preparing textures, shaders and sound. This is usually the longest stage.' ;;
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

