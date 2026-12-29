#!/bin/bash
# PORTMASTER: silksong.zip, Hollow Knight - Silksong.sh
if [ "${SILKSONG_ZRAM_WRAPPED:-0}" = 0 ] && ! awk 'NR > 1 { found=1 } END { exit !found }' /proc/swaps; then
  launcher=$(readlink -f "$0")
  zram_helper="$(dirname "$launcher")/silksong/zram.sh"
  if [ -r "$zram_helper" ]; then
    export SILKSONG_ZRAM_WRAPPED=1 SILKSONG_ZRAM_MIB=768
    exec sh "$zram_helper" bash "$launcher" "$@" > "$(dirname "$zram_helper")/zram.log" 2>&1
  fi
fi

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

source "$controlfolder/control.txt"
# spruceOS: its mod replaces pm_message with an echo to /dev/null, so the setup screen stays blank.
# Keep PortMaster's own pm_message (portmsg draws fine there) and put it back after the mod.
portmaster_pm_message=$(declare -f pm_message)
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
if [ "$CFW_NAME" = spruce ] && [ -x "$PM_MSG_BIN" ]; then
  eval "$portmaster_pm_message"
  # portmsg can miss a kill that arrives while it is still starting. PortMaster's pm_message_close
  # then waits on it forever, so the next message never shows. Give it 2 s, then force it.
  pm_message_close() {
    [ -n "$PM_MSG_PID" ] || return 0
    kill "$PM_MSG_PID" 2> /dev/null
    local tries=0
    while kill -0 "$PM_MSG_PID" 2> /dev/null && [ "$tries" -lt 10 ]; do
      sleep 0.2
      tries=$((tries + 1))
    done
    kill -9 "$PM_MSG_PID" 2> /dev/null
    wait "$PM_MSG_PID" 2> /dev/null
    PM_MSG_PID=""
  }
fi
get_controls

# Hollow Knight - Silksong on Unity's 64-bit (arm64) Android player, its own code run by Unity's Mono built for
# 64-bit ARM Linux (shipped with the port), natively by portmaster-unity's ua_host: for systems
# without a 32-bit userland, with no IL2CPP compile. On the first launch the setup builds the game
# from your copy in ports/silksong/gamedata/ (see README.md there). Made with `pmu port new`
# (mono-arm64 route).

GAMEDIR="$(dirname -- "$(readlink -f -- "$0")")/silksong"
cd "$GAMEDIR" || exit 1
mv -f "$GAMEDIR/log.txt" "$GAMEDIR/log.prev.txt" 2>/dev/null
> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
echo "Hollow Knight - Silksong: $CFW_NAME on $DEVICE_NAME ($DEVICE_ARCH), ${DISPLAY_WIDTH}x${DISPLAY_HEIGHT}, RAM $(awk '/MemTotal/{print int($2/1024)" MB"}' /proc/meminfo)"

# ua_host and the game are 64-bit ARM programs
if [ "$(uname -m)" != aarch64 ]; then
  pm_message "Hollow Knight - Silksong needs a 64-bit ARM (aarch64) system (this one: $(uname -m))."
  sleep 8
  pm_finish
  exit 1
fi

# Rockchip handhelds on vendor kernels (dArkOS, ArkOS): the video decoder's nodes are root-only while
# ports run as a user, and the port's libpmhwdec (pmhwdec/) needs them for the videos. They are opened to
# the video group for the game and put back exactly as they were when it ends (Knifethrower's fix;
# PortMaster's Moonlight opens the same nodes). Nothing changes where they are usable already.
pmhwdec_nodes=()
if [ -d "$GAMEDIR/pmhwdec" ]; then
  for n in /dev/vpu_service /dev/hevc_service; do
    { [ -e "$n" ] && ! { [ -r "$n" ] && [ -w "$n" ]; }; } || continue
    o=$(stat -c '%u:%g:%a' "$n") || continue
    $ESUDO chgrp video "$n" && $ESUDO chmod 660 "$n" && pmhwdec_nodes+=("$n:$o") && echo "$n: opened to the video group (was $o)"
  done
