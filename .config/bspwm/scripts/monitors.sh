#! /bin/sh

# Lays out HDMI-0 next to DP-0, then starts polybar.
#
# At login the HDMI link to the Acer flaps for a while (disconnected, or connected with no modes),
# so a one-shot xrandr against it fails and is never retried. Poll until it lists its mode and the
# mode sticks, up to ~2 min; with no HDMI-0 by then, carry on with DP-0 alone.

hdmi_ready() {
    xrandr | sed -n '/^HDMI-0 connected/,/^[^ ]/p' | grep -q '^ *1920x1080 '
}

hdmi_active() {
    xrandr | grep -q '^HDMI-0 connected .*1920x1080+'
}

tries=0
while [ "$tries" -lt 240 ]; do
    if hdmi_ready; then
        # Split so a failure on one output can't drop --primary on the other
        xrandr --output HDMI-0 --primary --mode 1920x1080
        xrandr --output DP-0 --mode 1360x768 --left-of HDMI-0
        hdmi_active && break
    fi
    tries=$((tries + 1))
    sleep 0.5
done

hdmi_active && bspc monitor HDMI-0 -d 1 2 3 4 5 6 7 8 9 10

# After the layout, so it gets a bar on every output
~/.config/polybar/launch.sh
