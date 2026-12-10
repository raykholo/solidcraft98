"""Small regression checks for the serial-comma heuristic and literal readers."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('oxford', Path(__file__).with_name('oxford-check.py'))
oxford = importlib.util.module_from_spec(spec)
spec.loader.exec_module(oxford)


class OxfordTests(unittest.TestCase):
    def test_lists(self):
        for text in ('red, green and blue', 'Front, Top, Right or Isometric',
                     'stars, copper bars and scrolling text'):
            self.assertTrue(oxford.missing(text), text)
        for text in ('red, green, and blue', 'red and blue',
                     'x, then y and z', 'Sketch1, Extrude1 and so on',
                     'zero, and the depth zero or more',
                     'a viewport, wireframe or shaded'):
            self.assertFalse(oxford.missing(text), text)

    def test_literals(self):
        for path, source, count in (
            ('src/test.bas', '\' "red, green and blue"\nPrint "red, green and blue"', 1),
            ('delphi/test.pas', "s := 'red, green and blue';", 1),
            ('rust/test.rs', '// "red, green and blue"\nlet s = r#"red, green and blue"#;', 1),
            ('site/install.sh', '# red, green and blue\necho "red, green and blue"', 1),
        ):
            self.assertEqual(len(list(oxford.candidates(Path(path), source))), count)

    def test_wrapped_prose(self):
        candidates = list(oxford.candidates(Path('README.md'), 'red, green\nand blue\n'))
        self.assertTrue(oxford.missing(candidates[0][1]))


if __name__ == '__main__':
    unittest.main()
