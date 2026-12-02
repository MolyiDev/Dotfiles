#!/bin/bash

### Config ###

# NUT device name (the [section] in /etc/nut/ups.conf). Second arg "toggle"
# flips line <-> battery view. Polls upsd over localhost.
# This UPS reports no battery.charge, so on mains we show battery voltage with
# a charged/charging cue, and during an outage we estimate % from voltage.
UPS="${UPS:-ups@localhost}"
ACTION="$1"
STATE="/tmp/polybar-ups.mode"

# 24V pack thresholds. Float ~27V = charged, higher = still bulk-charging.
# Outage gauge maps EMPTY..FULL volts under load to 0..100%.
FLOAT_V=27.8
EMPTY_V=22.0
FULL_V=26.5

### Toggle ###

# No hover in polybar, so left-click flips line <-> battery view and signals
# every instance (one per monitor) to redraw now.
if [ "$ACTION" = "toggle" ]; then
    MODE=line
    [ -r "$STATE" ] && read -r MODE <"$STATE"
    if [ "$MODE" = "batt" ]; then echo line >"$STATE"; else echo batt >"$STATE"; fi
    pkill -USR1 -f "ups.sh$" 2>/dev/null
    exit 0
fi

### Loop ###

trap 'true' USR1 # wakes the sleep so a click redraws at once

while true; do
    MODE=line
    [ -r "$STATE" ] && read -r MODE <"$STATE"

    # One query, parse the keys we need.
    DUMP=$(upsc "$UPS" 2>/dev/null)
    STATUS=$(printf '%s\n' "$DUMP" | awk -F': ' '/^ups.status:/{print $2}')
    INV=$(printf '%s\n' "$DUMP" | awk -F': ' '/^input.voltage:/{printf "%.0f",$2}')
    BATV=$(printf '%s\n' "$DUMP" | awk -F': ' '/^battery.voltage:/{printf "%.1f",$2}')

    if [ -z "$STATUS" ]; then
        # Driver/server not up yet, or no data.
        printf '%%{F#595959}󰂑 N/A%%{F-}\n'
        sleep 5 &
        wait $!
        continue
    fi

    case " $STATUS " in
    *" OB "* | *" LB "*) ONBATT=1 ;;
    *) ONBATT=0 ;;
    esac

    if [ "$ONBATT" = 1 ]; then
        # Outage: battery is the source, so voltage is a real fuel gauge.
        PCT=$(awk -v v="${BATV:-0}" -v e="$EMPTY_V" -v f="$FULL_V" \
            'BEGIN{p=(v-e)/(f-e)*100; if(p<0)p=0; if(p>100)p=100; printf "%.0f",p}')
        printf '%%{F#ff0000}󰂃 %s%%{F-}%%\n' "$PCT"
    elif [ "$MODE" = "batt" ]; then
        # On mains: float = charged, higher = still topping off.
        if awk -v v="${BATV:-0}" -v t="$FLOAT_V" 'BEGIN{exit !(v>=t)}'; then
            printf '󰂄 %sV\n' "${BATV:-?}" # charging
        else
            printf '󰁹 %sV\n' "${BATV:-?}" # charged
        fi
    else
        printf '󱐋 %sV\n' "${INV:-?}" # line voltage
    fi

    sleep 5 &
    wait $!
done