fi
pmhwdec_restore() {
  local e n o
  for e in "${pmhwdec_nodes[@]}"; do
    n=${e%%:*}; o=${e#*:}
    $ESUDO chown "${o%:*}" "$n"; $ESUDO chmod "${o##*:}" "$n"; echo "$n: put back ($o)"
  done
  pmhwdec_nodes=()
}
silksong_loading_stop() { :; }
trap 'silksong_loading_stop; pmhwdec_restore; pm_message_end' EXIT
if [ -r "$GAMEDIR/loading-ui.sh" ]; then
  source "$GAMEDIR/loading-ui.sh"
  if [ ! -f "$GAMEDIR/.setup_done" ] || [ -d "$GAMEDIR/setup" ]; then
    silksong_loading_start || true
  fi
fi

# ---- first launch: Silksong offline setup
if [ ! -f "$GAMEDIR/.setup_done" ]; then
  if [ -r "$GAMEDIR/setup/setup-ui.sh" ]; then
    source "$GAMEDIR/setup/setup-ui.sh"
    silksong_setup_battery
    silksong_setup_run && setup_ready=1
  else
    silksong_loading_stop
    pm_message "Silksong setup files are missing. Extract the port ZIP again."
  fi
  if [ "${setup_ready:-0}" != 1 ]; then
    if declare -F silksong_loading_status >/dev/null; then
      silksong_loading_status 'SETUP PAUSED' 'CHECK PATCHLOG.TXT AND LOG.TXT' || true
    fi
    sleep 8
    pm_finish
    exit 1
  fi
fi
# ---- a setup folder beside existing saves means a new release was just extracted: copy the saves
# before anything changes. save-backup/ is the newest copy, save-backup-old/ the one before it.
silksong_backup_saves() (
  # Empty save folders can exist before the game has created any saves.
  local folder file has_saves=0
  for folder in "$GAMEDIR/data/external"/*/; do
    [ -d "$folder" ] || continue
    [ "$(basename "$folder")" != il2cpp ] || continue
    file=$(find "$folder" -type f -print -quit) || return 1
    if [ -n "$file" ]; then
      has_saves=1
      break
    fi
  done
  if [ "$has_saves" = 0 ] && [ ! -d "$GAMEDIR/.save-rotation" ]; then
    touch "$GAMEDIR/setup/.saves-copied" || return 1
    return 0
  fi
  # Serialize rotation across launches. The kernel releases the lock on exit.
  command -v flock >/dev/null 2>&1 || { echo "Save backup needs the flock command."; return 1; }
  exec 9> "$GAMEDIR/.save-backup.lock" || return 1
  flock -n 9 || { echo "Another launch is backing up saves."; return 1; }
  if [ -f "$GAMEDIR/setup/.saves-copied" ] && [ ! -d "$GAMEDIR/.save-rotation" ]; then
    return 0
  fi
  local saves="$GAMEDIR/data/external" new="$GAMEDIR/save-backup.new" folder found=0
  local current="$GAMEDIR/save-backup" previous="$GAMEDIR/save-backup-old"
  local rotation="$GAMEDIR/.save-rotation" marker="$GAMEDIR/setup/.saves-copied"
  # Finish or roll back a rotation interrupted between directory renames.
  if [ -d "$rotation" ]; then
    if [ -d "$current" ] && [ ! -e "$new" ]; then
      touch "$marker" || return 1
      sync
      rm -rf -- "$rotation" || return 1
      return 0
    fi
    if [ ! -d "$current" ] && [ -d "$previous" ]; then
      mv -T -- "$previous" "$current" || return 1
    fi
    if [ -d "$rotation/previous" ]; then
      [ -d "$current" ] && [ ! -e "$previous" ] || return 1
      mv -T -- "$rotation/previous" "$previous" || return 1
    fi
    sync
    rmdir -- "$rotation" || return 1
  fi
  rm -rf -- "$new" || return 1
  for folder in "$saves"/*/; do
    [ -d "$folder" ] || continue
    [ "$(basename "$folder")" != il2cpp ] || continue
    mkdir -p -- "$new" && cp -R -- "${folder%/}" "$new/" || return 1
    found=1
  done
  if [ "$found" = 0 ]; then
    touch "$marker" || return 1
    return 0
  fi
  sync
  mkdir -- "$rotation" || return 1
  sync
  if [ -d "$current" ] && [ -d "$previous" ]; then
    mv -T -- "$previous" "$rotation/previous" || return 1
    sync
  fi
  if [ -d "$current" ]; then
    mv -T -- "$current" "$previous" || return 1
    sync
  fi
  mv -T -- "$new" "$current" || return 1
  sync
  touch "$marker" || return 1
  sync
  rm -rf -- "$rotation" || return 1
  echo "saves copied to save-backup"
)
if [ -d "$GAMEDIR/setup" ] && { [ ! -f "$GAMEDIR/setup/.saves-copied" ] || [ -d "$GAMEDIR/.save-rotation" ]; }; then
  if declare -F silksong_loading_status >/dev/null; then
    silksong_loading_status 'BACKING UP SAVES' 'PRESERVING EXISTING SAVES' || true
  fi
  if ! silksong_backup_saves; then
    silksong_loading_stop
    if ! command -v flock >/dev/null 2>&1; then
      pm_message "Updating existing saves requires the flock command on this firmware. Your saves are unchanged."
    else
      pm_message "Silksong could not back up your saves. Close other launches and check log.txt and free space."
    fi
    sleep 8
    pm_finish
    exit 1
  fi
fi
if [ ! -f "$GAMEDIR/.silksong-alpha4" ] ||
   [ ! -s "$GAMEDIR/managed-alpha4/Assembly-CSharp.dll" ] ||
   [ ! -s "$GAMEDIR/managed-alpha4/SilksongQuickMap.dll" ]; then
  if [ ! -r "$GAMEDIR/setup/upgrade.sh" ]; then
    silksong_loading_stop
    pm_message "Silksong update files are missing. Extract the port ZIP again."
    sleep 8
    pm_finish
    exit 1
  fi
  rm -f -- /tmp/silksong-update-error
  if ! declare -F silksong_loading_status >/dev/null || ! silksong_loading_status 'UPDATING QUICK MAP' 'PREPARING MAP FILES'; then
    silksong_loading_stop
    pm_message "Preparing the Silksong quick-map update."
  fi
  if ! source "$GAMEDIR/setup/upgrade.sh" || ! silksong_upgrade_alpha4; then
    silksong_loading_stop
    reason=$(cat /tmp/silksong-update-error 2>/dev/null)
    sleep 2   # a message replaced while it is still starting can hang PortMaster
    pm_message "Silksong could not update. ${reason:-Check log.txt.}"
    sleep 8
    pm_finish
    exit 1
  fi
  [ "${silksong_loading_active:-0}" = 1 ] || pm_message_end
fi
# Refresh the quick-map helper when installing over an already patched game.
map_helper="$GAMEDIR/setup/SilksongQuickMap.dll"
installed_helper="$GAMEDIR/managed-alpha4/SilksongQuickMap.dll"
if [ -s "$map_helper" ] && ! cmp -s "$map_helper" "$installed_helper"; then
  if ! cp -- "$map_helper" "$installed_helper.next" || ! mv -f -- "$installed_helper.next" "$installed_helper"; then
    silksong_loading_stop
    pm_message "Silksong could not update the quick-map helper. Check free space and try again."
    sleep 8
    pm_finish
    exit 1
  fi
fi
export UA_MONO64_MANAGED="$GAMEDIR/managed-alpha4"
# the game's options (port.env), and the setup's answers that apply when the game runs
[ -f "$GAMEDIR/port.env" ] && source "$GAMEDIR/port.env"
[ -f "$GAMEDIR/answers.env" ] && source "$GAMEDIR/answers.env"
# The R36S has a separate profile. Other handhelds retain the shared PR defaults.
case "${DEVICE_NAME:-}" in
  R36S*|R36s*|r36s*)
    export SILKSONG_R36S=1
    # Keep periodic FPS and hitch totals without taking per-frame process snapshots.
    export UA_HITCH_CAUSES="${UA_HITCH_CAUSES:-0}"
    export UA_PACE="${SILKSONG_R36S_PACE:-0}" ;;
  *) export SILKSONG_R36S=0 ;;
