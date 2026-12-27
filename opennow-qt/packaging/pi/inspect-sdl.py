#!/usr/bin/env python3
"""Read SDL version and compiled-in driver names without opening devices."""
import argparse
import ctypes
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("library", type=Path)
parser.add_argument("--require-version")
args = parser.parse_args()
sdl = ctypes.CDLL(str(args.library.resolve()))
sdl.SDL_GetVersion.restype = ctypes.c_int
sdl.SDL_GetRevision.restype = ctypes.c_char_p
version = sdl.SDL_GetVersion()
major, minor, patch = version // 1_000_000, (version // 1_000) % 1_000, version % 1_000
version_text = f"{major}.{minor}.{patch}"
print(f"SDL runtime version: {version_text}")
print(f"SDL revision: {sdl.SDL_GetRevision().decode('utf-8', errors='replace')}")
if args.require_version and version_text != args.require_version:
    raise SystemExit(f"Expected SDL {args.require_version}, found {version_text}")
for name in ("Video", "Audio"):
    count = getattr(sdl, f"SDL_GetNum{name}Drivers")
    count.restype = ctypes.c_int
    get_driver = getattr(sdl, f"SDL_Get{name}Driver")
    get_driver.argtypes = [ctypes.c_int]
    get_driver.restype = ctypes.c_char_p
    names = [get_driver(i).decode("utf-8", errors="replace") for i in range(count())]
    print(f"SDL {name.lower()} drivers: {', '.join(names)}")
    if name == "Video" and "wayland" not in names:
        print("Note: SDL Wayland video support is optional; Qt owns the display.")
