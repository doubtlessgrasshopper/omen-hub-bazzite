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
find_zones() { zones=("$leds"/hp::kbd_*backlight*); }
find_zones
[[ ${#zones[@]} -eq 0 ]] || die "the keyboard lights are already available, so the driver isn't needed."

profile() { cat "$ROOT/sys/firmware/acpi/platform_profile"; }
readable_fans() {
    local fan
    for fan in "$ROOT"/sys/class/hwmon/hwmon*/fan*_input; do
        ! cat "$fan" > /dev/null 2>&1 || echo "$fan"
    done
}
profile_before="$(profile)"
fans_before="$(readable_fans)"

COMMIT=c83921577d8cf6d828cbb48e8afc69dccf381c6b # OMEN Space v2.9.1
SOURCE_URL="https://raw.githubusercontent.com/omenspace/omen-space/$COMMIT/driver/hp-omen-extra.c"
SOURCE_SHA256=6f5b560407863ee656c5b4740081cf01b5f02c07c71730a5c67aee516bbda6ef
# Tests can't use the real driver, so they bring their own checksum.
[[ -z "$ROOT" ]] || SOURCE_SHA256="$OMEN_DRIVER_SHA256"

build="$(mktemp -d)"
loaded=
saved=()

show() { # zone folder, colour in the zone's own channel order, brightness
    echo "$2" > "$1/multi_intensity" && echo "$3" > "$1/brightness"
}

put_back() {
    local zone i ok=yes
    # The driver drops colours written while every zone is off, so send them with the lights on first.
    for i in "${!saved[@]}"; do
        zone="${saved[i]}"
        show "$zone" "$(cat "$build/$i-colour")" "$(cat "$zone/max_brightness")" || ok=
    done
    # The driver passes changes to the firmware a moment after they are written.
    sleep 0.5
    for i in "${!saved[@]}"; do
        cat "$build/$i-brightness" > "${saved[i]}/brightness" || ok=
    done
    sleep 0.5
    [[ -n "$ok" ]] || echo "Not every colour could be put back. Restart the laptop to reset them." >&2
    if rmmod hp_omen_extra; then
        loaded=
    else
        echo "The driver didn't unload. Restart the laptop to clear it." >&2
        ok=
    fi
    echo "The driver's messages:"
    dmesg | grep -E 'hp[-_]omen[-_]extra' | tail -n 15 || true
    [[ -n "$ok" ]]
}

cleanup() {
    local status=$?
    trap '' INT TERM HUP
    if [[ -n "$loaded" ]]; then
        put_back || [[ $status -ne 0 ]] || status=1
    fi
    rm -rf "$build"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

echo "Downloading the driver..."
curl -fsSL "$SOURCE_URL" -o "$build/hp-omen-extra.c"
echo "$SOURCE_SHA256  $build/hp-omen-extra.c" | sha256sum --check --status || die "the downloaded driver has the wrong checksum."

# While the driver unloads, Linux switches each zone off, and the driver could still pass that on to the firmware and
# overwrite the colours just put back. Marking it suspended first stops that.
sed -i 's/^\tfor (i = 0; i < rgb->registered; i++)$/\trgb->suspended = true;\n&/' "$build/hp-omen-extra.c"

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
    dmesg | grep -E 'hp[-_]omen[-_]extra' | tail -n 15 >&2 || true
    die "the driver didn't load."
}

find_zones
[[ ${#zones[@]} -gt 0 ]] || die "the driver loaded but found no keyboard zones."
for i in "${!zones[@]}"; do
    cat "${zones[i]}/multi_intensity" > "$build/$i-colour"
    cat "${zones[i]}/brightness" > "$build/$i-brightness"
    # Only zones listed here are put back, so list one once its state is safely stored.
    saved+=("${zones[i]}")
done

in_channel_order() { # zone folder, colour name
    local channel values=()
    for channel in $(cat "$1/multi_index"); do
        if [[ "$channel" == "$2" ]]; then values+=(255); else values+=(0); fi
    done
    echo "${values[*]}"
}

for zone in "${zones[@]}"; do
    name="${zone##*/}"
    echo "Now: ${name##*-}"
    for colour in red green blue none; do
        show "$zone" "$(in_channel_order "$zone" "$colour")" "$(cat "$zone/max_brightness")"
        [[ "$colour" == none ]] || sleep 1
    done
done

echo "Putting your colours back..."
put_back || die "the laptop needs a restart to finish cleaning up."

[[ "$(profile)" == "$profile_before" ]] || die "the power profile changed from $profile_before to $(profile)."
[[ "$(readable_fans)" == "$fans_before" ]] || die "a fan speed that could be read before can't be read any more."
echo "Fans and power profile still work."
echo "Done. If the keyboard is dark, press its backlight key or restart the laptop."
