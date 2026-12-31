#!/usr/bin/env bash
# Tries OMEN Space's keyboard lighting driver once, without installing anything.
# See docs/tickets/001-try-the-lighting-driver.md.
set -euo pipefail

# Tests point this at a scratch folder. It is empty in real use.
ROOT="${OMEN_ROOT:-}"

die() {
    echo "Stopped: $*" >&2
    exit 1
}

board="$(cat "$ROOT/sys/class/dmi/id/board_name")"
[[ "$board" == 88D1 ]] || die "this is for the OMEN 15-en1xxx (board 88D1), and this laptop is board $board."
[[ -n "$ROOT" || $EUID -eq 0 ]] || die "run it with sudo."

leds="$ROOT/sys/class/leds"
shopt -s nullglob
existing=("$leds"/hp::kbd_*backlight*)
[[ ${#existing[@]} -eq 0 ]] || die "the keyboard lights are already available, so the driver isn't needed."

profile() { cat "$ROOT/sys/firmware/acpi/platform_profile"; }
fan_speed() {
    local hwmon
    for hwmon in "$ROOT"/sys/class/hwmon/hwmon*; do
        [[ "$(cat "$hwmon/name")" != hp ]] || cat "$hwmon/fan1_input"
    done
}
profile_before="$(profile)"

COMMIT=c83921577d8cf6d828cbb48e8afc69dccf381c6b # OMEN Space v2.9.1
SOURCE_URL="https://raw.githubusercontent.com/omenspace/omen-space/$COMMIT/driver/hp-omen-extra.c"
SOURCE_SHA256="${OMEN_DRIVER_SHA256:-6f5b560407863ee656c5b4740081cf01b5f02c07c71730a5c67aee516bbda6ef}"

build="$(mktemp -d)"
loaded=
zones=()
cleanup() {
    trap '' INT TERM HUP
    if [[ -n "$loaded" ]]; then
        local i
        for i in "${!zones[@]}"; do
            cat "$build/saved-$i-colour" > "${zones[i]}/multi_intensity" || true
            cat "$build/saved-$i-brightness" > "${zones[i]}/brightness" || true
        done
        # The driver sends changes to the firmware a moment after they are written.
        sleep 1
        rmmod hp_omen_extra || echo "The driver didn't unload. Restart the laptop to clear it." >&2
    fi
    rm -rf "$build"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

echo "Downloading the driver..."
curl -fsSL "$SOURCE_URL" -o "$build/hp-omen-extra.c"
echo "$SOURCE_SHA256  $build/hp-omen-extra.c" | sha256sum --check --status || die "the downloaded driver has the wrong checksum."

echo "Building it for kernel $(uname -r)..."
echo "obj-m := hp-omen-extra.o" > "$build/Kbuild"
make -C "/lib/modules/$(uname -r)/build" M="$build" modules > "$build/log" 2>&1 || {
    cat "$build/log" >&2
    die "the driver didn't build."
}

modprobe led-class-multicolor
# Set first, so that Ctrl+C at the wrong moment can't leave the driver loaded.
loaded=yes
insmod "$build/hp-omen-extra.ko" || {
    loaded=
    die "the driver didn't load."
}

found=("$leds"/hp::kbd_*backlight*)
for i in "${!found[@]}"; do
    cat "${found[i]}/multi_intensity" > "$build/saved-$i-colour"
    cat "${found[i]}/brightness" > "$build/saved-$i-brightness"
done
zones=("${found[@]}")

echo "The driver says:"
dmesg | grep hp-omen-extra | tail -n 10 || true
[[ ${#zones[@]} -gt 0 ]] || die "the driver loaded but found no keyboard zones."

show() { # zone folder, colour name
    local channel values=()
    for channel in $(cat "$1/multi_index"); do
        if [[ "$channel" == "$2" ]]; then values+=(255); else values+=(0); fi
    done
    echo "${values[*]}" > "$1/multi_intensity"
    cat "$1/max_brightness" > "$1/brightness"
}

for zone in "${zones[@]}"; do
    name="${zone##*/}"
    echo "Now: ${name##*-}"
    for colour in red green blue; do
        show "$zone" "$colour"
        sleep 1
    done
    show "$zone" none
done

[[ "$(profile)" == "$profile_before" ]] || die "the power profile changed from $profile_before to $(profile)."
[[ -n "$(fan_speed)" ]] || die "the fan speed can't be read any more."
echo "Fans and power profile still work."
echo "Putting your colours back. If the keyboard stays dark, press its backlight key or restart the laptop."