esac
# A new release: make the faster copy of the game code from it. The game also runs without one.
speed_failed=0
if [ -s "$GAMEDIR/setup/SilksongSpeed.dll" ] && [ -r "$GAMEDIR/setup/speed-code.sh" ]; then
  if [ "${SILKSONG_SPEED:-1}" != 0 ]; then
    source "$GAMEDIR/setup/speed-code.sh"
    silksong_speed_code || { speed_failed=1; echo "The game runs without the faster code."; }
  else
    # The previous release's copy must not be selected if speed is enabled later.
    rm -rf -- "$GAMEDIR/managed-speed" || { echo "Could not remove the old faster code."; exit 1; }
  fi
fi

# ---- the game is set up: what a setup cut off right after it marked the game set up left behind,
# and the setup files a release unzipped over the set-up game brings again, are not needed to play
for d in setup donor gamedata/.setup; do
  [ "$d" != setup ] || [ "$speed_failed" = 0 ] || continue
  [ -d "$GAMEDIR/$d" ] && rm -rf "${GAMEDIR:?}/$d" && echo "removed $d: the setup's, not needed to play"
done
# Only remove work folders whose owning update process has exited.
# Older folders have no PID, so leave them untouched.
for d in "$GAMEDIR"/.native-ui.*; do
  [ -d "$d" ] || continue
  name=${d##*/}
  if [[ $name =~ ^\.native-ui\.([0-9]+)\.[[:alnum:]]+$ ]]; then
    owner=${BASH_REMATCH[1]}
    if ! kill -0 "$owner" 2>/dev/null; then
      if [ -d "$d/incomplete-managed" ] && [ ! -d "$GAMEDIR/managed-alpha4" ]; then
      mv -T -- "$d/incomplete-managed" "$GAMEDIR/managed-alpha4" || continue
    fi
    rm -rf -- "$d" && echo "removed $name: left by an unfinished update"
    fi
  fi
done
silksong_loading_stop
pm_message_end

# the built-in pad reaches the game as an Android gamepad (ua_host: SDL GameController ->
# KeyEvent and MotionEvent)
export SDL_GAMECONTROLLERCONFIG="${SDL_GAMECONTROLLERCONFIG:-$sdl_controllerconfig}"
# audio: SDL's own choice (a 64-bit program reaches the system's sound server or ALSA itself)
export UA_FPS=${UA_FPS:-10}                     # a line of frame statistics every 10 s in log.txt
# the faster copy of the game code (SILKSONG_SPEED=0 in port.env: the normal one)
if [ "$speed_failed" = 0 ] && [ "${SILKSONG_SPEED:-1}" != 0 ] && [ -s "$GAMEDIR/managed-speed/SilksongSpeed.dll" ]; then
  export UA_MONO64_MANAGED="$GAMEDIR/managed-speed"
fi
# ua_host's layers that leave the picture and the play as they are (docs/runtime.md; port.env or the
# environment wins, an empty value turns one off): the methods a run compiled, compiled at the next launch
# over the title and the first load; dynamic geometry in ranges of one buffer; Unity's GLES buffer pool in
# O(1) lists (its own player versions); the main thread waiting for the last present at its frame's end
if [ -z "${UA_JIT_WARM+x}" ]; then
  export UA_JIT_WARM=1
  if [ "$SILKSONG_R36S" = 1 ]; then
    export UA_JIT_WARM_STARTUP_SEC="${UA_JIT_WARM_STARTUP_SEC:-25}"
    export UA_JIT_WARM_MS="${UA_JIT_WARM_MS:-2}"
  fi
fi
[ -n "${UA_GL_ARENA+x}" ] || export UA_GL_ARENA=1
[ -n "${UA_GLES_POOL+x}" ] || export UA_GLES_POOL=1
[ -n "${UA_PRESENT_SYNC+x}" ] || export UA_PRESENT_SYNC=end
if [ "$SILKSONG_R36S" = 1 ]; then
  # Avoid driver uploads when the arena has already fenced off the old reads.
  [ -n "${UA_GL_ARENA_SUBDATA+x}" ] || export UA_GL_ARENA_SUBDATA=1
  # Reuse the driver's linked binaries with source fallback on a cache miss.
  [ -n "${UA_GL_PROGCACHE+x}" ] || export UA_GL_PROGCACHE=1
  [ -n "${UA_GL_PROGCACHE_MB+x}" ] || export UA_GL_PROGCACHE_MB=32
  [ -n "${UA_GL_PROGCACHE_QUEUE+x}" ] || export UA_GL_PROGCACHE_QUEUE=1048576
fi
# memory settings that suit the game, only while it runs (SILKSONG_MEMORY=0 in port.env: none of this)
if [ -r "$GAMEDIR/memory.sh" ]; then
  if ! command -v flock >/dev/null 2>&1; then
    echo "Memory tuning skipped: flock is unavailable."
  else
    # Memory settings are shared across launches. Keep the lock through the EXIT cleanup.
    exec 8> /tmp/silksong-memory-launch.lock || exit 1
    if ! flock -n 8; then
      pm_message "Silksong is already running. Close the other launch first."
      sleep 3
      pm_finish
      exit 1
    fi
    if [ "${SILKSONG_MEMORY:-1}" != 0 ]; then
      trap '$ESUDO sh "$GAMEDIR/memory.sh" stop; pmhwdec_restore; pm_message_end' EXIT
      $ESUDO env SILKSONG_ZRAM_WRAPPED="${SILKSONG_ZRAM_WRAPPED:-0}" \
        SILKSONG_R36S="$SILKSONG_R36S" \
        SILKSONG_SD_READ_AHEAD_KB="${SILKSONG_SD_READ_AHEAD_KB:-32}" sh "$GAMEDIR/memory.sh" start
      # Unity's memory in blocks of 256 KB instead of 1 MB: more of them become empty and go back to the system
      if [ -z "${UA_BOOT_CONFIG+x}" ]; then
        UA_BOOT_CONFIG=
        for kind in main thread gfx-main gfx-thread; do
          UA_BOOT_CONFIG="$UA_BOOT_CONFIG memorysetup-$kind-allocator-block-size=262144"
        done
        export UA_BOOT_CONFIG
      fi
    fi
  fi
fi
# handhelds without analog sticks whose pad mapping still names a left stick: where PortMaster says there are
# none (device_info.txt: ANALOG_STICKS=0), auto means a pad without sticks
if [ "${ANALOG_STICKS:-2}" = 0 ]; then
  case "${UA_DPAD_STICK:-}" in auto|auto,both) export UA_DPAD_STICK=${UA_DPAD_STICK/auto/1} ;; esac
