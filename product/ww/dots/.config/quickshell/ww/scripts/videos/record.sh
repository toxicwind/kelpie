#!/usr/bin/env bash

CONFIG_FILE="$HOME/.config/illogical-impulse/config.json"
JSON_PATH=".screenRecord.savePath"

CUSTOM_PATH=$(jq -r "$JSON_PATH" "$CONFIG_FILE" 2>/dev/null)

if [[ -n "$CUSTOM_PATH" && "$CUSTOM_PATH" != "null" ]]; then
    RECORDING_DIR="$CUSTOM_PATH"
else
    RECORDING_DIR="$HOME/Videos"
fi

getdate() {
    date '+%Y-%m-%d_%H.%M.%S'
}

getaudiooutput() {
    local sink
    sink=$(pactl get-default-sink 2>/dev/null)
    if [[ -n "$sink" ]]; then
        echo "${sink}.monitor"
    else
        pactl list sources 2>/dev/null | awk '/Name:/ {print $2}' | grep 'monitor' | head -n 1
    fi
}

getactivemonitor() {
    local mon
    mon=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null)
    if [[ -z "$mon" || "$mon" == "null" ]]; then
        mon=$(hyprctl monitors -j 2>/dev/null | jq -r '.[0].name' 2>/dev/null)
    fi
    echo "${mon:-DP-1}"
}

mkdir -p "$RECORDING_DIR"
cd "$RECORDING_DIR" || exit 1

ARGS=("$@")
MANUAL_REGION=""
SOUND_FLAG=0
FULLSCREEN_FLAG=0

for ((i=0;i<${#ARGS[@]};i++)); do
    if [[ "${ARGS[i]}" == "--region" ]]; then
        if (( i+1 < ${#ARGS[@]} )); then
            MANUAL_REGION="${ARGS[i+1]}"
        else
            notify-send "Recording cancelled" "No region specified for --region" -a 'Recorder' & disown
            exit 1
        fi
    elif [[ "${ARGS[i]}" == "--sound" ]]; then
        SOUND_FLAG=1
    elif [[ "${ARGS[i]}" == "--fullscreen" ]]; then
        FULLSCREEN_FLAG=1
    fi
done

if pgrep -x wf-recorder > /dev/null; then
    notify-send "Recording Stopped" "Video saved to $RECORDING_DIR" -a 'Recorder' &
    pkill -INT -x wf-recorder || pkill -x wf-recorder
else
    REC_FILE="./recording_$(getdate).mp4"
    MONITOR=$(getactivemonitor)
    
    if [[ $FULLSCREEN_FLAG -eq 1 ]]; then
        notify-send "Starting recording" "${REC_FILE#./} (Fullscreen: $MONITOR)" -a 'Recorder' & disown
        if [[ $SOUND_FLAG -eq 1 ]]; then
            AUDIO_SRC=$(getaudiooutput)
            if [[ -n "$AUDIO_SRC" ]]; then
                wf-recorder -o "$MONITOR" --pixel-format yuv420p -f "$REC_FILE" --audio="$AUDIO_SRC"
            else
                wf-recorder -o "$MONITOR" --pixel-format yuv420p -f "$REC_FILE"
            fi
        else
            wf-recorder -o "$MONITOR" --pixel-format yuv420p -f "$REC_FILE"
        fi
    else
        if [[ -n "$MANUAL_REGION" ]]; then
            region="$MANUAL_REGION"
        else
            if ! region="$(slurp 2>&1)"; then
                notify-send "Recording cancelled" "Selection was cancelled" -a 'Recorder' & disown
                exit 1
            fi
        fi

        notify-send "Starting recording" "${REC_FILE#./} (Region)" -a 'Recorder' & disown
        if [[ $SOUND_FLAG -eq 1 ]]; then
            AUDIO_SRC=$(getaudiooutput)
            if [[ -n "$AUDIO_SRC" ]]; then
                wf-recorder --pixel-format yuv420p -f "$REC_FILE" --geometry "$region" --audio="$AUDIO_SRC"
            else
                wf-recorder --pixel-format yuv420p -f "$REC_FILE" --geometry "$region"
            fi
        else
            wf-recorder --pixel-format yuv420p -f "$REC_FILE" --geometry "$region"
        fi
    fi
fi
