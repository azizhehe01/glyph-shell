#!/usr/bin/env bash

STATE_DIR="$HOME/.cache/glyph-shell"
STATE_FILE="$STATE_DIR/gamemode-enabled"
mkdir -p "$STATE_DIR"

if [ -f "$STATE_FILE" ]; then
    hyprctl reload
    rm -f "$STATE_FILE"
    notify-send -a "System" -i "input-gaming" "Gamemode deactivated" "Animations and blur are now enabled."
else
    hyprctl eval "activate_gamemode()"
    touch "$STATE_FILE"
    notify-send -a "System" -i "input-gaming" "Gamemode activated" "Animations and blur are now disabled."
fi
