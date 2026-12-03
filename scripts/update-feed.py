#!/usr/bin/env python3
"""Write a published release into update.json, the feed the app reads.

A release gives its channel (alpha, nightly or stable) a version, the release page, the IPA's download
URL when the release carries one, a short plain-text "what's new", and the on-device install buttons
that the release can hand to SideStore, LiveContainer and AltStore. The alerts array belongs to the
team and is never touched here.

Usage:
  scripts/update-feed.py --tag v3.5.8-alpha
  scripts/update-feed.py --tag v3.5.8-alpha --dry-run
"""

import argparse
import html
import json
import os
import pathlib
import re
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
FEED = ROOT / "update.json"
REPOSITORY = "codeboy2012/PwEevee"
SIDELOADLY = "https://sideloadly.io/"
ESIGN = "https://esign-ios.app/"


def version_of(tag):
    return tag[1:] if tag.startswith("v") else tag


def channel_of(version):
    version = version.lower()
    if "alpha" in version or "beta" in version:
        return "alpha"
    if "nightly" in version or version.endswith("-pre"):
        return "nightly"
    return "stable"


def version_key(version):
    """3.1.6.1 sorts above 3.1.6, and a release above the same numbers' prerelease."""
    core, _, prerelease = version.lower().partition("-")
    numbers = tuple(int(part) for part in core.split(".") if part.isdigit())
    return numbers, 1 if not prerelease else 0, prerelease


def fetch_release(tag):
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "PwEevee-update-feed"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    url = f"https://api.github.com/repos/{REPOSITORY}/releases/tags/{urllib.parse.quote(tag, safe='')}"
    request = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.load(response)


def plain_notes(body):
    """The first two paragraphs of the release body, without Markdown or packaging boilerplate."""
    text = (body or "").replace("\r\n", "\n")
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"<[^>]+>", "", text)
    text = html.unescape(text)

    lines = []
    for raw in text.split("\n"):
        line = raw.strip()
        if not line:
            lines.append("")
            continue
        if line == "---" or line.startswith("#"):
            continue
        line = re.sub(r"^>\s*", "", line)
        line = re.sub(r"^[-*]\s+", "", line)
        line = line.replace("**", "").replace("__", "").replace("`", "")
        if re.match(r"^(Release channel|Project|Version|Spotify|Date|SHA-256|Install|Rebuilt on|Skipped Eevee|Integrated tweak|Base Spotify version|Build identifier|Status)\b",
                    line, re.I):
            continue
        lines.append(line)

    paragraphs = [p.strip() for p in re.split(r"\n\s*\n", "\n".join(lines)) if p.strip()]
    notes = "\n\n".join(paragraphs[:2]) or "See the release notes for what changed."
    if len(notes) > 360:
        notes = notes[:360].rsplit(" ", 1)[0].rstrip(" ,.;:") + "…"
    return notes


def ipa_asset(release):
    assets = release.get("assets") or []
    candidates = [asset for asset in assets
                  if str(asset.get("name", "")).lower().endswith(".ipa")
                  and "pweevee" in str(asset.get("name", "")).lower()]
    if not candidates:
        return None
    return candidates[0].get("browser_download_url")


def install_buttons(ipa):
    encoded = urllib.parse.quote(ipa, safe="")
    return [
        {"title": "Install with SideStore", "url": f"sidestore://install?url={encoded}"},
        {"title": "Install with LiveContainer", "url": f"livecontainer://install?url={encoded}"},
        {"title": "Install with AltStore", "url": f"altstore://install?url={encoded}"},
        {"title": "Sideloadly (desktop)", "url": SIDELOADLY},
        {"title": "eSign (download)", "url": ESIGN},
    ]


def release_entry(release):
    tag = release["tag_name"]
    version = version_of(tag)
    ipa = ipa_asset(release)
    entry = {
        "version": version,
        "tag": tag,
        "page": release.get("html_url") or f"https://github.com/{REPOSITORY}/releases/tag/{tag}",
        "notes": plain_notes(release.get("body")),
        "install": install_buttons(ipa) if ipa else [],
    }
    if ipa:
        entry["download"] = ipa
    return entry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True, help="release tag, e.g. v3.5.8-alpha")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    try:
        release = fetch_release(args.tag)
    except Exception as error:
        raise SystemExit(f"cannot read the release: {error}")

    tag = release.get("tag_name") or args.tag
    version = version_of(tag)
    channel = channel_of(version)
    feed = json.loads(FEED.read_text(encoding="utf-8"))

    # Re-publishing an older tag must not move a channel's feed backwards; a re-release of the current
    # version still rewrites its entry, which is how a rebuilt asset gets its new size or notes.
    current = feed.get(channel)
    if isinstance(current, str) and version_key(version) < version_key(current):
        print(f"{channel}: {version} is older than {current}, so the feed keeps {current}")
        return

    entry = release_entry(release)
    feed[channel] = version
    # version is what a build of this tree reports; it follows the newest published release without
    # moving backwards when an old tag is re-released.
    current_build = feed.get("version")
    if not isinstance(current_build, str) or version_key(version) >= version_key(current_build):
        feed["version"] = version
    feed.setdefault("releases", {})[channel] = entry
    feed.setdefault("alerts", [])
    ordered = {key: feed[key] for key in ("version", "buildSpotify", "stable", "nightly", "alpha",
                                          "releases", "alerts")
               if key in feed}
    text = json.dumps(ordered, indent=2, ensure_ascii=False) + "\n"

    if args.dry_run:
        print(text, end="")
        return
    FEED.write_text(text, encoding="utf-8")
    print(f"{channel}: {version} · {len(entry['notes'])} notes · {len(entry['install'])} install button(s)")


if __name__ == "__main__":
    main()
