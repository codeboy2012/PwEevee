import hashlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ZIP_IPA = ROOT / "scripts" / "zip-ipa.py"


class ZipIpaTests(unittest.TestCase):
    def test_repeated_pack_of_the_same_tree_is_identical(self):
        with tempfile.TemporaryDirectory() as temporary:
            tree = Path(temporary) / "tree"
            app = tree / "Payload" / "Spotify.app"
            app.mkdir(parents=True)
            (app / "Info.plist").write_bytes(b"plist")
            binary = app / "Spotify"
            binary.write_bytes(b"binary")
            binary.chmod(0o755)

            first = Path(temporary) / "first.ipa"
            second = Path(temporary) / "second.ipa"
            for output in (first, second):
                subprocess.run([sys.executable, str(ZIP_IPA), str(tree), str(output)], check=True)

            self.assertEqual(first.read_bytes(), second.read_bytes())
            self.assertEqual(
                hashlib.sha256(first.read_bytes()).hexdigest(),
                hashlib.sha256(second.read_bytes()).hexdigest(),
            )
            with zipfile.ZipFile(first) as archive:
                self.assertEqual(
                    archive.namelist(),
                    ["Payload/", "Payload/Spotify.app/", "Payload/Spotify.app/Info.plist",
                     "Payload/Spotify.app/Spotify"],
                )
                for item in archive.infolist():
                    self.assertEqual(item.date_time, (1980, 1, 1, 0, 0, 0))
                self.assertEqual(archive.getinfo("Payload/Spotify.app/Spotify").external_attr >> 16 & 0o777, 0o755)


if __name__ == "__main__":
    unittest.main()
