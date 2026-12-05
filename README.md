<p align="center">
  <img src="landing/icon.png" width="88" height="88" alt="PwEevee app icon">
</p>

<h1 align="center">PwEevee</h1>

<p align="center">
  <strong>One Spotify build. EeveeSpotify inside. A lot of PwEevee on top.</strong><br>
  PwEevee's own settings, audio effects, icons and packaging around EeveeSpotify, in one sideloadable IPA.
</p>

<p align="center">
  <a href="https://github.com/codeboy2012/PwEevee/releases"><img alt="Release" src="https://img.shields.io/github/v/release/codeboy2012/PwEevee?style=flat-square&amp;label=release&amp;include_prereleases"></a>
  <a href="LICENSE"><img alt="Licence: GPL-3.0" src="https://img.shields.io/badge/licence-GPL--3.0-blue?style=flat-square"></a>
  <img alt="Spotify 9.2.4" src="https://img.shields.io/badge/Spotify-9.2.4-1DB954?style=flat-square">
  <img alt="iOS 16+" src="https://img.shields.io/badge/iOS-16%2B-lightgrey?style=flat-square">
</p>

## Freebuff

Building with AI? [Freebuff](https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=token_milestone_link)
is free to join and runs high-end models while your code stays on your machine — **AI remote, work local.**

Join for free: https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=token_milestone_link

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

