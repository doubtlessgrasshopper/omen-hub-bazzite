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
hwdb="$ROOT/etc/udev/hwdb.bin"
# What uninstalling needs to know about the time before the first install.
package="$ROOT/var/lib/omen-space-package"

die() {
    echo "Stopped: $*" >&2
    exit 1
}

# The extension has to be off before its files change: replacing them underneath a live overlay is undefined.
turn_off() {
    # The app and its tray icon wake the service whenever they need it, so they have to go first.
    pkill -x 'omen-(gui|tray|overlay)' || true
    systemctl stop omen-space-driver.service omen-space-daemon.service 2> /dev/null || true
    rmmod hp_omen_extra 2> /dev/null || true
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

    if [[ ! -d "$package" ]]; then
        mkdir -p "$package"
        systemctl is-enabled --quiet systemd-sysext.service || touch "$package/turned-on-extensions"
        [[ -e "$hwdb" ]] || touch "$package/no-keyboard-table"
    fi

    # Everything that can fail easily, such as a full disk, happens before the old version is touched.
    local new="$package/new"
    rm -rf "$new"
    mkdir -p "$new"
    cp -r "$here/usr" "$new/"
    # Everything an extension shows in /usr keeps its own SELinux label, so give each file the one it would have there.
    if [[ -n "$ROOT" || -e /sys/fs/selinux/enforce ]]; then
        setfiles -r "$new" /etc/selinux/targeted/contexts/files/file_contexts "$new"
    fi

    turn_off
    mkdir -p "$extensions" "$settings"
    mv "$new" "$extension"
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
    local lighting=yes
    systemctl restart omen-space-driver.service || lighting=
    systemctl start omen-space-daemon.service ||
        die "OMEN Space's service didn't start. The reason is in: journalctl -b -u omen-space-daemon"
    if [[ -n "$lighting" ]]; then
        echo "OMEN Space is installed. Open OMEN SPACE from the application menu."
    else
        echo "OMEN Space is installed, but without keyboard lighting. The reason is in: journalctl -b -u omen-space-driver"
    fi
}

uninstall_it() {
    systemctl disable omen-space-driver.service 2> /dev/null || true
    turn_off
    if [[ -d "$extensions" ]]; then
        rmdir --ignore-fail-on-non-empty "$extensions"
    fi
    # Brings back any other extensions.
    systemctl restart systemd-sysext.service
    if [[ -e "$package/turned-on-extensions" && ! -d "$extensions" ]]; then
        systemctl disable systemd-sysext.service
    fi

    # OMEN Space adds its key fixes to the system's keyboard table.
    rm -f "$ROOT/etc/udev/hwdb.d/90-hp-keyboard-fixes.hwdb"
    if [[ -e "$package/no-keyboard-table" ]]; then
        rm -f "$hwdb"
    elif [[ -e "$hwdb" ]]; then
        systemd-hwdb update
    fi

    rm -rf "$service" "$tray" "$settings" "$package" "$ROOT/var/lib/omen-space-daemon" "$ROOT/var/lib/omen-space-driver"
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
