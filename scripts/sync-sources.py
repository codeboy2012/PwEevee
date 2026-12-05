#!/usr/bin/env python3
"""Rebuild the channel sources in one canonical shape from GitHub releases.

The release flag is the channel rule: a GitHub release marked **prerelease** belongs in Beta;
every other published release belongs in Stable. Beta is the new source for release candidates,
alphas and pre builds. Stable, Alpha and Nightly keep the channel identities they already had:
the old Alpha and Nightly source URLs still work, but they are legacy links and are not moved
forward by this script.

The script keeps each source's history, adds or refreshes the newest release in Stable and Beta,
normalises every source to the same keys, app metadata and `<CHANNEL> —` version labels, and can
run as a check (for CI) or a dry run.

Usage:
  python3 scripts/sync-sources.py
  python3 scripts/sync-sources.py --check
  python3 scripts/sync-sources.py --dry-run
  python3 scripts/sync-sources.py --tag v3.5.9-rc.3
  python3 scripts/sync-sources.py --check --releases-file releases.json
"""

import argparse
import datetime
import json
import os
import pathlib
import re
import sys
import urllib.request

from release_common import version_key, version_of

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPOSITORY = "codeboy2012/PwEevee"
SOURCES = {
    "stable": ROOT / "source-stable.json",
    "beta": ROOT / "source-beta.json",
    "alpha": ROOT / "source-alpha.json",
    "nightly": ROOT / "source-nightly.json",
}
LABELS = {"stable": "STABLE", "beta": "BETA", "alpha": "ALPHA", "nightly": "NIGHTLY"}
META = {
    "stable": {
        "name": "PwEevee Stable",
        "identifier": "com.codeboy2012.source",
        "subtitle": "The finished PwEevee releases",
        "appSubtitle": "Stable builds only",
    },
    "beta": {
        "name": "PwEevee Beta",
        "identifier": "com.codeboy2012.source.beta",
        "subtitle": "PwEevee's prereleases",
        "appSubtitle": "Beta builds only",
    },
    "alpha": {
        "name": "PwEevee Alpha",
        "identifier": "com.codeboy2012.source.alpha",
        "subtitle": "Legacy alpha releases",
        "appSubtitle": "Alpha builds only",
    },
    "nightly": {
        "name": "PwEevee Nightly",
        "identifier": "com.codeboy2012.source.nightly",
        "subtitle": "Legacy nightly release",
        "appSubtitle": "Nightly build only",
    },
}
SOURCE_KEYS = ["name", "identifier", "subtitle", "description", "iconURL", "headerURL",
               "tintColor", "featuredApps", "apps", "news"]
APP_KEYS = ["name", "bundleIdentifier", "developerName", "subtitle", "localizedDescription",
            "iconURL", "tintColor", "category", "screenshots", "version", "versionDate",
            "versionDescription", "downloadURL", "size", "versions", "appPermissions"]
VERSION_KEYS = ["version", "date", "downloadURL", "size", "minOSVersion", "localizedDescription"]
NEWS_KEYS = ["title", "identifier", "caption", "date", "tintColor", "notify", "url", "imageURL"]
CHANNEL_BLURB = {
    "stable": "PwEevee's finished releases, and only those.",
    "beta": ("PwEevee's prereleases, and only those. Every GitHub prerelease mod build lands here, "
             "including release candidates; the one historical nightly base stays in Nightly."),
    "alpha": ("The old Alpha source, kept for existing links. New prereleases are in PwEevee "
              "Beta, while this link remains available for the alpha releases it already lists."),
    "nightly": ("The old Nightly source, kept for existing links. It holds the one historical "
                "nightly; new prereleases are in PwEevee Beta."),
}
SOURCE_TAIL = (
    "\n\nEvery entry is a whole Spotify app with the mod inside, built as com.spotify.client, so "
    "installing one replaces whatever PwEevee or Spotify was there before. The old Alpha and "
    "Nightly links still work as legacy sources. Source, GPL-3.0 licence and issues: "
    "github.com/codeboy2012/PwEevee."
)


def headers():
    result = {"Accept": "application/vnd.github+json", "User-Agent": "PwEevee-source-sync"}
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        result["Authorization"] = f"Bearer {token}"
    return result


