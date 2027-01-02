#!/usr/bin/env python3
"""The checks of the Mac package must notice what is wrong. Runs on any system."""
import contextlib
import io
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

from ds_store import DSStore
from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import art  # noqa: E402
import check_dmg  # noqa: E402
import licenses  # noqa: E402
import looks  # noqa: E402


def layout(app_at=art.APP_AT, icons=None, **window):
    bars = ("ShowToolbar", "ShowSidebar", "ShowStatusBar", "ShowPathbar", "ShowTabView")
    with tempfile.TemporaryDirectory() as folder:
        path = str(pathlib.Path(folder) / "store")
        with DSStore.open(path, "w+") as store:
            store["."]["bwsp"] = {**dict.fromkeys(bars, False), "WindowBounds": "{{200, 160}, {680, 528}}", **window}
            store["."]["icvp"] = {"backgroundType": 2, "backgroundImageAlias": b"x", "iconSize": 128.0, "arrangeBy": "none", **(icons or {})}
            store[check_dmg.APP]["Iloc"] = app_at
            store["Applications"]["Iloc"] = art.APPLICATIONS_AT
        return check_dmg.layout_problems(path)


class Layout(unittest.TestCase):
    def test_designed_window_passes(self):
        self.assertEqual(layout(), [])

    def test_each_fault_is_named(self):
        for made, said in ((layout(ShowToolbar=True), "ShowToolbar"), (layout(WindowBounds="{{1, 1}, {300, 528}}"), "landscape"),
                           (layout(app_at=(10, 10)), "fixed place"), (layout(icons={"backgroundType": 0}), "background"),
                           (layout(icons={"iconSize": 32.0}), "not big")):
            self.assertEqual(len(made), 1, made)
            self.assertIn(said, made[0])


class Art(unittest.TestCase):
    def test_nothing_behind_the_labels(self):
        picture = art.background()
        art.check(picture)
        picture.paste((255, 0, 0), (art.APP_AT[0], art.APP_AT[1] + 80, art.APP_AT[0] + 4, art.APP_AT[1] + 84))
        with self.assertRaises(SystemExit):
            art.check(picture)


class Licenses(unittest.TestCase):
    def test_only_free_ones(self):
        for good in ("MIT", "MIT/Apache-2.0", "MIT OR GPL-3.0", "(MIT OR Apache-2.0) AND Unicode-3.0"):
            self.assertTrue(licenses.choice_is_free(good), good)
        for bad in ("", "GPL-3.0", "LGPL-2.1", "MIT AND GPL-3.0"):
            self.assertFalse(licenses.choice_is_free(bad), bad)


class Pictures(unittest.TestCase):
    """A made-up screen with the disk image's window on it."""

    def take(self, screen, wanted, others=(), **how):
        with tempfile.TemporaryDirectory() as folder:
            seen = looks.Looks(pathlib.Path(folder))
            with mock.patch.object(looks, "run", lambda _, __, path: screen.save(path)), \
                    mock.patch.object(looks.time, "sleep"), contextlib.redirect_stdout(io.StringIO()):
                seen.picture("shot", "it", wanted, others, tries=1, scales=(1, 2), **how)
            return seen.problems

    def test_finds_the_window_and_misses_a_plain_one(self):
        window = art.background().convert("RGB")
        screen = Image.linear_gradient("L").resize((1280, 800)).convert("RGB")
        screen.paste(window, (203, 171))
        self.assertEqual(self.take(screen, window), [])
        screen.paste((255, 255, 255), (203, 171, 883, 671))
        self.assertEqual(len(self.take(screen, window)), 1)

    def test_a_window_without_its_icon_is_no_match(self):
        window = art.background().convert("RGB")
        self.assertEqual(len(self.take(window, window, inside=looks.icon_middle())), 1)
        window_with_icon = window.copy()
        icon = art.icon(128)
        window_with_icon.paste(icon, (art.APP_AT[0] - 64, art.APP_AT[1] - 64), icon)
        self.assertEqual(self.take(window_with_icon, window, inside=looks.icon_middle()), [])

    def test_the_wrong_screen_of_the_program_is_no_match(self):
        plain = art.background().convert("RGB")
        dialog = plain.copy()
        dialog.paste(art.GREY, (240, 200, 440, 300))
        screen = Image.new("RGB", (1280, 800), "black")
        screen.paste(plain, (100, 100))
        self.assertEqual(self.take(screen, plain, [dialog]), [])
        self.assertEqual(len(self.take(screen, dialog, [plain])), 1)


if __name__ == "__main__":
    unittest.main()
