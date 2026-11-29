#!/usr/bin/env python3
"""Keep Spotify's Bonjour declarations when adding the mod's service types.

    scripts/merge-local-network-plist.py base.plist overlay.plist out.plist
"""

import plistlib
import sys

from spotify_bonjour import SPOTIFY_SERVICES


if len(sys.argv) != 4:
    raise SystemExit(__doc__.strip())

with open(sys.argv[1], "rb") as source, open(sys.argv[2], "rb") as additions:
    original = plistlib.load(source)
    overlay = plistlib.load(additions)

services = original.get("NSBonjourServices", [])
if not isinstance(services, list):
    raise ValueError("Spotify's NSBonjourServices is not an array")
known = set(SPOTIFY_SERVICES)
services = [service for service in services if isinstance(service, str) and service.lower() in known]
overlay["NSBonjourServices"] = list(dict.fromkeys(services + overlay.get("NSBonjourServices", [])))
if not original.get("NSLocalNetworkUsageDescription"):
    overlay["NSLocalNetworkUsageDescription"] = "Find nearby speakers and devices for Spotify Connect and Cast."

with open(sys.argv[3], "wb") as output:
    plistlib.dump(overlay, output)