def fetch_releases():
    """Every published release, newest API page first, without drafts."""
    releases = []
    for page in range(1, 11):
        url = f"https://api.github.com/repos/{REPOSITORY}/releases?per_page=100&page={page}"
        request = urllib.request.Request(url, headers=headers())
        with urllib.request.urlopen(request, timeout=30) as response:
            batch = json.load(response)
        if not isinstance(batch, list):
            raise SystemExit("GitHub did not return a release list")
        releases.extend(item for item in batch if not item.get("draft"))
        if len(batch) < 100:
            break
    return releases


def release_date(release):
    text = release.get("published_at") or ""
    try:
        return datetime.datetime.fromisoformat(text.replace("Z", "+00:00")).date().isoformat()
    except ValueError:
        raise SystemExit(f"release has no readable published_at: {text!r}")


def ipa_asset(release, require_named=False):
    candidates = [asset for asset in release.get("assets") or []
                  if str(asset.get("name", "")).lower().endswith(".ipa")]
    if not candidates:
        return None
    preferred = [asset for asset in candidates
                 if any(marker in str(asset.get("name", "")).lower()
                        for marker in ("pweevee", "pwevevee"))]
    if require_named and not preferred:
        return None
    return (preferred or candidates)[0]


def plain_notes(body):
    text = (body or "").replace("\r\n", "\n")
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"<[^>]+>", "", text)
    text = html_unescape(text)
    lines = []
    for raw in text.split("\n"):
        line = raw.strip()
        if not line:
            if lines:
                break
            continue
        if line == "---" or line.startswith("#"):
            continue
        line = re.sub(r"^>\s*", "", line)
        line = re.sub(r"^[-*]\s+", "", line)
        line = line.replace("**", "").replace("__", "").replace("`", "")
        if re.match(r"^(Release channel|Project|Version|Spotify|Date|SHA-256|Install|Rebuilt on|"
                    r"Skipped Eevee|Integrated tweak|Base Spotify version|Build identifier|Status)\b",
                    line, re.I):
            continue
        lines.append(line)
    notes = " ".join(lines[:2]).strip() or "See the release notes for what changed."
    return notes if len(notes) <= 320 else notes[:320].rsplit(" ", 1)[0].rstrip(" ,.;:") + "…"


def html_unescape(text):
    import html
    return html.unescape(text)


def labelled(text, label):
    text = (text or "").strip()
    text = re.sub(r"^(STABLE|BETA|ALPHA|NIGHTLY)\s*[—–-]\s*", "", text, flags=re.I).strip()
    if not text:
        text = "See the release notes for what changed."
    return f"{label} — {text}"


def minimum_os(version):
    """The 0.x and 1.x alphas were built for iOS 15; the 2.x and 3.x lines require iOS 16.1."""
    major = str(version).split("-", 1)[0].split(".", 1)[0]
    return "15.0" if major.isdigit() and int(major) < 2 else "16.1"


def entry_for(release, channel, require_named=False):
    version = version_of(release.get("tag_name") or "")
    # A beta entry must be a PwEevee mod, not the decrypted Spotify base attached to the old nightly.
    asset = ipa_asset(release, require_named=require_named or channel == "beta")
    if not version or asset is None:
        return None
    size = asset.get("size")
    download = asset.get("browser_download_url")
    if not isinstance(size, int) or size <= 0 or not isinstance(download, str) or "/download/" not in download:
        return None
    return {
        "version": version,
        "date": release_date(release),
        "downloadURL": download,
        "size": size,
        "minOSVersion": minimum_os(version),
        "localizedDescription": labelled(plain_notes(release.get("body")), LABELS[channel]),
    }


def ordered(mapping, keys):
    result = {key: mapping[key] for key in keys if key in mapping}
    result.update((key, value) for key, value in mapping.items() if key not in result)
    return result


def source_order(entry):
    """AltStore reads the array top-down; publication date is the tie-breaker's first half."""
    return entry.get("date", ""), version_key(entry.get("version", ""))


def source_description(channel, version):
    return f"{CHANNEL_BLURB[channel]} Its newest entry is {version}.{SOURCE_TAIL}"


def app_description(channel, versions):
    names = [item.get("version") for item in versions if isinstance(item.get("version"), str)]
    listed = ", ".join(names[:8]) + (", and older entries" if len(names) > 8 else "")
    return f"PwEevee {channel.title()} builds, newest first: {listed}.{SOURCE_TAIL}"


