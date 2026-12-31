#!/usr/bin/env bash
# Builds OMEN Space for Bazzite and writes dist/omen-space-bazzite.tar.gz. See docs/tickets/002-build-the-package.md.
set -euo pipefail

VERSION=2.9.1
COMMIT=c83921577d8cf6d828cbb48e8afc69dccf381c6b
REPO=https://github.com/omenspace/omen-space

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
top="$(dirname "$here")"
src="$top/build/omen-space"
out="$top/build/omen-space-bazzite"

if [[ ! -d "$src/.git" ]]; then
    git init -q "$src"
fi
git -C "$src" fetch -q --depth 1 "$REPO" "$COMMIT"
git -C "$src" checkout -q --force "$COMMIT"
for patch in "$here"/patches/*.patch; do
    git -C "$src" apply "$patch"
done
(cd "$src" && cargo build --release --locked)

rm -rf "$out"
put() { # mode, destination folder, files
    install -D -m "$1" -t "$out/$2" "${@:3}"
}
bin="$src/target/release"
data="$src/data"
assets="$src/src/omen-gui/assets"

put 755 usr/libexec/omen-space "$bin/omen-space-daemon"
put 755 usr/bin "$bin/omen-gui" "$bin/omen-tray" "$bin/omen-overlay" "$bin/omen-cli"
put 644 usr/lib/systemd/system "$data/omen-space-daemon.service"
# Opening the app or its tray icon can start the service early, while the driver is still being built.
mkdir -p "$out/usr/lib/systemd/system/omen-space-daemon.service.d"
printf '[Unit]\nAfter=omen-space-driver.service\n' > "$out/usr/lib/systemd/system/omen-space-daemon.service.d/10-driver.conf"
put 644 usr/lib/udev/rules.d "$data/99-omen-space.rules"
put 644 usr/lib/sysusers.d "$data/sysusers.d/omen-space.conf"
put 644 usr/share/dbus-1/system.d "$data/org.hp.omen.conf"
put 644 usr/share/dbus-1/system-services "$data/org.hp.omen.service"
put 644 usr/share/dbus-1/services "$data/org.hp.OmenSpace.service"
put 644 usr/share/polkit-1/actions "$data/org.hp.omen.policy"
put 644 usr/share/applications "$data/org.hp.OmenSpace.desktop"
put 644 usr/share/icons/hicolor/512x512/apps "$assets/omenspace.png"
mkdir -p "$out/usr/share/omen-space"
cp -r "$assets" "$out/usr/share/omen-space/assets"
echo omen-space-bazzite > "$out/usr/share/omen-space/package"

# "_any" because the programs only need GTK and libadwaita, which stay compatible between Fedora releases.
mkdir -p "$out/usr/lib/extension-release.d"
printf 'ID=_any\nEXTENSION_RELOAD_MANAGER=1\n' > "$out/usr/lib/extension-release.d/extension-release.omen-space"

put 644 usr/share/omen-space/driver "$src/driver/hp-omen-extra.c"
install -m 755 "$here/omen-space-driver.sh" "$out/usr/libexec/omen-space/omen-space-driver"
put 755 . "$here/install.sh"
put 644 . "$here/omen-space-driver.service" "$src/LICENSE"
echo "OMEN Space $VERSION, $REPO/tree/$COMMIT, with the patches in bazzite/patches of this package's repository." > "$out/SOURCE"

chmod -R u=rwX,go=rX "$out"
mkdir -p "$top/dist"
tar -C "$top/build" --owner=0 --group=0 --numeric-owner -czf "$top/dist/omen-space-bazzite.tar.gz" omen-space-bazzite
echo "Wrote $top/dist/omen-space-bazzite.tar.gz"
