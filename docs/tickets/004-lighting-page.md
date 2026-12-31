# 004: Lighting page

## Change

- A Lighting page with a colour for each of the four zones, "all zones", brightness, and off.
- The last colours are saved in the app's settings and applied when the app starts, if the firmware hasn't kept them.
- Without lighting support, the page says how to turn it on (`install.sh --lighting`).
- No animations: each step would be a firmware call.

## Files in scope

`omen_hub/lighting.py` (new), `omen_hub/ui.py`, `omen_hub/style.css`, `tests/test_omen_hub.py`

## Test seams

1. **`lighting.LightingManager`**: `zones()`, `set_zone(zone, colour)`, `set_all(colour)`, `set_brightness(value)`, against a temporary LED folder.
2. **`OmenHubWindow`**, through the existing GUI test.

## Acceptance criteria

1. The page shows the current colours, and a change reaches the right zone.
2. Colours come back after a restart of the app.
3. With no zones, the page shows the hint and no controls.
