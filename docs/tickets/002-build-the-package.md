# 002: Build the package

## Change

- `bazzite/build.sh` fetches OMEN Space at the pinned commit, applies `bazzite/patches/`, builds it with `cargo build --release --locked`, and
  writes `dist/omen-space-bazzite.tar.gz`. It holds the extension folder (`usr/...`), the lighting driver's source, and the installer.
- Two patches. The first: `installed_package()` also reads `/usr/share/omen-space/package`. OMEN Space already turns its updater off for packaged installs,
  but only recognises Arch's packages. The second keeps the lighting driver from overwriting the colours when it is unloaded, as in 001.
- Files that OMEN Space installs under `/etc` go to their `/usr` equivalents in the extension, except the tray's autostart entry.
- A GitHub Actions workflow builds it in a Fedora 45 container and keeps the archive with the run.
- The old app is removed from this repo. It stays in the git history. Its install rule let any program running as the user become root
  without a password, so it shouldn't stay around to be installed by mistake.

## Files in scope

`bazzite/build.sh`, `bazzite/patches/`, `.github/workflows/build.yml`, `tests/test_build.py`, `README.md`, and removal of the old app

## Test seams

1. **The archive that `build.sh` writes.** Tests open it and look at its contents.
2. **`omen_types::package::installed_package_in`**, OMEN Space's own test seam, for the patch.

## Acceptance criteria

1. The archive has the daemon, GUI, tray, overlay and CLI at the paths OMEN Space expects, and nothing outside `usr/` and the installer's own files.
2. It has no `setup.sh` and no replacement `hp-wmi`.
3. The patched app reports that it is installed from a package. OMEN Space's own tests pass.
4. The GUI starts on a virtual display in Fedora 45.
