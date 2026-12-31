# 001: Try the lighting driver

## Problem

Lighting depends on the `hp-omen-extra` kernel module. It compiles on the laptop without errors (checked 2026-12-31), but it has never been
loaded there. Loading it queries the firmware at once. If it doesn't work, the rest of the plan needs rethinking.

## Change

`bazzite/try-lighting.sh`, run once by the user with `sudo`:

1. Checks the board is 88D1, and that no keyboard zones exist already.
2. Downloads `hp-omen-extra.c` at the pinned commit, checks its SHA-256
   (`6f5b560407863ee656c5b4740081cf01b5f02c07c71730a5c67aee516bbda6ef`), and builds it in a temporary folder. One line is added so that
   unloading can't overwrite the restored colours (found in review).
3. Loads the module, saves the current colours, and shows each zone in turn in red, green and blue.
4. Puts the colours back, unloads the module, and prints the kernel's messages from it.
5. Checks that fan speeds and the power profile still read as before.

Nothing is installed. A reboot also clears it.

## Files in scope

`bazzite/try-lighting.sh`, `tests/test_try_lighting.py` (both new)

## Test seams

1. **The `try-lighting.sh` command line**, with `OMEN_ROOT` pointing at a scratch folder that stands in for `/sys`, and fake `curl`, `make`,
   `insmod` and `rmmod` on the `PATH`. Tests look at its exit code, its output and the files it leaves.

## Acceptance criteria

1. On another board, or with a wrong checksum, it stops before building or loading anything.
2. Colours are put back and the module is unloaded, also when a step fails or the user presses Ctrl+C.
3. Colours are written in the order the zone's `multi_index` gives.
4. By hand on the laptop: all four zones change colour as named, then return to how they were.
