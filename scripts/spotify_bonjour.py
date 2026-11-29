"""The Bonjour service types Spotify itself browses for.

A base IPA can declare more than this -- another build's own service types, named after whoever produced it -- and
those ask iOS for a local-network permission nothing in Spotify uses. The build keeps only these types, and the base
check refuses an IPA that declares anything else.
"""

SPOTIFY_SERVICES = ("_spotify-ln-check._tcp", "_spotify-connect._tcp", "_googlecast._tcp")
