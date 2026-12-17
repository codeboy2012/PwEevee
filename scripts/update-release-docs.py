#!/usr/bin/env python3
"""Keep the docs that name the current build in step with a published release, and say so when they drift.

Write mode takes a release's tag and publication time and rewrites, in place:

  README.md            the status note's "published as vX on <date>"
  CHANGELOG.md         the "## <version> — <date>" heading and the at-a-glance row for that version
  landing/index.html   the Current build card (version and Published row), the hero eyebrow,
                       and the "newest build, published <date>" line in card 02

Check mode (--check) takes no arguments: it reads what the files currently say and fails if any expected line no
longer matches, or if they disagree with each other or with the newest release. That is what a reworded sentence
looks like from here, and it is the difference between a green run that means something and one that only means the
script finished. Beside the three docs above it checks:

  update.json          the tree's build version, plus the stable, nightly and alpha versions and the alerts feed
  source*.json         the channel sources (source-stable.json stable and source-beta.json stable + beta): each one's
                       newest entry — version, date and the tag inside
                       downloadURL — plus the app-level fields that mirror it, the newest-first order AltStore
                       reads to pick a latest release, and an identifier of its own
  landing/index.html   the two channel cards: Stable and Beta against their sources

The source's `version` field holds the PwEevee build (3.5.7-alpha), not Spotify's 9.2.4. The IPA keeps Spotify's
CFBundleShortVersionString — the build pipeline only reads it — so every release of the mod would carry the same
9.2.4, and an updater that compares version strings would never see a new one. The build number is the thing that
actually changes, so it is the thing named here.

Exit codes:
  0  the docs are current (write mode) or agree with each other (check mode)
  2  drift: an expected line is missing or the files disagree — a person reworded something
  3  prose pending: the release has no CHANGELOG heading or at-a-glance row yet; add it and re-run

Usage:
  scripts/update-release-docs.py --tag v3.5.8-alpha --published-at 2026-12-05T10:00:00Z
  scripts/update-release-docs.py --tag v3.5.8-alpha --published-at 2026-12-05T10:00:00Z --dry-run
  scripts/update-release-docs.py --check
"""

import argparse
import datetime
import json
import pathlib
import re
import sys

from release_common import channel_of, version_key, version_of

MONTHS = (
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
)

ROOT = pathlib.Path(__file__).resolve().parent.parent

README = ROOT / "README.md"
CHANGELOG = ROOT / "CHANGELOG.md"
LANDING = ROOT / "landing" / "index.html"

DATE = r"\d{1,2} [A-Z][a-z]+ \d{4}"
TAG = r"v[\w.\-]+"
VERSION = r"[\w.\-]+"

