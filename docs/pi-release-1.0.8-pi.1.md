# OpenNOW Pi 1.0.8-pi.1 — first ARM64 pre-release

Community fork of OpenNOW v1.0.8, intended for the Raspberry Pi 5 running
64-bit Raspberry Pi OS / Debian 13 (Trixie). Not an official NVIDIA or OpenNOW
upstream release.

## Installation

Download `opennow-pi_1.0.8-pi.1_arm64.deb` and its `.sha256` file from the
release assets. In a terminal in the download directory:

```sh
sha256sum -c opennow-pi_1.0.8-pi.1_arm64.deb.sha256
sudo apt update
apt-get -s install ./opennow-pi_1.0.8-pi.1_arm64.deb
sudo apt install ./opennow-pi_1.0.8-pi.1_arm64.deb
```

Review the simulation before accepting package changes. The independent
`opennow-pi` package can coexist with upstream OpenNOW. Select the
**Pi optimised** performance preset in the application's settings for the
tested rendering and Wayland mouse options. Login is separate from the
upstream client; the upstream in-app updater is disabled in the fork.
The 1000 Hz mouse-polling setting, if wanted, is an OS configuration, not
a change made by the installer.

## Qualification and limitations

- Built on Raspberry Pi 5 (16 GB), 64-bit Raspberry Pi OS / Debian 13
  Trixie, Qt 6.8.2, using the locally built SDL 3.2.30.
- Automated package metadata, private library linkage, core handshake,
  updater, data and media isolation checks all passed.
- Manual installation/coexistence, login, settings persistence, rendering
  and captured-mouse tests passed on the existing development Pi.
- Clean Raspberry Pi OS install and clean-machine source rebuild have not
  yet been validated. Marked pre-release pending those checks.
- This is the desktop package; the separate console/kiosk configuration is
  not included. Raspberry Pi OS Lite needs a graphical session plus the
  appropriate graphics/audio/input environment.

Tested package SHA-256:
`e7a23a377f84922fd25acd0c0551958c200c47c62a5cbf5d4f159d0c858c6bc3`

The source is available in this repository at the release tag. See
[Pi packaging and recovery](../opennow-qt/packaging/pi/README.md) for rebuilding
and creating future packages. The release package retains the upstream
license and third-party notices; the SDL source archive checksum is pinned
in the setup script.
