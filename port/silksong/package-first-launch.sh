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
# Silksong 1.0 and 1.1 are made with different Unity versions. Each needs its own pair.
donor_names=(donor-6000.0.50f1-il2cpp-arm64.apk donor-6000.0.50f1-mono-armv7.apk
    donor-6000.0.61f1-il2cpp-arm64.apk donor-6000.0.61f1-mono-armv7.apk)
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

asmpatch_source="$stage/asmpatch-source"
mkdir -- "$asmpatch_source"
cp -R -- "$upstream/tools/asmpatch/src" "$upstream/tools/asmpatch/asmpatch.csproj" "$asmpatch_source/"
# sed -i takes different arguments on Linux and macOS, so write a new file and swap it in.
edit_patch_list() {
    sed "$1" "$asmpatch_source/src/Patch.cs" > "$stage/Patch.cs.new"
    mv -f -- "$stage/Patch.cs.new" "$asmpatch_source/src/Patch.cs"
}
install -m 644 "$source_dir/SilksongShops.cs" "$asmpatch_source/src/Patches/SilksongShops.cs"
if ! grep -q 'new SilksongShops()' "$asmpatch_source/src/Patch.cs"; then
    edit_patch_list '/new HollowKnightAspect(), new HollowKnightRenderSize(), new HollowKnightText(),/s/$/ new SilksongShops(),/'
fi
grep -q 'new SilksongShops()' "$asmpatch_source/src/Patch.cs"
install -m 644 "$source_dir/SilksongNativeUi.cs" "$asmpatch_source/src/Patches/SilksongNativeUi.cs"
if ! grep -q 'new SilksongNativeUi()' "$asmpatch_source/src/Patch.cs"; then
    edit_patch_list '/new SilksongShops(),/s/$/ new SilksongNativeUi(),/'
fi
grep -q 'new SilksongNativeUi()' "$asmpatch_source/src/Patch.cs"
install -m 644 "$source_dir/QuickMapPatch.cs" "$asmpatch_source/src/Patches/SilksongQuickMapPatch.cs"
if ! grep -q 'new SilksongQuickMapPatch()' "$asmpatch_source/src/Patch.cs"; then
    edit_patch_list '/new SilksongNativeUi(),/s/$/ new SilksongQuickMapPatch(),/'
fi
grep -q 'new SilksongQuickMapPatch()' "$asmpatch_source/src/Patch.cs"
install -m 644 "$source_dir/SilksongSpeedPatch.cs" "$asmpatch_source/src/Patches/SilksongSpeedPatch.cs"
if ! grep -q 'new SilksongSpeedPatch()' "$asmpatch_source/src/Patch.cs"; then
    edit_patch_list '/new SilksongQuickMapPatch(),/s/$/ new SilksongSpeedPatch(),/'
fi
grep -q 'new SilksongSpeedPatch()' "$asmpatch_source/src/Patch.cs"
# Check the host patcher before publishing an ARM64 binary that cannot run on the build host.
source "$source_dir/speed-code.sh"
if ! "${DOTNET:-dotnet}" run --project "$asmpatch_source/asmpatch.csproj" -c Release -- --list > "$stage/patch-list" 2>&1; then
    cat "$stage/patch-list" >&2
    exit 1
fi
IFS=, read -r -a required_patches <<< "$SILKSONG_SPEED_PATCHES"
for patch in "${required_patches[@]}"; do
    if ! awk -v name="$patch" '$1 == name { found = 1 } END { exit !found }' "$stage/patch-list"; then
        printf 'PortMaster patcher is missing %s. Use the pinned, patched checkout in README.md.\n' "$patch" >&2
        exit 1
    fi
done
bash "$source_dir/build-speed.sh" "${SILKSONG_GAME_MANAGED:?Set the managed-alpha4 directory of an installed copy}" "$stage/speed-helper"
speed_helper="$stage/speed-helper/SilksongSpeed.dll"
bash "$source_dir/build-quick-map.sh" "${SILKSONG_UNITY_MANAGED:?Set the local Unity managed reference directory}" "$stage/map-helper"
map_helper="$stage/map-helper/SilksongQuickMap.dll"
"${DOTNET:-dotnet}" publish "$asmpatch_source/asmpatch.csproj" -c Release -r linux-arm64 --self-contained \
    -p:PublishSingleFile=true -p:IncludeAllContentForSelfExtract=true -p:PublishTrimmed=true \
    -p:DebugType=none -p:TrimmerRemoveSymbols=true -o "$stage/asmpatch"
