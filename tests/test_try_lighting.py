"""Tests for bazzite/try-lighting.sh, run through its command line against a stand-in for /sys."""

from __future__ import annotations

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "bazzite" / "try-lighting.sh"

# `printf "driver source" | sha256sum`, in place of the real driver's
SOURCE_SHA256 = "123b0df7e29b697197d61eddaadfa68039c2b02bd159c066104166f7cb17c950"

FAKES = {
    "curl": """
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
printf '%s' "${FAKE_SOURCE-driver source}" > "$out"
""",
    "make": 'for a in "$@"; do case $a in M=*) touch "${a#M=}/hp-omen-extra.ko";; esac; done\nexit "${FAKE_MAKE_EXIT:-0}"',
    "modprobe": "",
    "insmod": """
leds=$OMEN_ROOT/sys/class/leds
for z in ${FAKE_ZONES-left center right wasd}; do
    d=$leds/hp::kbd_zoned_backlight-$z
    mkdir -p "$d"
    echo "${FAKE_INDEX:-red green blue}" > "$d/multi_index"
    echo "10 20 30" > "$d/multi_intensity"
    echo "${FAKE_BRIGHTNESS:-200}" > "$d/brightness"
    echo 255 > "$d/max_brightness"
done
[ -z "${FAKE_NEW_PROFILE:-}" ] || echo "$FAKE_NEW_PROFILE" > "$OMEN_ROOT/sys/firmware/acpi/platform_profile"
""",
    # The real driver takes its zones with it, so keep a copy of how they were left.
    "rmmod": '[ -z "${FAKE_STUCK:-}" ] || exit 1\nrm -f "$OMEN_ROOT"/${FAKE_LOST_FAN:-none}\nmv "$OMEN_ROOT"/sys/class/leds "$OMEN_ROOT"/leds-at-unload; mkdir "$OMEN_ROOT"/sys/class/leds',
    # Stands in for the pause while a colour is showing: records what is on the keyboard.
    "sleep": """
[ -n "$(ls "$OMEN_ROOT"/sys/class/leds)" ] || exit 0
for z in "$OMEN_ROOT"/sys/class/leds/*; do
    echo "${z##*-}=$(cat "$z/multi_intensity")@$(cat "$z/brightness")" >> "$OMEN_ROOT/shown"
done
if [ -n "${FAKE_INTERRUPT:-}" ]; then kill -INT $PPID; fi
""",
    "dmesg": """
echo 'hp-omen-extra hp-omen-extra: RGB companion driver loaded'
[ ! -d "$OMEN_ROOT/leds-at-unload" ] || echo 'hp_omen_extra: RGB companion driver unloaded'
""",
}


class TryLightingTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "root"
        self.bin = Path(tmp.name) / "bin"
        self.tmp = Path(tmp.name) / "tmp"
        self.bin.mkdir()
        self.tmp.mkdir()
        for name, body in FAKES.items():
            tool = self.bin / name
            tool.write_text(f'#!/bin/bash\necho "{name} $*" >> "$OMEN_ROOT/calls"\n{body}\n')
            tool.chmod(tool.stat().st_mode | stat.S_IXUSR)
        self.write("sys/class/dmi/id/board_name", "88D1")
        self.write("sys/firmware/acpi/platform_profile", "balanced")
        self.write("sys/class/hwmon/hwmon7/name", "hp")
        self.write("sys/class/hwmon/hwmon7/fan1_input", "2894")
        (self.root / "sys/class/leds").mkdir()

    def write(self, path: str, text: str) -> None:
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text + "\n")

    def read(self, path: str) -> str:
        target = self.root / path
        return target.read_text() if target.exists() else ""

    def run_script(self, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", str(SCRIPT)],
            env={
                "PATH": f"{self.bin}:{os.environ['PATH']}",
                "OMEN_ROOT": str(self.root),
                "OMEN_DRIVER_SHA256": SOURCE_SHA256,
                "TMPDIR": str(self.tmp),
                **env,
            },
            capture_output=True,
            text=True,
            timeout=30,
        )

    def test_another_laptop_is_left_alone(self) -> None:
        self.write("sys/class/dmi/id/board_name", "8BD4")
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("8BD4", result.stderr)
        self.assertEqual(self.read("calls"), "")


    def test_a_changed_download_is_not_built(self) -> None:
        result = self.run_script(FAKE_SOURCE="something else")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("checksum", result.stderr)
        self.assertNotIn("make", self.read("calls"))
        self.assertNotIn("insmod", self.read("calls"))
        self.assertEqual(list(self.tmp.iterdir()), [])


    def test_each_zone_shows_red_green_and_blue(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        shown = self.read("shown").splitlines()
        for zone in ("left", "center", "right", "wasd"):
            seen = [line for line in shown if line.startswith(f"{zone}=")]
            order = [line.split("=")[1] for line in seen if "255 " in line or " 255@" in line]
            self.assertEqual(order, ["255 0 0@255", "0 255 0@255", "0 0 255@255"], zone)
            self.assertIn(zone, result.stdout)


    def test_colours_follow_the_channel_order_of_the_zone(self) -> None:
        result = self.run_script(FAKE_INDEX="blue green red", FAKE_ZONES="left")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read("shown").splitlines()[:3], ["left=0 0 255@255", "left=0 255 0@255", "left=255 0 0@255"])


    def assert_put_back(self) -> None:
        for zone in ("left", "center", "right", "wasd"):
            at_unload = f"leds-at-unload/hp::kbd_zoned_backlight-{zone}"
            self.assertEqual(self.read(f"{at_unload}/multi_intensity").strip(), "10 20 30", zone)
            self.assertEqual(self.read(f"{at_unload}/brightness").strip(), "200", zone)
        self.assertIn("rmmod hp_omen_extra", self.read("calls"))
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_everything_is_put_back_afterwards(self) -> None:
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assert_put_back()

    def test_everything_is_put_back_after_ctrl_c(self) -> None:
        result = self.run_script(FAKE_INTERRUPT="1")
        self.assertEqual(result.returncode, 130)
        self.assert_put_back()

    def test_existing_zones_mean_no_driver_is_needed(self) -> None:
        self.write("sys/class/leds/hp::kbd_zoned_backlight-left/multi_intensity", "1 2 3")
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already", result.stderr)
        self.assertEqual(self.read("calls"), "")

    def test_a_driver_that_finds_no_zones_is_reported_and_unloaded(self) -> None:
        result = self.run_script(FAKE_ZONES="")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no keyboard zones", result.stderr)
        self.assertIn("rmmod hp_omen_extra", self.read("calls"))
        self.assertIn("RGB companion driver loaded", result.stdout)

    def test_it_says_when_fans_and_profile_are_unaffected(self) -> None:
        result = self.run_script()
        self.assertIn("Fans and power profile still work", result.stdout)

    def test_it_fails_when_the_power_profile_changed(self) -> None:
        result = self.run_script(FAKE_NEW_PROFILE="cool")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("balanced", result.stderr)
        self.assertIn("cool", result.stderr)
    def test_colours_come_back_when_the_lights_were_off(self) -> None:
        # The driver drops colours written while every zone is off, so they have to be sent with the lights on.
        result = self.run_script(FAKE_BRIGHTNESS="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("left=10 20 30@255", self.read("shown").splitlines())
        self.assertEqual(self.read("leds-at-unload/hp::kbd_zoned_backlight-left/brightness").strip(), "0")

    def test_it_shows_what_the_driver_logged_until_it_was_unloaded(self) -> None:
        self.assertIn("RGB companion driver unloaded", self.run_script().stdout)

    def test_it_fails_when_a_fan_stops_reading(self) -> None:
        result = self.run_script(FAKE_LOST_FAN="sys/class/hwmon/hwmon7/fan1_input")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("fan", result.stderr)

    def test_it_fails_when_the_driver_does_not_unload(self) -> None:
        result = self.run_script(FAKE_STUCK="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Restart", result.stderr)

    def test_a_failed_build_loads_nothing(self) -> None:
        result = self.run_script(FAKE_MAKE_EXIT="2")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("didn't build", result.stderr)
        self.assertNotIn("insmod", self.read("calls"))


if __name__ == "__main__":
    unittest.main()
