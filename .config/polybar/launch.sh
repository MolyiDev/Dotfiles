#!/usr/bin/env bash

# Stop polybar and its module scripts if they are already running.
~/.config/polybar/stop.sh

# Check if we have multiple monitors and launch polybar.
if type "xrandr"; then
    for m in $(xrandr --query | grep " connected" | cut -d" " -f1); do
        MONITOR=$m polybar --reload main &
    done
else
    polybar --reload main &
fi
