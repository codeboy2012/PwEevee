"""Release identity rules shared by the source, feed and docs writers."""

import re


def version_of(tag):
    return tag[1:] if tag.startswith("v") else tag


def is_rc(version):
    """3.5.9-rc.1, 3.5.9-RC2 and 3.5.9-rc are release candidates."""
    return bool(re.search(r"(?:^|[-.])rc(?:[.-]?\d+)?$", version, re.I))


def channel_of(version):
    version = version.lower()
    if is_rc(version):
        return "rc"
    if "alpha" in version or "beta" in version:
        return "alpha"
    if "nightly" in version or version.endswith("-pre"):
        return "nightly"
    return "stable"


def prerelease_key(prerelease):
    """rc.10 after rc.2, and alpha before alpha.1, the way the app reads a prerelease."""
    return tuple((0, int(part)) if part.isdigit() else (1, part) for part in prerelease.split(".") if part)


def version_key(version):
    """3.1.6.1 sorts above 3.1.6, and a release above the same numbers' prerelease."""
    core, _, prerelease = version.lower().partition("-")
    numbers = tuple(int(part) for part in core.split(".") if part.isdigit())
    return numbers, 1 if not prerelease else 0, prerelease_key(prerelease)


def refuse_rc(tag):
    """RCs are download-only; they must never rewrite a feed, source or channel card."""
    if is_rc(version_of(tag)):
        raise SystemExit(
            f"{tag} is a release candidate; RC releases are download-only and do not update a channel. "
            "Publish the final tag (for example v3.5.9) instead."
        )