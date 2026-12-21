# PwEevee / Spotium landing page

The single page served at the official project domain, https://spotium.dpdns.org/. The current page is a temporary landing page while v4 is built: there is no
automated deploy step, no GitHub Pages workflow and no hosting configuration in the repository, so the site
is published by hand. It is not the finished v4 website and does not restore the retired v3 one.

- `index.html` is the whole page — one file, no build, no package install.
- `icon.png` is the app icon the page and its `?v=` cache-busted favicon use — the transparent Winter wreath,
  which reads on the page's dark ground.
- `apple-touch-icon.png` and `favicon.ico` are the 180 px iOS home-screen icon and the 64 px fallback favicon.
- `source-icon.png` is the icon `source-stable.json` points at: `icons/Seasonal/PwEevee-WINTER-2.icon`'s disc scaled to
  175% about its centre, so the artwork runs to the tile edges, composited on the iOS dark mode pair — a
  `#1C1C1E` → `#000000` vertical gradient standing in for `secondarySystemBackground` over `systemBackground`. It is
  opaque on purpose: a source client that fills transparent pixels with white (SideStore does) would otherwise put
  the disc on a white square.
- `ui/` is ten 900 px stills taken from a 4:17 screen recording of the settings pane on a real iPhone 17 Pro Max
  running iOS 27.0.1 with PwEevee 3.5.7 Beta, one per page (`01-root` through `10-downloads`), scaled from the
  device's own 1320 × 2868 frame so there is no surrounding chrome to crop. Frames that had a track on them are
  redacted: in `04-player` the cover card is painted over with a flat `#1B1B1E` plate, so no song title, artist or
  artwork ends up in the repository.
- Serve the directory with any static file server (`python3 -m http.server`) to look at it locally.

Under the hero are two **channel cards** — Stable and Beta — each carrying a full-width band across the bottom of
the card in green or violet. Every older build is part of Beta now. Their versions are not written by hand alone:
`scripts/update-release-docs.py --check` compares both cards with the source files, so a release that is not
reflected here turns the drift job red. That script's header also records why `source-stable.json`'s version field
holds the PwEevee build number rather than Spotify's 9.1.90.

Below the cards is the **Add a source** block. Its Beta and Stable cards carry one-tap source links for AltStore,
SideStore, LiveContainer and Ksign, plus a copy button for any other AltStore-compatible signer. The four schemes
are the ones those clients document; the copy button falls back to the raw `source-*.json` URL.

Under the channel cards is a **rail of the ten stills** in `ui/`, one card per page with a mono caption, scrolling
sideways and snapping into place; its note records the phone, iOS version and build the recording came from.

The live docroot is `/home/sleepy/pweevee-site/current` on the homelab host. The public canonical URL is https://spotium.dpdns.org/. The contact address is codeboy2012@spotium.dpdns.org; the catch-all receives inbound mail, and Apple Mail sends both new messages and replies from that same address. `mail.spotium.dpdns.org` is part of the Brevo sending infrastructure/return path, not a separate reply-from address. Copy `index.html`, `icon.png`,
`apple-touch-icon.png`, `favicon.ico`, `source-icon.png` and `ui/` there. It states the current build (3.6.0 on Spotify
9.2.4), points every download at
[GitHub Releases](https://github.com/codeboy2012/PwEevee/releases), and carries the GPL-3.0 terms in its
footer rather than the old commercial-use policy.
