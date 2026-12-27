# OpenNOW Pi: Debian package build (ARM64 Trixie)

This is an independent package of the OpenNOW Qt/native fork, not an upstream
OpenNOW release and not the separate Pi console/kiosk project.

## Build

Run this as your normal user on the Pi with the previously tested development
toolchain and shared SDL3 SDK installed. The default SDK is
`~/opennow-pi-diag-sdk/sdl3`. The script uses a separate CMake release build
in `build/pi-release`; existing `build/pi-menu` and system packages are not
changed. A fresh native build can take a while.

### Recover the build environment on a fresh Pi

From a clone of the fork at the desired release tag, use the setup script:

```bash
bash opennow-qt/packaging/pi/setup-build-environment.sh --check
bash opennow-qt/packaging/pi/setup-build-environment.sh --install
rustup run 1.101.0 bash opennow-qt/packaging/pi/build-pi-deb.sh
```

The check is read-only. Only the explicitly requested install step installs
development dependencies after APT confirmation, installs the pinned Rust
toolchain, and downloads/builds the pinned SDL 3.2.30 source if no SDK exists.
It never replaces an existing SDL SDK. An SDK at a different path can be
selected with `OPENNOW_PI_SDL_SDK` for both steps. The archive SHA-256 is pinned
to the existing upstream Windows qualification recipe; the Linux build uses
the listed available development packages and dynamic SDL driver detection.
The repository's Cargo lockfiles are part of the source version; do not
regenerate or commit altered lockfiles inadvertently.

Qt must be 6.8.2 for this particular tested recipe; do not force OS package
downgrades. The actual APT versions can vary as repositories change, and
native compiler builds need not be byte-identical. This recovery setup is
prepared but not yet validated on a fresh Raspberry Pi OS. The first build
and release were tested on an existing Pi. Compare output against the
recorded environment and run the package, installation and gameplay tests.

Before building, note that Debian package metadata is public if you publish
the .deb. The default Maintainer is the name/email from the current Git
commit. Inspect it with `git log -1 --format='%an <%ae>'`. Use an alternative
public name/email if desired.

```bash
bash opennow-qt/packaging/pi/build-pi-deb.sh
# Optional: explicitly supply a public maintainer, package revision, SDK,
# output directory or build concurrency.
# OPENNOW_PI_MAINTAINER="Your Name <your-public-email>" \
# OPENNOW_PI_PACKAGE_REVISION=3 bash opennow-qt/packaging/pi/build-pi-deb.sh
```

Default package: `~/Downloads/opennow-pi_1.0.8-pi.2_arm64.deb` (and a
SHA-256 file). The application/core protocol and version retain upstream
1.0.8; the Debian revision distinguishes builds of the fork. This recipe
uses the distribution Qt 6.8/private ABI and bundles the tested SDL3 library
as a private runtime dependency. It is intended for the Raspberry Pi OS /
Debian 13 ARM64 environment, not an arbitrary Linux distribution.

### Launcher-only pi.2 hotfix

The clean Trixie test found that Qt could not open the unversioned Vulkan
loader name. The installed `libvulkan1` package supplies
`/usr/lib/aarch64-linux-gnu/libvulkan.so.1`; setting `QT_VULKAN_LIB` to that
path resolved startup. Login, hardware decode and optimised gameplay then
passed on the clean Pi. The updated launcher uses that runtime library by
default while respecting a caller's explicit nonempty override. No Vulkan
development package is required.

For this particular point release only, the verified **pi.1** binary package
can be respun without a compiler:

```bash
python3 opennow-qt/packaging/pi/repack-pi1-to-pi2.py /path/to/opennow-pi_1.0.8-pi.1_arm64.deb
```

The script pins the original release's SHA-256, changes only its launcher,
Debian version and file-checksum metadata, and verifies that all other
payload files are byte-for-byte unchanged. A normal full rebuild at the
pi.2 source tag includes the same launcher fix.

The verification script inspects the Debian package and compares file paths
against the installed official package, checks ELF architecture and dynamic
links after extraction, checks the exact SDL3 bytes, and starts only the
packaged Rust core under a temporary profile to exercise its updater and
media/profile isolation. It does not attempt login or start a game. A failure
leaves the package under `build/pi-release/packages` for inspection and stops
before delivering it to Downloads.

## Test before installing

Close the original OpenNOW and any development clients normally using their
UI. Extract into a temporary directory, then start the package:

```bash
deb="$HOME/Downloads/opennow-pi_1.0.8-pi.2_arm64.deb"
testdir="$(mktemp -d)"
dpkg-deb -x "$deb" "$testdir"
"$testdir/usr/bin/opennow-pi"
```

This uses the Pi profile, not the official profile, and will require login
again. It is the same Pi profile the installed app will use later. Check the
window title, login, Settings > Raspberry Pi performance choices, persistence
across restart, Settings > Updates (disabled in-app checks; fork release
link), HEVC hardware-decode stream at 1080p60, and F8 mouse release/capture.
Choose the Pi optimised preset to activate the four earlier tested options;
the upstream-standard default has not been changed. The actual poll-rate
kernel configuration stays independent of the application.

Quit the extracted app before removing its temporary directory. Do not run
multiple GFN sessions at once for this test.

## Install and roll back

First inspect/simulate:

```bash
dpkg-deb -f "$deb" Package Version Architecture Depends
apt-get -s install "$deb"
```

If apt proposes removing the official `opennow` package, other unexpected
packages, or unexpectedly upgrading Qt/other system components, stop and
inspect the output. If satisfactory:

```bash
sudo apt install "$deb"
dpkg-query -W opennow opennow-pi
command -v opennow-qt opennow-pi
opennow-pi
```

The Pi package creates a separate OpenNOW Pi menu item. The official OpenNOW
menu item and `opennow-qt` command remain available. To remove only the fork:
`sudo apt remove opennow-pi`. That does not remove personal configuration.
Do not use `autoremove` as part of these tests.

## Distribution identity

- Package: `opennow-pi`; private runtime: `/usr/lib/opennow-pi`; launcher:
  `/usr/bin/opennow-pi`.
- Desktop ID: `io.github.gundofox.OpenNOWPi`; no upstream URL-handler claim.
- Core: `$XDG_CONFIG_HOME/OpenNOW-Pi` (default `~/.config/OpenNOW-Pi`).
  Legacy official-profile auto-selection is disabled. Qt uses its distinct
  application name for standard paths; its diagnostics match the core.
- Qt/core media: `OpenNOW-Pi` subdirectory of Pictures. Credential service
  IDs: `app.opennow.pi.auth`, `app.opennow.pi.auth.session-keys` and
  `app.opennow.pi.push`. No account secrets are intentionally migrated.
  The performance settings use the existing Pi-only INI file. Explicit
  developer data/media/core/environment overrides remain supported; do not
  set these to official-client locations.
- In-app upstream updater is disabled at the Rust core; updates are manual
  Pi Debian packages. Upstream GFN provider/protocol behavior is unchanged.
  Applications built without the CMake fork option retain ordinary upstream
  packaging and identity.

For later releases increment the Pi Debian revision when based on the same
upstream version; after merging a new upstream version, review the source
changes and repeat verification. Before publishing, ensure the Git commit
corresponding to the binary and license/notices (including the private SDL3
and upstream bundled native media components) are available with the release;
review any third-party source/redistribution obligations.
