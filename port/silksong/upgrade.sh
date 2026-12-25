# Sourced by the launcher after setup, including on existing installs.
# On failure the reason goes to log.txt and to /tmp, which still works when the card is full. The launcher shows it.
silksong_upgrade_alpha4() (
    stop() {
        echo "Update failed: $1"
        echo "$1" > /tmp/silksong-update-error
        exit 1
    }
    rm -f -- /tmp/silksong-update-error
    managed="$GAMEDIR/data/external/il2cpp"
    [ ! -s "$GAMEDIR/managed-alpha3/Assembly-CSharp.dll" ] || managed="$GAMEDIR/managed-alpha3"
    marker="$GAMEDIR/.silksong-alpha4"
    installed="$GAMEDIR/managed-alpha4"
    patcher="$GAMEDIR/setup/asmpatch"
    helper="$GAMEDIR/setup/SilksongQuickMap.dll"
    [ -s "$helper" ] || stop "The map file is missing from setup. Extract the port ZIP again."
    umask 077
    work=$(mktemp -d "$GAMEDIR/.native-ui.${BASHPID:-$$}.XXXXXXXX") || stop "Could not write to the card. Is it full?"
    cleanup_work() {
        if [ -d "$work/incomplete-managed" ] && [ ! -d "$installed" ]; then
            mv -T -- "$work/incomplete-managed" "$installed" || {
                echo "Keeping $work for managed-code recovery."
                return 1
            }
        fi
        rm -rf -- "$work"
    }
    trap 'cleanup_work' EXIT
    atlas="$GAMEDIR/Game_Data/StreamingAssets/aa/StandaloneLinux64/atlases_assets_assets/sprites/_atlases/hornet_map.spriteatlas.bundle"
    map_marker="$GAMEDIR/.silksong-full-map-atlas"
    [ -s "$atlas" ] || stop "The converted map is missing. The game needs a fresh setup."
    if [ ! -f "$map_marker" ]; then
        source "$GAMEDIR/setup/upgrade-map.sh" && silksong_prepare_map_atlas "$work" ||
            stop "Could not rebuild the map. Put your original game files in gamedata and try again."
    fi
    # The single-file patcher can extract itself elsewhere. Resolve the helper alongside the game.
    if [ ! -s "$managed/Assembly-CSharp.dll" ]; then
        # On first launch Unity has not extracted the converted assemblies yet.
        pmu="$GAMEDIR/setup/pmu"
        apk="$GAMEDIR/Silksong.apk"
        if [ ! -s "$apk" ]; then
            stop "Silksong.apk is missing. The game needs a fresh setup."
        fi
        chmod +x "$pmu" || stop "A setup tool is missing. Extract the port ZIP again."
        "$pmu" zip-extract "$apk" "$work/apk" || stop "Could not unpack Silksong.apk. The card may be full or the file damaged."
        managed="$work/apk/assets/bin/Data/Managed"
        if [ ! -s "$managed/Assembly-CSharp.dll" ]; then
            stop "Silksong.apk is incomplete. The game needs a fresh setup."
        fi
        mv -- "$managed" "$work/managed" || stop "Could not write to the card."
    else
        cp -R -- "$managed" "$work/managed" || stop "Could not copy the game code. Is the card full?"
    fi
    cp -- "$helper" "$work/managed/SilksongQuickMap.dll" || stop "Could not copy the map file. Is the card full?"
    chmod +x "$patcher" || stop "A setup tool is missing. Extract the port ZIP again."
    status=0
    "$patcher" --only=hk-text,silksong-native-ui,silksong-quick-map "$work/managed" "$work" > "$work/result" 2>&1 || status=$?
    cat "$work/result"
    [ "$status" -eq 0 ] || stop "The game code could not be patched. Please report this with your log.txt."
    grep -Eq '^(ok|done) +silksong-native-ui:' "$work/result" ||
        stop "The game code could not be patched. Please report this with your log.txt."
    if grep -q '^ok  *silksong-quick-map:' "$work/result"; then
        [ -s "$work/Assembly-CSharp.dll" ] ||
            stop "The game code could not be patched. Please report this with your log.txt."
    else
        grep -q '^done silksong-quick-map:' "$work/result" ||
            stop "The game code could not be patched. Please report this with your log.txt."
    fi
    # Unity can replace data/external/il2cpp from the APK at startup.
    if [ -s "$work/Assembly-CSharp.dll" ]; then
        mv -f -- "$work/Assembly-CSharp.dll" "$work/managed/Assembly-CSharp.dll" || stop "Could not write to the card."
    fi
    if [ -d "$installed" ] &&
       { [ ! -s "$installed/Assembly-CSharp.dll" ] || [ ! -s "$installed/SilksongQuickMap.dll" ]; }; then
        mv -T -- "$installed" "$work/incomplete-managed" || stop "Could not write to the card."
        if ! mv -T -- "$work/managed" "$installed"; then
            if ! mv -T -- "$work/incomplete-managed" "$installed"; then
                trap - EXIT
                echo "Could not restore incomplete managed files from $work/incomplete-managed."
            fi
            stop "Could not write to the card."
        fi
    elif [ -d "$installed" ]; then
        cmp -s "$work/managed/Assembly-CSharp.dll" "$installed/Assembly-CSharp.dll" ||
            stop "The installed game code does not match this update. Please report this with your log.txt."
        cmp -s "$helper" "$installed/SilksongQuickMap.dll" ||
            stop "The installed game code does not match this update. Please report this with your log.txt."
    else
        mv -T -- "$work/managed" "$installed" || stop "Could not write to the card."
    fi
    if [ ! -f "$map_marker" ]; then
        mv -f -- "$work/map-atlas.bundle" "$atlas" || stop "Could not install the new map."
        sync || stop "Could not finish writing to the card. Is it full?"
        touch "$map_marker" || stop "Could not finish writing to the card. Is it full?"
    fi
    sync || stop "Could not finish writing to the card. Is it full?"
    touch "$marker" || stop "Could not finish writing to the card. Is it full?"
    sync
)
