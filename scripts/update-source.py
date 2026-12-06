#!/usr/bin/env python3
"""Write a published release into its channel's AltStore source.

The install source has to carry the same release the feed does: the app-level version, date, size and
download URL, one version entry, and a news item. This is the writer the release workflow uses, so the
source is updated from the published asset's real metadata instead of being edited by hand.

Usage:
  scripts/update-source.py --tag v3.5.9
  scripts/update-source.py --tag v3.5.9 --dry-run
"""

import argparse
import datetime
import json
import os
import pathlib
import re
import urllib.parse
import urllib.request

from release_common import audience_of, version_key, version_of

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPOSITORY = "codeboy2012/PwEevee"
SOURCES = {
    "stable": ROOT / "source-stable.json",
    "beta": ROOT / "source-beta.json",
}
LABELS = {"stable": "STABLE", "beta": "BETA"}


def fetch_release(tag):
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "PwEevee-source-writer"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    url = f"https://api.github.com/repos/{REPOSITORY}/releases/tags/{urllib.parse.quote(tag, safe='')}"
    request = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.load(response)


def plain_notes(body):
    """The first paragraph of a release body, without Markdown or packaging boilerplate."""
    text = (body or "").replace("\r\n", "\n")
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"<[^>]+>", "", text)
    lines = []
    for raw in text.split("\n"):
        line = raw.strip()
        if not line:
            if lines:
                break
            continue
        if line == "---" or line.startswith("#"):
            continue
        line = re.sub(r"^[-*]\s+", "", line)
        line = line.replace("**", "").replace("__", "").replace("`", "")
        if re.match(r"^(Release channel|Project|Version|Spotify|Date|SHA-256|Install|Rebuilt on|Skipped Eevee|"
                    r"Integrated tweak|Base Spotify version|Build identifier|Status)\b", line, re.I):
            continue
        lines.append(line)
    notes = " ".join(lines[:2]).strip() or "See the release notes for what changed."
    return notes if len(notes) <= 320 else notes[:320].rsplit(" ", 1)[0].rstrip(" ,.;:") + "…"


def ipa_asset(release):
    for asset in release.get("assets") or []:
        name = str(asset.get("name", "")).lower()
        if name.endswith(".ipa") and "pweevee" in name:
            return asset
    return None


def release_date(release):
    text = release.get("published_at") or ""
    try:
        return datetime.datetime.fromisoformat(text.replace("Z", "+00:00")).date().isoformat()
    except ValueError:
        raise SystemExit(f"release has no readable published_at: {text!r}")


def mirror_stable_to_beta(entry):
    """Keep the combined Beta feed complete when the stable writer is used directly."""
    path = SOURCES["beta"]
    data = json.loads(path.read_text(encoding="utf-8"))
    app = data["apps"][0]
    current = app.get("version")
    versions = [item for item in app["versions"] if item.get("version") != entry["version"]]
    versions.append(dict(entry))
    versions.sort(key=lambda item: (item.get("date", ""),
                                    version_key(item.get("version", ""))), reverse=True)
    top = versions[0]
    app["versions"] = versions
    app["version"] = top["version"]
    app["versionDate"] = top.get("date")
    app["versionDescription"] = top.get("localizedDescription")
    app["downloadURL"] = top.get("downloadURL")
    app["size"] = top.get("size")
    if isinstance(current, str) and current:
        if isinstance(data.get("description"), str):
            data["description"] = data["description"].replace(current, top["version"], 1)
        if isinstance(app.get("localizedDescription"), str):
            app["localizedDescription"] = app["localizedDescription"].replace(
                current, top["version"], 1)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--tag", required=True, help="release tag, e.g. v3.5.9")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    release = fetch_release(args.tag)
    tag = release.get("tag_name") or args.tag
    version = version_of(tag)
    channel = audience_of(version)
    path = SOURCES[channel]
    data = json.loads(path.read_text(encoding="utf-8"))
    app = data["apps"][0]

    asset = ipa_asset(release)
    if asset is None:
        raise SystemExit(f"{tag} has no PwEevee IPA asset to put in {path.name}")
    size = asset.get("size")
    if not isinstance(size, int) or size <= 0:
        raise SystemExit(f"{tag}'s IPA asset has no usable size")

    date = release_date(release)
    download = asset.get("browser_download_url")
    if not isinstance(download, str) or "/download/" not in download:
        raise SystemExit(f"{tag}'s IPA asset has no download URL")
    page = release.get("html_url") or f"https://github.com/{REPOSITORY}/releases/tag/{tag}"
    notes = plain_notes(release.get("body"))
    description = f"{LABELS[channel]} — {notes}"
    top = app["versions"][0]
    entry = {
        "version": version,
        "date": date,
        "downloadURL": download,
        "size": size,
        "minOSVersion": top.get("minOSVersion", "16.1"),
        "localizedDescription": description,
    }

    current = app.get("version")
    is_newest = not isinstance(current, str) or version_key(version) >= version_key(current)
    versions = [item for item in app["versions"] if item.get("version") != version]
    if is_newest:
        versions.insert(0, entry)
        # Keep the source's prose naming the newest release, without rewriting its history.
        if isinstance(current, str) and current:
            if isinstance(data.get("description"), str):
                data["description"] = data["description"].replace(current, version, 1)
            if isinstance(app.get("localizedDescription"), str):
                app["localizedDescription"] = app["localizedDescription"].replace(current, version, 1)
        app["version"] = version
        app["versionDate"] = date
        app["versionDescription"] = description
        app["downloadURL"] = download
        app["size"] = size
    else:
        # A rebuilt older asset still gets its new URL and size, but it must not become the source's top.
        found = False
        for item in app["versions"]:
            if item.get("version") == version:
                item.update(entry)
                found = True
                break
        if found:
            versions = app["versions"]
        elif channel != "beta":
            raise SystemExit(f"{tag} is older than the source's newest {current!r} and has no entry to update")
        else:
            # Beta carries the stable history too, so a prerelease can be older than the stable top.
            versions.append(entry)
            versions.sort(key=lambda item: (item.get("date", ""),
                                            version_key(item.get("version", ""))), reverse=True)
    app["versions"] = versions

    identifier = "pweevee-" + channel + "-" + re.sub(r"[^0-9a-z]+", "-", version.lower()).strip("-")
    news = {
        "title": f"{channel.title()}: {version}",
        "identifier": identifier,
        "caption": notes[:180] + ("…" if len(notes) > 180 else ""),
        "date": date,
        "tintColor": "#1DB954" if channel == "stable" else "#B31220",
        "notify": False,
        "url": page,
        "imageURL": "https://raw.githubusercontent.com/codeboy2012/PwEevee/main/.github/social-preview.png",
    }
    data["news"] = [item for item in data.get("news", []) if item.get("identifier") != identifier]
    if is_newest:
        data["news"].insert(0, news)

    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    if args.dry_run:
        print(f"{channel}: would write {version} · {size} bytes · {path.name}")
        return
    path.write_text(text, encoding="utf-8")
    if channel == "stable":
        mirror_stable_to_beta(entry)
    print(f"{channel}: wrote {version} · {size} bytes · {path.name}")


if __name__ == "__main__":
    main()
