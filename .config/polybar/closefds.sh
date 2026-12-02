#!/usr/bin/env bash

# Runs a command without the descriptors polybar leaks into everything it starts.
#
# polybar opens its bspwm socket without close-on-exec, so every module script, every child of one
# and every app opened from a click holds a copy. A copy that outlives polybar is a reader nobody
# drains: once bspwm's buffer to it fills (~212 KB, about an hour of events) bspwm blocks on the
# write and every click and key on the desktop dies with it. pactl ignores SIGPIPE and never goes
# away on its own, and pavucontrol or a browser opened from the bar just stay open. So anything the
# bar starts that can outlive a moment goes through here.

for FD in /proc/$BASHPID/fd/*; do
    FD=${FD##*/}
    if ((FD > 2)); then eval "exec $FD>&-"; fi
done

exec "$@"
