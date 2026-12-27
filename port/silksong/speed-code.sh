# Sourced by the launcher after an update. Makes managed-speed, a copy of managed-alpha4 that loads faster.
# managed-alpha4 itself does not change, so the game still runs when this fails.
SILKSONG_SPEED_PATCHES=silksong-speed,playmaker-delayedquiet,hk-getitem,imgui-no-layout,no-mouse-events,no-debug-lines,scrollrect-hidden,empty-updates,camera-main-frame
silksong_speed_code() (
    installed="$GAMEDIR/managed-speed"
    patcher="$GAMEDIR/setup/asmpatch"
    # The old copy belongs to the release before this one.
    rm -rf -- "$installed" || exit 1
    # The launcher removes folders with this name when an update was cut off.
    work=$(mktemp -d "$GAMEDIR/.native-ui.${BASHPID:-$$}.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$work"' EXIT
    cp -R -- "$GAMEDIR/managed-alpha4" "$work/managed" &&
        cp -- "$GAMEDIR/setup/SilksongSpeed.dll" "$work/managed/" &&
        chmod +x "$patcher" || exit 1
    "$patcher" --only="$SILKSONG_SPEED_PATCHES" "$work/managed" "$work/patched" > "$work/result" 2>&1
    status=$?
    grep -v '^skip' "$work/result"
    [ "$status" -eq 0 ] && grep -q '^ok  *silksong-speed:' "$work/result" || exit 1
    mv -f -- "$work/patched/"*.dll "$work/managed/" && sync && mv -T -- "$work/managed" "$installed" && sync
)