def normalize_source(data, channel):
    """One source format for every channel: same keys, app name and labelled versions."""
    meta = META[channel]
    label = LABELS[channel]
    data = dict(data)
    data["name"] = meta["name"]
    data["identifier"] = data.get("identifier") or meta["identifier"]
    data["subtitle"] = meta["subtitle"]
    app = dict(data["apps"][0])
    app["name"] = "PwEevee"
    app["subtitle"] = meta["appSubtitle"]
    versions = []
    for raw in app.get("versions") or []:
        entry = ordered(dict(raw), VERSION_KEYS)
        entry["localizedDescription"] = labelled(entry.get("localizedDescription"), label)
        versions.append(entry)
    versions.sort(key=source_order, reverse=True)
    if not versions:
        raise SystemExit(f"{channel} has no versions to write")
    top = versions[0]
    app["versions"] = versions
    app["version"] = top["version"]
    app["versionDate"] = top.get("date")
    app["downloadURL"] = top.get("downloadURL")
    app["size"] = top.get("size")
    app["versionDescription"] = labelled(top.get("localizedDescription"), label)
    if not isinstance(app.get("localizedDescription"), str):
        app["localizedDescription"] = app_description(channel, versions)
    if not isinstance(data.get("description"), str):
        data["description"] = source_description(channel, top["version"])
    data["apps"] = [ordered(app, APP_KEYS)]
    news = []
    for raw in data.get("news") or []:
        item = ordered(dict(raw), NEWS_KEYS)
        news.append(item)
    data["news"] = news
    return ordered(data, SOURCE_KEYS)


def write_source(path, data):
    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    path.write_text(text, encoding="utf-8")
    return text


