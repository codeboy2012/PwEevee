#!/usr/bin/env python3
"""The release docs, source and feed must agree before and after a release.

Run from the repository root:
  python3 -m unittest discover -s harness/release -p 'test_*.py'
"""

import importlib.util
import json
import pathlib
import re
import shutil
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from release_common import audience_of, channel_of, is_rc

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
                     "source-beta.json"):
            shutil.copy(ROOT / name, self.root / name)
        (self.root / "landing").mkdir()
        shutil.copy(ROOT / "landing" / "index.html", self.root / "landing" / "index.html")
        self.normalize_draft()

        self.docs = load("release_docs", ROOT / "scripts" / "update-release-docs.py")
        self.docs.ROOT = self.root
        self.docs.README = self.root / "README.md"
        self.docs.CHANGELOG = self.root / "CHANGELOG.md"
        self.docs.LANDING = self.root / "landing" / "index.html"
        self.docs.VERSION_FILE = self.root / "update.json"
        self.docs.SOURCES = (self.root / "source-stable.json", self.root / "source-beta.json")

        self.source = load("release_source", ROOT / "scripts" / "update-source.py")
        self.source.SOURCES = {
            "stable": self.root / "source-stable.json",
            "beta": self.root / "source-beta.json",
        }
        self.source.fetch_release = lambda tag: {
            "tag_name": tag,
            "html_url": f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}",
            "published_at": "2026-12-18T12:00:00Z",
            "body": "The first stable build of the 3.5 line.\n\nEverything from the alphas is here.",
            "assets": [{"name": f"PwEevee-{tag.removeprefix('v')}.ipa", "size": SIZE,
                        "browser_download_url": f"https://github.com/codeboy2012/PwEevee/releases/download/{tag}/PwEevee-{tag.removeprefix('v')}.ipa"}],
        }

    def tearDown(self):
        self.temp.cleanup()

    def normalize_draft(self):
        """Read the copied docs as the last published tree: drop a pending draft sitting above it."""
        readme = self.root / "README.md"
        text = re.sub(r"\n>\n> \*\*[\w.\-]+ is in progress\.\*\*[^\n]*(?:\n>[^\n]*)*", "",
                      readme.read_text(encoding="utf-8"))
        readme.write_text(text, encoding="utf-8")
        changelog = self.root / "CHANGELOG.md"
        text = changelog.read_text(encoding="utf-8")
        dated = re.search(r"^## [\w.\-]+ — \d{1,2} [A-Z][a-z]+ \d{4}$", text, re.MULTILINE)
        pending = re.search(r"^## [\w.\-]+(?: — [^\n]*)? \((?:in progress|finished, untested)\)$", text, re.MULTILINE)
        if not pending or not dated or pending.start() > dated.start():
            return
        text = text[:pending.start()] + text[dated.start():]
        text = re.sub(r"^\| [\w.\-]+ \| `[^`]+` \| draft — finished, untested \| [^\n]*\|\n", "", text, count=1,
                      flags=re.MULTILINE)
        changelog.write_text(text, encoding="utf-8")
        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["version"] = dated.group(0).removeprefix("## ").split(" — ", 1)[0]
        (self.root / "update.json").write_text(json.dumps(feed, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    def make_draft(self):
        """Turn the newest published docs back into the pre-publication draft they started as."""
        changelog = self.docs.CHANGELOG.read_text(encoding="utf-8")
        heading = re.search(r"^## ([\w.\-]+) — (\d{1,2} [A-Z][a-z]+ \d{4})$", changelog, re.MULTILINE)
        self.assertIsNotNone(heading)
        version, date = heading.group(1), heading.group(2)
        readme = self.docs.README.read_text(encoding="utf-8")
        local = (f"> **This tree is {version}, codename _Patchs and Fixs_.** It is a finished, untested "
                 f"stable draft.\n>\n> Draft release notes: [RELEASE-{version}.md]"
                 f"(https://github.com/codeboy2012/PwEevee/blob/main/RELEASE-{version}.md).")
        readme, count = self.docs.README_STATUS.subn(local, readme, count=1)
        self.assertEqual(count, 1)
        self.docs.README.write_text(readme, encoding="utf-8")

        changelog = changelog.replace(f"## {version} — {date}",
                                      f"## {version} — Patchs and Fixs (finished, untested)", 1)
        old_row = f"| {version} | `v{version}` | {date} |"
        self.assertIn(old_row, changelog)
        changelog = changelog.replace(
            old_row, f"| {version} | `v{version}` | draft — finished, untested |", 1)
        self.docs.CHANGELOG.write_text(changelog, encoding="utf-8")
        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["version"] = version
        (self.root / "update.json").write_text(
            json.dumps(feed, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    def publish_source(self, tag=TAG):
        old_argv = sys.argv
        try:
            sys.argv = ["update-source.py", "--tag", tag]
            self.source.main()
        finally:
            sys.argv = old_argv

    def test_beta_release_ends_green(self):
        beta = json.loads((self.root / "source-beta.json").read_text(encoding="utf-8"))
        app = beta["apps"][0]
        entry = {
            "version": "3.6.2-beta",
            "date": "2026-12-17",
            "downloadURL": "https://github.com/codeboy2012/PwEevee/releases/download/v3.6.2-beta/PwEevee-3.6.2-beta.ipa",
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
        changelog = ("## 3.6.2-beta — 17 December 2026\n\n"
                     "| 3.6.2-beta | `v3.6.2-beta` | planned | A beta build. |\n\n" + changelog)
        (self.root / "CHANGELOG.md").write_text(changelog, encoding="utf-8")

        self.assertEqual(self.docs.update("v3.6.2-beta", "2026-12-17T12:00:00Z", False), 0)
        self.assertEqual(self.docs.check(), 0)

    def test_beta_only_source_update_refreshes_the_beta_card(self):
        beta = json.loads((self.root / "source-beta.json").read_text(encoding="utf-8"))
        app = beta["apps"][0]
        version = "3.6.2-rc.1"
        download = ("https://github.com/codeboy2012/PwEevee/releases/download/"
                    f"v{version}/PwEevee-{version}.ipa")
        entry = {
            "version": version,
            "date": "2026-12-17",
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
        self.assertIn(version, beta_card)
        self.assertIn(f"releases/tag/v{version}", beta_card)

    def test_published_docs_are_green(self):
        self.assertEqual(self.docs.check(), 0)

    def test_landing_has_only_stable_and_beta_cards(self):
        page = self.docs.LANDING.read_text(encoding="utf-8")
        self.assertEqual(set(self.docs.channel_cards()), {"STABLE", "BETA"})
        self.assertNotIn("channel--nightly", page)
        self.assertNotIn("channel--alpha", page)
        self.assertNotIn(">Nightly<", page)
        self.assertNotIn(">Alpha<", page)
        self.assertEqual(self.docs.check(), 0)

    def test_landing_check_rejects_a_reintroduced_legacy_card(self):
        page = self.docs.LANDING.read_text(encoding="utf-8")
        marker = '      </section>\n\n      <section class="shots"'
        self.assertIn(marker, page)
        page = page.replace(
            marker,
            '        <article class="channel channel--nightly"><h3>Nightly</h3></article>\n' + marker,
            1,
        )
        self.docs.LANDING.write_text(page, encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)

    def test_landing_offers_add_links_for_each_source_client(self):
        page = self.docs.LANDING.read_text(encoding="utf-8")
        for slug in ("beta", "stable"):
            marker = f'<article class="source source--{slug}">'
            self.assertIn(marker, page)
            block = page.split(marker, 1)[1].split("</article>", 1)[0]
            encoded = ("https%3A%2F%2Fraw.githubusercontent.com%2Fcodeboy2012%2FPwEevee"
                       f"%2Fmain%2Fsource-{slug}.json")
            for scheme in ("altstore-classic", "sidestore", "livecontainer"):
                self.assertIn(f"{scheme}://source?url={encoded}", block)
            self.assertIn(
                f"ksign://source/https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-{slug}.json",
                block)
            self.assertIn(
                f'data-copy-source="https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-{slug}.json"',
                block)
            self.assertIn("Any other AltStore-compatible signer", block)
            self.assertIn(f'value="https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-{slug}.json"',
                          block)

    def test_finished_untested_draft_can_be_published(self):
        # The newest published build is a finished but untested draft: the release writer must accept that
        # heading and turn the local README note into a published note without saying "the 3.6.2".
        self.make_draft()
        report = self.docs.Report(False)
        self.docs.rewrite(self.docs.CHANGELOG,
                          self.docs.changelog_rules("3.6.2", "v3.6.2", "17 December 2026"), report)
        changelog = self.docs.CHANGELOG.read_text(encoding="utf-8")
        self.assertIn("## 3.6.2 — 17 December 2026", changelog)
        self.assertNotIn("(finished, untested)", changelog.split("## 3.6.1", 1)[0])

        self.docs.rewrite(self.docs.README,
                          self.docs.readme_rules("v3.6.2", "17 December 2026"), report)
        readme = self.docs.README.read_text(encoding="utf-8")
        self.assertIn("This tree is 3.6.2, published as", readme)
        self.assertNotIn("This tree is the 3.6.2", readme)
        self.assertNotIn("finished, untested", readme)
        self.assertNotIn("has not been published", readme)
        self.assertNotIn("draft release notes", readme)
        self.assertNotIn("Issue fixes in this draft", changelog)
        self.assertNotIn("finished stable draft", changelog)
        self.assertNotIn("| draft — finished, untested |", changelog)

    def test_a_newer_draft_publishes_without_draft_prose(self):
        # The draft rewrite must not depend on the version being the current published one.
        changelog = self.docs.CHANGELOG
        text = changelog.read_text(encoding="utf-8")
        text = text.replace(
            "## 3.6.2 — 17 December 2026",
            "## 3.6.3 — finished, untested (in progress)\n\n"
            "A finished stable draft on 18 December 2026, made from the verified 3.6.2 tree. It is not published and has\n"
            "not been run on a device; the release notes for the draft are in [RELEASE-3.6.3.md](RELEASE-3.6.3.md).\n\n"
            "### Issue fixes in this draft\n\n## 3.6.2 — 17 December 2026", 1)
        text = text.replace(
            "| 3.6.2 | `v3.6.2` | 17 December 2026 |",
            "| 3.6.3 | `v3.6.3` | draft — finished, untested | the next draft |\n| 3.6.2 | `v3.6.2` | 17 December 2026 |", 1)
        changelog.write_text(text, encoding="utf-8")
        report = self.docs.Report(False)
        self.docs.rewrite(changelog, self.docs.changelog_rules("3.6.3", "v3.6.3", "18 December 2026"), report)
        published = changelog.read_text(encoding="utf-8").split("## 3.6.2 —", 1)[0]
        self.assertIn("## 3.6.3 — 18 December 2026", published)
        self.assertIn("| 3.6.3 | `v3.6.3` | 18 December 2026 | the next draft |", published)
        self.assertIn("A stable release on 18 December 2026, made from the verified 3.6.2 tree.", published)
        self.assertNotIn("It is not published", published)
        self.assertIn("### Issue fixes\n", published)
        self.assertNotIn("Issue fixes in this draft", published)

    def test_publishing_a_newer_version_updates_the_readme_status(self):
        # The README names the last published release; publishing the next tag must rename it, not just
        # swap the link and the date.
        readme = self.docs.README.read_text(encoding="utf-8")
        previous = ("> **This tree is 3.6.1, published as\n"
                    "> [v3.6.1](https://github.com/codeboy2012/PwEevee/releases/tag/v3.6.1) on 16 December 2026.**")
        pinned, count = self.docs.README_STATUS.subn(previous, readme, count=1)
        self.assertEqual(count, 1)
        self.docs.README.write_text(pinned, encoding="utf-8")
        self.docs.rewrite(self.docs.README, self.docs.readme_rules("v3.6.2", "17 December 2026"),
                          self.docs.Report(False))
        updated = self.docs.README.read_text(encoding="utf-8")
        self.assertIn("> **This tree is 3.6.2, published as\n"
                      "> [v3.6.2](https://github.com/codeboy2012/PwEevee/releases/tag/v3.6.2) on 17 December 2026.**",
                      updated)
        self.assertNotIn("This tree is 3.6.1", updated)

    def test_check_rejects_a_stale_readme_version_label(self):
        # A README that links the new tag but still calls the tree by the old version must not pass.
        readme = self.docs.README.read_text(encoding="utf-8")
        match = self.docs.README_STATUS.search(readme)
        self.assertIsNotNone(match)
        stale = readme[:match.start(1)] + "3.6.1" + readme[match.end(1):]
        self.docs.README.write_text(stale, encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)

    def test_finished_untested_draft_needs_its_at_a_glance_row(self):
        self.make_draft()
        changelog = self.docs.CHANGELOG.read_text(encoding="utf-8")
        row = next(line for line in changelog.splitlines()
                   if line.startswith("| ") and "draft — finished, untested" in line)
        self.docs.CHANGELOG.write_text(changelog.replace(row + "\n", ""), encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)

    def test_a_prerelease_updates_beta(self):
        rules = self.docs.landing_rules("3.6.0-beta", "v3.6.0-beta", "9 December 2026", "9.2.4", "3.1.6.1")
        self.docs.rewrite(self.docs.LANDING, rules, self.docs.Report(False))
        page = self.docs.LANDING.read_text(encoding="utf-8")
        beta = page.split('<article class="channel channel--beta">', 1)[1].split("</article>", 1)[0]
        self.assertIn("3.6.0-beta", beta)

    def test_in_progress_docs_cannot_name_a_stale_current_build(self):
        page = self.docs.LANDING.read_text(encoding="utf-8")
        current = self.docs.LANDING_HEAD.search(page).group(1).strip()
        stale = page.replace(f"<b>{current}</b>", "<b>3.0.0</b>", 1)
        self.assertNotEqual(stale, page)
        self.docs.LANDING.write_text(stale, encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)

    def test_release_candidates_publish_to_beta(self):
        self.assertEqual(channel_of("3.5.9-rc.1"), "rc")
        self.assertEqual(audience_of("3.5.9-rc.1"), "beta")
        self.assertTrue(is_rc("3.5.9-RC2"))
        self.assertFalse(is_rc("3.5.9"))
        self.assertEqual(audience_of("3.5.9"), "stable")
        old_argv = sys.argv
        try:
            sys.argv = ["update-source.py", "--tag", "v3.5.9-rc.5"]
            self.source.main()
        finally:
            sys.argv = old_argv
        beta = json.loads((self.root / "source-beta.json").read_text())
        beta_versions = beta["apps"][0]["versions"]
        self.assertEqual(beta["apps"][0]["version"], "3.6.2")
        self.assertIn("3.5.9-rc.5", [item["version"] for item in beta_versions])
        self.assertIn("BETA", next(item for item in beta_versions
                                   if item["version"] == "3.5.9-rc.5")["localizedDescription"])
        self.assertEqual(json.loads((self.root / "source-stable.json").read_text())["apps"][0]["versions"][0]
                         ["version"], "3.6.2")

    def test_rebuilding_an_older_beta_asset_keeps_it_listed(self):
        before = json.loads((self.root / "source-beta.json").read_text())["apps"][0]["versions"]
        self.publish_source("v3.5.9-rc.4")
        after = json.loads((self.root / "source-beta.json").read_text())["apps"][0]["versions"]
        self.assertIn("3.5.9-rc.4", [item["version"] for item in after])
        self.assertEqual(len(after), len(before))

    def test_stable_source_update_mirrors_into_beta(self):
        self.publish_source("v3.7.0")
        beta = json.loads((self.root / "source-beta.json").read_text())["apps"][0]
        self.assertEqual(beta["version"], "3.7.0")
        self.assertIn("3.7.0", [item["version"] for item in beta["versions"]])

    def test_feed_writer_keeps_the_build_base(self):
        feed = load("release_feed", ROOT / "scripts" / "update-feed.py")
        feed.FEED = self.root / "update.json"
        feed.fetch_release = self.source.fetch_release
        data = json.loads(feed.FEED.read_text(encoding="utf-8"))
        data["stable"] = "3.1.6.1"
        data["version"] = "3.5.9"
        feed.FEED.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        old_argv = sys.argv
        try:
            sys.argv = ["update-feed.py", "--tag", TAG]
            feed.main()
        finally:
            sys.argv = old_argv
        written = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        self.assertEqual(written["buildSpotify"], "9.2.4")
        self.assertEqual(written["stable"], VERSION)

    def test_feed_writer_records_release_candidates(self):
        feed = load("release_feed_rc", ROOT / "scripts" / "update-feed.py")
        feed.FEED = self.root / "update.json"
        feed.fetch_release = self.source.fetch_release
        data = json.loads(feed.FEED.read_text(encoding="utf-8"))
        data["stable"] = "3.1.6.1"
        data["version"] = "3.5.9"
        feed.FEED.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        old_argv = sys.argv
        try:
            sys.argv = ["update-feed.py", "--tag", "v3.5.9-rc.5"]
            feed.main()
        finally:
            sys.argv = old_argv
        written = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        self.assertEqual(written["rc"], "3.5.9-rc.5")
        self.assertEqual(written["releases"]["rc"]["version"], "3.5.9-rc.5")
        self.assertEqual(written["stable"], "3.1.6.1")

    def test_publish_flow_ends_green(self):
        version = "3.6.2"
        tag = "v" + version
        download = f"https://github.com/codeboy2012/PwEevee/releases/download/{tag}/PwEevee-{version}.ipa"
        self.make_draft()
        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["stable"] = "3.1.6.1"
        feed["version"] = "3.5.9"
        (self.root / "update.json").write_text(
            json.dumps(feed, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        self.publish_source(tag)
        # The docs writer runs before the feed writer, so it still sees 3.1.6.1 as the stable channel.
        self.assertEqual(self.docs.update(tag, "2026-12-18T12:00:00Z", False), 0)
        self.assertNotIn("is in progress", (self.root / "README.md").read_text(encoding="utf-8"))
        landing = (self.root / "landing" / "index.html").read_text(encoding="utf-8")
        self.assertIn('<p class="eyebrow">3.6.2 &middot; Spotify 9.2.4</p>', landing)
        self.assertIn("<dt>Spotify base</dt><dd><code>9.2.4</code></dd>", landing)
        self.assertIn("the previous stable was 3.1.6.1", landing)
        self.assertIn("v3.6.2 is the newest build, published 18 December 2026;", landing)
        self.assertNotIn("every 3.5 build is an alpha", landing)
        self.assertNotIn("the alpha, its notes", landing)

        feed = json.loads((self.root / "update.json").read_text(encoding="utf-8"))
        feed["stable"] = version
        feed["version"] = version
        feed["releases"]["stable"] = {
            "version": version,
            "tag": tag,
            "page": f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}",
            "notes": "The finished, untested 3.6.2 build.",
            "install": [{"title": "Install", "url": download}],
            "download": download,
        }
        (self.root / "update.json").write_text(
            json.dumps(feed, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        self.assertEqual(self.docs.check(), 0)

        stale = landing.replace("Spotify 9.2.4", "Spotify 9.9.9")
        (self.root / "landing" / "index.html").write_text(stale, encoding="utf-8")
        self.assertNotEqual(self.docs.check(), 0)


if __name__ == "__main__":
    unittest.main()
