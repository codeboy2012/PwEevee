#!/usr/bin/env python3
"""The source synchronizer: prerelease means Beta, everything else means Stable."""

import importlib.util
import json
import pathlib
import shutil
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def release(tag, prerelease, version, date="2026-12-08", size=123456789):
    return {
        "tag_name": tag,
        "html_url": f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}",
        "published_at": f"{date}T12:00:00Z",
        "prerelease": prerelease,
        "body": f"Release notes for {version}.",
        "assets": [{
            "name": f"PwEevee-{version}.ipa",
            "size": size,
            "browser_download_url": f"https://github.com/codeboy2012/PwEevee/releases/download/{tag}/PwEevee-{version}.ipa",
        }],
    }


class SyncSourcesTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.temp.name)
        for name in ("source-stable.json", "source-alpha.json", "source-nightly.json"):
            shutil.copy(ROOT / name, self.root / name)
        self.sync = load("sync_sources", ROOT / "scripts" / "sync-sources.py")
        self.sync.SOURCES = {
            "stable": self.root / "source-stable.json",
            "beta": self.root / "source-beta.json",
            "alpha": self.root / "source-alpha.json",
            "nightly": self.root / "source-nightly.json",
        }
        self.releases = [
            release("v3.1.6.1", False, "3.1.6.1", "2026-10-30", 144105749),
            release("v3.5.9-rc.1", True, "3.5.9-rc.1", "2026-12-03", 300),
            release("v3.5.9-rc.2", True, "3.5.9-rc.2", "2026-12-04", 301),
            release("v3.5.9-rc.3", True, "3.5.9-rc.3", "2026-12-04", 274466242),
        ]

    def tearDown(self):
        self.temp.cleanup()

    def data(self, name):
        return json.loads((self.root / name).read_text(encoding="utf-8"))

    def test_prerelease_is_beta_and_stable_is_not(self):
        self.assertTrue(self.sync.sync(self.releases))
        beta = self.data("source-beta.json")
        stable = self.data("source-stable.json")
        self.assertEqual(beta["apps"][0]["version"], "3.5.9-rc.3")
        self.assertEqual([item["version"] for item in beta["apps"][0]["versions"]][:3],
                         ["3.5.9-rc.3", "3.5.9-rc.2", "3.5.9-rc.1"])
        self.assertEqual(stable["apps"][0]["version"], "3.1.6.1")
        self.assertEqual(beta["name"], "PwEevee Beta")
        self.assertTrue(beta["apps"][0]["versionDescription"].startswith("BETA — "))
        self.assertTrue(stable["apps"][0]["versionDescription"].startswith("STABLE — "))

    def test_the_flag_decides_not_the_version_suffix(self):
        # A prerelease flag is the rule, even when the tag does not look like one.
        self.releases += [
            release("v9.9.9", True, "9.9.9", "2026-12-09", 111),
            release("v9.9.10", False, "9.9.10", "2026-12-10", 222),
        ]
        self.sync.sync(self.releases)
        self.assertEqual(self.data("source-beta.json")["apps"][0]["version"], "9.9.9")
        self.assertEqual(self.data("source-stable.json")["apps"][0]["version"], "9.9.10")

    def test_sources_share_one_format(self):
        self.sync.sync(self.releases)
        for name in ("source-stable.json", "source-beta.json", "source-alpha.json", "source-nightly.json"):
            data = self.data(name)
            self.assertEqual(list(data), self.sync.SOURCE_KEYS, name)
            self.assertEqual(data["apps"][0]["name"], "PwEevee", name)
            self.assertEqual(list(data["apps"][0]), self.sync.APP_KEYS, name)
            for entry in data["apps"][0]["versions"]:
                self.assertEqual(list(entry), self.sync.VERSION_KEYS, name)

    def test_a_new_stable_release_updates_stable_only(self):
        self.releases.append(release("v3.6.0", False, "3.6.0", "2026-12-09", 333))
        self.sync.sync(self.releases)
        self.assertEqual(self.data("source-stable.json")["apps"][0]["version"], "3.6.0")
        self.assertEqual(self.data("source-beta.json")["apps"][0]["version"], "3.5.9-rc.3")

    def test_check_reports_stale_missing_or_unformatted_sources_without_writing(self):
        self.assertTrue(self.sync.sync(self.releases, check=True, write=False))
        self.assertFalse((self.root / "source-beta.json").exists())
        self.sync.sync(self.releases)
        self.assertFalse(self.sync.sync(self.releases, check=True, write=False))

        # Check compares the serialized bytes, not just the parsed object: key order is part of the format.
        beta = json.loads((self.root / "source-beta.json").read_text(encoding="utf-8"))
        reordered = dict(reversed(list(beta.items())))
        (self.root / "source-beta.json").write_text(json.dumps(reordered, indent=2) + "\n", encoding="utf-8")
        self.assertTrue(self.sync.sync(self.releases, check=True, write=False))

        self.sync.sync(self.releases)
        stable = self.data("source-stable.json")
        stable["apps"][0]["version"] = "0.0.1"
        (self.root / "source-stable.json").write_text(json.dumps(stable, indent=2) + "\n", encoding="utf-8")
        self.assertTrue(self.sync.sync(self.releases, check=True, write=False))

    def test_a_newest_release_without_a_pweevee_ipa_fails_loudly(self):
        broken = release("v3.7.0", False, "3.7.0", "2026-12-11", 1)
        broken["assets"] = [{"name": "Spotify-Decrypted.ipa", "size": 1,
                             "browser_download_url": "https://github.com/x/y/download/v3.7.0/Spotify-Decrypted.ipa"}]
        with self.assertRaises(SystemExit):
            self.sync.sync(self.releases + [broken])

    def test_tag_option_includes_an_older_release_without_moving_the_top(self):
        old = release("v3.0.0", False, "3.0.0", "2026-10-01", 555)
        self.sync.sync(self.releases + [old], tag="v3.0.0")
        stable = self.data("source-stable.json")["apps"][0]
        self.assertEqual(stable["version"], "3.1.6.1")
        self.assertIn("3.0.0", [item["version"] for item in stable["versions"]])

    def test_a_prerelease_never_moves_the_legacy_links(self):
        before = {name: (self.root / name).read_text(encoding="utf-8")
                  for name in ("source-alpha.json", "source-nightly.json")}
        self.releases.append(release("v3.6.0-beta", True, "3.6.0-beta", "2026-12-09", 444))
        self.sync.sync(self.releases)
        self.assertEqual(self.data("source-beta.json")["apps"][0]["version"], "3.6.0-beta")
        for name, text in before.items():
            self.assertEqual((self.root / name).read_text(encoding="utf-8"), text)

    def test_beta_backfill_has_one_entry_per_asset(self):
        self.sync.sync(self.releases)
        urls = [item["downloadURL"] for item in self.data("source-beta.json")["apps"][0]["versions"]]
        self.assertEqual(len(urls), len(set(urls)))

    def test_editorial_source_prose_is_preserved(self):
        for name in ("source-alpha.json", "source-beta.json"):
            if name == "source-beta.json":
                self.sync.sync(self.releases)
            data = self.data(name)
            data["description"] = "An editor wrote this description."
            data["apps"][0]["localizedDescription"] = "An editor wrote this app description."
            (self.root / name).write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
        self.sync.sync(self.releases)
        for name in ("source-alpha.json", "source-beta.json"):
            self.assertEqual(self.data(name)["description"], "An editor wrote this description.")
            self.assertEqual(self.data(name)["apps"][0]["localizedDescription"],
                             "An editor wrote this app description.")


if __name__ == "__main__":
    unittest.main()
