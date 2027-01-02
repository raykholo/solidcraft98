#!/usr/bin/env python3
"""Use the finished disk image like a person does, and take pictures of it.

Usage: looks.py IMAGE.dmg OUT_DIR   (on a build computer only: it changes the
look of the whole Mac, and puts the app into Applications)

Every picture is compared with what should be on the screen: our window art, the
program's own picture of itself, and our icon. A missing one is an error.
"""
import os
import pathlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time

from PIL import Image, ImageChops, ImageStat

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import art  # noqa: E402

NAME = "SolidCraft 98"
APP = pathlib.Path("/Applications") / (NAME + ".app")
TITLE_BAR = 22  # The program's drawn title bar; the Mac has its own above the window.
CLOSE_ENOUGH = 30  # Mean difference, of 255. Another picture of the same size is at 50 or more.


def run(*command, needed=True, seconds=60):
    print("+", *command, flush=True)
    done = subprocess.run([str(c) for c in command], capture_output=True, text=True, timeout=seconds)
    if done.returncode and needed:
        raise SystemExit(f"{command[0]} failed: {done.stderr or done.stdout}")
    return done.stdout.strip()


def until(seconds, what, test):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if result := test():
            return result
        time.sleep(0.25)
    raise SystemExit(f"looks: waited {seconds} seconds for {what}")