def load_source(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise SystemExit(f"cannot read {path.name}: {error}")


def beta_from_alpha(alpha):
    data = json.loads(json.dumps(alpha))
    data["identifier"] = META["beta"]["identifier"]
    data["name"] = META["beta"]["name"]
    app = data["apps"][0]
    top = app["versions"][0]
    data["description"] = source_description("beta", top["version"])
    app["localizedDescription"] = app_description("beta", app["versions"])
    return normalize_source(data, "beta")


def merge_release(data, release, channel, allow_older=False, require_named=False):
    """Put this release in a channel, refreshing an existing entry or adding a new one."""
    entry = entry_for(release, channel, require_named=require_named)
    if entry is None:
        return False
    app = data["apps"][0]
    versions = app["versions"]
    current = versions[0]["version"]
    version = entry["version"]
    existing = next((item for item in versions if item.get("version") == version), None)
    if existing is not None:
        # A rebuilt release can change its asset, but the hand-written notes stay hand-written.
        existing["date"] = entry["date"]
        existing["downloadURL"] = entry["downloadURL"]
        existing["size"] = entry["size"]
        existing["minOSVersion"] = entry["minOSVersion"]
        app["versions"] = sorted(versions, key=source_order, reverse=True)
        return True
    if not allow_older and version_key(version) < version_key(current):
        return False
    newest = version_key(version) > version_key(current)
    versions.append(entry)
    app["versions"] = sorted(versions, key=source_order, reverse=True)
    if not newest:
        return True
    for key, value in (("description", data.get("description")),
                       ("localizedDescription", app.get("localizedDescription"))):
        if isinstance(value, str) and current in value:
            if key == "description":
                data[key] = value.replace(current, version, 1)
            else:
                app[key] = value.replace(current, version, 1)
    identifier = "pweevee-" + channel + "-" + re.sub(r"[^0-9a-z]+", "-", version.lower()).strip("-")
    notes = plain_notes(release.get("body"))
    item = {
        "title": f"{channel.title()}: {version}",
        "identifier": identifier,
        "caption": notes[:180] + ("…" if len(notes) > 180 else ""),
        "date": entry["date"],
        "tintColor": "#1DB954" if channel == "stable" else "#B31220",
        "notify": False,
        "url": release.get("html_url") or f"https://github.com/{REPOSITORY}/releases/tag/{release['tag_name']}",
        "imageURL": "https://raw.githubusercontent.com/codeboy2012/PwEevee/main/.github/social-preview.png",
    }
    data["news"] = [item] + [old for old in data.get("news", []) if old.get("identifier") != identifier]
    return True


def drop_duplicate_assets(data, canonical_versions):
    """Keep one entry per IPA. The alpha history used 1.2.x labels for the 0.22 alpha assets;
    when the same asset is backfilled under its real release version, the release version wins."""
    app = data["apps"][0]
    by_url = {}
    for entry in app["versions"]:
        url = entry.get("downloadURL")
        if not isinstance(url, str) or not url:
            continue
        current = by_url.get(url)
        if current is None or (entry.get("version") in canonical_versions
                               and current.get("version") not in canonical_versions):
            by_url[url] = entry
    app["versions"] = sorted(by_url.values(), key=source_order, reverse=True)


def latest_by_channel(releases, channel):
    wanted = [release for release in releases
              if bool(release.get("prerelease")) == (channel == "beta")
              and (release.get("tag_name") or "")]
    if not wanted:
        return None
    return max(wanted, key=lambda release: version_key(version_of(release.get("tag_name", ""))))


def sync(releases, check=False, write=True, tag=None):
    """Normalise every source and add the newest Stable/Beta release. Returns True if anything changed."""
    changed = False
    target = None
    if tag:
        target = next((release for release in releases if release.get("tag_name") == tag), None)
        if target is None:
            raise SystemExit(f"{tag} is not in the GitHub release list")
    missing_beta = not SOURCES["beta"].exists()
    for channel in ("stable", "beta"):
        if channel == "beta" and missing_beta:
            data = beta_from_alpha(load_source(SOURCES["alpha"]))
            changed = True
        else:
            data = normalize_source(load_source(SOURCES[channel]), channel)
        latest = latest_by_channel(releases, channel)
        if latest is not None and not merge_release(data, latest, channel, require_named=True):
            raise SystemExit(f"the newest {channel} release {latest.get('tag_name')!r} has no usable PwEevee IPA")
        if target is not None and bool(target.get("prerelease")) == (channel == "beta"):
            if not merge_release(data, target, channel, allow_older=True, require_named=True):
                raise SystemExit(f"{tag} has no usable PwEevee IPA for {channel}")
        if channel == "beta":
            # Beta is not just the newest entry: every historical prerelease mod build belongs here.
            canonical = set()
            for release in releases:
                if release.get("prerelease") and not release.get("draft"):
                    canonical.add(version_of(release.get("tag_name", "")))
                    merge_release(data, release, channel, allow_older=True, require_named=True)
            drop_duplicate_assets(data, canonical)
        data = normalize_source(data, channel)
        text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
        if check:
            if missing_beta and channel == "beta":
                print(f"{SOURCES[channel].name} does not exist yet", file=sys.stderr)
            elif SOURCES[channel].read_text(encoding="utf-8") != text:
                print(f"{SOURCES[channel].name} is not in the current {channel} source shape", file=sys.stderr)
                changed = True
        else:
            if missing_beta and channel == "beta":
                if write:
                    write_source(SOURCES[channel], data)
                changed = True
            elif SOURCES[channel].read_text(encoding="utf-8") != text:
                if write:
                    write_source(SOURCES[channel], data)
                changed = True
            print(f"{channel}: {data['apps'][0]['version']} · {SOURCES[channel].name}")

    # The old links are legacy channels, but they still get the same shape.
    for channel in ("alpha", "nightly"):
        data = normalize_source(load_source(SOURCES[channel]), channel)
        text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
        if check:
            if SOURCES[channel].read_text(encoding="utf-8") != text:
                print(f"{SOURCES[channel].name} is not in the canonical source shape", file=sys.stderr)
                changed = True
        else:
            if SOURCES[channel].read_text(encoding="utf-8") != text:
                if write:
                    write_source(SOURCES[channel], data)
                changed = True
            print(f"{channel}: {data['apps'][0]['version']} · {SOURCES[channel].name} (legacy)")
    return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if a source is not current")
    parser.add_argument("--dry-run", action="store_true", help="report without writing")
    parser.add_argument("--releases-file", type=pathlib.Path,
                        help="read a saved GitHub release list instead of calling the API")
    parser.add_argument("--tag", help="also ensure one specific release is in its channel")
    args = parser.parse_args()
    if args.releases_file:
        releases = json.loads(args.releases_file.read_text(encoding="utf-8"))
        if not isinstance(releases, list):
            raise SystemExit(f"{args.releases_file} does not contain a release list")
    else:
        releases = fetch_releases()
    changed = sync(releases, check=args.check, write=not args.dry_run, tag=args.tag)
    if args.dry_run:
        print("dry run: no source was written")
        return 0
    if args.check:
        return 2 if changed else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
