#!/usr/bin/env python3
"""Check a finished disk image: everything a person should find, or an error.

Usage: check_dmg.py IMAGE.dmg VERSION
"""
import pathlib
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageSequence

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import art  # noqa: E402

NAME = "SolidCraft 98"
APP = NAME + ".app"
PROGRAM = "SolidCraft98"
OLDEST_MAC = "11.0"


def run(*command):
    done = subprocess.run([str(c) for c in command], capture_output=True)
    if done.returncode:
        raise SystemExit(f"{command[0]} failed: {(done.stderr or done.stdout).decode(errors='replace')}")
    return done.stdout


def layout_problems(ds_store):
    """What the window data that Finder reads is missing."""
    from ds_store import DSStore

    with tempfile.TemporaryDirectory() as folder:
        copy = pathlib.Path(folder) / "DS_Store"
        shutil.copy(ds_store, copy)
        with DSStore.open(str(copy), "r") as store:
            entries = {(e.filename, e.code.decode() if isinstance(e.code, bytes) else e.code): e.value for e in store}
    problems = []
    for name, place in {APP: art.APP_AT, "Applications": art.APPLICATIONS_AT}.items():
        if tuple(entries.get((name, "Iloc"), ()))[:2] != place:
            problems.append(f"{name} has no fixed place at {place}")
    window = entries.get((".", "bwsp")) or {}
    for bar in ("ShowToolbar", "ShowSidebar", "ShowStatusBar", "ShowPathbar", "ShowTabView"):
        if window.get(bar) is not False:
            problems.append(f"{bar} is not off")
    numbers = [int(n) for n in re.findall(r"-?\d+", window.get("WindowBounds", ""))]
    if len(numbers) != 4 or numbers[2] <= numbers[3]:
        problems.append("the window is not landscape")
    elif numbers[2] != art.SIZE[0] or numbers[3] < art.SIZE[1]:
        problems.append("the window does not have the picture's size")
    icons = entries.get((".", "icvp")) or {}
    if icons.get("backgroundType") != 2 or not icons.get("backgroundImageAlias"):
        problems.append("the window has no background picture")
    if icons.get("iconSize") != art.ICON:
        problems.append("the icons are not big")
    if icons.get("arrangeBy") != "none":
        problems.append("Finder may move the icons")
    return problems


def check(image, version):
    problems = []

    def need(ok, text):
        print(("ok       " if ok else "MISSING  ") + text, flush=True)
        if not ok:
            problems.append(text)

    need(version in image.name and image.name.endswith("-macOS-universal.dmg"), "version and system in the file name")
    run("hdiutil", "verify", image)
    need(True, "hdiutil verify")
    with tempfile.TemporaryDirectory(prefix="sc98-dmg-") as mount:
        said = plistlib.loads(run("hdiutil", "attach", "-readonly", "-nobrowse", "-plist", "-mountpoint", mount, image))
        try:
            top = pathlib.Path(mount)
            device = next(e["dev-entry"] for e in said["system-entities"] if e.get("mount-point"))
            volume = plistlib.loads(run("diskutil", "info", "-plist", device))["VolumeName"]
            need(volume == f"{NAME} {version}", f"volume name {NAME} {version} (found: {volume})")
            shown = sorted(e.name for e in top.iterdir() if not e.name.startswith("."))
            need(shown == ["Applications", APP], f"one app and Applications, nothing else (found: {', '.join(shown)})")
            link = top / "Applications"
            need(link.is_symlink() and str(link.readlink()) == "/Applications", "Applications link")
            for name, what, least in ((".DS_Store", "laid-out window", 1000), (".VolumeIcon.icns", "volume icon", 10_000),
                                      (".background.tiff", "own background picture", 10_000)):
                need((top / name).is_file() and (top / name).stat().st_size > least, what)
            if (top / ".DS_Store").is_file():
                for problem in layout_problems(top / ".DS_Store") or [None]:
                    need(problem is None, problem or "icons, window, and picture as designed")
            if (top / ".background.tiff").is_file():
                with Image.open(top / ".background.tiff") as picture:
                    sizes = sorted(page.size for page in ImageSequence.Iterator(picture))
                need(sizes == [tuple(n * k for n in art.SIZE) for k in (1, 2)], f"picture at 1x and 2x (found: {sizes})")
            app = top / APP
            if app.is_dir():
                check_app(app, version, need)
            big = {}
            for f in top.rglob("*"):
                if f.is_file() and not f.is_symlink() and f.stat().st_size > 5_000_000:
                    big.setdefault(f.stat().st_size, []).append(f.name)
            need(all(len(names) == 1 for names in big.values()), "nothing big shipped twice")
        finally:
            subprocess.run(["hdiutil", "detach", "-force", mount], check=False, capture_output=True)
    if problems:
        raise SystemExit(f"{image.name} misses {len(problems)}: " + "; ".join(problems))


def check_app(app, version, need):
    contents = app / "Contents"
    need((contents / "_CodeSignature" / "CodeResources").is_file(), "sealed code signature")
    run("codesign", "--verify", "--deep", "--strict", app)
    need(True, "the seal is whole")
    with (contents / "Info.plist").open("rb") as source:
        info = plistlib.load(source)
    need(info["CFBundleShortVersionString"] == version, "the app's version")
    need(info["CFBundleName"] == NAME, "the app's name")
    icon = contents / "Resources" / (info["CFBundleIconFile"] + ".icns")
    need(icon.is_file() and icon.stat().st_size > 10_000, "the app's icon")
    for name in ("LICENSE.txt", "NOTICE.txt", "Third-party licenses.txt"):
        need((contents / "Resources" / name).is_file(), name)
    program = contents / "MacOS" / PROGRAM
    kinds = run("lipo", "-archs", program).decode().split()
    need(sorted(kinds) == ["arm64", "x86_64"], f"Apple silicon and Intel (found: {' '.join(kinds)})")
    for kind in kinds:
        said = run("vtool", "-arch", kind, "-show-build", program).decode()
        oldest = re.search(r"(?:minos|version) (\d+\.\d+)", said)
        need(bool(oldest) and oldest.group(1) == OLDEST_MAC, f"{kind} runs on macOS {OLDEST_MAC} and newer")


if __name__ == "__main__":
    check(pathlib.Path(sys.argv[1]), sys.argv[2])
