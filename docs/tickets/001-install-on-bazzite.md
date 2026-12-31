# 001: Install on Bazzite

## Problem

`install.sh --system` writes to `/usr/bin` and `/usr/share`, which are read-only on Bazzite. Its polkit rule also grants too much: it accepts
any `pkexec` command line that merely contains the helper's path, so a program running as the user could run anything as root without a password.

## Change

- `install.sh --system` detects an image-based system (`/run/ostree-booted`) and then uses:

  | What | Path |
  | --- | --- |
  | App | `/usr/local/lib/omen-gaming-hub/` |
  | Launcher | `/usr/local/bin/omen-gaming-hub` |
  | Menu entry, icon | `/usr/local/share/applications/`, `/usr/local/share/icons/hicolor/scalable/apps/` |
  | polkit action | `/usr/local/share/polkit-1/actions/com.hp.omenhub.policy` |
  | polkit rule | `/etc/polkit-1/rules.d/50-omen-hub.rules` |

  Other distros keep today's paths.
- It checks for PyGObject, GTK 4 and libadwaita first, and changes nothing if one is missing.
- `--uninstall` removes exactly what was installed.
- The polkit rule matches only the action `com.hp.omenhub.ctl`, in `install.sh` and in `build_deb.sh`. The command-line match goes.
- The app finds its polkit files in either location.
- README gets a Bazzite section.

## Files in scope

`install.sh`, `build_deb.sh`, `omen_hub/hardware.py`, `README.md`, `tests/test_install.py` (new), `tests/test_omen_hub.py`

## Test seams

1. **The `install.sh` command line**, run against a scratch root given by `OMEN_HUB_ROOT`. Tests look only at the files it leaves there and
   its exit code. With `OMEN_HUB_ROOT` set, it doesn't need root and doesn't touch the session's shortcuts.
2. **`HardwareManager.has_passwordless_polkit()`**, already tested.

## Acceptance criteria

1. In a scratch root marked as image-based, `--system` puts files only under `usr/local` and `etc`.
2. In an unmarked scratch root, the paths are the same as today.
3. The launcher, menu entry and polkit action all point at the installed app.
4. Installing twice works, and leaves no files from the older version behind.
5. `--uninstall` leaves neither scratch root with any file from the app.
6. No polkit rule contains `command_line` or accepts `org.freedesktop.policykit.exec`.
7. `test_live_snapshot` no longer assumes the author's 12-thread CPU.
8. By hand on the laptop: the app opens from the menu, and Performance, Cool, Balanced and Max Fan take effect without a password.