fi
# a Wwise game: ua_host's own Wwise player plays the banks the setup converted (set UA_WWISE_DATA= empty for none)
[ -d "$GAMEDIR/wwise" ] && export UA_WWISE_DATA="${UA_WWISE_DATA-$GAMEDIR/wwise}"
# an FMOD Studio game: ua_host's own FMOD player plays the banks the setup converted (set UA_FMOD_DATA= empty for none)
[ -d "$GAMEDIR/fmod" ] && export UA_FMOD_DATA="${UA_FMOD_DATA-$GAMEDIR/fmod}"
chmod +x "$GAMEDIR/ua_host"
[ -f "$GAMEDIR/pmhwdec/pmhwdec-cedard" ] && chmod +x "$GAMEDIR/pmhwdec/pmhwdec-cedard"   # libpmhwdec's Allwinner decoder, where the port ships it

# The exit helper prints per-button traces. Sequential writes from it and Unity
# contend for the SD-backed game log during combat.
if [ "$SILKSONG_R36S" = 1 ] && [ "${SILKSONG_INPUT_LOG:-0}" = 0 ]; then
  $GPTOKEYB2 "ua_host" -c "$GAMEDIR/silksong.ini" 8>&- >/dev/null 2>&1 &
else
  $GPTOKEYB2 "ua_host" -c "$GAMEDIR/silksong.ini" 8>&- &
