#!/usr/bin/env python3
"""Make "SolidCraft 98.app" and its disk image with the designed window.

Usage: bundle.py --arm BINARY --intel BINARY --version 1.4.0 --out DIR

The layout is written without Finder, so this works on a Mac without a screen.
There is no plain window to fall back to: a missing piece is an error.
"""
import argparse
import hashlib
import pathlib
import plistlib
import shutil
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import art  # noqa: E402
import check_dmg  # noqa: E402

NAME = "SolidCraft 98"
APP = NAME + ".app"
PROGRAM = "SolidCraft98"
OLDEST_MAC = "11.0"
TITLE_BAR = 28


def run(*command):
    print("+", *command, flush=True)
    subprocess.run([str(c) for c in command], check=True)


def info(version):
    return {
        "CFBundleAllowMixedLocalizations": True,  # the system's file windows speak the person's language
        "CFBundleDevelopmentRegion": "en",
        "CFBundleDisplayName": NAME,
        "CFBundleExecutable": PROGRAM,
        "CFBundleIconFile": PROGRAM,
        "CFBundleIdentifier": "io.github.raykholo.solidcraft98",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": NAME,
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": version,
        "CFBundleVersion": version,
        "LSApplicationCategoryType": "public.app-category.graphics-design",
        "LSMinimumSystemVersion": OLDEST_MAC,
        "NSDocumentsFolderUsageDescription": "SolidCraft 98 keeps your parts in the folder \"SolidCraft 98\" in Documents.",
        "NSHighResolutionCapable": True,
        "NSHumanReadableCopyright": "Copyright (c) 2026 SolidCraft 98 contributors. MIT License. "
                                    "SolidCraft 98 is a parody. It is not affiliated with, endorsed by, "
                                    "or a replacement for SolidCraft.",
        "NSPrincipalClass": "NSApplication",
    }


def make_app(args, work):
    app = work / APP
    shutil.rmtree(app, ignore_errors=True)
    resources = app / "Contents" / "Resources"
    program = app / "Contents" / "MacOS" / PROGRAM
    resources.mkdir(parents=True)
    program.parent.mkdir()
    run("lipo", "-create", args.arm, args.intel, "-output", program)
    program.chmod(0o755)
    with (app / "Contents" / "Info.plist").open("wb") as out:
        plistlib.dump(info(args.version), out)
    (app / "Contents" / "PkgInfo").write_text("APPL????")
    run("iconutil", "--convert", "icns", "--output", resources / f"{PROGRAM}.icns", work / f"{PROGRAM}.iconset")
    shutil.copy(ROOT / "LICENSE", resources / "LICENSE.txt")
    shutil.copy(ROOT / "NOTICE", resources / "NOTICE.txt")
    run(sys.executable, HERE / "licenses.py", resources / "Third-party licenses.txt")
    run("xattr", "-cr", app)
    run("codesign", "--force", "--sign", "-", "--timestamp=none", app)
    run("codesign", "--verify", "--deep", "--strict", app)
    said = subprocess.run([str(program), "--version"], check=True, capture_output=True, text=True).stdout.strip()
    if said != f"{NAME} {args.version}":
        raise SystemExit(f"bundle: the program says {said!r}, not version {args.version}")
    return app


def make_image(app, args, work):
    import dmgbuild
    from dmgbuild.core import DMGError

    image = args.out / f"SolidCraft98-{args.version}-macOS-universal.dmg"
    width, height = art.SIZE
    settings = {
        "format": "UDZO",
        "filesystem": "HFS+",
        "files": [str(app)],
        "symlinks": {"Applications": "/Applications"},
        # No hide_extensions: it writes Finder information onto the app, which breaks its seal.
        "icon": str(app / "Contents" / "Resources" / f"{PROGRAM}.icns"),
        # dmg@2x.png beside it goes into the same picture, for sharp screens.
        "background": str(work / "dmg.png"),
        "default_view": "icon-view",
        "window_rect": ((200, 160), (width, height + TITLE_BAR)),
        "icon_size": art.ICON,
        "text_size": 15,
        "icon_locations": {APP: art.APP_AT, "Applications": art.APPLICATIONS_AT},
        "show_toolbar": False,
        "show_sidebar": False,
        "show_status_bar": False,
        "show_tab_view": False,
        "show_pathbar": False,
    }
    for attempt in range(1, 4):
        image.unlink(missing_ok=True)
        try:
            dmgbuild.build_dmg(str(image), f"{NAME} {args.version}", settings=settings)
            return image
        except DMGError as error:
            # A busy Mac sometimes keeps the new disk open for a moment. Anything else fails again.
            if attempt == 3:
                raise
            print(f"Attempt {attempt} to make the disk image failed: {error}", flush=True)
            time.sleep(10)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--arm", type=pathlib.Path, required=True)
    parser.add_argument("--intel", type=pathlib.Path, required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    args = parser.parse_args()
    args.out = args.out.resolve()
    work = args.out / "work"
    work.mkdir(parents=True, exist_ok=True)
    run(sys.executable, HERE / "art.py", work)
    app = make_app(args, work)
    image = make_image(app, args, work)
    check_dmg.check(image, args.version)
    digest = hashlib.sha256(image.read_bytes()).hexdigest()
    image.with_name(image.name + ".sha256").write_text(f"{digest}  {image.name}\n")
    print(f"Made {image.name}, {image.stat().st_size} bytes")


if __name__ == "__main__":
    main()
