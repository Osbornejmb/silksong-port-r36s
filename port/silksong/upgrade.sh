# Sourced by the launcher after setup, including on existing installs.
silksong_upgrade_alpha4() (
    managed="$GAMEDIR/data/external/il2cpp"
    [ ! -s "$GAMEDIR/managed-alpha3/Assembly-CSharp.dll" ] || managed="$GAMEDIR/managed-alpha3"
    marker="$GAMEDIR/.silksong-alpha4"
    installed="$GAMEDIR/managed-alpha4"
    patcher="$GAMEDIR/setup/asmpatch"
    helper="$GAMEDIR/setup/SilksongQuickMap.dll"
    [ -s "$helper" ] || exit 1
    umask 077
    work=$(mktemp -d "$GAMEDIR/.native-ui.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$work"' EXIT
    atlas="$GAMEDIR/Game_Data/StreamingAssets/aa/StandaloneLinux64/atlases_assets_assets/sprites/_atlases/hornet_map.spriteatlas.bundle"
    map_marker="$GAMEDIR/.silksong-full-map-atlas"
    [ -s "$atlas" ] || exit 1
    if [ ! -f "$map_marker" ]; then
        source "$GAMEDIR/setup/upgrade-map.sh" && silksong_prepare_map_atlas "$work" || exit 1
    fi
    # The single-file patcher can extract itself elsewhere. Resolve the helper alongside the game.
    if [ ! -s "$managed/Assembly-CSharp.dll" ]; then
        # On first launch Unity has not extracted the converted assemblies yet.
        pmu="$GAMEDIR/setup/pmu"
        apk="$GAMEDIR/Silksong.apk"
        if [ ! -s "$apk" ]; then
            echo 'Missing converted Silksong.apk.'
            exit 1
        fi
        chmod +x "$pmu" || exit 1
        "$pmu" zip-extract "$apk" "$work/apk" || exit 1
        managed="$work/apk/assets/bin/Data/Managed"
        if [ ! -s "$managed/Assembly-CSharp.dll" ]; then
            echo 'Missing converted managed assemblies in Silksong.apk.'
            exit 1
        fi
        mv -- "$managed" "$work/managed" || exit 1
    else
        cp -R -- "$managed" "$work/managed" || exit 1
    fi
    cp -- "$helper" "$work/managed/SilksongQuickMap.dll" || exit 1
    chmod +x "$patcher" || exit 1
    status=0
    "$patcher" --only=hk-text,silksong-native-ui,silksong-quick-map "$work/managed" "$work" > "$work/result" 2>&1 || status=$?
    cat "$work/result"
    [ "$status" -eq 0 ] || exit 1
    grep -Eq '^(ok|done) +silksong-native-ui:' "$work/result" || exit 1
    if grep -q '^ok  *silksong-quick-map:' "$work/result"; then
        [ -s "$work/Assembly-CSharp.dll" ] || exit 1
    else
        grep -q '^done silksong-quick-map:' "$work/result" || exit 1
    fi
    # Unity can replace data/external/il2cpp from the APK at startup.
    if [ -s "$work/Assembly-CSharp.dll" ]; then
        mv -f -- "$work/Assembly-CSharp.dll" "$work/managed/Assembly-CSharp.dll" || exit 1
    fi
    if [ -d "$installed" ] &&
       { [ ! -s "$installed/Assembly-CSharp.dll" ] || [ ! -s "$installed/SilksongQuickMap.dll" ]; }; then
        mv -T -- "$installed" "$work/incomplete-managed" || exit 1
        if ! mv -T -- "$work/managed" "$installed"; then
            if ! mv -T -- "$work/incomplete-managed" "$installed"; then
                trap - EXIT
                echo "Could not restore incomplete managed files from $work/incomplete-managed."
            fi
            exit 1
        fi
    elif [ -d "$installed" ]; then
        cmp -s "$work/managed/Assembly-CSharp.dll" "$installed/Assembly-CSharp.dll" || exit 1
        cmp -s "$helper" "$installed/SilksongQuickMap.dll" || exit 1
    else
        mv -T -- "$work/managed" "$installed" || exit 1
    fi
    if [ ! -f "$map_marker" ]; then
        mv -f -- "$work/map-atlas.bundle" "$atlas" || exit 1
        sync || exit 1
        touch "$map_marker" || exit 1
    fi
    sync || exit 1
    touch "$marker" || exit 1
    sync
)
