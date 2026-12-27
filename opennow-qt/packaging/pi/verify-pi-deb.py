#!/usr/bin/env python3
"""Verify the exact built package before installation. No root, no login."""
import hashlib
import json
import os
from pathlib import Path
import queue
import re
import subprocess
import sys
import tempfile
import threading

PACKAGE = "opennow-pi"
DESKTOP = "io.github.gundofox.OpenNOWPi"
RUNTIME = "usr/lib/opennow-pi"
REQUIRED = {
    "usr/bin/opennow-pi",
    f"{RUNTIME}/opennow-qt",
    f"{RUNTIME}/opennow-core",
    f"{RUNTIME}/opennow-streamer",
    f"{RUNTIME}/opennow-acceptance-verify",
    f"{RUNTIME}/libSDL3.so.0",
    f"{RUNTIME}/libopennow_streamer_ffi.so",
    f"usr/share/applications/{DESKTOP}.desktop",
    f"usr/share/metainfo/{DESKTOP}.metainfo.xml",
    f"usr/share/doc/{PACKAGE}/LICENSE",
    f"usr/share/doc/{PACKAGE}/copyright",
    f"usr/share/doc/{PACKAGE}/THIRD_PARTY_NOTICES",
    f"usr/share/doc/{PACKAGE}/SDL3-LICENSE.txt",
}

def require(condition, message):
    if not condition:
        raise RuntimeError(message)

def cmd(*args):
    return subprocess.check_output([str(a) for a in args], text=True).strip()

def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()

def allowed(path):
    if path in REQUIRED or path.startswith(f"usr/share/doc/{PACKAGE}/"):
        return True
    return re.fullmatch(
        rf"usr/share/icons/hicolor/(?:[0-9]+x[0-9]+|scalable)/apps/{re.escape(DESKTOP)}\.(?:png|svg)",
        path,
    ) is not None

def check_layout(root, stock):
    files = {p.relative_to(root).as_posix() for p in root.rglob("*")
             if p.is_symlink() or not p.is_dir()}
    require(REQUIRED <= files, f"Missing files: {sorted(REQUIRED - files)}")
    require(all(allowed(p) for p in files), f"Unexpected paths: {sorted(p for p in files if not allowed(p))}")
    require(not any((root / p).is_symlink() for p in files), "Unexpected symlink in package")
    require(not (files & stock), f"Stock file collision: {sorted(files & stock)}")
    desktop = (root / f"usr/share/applications/{DESKTOP}.desktop").read_text()
    require("MimeType=" not in desktop, "Fork must not claim the upstream URL handler")
    require("Exec=opennow-pi\n" in desktop, "Wrong desktop launcher")
    print(f"PASS: {len(files)} private package files; no stock file collisions")

def probe_core(binary, tmp, version):
    home = tmp / "profile"
    config = home / "config"
    pictures = home / "pictures"
    # A legacy stock profile must not be selected or touched.
    legacy = config / "opennow"
    legacy.mkdir(parents=True)
    official = config / "OpenNOW"
    official.mkdir()
    for directory in (legacy, official):
        (directory / "sentinel").write_text("do not touch\n")
    pictures.mkdir()
    env = dict(os.environ)
    for key in ("OPENNOW_DATA_DIR", "OPENNOW_UPDATE_PLAN", "OPENNOW_UPDATE_NONCE",
                "OPENNOW_APP_EXECUTABLE", "OPENNOW_APP_PID", "LD_LIBRARY_PATH", "LD_PRELOAD"):
        env.pop(key, None)
    env.update(HOME=str(home), XDG_CONFIG_HOME=str(config),
               XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
               XDG_STATE_HOME=str(home / "state"), OPENNOW_PICTURES_DIR=str(pictures))
    # No requests to login, authenticate, or start a stream are made.
    errpath = tmp / "core-stderr.log"
    with errpath.open("w+") as err, subprocess.Popen(
        [str(binary)], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=err, text=True, bufsize=1, env=env
    ) as process:
        lines = queue.Queue()
        def reader():
            try:
                for line in process.stdout:
                    lines.put(json.loads(line))
            except Exception as error:
                lines.put(error)
            finally:
                lines.put(None)
        threading.Thread(target=reader, daemon=True).start()
        serial = 0
        def rpc(method, params=None, ok=True):
            nonlocal serial
            import time
            serial += 1
            ident = str(serial)
            process.stdin.write(json.dumps({"type": "request", "id": ident,
                                            "method": method, "params": params or {}}) + "\n")
            process.stdin.flush()
            deadline = time.monotonic() + 20
            while True:
                remaining = deadline - time.monotonic()
                require(remaining > 0, f"Timed out waiting for {method}")
                try:
                    value = lines.get(timeout=remaining)
                except queue.Empty:
                    raise RuntimeError(f"Timed out waiting for {method}") from None
                require(isinstance(value, dict), f"Core exited or emitted invalid JSON during {method}")
                if value.get("type") == "response" and value.get("id") == ident:
                    require(value.get("ok") is ok, f"Unexpected response to {method}: {value}")
                    return value.get("result") if ok else value.get("error")
        try:
            hello = rpc("core.hello", {"protocolVersion": 6, "shell": "qt", "shellVersion": version})
            require(hello.get("protocolVersion") == 6, "Wrong core protocol")
            require(hello.get("coreVersion") == version, "Wrong core version")
            for method in ("updater.state.get", "updater.check"):
                state = rpc(method)
                require(state.get("status") == "unsupported", f"{method}: updater not disabled")
                require(state.get("updateSource") == "pi-package", "Wrong update source")
                require(all(state.get(x) is False for x in ("canCheck", "canDownload", "canInstall")),
                        f"{method}: update actions enabled")
                require(state.get("releaseUrl") == "https://github.com/gundofox/OpenNOW-Pi/releases",
                        "Wrong releases URL")
            for method, params in (("updater.download", {}), ("updater.install", {"confirmed": True})):
                result = rpc(method, params, ok=False)
                require("OpenNOW Pi is updated using its own Debian packages" in result.get("message", ""),
                        f"{method}: wrong rejection: {result}")
            media = rpc("media.root.get")
            require(Path(media["path"]) == pictures / "OpenNOW-Pi", f"Wrong media directory: {media}")
            require((config / "OpenNOW-Pi" / "core.lock").exists(), "Fork data directory not used")
            for directory in (legacy, official):
                require(list(directory.iterdir()) == [directory / "sentinel"], "Stock data directory touched")
                require((directory / "sentinel").read_text() == "do not touch\n", "Stock sentinel modified")
        finally:
            process.stdin.close()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
            err.seek(0)
            if process.returncode:
                print(f"Core exit status: {process.returncode}; stderr: {err.read()[-4000:]}", file=sys.stderr)
        require(process.returncode == 0, "Core did not shut down cleanly")
    print("PASS: packaged core handshake; updater check/download/install blocked; isolated data and media")

