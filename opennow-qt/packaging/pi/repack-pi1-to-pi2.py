#!/usr/bin/env python3
"""Respin the exact tested pi.1 package with the pi.2 launcher, no compiler."""
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

SOURCE_SHA256 = "e7a23a377f84922fd25acd0c0551958c200c47c62a5cbf5d4f159d0c858c6bc3"
PACKAGE = "opennow-pi"
OLD_VERSION = "1.0.8-pi.1"
NEW_VERSION = "1.0.8-pi.2"
LAUNCHER = "usr/bin/opennow-pi"
ALLOWED_CHANGES = {LAUNCHER, "DEBIAN/control", "DEBIAN/md5sums"}


def require(condition, error):
    if not condition:
        raise RuntimeError(error)


def sha256(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def run(*args, **kwargs):
    subprocess.run([str(a) for a in args], check=True, **kwargs)


def field(path, name):
    return subprocess.check_output(
        ["dpkg-deb", "-f", str(path), name], text=True
    ).strip()


def inventory(root):
    """Include modes, symlinks, directories and file hashes, not timestamps."""
    entries = {}
    for path in root.rglob("*"):
        rel = path.relative_to(root).as_posix()
        mode = stat.S_IMODE(path.lstat().st_mode)
        if path.is_symlink():
            entries[rel] = ("symlink", mode, os.readlink(path))
        elif path.is_file():
            entries[rel] = ("file", mode, sha256(path))
        elif path.is_dir():
            entries[rel] = ("directory", mode)
        else:
            raise RuntimeError(f"Unexpected special file: {rel}")
    return entries


def verify_md5(root):
    run("md5sum", "-c", "--quiet", "DEBIAN/md5sums", cwd=root)


def repack(original, output, launcher, expected_sha=SOURCE_SHA256):
    require(original.is_file(), f"Input package missing: {original}")
    require(sha256(original) == expected_sha,
            "Original archive SHA-256 differs from the known-good pi.1 release")
    for name, expected in (("Package", PACKAGE), ("Architecture", "arm64"),
                           ("Version", OLD_VERSION)):
        require(field(original, name) == expected, f"Unexpected original {name}")
    checksum = output.with_name(output.name + ".sha256")
    require(not output.exists() and not checksum.exists(),
            f"Refusing to overwrite {output.name} or its checksum")
    require(launcher.is_file(), f"Missing replacement launcher: {launcher}")
    run("sh", "-n", launcher)
    print("PASS: original package hash, name, architecture, version")
    with tempfile.TemporaryDirectory(prefix=".opennow-pi2-", dir=output.parent) as tmp:
        tmp = Path(tmp)
        root = tmp / "original"
        run("dpkg-deb", "-R", original, root)
        before = inventory(root)
        verify_md5(root)
        require((root / LAUNCHER).is_file() and not (root / LAUNCHER).is_symlink(),
                "Original launcher missing or not a regular file")
        new_launcher = launcher.read_bytes()
        require(new_launcher != (root / LAUNCHER).read_bytes(),
                "The new launcher is identical to the original")
        # Keep existing file permissions, replace only its content.
        (root / LAUNCHER).write_bytes(new_launcher)
        control = root / "DEBIAN/control"
        text = control.read_bytes()
        old_line = f"Version: {OLD_VERSION}\n".encode()
        require(text.count(old_line) == 1, "Unexpected Version in DEBIAN/control")
        control.write_bytes(text.replace(old_line, f"Version: {NEW_VERSION}\n".encode()))
        checksums = root / "DEBIAN/md5sums"
        text = checksums.read_bytes()
        md5 = hashlib.md5(new_launcher, usedforsecurity=False).hexdigest().encode()
        pattern = rb"(?m)^[0-9a-f]{32}( [ *](?:\./)?usr/bin/opennow-pi)$"
        text, matches = re.subn(pattern, lambda match: md5 + match.group(1), text)
        require(matches == 1, "Expected exactly one launcher entry in DEBIAN/md5sums")
        checksums.write_bytes(text)
        verify_md5(root)
        candidate = tmp / output.name
        run("dpkg-deb", "--build", "--root-owner-group", root, candidate)
        final = tmp / "final"
        run("dpkg-deb", "-R", candidate, final)
        verify_md5(final)
        after = inventory(final)
        require(before.keys() == after.keys(), "Package file list changed")
        changed = {name for name in before if before[name] != after[name]}
        require(changed == ALLOWED_CHANGES, f"Unexpected changed paths: {sorted(changed)}")
        require((final / LAUNCHER).read_bytes() == new_launcher,
                "Packaged launcher differs from source")
        require(field(candidate, "Version") == NEW_VERSION, "Wrong new package version")
        for name in ("Package", "Architecture", "Depends", "Conflicts", "Replaces",
                     "Provides", "Breaks", "Maintainer"):
            require(field(original, name) == field(candidate, name),
                    f"Unexpected change to {name}")
        print("PASS: exact same payload paths, modes and bytes except the launcher")
        print("PASS: only the package version and launcher checksum changed in control metadata")
        print("PASS: package MD5 inventory verified; existing runtime dependencies unchanged")
        # Same-filesystem hard link avoids silently overwriting a file that
        # appeared after the initial check. Temporary directory can be removed.
        os.link(candidate, output)
        digest = sha256(output)
        with checksum.open("x", encoding="ascii") as file:
            file.write(f"{digest}  {output.name}\n")
    print(f"Package: {output}")
    print(f"SHA-256: {digest}")
    print("No packages installed, source changes committed or releases published.")


def main():
    if len(sys.argv) > 2:
        raise RuntimeError("Usage: repack-pi1-to-pi2.py [path/to/pi.1.deb]")
    if os.geteuid() == 0:
        raise RuntimeError("Run as your normal user, not sudo")
    default = Path.home() / "Downloads/OpenNOW-Pi-Test/opennow-pi_1.0.8-pi.1_arm64.deb"
    original = Path(sys.argv[1]).expanduser().resolve() if len(sys.argv) == 2 else default
    output = original.parent / "opennow-pi_1.0.8-pi.2_arm64.deb"
    launcher = Path(__file__).resolve().with_name("opennow-pi")
    repack(original, output, launcher)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"REPACK FAILED: {error}", file=sys.stderr)
        sys.exit(1)
