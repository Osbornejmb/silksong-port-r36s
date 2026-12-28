# Rebuild just the map atlas from the user's original GOG or Steam copy.
silksong_prepare_map_atlas() (
    work=$1
    scratch=$(mktemp -d "$work/.map-rebuild.XXXXXXXX") || exit 1
    trap 'rm -rf -- "$scratch"' EXIT
    relative='StreamingAssets/aa/StandaloneLinux64/atlases_assets_assets/sprites/_atlases/hornet_map.spriteatlas.bundle'
    data=${2:-}
    if [ -z "$data" ]; then
        # The copy may be inside the game's installation folder.
        while IFS= read -r candidate; do
            if [ -s "$candidate/$relative" ] && [ -s "$candidate/globalgamemanagers" ]; then
                data=$candidate
                break
            fi
        done < <(find "$GAMEDIR/gamedata" -maxdepth 6 -name .setup -prune -o -type d -name 'Hollow Knight Silksong_Data' -print 2>/dev/null)
    fi
    if [ -z "$data" ]; then
        sevenzip="$controlfolder/7zzs.$DEVICE_ARCH"
        for archive in "$GAMEDIR"/gamedata/*; do
            [ -f "$archive" ] && [ -x "$sevenzip" ] || continue
            type_args=()
            case "${archive,,}" in
                *.zip|*.7z) ;;
                *.sh)
                    head -c 65536 "$archive" | grep -acE 'Makeself|MojoSetup' >/dev/null || continue
                    type_args=(-tzip) ;;
                *) continue ;;
            esac
            "$sevenzip" l -slt "${type_args[@]}" "$archive" > "$scratch/listing" 2>/dev/null || continue
            # Select a matching pair from the same game folder. Extract only those
            # two files, since a full game archive may not fit beside the install.
            awk -v relative="$relative" '
                /^Path = / {
                    path=substr($0, 8); sub(/\r$/, "", path); seen[path]=1
                    suffix="Hollow Knight Silksong_Data/" relative
                    start=length(path)-length(suffix)+1
                    if (start > 0 && substr(path,start)==suffix && (start==1 || substr(path,start-1,1)=="/")) {
                        atlas[++n]=path; base[n]=substr(path,1,length(path)-length(relative)-1)
                    }
                }
                END { for (i=1;i<=n;i++) if (seen[base[i] "/globalgamemanagers"]) {
                    print base[i] "/globalgamemanagers"; print atlas[i]; exit
                } }
            ' "$scratch/listing" > "$scratch/selected"
            [ -s "$scratch/selected" ] || continue
            IFS= read -r manager < "$scratch/selected" || continue
            "$sevenzip" x -y -spd -scsUTF-8 "${type_args[@]}" "-o$scratch/extracted" "$archive" "@$scratch/selected" >/dev/null || exit 1
            candidate="$scratch/extracted/${manager%/globalgamemanagers}"
            if [ -s "$candidate/$relative" ] && [ -s "$candidate/globalgamemanagers" ]; then
                data=$candidate
                break
            fi
            exit 1
        done
    fi
    if [ -z "$data" ] || [ ! -s "$data/$relative" ] || [ ! -s "$data/globalgamemanagers" ]; then
        echo 'To rebuild the full-size map, put your GOG Linux installer, ZIP/7z archive, or extracted GOG or Steam Linux game files in gamedata.'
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
        --set 'textures.sharp_names=^sactx-0-4096x4096-BC7-Hornet_Map-(52145ae4|ddb443a8)$' \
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
