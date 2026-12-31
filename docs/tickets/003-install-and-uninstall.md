# 003: Install and uninstall

## Change

- `sudo ./install.sh` from the unpacked archive:
  - puts the extension in `/var/lib/extensions/omen-space`, with the SELinux labels its files would have under `/usr`, and turns it on;
  - keeps the driver's source and script inside the extension, so that they get labels SELinux accepts, and built drivers in
    `/var/lib/omen-space-driver`;
  - starts OMEN Space's tray icon at login, with a file in `/etc/xdg/autostart`;
  - adds `/etc/systemd/system/omen-space-driver.service`, which runs at boot before the OMEN Space service. It builds the driver if this
    kernel doesn't have one yet, then loads it. If the kernel already exposes the keyboard zones, it does nothing;
  - notes in `/var/lib/omen-space-package` what uninstalling has to put back;
  - creates the `omen-hw` group and starts the services.
- If the driver can't be built, the app still starts, without lighting.
- Running a newer archive's `install.sh` updates it. OMEN Space's settings are kept.
- `sudo ./install.sh --uninstall` removes everything it added, including settings and the group.
- README covers install, update, uninstall and what doesn't work on this laptop.

## Files in scope

`bazzite/install.sh`, `bazzite/omen-space-driver.sh`, `bazzite/omen-space-driver.service`, `bazzite/build.sh`, `tests/test_install.py`, `README.md`

## Test seams

1. **The `install.sh` command line**, against a scratch root in `OMEN_ROOT`, with fake `systemctl`, `systemd-sysext` and `setfiles`.
2. **The `omen-space-driver.sh` command line**, against the same scratch root, with fake `make` and `insmod`.

## Acceptance criteria

1. Installing puts files only in the places above. Uninstalling leaves the scratch root as it was.
2. Installing twice works and leaves nothing behind from the older version.
3. A kernel change triggers one rebuild. The same kernel doesn't.
4. A failed build exits with a clear message, and the app's service still starts.
5. By hand on the laptop: colours for each zone, the three power profiles, and fans on Auto and Max all work from the app; everything still
   works after a reboot; SELinux logs no denials.
6. By hand on the laptop: changing the profile in OMEN Space and in KDE's battery menu don't fight each other.