# The lines the docs are expected to keep. Every one of these is a promise: change the wording and these stop
# matching, which is exactly what should happen.
README_STATUS = re.compile(
    r"> \*\*This tree is (?:the )?([^,\n]+), published as\n"
    r"> \[(" + TAG + r")\]\(https://github\.com/codeboy2012/PwEevee/releases/tag/([^)\n]+)\) on (" + DATE + r")\.\*\*"
)
# A local test tree says so instead of naming a published release. The match covers the whole
# blockquote, because the draft text below the first line must go with it when --tag publishes the tree.
# It is still a build being prepared, so the docs checker treats it as in progress and a release replaces
# it with the published note.
README_LOCAL_STATUS = re.compile(
    r"> \*\*This tree is (" + VERSION + r"), codename [^*\n]+?\.\*\*[^\n]*(?:\n>[^\n]*)*(?=\n\n|\Z)"
)
CHANGELOG_HEADING = re.compile(r"^## (" + VERSION + r") — (" + DATE + r")$", re.MULTILINE)
# A release being prepared has no date yet and must not be announced as published. A finished but
# untested draft is still in preparation. The same heading is rewritten to a dated one by --tag when
# the release actually exists.
CHANGELOG_IN_PROGRESS = re.compile(
    r"^## (" + VERSION + r")(?: — [^\n]*)? \((?:in progress|finished, untested)\)$", re.MULTILINE
)
CHANGELOG_DRAFT_INTRO = re.compile(
    r"^A finished stable draft on ([^\n]+), made from the verified ([^\n]+)\. It is not published and has\n"
    r"not been run on a device; the release notes for the draft are in \[[^\n]+\]\([^\n]+\)\.$",
    re.MULTILINE,
)
CHANGELOG_DRAFT_FIXES = re.compile(r"^### Issue fixes in this draft$", re.MULTILINE)
CHANGELOG_DRAFT_ROW = re.compile(
    r"^\| (" + VERSION + r") \| `(" + TAG + r")` \| draft — finished, untested \| .+? \|$", re.MULTILINE
)
CHANGELOG_ROW = re.compile(
    r"^\| (" + VERSION + r") \| `(" + TAG + r")` \| (" + DATE + r") \| (.+?) \|$", re.MULTILINE
)
LANDING_HEAD = re.compile(
    r'<div class="spec-head">\s*<span>Current build</span>\s*<b>([^<]+)</b>'
)
LANDING_EYEBROW = re.compile(r'<p class="eyebrow">(.+?) &middot; Spotify [^<]+</p>')
LANDING_SPEC_BASE = re.compile(r"(<dt>Spotify base</dt><dd><code>)([^<]+)(</code></dd>)")
LANDING_CARD = re.compile(
    r"<p>(" + TAG + r") is the newest (?:alpha )?build, published (" + DATE + r");"
)
LANDING_TAIL = re.compile(
    r"<p>(" + TAG + r") is the newest (?:alpha )?build, published (" + DATE + r"); (.*?)</p>", re.S
)
LANDING_BASE = re.compile(r'<p class="eyebrow">[^<]+? &middot; Spotify ([^<]+)</p>')
LANDING_PUBLISHED = re.compile(r"<dt>Published</dt><dd>([^<]+)</dd>")
LANDING_ICONS = re.compile(r"(<dt>Icons</dt><dd>[^<]*</dd>)(\n[ \t]*)")
LANDING_CHANNEL = re.compile(
    r'<article class="channel channel--(stable|nightly|beta|alpha)">(.*?)</article>', re.S)
BETA_CARD = re.compile(r'(<article class="channel channel--beta">)(.*?)(</article>)', re.S)
README_IN_PROGRESS = re.compile(
    r"^> \*\*([\w.\-]+) is in progress\.\*\*.*?(?=^>\s*$|^$)", re.M | re.S)
CHANNEL_VERSION = re.compile(r'<p class="ver">([^<]+)</p>')
CHANNEL_TAG = re.compile(r'releases/tag/([^"]+)"')

SOURCES = (ROOT / "source-stable.json", ROOT / "source-beta.json")
INSTALLED_BUNDLE_ID = "com.spotify.client"
VERSION_FILE = ROOT / "update.json"
ISO_MONTHS = {name: index for index, name in enumerate(MONTHS, 1)}


def published_date(value):
    """Turn an ISO 8601 timestamp (or a plain date) into the docs' 29 November 2026 form."""
    text = value.strip().replace("Z", "+00:00")
    try:
        moment = datetime.datetime.fromisoformat(text)
    except ValueError:
        raise SystemExit(f"cannot read the publication time {value!r}")
    return f"{moment.day} {MONTHS[moment.month - 1]} {moment.year}"


def display_of(version):
    """3.5.7-alpha reads as 3.5.7 alpha in prose and in the hero eyebrow."""
    return version.replace("-", " ")


def first(pattern, text):
    match = pattern.search(text)
    return match


def iso_of(date):
    """29 November 2026 becomes 2026-11-29, the form source-stable.json dates use."""
    day, month, year = date.split()
    return f"{year}-{ISO_MONTHS[month]:02d}-{int(day):02d}"


def source_facts():
    """Every channel source's apps, the newest entry of each channel, the declared bundle ids, every version and
    every source identifier."""
    apps, every, identifiers = [], [], []
    for path in SOURCES:
        data = json.loads(path.read_text(encoding="utf-8"))
        identifiers.append(data.get("identifier"))
        apps.extend(data["apps"])
        every.extend(entry for app in data["apps"] for entry in app["versions"])
    channels = {}
    for entry in sorted(every, key=lambda entry: entry.get("date", ""), reverse=True):
        label = entry["localizedDescription"].split(" — ")[0].strip().upper()
        channels.setdefault(label, entry)
    return apps, channels, [app.get("bundleIdentifier") for app in apps], every, identifiers


