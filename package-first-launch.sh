#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 3 ]; then
    printf 'Usage: %s PATCHED_PORTMASTER_UNITY_CHECKOUT DONOR_DIRECTORY OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
source_dir=$(cd -- "$(dirname -- "$0")" && pwd)
pmu="$(cd -- "$1" && pwd)/setup-rs/tools/pmu.sh"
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

bash "$pmu" port new silksong --config "$source_dir/port.toml" --out "$stage/port"
launcher="$stage/port/Hollow Knight - Silksong.sh"
awk '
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
    END { if (seen != 1 || ended != 1) exit 1 }
' "$launcher" > "$launcher.new"
mv -- "$launcher.new" "$launcher"
install -m 644 "$source_dir/setup-ui.sh" "$stage/port/silksong/setup/setup-ui.sh"
bash -n "$launcher"
bash -n "$stage/port/silksong/setup/setup-ui.sh"
bash "$pmu" port package "$stage/port" --out "$stage/package" --donors "$donors"
archive="$stage/package/silksong.zip"
unzip -tq "$archive"
entries=$(unzip -Z1 "$archive")
for entry in 'Hollow Knight - Silksong.sh' 'silksong/setup/patchscript' 'silksong/setup/pmu' 'silksong/setup/setup-ui.sh'; do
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
