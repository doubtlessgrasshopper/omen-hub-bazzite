# Tickets: OMEN Gaming Hub on Bazzite

Target machine: OMEN 15-en1xxx (board 88D1), Bazzite 45 with KDE Plasma, kernel 7.3.

| Ticket | What it gives | Needs |
| --- | --- | --- |
| [001](001-install-on-bazzite.md) | The app installs, updates and uninstalls on Bazzite | nothing |
| [002](002-fit-the-laptop-and-kde.md) | Only controls that work on the laptop are offered | 001 |
| [003](003-lighting-driver.md) | The kernel exposes the four keyboard zones | 001 |
| [004](004-lighting-page.md) | A Lighting page in the app | 003 |

## Why not a Flatpak or an RPM

- **Flatpak:** the app changes hardware by running a root helper through `pkexec`, and a Flatpak can't install that helper or its polkit
  rule on the host. The host half would still need its own installer, and the sandbox would hide games and processes from the app.
- **Layered RPM:** it works, but it needs a reboot to install and slows every Bazzite update, and Bazzite advises against layering.
- **Chosen: an installer that writes to `/usr/local` and `/etc`.** Both are writable on Bazzite and survive system updates. Bazzite's KDE
  NVIDIA image already includes everything the app needs (Python, PyGObject, GTK 4, libadwaita, polkit).
