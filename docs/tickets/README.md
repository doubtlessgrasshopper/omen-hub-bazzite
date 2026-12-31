# Tickets: OMEN Space on Bazzite

[OMEN Space](https://github.com/omenspace/omen-space) (GPL-3.0) is a Rust and GTK app with a root service, for lighting, fans, power profiles
and monitoring on HP OMEN laptops. Its own installer can't be used on Bazzite: it needs `dnf` and DKMS, and writes to the read-only `/usr`.
This repo will package it instead, pinned to **v2.9.1** (`c83921577d8cf6d828cbb48e8afc69dccf381c6b`).

Target: OMEN 15-en1xxx (board 88D1), Bazzite 45 with KDE Plasma, kernel 7.3, SELinux enforcing, Secure Boot off.

| Ticket | What it gives | Needs |
| --- | --- | --- |
| [001](001-try-the-lighting-driver.md) | Proof that the lighting driver works on the laptop | nothing |
| [002](002-build-the-package.md) | OMEN Space built for Bazzite | 001 passing |
| [003](003-install-and-uninstall.md) | Install, update and uninstall, with the driver kept working after Bazzite updates | 002 |

## How it is packaged

- **As a system extension** (`systemd-sysext`): a folder in `/var/lib/extensions` that Bazzite overlays on `/usr`. OMEN Space's hard-coded
  `/usr` paths then work unchanged. It needs no layering or reboot, survives Bazzite updates, and is removed by deleting the folder.
- **Not a Flatpak:** the root service and kernel driver can't live in one.
- **Only the lighting driver.** OMEN Space also ships a replacement for the kernel's `hp-wmi` driver, which adds custom fan curves. The
  first version keeps the kernel's own driver, so fans have Auto and Max. The replacement can be its own ticket later.
- **OMEN Space's in-app updater is turned off,** because it would run the unsuitable installer as root. Updates come from this repo.
