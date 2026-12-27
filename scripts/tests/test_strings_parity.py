"""Every English string table has a Russian twin with the same keys, so no screen falls back to English."""

from pathlib import Path
import plistlib
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
ENTRY = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', re.MULTILINE)
TARGETS = ("GrowingUp", "Core", "Widget")
TABLES = sorted(p for target in TARGETS for p in (ROOT / target).glob("**/en.lproj/*.strings"))
PLURAL_TABLES = sorted(p for target in TARGETS for p in (ROOT / target).glob("**/en.lproj/*.stringsdict"))


def entries(path):
    text = re.sub(r"/\*.*?\*/", "", path.read_text(encoding="utf-8"), flags=re.DOTALL)
    return dict(ENTRY.findall(text))


class StringsParityTests(unittest.TestCase):
    def test_russian_tables_have_the_english_keys(self):
        self.assertGreaterEqual(len(TABLES), 6)
        for english in TABLES:
            russian = english.parent.parent / "ru.lproj" / english.name
            with self.subTest(table=str(english.relative_to(ROOT))):
                self.assertTrue(russian.exists())
                en, ru = entries(english), entries(russian)
                self.assertEqual(sorted(set(en) - set(ru)), [], "missing in ru")
                self.assertEqual(sorted(set(ru) - set(en)), [], "missing in en")

    def test_russian_plural_tables_have_the_english_keys(self):
        self.assertGreaterEqual(len(PLURAL_TABLES), 1)
        for english in PLURAL_TABLES:
            russian = english.parent.parent / "ru.lproj" / english.name
            with self.subTest(table=str(english.relative_to(ROOT))):
                with english.open("rb") as en, russian.open("rb") as ru:
                    self.assertEqual(set(plistlib.load(en)), set(plistlib.load(ru)))


if __name__ == "__main__":
    unittest.main()
