#!/bin/bash

SCREENSHOT_DIR="$HOME/Pictures/Screenshots"
mkdir -p "$SCREENSHOT_DIR"

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")
FILE="$SCREENSHOT_DIR/screenshot_$TIMESTAMP.png"
FREEZE_FLAG="/tmp/glyph_freeze_dismiss"
PID_FILE="/tmp/glyph_screenshot_pid"
SHELL_DIR="$HOME/.config/quickshell/DesktopWidgetsApp"

MODE="full"
DELAY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --full)
            MODE="full"
            shift
            ;;
        --area)
            MODE="area"
            shift
            ;;
        --delay)
            DELAY="${2:-5}"
            shift 2
            ;;
        *)
            shift
            ;;
    esac
done

# Jika ada countdown sebelumnya yang masih jalan dan user pencet lagi -> batalkan
if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    rm -f "$PID_FILE"
    if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
        kill "$OLD_PID" 2>/dev/null
        qs -p "$SHELL_DIR" ipc call screenshot hide >/dev/null 2>&1 &
        exit 0
    fi
fi

# Sinyal ke Quickshell agar modal (emoji, clipboard, launcher) TIDAK auto-close
touch "$FREEZE_FLAG"

cleanup() {
    rm -f "$FREEZE_FLAG"
    if [ -f "$PID_FILE" ] && [ "$(cat "$PID_FILE" 2>/dev/null)" = "$$" ]; then
        rm -f "$PID_FILE"
    fi
}
trap cleanup EXIT

REGION=""
if [ "$MODE" = "area" ]; then
    REGION=$(slurp)
    if [ -z "$REGION" ]; then
        exit 0
    fi
fi

if [ "$DELAY" -gt 0 ] 2>/dev/null; then
    echo "$$" > "$PID_FILE"
    MODE_LABEL="FULL"
    [ "$MODE" = "area" ] && MODE_LABEL="AREA"

    REM="$DELAY"
    while [ "$REM" -gt 0 ]; do
        if [ ! -f "$PID_FILE" ] || [ "$(cat "$PID_FILE" 2>/dev/null)" != "$$" ]; then
            qs -p "$SHELL_DIR" ipc call screenshot hide >/dev/null 2>&1 &
            exit 0
        fi
        qs -p "$SHELL_DIR" ipc call screenshot countdown "$REM" "$DELAY" "$MODE_LABEL" >/dev/null 2>&1 &
        sleep 1
        REM=$((REM - 1))
    done

    if [ ! -f "$PID_FILE" ] || [ "$(cat "$PID_FILE" 2>/dev/null)" != "$$" ]; then
        qs -p "$SHELL_DIR" ipc call screenshot hide >/dev/null 2>&1 &
        exit 0
    fi

    rm -f "$PID_FILE"
    qs -p "$SHELL_DIR" ipc call screenshot hide >/dev/null 2>&1
    # Tunggu animasi notch slide-up selesai agar tidak ikut terfoto
    sleep 0.28
fi

if [ "$MODE" = "full" ]; then
    grim "$FILE"
    wl-copy < "$FILE"
    notify-send "Screenshot" "Full screen saved & copied"
elif [ "$MODE" = "area" ]; then
    grim -g "$REGION" "$FILE"
    wl-copy < "$FILE"
    notify-send "Screenshot" "Area saved & copied"
fi
