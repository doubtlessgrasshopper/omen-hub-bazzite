"""Checks on the archive that bazzite/build.sh writes. Run that first: these are skipped without it."""

from __future__ import annotations

import tarfile
import unittest
from pathlib import Path

ARCHIVE = Path(__file__).resolve().parent.parent / "dist" / "omen-space-bazzite.tar.gz"
TOP = "omen-space-bazzite"


@unittest.skipUnless(ARCHIVE.exists(), "run bazzite/build.sh first")
class ArchiveTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        with tarfile.open(ARCHIVE) as tar:
            cls.members = {m.name.removeprefix(f"{TOP}/"): m for m in tar.getmembers() if m.name != TOP}
            cls.text = {
                name: tar.extractfile(m).read().decode()
                for name, m in cls.members.items()
                if m.isfile() and m.size < 100_000 and not name.endswith((".png", ".svg"))
            }

    def test_programs_are_where_omen_space_expects_them(self) -> None:
        for path in (
            "usr/libexec/omen-space/omen-space-daemon",
            "usr/libexec/omen-space/omen-space-driver",
            "install.sh",
            "usr/bin/omen-gui",
            "usr/bin/omen-tray",
            "usr/bin/omen-overlay",
            "usr/bin/omen-cli",
        ):
            self.assertEqual(self.members[path].mode & 0o777, 0o755, path)

    def test_nothing_is_outside_the_agreed_places(self) -> None:
        allowed = {"usr", "install.sh", "omen-space-driver.service", "LICENSE", "SOURCE"}
        self.assertEqual({name.split("/")[0] for name in self.members} - allowed, set())

    def test_upstream_installer_and_hp_wmi_are_left_out(self) -> None:
        names = {Path(name).name for name in self.members}
        self.assertNotIn("setup.sh", names)
        self.assertNotIn("hp-wmi.c", names)
        self.assertIn("usr/share/omen-space/driver/hp-omen-extra.c", self.members)

    def test_it_is_an_extension_for_any_release_and_names_its_package(self) -> None:
        release = self.text["usr/lib/extension-release.d/extension-release.omen-space"]
        self.assertIn("ID=_any", release.splitlines())
        self.assertEqual(self.text["usr/share/omen-space/package"].strip(), "omen-space-bazzite")

    def test_system_files_are_under_usr(self) -> None:
        for path in (
            "usr/lib/systemd/system/omen-space-daemon.service",
            "usr/lib/udev/rules.d/99-omen-space.rules",
            "usr/lib/sysusers.d/omen-space.conf",
            "usr/share/dbus-1/system.d/org.hp.omen.conf",
            "usr/share/dbus-1/system-services/org.hp.omen.service",
            "usr/share/dbus-1/services/org.hp.OmenSpace.service",
            "usr/share/polkit-1/actions/org.hp.omen.policy",
            "usr/share/applications/org.hp.OmenSpace.desktop",
            "usr/share/icons/hicolor/512x512/apps/omenspace.png",
            "usr/share/omen-space/assets/balanced.svg",
        ):
            self.assertIn(path, self.members)

    def test_the_service_waits_for_the_driver_and_the_driver_unit_starts_it(self) -> None:
        waits = self.text["usr/lib/systemd/system/omen-space-daemon.service.d/10-driver.conf"]
        self.assertIn("After=omen-space-driver.service", waits)
        # ExecStopPost runs whether or not the driver could be built.
        self.assertRegex(self.text["omen-space-driver.service"], r"ExecStopPost=.*start --no-block omen-space-daemon.service")

    def test_everything_belongs_to_root(self) -> None:
        for name, member in self.members.items():
            self.assertEqual((member.uid, member.gid, member.mode & 0o022), (0, 0, 0), name)


if __name__ == "__main__":
    unittest.main()
