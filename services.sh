#!/usr/bin/env bash
set -euo pipefail
trap 'echo -e "\n[x] Error on line $LINENO: $BASH_COMMAND" >&2' ERR

SYSTEM_SRC="$HOME/.config/systemd/system"
USER_SRC="$HOME/.config/systemd/user"
SYSTEM_DEST="/etc/systemd/system"

say() { printf "\033[1;32m[*]\033[0m %s\n" "$*"; }

# System Services
if [ -d "$SYSTEM_SRC" ]; then
    say "Processing SYSTEM services from $SYSTEM_SRC..."

    # Enable services
    find "$SYSTEM_SRC" -type f \( -name "*.service" -o -name "*.target" -o -name "*.timer" \) | while read file_path; do
        file_name=$(basename "$file_path")
        dest_path="$SYSTEM_DEST/$file_name"

        # Delete
        if [ -f "$dest_path" ] || [ -L "$dest_path" ]; then
            if [[ "$file_name" == *.service || "$file_name" == *.timer ]]; then
                say "Disabling old system $file_name..."
                sudo systemctl disable "$file_name" 2>/dev/null || true
            fi

            say "Removing existing $file_name from destination..."
            sudo rm -f "$dest_path"
        fi

        # Copy
        say "Copying $file_name to $SYSTEM_DEST..."
        sudo cp "$file_path" "$dest_path"

        # Ownership
        sudo chown root:root "$dest_path"
        sudo chmod 644 "$dest_path"

        # Enable
        if [[ "$file_name" == *.service || "$file_name" == *.timer ]]; then
            say "Enabling $file_name..."
            sudo systemctl enable "$file_name"
        fi
    done
else
    say "WARNING: Service directory $SYSTEM_SRC not found. Skipping services."
fi

say "Reloading daemons..."
sudo systemctl daemon-reload
systemctl --user daemon-reload

# User Services
if [ -d "$USER_SRC" ]; then
    say "Processing USER services from $USER_SRC..."

    # Enable services
    find "$USER_SRC" -maxdepth 1 \( -name "*.service" -o -name "*.timer" \) | while read file_path; do
        file_name=$(basename "$file_path")
        # Timer-driven units have no [Install]
        grep -q '^\[Install\]' "$file_path" || continue

        # Enable
        say "Enabling $file_name..."
        systemctl --user disable "$file_name" 2>/dev/null || true
        systemctl --user enable "$file_name"
    done
else
    say "WARNING: Service directory $USER_SRC not found. Skipping services."
fi

# UPS (NUT) Setup
if command -v upsc >/dev/null 2>&1; then
    say "Configuring NUT for the UPS..."

    # Driver config for the Lyonn CTB-1500AP (Megatec/Q1 over USB).
    sudo tee /etc/nut/ups.conf >/dev/null <<'EOF'
[ups]
    driver = nutdrv_qx
    port = auto
    vendorid = 0665
    productid = 5161
    desc = "Lyonn CTB-1500AP"
EOF

    # Local standalone mode.
    echo "MODE=standalone" | sudo tee /etc/nut/nut.conf >/dev/null

    # upsmon login and shutdown rule on low battery (added once).
    if ! sudo grep -q '^\[upsmon\]' /etc/nut/upsd.users 2>/dev/null; then
        say "Adding upsmon login and shutdown rule..."
        NUTPASS=$(head -c 24 /dev/urandom | base64 | tr -d '+/=\n' | cut -c1-24)
        printf '\n[upsmon]\n    password = %s\n    upsmon primary\n' "$NUTPASS" \
            | sudo tee -a /etc/nut/upsd.users >/dev/null
        sudo sed -i '/^MONITOR ups@localhost/d' /etc/nut/upsmon.conf
        printf '\nMONITOR ups@localhost 1 upsmon %s primary\nMINSUPPLIES 1\nSHUTDOWNCMD "/usr/bin/systemctl poweroff --force"\n' "$NUTPASS" \
            | sudo tee -a /etc/nut/upsmon.conf >/dev/null
    fi

    # Enforce the forced poweroff even on an install that predates it. A plain
    # "systemctl poweroff" waits up to 90s per hung app; the battery can die
    # mid-shutdown and corrupt the disk. One --force kills apps immediately but
    # still unmounts/remounts read-only, so the filesystem stays intact.
    sudo sed -i 's|^SHUTDOWNCMD .*|SHUTDOWNCMD "/usr/bin/systemctl poweroff --force"|' /etc/nut/upsmon.conf

    # Generate the per-device driver unit from ups.conf, then enable the boot
    # chain. nut.target is the key: it pulls server, monitor and the driver,
    # and is itself wanted by multi-user.target so the whole stack starts at boot.
    say "Enabling NUT services..."
    sudo systemctl restart nut-driver-enumerator.service || true
    sudo systemctl enable nut.target nut-driver-enumerator.path nut-server.service nut-monitor.service
else
    say "NUT not installed, skipping UPS setup."
fi

# Ly (login manager)
LY_CONF="/etc/ly/config.ini"
if [ -f "$LY_CONF" ]; then
    say "Configuring ly..."

    # Personal settings over the package default.
    ly_set() { sudo sed -i "s|^$1 = .*|$1 = $2|" "$LY_CONF"; }
    ly_set animation gameoflife
    ly_set bigclock en
    ly_set bigclock_seconds true

    # Ly on tty2 replaces its getty; disable any other display manager.
    say "Enabling ly on tty2..."
    sudo systemctl disable display-manager.service 2>/dev/null || true
    sudo systemctl disable getty@tty2.service 2>/dev/null || true
    sudo systemctl enable ly@tty2.service
else
    say "ly not installed, skipping login manager setup."
fi