> **This tree is the 3.5 line, published as
> [v3.5.8.7-alpha](https://github.com/codeboy2012/PwEevee/releases/tag/v3.5.8.7-alpha) on 30 November 2026.**
>
> **3.5.9 is in progress.** The first stable build of the 3.5 line is built and checked locally on Spotify
> 9.2.4. Its final candidate is attached to the [v3.5.9-rc.4 prerelease](https://github.com/codeboy2012/PwEevee/releases/tag/v3.5.9-rc.4),
> a prerelease that is in the Beta source but not in the update feed. It has not been run on a device: the stable
> channel remains **3.1.6.1** until the final `v3.5.9` release
> is promoted and a clean launch is confirmed. Issue #9 is still open for that reason.
>
> **Launch fix, 3 December 2026:** the 3.5.8.7 release carries EeveeSpotify 7.5.0, whose response hook and
> PwEevee's own both buffer the same bootstrap reply. The working diagnosis, from the reported log and the
> two hooks' source, is that Eevee consumes the body PwEevee replays and Spotify is told the task completed
> without it; the process then disappears about a minute later, consistent with a watchdog kill. The
> `eeveeHasPatchedBootstrap` write could not prevent that and is gone. PwEevee now fixes one owner at launch:
> while Eevee's request patching is on it leaves the whole Spotify response path (bootstrap, customize, feeds,
> ad and logout probes) to Eevee, and keeps its own in-process ad filtering. The bundled copy is recognized
> before its dylib registers, and a first-request NO is no longer cached, so the two hooks cannot both take
> the first bootstrap. The normal 9.1.90 and 9.2.4 rebuilds carry this with EeveeSpotify 7.5.1; a 9.1.90
> control keeps the release's 7.5.0. Neither has been run on a device, so issue #9 stays open until a clean
> launch is confirmed. 3.5.7-alpha is superseded.
> `update.json` names **3.5.8.7-alpha** on the alpha channel; that published build is on **Spotify 9.1.90**, and this tree now targets **Spotify 9.2.4**. Downloads is now included in both builds: its native entry points and guard trampolines are verified for 9.1.90 and 9.2.4, and the pipeline patches whichever of the two it is given. The mod's own screens can be drawn
> in Japanese or Turkish, and the package holds nothing of the build it was produced from. Features can be missing or
> change without notice, and bugs are expected. Stable releases are on
> [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases); the v4 rebuild is planned in
> [ROADMAP.md](ROADMAP.md).

## What the 3.5 build has

- **Audio effects**, the largest piece: a presets page with the built-in presets, your own, and AutoEq's
  headphone corrections; Manual mode that puts every effect's own card and curve editor on the page; and the
  effects themselves — 15-band equaliser and parametric curves, crossfeed, balance, bass, stereo width,
  dynamics, tube saturation, reverb, convolution with impulse responses, and Liveprog (EEL2) programs —
  applied to the player's audio out.
- **App icons**: 78 alternate icons in five groups — Official, PwEevee, Chroma, Eevee and Seasonal — with search, a live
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
- **Update channels and alerts**: `update.json` names the stable, nightly and alpha versions; PwEevee settings ›
  Updates picks the channel whose releases are offered. Stable offers finished builds only, Nightly offers the nightly
  and stable releases, and Alpha offers every release — alpha, nightly and stable. Each release entry carries a short
  what's new and buttons for the IPA, SideStore, LiveContainer, AltStore and the other installers, written
  automatically by the release workflow.
  Alerts, on by default, shows the team's notices as a popup with their own title, message and buttons. If GitHub
  cannot be reached, only that section says so.
- **stats.fm**: connect a public stats.fm profile to see its listening time, top tracks and artists for the
  last 4 weeks, 6 months and all time, its newest 50 plays, and the playing track's play count on the full
  player's cover. No password or token is stored; the public profile username is all the mod keeps.
- **Wrapped**: a banner at the top of the redesigned Home opens Spotify's own Wrapped story. Tapping it
  dismisses it for good; Wrapped always stays at Settings → PwEevee → Extras → Wrapped. The route is present
  in the 9.2.4 app.
- **Other mods**: EeveeSpotify's own switches, read and written where it keeps them, with the ones PwEevee
  owns greyed out unless duplicates are explicitly allowed.
- **Experimental**: an honest page for Chroma 1.2.0-beta.3's free features, listing what has been ported
  (Balance, the settings backup) and what each remaining one still needs — no switch that does nothing.

## Screenshots

Ten stills of the settings pane, taken on a real **iPhone 17 Pro Max** running **iOS 27.0.1** with **PwEevee
3.5.7 Alpha**, then scaled down to 900 px wide. The row scrolls sideways on a narrow window; every image also
opens full size from [`landing/ui/`](landing/ui), and the page that uses them is in [`landing/`](landing).

<table>
  <tr>
    <td align="center"><a href="landing/ui/01-root.png"><img src="landing/ui/01-root.png" width="150" alt="Root menu"></a><br><sub>Root</sub></td>
    <td align="center"><a href="landing/ui/02-app-icon.png"><img src="landing/ui/02-app-icon.png" width="150" alt="App icon picker"></a><br><sub>App icon</sub></td>
    <td align="center"><a href="landing/ui/03-appearance.png"><img src="landing/ui/03-appearance.png" width="150" alt="Appearance"></a><br><sub>Appearance</sub></td>
    <td align="center"><a href="landing/ui/04-player.png"><img src="landing/ui/04-player.png" width="150" alt="Player, cover styles"></a><br><sub>Player</sub></td>
    <td align="center"><a href="landing/ui/05-lyrics.png"><img src="landing/ui/05-lyrics.png" width="150" alt="Lyrics"></a><br><sub>Lyrics</sub></td>
    <td align="center"><a href="landing/ui/06-audio-effects.png"><img src="landing/ui/06-audio-effects.png" width="150" alt="Audio effects"></a><br><sub>Audio effects</sub></td>
    <td align="center"><a href="landing/ui/07-presets.png"><img src="landing/ui/07-presets.png" width="150" alt="Presets"></a><br><sub>Presets</sub></td>
    <td align="center"><a href="landing/ui/08-premium-and-ads.png"><img src="landing/ui/08-premium-and-ads.png" width="150" alt="Premium, ads and privacy"></a><br><sub>Premium &amp; ads</sub></td>
    <td align="center"><a href="landing/ui/09-labs.png"><img src="landing/ui/09-labs.png" width="150" alt="Labs"></a><br><sub>Labs</sub></td>
    <td align="center"><a href="landing/ui/10-downloads.png"><img src="landing/ui/10-downloads.png" width="150" alt="Downloads"></a><br><sub>Downloads</sub></td>
  </tr>
</table>

The player still has its cover card painted over with a flat plate, so the track that was playing is not in the
picture.

## Install

You need a decrypted Spotify IPA build of PwEevee, signed with your own certificate — AltStore, SideStore,
Feather, ESign or Xcode. Releases are unsigned by design; nothing here is signed for you.

1. Download the newest IPA from [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases), or build
   one yourself (below).
2. Sign it with your sideloader and install it over Spotify.
3. Open **Spotify → Settings → PwEevee settings**.

### Sources

Each channel has a source of its own. A sideloader installs the newest entry of a source and cannot install an
older version, so picking a channel means adding its source:

| Channel | Source |
| --- | --- |
| Stable | `https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-stable.json` |
| Beta | `https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-beta.json` |
| Alpha (legacy) | `https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-alpha.json` |
| Nightly (legacy) | `https://raw.githubusercontent.com/codeboy2012/PwEevee/main/source-nightly.json` |

Stable takes GitHub releases with the `prerelease` flag off; Beta takes releases with it on, including release
candidates. The old Alpha and Nightly links still work for existing installs; new prereleases are also published
in Beta. All four install as `com.spotify.client`, so switching channels replaces the app rather than stacking
beside it. `scripts/sync-sources.py` writes every file in the same shape and keeps Stable and Beta current from
the release metadata.

If you would rather not build or sign anything yourself, a fork can produce the IPA for you in GitHub Actions —
see [Build it yourself](#build-it-yourself).

Never post a password, token, certificate or signing profile in a report.

## Build it yourself

### The IPA

Needs macOS, [Theos](https://theos.dev) in `$THEOS` (default `~/theos`), an iPhoneOS 26+ SDK, `gmake`, `ldid`,
`dpkg-deb` and `cyan`. The Spotify IPA is yours to supply: put a decrypted `9.2.4` IPA in `ipa/`.

```sh
make release     # the shipped build: no FLEX, into out/
make build       # same, with FLEX for inspecting screens
make install     # build, sign with your certificate, push to the phone on USB
```

A build reports `update.json`'s `version` unless `VERSION` says otherwise; a release candidate names itself
`make release VERSION=3.5.9`. The pipeline's filename carries the Spotify base (`...-Spotify-9.2.4.ipa`); the
release asset is uploaded as `PwEevee-3.5.9.ipa`, which is the name the feed's download and install buttons use.
`update.json`'s `buildSpotify` is the base the landing page names; keep it in step with the IPA.
When the release is published, `scripts/sync-sources.py` puts it in Stable or Beta from the GitHub `prerelease`
flag and gives every source the same shape; the Sync sources workflow runs it automatically. The old Alpha and
Nightly files are frozen legacy links; `scripts/update-source.py --tag v3.5.9` can still rewrite one by hand,
but the release workflows no longer use it.

`scripts/pipeline.sh <decrypted.ipa> [-o out.ipa]` does the work and takes `--no-flex`, `--no-safari`,
`--no-downloads`, `--install`, `--name`, `--icon` and `--custom-icon`. There are also `make test-safari` for the
link-routing and extension packaging checks, `make log` to stream the tweak's log lines, and `make trees` /
`make session` to record view trees from a device.

**No Mac of your own?** A fork can build it in the cloud instead — see below.

### Building in GitHub Actions

`.github/workflows/build-ipa.yml` is `workflow_dispatch` only: fork the repository, paste a direct link to a stock,
decrypted **Spotify 9.2.4** IPA (build `920402656`), press **Run workflow**, and take the IPA from the run. The
workflow refuses another version, an encrypted base, or an already-modded IPA before it builds. No secrets and no
certificate — the artifact is unsigned, like every other build here.

What it does, in order: checks out the tree, hides the IPA link from the log, sets up the latest Xcode, checks out
Theos into the workspace with its submodules, runs `brew install make dpkg ldid` and `pip install cyan`, refuses to
continue without an iPhoneOS 26 SDK, downloads the IPA from the required `ipa_url` input and runs
`scripts/check-base-ipa.py` on it, builds `release` (or `build`, which carries FLEX), writes each IPA's size and
SHA-256 into the run summary, and uploads `out/*.ipa` as the `PwEevee-ipa` artifact — or to `filebin.net` instead,
if that is what you picked.

It needs nothing that is not committed. Every path it touches is at the root of this repository: `Makefile`,
`scripts/pipeline.sh`, `vendor/eevee/` (EeveeSpotify), `vendor/audio/` (the audio effects' libraries), `ipa/` and
`out/`. The FLEX that `mode: build` adds comes from
`vendor/com.hopeless.autoflex_0.0.1_iphoneos-arm.deb`, which is committed, so both modes have what they need.
`make release` is safe with the runner's BSD make because the build proper happens inside `scripts/pipeline.sh`,
which calls `gmake` itself.

**Verified rather than assumed.** Run
[46206746077](https://github.com/codeboy2012/PwEevee/actions/runs/46206746077) — `release`, about twenty minutes —
passed every step and produced `PwEevee-3.5.7.ipa`: 272,995,674 bytes, SHA-256
`bbba0461b6ee61dc2b09ea6938bc4e0fcec7065bf6df6071deca6402def52483`, with `spotifyglass`, `EeveeSpotify`,
`SpotifyAudioProbe` and `SpotifyGlassAppGroups` inside and no FLEX, which is what `release` means. A clean clone,
nothing secret in the repository, an installable-unsigned IPA out.

Two things worth knowing: `ipa_url` has no default, so a direct 9.2.4 link must be supplied and is not stored in
the repository; and the artifact expires on GitHub's 90-day retention.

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
GitHub.

**Not technical? Use the [Quick bug report](https://github.com/codeboy2012/PwEevee/issues/new?template=0-quick_bug_report.yml).**
The quick form requires only "What happened?"; everything else, including a screenshot, is optional. You do not need logs,
version numbers or settings paths to start it; a maintainer can ask for those later.

**Filing from the GitHub mobile app? Choose [Bug report (mobile)](https://github.com/codeboy2012/PwEevee/issues/new?template=0-bug_report_mobile.md).**
GitHub Mobile may show the template list even when a link points at this template; choose **Bug report (mobile)** from
that list. GitHub Mobile does not render the YAML forms in the app — they open in a browser — while this plain-text
template opens in the app. It asks for the problem, expected behavior, steps, frequency, versions, install method,
settings and evidence, but only "The problem" is required.

For a detailed report, include the exact PwEevee, Spotify, iOS and device versions — each alpha's release notes say
what was verified in that build and what was not.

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
