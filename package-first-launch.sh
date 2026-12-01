#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 3 ]; then
    printf 'Usage: %s PATCHED_PORTMASTER_UNITY_CHECKOUT DONOR_DIRECTORY OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
source_dir=$(cd -- "$(dirname -- "$0")" && pwd)
upstream=$(cd -- "$1" && pwd)
pmu="$upstream/setup-rs/tools/pmu.sh"
donors=$(cd -- "$2" && pwd)
donor_names=(donor-6000.0.50f1-il2cpp-arm64.apk donor-6000.0.50f1-mono-armv7.apk)
for apk in "${donor_names[@]}"; do
    if [ ! -s "$donors/$apk" ]; then
        printf 'Missing donor: %s\n' "$donors/$apk" >&2
        exit 1
    fi
done
mkdir -p -- "$3"
output=$(cd -- "$3" && pwd)
stage=$(mktemp -d -- "$output/.silksong-build.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT

asmpatch_source="$upstream/tools/asmpatch"
install -m 644 "$source_dir/SilksongShops.cs" "$asmpatch_source/src/Patches/SilksongShops.cs"
if ! grep -q 'new SilksongShops()' "$asmpatch_source/src/Patch.cs"; then
    sed -i '/new HollowKnightAspect(), new HollowKnightRenderSize(), new HollowKnightText(),/s/$/ new SilksongShops(),/' "$asmpatch_source/src/Patch.cs"
fi
grep -q 'new SilksongShops()' "$asmpatch_source/src/Patch.cs"
if [ -z "${SILKSONG_ASMPATCH_BIN:-}" ]; then
    "${DOTNET:-dotnet}" publish "$asmpatch_source/asmpatch.csproj" -c Release -r linux-arm64 --self-contained \
        -p:PublishSingleFile=true -p:IncludeAllContentForSelfExtract=true -p:PublishTrimmed=true \
        -p:DebugType=none -p:TrimmerRemoveSymbols=true -o "$stage/asmpatch"
    SILKSONG_ASMPATCH_BIN="$stage/asmpatch/asmpatch"
fi
test -s "$SILKSONG_ASMPATCH_BIN"

bash "$pmu" port new silksong --config "$source_dir/port.toml" --out "$stage/port"
launcher="$stage/port/Hollow Knight - Silksong.sh"
awk '
    /^# PORTMASTER:/ {
        print
        print "if [ \"${SILKSONG_ZRAM_WRAPPED:-0}\" = 0 ] && ! awk \047NR > 1 { found=1 } END { exit !found }\047 /proc/swaps; then"
        print "  launcher=$(readlink -f \"$0\")"
        print "  zram_helper=\"$(dirname \"$launcher\")/silksong/zram.sh\""
        print "  if [ -r \"$zram_helper\" ]; then"
        print "    export SILKSONG_ZRAM_WRAPPED=1 SILKSONG_ZRAM_MIB=768"
        print "    exec sh \"$zram_helper\" bash \"$launcher\" \"$@\" >> \"$(dirname \"$zram_helper\")/zram.log\" 2>&1"
        print "  fi"
        print "fi"
        wrapped++; next
    }
    /^# ---- first launch:/ {
        print "# ---- first launch: Silksong offline setup"
        print "if [ ! -f \"$GAMEDIR/.setup_done\" ]; then"
        print "  if [ -r \"$GAMEDIR/setup/setup-ui.sh\" ]; then"
        print "    source \"$GAMEDIR/setup/setup-ui.sh\""
        print "    silksong_setup_run && setup_ready=1"
        print "  else"
        print "    pm_message \"Silksong setup files are missing. Extract the port ZIP again.\""
        print "  fi"
        print "  if [ \"${setup_ready:-0}\" != 1 ]; then"
        print "    sleep 8"
        print "    pm_finish"
        print "    exit 1"
        print "  fi"
        print "fi"
        replacing=1; seen++; next
    }
    /^# ---- the game is set up:/ { if (replacing) { replacing=0; ended++ } }
    !replacing { print }
    END { if (seen != 1 || ended != 1 || wrapped != 1) exit 1 }
' "$launcher" > "$launcher.new"
mv -- "$launcher.new" "$launcher"
install -m 644 "$source_dir/setup-ui.sh" "$stage/port/silksong/setup/setup-ui.sh"
install -m 644 "$source_dir/zram.sh" "$stage/port/silksong/zram.sh"
bash -n "$launcher"
bash -n "$stage/port/silksong/setup/setup-ui.sh"
bash "$pmu" port package "$stage/port" --out "$stage/package" --donors "$donors" --asmpatch-bin "$SILKSONG_ASMPATCH_BIN"
archive="$stage/package/silksong.zip"
unzip -tq "$archive"
entries=$(unzip -Z1 "$archive")
for entry in 'Hollow Knight - Silksong.sh' 'silksong/setup/patchscript' 'silksong/setup/pmu' 'silksong/setup/setup-ui.sh' 'silksong/setup/asmpatch' 'silksong/zram.sh'; do
    if ! grep -Fxq -- "$entry" <<< "$entries"; then
        printf 'Missing required package entry: %s\n' "$entry" >&2
        exit 1
    fi
done
if grep -Eiq '(\.(obb|bundle|dat|log|pdb)$|(^|/)(\.setup_done|answers\.env|Restore_Points[0-9]*)($|/))' <<< "$entries"; then
    printf 'Package contains private or generated game data.\n' >&2
    exit 1
fi
# The packager strips the unused ARMv7 native libraries from the Mono donor.
verify_donor() {
    local name=$1 entry
    shift
    unzip -p "$archive" "silksong/donor/$name" > "$stage/packaged-donor.apk"
    unzip -tq "$stage/packaged-donor.apk"
    for entry; do
        if ! cmp -s <(unzip -p "$donors/$name" "$entry") <(unzip -p "$stage/packaged-donor.apk" "$entry") ||
           ! unzip -Z1 "$stage/packaged-donor.apk" | grep -Fx -- "$entry" >/dev/null; then
            printf 'Missing or incorrect donor payload: %s in %s\n' "$entry" "$name" >&2
            exit 1
        fi
    done
}
verify_donor "${donor_names[0]}" lib/arm64-v8a/libunity.so lib/arm64-v8a/libmain.so
verify_donor "${donor_names[1]}" assets/bin/Data/Managed/UnityEngine.CoreModule.dll
apk_count=$(grep -Eic '\.apk$' <<< "$entries")
if [ "$apk_count" -ne "${#donor_names[@]}" ]; then
    printf 'Package contains unexpected APKs.\n' >&2
    exit 1
fi
mv -f -- "$archive" "$output/silksong.zip"
