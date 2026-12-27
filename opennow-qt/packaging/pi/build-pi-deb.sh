#!/usr/bin/env bash
# Build and verify an independent ARM64 package. Does not install or push.
set -euo pipefail
if (( EUID == 0 )); then echo "Run as your ordinary user, not sudo."; exit 1; fi
src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
sdk="$(realpath -- "${OPENNOW_PI_SDL_SDK:-$HOME/opennow-pi-diag-sdk/sdl3}")"
build="$src/build/pi-release"
out="${OPENNOW_PI_PACKAGE_OUT:-$HOME/Downloads}"
revision="${OPENNOW_PI_PACKAGE_REVISION:-1}"
jobs="${OPENNOW_PI_BUILD_JOBS:-4}"
for cmd in git cmake cpack ninja cargo python3 dpkg dpkg-deb dpkg-shlibdeps readelf ldd sha256sum; do
    command -v "$cmd" >/dev/null || { echo "Missing tool: $cmd"; exit 1; }
done
[[ "$(dpkg --print-architecture)" == arm64 && "$(uname -m)" == aarch64 ]] || { echo "Run on the ARM64 Pi."; exit 1; }
. /etc/os-release
[[ "${VERSION_CODENAME:-}" == trixie ]] || { echo "This package recipe targets Debian/Raspberry Pi OS Trixie."; exit 1; }
[[ "$revision" =~ ^[1-9][0-9]*$ && "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid revision or build jobs."; exit 1; }
[[ -f "$sdk/lib/libSDL3.so.0" ]] || { echo "Tested SDL3 SDK missing: $sdk"; exit 1; }
[[ -f "$sdk/lib/cmake/SDL3/SDL3Config.cmake" || -f "$sdk/lib/cmake/SDL3/sdl3-config.cmake" ]] || { echo "SDL3 SDK CMake config missing."; exit 1; }
git -C "$src" diff --check
git -C "$src" diff --cached --check
# Reuse the already published commit's identity, not a guessed/private email.
maintainer="${OPENNOW_PI_MAINTAINER:-$(git -C "$src" log -1 --format='%an <%ae>')}"
echo "Public package Maintainer: $maintainer"
echo "SDL3 SDK:"
sha256sum "$sdk/lib/libSDL3.so.0"
echo "=== Configure cleanly separated Pi release build ==="
cmake -S "$src/opennow-qt" -B "$build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DOPENNOW_PI_FORK=ON \
    -DOPENNOW_PI_PACKAGE_REVISION="$revision" \
    -DOPENNOW_PI_MAINTAINER="$maintainer" \
    -DOPENNOW_UPDATE_ED25519_PUBLIC_KEY= \
    -DCMAKE_PREFIX_PATH="$sdk" \
    -DSDL3_DIR="$sdk/lib/cmake/SDL3" \
    -DCARGO_EXECUTABLE="$(command -v cargo)"
echo "=== Build package binaries ==="
cmake --build "$build" --target opennow-qt --parallel "$jobs"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
echo "=== Build Debian package (no install) ==="
cpack --config "$build/CPackConfig.cmake" -G DEB -B "$tmp"
shopt -s nullglob
packages=("$tmp"/opennow-pi_*_arm64.deb)
[[ ${#packages[@]} -eq 1 ]] || { echo "Expected exactly one Pi package."; exit 1; }
deb="${packages[0]}"
version="$(dpkg-deb -f "$deb" Version)"
[[ "$version" == *"-pi.$revision" ]] || { echo "Unexpected package revision."; exit 1; }
echo "=== Verify extracted package ==="
# Keep an inspectable package in the release build even if the verification fails.
mkdir -p "$build/packages"
cp -- "$deb" "$build/packages/$(basename -- "$deb")"
deb="$build/packages/$(basename -- "$deb")"
python3 "$src/opennow-qt/packaging/pi/verify-pi-deb.py" "$deb" "$version" "$sdk/lib/libSDL3.so.0"
mkdir -p "$out"
destination="$out/$(basename -- "$deb")"
if [[ -e "$destination" ]] && ! cmp -s "$deb" "$destination"; then
    echo "A different package already exists at $destination; refusing to overwrite it."
    exit 1
fi
cp -- "$deb" "$destination"
(cd "$(dirname -- "$destination")" && sha256sum "$(basename -- "$destination")" > "$(basename -- "$destination").sha256")
echo "=== Ready for manual testing ==="
dpkg-deb -f "$destination" Package Version Architecture Depends
ls -lh "$destination"
sha256sum "$destination"
echo "Nothing has been installed, committed or pushed."
