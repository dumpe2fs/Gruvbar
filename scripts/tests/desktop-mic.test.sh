#!/usr/bin/env bash
set -euo pipefail

mic="$(dirname -- "${BASH_SOURCE[0]}")/../desktop-mic.sh"
prev="${XDG_RUNTIME_DIR:?}/desktop-mic/prev-source"
current=test_status_default

expect() {
    if [[ $1 != "$2" ]]; then
        printf 'expected <%s>, got <%s>\n' "$2" "$1" >&2
        return 1
    fi
}

units() {
    systemctl --user list-units --all --plain --no-legend 'desktop-mic-*'
}

clean() {
    local services sources
    services=$(units) || return 1
    sources=$(pactl list short sources) || return 1
    [[ -z $services && ! -e $prev ]] &&
        awk '$2 == "desktop_mic" { exit 1 }' <<<"$sources"
}

cleanup() {
    local rc=$?
    trap - EXIT
    trap '' HUP INT TERM
    set +e
    "$mic" set 1 0 || rc=1
    if ! clean; then
        rc=1
        systemctl --user stop desktop-mic-{node,pc,voice}.service
    fi
    if [[ $(pactl get-default-sink) != "$sink" ]]; then
        pactl set-default-sink "$sink" || rc=1
    fi
    if [[ $(pactl get-default-source) != "$source" ]]; then
        pactl set-default-source "$source" || rc=1
    fi
    expect "$(pactl get-default-source)" "$source" || rc=1
    expect "$(pactl get-default-sink)" "$sink" || rc=1
    clean || rc=1
    if (( rc )); then printf 'FAIL %s\n' "$current" >&2; fi
    exit "$rc"
}

# Match the two ends of the same link, even when other streams are present.
linked() {
    pw-link -l | awk -v from="$1" -v to="$2" '
        $1 == "|->" { if (index(port,from)==1 && index($2,to)==1) found=1; next }
        $1 == "|<-" { if (index(port,to)==1 && index($2,from)==1) found=1; next }
        { port=$1 }
        END { exit !found }'
}

test_status_default() {
    local status
    status=$("$mic" status)
    expect "$status" 'mic=1 pc=0'
    ! systemctl --user is-active --quiet desktop-mic-node
}

test_pc_only() {
    "$mic" set 0 1
    expect "$(pactl get-default-source)" desktop_mic
    systemctl --user is-active --quiet desktop-mic-node
    systemctl --user is-active --quiet desktop-mic-pc
    if systemctl --user is-active --quiet desktop-mic-voice; then return 1; fi
    expect "$("$mic" status)" 'mic=0 pc=1'
    linked desktop_mic_pc_out: desktop_mic:
    linked "$sink:monitor_" desktop_mic_pc:
}

check_mix() {
    local part
    for part in node pc voice; do
        systemctl --user is-active --quiet "desktop-mic-$part"
    done
    expect "$("$mic" status)" 'mic=1 pc=1'
    linked desktop_mic_pc_out: desktop_mic:
    linked desktop_mic_voice_out: desktop_mic:
    linked "$source:" desktop_mic_voice:
}

test_mix() {
    "$mic" set 1 1
    check_mix
}

test_back_to_mic() {
    "$mic" set 1 0
    clean
    expect "$(pactl get-default-source)" "$source"
}

test_forbidden() {
    local rc=0
    "$mic" set 0 0 || rc=$?
    expect "$rc" 2
    clean
    expect "$(pactl get-default-source)" "$source"
    expect "$("$mic" status)" 'mic=1 pc=0'
}

test_idempotent_on() {
    "$mic" set 0 1
    "$mic" set 0 1
    expect "$(<"$prev")" "$source"
    expect "$("$mic" status)" 'mic=0 pc=1'
    "$mic" set 1 0
}

test_toggle() {
    "$mic" toggle-pc
    expect "$("$mic" status)" 'mic=1 pc=1'
    "$mic" toggle-pc
    expect "$("$mic" status)" 'mic=1 pc=0'
    "$mic" set 0 1
    "$mic" toggle-pc
    expect "$("$mic" status)" 'mic=1 pc=0'
    clean
}

test_reconcile_stale() {
    printf '%s\n' nonexistent.source > "$prev"
    "$mic" set 1 1
    expect "$(<"$prev")" "$source"
    systemctl --user stop desktop-mic-node
    "$mic" set 1 1
    check_mix
    "$mic" set 1 0
}

test_restore_missing_prev() {
    "$mic" set 0 1
    printf '%s\n' nonexistent.source > "$prev"
    "$mic" set 1 0
    clean
    if [[ $(pactl get-default-source) != "$source" ]]; then
        pactl set-default-source "$source"
    fi
}

test_follows_default_sink() {
    local other
    other=$(pactl list short sinks | awk -v sink="$sink" '$2 != sink && !other { other=$2 } END { print other }')
    if [[ -z $other ]]; then
        result=SKIP
        return
    fi
    "$mic" set 0 1
    pactl set-default-sink "$other"
    sleep 1
    linked "$other:monitor_" desktop_mic_pc:
    pactl set-default-sink "$sink"
    "$mic" set 1 0
}

test_timing() {
    local start
    start=$(date +%s%3N)
    "$mic" set 1 1
    elapsed=$(( $(date +%s%3N) - start ))
    check_mix
    if (( elapsed > 1500 )); then
        printf 'timing set 1 1: %s ms\n' "$elapsed"
        return 1
    fi
}

trap 'printf "FAIL %s\n" "$current" >&2' EXIT
test_status_default
source=$(pactl get-default-source)
sink=$(pactl get-default-sink)
clean
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
printf 'PASS %s\n' "$current"
for current in test_pc_only test_mix test_back_to_mic test_forbidden \
    test_idempotent_on test_toggle test_reconcile_stale test_restore_missing_prev \
    test_follows_default_sink test_timing; do
    result=PASS
    "$current"
    printf '%s %s\n' "$result" "$current"
done
current=cleanup
printf 'timing set 1 1: %s ms\n' "$elapsed"
