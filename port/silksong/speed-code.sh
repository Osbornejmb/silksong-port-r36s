# Sourced by the launcher after an update. Makes managed-speed, a copy of managed-alpha4 that loads faster.
# managed-alpha4 itself does not change, so the game still runs when this fails.
SILKSONG_SPEED_PATCHES=silksong-speed,playmaker-delayedquiet,hk-getitem,imgui-no-layout,no-mouse-events,no-debug-lines,scrollrect-hidden,empty-updates,camera-main-frame
# The SDL display stays open throughout preparation. If SDL is unavailable, use PortMaster once.
silksong_speed_code() (
    installed="$GAMEDIR/managed-speed"
    patcher="$GAMEDIR/setup/asmpatch"
    work=$(mktemp -d "$GAMEDIR/.native-ui.${BASHPID:-$$}.XXXXXXXX") || exit 1
    worker=
    fallback=0
    speed_cleanup() {
        if [ -n "$worker" ]; then
            kill "$worker" 2>/dev/null || true
            wait "$worker" 2>/dev/null || true
        fi
        [ "$fallback" = 0 ] || pm_message_end
        rm -rf -- "$work"
    }
    trap speed_cleanup EXIT
    trap 'exit 1' HUP INT TERM
    screen_status() {
        if declare -F silksong_loading_status >/dev/null && silksong_loading_status "$1" "$2"; then
            return 0
        fi
        if [ "$fallback" = 0 ]; then
            pm_message "Silksong is preparing faster game code. Keep the handheld powered on."
            fallback=1
        fi
    }
    screen_status '1 COPYING GAME CODE' 'PREPARING WORKING COPY'
    cp -R -- "$GAMEDIR/managed-alpha4" "$work/managed" &&
        cp -- "$GAMEDIR/setup/SilksongSpeed.dll" "$work/managed/" &&
        chmod +x "$patcher" || exit 1
    screen_status '2 APPLYING PATCHES' 'STARTING PATCHER'
    "$patcher" --only="$SILKSONG_SPEED_PATCHES" "$work/managed" "$work/patched" > "$work/result" 2>&1 &
    worker=$!
    while kill -0 "$worker" 2>/dev/null; do
        sleep 5
        count=$(grep -c '^ok  *' "$work/result" || true)
        screen_status '2 APPLYING PATCHES' "COMPLETED ${count:-0}"
    done
    status=0
    wait "$worker" || status=$?
    worker=
    grep -v '^skip' "$work/result" || true
    [ "$status" -eq 0 ] && grep -q '^ok  *silksong-speed:' "$work/result" || exit 1
    screen_status '3 SAVING GAME CODE' 'WRITING TO CARD'
    mv -f -- "$work/patched/"*.dll "$work/managed/" && sync || exit 1
    rm -rf -- "$installed" && mv -T -- "$work/managed" "$installed" && sync
)
