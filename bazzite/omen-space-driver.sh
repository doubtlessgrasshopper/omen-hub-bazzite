#!/usr/bin/env bash
# Loads the keyboard lighting driver, building it first if this kernel doesn't have it yet. Run at boot by
# omen-space-driver.service, because a Bazzite update replaces the kernel and with it every driver built for the old one.
set -euo pipefail

# Tests point this at a scratch folder. It is empty in real use.
ROOT="${OMEN_ROOT:-}"

die() {
    echo "Keyboard lighting is unavailable: $*" >&2
    exit 1
}

shopt -s nullglob
zones=("$ROOT"/sys/class/leds/hp::kbd_*backlight*)
if [[ ${#zones[@]} -gt 0 ]]; then
    echo "The keyboard lights are already available."
    exit 0
fi

source="$ROOT/usr/share/omen-space/driver/hp-omen-extra.c"
store="$ROOT/var/lib/omen-space-driver"
kernel="$(uname -r)"
driver="$store/$kernel/hp-omen-extra.ko"

if [[ ! -e "$driver" ]] || ! cmp -s "$source" "$store/$kernel/hp-omen-extra.c"; then
    echo "Building the driver for kernel $kernel..."
    rm -rf "$store"
    mkdir -p "$store/building"
    cp "$source" "$store/building/"
    echo "obj-m := hp-omen-extra.o" > "$store/building/Kbuild"
    make -C "/lib/modules/$kernel/build" M="$store/building" modules || die "the driver didn't build for kernel $kernel."
    # Moved into place only when complete, so that an interrupted build is started again next time.
    mv "$store/building" "$store/$kernel"
fi

modprobe led-class-multicolor
# SELinux only lets some programs load a driver that isn't labelled as one.
chcon -t modules_object_t "$driver" || true
insmod "$driver" || die "the kernel refused the driver. If Secure Boot is on, turn it off or sign the driver."
echo "Loaded the driver."