fi
pm_platform_helper "$GAMEDIR/ua_host"

# pace.so shows every picture for UA_PACE refreshes of the screen: 2 is 30 pictures a second, evenly spaced. It needs
# the game itself to be free to run faster. It also fixes a memory leak in Unity. UA_PACE=1: only the leak fix, and the
# frame rate stays the game's own. UA_PACE=0 in port.env: none of this.
run_silksong_host() (
  if [ "${UA_PACE:-2}" != 0 ] && [ -r "$GAMEDIR/pace.so" ]; then
    export LD_PRELOAD="$GAMEDIR/pace.so"
  fi
  exec ./ua_host "$GAMEDIR"
)
if [ "${UA_PACE:-2}" != 0 ] && [ -r "$GAMEDIR/pace.so" ]; then
  export UA_PACE="${UA_PACE:-2}"
  if [ "$UA_PACE" != 1 ]; then
    export UA_FRAME_RATE=60
    # one job thread leaves the other cores to the game
    [ -n "${UA_UNITY_ARGS+x}" ] || export UA_UNITY_ARGS="-job-worker-count 1"
  fi
fi
game_status=0
run_silksong_host || game_status=$?
# The host returns 79 when the present thread fails during initialization.
if [ "$game_status" = 79 ] && [ -n "${UA_PRESENT_THREAD:-}" ] && [ "$UA_PRESENT_THREAD" != 0 ]; then
  echo "Threaded presentation could not start. Retrying with synchronous presentation."
  game_status=0
  UA_PRESENT_THREAD=0 run_silksong_host || game_status=$?
fi
echo "game exited ($game_status)"

pm_finish
exit "$game_status"
