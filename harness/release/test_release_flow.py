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
        for name in ("README.md", "CHANGELOG.md", "update.json", "source-stable.json",
                     "source-beta.json", "source-alpha.json", "source-nightly.json"):
            shutil.copy(ROOT / name, self.root / name)
        (self.root / "landing").mkdir()
        shutil.copy(ROOT / "landing" / "index.html", self.root / "landing" / "index.html")

        self.docs = load("release_docs", ROOT / "scripts" / "update-release-docs.py")
        self.docs.ROOT = self.root
        self.docs.README = self.root / "README.md"
        self.docs.CHANGELOG = self.root / "CHANGELOG.md"
        self.docs.LANDING = self.root / "landing" / "index.html"
        self.docs.VERSION_FILE = self.root / "update.json"
        self.docs.SOURCES = (self.root / "source-stable.json", self.root / "source-beta.json",
                             self.root / "source-alpha.json", self.root / "source-nightly.json")

        self.source = load("release_source", ROOT / "scripts" / "update-source.py")
        self.source.SOURCES = {
            "stable": self.root / "source-stable.json",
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

    def test_beta_release_ends_green_without_relabelling_alpha(self):
        beta = json.loads((self.root / "source-beta.json").read_text(encoding="utf-8"))
        app = beta["apps"][0]
        entry = {
            "version": "3.6.0-beta",
            "date": "2026-12-15",
            "downloadURL": "https://github.com/codeboy2012/PwEevee/releases/download/v3.6.0-beta/PwEevee-3.6.0-beta.ipa",
            "size": 1234,
            "minOSVersion": "16.1",
            "localizedDescription": "BETA — a beta build.",
        }
        app["versions"].insert(0, entry)
        app["version"] = entry["version"]
        app["versionDate"] = entry["date"]
        app["downloadURL"] = entry["downloadURL"]
        app["size"] = entry["size"]
        app["versionDescription"] = entry["localizedDescription"]
        (self.root / "source-beta.json").write_text(json.dumps(beta, indent=2) + "\n", encoding="utf-8")

        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["version"] = entry["version"]
        (self.root / "update.json").write_text(json.dumps(feed, indent=2, ensure_ascii=False) + "\n",
                                               encoding="utf-8")
        changelog = (self.root / "CHANGELOG.md").read_text(encoding="utf-8")
        changelog = ("## 3.6.0-beta — 15 December 2026\n\n"
                     "| 3.6.0-beta | `v3.6.0-beta` | planned | A beta build. |\n\n" + changelog)
        (self.root / "CHANGELOG.md").write_text(changelog, encoding="utf-8")

        self.assertEqual(self.docs.update("v3.6.0-beta", "2026-12-15T12:00:00Z", False), 0)
        self.assertEqual(self.docs.check(), 0)
        page = self.docs.LANDING.read_text(encoding="utf-8")
        alpha = page.split('<article class="channel channel--alpha">', 1)[1].split("</article>", 1)[0]
        self.assertIn("on Spotify 9.1.90", alpha)
        self.assertIn("3.5.8.7-alpha", alpha)

    def test_beta_only_source_update_refreshes_the_beta_card(self):
        beta = json.loads((self.root / "source-beta.json").read_text(encoding="utf-8"))
        app = beta["apps"][0]
        version = "3.6.0-rc.1"
        download = ("https://github.com/codeboy2012/PwEevee/releases/download/"
                    f"v{version}/PwEevee-{version}.ipa")
        entry = {
            "version": version,
            "date": "2026-12-09",
            "downloadURL": download,
            "size": 1234,
            "minOSVersion": "16.1",
            "localizedDescription": f"BETA — {version}.",
        }
        app["versions"].insert(0, entry)
        app["version"] = version
        app["versionDate"] = entry["date"]
        app["downloadURL"] = download
        app["size"] = entry["size"]
        app["versionDescription"] = entry["localizedDescription"]
        (self.root / "source-beta.json").write_text(
            json.dumps(beta, indent=2) + "\n", encoding="utf-8")

        # This is the RC/scheduled path: source-beta.json moved, but no release-docs update ran.
        self.assertNotEqual(self.docs.check(), 0)
        self.assertEqual(self.docs.beta_card(), 0)
        self.assertEqual(self.docs.check(), 0)

        page = self.docs.LANDING.read_text(encoding="utf-8")
        beta_card = page.split('<article class="channel channel--beta">', 1)[1].split("</article>", 1)[0]
        alpha = page.split('<article class="channel channel--alpha">', 1)[1].split("</article>", 1)[0]
        self.assertIn(version, beta_card)
        self.assertIn(f"releases/tag/v{version}", beta_card)
        self.assertIn("on Spotify 9.1.90", alpha)
        self.assertIn("3.5.8.7-alpha", alpha)

    def test_in_progress_docs_are_green(self):
        self.assertEqual(self.docs.check(), 0)

    def test_a_prerelease_updates_beta_and_leaves_the_legacy_alpha_card_alone(self):
        rules = self.docs.landing_rules("3.6.0-beta", "v3.6.0-beta", "9 December 2026", "9.2.4", "3.1.6.1")
        self.docs.rewrite(self.docs.LANDING, rules, self.docs.Report(False))
        page = self.docs.LANDING.read_text(encoding="utf-8")
        alpha = page.split('<article class="channel channel--alpha">', 1)[1].split("</article>", 1)[0]
        beta = page.split('<article class="channel channel--beta">', 1)[1].split("</article>", 1)[0]
        self.assertIn("on Spotify 9.1.90", alpha)
        self.assertIn("3.5.8.7-alpha", alpha)
        self.assertIn("3.6.0-beta", beta)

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
        self.assertEqual(json.loads((self.root / "source-stable.json").read_text())["apps"][0]["versions"][0]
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
