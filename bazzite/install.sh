#!/usr/bin/env bash
# Installs or updates OMEN Space on Bazzite: sudo ./install.sh
# Removes it, with its settings:             sudo ./install.sh --uninstall
set -euo pipefail

# Tests point this at a scratch folder. It is empty in real use.
ROOT="${OMEN_ROOT:-}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

extensions="$ROOT/var/lib/extensions"
extension="$extensions/omen-space"
service="$ROOT/etc/systemd/system/omen-space-driver.service"
tray="$ROOT/etc/xdg/autostart/omenspace-tray.desktop"
settings="$ROOT/etc/omen-space"

die() {
    echo "Stopped: $*" >&2
    exit 1
}

# The extension has to be off before its files change: replacing them underneath a live overlay is undefined.
turn_off() {
    systemctl stop omen-space-driver.service omen-space-daemon.service 2> /dev/null || true
    rmmod hp_omen_extra 2> /dev/null || true
    pkill -x 'omen-(gui|tray|overlay)' || true
    systemd-sysext unmerge
    rm -rf "$extension"
}

# Services that read their configuration from /usr don't notice an extension coming or going.
tell_the_system() {
    systemctl daemon-reload
    systemctl reload dbus.service
    # The menu entry starts the app through the user's own D-Bus, which would otherwise not know it until the next login.
    [[ -z "${SUDO_USER:-}" ]] || systemctl --user --machine "$SUDO_USER@" reload dbus.service || true
    systemctl try-restart polkit.service
    udevadm control --reload
}

install_it() {
    [[ -d "$here/usr" ]] || die "run install.sh from the unpacked archive."
    turn_off

    mkdir -p "$extension" "$settings"
    cp -r "$here/usr" "$extension/"
    # Everything an extension shows in /usr keeps its own SELinux label, so give each file the one it would have there.
    if [[ -n "$ROOT" || -e /sys/fs/selinux/enforce ]]; then
        setfiles -r "$extension" /etc/selinux/targeted/contexts/files/file_contexts "$extension"
    fi
    systemctl enable systemd-sysext.service
    systemctl restart systemd-sysext.service

    install -m 644 "$here/omen-space-driver.service" "$service"
    cat > "$tray" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=OMEN SPACE Tray
Comment=OMEN Space in the system tray
Exec=/usr/bin/omen-tray
Icon=omenspace
Terminal=false
DESKTOP
    systemd-sysusers omen-space.conf
    tell_the_system

    echo "Building the lighting driver. This can take a minute..."
    systemctl enable omen-space-driver.service
    if systemctl restart omen-space-driver.service; then
        echo "OMEN Space is installed. Open OMEN SPACE from the application menu."
    else
        echo "OMEN Space is installed, but without keyboard lighting. The reason is in: journalctl -b -u omen-space-driver"
    fi
}

uninstall_it() {
    systemctl disable omen-space-driver.service 2> /dev/null || true
    turn_off
    rmdir --ignore-fail-on-non-empty "$extensions"
    # Brings back any other extensions.
    systemctl restart systemd-sysext.service
    rm -rf "$service" "$tray" "$settings" "$ROOT/var/lib/omen-space-daemon" "$ROOT/var/lib/omen-space-driver"
    groupdel omen-hw 2> /dev/null || true
    tell_the_system
    echo "OMEN Space is removed."
}

[[ -n "$ROOT" || $EUID -eq 0 ]] || die "run it with sudo."
case "${1:-}" in
    "") install_it ;;
    --uninstall) uninstall_it ;;
    *) die "unknown option $1. Use --uninstall, or no option to install." ;;
esac