def find(wanted, screen, scales, cell=8, top=0):
    """Look for a picture on the screen: (mean difference, scale, x, y) of the best place."""
    wanted, screen = wanted.convert("RGB"), screen.convert("RGB").crop((0, top, *screen.size))

    def shrink(image, width, height):
        return image.resize((max(round(width), 1), max(round(height), 1)), Image.Resampling.BOX)

    def off(sample, small, x, y):
        there = small.crop((x, y, x + sample.width, y + sample.height))
        return sum(ImageStat.Stat(ImageChops.difference(sample, there)).mean) / 3

    # Everywhere with coarse cells first, then finer around the best places.
    places = []
    coarse = shrink(screen, screen.width / cell / 2, screen.height / cell / 2)
    for scale in scales:
        sample = shrink(wanted, wanted.width * scale / cell / 2, wanted.height * scale / cell / 2)
        for y in range(coarse.height - sample.height + 1):
            for x in range(coarse.width - sample.width + 1):
                places.append((off(sample, coarse, x, y), scale, x * cell * 2, y * cell * 2))
    places = sorted(places)[:12]
    for step in (cell, cell // 2, cell // 4):
        small = shrink(screen, screen.width / step, screen.height / step)
        finer = set()
        for _, scale, px, py in places:
            sample = shrink(wanted, wanted.width * scale / step, wanted.height * scale / step)
            for y in range(max(py // step - 2, 0), min(py // step + 2, small.height - sample.height) + 1):
                for x in range(max(px // step - 2, 0), min(px // step + 2, small.width - sample.width) + 1):
                    finer.add((off(sample, small, x, y), scale, x * step, y * step))
        places = sorted(finer)[:4]
    if not places:
        return 255.0, 0, 0, 0
    best = places[0]
    return best[0], best[1], best[2], best[3] + top


class Looks:
    def __init__(self, out):
        self.out = out
        self.problems = []

    def picture(self, name, what, wanted, others=(), tries=4, before_retry=None, inside=None, **how):
        """Take the picture, and make sure that what should be on it is there,
        and not one of the other things that could be in the same place.
        `inside` is a smaller picture that has to be in it as well."""
        path = self.out / f"{name}.png"
        for attempt in range(tries):
            if attempt and before_retry:
                before_retry()
            time.sleep(2)
            run("screencapture", "-x", path)
            screen = Image.open(path)
            off, scale, x, y = find(wanted, screen, **how)
            print(f"{name}: {what} at {x}, {y}, scale {scale}, difference {off:.1f}", flush=True)
            if off <= CLOSE_ENOUGH and all(off < find(other, screen, (scale,))[0] for other in others):
                if not inside:
                    return
                window = screen.crop((x, y, x + wanted.width * scale, y + wanted.height * scale))
                off = find(inside, window, (scale,), cell=4)[0]
                print(f"{name}: what belongs inside, difference {off:.1f}", flush=True)
                if off <= CLOSE_ENOUGH:
                    return
        self.problems.append(f"{name}.png does not show {what}")

    def mode(self, dark):
        word = "true" if dark else "false"
        run("osascript", "-e", f'tell application "System Events" to tell appearance preferences to set dark mode to {word}')
        until(20, "the other look", lambda: (run("defaults", "read", "-g", "AppleInterfaceStyle", needed=False) == "Dark") == dark)
        time.sleep(3)


def icon_middle():
    """Only the plate's middle: the system may cut the corners its own way."""
    return art.icon(128).crop((32, 32, 96, 96)).convert("RGB")


def dmg_window(looks, image):
    said = subprocess.run(["hdiutil", "attach", "-readonly", "-noautoopen", "-plist", str(image)], check=True, capture_output=True).stdout
    volume = next(pathlib.Path(e["mount-point"]) for e in plistlib.loads(said)["system-entities"] if "mount-point" in e)

    def close():
        run("osascript", "-e", 'tell application "Finder" to close every window')

    def reopen():
        close()
        time.sleep(1)
        run("open", volume)

    try:
        for dark in (False, True):
            close()
            looks.mode(dark)
            reopen()
            looks.picture(f"dmg-{'dark' if dark else 'light'}", "the window of the disk image", art.background(),
                          before_retry=reopen, inside=icon_middle(), scales=(1, 2))  # Finder can draw the icon late.
        close()
        if APP.exists():
            shutil.rmtree(APP)
        run("ditto", volume / APP.name, APP)
    finally:
        run("hdiutil", "detach", "-force", volume, needed=False)


def program(looks, shots, mode, stages):
    """Start the app from Applications, and go from stage to stage with a picture of each."""
    steps = []
    for name, _, before, after in stages:
        steps += [before, f"shot {shots / name}.part", f"until {shots / name}.seen", after]
    steps.append("run exit")
    run("open", "-n", APP, "--args", "--play", "; ".join(s for s in steps if s))
    earlier = []
    for name, what, _, _ in stages:
        shot = shots / f"{name}.part"
        own = until(40, f"the program to show {what}", lambda: whole_png(shot))
        own.save(looks.out / f"{name}-own.png")
        shown = own.crop((0, TITLE_BAR, *own.size))
        looks.picture(f"{name}{mode}", what, shown, earlier, scales=(1, 2, 3))
        earlier.append(shown)
        if name == "first-screen":
            height = Image.open(looks.out / f"{name}{mode}.png").height
            looks.picture(f"dock{mode}", "our icon in the Dock", icon_middle(),
                          scales=[n / 16 for n in range(7, 33)], cell=4, top=height * 4 // 5)
        (shots / f"{name}.seen").touch()
    until(20, "the program to end", lambda: not running())


def whole_png(path):
    try:
        image = Image.open(path)
        image.load()
        return image
    except (OSError, SyntaxError):  # Not there yet, or only half written.
        return None


def running():
    return subprocess.run(["pgrep", "-x", "SolidCraft98"], capture_output=True).returncode == 0


def main():
    image, out = (pathlib.Path(a).resolve() for a in sys.argv[1:3])
    if not os.environ.get("CI"):
        raise SystemExit("looks: this changes settings of the whole Mac, so it only runs on a build computer")
    out.mkdir(parents=True, exist_ok=True)
    looks = Looks(out)
    try:
        take_all(looks, image)
    except BaseException:
        # What was in the way is on this one.
        subprocess.run(["screencapture", "-x", str(out / "stopped-here.png")], check=False, timeout=30)
        raise
    if looks.problems:
        raise SystemExit("looks: " + "; ".join(looks.problems))
    print("Every picture shows what it should")


def take_all(looks, image):
    # A Dock with big icons and nothing else in it.
    for setting in (("persistent-apps", "-array"), ("show-recents", "-bool", "false"), ("autohide", "-bool", "false"),
                    ("tilesize", "-int", "96")):
        run("defaults", "write", "com.apple.dock", *setting)
    run("killall", "Dock", needed=False)
    dmg_window(looks, image)
    for dark in (False, True):
        looks.mode(dark)
        # Outside Documents, so no question of the system covers the window. The path is on the error.
        with tempfile.TemporaryDirectory(prefix="sc98-", dir="/tmp") as folder:
            shots = pathlib.Path(folder)
            parts = shots / "My Parts"
            parts.mkdir()
            stages = [("first-screen", "the first screen", "", "")]
            if not dark:
                stages += [
                    ("about", "About SolidCraft 98", "run about", "key escape"),
                    ("error", "an error that names the folder", f"file {shots}/Shop Drawings/Bracket.sc98; run save-as", "key escape"),
                    ("saved-part", "a new part after saving", f"run new; type r; key enter; type e; key enter; file {parts}/Bracket.sc98; run save", ""),
                ]
            program(looks, shots, "-dark" if dark else "", stages)
            if not dark:
                saved = parts / "Bracket.sc98"
                if saved.is_file() and saved.stat().st_size > 50:
                    shutil.copy(saved, looks.out)
                else:
                    looks.problems.append("the new part was not saved")


if __name__ == "__main__":
    main()
