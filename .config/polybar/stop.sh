#!/usr/bin/env bash

# Stops polybar and everything its module scripts started.
#
# Killing the scripts by name is not enough: pactl, grep and sleep do not carry the script's path,
# and pactl ignores SIGPIPE, so the one mic.sh starts outlives both polybar and mic.sh. polybar runs
# each module script as the leader of its own process group, so the whole group goes instead.
# Anything left behind that still holds polybar's bspwm socket freezes all input once bspwm's
# buffer to it fills (see closefds.sh).

# Kill any polybar instances that are already running, and wait until they are gone first. A
# polybar that is still stopping starts a module script again when one is killed under it, and
# then waits on that script forever.
killall -q polybar
while pgrep -u "$UID" -x polybar >/dev/null; do sleep 1; done

# Then whatever the module scripts left running: nothing after a clean stop, all of it after
# SIGKILL (toggle.sh) or a crash. Our own group is skipped, since toggle.sh lives in scripts/.
OWN=$(ps -o pgid= -p $$)
LEADERS=$(pgrep -u "$UID" -f "$HOME/.config/polybar/scripts/" |
    xargs -r ps -o pid=,pgid= -p |
    awk -v own="$OWN" '$1 == $2 && $2 != own { print $1 }')

for LEADER in $LEADERS; do
    kill -- "-$LEADER" 2>/dev/null
done
