# OMEN Space for Bazzite

Packages [OMEN Space](https://github.com/omenspace/omen-space), an open source control center for HP OMEN laptops, for
[Bazzite](https://bazzite.gg). It is made for, and only tried on, the OMEN 15-en1xxx (board 88D1).

On that laptop it controls the four keyboard light zones, the power profiles (Cool, Balanced, Performance) and the fans (Auto and Max), and
shows temperatures, speeds and usage.

## Install or update

Get `omen-space-bazzite.tar.gz` from the latest run of the
[Build workflow](https://github.com/doubtlessgrasshopper/omen-hub-bazzite/actions/workflows/build.yml). GitHub wraps it in a zip file, so unzip
it first. Then in a normal terminal, not in a container:

```bash
tar -xzf omen-space-bazzite.tar.gz
sudo ./omen-space-bazzite/install.sh
```

Then open **OMEN SPACE** from the application menu. No restart is needed. An update keeps your settings.

## Uninstall

```bash
sudo ./omen-space-bazzite/install.sh --uninstall
```

This also removes OMEN Space's settings.

## Good to know

- **After a Bazzite update**, the first start builds the lighting driver again for the new kernel. That takes up to a minute in the background.
- **If the lights don't work**, `journalctl -b -u omen-space-driver` usually says why. Everything else keeps working without them.
- **Secure Boot** has to be off for the lighting driver, because it isn't signed.
- **Custom fan curves and switching the graphics card** aren't available. They need OMEN Space's replacement for the kernel's HP driver, which
  this package leaves out.
- **OMEN Space's own updater is off**, because its installer doesn't work on Bazzite.

## Build

`bazzite/build.sh` builds the archive into `dist/`. It needs Rust and the GTK 4 and libadwaita development files; see
`.github/workflows/build.yml` for the Fedora packages. Then run `python3 -m unittest discover -s tests`. The design is in `docs/tickets/`.

OMEN Space is licensed under GPL-3.0, and its lighting driver under GPL-2.0-or-later.
