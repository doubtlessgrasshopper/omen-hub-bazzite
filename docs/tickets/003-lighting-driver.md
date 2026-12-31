# 003: Lighting driver

## Problem

The app has no lighting control, and the kernel exposes none on this laptop. The firmware does support it. A
[patch for the kernel's own `hp-wmi` driver](https://lkml.iu.edu/2607.0/00837.html) is in review, and isn't in kernel 7.3 or the current
development branch.

## Change

- Package `hp-omen-extra` from [OMEN Space](https://github.com/omenspace/omen-space) (GPL-2.0-or-later), pinned to one commit. It adds only
  lighting and leaves the kernel's `hp-wmi` in charge of fans and profiles. It uses the same `/sys/class/leds/hp::kbd_zoned_backlight-*`
  style of interface as the kernel patch, so it can be dropped once that lands. OMEN Space lists board 88D1 as four-zone.
- `install.sh --lighting` builds the module for the running kernel, and installs a boot service that loads it and rebuilds it after a
  Bazzite update changes the kernel. If a rebuild fails, lighting is unavailable and nothing else is affected.
- If the kernel already exposes the zones, the service does nothing.
- `--uninstall` removes the module and the service.
- Extends `omen_ctl.py` with `set-light ZONE RRGGBB` and `set-light-brightness 0-255`, under the existing polkit action.

## Files in scope

`driver/` (new), `install.sh`, `omen_ctl.py`, `README.md`, `tests/test_install.py`, `tests/test_omen_hub.py`

## Test seams

1. **The `install.sh` command line**, as in 001, with a fake `make`.
2. **The `omen_ctl.py` command functions**, against a temporary LED folder, as the fan tests do now.

## Acceptance criteria

1. `set-light` writes the right zone in the channel order given by `multi_index`, and rejects unknown zones and bad colours.
2. A kernel that already has the zones gets no module.
3. A failed build exits with a clear message and leaves the app installed.
4. By hand on the laptop, before anything is made permanent: load the module once, set each zone, unload it, and confirm that fans and
   profiles still work.

## Risks

- The module hasn't been tried on this laptop. Step 4 comes first, and a reboot undoes it.
- It is rebuilt after each kernel update. Bazzite's image includes matching kernel headers and a compiler (checked on the laptop, 2026-12-31).
- The laptop has Secure Boot off. With it on, the module would also need signing, which this ticket doesn't cover.
