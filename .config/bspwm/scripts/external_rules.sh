#! /bin/sh

# Per-window rules that a static `bspc rule` cannot express, because the answer
# depends on what is on screen at the moment the window is mapped.
#
# bspwm forks this and select()s the pipe alongside its own socket, so it stays
# responsive while this runs and bspc calls from here are answered normally.
# It still runs for EVERY window, so anything that is not a match returns before
# spawning a single subprocess.

wid=$1
class=$2

case "$class" in
robloxstudiobeta.exe | vinegar) ;;
*) exit 0 ;;
esac

MONITOR=HDMI-0
MARKER="/tmp/bspwm-studio-target-$(id -u)"

wtype=""
wwidth=""
if [ "$class" = "robloxstudiobeta.exe" ]; then
	wtype=$(timeout 1 xprop -id "$wid" _NET_WM_WINDOW_TYPE 2>/dev/null)
	wgeom=$(timeout 1 xdotool getwindowgeometry --shell "$wid" 2>/dev/null)
	wwidth=$(printf '%s\n' "$wgeom" | sed -n 's/^WIDTH=//p')
	wheight=$(printf '%s\n' "$wgeom" | sed -n 's/^HEIGHT=//p')

	# Studio's built-in plugin dock widgets (the curve and audio editors nobody
	# opened) map as 100x100 always-on-top dialogs transient to the main window,
	# and Wine paints them as black squares that sit over the place. Unmap them.
	# Two discriminators keep a real panel safe: an editor actually opened is far
	# bigger than 150px, and the main window is NORMAL rather than DIALOG, so it
	# can never match even during its 100x100 moment before the first resize.
	case "$wtype" in
	*_NET_WM_WINDOW_TYPE_DIALOG*)
		if [ "${wwidth:-9999}" -le 150 ] && [ "${wheight:-9999}" -le 150 ]; then
			printf 'hidden=on\n'
			exit 0
		fi
		;;
	esac

	# Every other transient window belongs beside the window it was raised from:
	# "Save changes to X?" is useless on a desktop away from the place it is
	# asking about. Reading the parent's desktop beats any bookkeeping of our
	# own, because it is bspwm's own answer and cannot go stale.
	parent=$(timeout 1 xprop -id "$wid" WM_TRANSIENT_FOR 2>/dev/null | grep -oE '0x[0-9a-fA-F]+')
	if [ -n "$parent" ]; then
		pdesk=$(timeout 1 bspc query -D -n "$parent" 2>/dev/null)
		if [ -n "$pdesk" ]; then
			# focus=on: a modal is asking a question and should take the keys.
			printf 'desktop=%s follow=off focus=on\n' "$pdesk"
			exit 0
		fi
	fi
fi

# Roblox Studio opens onto the focused desktop, so it lands beside a terminal or
# the browser and is tiled against it. The swapchain is then recreated once per
# resize while the split settles, which is what leaves the window black. A
# desktop of its own on the primary output means one window, one tile, no fight.

# Studio maps several helper windows besides its real one. Keying on the process
# keeps them all on that process's desktop instead of letting each one claim the
# next empty desktop and scatter the set.
pid=$(timeout 1 xprop -id "$wid" _NET_WM_PID 2>/dev/null | grep -oE '[0-9]+$')
cache="/tmp/bspwm-studio-desk-$(id -u)-${pid:-none}"

desk=""
if [ -n "$pid" ] && [ -r "$cache" ]; then
	desk=$(cat "$cache" 2>/dev/null)
	# An id cached under a recycled pid may name a desktop that is gone.
	timeout 1 bspc query -D -d "$desk" >/dev/null 2>&1 || desk=""
fi

# Cache lost (cleared /tmp, restarted bspwm) but this process already has a
# window placed: ask where that one went rather than opening a second desktop
# for the same Studio. Costs one xprop per managed window, and only here.
if [ -z "$desk" ] && [ -n "$pid" ]; then
	# bspc prints ids as padded hex while bspwm hands us a decimal wid. Skipping
	# ourselves matters: this window is not placed yet, so reading its desktop
	# would hand back whatever is focused, which is the thing being avoided.
	widhex=$(printf '0x%08X' "$wid" 2>/dev/null)
	for node in $(timeout 2 bspc query -N -n .window 2>/dev/null); do
		[ "$node" = "$widhex" ] && continue
		npid=$(timeout 1 xprop -id "$node" _NET_WM_PID 2>/dev/null | grep -oE '[0-9]+$')
		[ "$npid" = "$pid" ] || continue
		# Anchor on the place window only. A stray dialog of the same process may
		# itself be sitting somewhere odd, and following it would spread the
		# mistake rather than correct it.
		case "$(timeout 1 xprop -id "$node" _NET_WM_WINDOW_TYPE 2>/dev/null)" in
		*_NET_WM_WINDOW_TYPE_NORMAL*) ;;
		*) continue ;;
		esac
		desk=$(timeout 1 bspc query -D -n "$node" 2>/dev/null)
		[ -n "$desk" ] && break
	done
fi

# A launch in flight: vinegar picks the desktop, and the Studio it spawns is a
# different process, so it joins through this marker rather than claiming a
# second empty desktop and leaving the launcher stranded on its own.
if [ -z "$desk" ] && [ -r "$MARKER" ] && [ -z "$(find "$MARKER" -mmin +2 2>/dev/null)" ]; then
	desk=$(cat "$MARKER" 2>/dev/null)
	timeout 1 bspc query -D -d "$desk" >/dev/null 2>&1 || desk=""
	# The real Studio window is the last one that needs the marker. Dropping it
	# here is what lets a second Studio take a desktop of its own rather than
	# stacking onto the first, which is the whole point of several windows.
	case "$wtype" in
	*_NET_WM_WINDOW_TYPE_NORMAL*) [ "${wwidth:-0}" -gt 400 ] && rm -f "$MARKER" ;;
	esac
fi

if [ -z "$desk" ]; then
	# Ids, not names: both monitors number their desktops 1-10, and bspwm
	# rejects the MONITOR:name form, so a name alone would be ambiguous.
	desk=$(timeout 1 bspc query -D -m "$MONITOR" -d .\!occupied 2>/dev/null | head -n1)
	[ -n "$desk" ] && printf '%s' "$desk" > "$MARKER" 2>/dev/null
fi

# Every desktop taken: say nothing and let bspwm place it as it normally would.
[ -n "$desk" ] || exit 0

[ -n "$pid" ] && printf '%s' "$desk" > "$cache" 2>/dev/null

# follow=off so opening Studio never pulls the view off what is being worked on,
# focus=off so it does not take the keyboard from under it either.
printf 'desktop=%s follow=off focus=off\n' "$desk"
