#!/usr/bin/env bash
set -euo pipefail

case ${1-} in
    set)
        [[ $# == 3 && ( $2 == 1 || $2 == 0 ) && ( $3 == 1 || $3 == 0 ) ]] || exit 2
        (( $2 || $3 )) || exit 2
        mic=$2 pc=$3
        ;;
    status|toggle-pc) (( $# == 1 )) || exit 2 ;;
    *) exit 2 ;;
esac

has_node() {
    [[ $nodes == *"node.name = \"$1\""* ]]
}

read_state() {
    default=$(pactl get-default-source)
    nodes=$(pw-cli ls Node)
    pc=0 mic=1
    if [[ $default == desktop_mic ]] && has_node desktop_mic; then
        pc=1
        if ! has_node desktop_mic_voice; then mic=0; fi
    fi
}

if [[ $1 == status ]]; then
    read_state
    printf 'mic=%s pc=%s\n' "$mic" "$pc"
    exit 0
fi

# Serialize toggles and updates to the saved source without a separate lock file.
dir="${XDG_RUNTIME_DIR:?}/desktop-mic"
prev=$dir/prev-source
umask 077
mkdir -p "$dir"
exec 9<"$dir"
flock 9
if [[ $1 == toggle-pc ]]; then
    read_state
    pc=$((1 - pc))
    if (( !pc )); then mic=1; fi
fi

wait_for() {
    local end=$(( ${EPOCHREALTIME/./} + 2000000 ))
    until "$@"; do
        if (( ${EPOCHREALTIME/./} >= end )); then
            printf 'desktop-mic: timed out waiting for %s\n' "$*" >&2
            return 1
        fi
        sleep 0.02
    done
}

source_exists() {
    pactl list short sources | awk -v name="$1" '$2 == name { found=1 } END { exit !found }'
}

default_is() {
    [[ $(pactl get-default-source) == "$1" ]]
}

owned_units() {
    systemctl --user list-units --all --plain --no-legend 'desktop-mic-*.service' |
        awk '$1 ~ /^desktop-mic-(node|pc|voice)\.service$/ { print $1 }'
}

removed() {
    local sources units
    sources=$(pactl list short sources) || return 1
    units=$(owned_units) || return 1
    [[ -z $units ]] && awk '$2 == "desktop_mic" { exit 1 }' <<<"$sources"
}

restore() {
    local saved='' units
    local -a services
    if [[ -s $prev ]]; then saved=$(<"$prev"); fi
    units=$(owned_units) || return 1
    if [[ -n $units ]]; then
        mapfile -t services <<<"$units"
        systemctl --user stop "${services[@]}" || return 1
    fi
    wait_for removed || return 1
    if [[ -n $saved && $saved != desktop_mic ]] && source_exists "$saved"; then
        pactl set-default-source "$saved" || return 1
        wait_for default_is "$saved" || return 1
    fi
    rm -f -- "$prev"
}

if (( !pc )); then
    restore
    exit 0
fi

rollback() {
    trap - EXIT
    trap '' HUP INT TERM
    restore || printf 'desktop-mic: rollback failed\n' >&2
    exit 1
}
trap rollback EXIT
trap 'exit 1' HUP INT TERM

nodes=$(pw-cli ls Node)
default=$(pactl get-default-source)
# An abandoned prev-source without any surviving units belongs to a past session.
if [[ ! -s $prev ]] || ! systemctl --user is-active --quiet desktop-mic-{node,pc,voice}; then
    [[ -n $default && $default != desktop_mic ]]
    printf '%s\n' "$default" > "$prev"
fi
saved=$(<"$prev")
[[ -n $saved && $saved != desktop_mic ]]

ensure_unit() {
    local unit=desktop-mic-$1 node=$2
    shift 2
    if systemctl --user is-active --quiet "$unit"; then
        if has_node "$node"; then return 0; fi
        systemctl --user stop "$unit"
    fi
    systemd-run --user --quiet --collect --unit="$unit" --service-type=exec -- "$@"
}

ensure_unit node desktop_mic pw-cli -m create-node adapter '{
    factory.name=support.null-audio-sink object.linger=false
    node.name=desktop_mic node.description="Desktop audio"
    media.class=Audio/Source/Virtual audio.position=[ FL FR ]
    monitor.passthrough=true
    adapter.auto-port-config={ mode=dsp monitor=true position=preserve }
}'
wait_for source_exists desktop_mic

# Leave capture policy to WirePlumber. Never let playback fall back to speakers.
loopback() {
    local part=$1
    shift
    ensure_unit "$part" "desktop_mic_$part" pw-loopback -c 2 -m '[ FL FR ]' \
        -o "node.name=desktop_mic_${part}_out node.autoconnect=false adapter.auto-port-config={ mode=dsp position=preserve }" \
        "$@"
}

loopback pc -i 'node.name=desktop_mic_pc stream.capture.sink=true'
parts=(pc)
if (( mic )); then
    source_exists "$saved"
    loopback voice -C "$saved" -i 'node.name=desktop_mic_voice node.dont-fallback=true node.dont-move=true'
    parts+=(voice)
elif systemctl --user is-active --quiet desktop-mic-voice; then
    systemctl --user stop desktop-mic-voice
fi

# A virtual source is not a playback sink. Match its input ports by channel
# and reconnect surviving streams if the mixer was recreated.
declare -A inputs outputs connected
ports_ready() {
    local graph port peer current='' part channel
    local -A captures=()
    graph=$(pw-link -iol) || return 1
    inputs=() outputs=() connected=()
    while read -r port peer; do
        case $port in
            desktop_mic:playback_*|desktop_mic:input_*) inputs[${port##*_}]=$port ;;
            desktop_mic_*_out:*) outputs["${port%%:*}_${port##*_}"]=$port ;;
            '|->')
                if [[ $peer == desktop_mic:* ]]; then connected[$current]=$peer; fi
                continue ;;
            '|<-')
                case $current in
                    desktop_mic_pc:*) [[ $peer == *:monitor_* ]] && captures[pc]=1 ;;
                    desktop_mic_voice:*) [[ $peer == "$saved:"* ]] && captures[voice]=1 ;;
                esac
                continue ;;
        esac
        current=$port
    done <<<"$graph"
    for part in "${parts[@]}"; do
        [[ -v captures[$part] ]] || return 1
        for channel in FL FR; do
            [[ -n ${inputs[$channel]-} && -n ${outputs[desktop_mic_${part}_out_$channel]-} ]] || return 1
        done
    done
}

wait_for ports_ready
for part in "${parts[@]}"; do
    for channel in FL FR; do
        out=${outputs[desktop_mic_${part}_out_$channel]}
        if [[ ${connected[$out]-} != "${inputs[$channel]}" ]]; then
            pw-link "$out" "${inputs[$channel]}"
        fi
    done
done
if ! default_is desktop_mic; then
    pactl set-default-source desktop_mic
    wait_for default_is desktop_mic
fi
trap - EXIT
