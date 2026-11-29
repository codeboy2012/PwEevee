#!/usr/bin/env python3
"""Keep the docs that name the current build in step with a published release.

Takes the release's tag and its publication time and rewrites, in place:

  README.md            the status note's "published as vX on <date>"
  CHANGELOG.md         the "## <version> — <date>" heading and the at-a-glance row for that version
  landing/index.html   the Current build card (version and Published row), the hero eyebrow,
                       and the "newest build, published <date>" line in card 02

Only values that are actually wrong are written, so a release the docs already describe changes nothing. A
version with no CHANGELOG section or row is reported rather than invented: prose is a person's job.

Usage:
  scripts/update-release-docs.py --tag v3.5.7-alpha --published-at 2026-11-29T02:39:26Z
  scripts/update-release-docs.py --tag v3.5.7-alpha --published-at 2026-11-29T02:39:26Z --dry-run
"""

import argparse
import datetime
import pathlib
import re
import sys

MONTHS = (
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
)

ROOT = pathlib.Path(__file__).resolve().parent.parent

README = ROOT / "README.md"
CHANGELOG = ROOT / "CHANGELOG.md"
LANDING = ROOT / "landing" / "index.html"


def published_date(value):
    """Turn an ISO 8601 timestamp (or a plain date) into the docs' 29 November 2026 form."""
    text = value.strip().replace("Z", "+00:00")
    try:
        moment = datetime.datetime.fromisoformat(text)
    except ValueError:
        raise SystemExit(f"cannot read the publication time {value!r}")
    return f"{moment.day} {MONTHS[moment.month - 1]} {moment.year}"


def version_of(tag):
    return tag[1:] if tag.startswith("v") else tag


def display_of(version):
    """3.5.7-alpha reads as 3.5.7 alpha in prose and in the hero eyebrow."""
    return version.replace("-", " ")


class Report:
    def __init__(self, dry_run):
        self.dry_run = dry_run
        self.changes = []
        self.warnings = []

    def change(self, where, before, after):
        self.changes.append((where, before, after))

    def warn(self, message):
        self.warnings.append(message)

    def touched(self):
        return bool(self.changes)


def rewrite(path, rules, report):
    """Apply (name, pattern, replacement) rules to one file, rewriting only what matches."""
    original = path.read_text(encoding="utf-8")
    text = original
    for name, pattern, build in rules:
        match = pattern.search(text)
        if not match:
            report.warn(f"{path.name}: nothing matched {name}")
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
    pattern = re.compile(
        r"> \*\*This tree is the ([^,\n]+), published as\n"
        r"> \[(v[^\]\n]+)\]\(https://github\.com/codeboy2012/PwEevee/releases/tag/[^)\n]+\) on ([^.\n]+)\.\*\*"
    )
    url = f"https://github.com/codeboy2012/PwEevee/releases/tag/{tag}"

    def build(match):
        line, _old_tag, _old_date = match.group(1), match.group(2), match.group(3)
        return f"> **This tree is the {line}, published as\n> [{tag}]({url}) on {date}.**"

    return [("status note", pattern, build)]


def changelog_rules(version, tag, date):
    heading = re.compile(
        r"^## " + re.escape(version) + r"(?: — [^\n]*| \(in progress\))?$", re.MULTILINE
    )

    def build_heading(match):
        return f"## {version} — {date}"

    row = re.compile(r"^\| " + re.escape(version) + r" \|([^\n]*)$", re.MULTILINE)

    def build_row(match):
        cells = match.group(1).split("|")
        # after "| <version> |": [' <tag> ', ' <published> ', ' <what it was> ', '']
        description = cells[2].strip() if len(cells) > 2 else ""
        return f"| {version} | `{tag}` | {date} | {description} |"

    return [("heading", heading, build_heading), ("at-a-glance row", row, build_row)]


def landing_rules(version, tag, date):
    display = display_of(version)
    head = re.compile(
        r'(<div class="spec-head">\s*<span>Current build</span>\s*<b>)([^<]+)(</b>)'
    )
    eyebrow = re.compile(r'(<p class="eyebrow">)([^&<]+)(&middot;[^<]*)(</p>)')
    card = re.compile(
        r"(<p>)(v[\w.\-]+)( is the newest build, published )(\d{1,2} \w+ \d{4})(;)"
    )

    published = re.compile(r"(<dt>Published</dt><dd>)([^<]+)(</dd>)")
    icons = re.compile(r"(<dt>Icons</dt><dd>[^<]*</dd>)(\n\s*)")

    def build_head(match):
        return f"{match.group(1)}{version}{match.group(3)}"

    def build_eyebrow(match):
        return f"{match.group(1)}{display} {match.group(3)}{match.group(4)}".replace("  ", " ")

    def build_card(match):
        return f"{match.group(1)}{tag}{match.group(3)}{date}{match.group(5)}"

    def build_published(match):
        return f"{match.group(1)}{date}{match.group(3)}"

    def build_insert(match):
        indent = re.match(r"[ \t]*", match.group(2)).group(0)
        return f"{match.group(1)}\n{indent}<dt>Published</dt><dd>{date}</dd>{match.group(2)}"

    rules = [("spec card version", head, build_head),
             ("hero eyebrow", eyebrow, build_eyebrow),
             ("newest-build line", card, build_card)]
    if published.search(LANDING.read_text(encoding="utf-8")):
        rules.append(("Published row", published, build_published))
    else:
        rules.append(("Published row (added after Icons)", icons, build_insert))
    return rules


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--tag", required=True, help="the release tag, e.g. v3.5.7-alpha")
    parser.add_argument("--published-at", required=True, help="the release's published_at, ISO 8601")
    parser.add_argument("--dry-run", action="store_true", help="report the rewrites without writing them")
    args = parser.parse_args()

    for path in (README, CHANGELOG, LANDING):
        if not path.exists():
            raise SystemExit(f"missing {path}")

    tag = args.tag.strip()
    version = version_of(tag)
    date = published_date(args.published_at)
    report = Report(args.dry_run)

    rewrite(README, readme_rules(tag, date), report)
    rewrite(CHANGELOG, changelog_rules(version, tag, date), report)
    rewrite(LANDING, landing_rules(version, tag, date), report)

    for where, before, after in report.changes:
        print(f"changed {where}\n    was: {before}\n    now: {after}")
    for warning in report.warnings:
        print(f"warning: {warning}", file=sys.stderr)

    if not report.touched():
        print(f"{tag} ({date}): the docs already say this")
        return 0
    print(f"{tag} ({date}): {len(report.changes)} rewrite(s){' planned' if args.dry_run else ' written'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