asmpatch_bin="$stage/asmpatch/asmpatch"
test -s "$asmpatch_bin"

# AARCH64_CC can be several words, such as "zig cc -target aarch64-linux-gnu.2.28".
read -r -a aarch64_cc <<< "${AARCH64_CC:-aarch64-linux-gnu-gcc}"
"${aarch64_cc[@]}" -O2 -Wall -shared -fPIC -Wl,-soname,pace.so -o "$stage/pace.so" "$source_dir/pace.c" -ldl
# ua_host needs glibc 2.30. A pace.so that needs a newer one would stop the game on an older system.
if grep -aEq 'GLIBC_2\.(3[1-9]|[4-9][0-9])' "$stage/pace.so"; then
    printf 'pace.so needs a newer glibc than the game. Build it for glibc 2.30 or older (AARCH64_CC).\n' >&2
    exit 1
fi
test -s "${SILKSONG_LETTERBOX_HOST:-}"
"${aarch64_cc[@]}" -O2 -Wall -Wextra -o "$stage/loading-screen" "$source_dir/loading-screen.c" -ldl -lm
if grep -aEq 'GLIBC_2\.(3[1-9]|[4-9][0-9])' "$stage/loading-screen"; then
    printf 'loading-screen needs glibc 2.30 or older.\n' >&2
    exit 1
fi

bash "$pmu" port new silksong --config "$source_dir/port.toml" --out "$stage/port"
# The upstream template offers keep_installers, but this port always keeps originals.
python3 - "$stage/port/silksong/setup.txt" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
text, count = re.subn(
    r"(?m)^# keep_installers:[^\n]*\n#   by default the setup deletes them[^\n]*\nkeep_installers=[01]\n",
    "# Original archives and installers are kept after setup.\n",
    text,
)
if count != 1:
    raise RuntimeError("Unexpected keep_installers template in setup.txt")