def beta_card():
    """Keep only the Beta landing card in step with source-beta.json."""
    try:
        source = json.loads((ROOT / "source-beta.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"cannot read source-beta.json: {error!r}", file=sys.stderr)
        return 2
    app = source["apps"][0]
    # Beta is the complete stable + prerelease feed. Its app-level fields and first version are
    # the latest entry, so the landing card follows them too.
    version = app.get("version")
    download = app.get("downloadURL", "")
    match = re.search(r"/releases/download/([^/]+)/", download)
    if not isinstance(version, str) or not version.strip() or not match:
        print("source-beta.json has no version/download tag for the Beta card", file=sys.stderr)
        return 2
    tag = match.group(1)
    page = LANDING.read_text(encoding="utf-8")

    def build(card):
        block = card.group(2)
        block = re.sub(r'<p class="ver">[^<]*</p>', f'<p class="ver">{version}</p>', block)
        block = re.sub(r'releases/tag/[^\"]+', f'releases/tag/{tag}', block)
        return card.group(1) + block + card.group(3)

    updated, count = BETA_CARD.subn(build, page)
    if count == 0:
        print("landing/index.html has no Beta card", file=sys.stderr)
        return 2
    if updated != page:
        LANDING.write_text(updated, encoding="utf-8")
        print(f"Beta card: {version} ({tag})")
    else:
        print(f"Beta card already says {version} ({tag})")
    return 0


def channel_cards():
    """What the landing cards say: {(channel, (version, tag))}."""
    text = LANDING.read_text(encoding="utf-8")
    cards = {}
    for name, block in LANDING_CHANNEL.findall(text):
        version = CHANNEL_VERSION.search(block)
        tag = CHANNEL_TAG.search(block)
        cards[name.upper()] = (version.group(1).strip() if version else None,
                               tag.group(1) if tag else None)
    return cards


def source_problems(head_version, row_tag, head_date):
    """The sources, update.json and the landing channel cards, against each other and the release."""
    problems = []
    try:
        feed = json.loads(VERSION_FILE.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return ["update.json is missing"]
    except ValueError as error:
        return [f"update.json cannot be read: {error!r}"]
    tree = feed.get("version", feed.get("alpha")) if isinstance(feed, dict) else None
    if not isinstance(tree, str) or not tree.strip():
        return ["update.json has no build version"]
    tree = tree.strip()

    # The newest CHANGELOG heading is the version this tree builds; the alpha channel can stay behind it
    # when a stable release has been prepared from the same tree.
    if head_version and tree != head_version:
        problems.append(f"update.json's build version is {tree!r} but the newest CHANGELOG heading says "
                        f"{head_version!r} — one of them moved and the other did not")

    try:
        apps, channels, listed_ids, every, identifiers = source_facts()
    except (OSError, ValueError, KeyError, IndexError) as error:
        return problems + [f"a channel source cannot be read: {error!r}"]

    # Both sources must carry the full stable history. Beta is a superset, not a prerelease-only feed.
    try:
        stable_source = json.loads(SOURCES[0].read_text(encoding="utf-8"))
        beta_source = json.loads(SOURCES[1].read_text(encoding="utf-8"))
        stable_versions = {entry.get("version") for entry in stable_source["apps"][0]["versions"]}
        beta_versions = {entry.get("version") for entry in beta_source["apps"][0]["versions"]}
        missing_stable = sorted(stable_versions - beta_versions)
        if missing_stable:
            problems.append("source-beta.json is missing stable build(s): " + ", ".join(missing_stable))
        beta_by_version = {entry.get("version"): entry for entry in beta_source["apps"][0]["versions"]}
        mislabelled = sorted(version for version in stable_versions
                             if not str(beta_by_version.get(version, {}).get("localizedDescription", ""))
                             .startswith("STABLE —"))
        if mislabelled:
            problems.append("source-beta.json has stable build(s) without a STABLE label: " + ", ".join(mislabelled))
    except (OSError, ValueError, KeyError, IndexError) as error:
        problems.append(f"a channel source cannot be checked for stable history: {error!r}")

    # Each channel source needs its own identifier: a sideloader that sees one identifier twice cannot keep
    # the channels apart.
    duplicates = sorted({name for name in identifiers if name and identifiers.count(name) > 1})
    if duplicates:
        problems.append(f"two channel sources share the identifier(s) {duplicates}")
    if any(not name for name in identifiers):
        problems.append("a channel source has no identifier")

    # The IPAs are built as com.spotify.client, full stop. A source that lists anything else makes the sideloader
    # rename the bundle and then choke on the app extensions with "Mismatched bundle IDs" (IXErrorDomain 8), which
    # is exactly what the invented com.spotify.client.alpha and .nightly entries did.
    for listed in listed_ids:
        if listed != INSTALLED_BUNDLE_ID:
            problems.append(f"a channel source lists an app as {listed!r}, but every IPA is built as "
                            f"{INSTALLED_BUNDLE_ID!r} — a sideloader given another id renames the bundle and then "
                            "fails on the app extensions")

    if not every:
        return problems + ["no channel source lists a version at all"]
    # Only Stable and Beta are source channels now; their newest entries have to name the feed's release.
    for name in ("stable",):
        want = feed.get(name)
        entry = channels.get(name.upper())
        if not isinstance(want, str) or not want.strip():
            problems.append(f"update.json has no {name} version")
        elif entry and want.strip() != entry.get("version"):
            problems.append(f"update.json's {name} version is {want!r}, the newest {name} build is "
                            f"{entry.get('version')!r}")
    # The docs describe the CHANGELOG's newest heading, so that release has to be in its source. A
    # prerelease belongs to Beta; a stable release belongs to Stable.
    if head_version:
        channel = channel_of(head_version)
        source_channel = "STABLE" if channel == "stable" else "BETA"
        released = channels.get(source_channel) or channels.get(channel.upper())
        if released is None:
            problems.append(f"no channel source lists a {source_channel.lower()} build")
        elif head_date:
            expected = iso_of(head_date)
            if released.get("date") != expected:
                problems.append(f"the {source_channel.lower()} source's newest entry is dated "
                                f"{released.get('date')}, the release was {expected}")
            if row_tag and f"/download/{row_tag}/" not in released.get("downloadURL", ""):
                problems.append(f"the {source_channel.lower()} source's newest downloadURL does not point at "
                                f"{row_tag}")

    releases = feed.get("releases")
    if not isinstance(releases, dict):
        problems.append("update.json has no releases object")
    else:
        for name in ("stable", "nightly", "rc", "alpha"):
            want = feed.get(name)
            entry = releases.get(name)
            if not isinstance(entry, dict):
                problems.append(f"update.json has no {name} release entry")
                continue
            if entry.get("version") != want:
                problems.append(f"update.json's {name} release version is {entry.get('version')!r}, the channel "
                                f"says {want!r}")
            tag = entry.get("tag")
            if not isinstance(tag, str) or version_of(tag) != want:
                problems.append(f"update.json's {name} release tag is {tag!r}, not {want!r}")
            page = entry.get("page")
            if not isinstance(page, str) or f"/releases/tag/{tag}" not in page:
                problems.append(f"update.json's {name} release page is {page!r}, not the {tag!r} page")
            if not isinstance(entry.get("notes"), str) or not entry["notes"].strip():
                problems.append(f"update.json's {name} release has no what's-new notes")
            if not isinstance(entry.get("install"), list):
                problems.append(f"update.json's {name} release has no install list")
            download = entry.get("download")
            if download is not None and (not isinstance(download, str) or f"/download/{tag}/" not in download):
                problems.append(f"update.json's {name} download is {download!r}, not the {tag!r} asset")

    # Each card is its own app entry, so each one has to stay internally consistent.
    for app in apps:
        own = app["versions"]
        if not own:
            problems.append(f"the {app.get('name')!r} entry in a channel source lists no versions")
            continue
        top = own[0]
        mirrored = (("version", top.get("version")), ("versionDate", top.get("date")),
                    ("downloadURL", top.get("downloadURL")), ("size", top.get("size")))
        for key, want in mirrored:
            if app.get(key) != want:
                problems.append(f"the {app.get('name')!r} entry's app-level {key} is {app.get(key)!r}, its newest "
                                f"entry says {want!r}")
        dates = [entry.get("date", "") for entry in own]
        if dates != sorted(dates, reverse=True):
            problems.append(f"the {app.get('name')!r} entry's versions are not newest-first, so AltStore would "
                            "read a stale one as latest")

    cards = channel_cards()
    try:
        beta_top = json.loads(SOURCES[1].read_text(encoding="utf-8"))["apps"][0]
    except (OSError, ValueError, KeyError, IndexError):
        beta_top = None
    # The page has only Stable and Beta cards. Older cards were removed and every older build is Beta.
    removed = sorted(channel for channel in cards if channel not in ("STABLE", "BETA"))
    if removed:
        problems.append("the landing page still has removed channel card(s): "
                        + ", ".join(channel.lower() for channel in removed))
    wanted = {label: entry.get("version") for label, entry in channels.items()}
    for channel, (card_version, card_tag) in cards.items():
        if channel not in ("STABLE", "BETA"):
            continue
        want = beta_top.get("version") if channel == "BETA" and beta_top else wanted.get(channel)
        if want is None:
            continue
        if card_version != want:
            problems.append(f"the landing {channel.lower()} card says {card_version!r}, the newest "
                            f"{channel.lower()} build is {want!r}")
        elif card_tag and version_of(card_tag) != want:
            problems.append(f"the landing {channel.lower()} card links to {card_tag}, which is not {want!r}")
    for channel in ("STABLE", "BETA"):
        if channel not in cards:
            problems.append(f"the landing page has no {channel.lower()} channel card")
    return problems


def gather():
    """Read what the three files say now, for --check and for the write-mode drift guard."""
    files = {path: path.read_text(encoding="utf-8") for path in (README, CHANGELOG, LANDING)}
    found, missing = {}, []

    def take(name, path, pattern):
        match = first(pattern, files[path])
        if not match:
            missing.append(name)
            return None
        found[name] = match
        return match

    if not take("README status note", README, README_STATUS):
        if take("README local status", README, README_LOCAL_STATUS):
            missing.remove("README status note")
    dated = first(CHANGELOG_HEADING, files[CHANGELOG])
    pending = first(CHANGELOG_IN_PROGRESS, files[CHANGELOG])
    # The newest section decides. A prepared release above the last dated one is in progress; a dated
    # heading above it is the normal published case.
    if pending and (dated is None or pending.start() < dated.start()):
        found["CHANGELOG in-progress heading"] = pending
    elif dated:
        found["CHANGELOG heading"] = dated
    else:
        missing.append("CHANGELOG heading")
    take("CHANGELOG at-a-glance row", CHANGELOG, CHANGELOG_ROW)
    draft_row = first(CHANGELOG_DRAFT_ROW, files[CHANGELOG])
    if draft_row:
        found["CHANGELOG draft row"] = draft_row
    take("landing spec card version", LANDING, LANDING_HEAD)
    take("landing hero eyebrow", LANDING, LANDING_EYEBROW)
    take("landing newest-build line", LANDING, LANDING_CARD)
    take("landing release tail", LANDING, LANDING_TAIL)
    take("landing Spotify base", LANDING, LANDING_BASE)
    take("landing spec Spotify base", LANDING, LANDING_SPEC_BASE)
    take("landing Published row", LANDING, LANDING_PUBLISHED)
    return files, found, missing, "CHANGELOG in-progress heading" in found


def check():
    """The three files must agree: same version, same tag, same date, everywhere they say it."""
    _files, found, missing, in_progress = gather()
    problems = [f"{name} no longer matches — the line was reworded, so a release would silently skip it"
                for name in missing]
    if not missing:
        readme = found.get("README status note")
        readme_local = found.get("README local status")
        readme_version = readme.group(1).strip() if readme else None
        if readme_version and readme_version.endswith(" local test build"):
            readme_version = readme_version[: -len(" local test build")]
        readme_tag = readme.group(2) if readme else None
        readme_url_tag = readme.group(3) if readme else None
        readme_date = readme.group(4) if readme else None
        card_tag, card_date = found["landing newest-build line"].group(1), found["landing newest-build line"].group(2)
        eyebrow = found["landing hero eyebrow"].group(1).strip()
        spec_version = found["landing spec card version"].group(1).strip()
        published = found["landing Published row"].group(1).strip()
        landing_base = found["landing Spotify base"].group(1).strip()
        spec_base = found["landing spec Spotify base"].group(2).strip()
        tail_tag, tail_date = found["landing release tail"].group(1), found["landing release tail"].group(2)

        if in_progress:
            # The newest CHANGELOG section is a release being prepared, not something the docs or the
            # stable feed may announce. The public docs still have to agree with the last published build.
            head_version = found["CHANGELOG in-progress heading"].group(1)
            draft_row = found.get("CHANGELOG draft row")
            if "finished, untested" in found["CHANGELOG in-progress heading"].group(0) and not draft_row:
                problems.append("the CHANGELOG's finished, untested heading has no draft at-a-glance row")
            if draft_row:
                if draft_row.group(1) != head_version:
                    problems.append(f"the CHANGELOG draft row names {draft_row.group(1)!r}, the heading "
                                    f"names {head_version!r}")
                if version_of(draft_row.group(2)) != head_version:
                    problems.append(f"the CHANGELOG draft row's tag is {draft_row.group(2)!r}, not "
                                    f"{head_version!r}")
            try:
                build_version = json.loads(VERSION_FILE.read_text(encoding="utf-8")).get("version")
            except (OSError, ValueError):
                build_version = None
            # A local test tree can be ahead of the public in-progress heading; its README says so.
            # Once a release replaces that note, the two must agree again.
            if build_version != head_version and not readme_local:
                problems.append(f"update.json's build version is {build_version!r}, the in-progress "
                                f"CHANGELOG heading is {head_version!r}")
            if readme_local and build_version != readme_local.group(1):
                problems.append(f"README's local build is {readme_local.group(1)!r}, update.json's build "
                                f"version is {build_version!r}")
            # While a new build is being prepared, the public docs still describe the newest published
            # build, not the candidate. That is the alpha source here (or stable when it is ahead).
            try:
                _apps, channels, _ids, _every, _identifiers = source_facts()
            except (OSError, ValueError, KeyError, IndexError):
                channels = {}
            # Beta can be newer than the build the public docs name; an RC is not the current released
            # build until it has a dated CHANGELOG section and is promoted out of the in-progress state.
            public_channels = {label: entry for label, entry in channels.items() if label != "BETA"}
            if public_channels:
                newest = max(public_channels.values(), key=lambda entry: version_key(entry.get("version", "")))
                if newest.get("version") and spec_version != newest["version"]:
                    problems.append(f"the current-build docs say {spec_version!r}, the newest published "
                                    f"source version is {newest['version']!r}")
            head_date = row_tag = row_date = None
            versions = {"landing spec card": spec_version}
            tags = {"landing card": card_tag}
            dates = {"landing card": card_date, "landing Published": published}
            if readme:
                versions["README"] = readme_version
                tags.update({"README": readme_tag, "README link": readme_url_tag})
                dates["README"] = readme_date
        else:
            head_version, head_date = found["CHANGELOG heading"].group(1), found["CHANGELOG heading"].group(2)
            try:
                expected_base = json.loads(VERSION_FILE.read_text(encoding="utf-8")).get("buildSpotify")
            except (OSError, ValueError):
                expected_base = None
            if expected_base and landing_base != expected_base:
                problems.append(f"the landing Spotify base is {landing_base!r}, the build's base is "
                                f"{expected_base!r}")
            if expected_base and spec_base != expected_base:
                problems.append(f"the landing spec card's Spotify base is {spec_base!r}, the build's base "
                                f"is {expected_base!r}")
            if tail_tag != card_tag or tail_date != card_date:
                problems.append(f"the landing release tail says {tail_tag} on {tail_date}, the current "
                                f"build line says {card_tag} on {card_date}")
            row_version, row_tag, row_date = (
                found["CHANGELOG at-a-glance row"].group(1), found["CHANGELOG at-a-glance row"].group(2),
                found["CHANGELOG at-a-glance row"].group(3))
            versions = {"README": readme_version, "CHANGELOG heading": head_version,
                        "CHANGELOG row": row_version, "landing spec card": spec_version}
            tags = {"README": readme_tag, "README link": readme_url_tag, "CHANGELOG row": row_tag,
                    "landing card": card_tag}
            dates = {"README": readme_date, "CHANGELOG heading": head_date, "CHANGELOG row": row_date,
                     "landing card": card_date, "landing Published": published}

        for label, group in (("version", versions), ("tag", tags), ("date", dates)):
            if len(set(group.values())) > 1:
                problems.append(f"the {label}s disagree: " + ", ".join(f"{k}={v}" for k, v in group.items()))
        expected_eyebrow = display_of(spec_version)
        if eyebrow != expected_eyebrow:
            problems.append(f"the hero eyebrow says {eyebrow!r}, the spec card says {expected_eyebrow!r}")
        if landing_base != spec_base:
            problems.append(f"the hero Spotify base is {landing_base!r}, the spec card says {spec_base!r}")
        if not in_progress and row_version != head_version:
            problems.append("the at-a-glance row and the heading name different versions")
        mismatched_tags = [t for t in tags.values() if version_of(t) != spec_version.rstrip()]
        if mismatched_tags:
            problems.append(f"version {spec_version!r} does not match tag(s) {mismatched_tags}")
        problems.extend(source_problems(head_version if not in_progress else None,
                                        row_tag if not in_progress else None, head_date))

    if problems:
        for problem in problems:
            print(f"drift: {problem}", file=sys.stderr)
        print(f"{len(problems)} drift(s): fix the docs, or scripts/update-release-docs.py and its patterns",
              file=sys.stderr)
        return 2
    return 0


class Report:
    def __init__(self, dry_run):
        self.dry_run = dry_run
        self.changes = []
        self.missing = []

    def change(self, where, before, after):
        self.changes.append((where, before, after))

    def miss(self, where):
        self.missing.append(where)

    def touched(self):
        return bool(self.changes)


def rewrite(path, rules, report):
    """Apply (name, pattern, replacement) rules to one file, rewriting only what matches."""
    original = path.read_text(encoding="utf-8")
    text = original
    for name, pattern, build in rules:
        match = pattern.search(text)
        if not match:
            report.miss(f"{path.name}: {name}")
            continue
        replacement = build(match)
        if replacement is None or replacement == match.group(0):
            continue
        text = text[: match.start()] + replacement + text[match.end():]
        report.change(f"{path.name}: {name}", match.group(0).replace("\n", " ")[:80],
                      replacement.replace("\n", " ")[:80])
    if text != original and not report.dry_run:
        path.write_text(text, encoding="utf-8")
    return text != original


def readme_rules(tag, date):
    url = f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}"
    version = version_of(tag)

    if README_STATUS.search(README.read_text(encoding="utf-8")):
        def build(match):
            # The note names the last published tree; a new tag has to rename it, not just change the link.
            label = version
            if "local test build" in match.group(0):
                label += " local test build"
            return f"> **This tree is {label}, published as\n> [{tag}]({url}) on {date}.**"
        pattern = README_STATUS
    else:
        def build(match):
            # The local note already reads "This tree is 3.6.2", so it cannot take another "the".
            return f"> **This tree is {version}, published as\n> [{tag}]({url}) on {date}.**"
        pattern = README_LOCAL_STATUS

    rules = [("status note", pattern, build)]
    if README_IN_PROGRESS.search(README.read_text(encoding="utf-8")):
        rules.append(("in-progress note", README_IN_PROGRESS, lambda match: ""))
    return rules


def changelog_rules(version, tag, date):
    heading = re.compile(
        r"^## " + re.escape(version) + r"(?: — " + DATE + r"| — [^\n]*\((?:in progress|finished, untested)\)|"
        r" \((?:in progress|finished, untested)\))?$",
        re.MULTILINE,
    )
    row = re.compile(r"^\| " + re.escape(version) + r" \|([^\n]*)$", re.MULTILINE)

    def build_heading(match):
        return f"## {version} — {date}"

    def build_row(match):
        cells = match.group(1).split("|")
        # after "| <version> |": [' <tag> ', ' <published> ', ' <what it was> ', '']
        description = cells[2].strip() if len(cells) > 2 else ""
        return f"| {version} | `{tag}` | {date} | {description} |"

    rules = [("heading", heading, build_heading), ("at-a-glance row", row, build_row)]
    # The draft intro and fixes heading only exist while the notes are still a draft. Rewrite them when they
    # are there, for any version; a tree without them must not report them as missing.
    current = CHANGELOG.read_text(encoding="utf-8")
    def build_intro(match):
        return (f"A stable release on {match.group(1)}, made from the verified {match.group(2)}. "
                "Device testing remains as recorded below.")
    if CHANGELOG_DRAFT_INTRO.search(current):
        rules.append(("draft intro", CHANGELOG_DRAFT_INTRO, build_intro))
    if CHANGELOG_DRAFT_FIXES.search(current):
        rules.append(("draft fixes heading", CHANGELOG_DRAFT_FIXES, lambda match: "### Issue fixes"))
    return rules


def landing_rules(version, tag, date, spotify_base, previous_stable):
    display = display_of(version)
    # Every prerelease belongs to Beta; the page has only Stable and Beta cards.
    channel = "stable" if channel_of(version) == "stable" else "beta"
    channel_card = re.compile(
        r'(<article class="channel channel--' + channel + r'">)(.*?)(</article>)', re.S)

    def build_channel(match):
        block = match.group(2)
        block = re.sub(r'<p class="ver">[^<]*</p>', f'<p class="ver">{version}</p>', block)
        block = re.sub(r'releases/tag/[^\"]+', f'releases/tag/{tag}', block)
        block = re.sub(r'<p class="line">.*?</p>', f'<p class="line">The newest {channel} build.</p>',
                       block, flags=re.S)
        return match.group(1) + block + match.group(3)

    def build_head(match):
        return match.group(0).replace(match.group(1), version)

    def build_eyebrow(match):
        return f'<p class="eyebrow">{display} &middot; Spotify {spotify_base}</p>'

    def build_spec_base(match):
        return f"{match.group(1)}{spotify_base}{match.group(3)}"

    def build_card(match):
        return f"<p>{tag} is the newest build, published {date};"

    def build_tail(match):
        if channel == "stable":
            if previous_stable and previous_stable != version:
                ending = f"the previous stable was {previous_stable}."
            else:
                ending = "the previous stable is listed on GitHub Releases."
        else:
            ending = f"the newest stable is {previous_stable}."
        return f"<p>{tag} is the newest build, published {date}; {ending}</p>"

    def build_published(match):
        return f"<dt>Published</dt><dd>{date}</dd>"

    def build_insert(match):
        indent = re.match(r"[ \t]*", match.group(2)).group(0)
        return f"{match.group(1)}\n{indent}<dt>Published</dt><dd>{date}</dd>{match.group(2)}"

    rules = [("spec card version", LANDING_HEAD, build_head),
             ("hero eyebrow", LANDING_EYEBROW, build_eyebrow),
             ("spec Spotify base", LANDING_SPEC_BASE, build_spec_base),
             ("newest-build line", LANDING_CARD, build_card),
             ("release tail", LANDING_TAIL, build_tail),
             (f"{channel} channel card", channel_card, build_channel)]
    if LANDING_PUBLISHED.search(LANDING.read_text(encoding="utf-8")):
        rules.append(("Published row", LANDING_PUBLISHED, build_published))
    else:
        rules.append(("Published row (added after Icons)", LANDING_ICONS, build_insert))
    return rules


def update(tag, date_text, dry_run):
    for path in (README, CHANGELOG, LANDING):
        if not path.exists():
            raise SystemExit(f"missing {path}")

    version = version_of(tag)
    date = published_date(date_text)
    try:
        feed = json.loads(VERSION_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        feed = {}
    spotify_base = feed.get("buildSpotify") or "9.2.4"
    previous_stable = feed.get("stable") or "the previous stable"
    report = Report(dry_run)

    rewrite(README, readme_rules(tag, date), report)
    rewrite(CHANGELOG, changelog_rules(version, tag, date), report)
    rewrite(LANDING, landing_rules(version, tag, date, spotify_base, previous_stable), report)

    for where, before, after in report.changes:
        print(f"changed {where}\n    was: {before}\n    now: {after}")

    pending = [m for m in report.missing if m.startswith("CHANGELOG.md")]
    drift = [m for m in report.missing if not m.startswith("CHANGELOG.md")]
    for miss in report.missing:
        print(f"missing: {miss}", file=sys.stderr)

    if report.touched():
        print(f"{tag} ({date}): {len(report.changes)} rewrite(s){' planned' if dry_run else ' written'}")
    else:
        print(f"{tag} ({date}): the docs already say this")

    if drift:
        print("drift: a line the script writes no longer matches — fix the doc or the pattern in "
              "scripts/update-release-docs.py", file=sys.stderr)
        return 2
    if pending:
        print(f"prose pending: CHANGELOG.md has no section for {version} yet — write the entry, then run this "
              "again (or re-run the Release docs workflow)", file=sys.stderr)
        return 3

    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true",
                        help="verify the three files still match and agree; writes nothing")
    parser.add_argument("--beta-card", action="store_true",
                        help="refresh only the landing Beta card from source-beta.json")
    parser.add_argument("--tag", help="the release tag, e.g. v3.5.8-alpha")
    parser.add_argument("--published-at", help="the release's published_at, ISO 8601")
    parser.add_argument("--dry-run", action="store_true", help="report the rewrites without writing them")
    args = parser.parse_args()

    if args.check:
        return check()
    if args.beta_card:
        return beta_card()
    if not args.tag or not args.published_at:
        parser.error("--tag and --published-at are required unless --check is used")
    return update(args.tag.strip(), args.published_at, args.dry_run)


if __name__ == "__main__":
    sys.exit(main())
