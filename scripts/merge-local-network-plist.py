#!/usr/bin/env python3
"""Keep Spotify's Bonjour declarations when adding the mod's service types."""

import plistlib
import sys


with open(sys.argv[1], "rb") as source, open(sys.argv[2], "rb") as additions:
    original = plistlib.load(source)
    overlay = plistlib.load(additions)

services = original.get("NSBonjourServices", [])
if not isinstance(services, list):
    raise ValueError("Spotify's NSBonjourServices is not an array")
# A base IPA produced by another mod can declare Bonjour types for its own Jam session, named after that mod --
# the 9.1.90 base this tree was built on does. Keeping them would ask iOS for a local-network permission nothing
# in this build uses, so they go; Spotify's types and the ones this build declares both stay. The marker is the
# other build's name, kept only so its leftovers are recognised.
services = [service for service in services
            if not (isinstance(service, str) and "_taurus" in service.lower())]
overlay["NSBonjourServices"] = list(dict.fromkeys(services + overlay["NSBonjourServices"]))
if not original.get("NSLocalNetworkUsageDescription"):
    overlay["NSLocalNetworkUsageDescription"] = "Find nearby speakers and devices for Spotify Connect and Cast."

with open(sys.argv[3], "wb") as output:
    plistlib.dump(overlay, output)
