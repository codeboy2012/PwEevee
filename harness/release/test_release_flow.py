#!/usr/bin/env python3
"""The release docs, source and feed must agree before and after a release.

Run from the repository root:
  python3 -m unittest discover -s harness/release -p 'test_*.py'
"""

import importlib.util
import json
import pathlib
import shutil
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from release_common import channel_of, is_rc, refuse_rc

VERSION = "3.5.9"
SIZE = 274463379
TAG = "v" + VERSION
DOWNLOAD = f"https://github.com/codeboy2012/PwEevee/releases/download/{TAG}/PwEevee-{VERSION}.ipa"


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ReleaseFlowTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.temp.name)
        for name in ("README.md", "CHANGELOG.md", "update.json", "source.json",
                     "source-alpha.json", "source-nightly.json"):
            shutil.copy(ROOT / name, self.root / name)
        (self.root / "landing").mkdir()
        shutil.copy(ROOT / "landing" / "index.html", self.root / "landing" / "index.html")

        self.docs = load("release_docs", ROOT / "scripts" / "update-release-docs.py")
        self.docs.ROOT = self.root
        self.docs.README = self.root / "README.md"
        self.docs.CHANGELOG = self.root / "CHANGELOG.md"
        self.docs.LANDING = self.root / "landing" / "index.html"
        self.docs.VERSION_FILE = self.root / "update.json"
        self.docs.SOURCES = (self.root / "source.json", self.root / "source-alpha.json",
                             self.root / "source-nightly.json")

        self.source = load("release_source", ROOT / "scripts" / "update-source.py")
        self.source.SOURCES = {
            "stable": self.root / "source.json",
            "alpha": self.root / "source-alpha.json",
            "nightly": self.root / "source-nightly.json",
        }
        self.source.fetch_release = lambda tag: {
            "tag_name": tag,
            "html_url": f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}",
            "published_at": "2026-12-08T12:00:00Z",
            "body": "The first stable build of the 3.5 line.\n\nEverything from the alphas is here.",
            "assets": [{"name": f"PwEevee-{VERSION}.ipa", "size": SIZE, "browser_download_url": DOWNLOAD}],
        }

    def tearDown(self):
        self.temp.cleanup()

    def publish_source(self):
        old_argv = sys.argv
        try:
            sys.argv = ["update-source.py", "--tag", TAG]
            self.source.main()
        finally:
            sys.argv = old_argv

    def test_in_progress_docs_are_green(self):
        self.assertEqual(self.docs.check(), 0)

    def test_in_progress_docs_cannot_name_a_stale_current_build(self):
        page = self.docs.LANDING.read_text(encoding="utf-8")
        self.docs.LANDING.write_text(page.replace("<b>3.5.8.7-alpha</b>", "<b>3.5.7-alpha</b>"),
                                     encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)

    def test_release_candidates_never_reach_a_channel(self):
        self.assertEqual(channel_of("3.5.9-rc.1"), "rc")
        self.assertTrue(is_rc("3.5.9-RC2"))
        self.assertFalse(is_rc("3.5.9"))
        for tag in ("v3.5.9-rc.1", "v3.5.9-RC2"):
            with self.assertRaises(SystemExit):
                refuse_rc(tag)

        old_argv = sys.argv
        try:
            sys.argv = ["update-source.py", "--tag", "v3.5.9-rc.1"]
            with self.assertRaises(SystemExit):
                self.source.main()
        finally:
            sys.argv = old_argv
        self.assertEqual(json.loads((self.root / "source.json").read_text())["apps"][0]["versions"][0]
                         ["version"], "3.1.6.1")

    def test_feed_writer_keeps_the_build_base(self):
        feed = load("release_feed", ROOT / "scripts" / "update-feed.py")
        feed.FEED = self.root / "update.json"
        feed.fetch_release = self.source.fetch_release
        old_argv = sys.argv
        try:
            sys.argv = ["update-feed.py", "--tag", TAG]
            feed.main()
        finally:
            sys.argv = old_argv
        written = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        self.assertEqual(written["buildSpotify"], "9.2.4")
        self.assertEqual(written["stable"], VERSION)

    def test_publish_flow_ends_green(self):
        self.publish_source()
        # The docs writer runs before the feed writer, so it still sees 3.1.6.1 as the stable channel.
        self.assertEqual(self.docs.update(TAG, "2026-12-08T12:00:00Z", False), 0)
        self.assertNotIn("is in progress", (self.root / "README.md").read_text(encoding="utf-8"))
        landing = (self.root / "landing" / "index.html").read_text(encoding="utf-8")
        self.assertIn('<p class="eyebrow">3.5.9 &middot; Spotify 9.2.4</p>', landing)
        self.assertIn("<dt>Spotify base</dt><dd><code>9.2.4</code></dd>", landing)
        self.assertIn("the previous stable was 3.1.6.1", landing)
        self.assertIn("v3.5.9 is the newest build, published 8 December 2026;", landing)
        self.assertNotIn("every 3.5 build is an alpha", landing)
        self.assertNotIn("the alpha, its notes", landing)

        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["stable"] = VERSION
        feed["version"] = VERSION
        feed["releases"]["stable"] = {
            "version": VERSION,
            "tag": TAG,
            "page": f"https://github.com/codeboy2012/PwEevee/releases/tag/{TAG}",
            "notes": "The first stable build of the 3.5 line.",
            "install": [{"title": "Install", "url": DOWNLOAD}],
            "download": DOWNLOAD,
        }
        (self.root / "update.json").write_text(
            json.dumps(feed, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        self.assertEqual(self.docs.check(), 0)

        stale = landing.replace("Spotify 9.2.4", "Spotify 9.9.9")
        (self.root / "landing" / "index.html").write_text(stale, encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)


if __name__ == "__main__":
    unittest.main()
