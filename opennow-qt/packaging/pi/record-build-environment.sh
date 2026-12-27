#!/usr/bin/env bash
# Print a narrow, public-safe record of the build tools and SDL binary.
# No account details, machine identifiers, home paths or full environment.
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
sdk="${OPENNOW_PI_SDL_SDK:-$HOME/opennow-pi-diag-sdk/sdl3}"
. /etc/os-release
echo "Distribution: ${PRETTY_NAME:-unknown}"
echo "Architecture: $(dpkg --print-architecture)"
echo "Qt: $(qmake6 -query QT_VERSION)"
rustc --version
cargo --version
cmake --version | sed -n '1p'
g++ --version | sed -n '1p'
printf 'Ninja: '; ninja --version
printf 'SDL3 shared library SHA-256: '; sha256sum "$sdk/lib/libSDL3.so.0" | cut -d ' ' -f1
python3 "$here/inspect-sdl.py" "$sdk/lib/libSDL3.so.0" --require-version 3.2.30
echo
echo "Original SDL CMake flags, if a build cache still exists next to the SDK:"
found=0
while IFS= read -r -d '' cache; do
    if grep -Eq '^(CMAKE_PROJECT_NAME:STATIC=SDL3|SDL3_SOURCE_DIR:STATIC=)' "$cache"; then
        found=$((found + 1))
        printf 'SDL build cache %s (bool flags only, no paths):\n' "$found"
        grep -E '^(SDL_[A-Za-z0-9_]+:BOOL=(ON|OFF|TRUE|FALSE|1|0)|CMAKE_BUILD_TYPE:STRING=(Release|RelWithDebInfo|Debug|MinSizeRel))$' "$cache" | LC_ALL=C sort || true
    fi
done < <(find "$(dirname -- "$sdk")" -maxdepth 4 -type f -name CMakeCache.txt -print0)
if (( found == 0 )); then echo "No SDL build cache found; setup recipe was reconstructed from the pinned archive and known toolchain."; fi
echo
echo "Dependency versions observed on the tested system (not automatic downgrade pins):"
while IFS= read -r pkg; do
    [[ "$pkg" =~ ^[a-z0-9][a-z0-9+.-]*$ ]] || continue
    if value="$(dpkg-query -W -f='${db:Status-Abbrev} ${Version}' "$pkg" 2>/dev/null)" && [[ "$value" == ii* ]]; then
        printf '%s\t%s\n' "$pkg" "${value#ii }"
    else
        printf '%s\t%s\n' "$pkg" "not installed"
    fi
done < "$here/build-packages.txt"
