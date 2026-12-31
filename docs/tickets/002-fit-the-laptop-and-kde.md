# 002: Fit the laptop and KDE

## Problem

- The laptop offers the profiles `cool`, `balanced` and `performance`. The app also shows "Eco / Quiet", which can only fail there.
- The OMEN key shortcut is written to GNOME's settings. Bazzite's KDE image has `gsettings`, so the app says the key is bound when it isn't.
- Text names "Zen 3" and "Ubuntu" whatever the machine is.

## Change

- Hide profile buttons that aren't in `platform_profile_choices`. If the list is empty, show them all, as today.
- Shortcuts count as supported only when `XDG_CURRENT_DESKTOP` includes `GNOME`. Elsewhere the card says to bind the key under
  System Settings > Shortcuts > Add New > Application, and hides the bind buttons.
- The CPU line reads "8 cores / 16 threads". The theme text says "your desktop".

## Files in scope

`omen_hub/hardware.py`, `omen_hub/hotkey.py`, `omen_hub/ui.py`, `tests/test_omen_hub.py`

## Test seams

1. **`hotkey.get_hotkey_status()` and `hotkey.register_omen_hotkeys()`**, with `gsettings` faked as the tests do now.
2. **`HardwareManager.get_snapshot()`**.
3. **`OmenHubWindow`**, through the existing GUI test. It needs a display, so it runs on the laptop, on a virtual one.

## Acceptance criteria

1. With choices `cool balanced performance`, the Eco / Quiet button is hidden and the other three show.
2. On KDE, registering returns failure with the System Settings hint, and changes no setting.
3. On GNOME, shortcuts work as before.
4. No visible text names Zen 3 or Ubuntu.
