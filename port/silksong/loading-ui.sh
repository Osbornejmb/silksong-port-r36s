# Shared loading display for installation and update stages. PortMaster remains the fallback.
silksong_loading_active=0
silksong_loading_pid=
silksong_loading_dir=

silksong_loading_status() {
    [ "${silksong_loading_active:-0}" = 1 ] && kill -0 "$silksong_loading_pid" 2>/dev/null || return 1
    printf '%s\n%s\n' "$1" "$2" > "$silksong_loading_dir/status.next" &&
        mv -f -- "$silksong_loading_dir/status.next" "$silksong_loading_dir/status"
}

silksong_loading_stop() {
    if [ -n "${silksong_loading_pid:-}" ]; then
        kill "$silksong_loading_pid" 2>/dev/null || true
        wait "$silksong_loading_pid" 2>/dev/null || true
    fi
    [ -z "${silksong_loading_dir:-}" ] || rm -rf -- "$silksong_loading_dir"
    silksong_loading_active=0
    silksong_loading_pid=
    silksong_loading_dir=
}

silksong_loading_start() {
    [ -f "$GAMEDIR/loading-screen" ] || return 1
    chmod +x "$GAMEDIR/loading-screen" 2>/dev/null || true
    silksong_loading_dir=$(mktemp -d "${TMPDIR:-/tmp}/silksong-loading.XXXXXXXX") || return 1
    printf '%s\n%s\n' 'PREPARING GAME FILES' 'CHECKING YOUR COPY' > "$silksong_loading_dir/status"
    "$GAMEDIR/loading-screen" "$silksong_loading_dir/status" > "$silksong_loading_dir/screen.log" 2>&1 &
    silksong_loading_pid=$!
    sleep 1
    if ! kill -0 "$silksong_loading_pid" 2>/dev/null; then
        cat "$silksong_loading_dir/screen.log" 2>/dev/null || true
        silksong_loading_stop
        return 1
    fi
    silksong_loading_active=1
}