def main():
    if len(sys.argv) != 4:
        raise RuntimeError("Usage: verify-pi-deb.py PACKAGE.deb EXPECTED_VERSION SDL3_SO")
    deb, version, sdl = Path(sys.argv[1]).resolve(), sys.argv[2], Path(sys.argv[3]).resolve()
    for field, expected in (("Package", PACKAGE), ("Version", version), ("Architecture", "arm64")):
        require(cmd("dpkg-deb", "-f", deb, field) == expected, f"Wrong Debian {field}")
    for field in ("Conflicts", "Replaces", "Provides", "Breaks"):
        require(not cmd("dpkg-deb", "-f", deb, field), f"Unexpected Debian {field} field")
    print("PASS: package name, version, architecture and coexistence metadata")
    stock = set()
    result = subprocess.run(["dpkg-query", "-L", "opennow"], capture_output=True, text=True)
    if result.returncode == 0:
        stock = {p.lstrip("/") for p in result.stdout.splitlines()
                 if p.startswith("/") and (Path(p).is_symlink() or not Path(p).is_dir())}
    with tempfile.TemporaryDirectory(prefix="opennow-pi-verify-") as folder:
        temp = Path(folder)
        root = temp / "payload"
        root.mkdir()
        subprocess.run(["dpkg-deb", "-x", str(deb), str(root)], check=True)
        check_layout(root, stock)
        runtime = root / RUNTIME
        require(digest(runtime / "libSDL3.so.0") == digest(sdl), "Bundled SDL3 differs from build SDK")
        for name in ("opennow-qt", "opennow-core", "opennow-streamer",
                     "opennow-acceptance-verify", "libSDL3.so.0", "libopennow_streamer_ffi.so"):
            binary = runtime / name
            require("AArch64" in cmd("readelf", "-h", binary), f"Not ARM64: {name}")
            dynamic = cmd("readelf", "-d", binary)
            for line in dynamic.splitlines():
                if "(RPATH)" in line or "(RUNPATH)" in line:
                    require("[$ORIGIN]" in line, f"Non-private runtime path in {name}: {line}")
            env = dict(os.environ)
            env.pop("LD_LIBRARY_PATH", None)
            env.pop("LD_PRELOAD", None)
            links = subprocess.run(["ldd", str(binary)], text=True, capture_output=True, env=env)
            require(links.returncode == 0 and "not found" not in links.stdout,
                    f"Unresolved dependencies in {name}: {links.stdout}\n{links.stderr}")
            if name == "opennow-qt":
                for lib in ("libSDL3.so.0", "libopennow_streamer_ffi.so"):
                    require(f"{lib} => {runtime / lib}" in links.stdout,
                            f"{lib} did not resolve from the extracted package")
        print("PASS: ARM64 ELF, exact SDL3, private runtime link paths and resolved dependencies")
        probe_core(runtime / "opennow-core", temp, version.split("-pi.")[0])
    print("All package verification checks passed.")

if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"VERIFY FAILED: {error}", file=sys.stderr)
        sys.exit(1)
