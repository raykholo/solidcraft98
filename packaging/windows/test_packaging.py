#!/usr/bin/env python3
"""Checks of the setup program's parts that need no Windows. Needs Pillow."""
import hashlib
import importlib.util
import os
import re
import subprocess
import sys
import tempfile
import unittest

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


art = load("art", os.path.join(HERE, "art.py"))
oxford = load("oxford", os.path.join(ROOT, "tools", "oxford-check.py"))
with open(os.path.join(HERE, "solidcraft98.iss"), encoding="utf-8-sig") as f:
    ISS = f.read()


def section(name):
    m = re.search(r"^\[%s\]\n(.*?)(?=^\[\w+\]$|\Z)" % name, ISS, re.M | re.S)
    return [ln for ln in m.group(1).splitlines() if ln.strip() and not ln.startswith(";")]


class Pictures(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.dir = cls.tmp.name
        cls.icon = art.app_icon()
        subprocess.run([sys.executable, os.path.join(HERE, "art.py"), cls.dir], check=True, stdout=subprocess.DEVNULL)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_every_size_in_both_modes(self):
        seen = set()
        sizes = [("side", w, h) for w, h in art.SIDE] + [("small", n, n) for n in art.SMALL]
        for kind, w, h in sizes:
            for mode in ("light", "dark"):
                path = os.path.join(self.dir, f"{kind}-{mode}-{w}.png")
                with Image.open(path) as im:
                    self.assertEqual(im.size, (w, h), path)
                with open(path, "rb") as f:
                    seen.add(hashlib.sha256(f.read()).hexdigest())
        self.assertEqual(len(seen), 2 * len(sizes))          # no dark picture is a light one

    def test_the_setup_script_uses_all_of_them(self):
        for kind, macro, widths in (("side", "Side", [w for w, _ in art.SIDE]), ("small", "Small", art.SMALL)):
            line = re.search(r"^#define %s\(.*$" % macro, ISS, re.M).group(0)
            self.assertEqual([int(n) for n in re.findall(r'"-(\d+)\.png', line)], widths, kind)
        for d in ("WizardImageFile", "WizardSmallImageFile"):
            self.assertRegex(ISS, r'(?m)^%s=.*"light"' % d)
            self.assertRegex(ISS, r'(?m)^%sDynamicDark=.*"dark"' % d)

    def test_icons(self):
        for name in ("setup", "folder", "stop"):
            with Image.open(os.path.join(self.dir, name + ".ico")) as im:
                self.assertEqual({n for n, _ in im.info["sizes"]}, set(art.ICON_SIZES), name)
        with Image.open(os.path.join(self.dir, "setup.ico")) as im:
            im.size = (16, 16)
            self.assertEqual(im.convert("RGBA").tobytes(), self.icon.tobytes())


class Texts(unittest.TestCase):
    def test_both_languages_say_everything(self):
        for name in ("Messages", "CustomMessages"):
            keys = {"english": [], "german": []}
            for line in section(name):
                lang, key = re.match(r"(\w+)\.(\w+)=.", line).groups()
                keys[lang].append(key)
            self.assertEqual(keys["english"], keys["german"], name)

    def test_every_custom_message_exists(self):
        have = set(re.findall(r"(?m)^english\.(\w+)=", ISS))
        used = set(re.findall(r"\{cm:(\w+)", ISS)) | set(re.findall(r"CustomMessage\('(\w+)'\)", ISS))
        self.assertLessEqual(used, have)

    def test_serial_commas(self):
        with open(os.path.join(HERE, "README.TXT"), encoding="ascii") as f:
            texts = [" ".join(p.split()) for p in f.read().split("\n\n")]
        texts += [ln.split("=", 1)[1].replace("%n", " ") for ln in section("Messages") + section("CustomMessages")
                  if ln.startswith("english.")]
        for text in texts:
            self.assertEqual(oxford.missing(text), [], text)


class Rules(unittest.TestCase):
    def test_for_one_person_with_our_look(self):
        for line in ("PrivilegesRequired=lowest", "WizardStyle=modern dynamic", "CloseApplications=yes",
                     "AppId={{6B0E4C1D-98A5-4F27-9C38-5D1F0A98C0DE}"):
            self.assertIn(line + "\n", ISS)

    def test_starts_nothing_but_the_program(self):
        for line in section("Run"):
            self.assertIn('Filename: "{app}\\SolidCraft98.exe"', line)
        self.assertNotIn("[UninstallRun]", ISS)
        self.assertNotRegex(ISS, r"(?i)\b(shell)?exec(asoriginaluser)?\s*\(")

    def test_samples_are_never_written_over_or_removed(self):
        line = [ln for ln in section("Files") if "samples" in ln]
        self.assertEqual(len(line), 1)
        self.assertRegex(line[0], r"\{userdocs\}.*onlyifdoesntexist uninsneveruninstall$")


class Version(unittest.TestCase):
    def convert(self, version):
        out = tempfile.TemporaryDirectory()
        self.addCleanup(out.cleanup)
        r = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "vb2tb.py"), os.path.join(ROOT, "src", "SolidCraft98.vbp"),
                            os.path.join(out.name, "src")], env={**os.environ, "SC98_VERSION": version}, capture_output=True, text=True)
        if r.returncode:
            return None
        with open(os.path.join(out.name, "src", "Settings"), encoding="utf-8") as f:
            settings = f.read()
        with open(os.path.join(out.name, "src", "Resources", "MANIFEST", "#1.xml"), encoding="utf-8") as f:
            manifest = f.read()
        number = ".".join(re.search(r'"project\.version%s": (\d+)' % p, settings).group(1) for p in ("Major", "Minor", "Revision"))
        return number, re.search(r'SolidCraft98"\s+version="([\d.]+)"', manifest).group(1)

    def test_program_and_manifest_take_the_build_version(self):
        self.assertEqual(self.convert("7.8.9"), ("7.8.9", "7.8.9.0"))
        self.assertEqual(self.convert("7.8"), ("7.8.0", "7.8.0.0"))
        self.assertIsNone(self.convert("seven"))


if __name__ == "__main__":
    unittest.main()
