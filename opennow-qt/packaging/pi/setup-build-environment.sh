#!/usr/bin/env bash
# Clean-machine build setup. No installation without the explicit --install flag.
set -euo pipefail
if (( EUID == 0 )); then echo "Run as a normal user, not sudo."; exit 1; fi
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
sdk="$(realpath -m -- "${OPENNOW_PI_SDL_SDK:-$HOME/opennow-pi-diag-sdk/sdl3}")"
rust=1.101.0
qt=6.8.2
sdl=3.2.30
# Same pinned source archive and hash as upstream's packaging/qt-sdk/windows_app_qualification.py
sdl_sha256=4c3b09330d866dc52eb65b66259a6684ad387252ca8c57901b3a2b534eb42e3d
jobs="${OPENNOW_PI_BUILD_JOBS:-4}"
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid build jobs."; exit 1; }
[[ $# -eq 1 && ( "$1" == --check || "$1" == --install ) ]] || {
    echo "Usage: bash $0 --check | --install"; exit 2;
}
[[ "$(uname -m)" == aarch64 && "$(dpkg --print-architecture)" == arm64 ]] || {
    echo "Requires a 64-bit Raspberry Pi OS ARM64 installation."; exit 1;
}
. /etc/os-release
[[ "${VERSION_CODENAME:-}" == trixie ]] || {
    echo "This recipe is for Raspberry Pi OS / Debian 13 Trixie."; exit 1;
}
mapfile -t packages < <(grep -E '^[a-z0-9][a-z0-9+.-]*$' "$here/build-packages.txt")
echo "Target: Linux ARM64 Trixie; Qt $qt, Rust $rust, SDL $sdl"
echo "SDK path: $sdk"
if [[ "$1" == --check ]]; then
    echo "=== Installed dependency versions (read-only) ==="
    for pkg in "${packages[@]}"; do
        if value="$(dpkg-query -W -f='${db:Status-Abbrev} ${Version}' "$pkg" 2>/dev/null)" && [[ "$value" == ii* ]]; then
            printf '%-34s %s\n' "$pkg" "${value#ii }"
        else
            printf '%-34s %s\n' "$pkg" "not installed (setup recipe may add it)"
        fi
    done
    if command -v rustc >/dev/null; then rustc --version || true; fi
    if command -v qmake6 >/dev/null; then qmake6 -query QT_VERSION || true; fi
    if [[ -f "$sdk/lib/libSDL3.so.0" ]]; then
        sha256sum "$sdk/lib/libSDL3.so.0"
    else
        echo "Local SDL SDK not present."
    fi
    echo "Read-only check finished; no packages or settings changed."
    exit 0
fi

echo "The following step updates APT's index and offers installation of development dependencies."
echo "Review the APT confirmation and do not accept unexpected removals."
sudo apt-get update
sudo apt-get install "${packages[@]}"
# Install exactly the tested toolchain for the current user; leave default unchanged.
rustup toolchain install "$rust" --profile minimal
rustup run "$rust" rustc --version
installed_qt="$(qmake6 -query QT_VERSION)"
[[ "$installed_qt" == "$qt" ]] || {
    echo "Qt is $installed_qt rather than tested $qt. Do not downgrade blindly; review and requalify the package."
    exit 1
}
if [[ -e "$sdk" || -L "$sdk" ]]; then
    echo "An SDK already exists; preserving it."
    [[ -f "$sdk/lib/libSDL3.so.0" && -d "$sdk/lib/cmake/SDL3" ]] || {
        echo "Existing SDK incomplete. Choose a different OPENNOW_PI_SDL_SDK path."
        exit 1
    }
else
    mkdir -p "$(dirname -- "$sdk")"
    tmp="$(mktemp -d "$(dirname -- "$sdk")/.sdl-build.XXXXXXXX")"
    trap 'rm -rf -- "$tmp"' EXIT
    archive="$tmp/SDL3-$sdl.tar.gz"
    echo "=== Download pinned SDL source archive ==="
    curl --fail --show-error --location --proto '=https' --tlsv1.2 --retry 3 \
      --output "$archive" "https://github.com/libsdl-org/SDL/releases/download/release-$sdl/SDL3-$sdl.tar.gz"
    printf '%s  %s\n' "$sdl_sha256" "$archive" | sha256sum --check
    tar -xzf "$archive" -C "$tmp"
    cmake -S "$tmp/SDL3-$sdl" -B "$tmp/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$sdk" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST_LIBRARY=OFF \
        -DSDL_INSTALL_CMAKEDIR_ROOT=lib/cmake/SDL3
    cmake --build "$tmp/build" --parallel "$jobs"
    # Stage outside the final SDK; never replace a known-good SDK.
    DESTDIR="$tmp/stage" cmake --install "$tmp/build"
    staged="$tmp/stage$sdk"
    [[ -f "$staged/lib/libSDL3.so.0" && -d "$staged/lib/cmake/SDL3" ]] || {
        echo "SDL install layout differs from expected. Stopping."; exit 1;
    }
    [[ ! -e "$sdk" && ! -L "$sdk" ]] || { echo "SDK appeared while building; refusing replacement."; exit 1; }
    mv -T --no-clobber -- "$staged" "$sdk"
    [[ ! -e "$staged" ]] || { echo "SDK was not installed; destination exists."; exit 1; }
fi

python3 "$here/inspect-sdl.py" "$sdk/lib/libSDL3.so.0" --require-version "$sdl"
sha256sum "$sdk/lib/libSDL3.so.0"
echo "Setup finished. Build with:"
printf 'OPENNOW_PI_SDL_SDK=%q rustup run %s bash %q\n' "$sdk" "$rust" "$here/build-pi-deb.sh"
echo "This setup recipe still needs a clean-machine qualification; the rebuilt binary need not match the previously tested binary byte-for-byte."
