# Rebuild just the map atlas from the user's original GOG or Steam copy.
silksong_prepare_map_atlas() (
    work=$1
    scratch=$(mktemp -d "$work/.map-rebuild.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$scratch"' EXIT
    relative='StreamingAssets/aa/StandaloneLinux64/atlases_assets_assets/sprites/_atlases/hornet_map.spriteatlas.bundle'
    data=${2:-"$GAMEDIR/gamedata/Hollow Knight Silksong_Data"}
    if [ ! -s "$data/$relative" ] || [ ! -s "$data/globalgamemanagers" ]; then
        source_prefix='data/noarch/game/Hollow Knight Silksong_Data'
        sevenzip="$controlfolder/7zzs.$DEVICE_ARCH"
        for installer in "$GAMEDIR"/gamedata/*.sh; do
            [ -f "$installer" ] && [ -x "$sevenzip" ] || continue
            head -c 65536 "$installer" | grep -aqE 'Makeself|MojoSetup' || continue
            "$sevenzip" x -tzip -y "-o$scratch/extracted" "$installer" \
                "$source_prefix/globalgamemanagers" "$source_prefix/$relative" || exit 1
            data="$scratch/extracted/$source_prefix"
            break
        done
    fi
    if [ ! -s "$data/$relative" ] || [ ! -s "$data/globalgamemanagers" ]; then
        echo 'To rebuild the full-size map, put your GOG Linux installer, or your GOG or Steam Linux game files, in gamedata.'
        exit 1
    fi
    input="$scratch/map-input"
    mkdir -p -- "$input/${relative%/*}" || exit 1
    cp -- "$data/globalgamemanagers" "$input/" || exit 1
    cp -- "$data/$relative" "$input/$relative" || exit 1
    pmu="$GAMEDIR/setup/pmu"
    chmod +x "$pmu" || exit 1
    "$pmu" convert "$input" --config "$GAMEDIR/setup/convert.json" --steps textures \
        --only 'hornet_map[.]spriteatlas[.]bundle$' --set textures.quality=medium \
        --set 'textures.exact_names=' \
        --set 'textures.sharp_names=^sactx-0-4096x4096-BC7-Hornet_Map-52145ae4$' \
        --set 'textures.sharp_block=[6,6]' || exit 1
    # A missing or skipped conversion must never replace the installed atlas.
    [ -s "$input/$relative" ] && ! cmp -s "$input/$relative" "$data/$relative" || exit 1
    if [ -n "${2:-}" ]; then
        # Fresh setup retargets the converted bundles during its Android-data step.
        mv -- "$input/$relative" "$work/map-atlas.bundle" || exit 1
    else
        # Reuse the setup tool's Android bundle writer without touching the installed APK or OBB.
        mkdir -- "$scratch/bundles" "$scratch/package" || exit 1
        cp -- "$GAMEDIR/android_package.json" "$scratch/package/" || exit 1
        mv -- "$input/$relative" "$scratch/bundles/" || exit 1
        "$pmu" patch-obb pack "$scratch/bundles" "$scratch/package" || exit 1
        set -- "$scratch/package"/patch.*.obb
        [ "$#" -eq 1 ] && [ -s "$1" ] || exit 1
        "$pmu" zip-extract "$1" "$scratch/android" || exit 1
        converted="$scratch/android/assets/AssetBundles/${relative##*/}"
        [ -s "$converted" ] || exit 1
        mv -- "$converted" "$work/map-atlas.bundle"
    fi
)
