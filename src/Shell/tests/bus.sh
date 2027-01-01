#!/usr/bin/env bash
# The session's bus with the settings on it, for the tests of the shell that keep
# something. Sourced after common.sh.
# shellcheck disable=SC2154
# <jinx-settings>
start_settings() {
    settings=$1
    unset DBUS_SESSION_BUS_ADDRESS
    dbus-daemon --session --nofork --nopidfile --address="unix:path=$XDG_RUNTIME_DIR/bus" > "$work/said-bus" 2>&1 &
    wait_for '[ -S "$XDG_RUNTIME_DIR/bus" ]'
    mkdir -p "$work/kept"
    STATE_DIRECTORY=$work/kept "$settings" > "$work/said-settings" 2>&1 &
    wait_for '"$settings" read io.jinx.Shell wallpaper > "$work/said-first" 2>&1'
    # As it is where nobody has settings, for the colors that are looked for.
    "$settings" write io.jinx.Desktop appearance light
}
# <name> <value>: what the shell keeps is that.
kept() { wait_for "[ \"\$('$settings' read io.jinx.Shell $1 2> /dev/null)\" = '$2' ]"; }
