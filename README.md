<p align="center">
  <img src="landing/icon.png" width="88" height="88" alt="PwEevee app icon">
</p>

<h1 align="center">PwEevee</h1>

<p align="center">
  <strong>One Spotify build. EeveeSpotify inside. A lot of PwEevee on top.</strong><br>
  PwEevee's own settings, audio effects, icons and packaging around EeveeSpotify, in one sideloadable IPA.
</p>

<p align="center">
  <a href="https://github.com/codeboy2012/PwEevee/releases"><img alt="Release" src="https://img.shields.io/github/v/release/codeboy2012/PwEevee?style=flat-square&amp;label=release"></a>
  <a href="LICENSE"><img alt="Licence: GPL-3.0" src="https://img.shields.io/badge/licence-GPL--3.0-blue?style=flat-square"></a>
  <img alt="Spotify 9.1.90" src="https://img.shields.io/badge/Spotify-9.1.90-1DB954?style=flat-square">
  <img alt="iOS 16+" src="https://img.shields.io/badge/iOS-16%2B-lightgrey?style=flat-square">
</p>

## Freebuff

Building with AI? [Freebuff](https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=rewards_link)
is free to join and runs high-end models while your code stays on your machine — **AI remote, work local.**

Join for free: https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=rewards_link

## Project statistics

<div align="center">

<a href="https://github.com/codeboy2012/PwEevee/releases"><img src="https://img.shields.io/github/downloads/codeboy2012/PwEevee/total?style=for-the-badge&amp;label=Downloads" alt="Total GitHub release downloads for PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/forks"><img src="https://img.shields.io/github/forks/codeboy2012/PwEevee?style=for-the-badge&amp;label=Forks" alt="GitHub forks of PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/watchers"><img src="https://img.shields.io/github/watchers/codeboy2012/PwEevee?style=for-the-badge&amp;label=Watchers" alt="GitHub watchers of PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/stargazers"><img src="https://img.shields.io/github/stars/codeboy2012/PwEevee?style=for-the-badge&amp;label=Stars" alt="GitHub stars for PwEevee"></a>

</div>

## What PwEevee is

PwEevee is a free, open-source Spotify customization project. It puts EeveeSpotify inside one IPA, takes
the settings both mods share into a single settings page, and adds its own work on top: a real audio-effects
chain, an app-icon picker, a lyrics backdrop, maintenance and diagnostics. Chroma was bundled in earlier
builds; it no longer is, but its icon artwork stays in the picker as its own group.

> **This tree is the 3.5 alpha.** `version.txt` says **3.5.7** and the builds here target **Spotify 9.1.90**.
> Features can be missing or change without notice, and bugs are expected. The last stable release is
> **v3.1.6.1**, still on [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases); the v4 rebuild is
> planned in [ROADMAP.md](ROADMAP.md).

## What the 3.5 build has

- **Audio effects**, the largest piece: a presets page with the built-in presets, your own, and AutoEq's
  headphone corrections; Manual mode that puts every effect's own card and curve editor on the page; and the
  effects themselves — 15-band equaliser and parametric curves, crossfeed, balance, bass, stereo width,
  dynamics, tube saturation, reverb, convolution with impulse responses, and Liveprog (EEL2) programs —
  applied to the player's audio out.
- **App icons**: 93 icons in five groups — Official, PwEevee, Chroma, Eevee and Seasonal — with search, a live
  preview of the icon in use, and a dark picture wherever an icon has a light panel. `icons/Community/` is
  open for icons people publish; it accepts pull requests and has no icons yet.
- **Lyrics in the background**: the line being sung is drawn behind the player's cover, word by word, with the
  next line under it.
- **Animated covers everywhere** (experimental, off by default): the playing track's Canvas or Apple Music clip
  is drawn over the same artwork wherever Spotify shows it — the now playing bar, the queue, artist pages,
  Home, Your Library and Search.
- **Maintenance**: Regular Spotify Mode stops the mod applying anything while keeping every setting; the
  resets are split by scope; every settings page says so at the top while the mode is on.
- **Settings export and import**, and **device logs** under Mod.
- **Other mods**: EeveeSpotify's own switches, read and written where it keeps them, with the ones PwEevee
  owns greyed out unless duplicates are explicitly allowed.
- **Experimental**: an honest page for Chroma 1.2.0-beta.3's free features, listing what has been ported
  (Balance, the settings backup) and what each remaining one still needs — no switch that does nothing.

## Install

You need a decrypted Spotify IPA build of PwEevee, signed with your own certificate — AltStore, SideStore,
Feather, ESign or Xcode. Releases are unsigned by design; nothing here is signed for you.

1. Download the newest IPA from [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases), or build
   one yourself (below).
2. Sign it with your sideloader and install it over Spotify.
3. Open **Spotify → Settings → PwEevee settings**.

