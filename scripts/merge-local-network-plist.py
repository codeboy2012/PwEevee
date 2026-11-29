#!/usr/bin/env python3
"""Keep Spotify's Bonjour declarations when adding the mod's service types."""

import plistlib
import sys


# What Spotify itself browses for. A base IPA can carry more than this -- another build's own service types,
# named after whoever produced it -- and those ask iOS for a local-network permission nothing in this app
# uses, so only these three come through.
SPOTIFY_SERVICES = ("_spotify-ln-check._tcp", "_spotify-connect._tcp", "_googlecast._tcp")


with open(sys.argv[1], "rb") as source, open(sys.argv[2], "rb") as additions:
    original = plistlib.load(source)
    overlay = plistlib.load(additions)

services = original.get("NSBonjourServices", [])
if not isinstance(services, list):
    raise ValueError("Spotify's NSBonjourServices is not an array")
services = [service for service in services
            if isinstance(service, str) and service.lower() in SPOTIFY_SERVICES]
overlay["NSBonjourServices"] = list(dict.fromkeys(services + overlay["NSBonjourServices"]))
if not original.get("NSLocalNetworkUsageDescription"):
    overlay["NSLocalNetworkUsageDescription"] = "Find nearby speakers and devices for Spotify Connect and Cast."

with open(sys.argv[3], "wb") as output:
    plistlib.dump(overlay, output)
