"""Builds the add-on zip and uploads it to CurseForge.

    python3 tools/release.py build                 only make the zip
    python3 tools/release.py check                 also test the key and the game version
    python3 tools/release.py publish 0.3.3 beta    upload; the version has to match the .toc

The key comes from the CF_API_KEY environment variable. It is never printed.
Upload rules: https://support.curseforge.com/support/solutions/articles/9000197321
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDON = "RaidNightPrep"
SITE = os.environ.get("CF_SITE", "https://wow.curseforge.com")
FOREVER = 88568  # CurseForge's id for the WoW: Forever group of game versions


def stop(why):
    sys.exit("Stopped: " + why)


def toc():
    text = (ROOT / ADDON / f"{ADDON}.toc").read_text()
    return dict(re.findall(r"^## ([\w-]+): (.+?)\s*$", text, re.M))


def changes(version):
    """The part of CHANGELOG.md about this version."""
    text = (ROOT / "CHANGELOG.md").read_text()
    found = re.search(rf"^## {re.escape(version)}\n(.*?)(?=^## |\Z)", text, re.M | re.S)
    if not found or not found.group(1).strip():
        stop(f"CHANGELOG.md says nothing about {version}.")
    return found.group(1).strip()


def build(version):
    out = ROOT / "dist"
    out.mkdir(exist_ok=True)
    path = out / f"{ADDON}-{version}.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for file in sorted((ROOT / ADDON).iterdir()):
            z.write(file, f"{ADDON}/{file.name}")
    return path


def call(path, *args):
    """One request. No retries: a repeated upload would make a second file."""
    key = os.environ.get("CF_API_KEY", "").strip()
    if not key:
        stop("there is no CF_API_KEY.")
    with tempfile.NamedTemporaryFile() as body:
        # The key goes in through standard input, so it is not in the process list.
        run = subprocess.run(
            ["curl", "-sS", "--max-time", "120", "-K", "-", "-o", body.name, "-w", "%{http_code}", *args, SITE + path],
            input=f'header = "X-Api-Token: {key}"\n', capture_output=True, text=True)
        text = Path(body.name).read_text(errors="replace")
    if run.returncode or run.stdout != "200":
        stop(f"CurseForge answered {run.stdout} {run.stderr.strip()} {text[:300]}")
    try:
        return json.loads(text)
    except ValueError:
        stop("CurseForge sent something that is not JSON.")


def game_version(interface):
    number = int(interface)
    name = f"{number // 10000}.{number // 100 % 100}.{number % 100}"
    known = {v["name"]: v["id"] for v in call("/api/game/wow/versions") if v["gameVersionTypeID"] == FOREVER}
    if name not in known:
        stop(f"CurseForge has no WoW: Forever version {name}. It has: {', '.join(sorted(known)) or 'none'}.")
    return name, known[name]


def main(args):
    action = args[0] if args else ""
    if action not in ("build", "check", "publish"):
        sys.exit(__doc__)
    info = toc()
    version, project = info["Version"], info.get("X-Curse-Project-ID", "")
    if action == "publish":
        if len(args) != 3 or args[2] not in ("alpha", "beta", "release"):
            sys.exit(__doc__)
        if args[1] != version:
            stop(f"you asked for {args[1]}, but the add-on is at {version}.")
    log = changes(version)
    zipped = build(version)
    print(f"Built {zipped.name}")
    if action == "build":
        return
    if not project.isdigit():
        stop("the .toc has no X-Curse-Project-ID yet.")
    name, game = game_version(info["Interface"])
    print(f"Key accepted. Game version: WoW: Forever {name}. Project: {project}.")
    if action == "check":
        print("Nothing was uploaded.")
        return
    metadata = {"displayName": version, "changelog": log, "changelogType": "markdown",
                "gameVersions": [game], "releaseType": args[2]}
    done = call(f"/api/projects/{project}/upload-file",
                "--form-string", "metadata=" + json.dumps(metadata), "-F", f"file=@{zipped}")
    print(f"Uploaded {version} as {args[2]}. CurseForge file {done.get('id')}.")


if __name__ == "__main__":
    main(sys.argv[1:])
