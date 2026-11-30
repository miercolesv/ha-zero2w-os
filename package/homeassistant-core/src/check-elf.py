#!/usr/bin/env python3
"""Check native extensions in a site-packages tree against a target rootfs.

Fails if any ELF object is not AArch64, or needs a shared library that is
neither bundled next to it (auditwheel .libs dirs, $ORIGIN rpaths) nor
present in the target root filesystem.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

SYSTEM_LIB_DIRS = ("lib", "usr/lib", "lib64", "usr/lib64")


def readelf(tool: str, *args: str) -> str:
    return subprocess.run([tool, *args], capture_output=True, text=True,
                          check=True).stdout


def is_elf(path: Path) -> bool:
    try:
        with path.open("rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("site_packages", type=Path)
    p.add_argument("--sysroot", type=Path, required=True,
                   help="target root filesystem")
    p.add_argument("--readelf", default="readelf")
    args = p.parse_args()

    bundled: set[str] = set()
    objects: list[Path] = []
    for path in args.site_packages.rglob("*"):
        if path.is_file() and not path.is_symlink() and is_elf(path):
            objects.append(path)
            bundled.add(path.name)

    system: set[str] = set()
    for d in SYSTEM_LIB_DIRS:
        root = args.sysroot / d
        if root.is_dir():
            system.update(f.name for f in root.iterdir())

    errors = []
    for obj in objects:
        header = readelf(args.readelf, "-h", str(obj))
        if "AArch64" not in header:
            errors.append(f"{obj}: not an AArch64 object")
            continue
        dynamic = readelf(args.readelf, "-d", str(obj))
        for lib in re.findall(r"\(NEEDED\).*\[(.+?)\]", dynamic):
            if lib in bundled or lib in system:
                continue
            errors.append(f"{obj.relative_to(args.site_packages)}: needs {lib}")

    print(f"checked {len(objects)} ELF objects")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