path.write_text(text, encoding="utf-8")
PY
launcher="$stage/port/Hollow Knight - Silksong.sh"
install -m 755 "$source_dir/../Hollow Knight - Silksong.sh" "$launcher"
install -m 644 "$source_dir/setup-ui.sh" "$stage/port/silksong/setup/setup-ui.sh"
install -m 644 "$source_dir/upgrade.sh" "$stage/port/silksong/setup/upgrade.sh"
install -m 644 "$source_dir/upgrade-map.sh" "$stage/port/silksong/setup/upgrade-map.sh"
install -m 644 "$source_dir/speed-code.sh" "$stage/port/silksong/setup/speed-code.sh"
install -m 644 "$speed_helper" "$stage/port/silksong/setup/SilksongSpeed.dll"
install -m 644 "$map_helper" "$stage/port/silksong/setup/SilksongQuickMap.dll"
install -m 644 "$source_dir/memory.sh" "$stage/port/silksong/memory.sh"
install -m 644 "$source_dir/zram.sh" "$stage/port/silksong/zram.sh"
install -m 644 "$stage/pace.so" "$stage/port/silksong/pace.so"
install -m 755 "$stage/loading-screen" "$stage/port/silksong/loading-screen"
install -m 644 "$source_dir/loading-ui.sh" "$stage/port/silksong/loading-ui.sh"
patchscript="$stage/port/silksong/setup/patchscript"
# Rebuild the full-size map separately and leave setup tools for the launcher's final patch.
awk '
    /^free_mb\(\) \{/ {
        print "free_mb() { local out; out=$(df -Pm \"$GD\" 2>/dev/null) || { echo unknown; return 1; }; printf \"%s\\n\" \"$out\" | awk \"NR==2 {print \\$4}\"; }"
        freecheck++
        next
    }
    /^room\(\) \{/ {
        print "room() { local f; f=$(free_mb) || return 1; case \"$f\" in \"\"|*[!0-9]*) return 1;; esac; [ \"$f\" -gt \"$1\" ]; }"
        roomcheck++
        next
    }
    /^      room "\$need" \|\| fail "Unpacking / {
        unpackcheck=$0
        next
    }
    /^      rm -rf "\$W\/unpacked"; mkdir -p "\$W\/unpacked"$/ {
        print "      rm -rf -- \"$W/unpacked\" || fail \"Could not clear incomplete unpacking. Check the card.\""
        print unpackcheck
        print "      mkdir -p \"$W/unpacked\" || nowrite \"the unpacking folder\""
        unpackretry++
        next
    }
    # The per-entry move below replaces StreamingAssets only while its source
    # still exists. Deleting it here breaks retries after that move completed.
    $0 == "  rm -rf \"$GAMEDIR/Game_Data/StreamingAssets\"" {
        stream++
        next
    }
    # Read the entire short header so head cannot hit a closed grep pipe.
    /head -c 65536/ && /grep -aqE/ {
        sub(/grep -aqE/, "grep -acE")
        sub(/\|\| continue/, ">/dev/null || continue")
        headers++
    }
    # The configured budget includes the game data already unpacked on the card.
    # Subtract it at conversion time, as the upstream default estimate does.
    $0 == "  [ \"$SETUP_SPACE_MB\" -gt 0 ] && need=$SETUP_SPACE_MB" {
        print "  if [ \"$SETUP_SPACE_MB\" -gt 0 ]; then"
        print "    need=$((SETUP_SPACE_MB - have)); [ \"$need\" -lt 500 ] && need=500"
        print "  fi"
        budget++
        next
    }
    /^  pm_convert "\$D" --config/ {
        print "  source \"$S/upgrade-map.sh\" || fail \"Map setup is missing.\""
        print "  if [ ! -s \"$W/map-atlas.bundle\" ]; then"
        print "    silksong_prepare_map_atlas \"$W\" \"$D\" || fail \"Could not rebuild the map atlas.\""
        print "  fi"
        print
        print "  map_target=\"$D/StreamingAssets/aa/StandaloneLinux64/atlases_assets_assets/sprites/_atlases/hornet_map.spriteatlas.bundle\""
        print "  cp -- \"$W/map-atlas.bundle\" \"$map_target.next\" && mv -f -- \"$map_target.next\" \"$map_target\" || fail \"Could not install the map atlas.\""
        converted++
        next
    }
    # Preserve the original archives and unrelated files beside the game.
    index($0, "# the copy of the game the setup used up") == 1 { next }
    index($0, "top=${D#") == 1 { source_cleanup++; next }
    index($0, "/$top") && index($0, "rm -rf") { parent_cleanup++; next }
    index($0, "# archives and installers the setup unpacked") == 1 {
        archive_cleanup++; skipping_archives=1; next
    }
    skipping_archives {
        if ($0 == "done") skipping_archives=0
        next
    }
    # player.unity in port.toml is the player for 1.0.
    /^PV=/ {
        print
        print "[ \"$V\" != 6000.0.61f1 ] || PV=$V    # Silksong 1.1"
        player++
        next
    }
    /^touch "\$GAMEDIR\/\$READY"/ {
        # Game code from an earlier setup can be from the other game version. The launcher makes it again.
        print "rm -rf \"$GAMEDIR/.silksong-alpha4\" \"$GAMEDIR/managed-alpha3\" \"$GAMEDIR/data/external/il2cpp\""
        print "touch \"$GAMEDIR/.silksong-full-map-atlas\" || nowrite \"the map atlas mark\""
        seen++
    }
    /^rm -rf "\$W" "\$S" "\$DONOR_DIR"$/ {
        print "rm -rf \"$W\" \"$DONOR_DIR\""
        cleanup++
        next
    }
    { print }
    END { if (player != 1 || source_cleanup != 1 || parent_cleanup != 1 || archive_cleanup != 1 || skipping_archives || seen != 1 || converted != 1 || cleanup != 1 || budget != 1 || stream != 1 || headers != 2 || freecheck != 1 || roomcheck != 1 || unpackretry != 1 || unpackcheck == "") exit 1 }
' "$patchscript" > "$patchscript.new"
mv -- "$patchscript.new" "$patchscript"
bash -n "$launcher"
bash -n "$patchscript"
bash -n "$stage/port/silksong/setup/setup-ui.sh"
bash -n "$stage/port/silksong/setup/upgrade.sh"
bash -n "$stage/port/silksong/setup/upgrade-map.sh"
bash -n "$stage/port/silksong/setup/speed-code.sh"
bash "$pmu" port package "$stage/port" --out "$stage/package" --donors "$donors" --asmpatch-bin "$asmpatch_bin"
archive="$stage/package/silksong.zip"
# port package selects the ARM64 host independently of --ua-host.
python3 - "$archive" "$SILKSONG_LETTERBOX_HOST" <<'PY'
from pathlib import Path
import sys
from zipfile import ZipFile

archive, runtime = map(Path, sys.argv[1:])
updated = archive.with_suffix(".updated.zip")
with ZipFile(archive) as source, ZipFile(updated, "w") as out:
    entries = source.infolist()
    assert sum(entry.filename == "silksong/ua_host" for entry in entries) == 1
    for entry in entries:
        data = runtime.read_bytes() if entry.filename == "silksong/ua_host" else source.read(entry)
        if entry.filename == "silksong/README.md":
            import re
            data, count = re.subn(
                rb"(?m)^3[.] When it is done[^\r\n]*(?:\r?\n(?!\r?$)[^\r\n]*)*",
                b"3. When setup finishes, extracted game files may have been used up. Original archives and unrelated files are kept. Remove the installer manually if you need space.",
                data,
            )
            if count != 1:
                raise RuntimeError("Could not update the packaged setup instructions")
            data, count = re.subn(
                rb"(?ms)^2[.] Launch Hollow Knight - Silksong.*?(?=^3[.])",
                b"2. Launch Hollow Knight - Silksong from the Ports menu. The animated loading screen shows setup stages and available conversion counts. If SDL cannot start, PortMaster messages are used instead. Keep the handheld powered on.\r\n",
                data,
            )
            if count != 1:
                raise RuntimeError("Could not update the packaged loading instructions")
            data += b"""
## Save backups and setup

Back up ports/silksong/data/ before updating. Existing saves are copied to
save-backup/ and the previous copy is kept in save-backup-old/. Updating
existing saves or recovering an interrupted rotation requires flock. Fresh
installs and empty save folders do not require it.

The setup screen shows stages, elapsed time and available conversion counts.
For setup problems, include patchlog.txt from ports/silksong/. For game
problems, include log.txt from the same folder.

On R36S, Graphics Level defaults to Low. Original, Light and Low keep
backgrounds rendering every frame. Stable 30 FPS still needs device testing.
"""
        out.writestr(entry, data)
updated.replace(archive)
PY
unzip -p "$archive" silksong/ua_host | cmp - "$SILKSONG_LETTERBOX_HOST"
unzip -p "$archive" silksong/memory.sh | cmp - "$source_dir/memory.sh"
unzip -p "$archive" 'Hollow Knight - Silksong.sh' | cmp - "$launcher"
unzip -p "$archive" silksong/pace.so | cmp - "$stage/pace.so"
unzip -p "$archive" silksong/setup/SilksongQuickMap.dll | cmp - "$map_helper"
unzip -p "$archive" silksong/setup/SilksongSpeed.dll | cmp - "$speed_helper"
unzip -p "$archive" silksong/setup/speed-code.sh | cmp - "$source_dir/speed-code.sh"
unzip -p "$archive" silksong/loading-ui.sh | cmp - "$source_dir/loading-ui.sh"
unzip -p "$archive" silksong/loading-screen | cmp - "$stage/loading-screen"
unzip -p "$archive" silksong/setup/asmpatch | cmp - "$asmpatch_bin"
unzip -tq "$archive"
entries=$(unzip -Z1 "$archive")
for entry in 'Hollow Knight - Silksong.sh' 'silksong/setup/patchscript' 'silksong/setup/pmu' 'silksong/setup/setup-ui.sh' 'silksong/setup/upgrade.sh' 'silksong/setup/upgrade-map.sh' 'silksong/setup/asmpatch' 'silksong/setup/SilksongQuickMap.dll' 'silksong/zram.sh'; do
    if ! grep -Fxq -- "$entry" <<< "$entries"; then
        printf 'Missing required package entry: %s\n' "$entry" >&2
        exit 1
    fi
done
if grep -Eiq '(\.(obb|bundle|dat|log|pdb)$|(^|/)(\.setup_done|answers\.env|Restore_Points[0-9]*|batch|tests?|managed-(optimization|performance)|optimizations\.env|Assembly-CSharp[^/]*\.dll)($|/)|Silksong Test [0-9]+|benchmark|cheat|R36SMapCarousel|LaceEntry)' <<< "$entries"; then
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
verify_donor "${donor_names[2]}" lib/arm64-v8a/libunity.so lib/arm64-v8a/libmain.so
verify_donor "${donor_names[3]}" assets/bin/Data/Managed/UnityEngine.CoreModule.dll
apk_count=$(grep -Eic '\.apk$' <<< "$entries")
if [ "$apk_count" -ne "${#donor_names[@]}" ]; then
    printf 'Package contains unexpected APKs.\n' >&2
    exit 1
fi
mv -f -- "$archive" "$output/silksong.zip"
