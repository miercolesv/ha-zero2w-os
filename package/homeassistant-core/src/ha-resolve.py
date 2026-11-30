#!/usr/bin/env python3
"""Resolve and cross-install Home Assistant Core for an aarch64 musl target.

Steps:
  1. Fetch the homeassistant wheel (pure Python) to read integration manifests.
  2. Walk the chosen integrations and their manifest dependencies, collecting
     pip requirements.
  3. Install homeassistant plus those requirements for the target platform
     (prebuilt wheels only) into a staging site-packages directory.

Only binary wheels are accepted: building native code for the target here
would silently produce host binaries.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HA_WHEELS_INDEX = "https://wheels.home-assistant.io/musllinux-index/"


def run(cmd: list[str], env: dict[str, str]) -> None:
    print("+", " ".join(cmd), flush=True)
    subprocess.run(cmd, check=True, env=env)


def read_domains(path: Path) -> list[str]:
    domains = []
    for line in path.read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            domains.append(line)
    return domains


def resolve(components: Path, wanted: list[str]) -> tuple[list[str], set[str]]:
    seen: set[str] = set()
    requirements: list[str] = []
    stack = list(wanted)
    while stack:
        domain = stack.pop()
        if domain in seen:
            continue
        manifest = components / domain / "manifest.json"
        if not manifest.is_file():
            sys.exit(f"error: unknown integration '{domain}'")
        seen.add(domain)
        data = json.loads(manifest.read_text())
        for req in data.get("requirements", []):
            if req not in requirements:
                requirements.append(req)
        stack.extend(data.get("dependencies", []))
    return requirements, seen


def prune_translations(ha_dir: Path, languages: list[str]) -> None:
    """Drop backend translations except the chosen languages (and English).

    Home Assistant falls back to English for any missing language.
    """
    keep = {"en", *languages}
    removed = 0
    for path in ha_dir.glob("components/*/translations/*.json"):
        lang = path.stem
        if lang in keep or lang.split("-")[0] in keep:
            continue
        removed += path.stat().st_size
        path.unlink()
    print(f"pruned {removed / 2**20:.0f} MiB of translations (kept {sorted(keep)})")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--version", required=True, help="homeassistant version")
    p.add_argument("--integrations", required=True, type=Path)
    p.add_argument("--work", required=True, type=Path, help="scratch directory")
    p.add_argument("--cache", required=True, type=Path, help="uv cache directory")
    p.add_argument("--python-version", required=True,
                   help="full target Python version, e.g. 3.14.10")
    p.add_argument("--languages", default="en",
                   help="space-separated translation languages to keep")
    p.add_argument("--platform", default="aarch64-unknown-linux-musl")
    p.add_argument("--extra-index-url", default=HA_WHEELS_INDEX)
    p.add_argument("--uv", default=shutil.which("uv") or "uv")
    args = p.parse_args()

    env = dict(os.environ, UV_CACHE_DIR=str(args.cache))
    env.pop("UV_PYTHON", None)
    work = args.work.resolve()
    src = work / "ha-src"
    site = work / "site-packages"
    for d in (src, site):
        shutil.rmtree(d, ignore_errors=True)
    work.mkdir(parents=True, exist_ok=True)

    pin = f"homeassistant=={args.version}"
    run([args.uv, "pip", "install", "--quiet", "--no-deps",
         "--python-version", args.python_version,
         "--target", str(src), pin], env)

    components = src / "homeassistant" / "components"
    reqs, domains = resolve(components, read_domains(args.integrations))
    print(f"{len(domains)} integrations resolved, {len(reqs)} extra requirements")

    req_file = work / "requirements.txt"
    req_file.write_text("\n".join([pin, *reqs]) + "\n")
    constraints = src / "homeassistant" / "package_constraints.txt"
    (work / "domains.txt").write_text("\n".join(sorted(domains)) + "\n")

    run([args.uv, "pip", "install",
         "--target", str(site),
         "--python-platform", args.platform,
         "--python-version", args.python_version,
         "--only-binary", ":all:",
         "--index-strategy", "unsafe-best-match",
         "--extra-index-url", args.extra_index_url,
         "--requirement", str(req_file),
         "--constraint", str(constraints)], env)

    prune_translations(site / "homeassistant", args.languages.split())

    # Console scripts carry a host-python shebang; only the native uv binary
    # is kept (Home Assistant runs it as "python -m uv").
    bindir = site / "bin"
    if bindir.is_dir():
        uv_bin = bindir / "uv"
        if uv_bin.is_file():
            shutil.move(str(uv_bin), str(work / "uv"))
        shutil.rmtree(bindir)
    if not (work / "uv").is_file():
        sys.exit("error: target uv binary missing from the install")


if __name__ == "__main__":
    main()
