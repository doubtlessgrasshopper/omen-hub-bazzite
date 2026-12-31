"""Tests for the installer and the driver script, run through their command lines against a scratch root."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

BAZZITE = Path(__file__).resolve().parent.parent / "bazzite"
LEDS = "sys/class/leds"

FAKES = {
    "systemctl": "",
    "systemd-sysext": "",
    "setfiles": "",
    "chcon": "",
    "systemd-sysusers": "",
    "groupdel": "",
    "udevadm": "",
    "pkill": "exit 1",
    "modprobe": "",
    "uname": 'echo "${FAKE_KERNEL:-7.3.9}"',
    "make": """
[ -z "${FAKE_BUILD_FAILS:-}" ] || { echo "compiler says no"; exit 2; }
for a in "$@"; do case $a in M=*) cat "${a#M=}/hp-omen-extra.c" > "${a#M=}/hp-omen-extra.ko";; esac; done
""",
    "insmod": f'[ -z "${{FAKE_REFUSED:-}}" ] || exit 1\nmkdir -p "$OMEN_ROOT/{LEDS}/hp::kbd_zoned_backlight-left"',
    "rmmod": f'rm -rf "$OMEN_ROOT/{LEDS}"/hp::*',
}


class ScratchRoot(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.root = base / "root"
        self.log = base / "calls"
        self.bin = base / "bin"
        self.bin.mkdir()
        for name, body in FAKES.items():
            tool = self.bin / name
            tool.write_text(f'#!/bin/bash\necho "{name} $*" >> "{self.log}"\n{body}\n')
            tool.chmod(0o755)
        for folder in ("etc/systemd/system", "etc/xdg/autostart", "var/lib", LEDS):
            (self.root / folder).mkdir(parents=True)

    def run_bash(self, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", *args],
            env={"PATH": f"{self.bin}:{os.environ['PATH']}", "OMEN_ROOT": str(self.root), **env},
            capture_output=True,
            text=True,
            timeout=30,
        )

    def calls(self) -> list[str]:
        return self.log.read_text().splitlines() if self.log.exists() else []

    def files(self) -> set[str]:
        return {str(p.relative_to(self.root)) for p in self.root.rglob("*") if p.is_file()}


class DriverTest(ScratchRoot):
    def setUp(self) -> None:
        super().setUp()
        self.source = self.root / "usr/share/omen-space/driver/hp-omen-extra.c"
        self.source.parent.mkdir(parents=True)
        self.source.write_text("first version")

    def load(self, **env: str) -> subprocess.CompletedProcess[str]:
        return self.run_bash(str(BAZZITE / "omen-space-driver.sh"), **env)

    def reboot(self) -> None:
        shutil.rmtree(self.root / LEDS)
        (self.root / LEDS).mkdir()
        self.log.unlink(missing_ok=True)

    def built(self) -> bool:
        return any(call.startswith("make") for call in self.calls())

    def loaded(self) -> bool:
        return any(call.startswith("insmod") for call in self.calls())

    def test_it_builds_once_for_each_kernel(self) -> None:
        self.assertEqual(self.load().returncode, 0)
        self.assertTrue(self.built() and self.loaded())
        self.reboot()
        self.assertEqual(self.load().returncode, 0)
        self.assertFalse(self.built())
        self.assertTrue(self.loaded())
        self.reboot()
        self.assertEqual(self.load(FAKE_KERNEL="7.4.0").returncode, 0)
        self.assertTrue(self.built() and self.loaded())

    def test_a_new_version_of_the_driver_is_built_again(self) -> None:
        self.load()
        self.reboot()
        self.source.write_text("second version")
        self.load()
        self.assertTrue(self.built())

    def test_a_kernel_with_its_own_lighting_gets_no_driver(self) -> None:
        (self.root / LEDS / "hp::kbd_zoned_backlight-left").mkdir()
        self.assertEqual(self.load().returncode, 0)
        self.assertEqual(self.calls(), [])

    def test_a_failed_build_is_explained_and_tried_again(self) -> None:
        result = self.load(FAKE_BUILD_FAILS="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("didn't build", result.stderr)
        self.assertFalse(self.loaded())
        self.reboot()
        self.assertEqual(self.load().returncode, 0)
        self.assertTrue(self.loaded())

    def test_a_refused_driver_is_explained(self) -> None:
        result = self.load(FAKE_REFUSED="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Secure Boot", result.stderr)


class InstallTest(ScratchRoot):
    def setUp(self) -> None:
        super().setUp()
        self.archive = self.root.parent / "archive"
        self.ship("usr/bin/omen-gui", "gui 1")
        self.ship("usr/lib/sysusers.d/omen-space.conf", "g omen-hw -")
        self.ship("LICENSE", "")
        for name in ("install.sh", "omen-space-driver.service"):
            shutil.copy(BAZZITE / name, self.archive)
        self.before = self.files()

    def ship(self, path: str, text: str) -> None:
        target = self.archive / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    def install(self, *args: str, **env: str) -> subprocess.CompletedProcess[str]:
        result = self.run_bash(str(self.archive / "install.sh"), *args, **env)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result

    def test_it_adds_only_the_extension_the_service_and_the_tray(self) -> None:
        self.install()
        self.assertEqual(
            self.files() - self.before,
            {
                "var/lib/extensions/omen-space/usr/bin/omen-gui",
                "var/lib/extensions/omen-space/usr/lib/sysusers.d/omen-space.conf",
                "etc/systemd/system/omen-space-driver.service",
                "etc/xdg/autostart/omenspace-tray.desktop",
            },
        )
        # OMEN Space's service refuses to start without its settings folder.
        self.assertTrue((self.root / "etc/omen-space").is_dir())

    def test_updating_leaves_nothing_old_and_keeps_settings(self) -> None:
        self.ship("usr/bin/omen-old", "gone in the next version")
        self.install()
        (self.root / "etc/omen-space/rgb.json").write_text("my colours")
        (self.archive / "usr/bin/omen-old").unlink()
        self.ship("usr/bin/omen-gui", "gui 2")
        self.install()
        installed = self.root / "var/lib/extensions/omen-space/usr/bin"
        self.assertEqual([p.name for p in installed.iterdir()], ["omen-gui"])
        self.assertEqual((installed / "omen-gui").read_text(), "gui 2")
        self.assertEqual((self.root / "etc/omen-space/rgb.json").read_text(), "my colours")
        self.assertTrue(any(call == "systemctl restart omen-space-driver.service" for call in self.calls()))

    def test_files_are_replaced_only_while_the_extension_is_off(self) -> None:
        self.install()
        calls = self.calls()
        off = calls.index("systemd-sysext unmerge")
        label = next(i for i, call in enumerate(calls) if call.startswith("setfiles"))
        on = calls.index("systemctl restart systemd-sysext.service")
        self.assertLess(off, label)
        self.assertLess(label, on)

    def test_uninstalling_leaves_the_system_as_it_was(self) -> None:
        everything = {str(p) for p in self.root.rglob("*")}
        self.install()
        for used in ("etc/omen-space/rgb.json", "var/lib/omen-space-daemon/history.json", "var/lib/omen-space-driver/7.3.9/x.ko"):
            (self.root / used).parent.mkdir(parents=True, exist_ok=True)
            (self.root / used).write_text("")
        self.install("--uninstall")
        self.assertEqual({str(p) for p in self.root.rglob("*")}, everything)
        self.assertIn("groupdel omen-hw", self.calls())

    def test_an_unknown_option_changes_nothing(self) -> None:
        result = self.run_bash(str(self.archive / "install.sh"), "--unistall")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.files(), self.before)
        self.assertEqual(self.calls(), [])

    def test_a_failed_driver_is_reported_but_does_not_stop_the_install(self) -> None:
        tool = self.bin / "systemctl"
        tool.write_text('#!/bin/bash\n[ "$*" != "restart omen-space-driver.service" ]\n')
        self.assertIn("without keyboard lighting", self.install().stdout)


if __name__ == "__main__":
    unittest.main()