If you would rather not build or sign anything yourself, a fork can produce the IPA for you in GitHub Actions —
see [Build it yourself](#build-it-yourself).

Never post a password, token, certificate or signing profile in a report.

## Build it yourself

### The IPA

Needs macOS, [Theos](https://theos.dev) in `$THEOS` (default `~/theos`), an iPhoneOS 26+ SDK, `gmake`, `ldid`,
`dpkg-deb` and `cyan`. The Spotify IPA is yours to supply: put a decrypted `9.1.90` IPA in `ipa/`.

```sh
make release     # the shipped build: no FLEX, into out/
make build       # same, with FLEX for inspecting screens
make install     # build, sign with your certificate, push to the phone on USB
```

`scripts/pipeline.sh <decrypted.ipa> [-o out.ipa]` does the work and takes `--no-flex`, `--no-safari`,
`--no-downloads`, `--install`, `--name`, `--icon` and `--custom-icon`. There are also `make test-safari` for the
link-routing and extension packaging checks, `make log` to stream the tweak's log lines, and `make trees` /
`make session` to record view trees from a device.

**No Mac of your own?** A fork can build it in the cloud. **Build your own PwEevee IPA**
(`.github/workflows/build-ipa.yml`) runs on a macOS runner, asks for a link to a decrypted IPA, and leaves an
unsigned IPA as a workflow artifact — or a `filebin.net` link if you choose that instead. `release` is the shipped
build and `build` adds FLEX for inspecting screens. Everything it needs is in the repository — the EeveeSpotify and
autoflex packages, the audio libraries, the icon set — so a fresh fork builds the same app this one does, with no
secrets and no signing certificate of its own.

### The simulator harness

`simulator/` builds the tweak's own pages as a plain UIKit app, so the settings interface can be built, changed
and looked at without Spotify, a phone or a certificate — the settings page it opens is the same
`App/ModSettings.m` the tweak builds. Open `simulator/PwEeveeSim.xcodeproj`, or:

```sh
cd simulator && python3 make-xcodeproj.py
xcodebuild -project PwEeveeSim.xcodeproj -scheme PwEeveeSim -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build
```

See [`simulator/README.md`](simulator/README.md) for what it covers and what it cannot.

## Repository layout

| Path | What is in it |
|---|---|
| `tweak/` | the tweak: `Sources/` (Core, Settings, Shared, Native, Redesigned, App, Diagnostics), `Makefile`, `control` |
| `icons/` | the icon groups the picker reads |
| `extension/` | the app extensions: App Groups, Downloads, Live Activity, OpenSpotify |
| `simulator/` | the Xcode harness that runs the pages without Spotify |
| `harness/` | small single-page harnesses used while building individual screens |
| `scripts/` | `pipeline.sh` and the tooling around it |
| `vendor/` | upstream material the build uses, each with its own licence: EeveeSpotify, autoflex, the audio libraries |
| `ipa/` | where your decrypted Spotify IPA goes — not in the repository |
| `out/` | build output — not in the repository |
| `landing/` | the temporary landing page |
| `plist/` | plists merged into the built app |

## Reporting and requests

Use the [issue chooser](https://github.com/codeboy2012/PwEevee/issues/new/choose) for bugs, crashes,
compatibility reports and feature requests, or write to
[codeboy2012@pweevee.skytweak.dpdns.org](mailto:codeboy2012@pweevee.skytweak.dpdns.org) if you would rather not use
GitHub. Include the
exact PwEevee, Spotify, iOS and device versions — each alpha's release notes say what was verified in that
build and what was not.

## Licensing

PwEevee is free software under the [GNU General Public License, version 3.0](LICENSE): you can use it, study it,
change it, share it, and sell what you build from it. Selling needs no permission — the licence is not a
non-commercial one — but its conditions travel with every copy: the complete corresponding source, the notices,
and GPL-3.0 for whatever you distribute. The licence grants no rights in the PwEevee name or its icon, so a paid
build has to stand as its own product.

[Commercial use, attribution and the licence](COMMERCIAL-USE.md) explains that in practice and lists the
material here that belongs to others: Chroma's icons (chroma.pw / spoti.pw) stay under PolyForm Strict 1.0.0 and
may not be used commercially, and EeveeSpotify together with Vitrine-Pixie's Pixie Download Manager are GPL-3.0.
Contributions come under the [CLA](CLA.md).

## Credits

PwEevee builds on **EeveeSpotify**, keeps **Chroma**'s (formerly Spoti.pw) icons in its picker, and uses
Vitrine-Pixie's Pixie Download Manager for downloads. Each upstream keeps its own identity and licence;
PwEevee does not claim their work as its own.

---

PwEevee is not affiliated with Spotify. Spotify is a trademark of Spotify AB.
