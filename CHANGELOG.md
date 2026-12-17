# Changelog

Everything PwEevee has shipped, newest first: the 3.5 line, whose first published build is 3.5.7-alpha, every
published GitHub release, the one pull request the repository has taken, every issue, the work that went into the
repository between releases, and the upstream spoti.pw changelog the project grew out of.

Dates are publication dates on GitHub. 3.5.7-alpha is the first build of the 3.5 line to be published; 3.5.4-alpha
was made in the backend only.

## At a glance

| Version | Tag | Published | What it was |
|---|---|---|---|
| 3.6.2 | `v3.6.2` | 17 December 2026 | UUID fix for tweaks not loading, Downloaded files export, AutoMix Smart blend fixes |
| 3.6.1 | `v3.6.1` | 16 December 2026 | #27 black tab bar and #25 speed hang fixes on the 3.6.0 line |
| 3.6.0 | `v3.6.0` | 6 December 2026 | EeveeSpotify settings inside PwEevee, Downloads repair, the 3.6 redesign and the #14–#16 fixes |
| 3.5.9 | `v3.5.9` | planned | The first stable of the 3.5 line: Downloads on Spotify 9.2.4, the launch fix, Wrapped and the Headphones reliability work |
| 3.5.8.7-alpha | `v3.5.8.7-alpha` | 30 November 2026 | The in-app update feed: channels, release notes with install buttons, and team alerts |
| 3.5.8-alpha | `v3.5.8-alpha` | 29 November 2026 | Japanese and Turkish for the mod's own screens, a package with none of another build's pieces |
| 3.5.7-alpha | `v3.5.7-alpha` | 28 November 2026 | Chroma out of the package, 93 icons in five groups, Maintenance |
| 3.5.4-alpha | — | 18 November 2026 | The first alpha of the 3.5 line, built in the backend only |
| v3.1.6.1 | `v3.1.6.1` | 30 October 2026 | The icon system release |
| v3.1.5 | `v3.1.5` | 28 October 2026 | Downloads engine fix |
| 3.1.0 | `3.1.0` | 27 October 2026 | Major release on Spotify 9.1.90 |
| v2.2.0-pre | `v2.2.0-pre` | 23 October 2026 | First build made entirely by the unified pipeline |
| v2.1.0-pre | `v2.1.0-pre` | 10 October 2026 | EeveeSpotify 7.0.0 experiment |
| v2.0.0 | `v2.0.0` | 6 October 2026 | EeveeSpotify 7.0.0, Liquid Glass, redesigned settings |
| v1.3.0 | `v1.0.2` | 28 September 2026 | SpoTi.pw 0.23.0-beta baseline |
| v1.2.5 Alpha #2 | `v0.22.0-alpha.2` | 27 September 2026 | Custom app icons working |
| v1.2.0 Alpha #1 | `v0.22.0-alpha` | 26 September 2026 | The first unified PwEevee build |
| v1.1.0 | `v0.22.0` | 23 September 2026 | spoti.pw 0.22.0 |
| v1.0.0 | `v0.21.1` | 22 September 2026 | spoti.pw 0.21.1, the last build with Spoof Premium and Hide Ads |

The names and the tags do not agree on purpose: the first releases kept the tags of the spoti.pw versions they
were built from, and the repository's own numbering starts at v1.0.0.

## 3.6.2 — 17 December 2026

A stable release on 17 December 2026, made from the verified 3.6.1 tree. It fixes the tweak failing to load on
current iOS (the missing `LC_UUID` load command), adds a Downloaded files browser with folder export, and fixes
AutoMix Smart blend. It has not been installed, launched or played on a physical device; 3.6.0 was the last build
played on a physical iPhone.

### Issue fixes

* **Tweaks not loading on current iOS (`missing LC_UUID load command`).** PwEevee's build scripts and the Theos
  `tweak/Makefile` linked `spotifyglass.dylib`, `SpotifyAudioProbe.dylib`, the Live Activity extension and the
  Open in Spotify extension with `-Wl,-no_uuid`. Current iOS refuses an image without `LC_UUID`, so the tweak
  never loaded. Every image is now linked with a UUID; `scripts/package-local.sh` and `scripts/pipeline.sh`
  run `scripts/check-uuid.py` over the whole IPA and fail if any Mach-O lacks one. The `.deb` carries a
  `spotifyglass.dylib` built from the same 3.6.2 sources.
* **Downloaded files in Spotify.** Downloads now has a **Downloaded files** page that lists the songs in
  `Documents/Pixie Exports` and `Documents/Lossless`, including files inside subfolders. Tap a song to share
  it or save it to Files; each folder has an **Export** row that copies the whole folder with the Files picker.
  The lossless Downloads list's ⋯ menu also has Share. Both folders stay visible in Files under
  On My iPhone › Spotify.
* **AutoMix Smart blend said Premium was required.** The AutoMix flag forcer is now registered for the whole
  session and reads the AutoMix switch live, so toggling AutoMix (or using Smart blend) no longer needs a
  restart and turning it off stops forcing Spotify's flags. The remote-config rewrite now finds the flag list
  inside 9.2's wrapped `ResolveResponse` as well as the bare `ResolveConfiguration`, and it hooks both
  `setConfigurationProto:` and `setConfigurationProto:bootstrap:`. With AutoMix and Spoof Premium on,
  `SPTCoreProductState` answers Premium for the mixing entitlements (`mixing-tools=EDIT`,
  `supports_playlist_mixing=1`, crossfade/gapless support), which the Smart blend gate reads.

## 3.6.1 — 16 December 2026

A stable release on Spotify 9.2.4, made from the verified 3.6.0 tree. It fixes issue #27 (black tab bar),
adds a guard and diagnostics for issue #25 (speed hangs), and carries the 3.6.0 feature set. Its published
IPA and `.deb` were built without `LC_UUID` on four Mach-O images and are superseded by 3.6.2.

### Issue fixes

* **#27 — black tab bar.** The glass tab bar no longer hides Spotify's own bar before it has its row and
  icons, stands in a system picture or the tab's name when a glyph cannot be read, and retries shortly while
  Spotify builds the row.
* **#25 — speed hangs.** A failed source render now plays silence for the rest of the slice instead of failing
  Spotify's output callback, so playback keeps running; speed diagnostics count failed pulls and silent source
  slices.

## 3.6.0 — 6 December 2026

A stable release on Spotify 9.2.4, made from the verified 3.5.9-rc.4 payload. It has been installed and
played on a physical iPhone, where speed, pitch and reverb work, including when songs and playlists change.
Everything else remains unverified on a device, as recorded below.

### Issue fixes

* **#14 — Spotify DJ.** DJ mode now gets the redesigned header, play/skip controls, duration, lyrics, footer
  and cover handling, with the DJ button kept and Share and the shared-by chip hidden. The `dj` and
  `djduplicate` player-harness scenarios pass, including the stock duplicate-art shapes.
* **#15 — Connect in the footer.** Connect's device name is hidden and its control is clipped to the same
  slot as the other footer glyphs, while a real sibling tap target stays usable. The `look` harness scenario
  passes the separate-slot, hit-test and re-created-label checks.
* **#16 — Sing on a 48 kHz route.** Sing now accepts Spotify's local 44.1 or 48 kHz stereo float output and
  resamples a 48 kHz route around its 44.1 kHz model instead of reporting a 44.1 kHz requirement. The audio
  code builds, but the real Sing flow still needs a device check on a 48 kHz route.

### What changed

* **EeveeSpotify settings, owned by PwEevee.** The Other mods and Experimental surfaces are gone. One
  EeveeSpotify page reads and writes its switches where it keeps them: look, true shuffle, clean links,
  local playlist downloads, offline lyrics, lyrics provider, debug logging, telemetry, rating prompts,
  remote configuration, and a door to its encoded groups. AMOLED stays with PwEevee's Appearance page.
* **Local playlist downloads are no longer forced off.** PwEevee had been resetting
  `localPlaylistDownloadEnabled` at launch. The switch now stays where the person puts it.
* **Downloads can repair itself.** The page reports the companion's version and can load
  `Frameworks/SpotifyAudioProbe.dylib` explicitly when a signer kept the file but dropped its load command.
  The repair row is on the unavailable page too, which is where it is actually needed, and a successful
  reload replaces that page with the live track actions instead of leaving the person on a dead end.
* **One design system, drawn into the screens.** The settings pages and the redesigned Spotify screens share
  the warm ink, amber and lavender palette, rounded type and the new PwEevee hero. Home's cards carry a warm
  gradient backing and amber hairline, Library rows are soft cards, the docked player and the minimized tab
  bar's round buttons are warm glass, and the Home header scrim carries the same tint. The player and top-bar
  controls share the lavender-amber wash and a stroked rounded border that follows the capsule on iOS 26 as
  well as earlier versions. This is a structural pass, not a colour swap: the card and row backings, gradient
  films and border paths are new views and layers.
* **The EeveeSpotify row tells the truth.** Its version reads the bundle's Info.plist when present and falls
  back to the `PwEeveeComponents` manifest in the app's Info.plist, which is the version this package injected.
  The hero and about footer read the host Spotify version and the injected EeveeSpotify version from the
  build rather than repeating either in copy.
* **Every PwEevee component reports 3.6.0.** `spotifyglass`, the Downloads engine, the App Group shim, the
  Turkish translation, the Live Activity and the Safari opener all carry the 3.6.0 stamp in
  `PwEeveeVersion`; EeveeSpotify keeps its upstream 7.5.1 version.
* **Chroma removed from the package.** Its icon group and artwork are gone, leaving 47 alternate icons in
  Official, PwEevee, Eevee and Seasonal, plus the open Community group.

## 3.5.9 (in progress)

The 3.5 line's first stable release, on Spotify 9.2.4. It carries everything from 3.5.8.7-alpha, the
Downloads port and the launch, Wrapped and Headphones work below, with the mod updating itself from a stable
channel instead of an alpha one. The final candidate IPA is attached to the
[v3.5.9-rc.4 prerelease](https://github.com/codeboy2012/PwEevee/releases/tag/v3.5.9-rc.4); the stable release
is gated on a clean launch on a device.

3.6.0 is built from this payload and supersedes this section as the next release; the RC4 notes below remain
the detailed record of the 3.5.9 candidate.

### Player footer and DJ fixes (RC4)

The final candidate carries two player fixes found after RC3:

* **#15 — Connect in the footer.** Connect's device name is hidden and its pill is clipped to the same slot as
  the other footer glyphs. The glyph stays isolated from labels recreated after layout, while the control and a
  real sibling tap target remain usable.
* **#14 — Spotify DJ.** DJ mode now gets the redesigned header, play/skip controls, duration, lyrics, footer and
  cover handling. Its DJ button remains available, and Share and the shared-by chip are hidden in that footer.

Both are covered by the player harness on iOS 26.3 and by a clean Spotify 9.2.4 build; neither has been run on a
physical device or a real DJ session.

### Downloads on Spotify 9.2.4

Downloads now builds for the tree's Spotify 9.2.4 target instead of being skipped there. The offline limit
guard and the key-request mode fix have a second verified profile: the same guarded writes at 9.2.4's setter
and key call site, with the manager field offsets re-checked against that binary. The generated companion
constants now follow the IPA being patched. Spotify 9.1.90 keeps its existing profile and diagnostic
boundaries.

### Wrapped banner

The redesigned Home gets a Wrapped card at the top, under the header. It says where Wrapped will remain and
opens Spotify's own story when tapped.

* The card sits under the Home header and the feed is inset past it. It follows the title out as the page
  scrolls, and is only installed while the redesigned UI is on.
* Tapping it opens Wrapped through the same in-process, native and system routes the settings row uses, then
  removes the card for good. The choice is stored across launches.
* Wrapped always remains in Settings → PwEevee → Extras, whether or not the banner was dismissed.

### Launch fix

The 3.5.8.7 alpha's splash-screen hang, investigated from the reported `[EeveeSpotify] [HCUS] Patched
bootstrap` log. The release carries EeveeSpotify 7.5.0, which hooks the same bootstrap, customize and feed
responses as PwEevee. Both mods buffer one task. The working diagnosis, from the two hooks' source, is that
Eevee consumes the body PwEevee replays and Spotify is told the task completed without it; the process then
disappears about a minute later, consistent with a watchdog kill.

* PwEevee's response hooks now fix one owner at launch and stand down from the whole response path EeveeSpotify
  owns (bootstrap, customize, feeds, ads and logout probes) while Eevee's request patching is on. PwEevee keeps
  its in-process ad filtering, and still handles the response path when Eevee's patching is disabled or
  `EEVEE_DISABLE_ALL` is set.
* The owner is now known from the build's bundled EeveeSpotify as well as from its loaded dylib, and a NO is
  never cached before the image registers. The first request could previously freeze a NO, leaving PwEevee
  buffering the same bootstrap Eevee had already taken; the dylib check is now retried whenever another image
  loads.
* The shipped launch-fix alert is only shown to alpha builds older than 3.5.8.7, and the feed cache is tied to
  the running build, so a build that already has the fix no longer tells its owner to update to it.
* `eeveeHasPatchedBootstrap` is no longer written; even before this change it did not gate Eevee's hook.
* The 9.1.90 and 9.2.4 IPAs were rebuilt with the change and EeveeSpotify 7.5.1; a separate 9.1.90 control
  keeps the release's 7.5.0. None has been run on a device, so issue #9 stays open until a clean launch is
  confirmed.

### Headphones fix

The Audio effects › Headphones page could stop on a spinner when AutoEq did not answer, and a correction the
engine refused could leave a tick with no pop-up saying why.

* AutoEq's index and a headphone's GraphicEQ now ask `raw.githubusercontent.com` and jsDelivr at the same
  time and keep the first answer, so a blocked GitHub no longer fails the page by itself or spends a whole
  timeout before the mirror is tried.
* A list that cannot be loaded shows an alert with **Try again** (and the existing error row) instead of
  leaving the page looking like a silent failure. The alert is kept until the page is on screen when the
  failure arrives before it appears, and a saved list no longer swallows a failed pull-to-refresh.
* A downloaded correction is checked with the engine's own GraphicEQ parser before it is stored. If the
  engine then refuses it, the previous curve, switches and remembered pick are put back and the rejection is
  reported in an alert, rather than leaving a correction that never played looking current.
* A correction's folder now has its own key instead of sharing the Graphic EQ switch's key, so setting the
  switch no longer writes over it. A path saved the old way is moved over when first read.

## 3.5.8.7-alpha — 30 November 2026

The 3.5.8 alpha's build, with PwEevee updating itself from `update.json` and the update feed's own screens.

### Features

* **Update channels**, in Mod › Updates: Stable, Nightly and Alpha. Only the chosen channel's releases are
  offered, and the section redraws as soon as the choice is made.
* **A release sheet**, from the update banner and About › Latest release: the release's what's new, a Download
  button for the IPA, one-tap install buttons for SideStore, LiveContainer and AltStore, Sideloadly and eSign's
  download page, and the release page itself.
* **Team alerts**: on until switched off, shown as a popup with a title, a message and the team's own buttons.
* **Honest failures**: a feed GitHub will not serve is reported only in Mod Settings, on an Update feed row that
  opens a fresh check.

### Notes

* `update.json` replaces `version.txt`: the stable, nightly and alpha versions, each channel's release entry,
  and the alerts.
* The release workflow writes every published release into `update.json`, so the feed follows the releases
  without anybody editing it by hand.
* Everything in 3.5.8-alpha stays. Its splash-screen fix was incomplete: EeveeSpotify 7.5.0 never read
  the pref it wrote, so issue #9 is still open, and the pref write is now removed. A debug log from the
  affected device is needed to find the real trigger.

## 3.5.8-alpha — 29 November 2026

The 3.5.7 alpha's build, with the mod's own screens now readable in two more languages and the last trace of
another mod taken out of the package.

### Features

* Language, in Mod › Misc: System, English, 日本語 or Türkçe. System follows the phone, so a Japanese or Turkish
  device gets those pages with no setting changed; the picker saves straight away and the pages redraw, and
  Cancel is translated with everything else
* The settings pages in Japanese: page titles, section headings, every row and the choice pages' labels and
  notes, from a table keyed on the English the tweak already writes, so a string the table does not know stays
  English rather than going blank
* The rest of the mod in Turkish: a small dylib, inert unless Spotify itself runs in Turkish, swaps the English
  drawn by `spotifyglass.dylib` and `SpotifyAudioProbe.dylib` for Turkish at the UIKit setters the tweak draws
  through — lyrics, Sing, Downloads, the audio effects, alerts, menus and the tour included — and leaves
  Spotify's own labels, a song called "Close" among them, untouched. `extension/Turkish/untranslated.py` lists
  what a new build shows that the table does not cover yet
* `scripts/pipeline.sh` builds and injects the Turkish dylib; `--no-turkish` leaves it out
* A package of this build's own pieces only: the `OpenSpotify.appex` the base IPA carried — a leftover from the
  build it was produced from — is dropped at the end of the build, so the app lists one "Open in Spotify" row,
  and the 3.5.7 alpha's asset was rebuilt without it as well

## 3.5.7-alpha — 28 November 2026

Everything this build carries from the 3.5.4 alpha on. Chroma is out of the package — it is neither bundled
nor loaded — so what ships is PwEevee's own settings layer over EeveeSpotify.

### Features

* Edit info (from the unpublished 3.5.1 test build, carried in every build since): a song's ⋯ menu opens an
  editor for its title, artist and album, a still cover from Photos or Files, and animated artwork from a
  video or GIF, each with a switch that applies it to the whole album. Edits are stored by the mod and laid
  over Spotify's metadata, and Restore file's info puts the original back
* `simulator/`: an Xcode app that builds the tweak's own pages — starting with Audio effects, its curves and
  its library pages — as a plain UIKit app for the iOS Simulator, so the interface can be built, read and
  changed without Spotify, a phone or a signature. `simulator/make-xcodeproj.py` regenerates the project
  from its file lists; the README says plainly what the GPL-3.0 licence allows it and what it does not.
  A second page, Sources, shows how a page is brought in, and `-page audio` / `-page sources` opens one straight
  from `simctl` for screenshots
* Animated covers everywhere, experimental and off by default: the playing track's clip — the Canvas or
  Apple Music's animated cover the player already has — is drawn over its cover wherever a list shows the
  same artwork, so the now playing bar, the queue, artist pages, Home, Your Library and Search can move.
  A cover is matched on the artwork's own image, so it can miss one; it never animates another track's
* An Experimental section in settings for the Chroma ports: the page says plainly that everything on it is
  an experiment that may not work or may be unstable, lists the two features ported so far (Balance, the
  settings backup), and gives every Chroma free feature still to come its own row with what it needs — no
  switch that does nothing
* Settings backup (Maintenance), the second Chroma free feature ported: Export writes every
  `spotifyglass.` preference — audio presets, fonts, the icon, every switch and slider — to one JSON file
  to AirDrop or save, and Import reads it back, leaving keys the file does not mention alone, then offers
  the restart that makes Spotify read them
* Maintenance says where the ported features come from: Chroma 1.2.0-beta.3's free set, with its Plus-only
  parts skipped and any setting this build already had left as it is
* Balance in Audio effects, the first of Chroma's free features ported here: a switch and a Left / right
  slider that takes one side of the output down so uneven headphones or ears can be evened out, from -100%
  (hard left) through the middle to 100% (hard right), with the middle leaving both sides untouched
* Lyrics in the background: the line being sung is drawn behind the player's cover, the next line under it,
  with the words lighting up one at a time as they are sung — a light sweeps the whole line where the lyrics
  carry only line timing. Player → Background lyrics, off by default. It follows the
  timed lyrics like the karaoke view and steps aside while the lyrics screen is open
* The app icon picker lists 79 icons in six groups: Official, PwEevee, Chroma, Eevee, Community and Seasonal
* Search over the picker, by icon name, group or bundle name, with the field counting the icons in the build
* A new copy wears the Winter icon until the list is opened and another is picked, so a fresh install is
  seasonal without a trip through the settings
* Presets on the Audio effects page: the built-in ones in groups, your own saved from any setup, and AutoEq's
  headphones, all reachable from the rows under the effects' switch — which they were not before
* Manual mode on that page: off, it is the presets; on, every effect's card comes out to set by hand, and a
  preset picked before it stays applied
* A live preview card above the list: the icon the app is wearing, with its name, drawn from the same asset
  iOS draws on the Home Screen
* Icons with a light panel carry a dark picture for the dark appearance, and the list follows the app's
  appearance; the designs meant to be light stay light in both
* Maintenance, under Mod: Regular Spotify Mode's switch and the mode in effect, Reset All PwEevee Settings,
  Clear Cache with the size it will free, Full Data Reset, and what none of them touch
* Every settings page says so at the top while Regular Spotify Mode is on, since its switches are kept but
  not applied
* Community is a group people publish icons into, opened with a pull request that adds one folder; it is
  listed with a line saying so until the first one lands

### Fixes

* Licensing made explicit: the repository now carries GPL-3.0 in `LICENSE`, the README states it, and
  `COMMERCIAL-USE.md` is rewritten to match — selling a build is allowed under GPL-3.0's conditions rather than
  requiring written authorization, which the licence would not permit; the name and icon stay unlicensed and
  Chroma's PolyForm Strict icons stay out of anything commercial
* The settings page is split so the app and the simulator run one file: `App/ModSettings.m` holds the page, its
  row and the bodies of the four hooks, `App/ModSettingsHooks.x` is the Logos half and `App/ModSettings.h` the
  entry points between them. The simulator harness now opens the full page — the same list Spotify shows, every
  section and row — instead of a second copy of it
* Animated covers everywhere: a cover gives its clip back — the player stops, the layer is emptied and the view
  leaves the row — when the image view is handed an image that is not the playing artwork, and when it leaves
  its window, so a recycled cell no longer plays the previous track's video over the cover that replaced it;
  every cover's player also pauses while Spotify is in the background and picks up where it was on return
* Audio effects: Manual mode's subtitle wraps onto a second line instead of ending in an ellipsis beside
  its switch
* The official Spotify icon was drawn inverted, a black disc with green arcs on a green tile; it is the green
  disc with black arcs now
* Two duplicate Chroma palm icons are gone: Palms and Palms Flat, while Chroma Palms and Chroma Palms 2 stay
* "Keep them off" in Other mods › Allow duplicate mods turns the switch back off instead of leaving it on with
  nothing allowed
* The now playing bar no longer swaps its two lines: on a card whose labels carry no identifiers, the line
  above the title was taken for the title, which put the artist's name where the song goes — in the title's
  type — and the song in the small line under it
* Settings pages redraw their rows after an alert has decided a switch's value, so a switch cannot show one
  value while another is stored

### Changes

* EeveeSpotify rides along again: its package is in `vendor/eevee`, unpacked by the build and injected with
  its protobuf framework and bundle
* Mods › Other mods lists Spot.ti (legacy): the pre-Plus `0.23.0-beta` package kept at `vendor/legacy`, with
  its settings pointed at the pages they live in now
* `.github/workflows/build-ipa.yml` builds an IPA in a fork, with the decrypted Spotify IPA's link already
  filled in (the 9.1.90 app this tree targets) so pressing Run is enough, and prints the artifact's
  SHA-256; another link can be pasted to build against a different app
* Chroma's icons stay as a group; the mod itself is not bundled
* FLEX is in the build again, compiled into `spotifyglass.dylib` and shut until Settings › Advanced ›
  Developer tools is on

## 3.5.4-alpha — 18 November 2026

The first alpha of the 3.5 line: more to listen with, less to read.

### Features

* 54 built-in audio-effect presets, grouped under Bass, Vocals, Warmth, Space, Loudness, Headphones, Lo-fi and Fun,
  and a Surprise me row that picks one of them at random
* An app icon picker with 36 icons in six groups: Official, PwEevee, Chroma, Eevee, Community, Seasonal.
  with the stock Spotify icon to go back to
* FLEX is off until Settings › Advanced › Developer tools is turned on: its inspector entry points are held
  shut, and the tree server, screen dumps and probes that used to key off the dylib being present now key off
  the switch
* Settings › Mod shows when this copy's signature runs out (read from the installed profile) and, in the last
  two days, a red notice at the top of Settings plus one alert a day with how to sign it again
* Settings › Other mods: EeveeSpotify's own switches, imported into PwEevee and bound to the keys it reads, with
  the ones PwEevee owns greyed out and switched off in EeveeSpotify; there is nothing separate to import
* A Contributors page under Mod, listing the people the repository credits, each opening their profile on GitHub
* The Mod settings root is grouped into Playback, Interface, Extras, Advanced and About

### Changes

* Only the icons that are meant to be white (Spotify White, Chroma White) keep a white plate; every other icon
  is drawn on its own colour, with the logo flipped to black or white to stay visible
* Fixed the update feed
* Added the signing help and the contributors to PwEevee

### Versioning

A bug fix adds to the last number (3.5.4 becomes 3.5.5).

## v3.1.6.1 — 30 October 2026

The icon system release, and the last published build.

### Added

* 10 custom alternate app icons, each with its own name and preview
* Custom alternate app icons on iOS 17 and newer
* A new primary app icon
* Better icon registration for iPhone and for iPad

### Improvements and fixes

* The alternate app icon picker was reworked
* The iOS 26 requirement for picking a custom icon is gone
* IPA build and packaging improved, and the embedded `spotifyglass.dylib` and its release pin updated
* The launch and download problems found in testing are fixed; a tester confirmed it on issue #2

### Known issue

* EeveeSpotify is missing from this build. Chroma's Spoof Premium is the stated workaround; a permanent fix was
  planned for the next build.

Tested on an iPhone SE (2nd generation) on iOS 17.8.1 and an iPhone 17 Pro Max on iOS 27.2 RC.
`PwEevee-3.1.6.1.ipa`, 137.43 MB,
SHA-256 `05717c518848bde9b9a2be9a9a85722d3c8d4b6fc9ce010c4e68294728861c56`.

## v3.1.5 — 28 October 2026

One bug, three places.

* The embedded `SpotifyAudioProbe.dylib` exported its bridge symbol under the old name while PwEevee looked
  for `SAPPwEeveeBridge`;
  the names match now
* The embedded Downloads engine never loaded because its `LC_LOAD_DYLIB` load command was missing
* The unified build system and its dependency manifest now carry the right engine into the IPA

Downloads were verified on a device.

## 3.1.0 — 27 October 2026

A major feature release on Spotify 9.1.90, built around native downloads, lyrics, the lock screen, audio effects
and a faster app.

### Performance and quality of life

* Faster interactions, faster loading, less battery taken by the mod
* An option to stop the interface hiding itself
* More ways to arrange the navigation and the appearance

### Native downloads — Pixie Download Manager v1.3

Built on the Vitrine project and ported to Spotify 9.1.90.

* Spotify's own offline downloads for tracks, albums and playlists
* The album of the playing track, downloaded from the manager
* Redesigned download controls and album actions, and playlist and mix headers where Spotify offers both Add
  and Download
* Download status and diagnostics in Vitrine's settings, offline-device management with the current
  registration identified and removable, and JSON diagnostics exported in one action
* Downloads live in Spotify's offline storage; exporting MP3, M4A or OGG files is not part of it
* Roughly 45–75 MB for about 100 songs, as reported

### Lyrics

* Word-by-word highlighting with the surrounding lines softened, and a tap on a line jumps to that point
* Line translations, and translation into other languages where a source has one
* Genius annotations on selected lines
* Arabic and Hebrew read the right way round
* A landscape lyrics layout designed for landscape rather than a stretched portrait one, and the player's place
  kept on the way back
* Lyrics on the lock screen, several presentation styles, and animated artwork where it exists

### Sing and vocal controls

* Vocal volume from full down to silent where the audio stack allows it
* Lyrics that stay in time while singing along
* Vocals held in front of the listener on compatible AirPods with spatial audio

### Player, Live Activity and pages

* Animated album artwork in the player and on album pages, and Live Activity controls for playback, the queue
  and a sleep timer, with like and dislike from the lock screen
* Artist pages with the artwork and the name brought forward, and liked songs a step away
* A web view of what is playing on a laptop or a TV — artwork, lyrics, word timing — with the audio left on the
  phone and nothing to install on the screen

### Audio

* Speed with the pitch kept, pitch with the tempo kept
* Reverb, EQ, bass boost, compander, convolver and AutoEQ headphone correction
* Sound presets, among them Warm, Bass, Vocal, Electronic and Late Night

### Fixed

* Issue #1, the `Need an imageRef` exception when changing the icon inside LiveContainer
* Issue #2, songs that would not download
* Lock-screen bugs

### Known issues

* On iOS 17.8.1 (iPhone SE 2nd generation, Developer Mode on) the app launches but Spotify's login and
  registration answer with server errors; unresolved, planned for a later update
* On iOS 27.2 Developer Beta RC (iPhone 17 Pro Max) those errors do not happen
* Pixie targets Spotify 9.1.90 and one Vitrine revision; other binaries need their own port
* The jailbreak packages linked from the release were not rebuilt from the v1.3 sources and were not tested on a
  jailbroken device; the IPA was tested through LiveContainer and SideStore
* Long-term offline licence renewal was not verified
* Issue #3, a request for a clean decrypted Spotify 9.1.90 IPA, was closed as out of scope; the clean IPA ships
  as a release asset instead

## v2.2.0-pre Alpha #2 — 23 October 2026

The first build produced end to end by the unified pipeline, with nothing passed through as a prebuilt binary:
SpoTi.pw 0.22.0-alpha.2 rebuilt from source in CI on macOS 15 with Theos (commit `94962d9`, run 39952230740),
combined with EeveeSpotify 6.6.8-selfcontained.1, byte-verified.

### What was new

* **Exclusive premium settings:** `Spoof Premium` (SpoTi.pw) and `Eevee's Spoofed Premium` (EeveeSpotify) cannot
  both be on. Turning one on greys out and disables the other row in the same view; turning it off gives the
  other back at once; both may stay off, and a state with both on from an older build resolves one way
* **Change App Icons previews:** every alternate-icon row shows its real logo instead of a placeholder, and the
  alternate-icon dictionaries were validated for iPhone (`CFBundleIcons`) and iPad (`CFBundleIcons~ipad`),
  42 icons each
* **The PwEevee rebrand:** titles, preference labels, About and credits, the update check, the donate row
  ("Support PwEevee"), the lyrics provider's name and every user-facing URL now say PwEevee, and update checks
  ask the PwEevee repository's releases
* **The Discord banner is gone** from Mod Settings, About and onboarding, with no dead link and no gap left
* Kept on purpose: upstream attribution and licences, the on-device paths (`spoti.pw/AdBlock`,
  `spoti.pw/Audio effects`, `spoti.pw/JamesDSP`, `spoti.pw/LockArtwork`) so installed libraries survive, and the
  internal `spotifyglass` identifiers

### Verified, and not

216 checks passed across the build, deb-format, premium-exclusivity, settings, rebrand and README suites, the
pipeline's Mach-O checks passed, and 33 static probes of the shipped IPA and deb passed. Installation, launch,
playback, the settings UI on a device and the icon previews on screen were **not** verified — there was no
device or simulator run for this build.

## v2.1.0-pre Nightly #1 — 10 October 2026

An experiment: EeveeSpotify 7.0.0 inside a Spotify 9.1.88 base, with Apple Watch compatibility work.

* The signing account had run out of App ID registrations, so the build wears `com.skywatch.spotify` instead of
  `com.spotify.client`; it installs beside the official app, and Spotify data, settings and Keychain items may
  not carry over
* The `watchfix` in the file name is what the build was for, not a claim that the Watch works
* Every test on the list — install, launch, playback, the settings, the Watch, stability, the custom bundle
  identifier — was still pending when it shipped

## v2.0.0 — 6 October 2026

The move to the EeveeSpotify 7.0.0 generation, and a new shape for the project: two builds, one recommended.

* **EeveeSpotify 7.0.0** with Liquid Glass, a redesigned settings experience, the updated customization system,
  tab, appearance and player customization, the app flag tool, enhanced lyrics and karaoke, custom lyrics
  improvements, privacy and stability work, and the iOS 26/27 experience
* **`EeveeSpotifyv7.0.0.ipa`** (154 MB) is the recommended build, and the one that avoids the restrictions newer
  SpoTi.pw releases brought
* **`SpoTiv50.0.0+EeveeSpotifyv7.0.0.ipa`** (133 MB) is the optional combined build on SpoTi.pw 0.50.0; it does
  not carry every SpoTi.pw feature, and the newer SpoTi.pw releases put some of their functionality behind
  payment, which is part of why the standalone build is the recommendation

## v1.3.0 — 28 September 2026

SpoTi.pw 0.23.0-beta (upstream commit `49e02e2`) with EeveeSpotify 6.6.8, a unified settings experience,
PwEevee's own settings organisation and custom app icons.

It shipped with two compatibility warnings it could not clear: SpoTi.pw reported Spotify 9.1.76 as unsupported
because the mod identifies 9.1.78 as its target, and EeveeSpotify reported itself unsupported — both builds were
said to work anyway. Alongside the all-in-one IPA there was a SpoTi.pw-only build (`Spotpw v0.23.0 PRE.ipa`,
aimed at 9.1.78, explicitly not a fix) and the two `.deb` packages for people injecting into their own IPA.

## v1.2.5 Alpha #2 — 27 September 2026

Custom app icons started working: EeveeSpotify's icon support was integrated into PwEevee and tested with
Spotify 9.1.76, and the icons are picked from the EeveeSpotify settings.

The build itself was SpoTi.pw 0.22.0 with EeveeSpotify 6.6.8 and unified packaging, 133.05 MB. Spotify 9.1.84
was newer than anything it had been tested against and was not recommended at the time.

## v1.2.0 Alpha #1 — 26 September 2026

Codename Read Disc: the first unified build, SpoTi.pw 0.22.0 plus EeveeSpotify 6.6.8.

The reason for the merge: SpoTi.pw's Hide Ads and Spoof Premium were not expected to survive in later SpoTi.pw
releases, so EeveeSpotify came in to keep that ground covered, with both upstreams credited and the integration,
packaging, validation and distribution handled here. Custom app icons did not work yet, which was the headline
known issue.

## v1.1.0 — 23 September 2026

A spoti.pw 0.22.0 build, one day after the first release.

* Apple Music's animated album artwork on the lock screen where a track has no Canvas, and Canvas itself played
  as animated lock-screen artwork
* Audio effects moved onto the mod's own engine; libjamesdsp is gone
* Find in playlist as a glass search bar above the header, shown on pull-down
* Genius line meanings under the lyrics, the artist's own lines in a bubble and the rest underlined, opened in a
  sheet
* Mod › Licenses showing the mod's licence and the full text of the third-party ones
* Follow as a glyph that becomes a checkmark, the way Add to Library does
* Long settings notes shown in full instead of ending in an ellipsis, and fixes for Add to Library and Follow
  state, a hanging player menu, lyrics with no source, playlist cover sizing and fade on pull-down, and the
  redesigned player scrolling upward

## v1.0.0 — 22 September 2026

The repository's first release: a spoti.pw 0.21.1 IPA (tag `v0.21.1`), a matching decrypted Spotify IPA and the
`.deb`. Its notes say "released September 21"; GitHub published it on the 22nd.

**This is the last build with Spoof Premium and Hide Ads**, which is why the release tells anyone who wants
those two features to stay on it. It carried the Liquid Glass redesign for supported iOS versions, the updated
lyrics experience, Live Activity improvements, Mod Settings improvements, Ko-fi support and a better welcome
tour.

## Pull requests

* **#5 — Turkish translation of the mod's screens**, from `fatalpsd`, merged 7 November 2026 after a commit on
  2 November. It translates the settings and mod screens and only takes effect when Spotify itself is running in
  Turkish; a build can leave it out.

## Issues

* **#1 — Crash when changing the app icon in LiveContainer.** The icon change threw `Need an imageRef` inside
  LiveContainer's container. Closed on 25 October as completed; the fix shipped in 3.1.0 two days later.
* **#2 — Can't download songs.** Closed on 30 October as completed. The engine loading was fixed in v3.1.5 and
  the launch hang and download problems in v3.1.6.1, which a tester confirmed.
* **#3 — "ipa".** A request for a clean decrypted Spotify 9.1.90 IPA, closed on 26 October as not planned: it
  was outside what the project does, and the clean decrypted IPA went out as a release asset instead, with 3.1.0
  the next day and again with v3.1.6.1.
* **#4 — Lyrics button does nothing.** Filed on v3.1.6.1 with a second symptom in the same report: with
  animated artwork on, the static cover sat over the animation. Closed on 31 October as completed — the
  maintainer could not reproduce either on an iPhone 17 PM at Spotify 9.1.90, and the reporter came back to say
  a fresh re-sign fixed both.
* **#6 — Free account: every track is greyed out and can't be tapped (Pick & Play broken).** Open, filed
  28 November 2026: with a free account the app shows the tracks in a playlist but will not let them be played.

## Work in the repository between releases

The releases are the visible part; this is the rest of what the repository went through.

**Build and integration, September to October.** The deb pipeline's scripts got their exec bit back, CI was
pointed at the checked-out Theos (`THEOS`), the tweak dylib and plist were located wherever Theos leaves them,
`REPO` was resolved as the repository root, and the merge step learned to fill an empty destination directory
and to merge over an already-merged base instead of skipping it. The tests stopped insisting on a particular
`plistlib` interpreter and stopped tripping over `plutil`'s pretty-printed XML. The internal icons page class
was renamed so it stopped colliding with EeveeSpotify's.

**Packaging.** A Watch-aware packaging stage, README release automation, the Orion framework's `Info.plist`
stored verbatim instead of being rewritten with CRLF line endings, a `wbplist` dictionary-marker and
inline-count fix that Apple's parser accepts, and a publish step that keeps release downloads on GitHub's asset
host and links only canonical PwEevee IPA assets. The `docs/spoti.pw-builds` gitlink was dropped from CI.

**Premiums and settings.** The exclusive `Spoof Premium` / `Eevee's Spoofed Premium` work landed in several
steps: a settings flag read as the `BOOL` it is, explicit `^BOOL` signatures on the enabled blocks, and the
Spot.pw-style grey-out of the excluded row.

**The website, late October.** A rebuilt site: hero choreography with staggered reveals and wider visuals, a
release explorer with AltStore and SideStore source actions, a microinteraction pass, one responsive-overflow and
touch-target pass, floating pages for docs, compatibility, the FAQ, support, privacy and security, an in-browser
IPA, profile and `.p12` validation workshop, content-hashed asset URLs, and a visit-time release freshness check
that stays quiet and fails open. Statistics went in as a live band with a restrained count-up, fed by an hourly
`update-stats.pl` pipeline and a fifteen-minute site refresh that commits a snapshot only when the release
actually changed — later hardened so a snapshot commit cannot re-trigger itself, failures are counted truthfully,
an idle run is provably quiet and the recovery alert can be verified without exposing anything. The repository's
own verified download total is what the band shows.

**GitHub and docs.** Structured issue templates with a diagnostic flow, Chroma tracked from its official
website, live repository statistics and a star history in the README, a v4 transition note and a website
placeholder, the release block refreshed from the actual release, the v2.2.0-pre build documented, and the
3.1.5 and 3.1.6.1 product trees published as source. Stale references to retired site automation were removed,
the product tree was relocated, and v3.1.6.1's cleanup was finalised.

# Upstream: the spoti.pw changelog

PwEevee began as builds of [spoti.pw](https://github.com/skopevoj/spoti.pw), and every release up to v1.1.0 was
that project's code. Its changelog is kept below exactly as it was written there, for the versions our early
builds were made from.

## [0.22.0](https://github.com/skopevoj/spoti.pw/compare/v0.21.1...v0.22.0) (2026-09-23)


### Features

* Apple Music's animated album cover on the lock screen where the track has no Canvas ([e0d5538](https://github.com/skopevoj/spoti.pw/commit/e0d55383bc26149d7f3f5c803d07df0d0cf0e8bc))
* audio effects run on the mod's own engine, libjamesdsp is gone ([413b2d3](https://github.com/skopevoj/spoti.pw/commit/413b2d3e5647822961b3f9eed317c9accf729a4c))
* find in playlist as a glass search bar above the header, shown on pull-down ([#81](https://github.com/skopevoj/spoti.pw/issues/81)) ([36ed0a7](https://github.com/skopevoj/spoti.pw/commit/36ed0a798fb2f7756e8e62f2e0ee893b8329a1b8))
* line meanings from Genius on the lyrics, a bubble for the artist's own and an underline for the rest, opened in a sheet ([950baf7](https://github.com/skopevoj/spoti.pw/commit/950baf778f6aa342176f293bc2ab00f0e960640a))
* Mod &gt; Licenses shows the mod's license and the full text of the third-party ones ([c790445](https://github.com/skopevoj/spoti.pw/commit/c790445c70fcf6d0dea07b9550fa6d64a7fb87b7))
* play the track's Canvas as the lock screen's animated artwork ([c4b75e3](https://github.com/skopevoj/spoti.pw/commit/c4b75e3785de5a49407cd6762fb8cc30c26cf5fa))
* the artist's Follow is a glyph that turns into a checkmark, as add to library does ([#88](https://github.com/skopevoj/spoti.pw/issues/88)) ([f10bf8d](https://github.com/skopevoj/spoti.pw/commit/f10bf8d88e7d4a126ad143a77280999a64ab1c58))


### Fixes

* a long note under a settings section shows in full instead of ending in an ellipsis ([a6b1876](https://github.com/skopevoj/spoti.pw/commit/a6b187684356c83dad10cda2213f933886d6cc69))
* add to library turns into a checkmark, and Follow no longer flips from a glyph to a word ([#86](https://github.com/skopevoj/spoti.pw/issues/86), [#88](https://github.com/skopevoj/spoti.pw/issues/88)) ([e524034](https://github.com/skopevoj/spoti.pw/commit/e524034ed886ff624761ca2299940d7b143e380f))
* the player's more menu no longer hangs on loading and greys out lyrics for tracks no source has lyrics for ([#93](https://github.com/skopevoj/spoti.pw/issues/93)) ([283ac30](https://github.com/skopevoj/spoti.pw/commit/283ac308180468a1e124a3fb1e7a2ab9633d9241))
* the playlist's cover keeps its size and its fade after the page is pulled down past the top ([a83562c](https://github.com/skopevoj/spoti.pw/commit/a83562cd928fa7a710d8a28ddd32c9e7486a0fa7))
* the redesigned player can no longer be scrolled up ([#83](https://github.com/skopevoj/spoti.pw/issues/83)) ([62eee33](https://github.com/skopevoj/spoti.pw/commit/62eee3363981310b0e3d3c79e60acb2f9c309182))

## [0.21.1](https://github.com/skopevoj/spoti.pw/compare/v0.21.0...v0.21.1) (2026-09-21)


### Features

* a replayed welcome tour brings the donate sheet too ([7ddf0bf](https://github.com/skopevoj/spoti.pw/commit/7ddf0bf93d6f45faed74b9751ece758521bbf0a8))
* offer the donate sheet after the first tour ([cb7bf69](https://github.com/skopevoj/spoti.pw/commit/cb7bf69db0d3582c8d77aaa52ac0d0c5e830190b))
* support the project on Ko-fi ([b796643](https://github.com/skopevoj/spoti.pw/commit/b796643a5220c36cd556070d6279cb5fe05d7d45))


### Fixes

* Recents with Block telemetry on, Spoof Premium with a 304, lyrics cache eviction, protobuf length overflow, Set rule types, Live Activity update order ([4b21bed](https://github.com/skopevoj/spoti.pw/commit/4b21bed034953c9786521101da9f96197f949b90))
* trim the Lyrics settings page ([76b8577](https://github.com/skopevoj/spoti.pw/commit/76b85776d1b6c4306ade9f2c84cd8039cbae4b55))
* trim the Mod Settings descriptions ([79572ae](https://github.com/skopevoj/spoti.pw/commit/79572ae06b2a606f69d8314d87d57d302e1d0999))


### Chores

* release 0.21.1 ([f864787](https://github.com/skopevoj/spoti.pw/commit/f864787a474ac6225d99bebd4e67d312e0136ab8))

## [0.21.0](https://github.com/skopevoj/spoti.pw/compare/v0.20.0...v0.21.0) (2026-09-21)


### Features

* add check update endpoint ([f2a163c](https://github.com/skopevoj/spoti.pw/commit/f2a163cde6c95fa613baeeb652ec1de19bc14236))
* line-timed lyrics light line by line, plain lyrics show unsynced ([#61](https://github.com/skopevoj/spoti.pw/issues/61)) ([fa0ae4f](https://github.com/skopevoj/spoti.pw/commit/fa0ae4f02746c6312a7fad4cbcca8aeb4b2f50a2))
* the download button shows waiting, progress and downloaded, and shuffle is white when off ([#65](https://github.com/skopevoj/spoti.pw/issues/65)) ([f8d0e43](https://github.com/skopevoj/spoti.pw/commit/f8d0e433b39a2912128a169b09f5fd82474a12f6))


### Fixes

* a navbar tab opens its page instead of "can't open this type of link" ([#66](https://github.com/skopevoj/spoti.pw/issues/66)) ([b2288b3](https://github.com/skopevoj/spoti.pw/commit/b2288b320ca635744d0d52a712efd1e1ed6cba53))
* a playlist with the Mix feature on shows its picture instead of a black header ([59b8299](https://github.com/skopevoj/spoti.pw/commit/59b82990d17f044a1b98476d0927a5f3ea1811c7))
* an artist, album or playlist opened for the first time fills its hero when the picture lands ([1eb52fb](https://github.com/skopevoj/spoti.pw/commit/1eb52fb8f546c8563d0c4fba8e39455d9fe1e99d))
* artisti skip performance optimizations ([96bad59](https://github.com/skopevoj/spoti.pw/commit/96bad59eec5dfc397c760af26e602c2cb9d1977a))
* nothing of the mod ticks against a screen that is off ([0685135](https://github.com/skopevoj/spoti.pw/commit/0685135d669fb6709105f338859c78df56c0590d))
* rename auto update ([355b087](https://github.com/skopevoj/spoti.pw/commit/355b087b85fe61eec5a5872b9d6af28257a1c9a3))
* rename built ipa from workflow ([4e0292d](https://github.com/skopevoj/spoti.pw/commit/4e0292dbd882cd1cf4fb01de56d333089beae694))
* Sort and Mix are on the ⋯ sheet the first time it opens ([def7470](https://github.com/skopevoj/spoti.pw/commit/def7470a3428ab7b6193581048ae8d6e6f33edd8))
* the ⋯ menu's Speed and pitch row is white from its first frame ([#68](https://github.com/skopevoj/spoti.pw/issues/68)) ([ee97535](https://github.com/skopevoj/spoti.pw/commit/ee97535e0e2d1308783fda2650e489751a0ec8cf))
* the library sorts again, the entity pages keep their ⋯, and a creator opens from the line that names them ([7af6610](https://github.com/skopevoj/spoti.pw/commit/7af66109391860a53779ca8f829d8c0027935392))
* the player's background follows the playing track, and moves in its colours ([#58](https://github.com/skopevoj/spoti.pw/issues/58), [#59](https://github.com/skopevoj/spoti.pw/issues/59)) ([a70fe1a](https://github.com/skopevoj/spoti.pw/commit/a70fe1a01d30ae2ca7d6d6de40deda89788011a3))
* the player's lyrics, connect and queue row sits lower ([#54](https://github.com/skopevoj/spoti.pw/issues/54)) ([7b3308a](https://github.com/skopevoj/spoti.pw/commit/7b3308a22d48f3dd025c76980fadb5de4f98b337))

## [0.20.0](https://github.com/skopevoj/spoti.pw/compare/v0.19.0...v0.20.0) (2026-09-20)


### Features

* a release newer than the build says so on its own, a few seconds after Spotify comes up ([cf29254](https://github.com/skopevoj/spoti.pw/commit/cf292542ccfcc0ef15d63d49433742d1077eb029))
* Audio effects in Mod Settings, JamesDSP's switch and a card per effect with its sliders, curve or file library ([e41002b](https://github.com/skopevoj/spoti.pw/commit/e41002b1aec18466c6aafe257b3bcfd495ce9152))
* JamesDSP's effects on everything Spotify plays, run on each buffer its output unit finishes ([546245e](https://github.com/skopevoj/spoti.pw/commit/546245ee73073009ac89da0571e4d66272a912bc))
* lyrics sung at once lit together, dots through an instrumental break, and a line's pronunciation and translation ([669a0a5](https://github.com/skopevoj/spoti.pw/commit/669a0a5dbc0ce48397f36a8c319e0e99f0e62caf))
* Spicy Lyrics as a lyrics source, matched by Spotify's track id and timed to the syllable ([1d28754](https://github.com/skopevoj/spoti.pw/commit/1d28754aa19252800627acab4e98900a0403740d))
* the redesign is offered only on iOS 26, and what does not need its glass works under both looks ([1bbfca2](https://github.com/skopevoj/spoti.pw/commit/1bbfca2235187d9dfb13bc3cf085f7b5e070cc24))
* the Updates page, the changelog of every release newer than the build, read from the repo's GitHub Releases ([bca0efe](https://github.com/skopevoj/spoti.pw/commit/bca0efeb77e55544d694f8971e7a305d0e011add))
* Vibrations settings, a strength for the controls' taps and for Music Haptics, and what Music Haptics follows ([94058a0](https://github.com/skopevoj/spoti.pw/commit/94058a06536f8ca3a21d3d7a920564b0bfc489c0))


### Fixes

* a playlist Spotify makes shows its picture again instead of a black hero ([419d9dd](https://github.com/skopevoj/spoti.pw/commit/419d9ddb41f775d377efb5610496d461106ade9e))
* lyrics in right-to-left scripts sit against the right edge and are sung from the right, on the lyrics page and in the Live Activity ([61bd8ee](https://github.com/skopevoj/spoti.pw/commit/61bd8eedc90368a1bddecbf1f54e5381de6c8af2))
* Spicy Lyrics gives its word timing now the request carries the desktop client's identity ([c3d3047](https://github.com/skopevoj/spoti.pw/commit/c3d3047fc025264ed823d9a1aa0e9a5bec41d1a6))
* Spicy Lyrics gives its word timing now the request carries the desktop client's identity ([61febbe](https://github.com/skopevoj/spoti.pw/commit/61febbec110d351efd718e1a999f1e4b6bf28dbf))
* the add to library button shows the first time an album or playlist opens ([4ae246f](https://github.com/skopevoj/spoti.pw/commit/4ae246fb58d1b8ec1fd42cdc081690090ed798c1))
* the episode page and the playlist's Recommended songs no longer paint black bands over the page colour ([2edcb6c](https://github.com/skopevoj/spoti.pw/commit/2edcb6cede3b8d1d4868d92688189a9a7082b19f))
* the library's header buttons no longer land on its title when the page first opens ([4e5c576](https://github.com/skopevoj/spoti.pw/commit/4e5c57669c12a28a654b13bd641b5ba9d67c96c7))
* the now playing bar stays clear of the tab bar on a phone with a home button and under Offline or Private Session ([927b1c6](https://github.com/skopevoj/spoti.pw/commit/927b1c6a4b9229117e66150367b9f489448b47fc))
* the tab bar, the now playing bar and the mod's glass stay dark when the phone is in light mode ([1b83288](https://github.com/skopevoj/spoti.pw/commit/1b832882485d7f1fe0d50bd005f7a706ac969f8e))

## [0.19.0](https://github.com/skopevoj/spoti.pw/compare/v0.18.0...v0.19.0) (2026-09-18)


### Features

* albums and singles get the playlist's header, the Kit's own view over Spotify's blanked column ([307ba51](https://github.com/skopevoj/spoti.pw/commit/307ba514564ff481b4f1084cc6e43b4927c34400))
* the artist page gets the playlist's and album's header and loses its videos and tab strip ([57a2833](https://github.com/skopevoj/spoti.pw/commit/57a28330325c3e8f29e44c7274db85c31d90e832))
* the player grows out of the now playing bar's card and the cover flies out of its artwork, the way the Music app opens its player ([9eebe8d](https://github.com/skopevoj/spoti.pw/commit/9eebe8d8912902c0d4d1848dcfe2ba8413ec6dcd))
* the playlist header is the redesign's own, laid out like the Music app's, fed by the page's view model ([986c35d](https://github.com/skopevoj/spoti.pw/commit/986c35d29df3e8c095b76d3ac441b7a2c1aa6577))


### Fixes

* a lyrics walk that lost a request to a failure is not kept as "no lyrics" for the session ([4814a50](https://github.com/skopevoj/spoti.pw/commit/4814a506920b9ac3595e2b1dfd202db7a941ddb0))
* the artist page opens again, with more left in Spotify's row and drawn by the redesign in the top corner ([48b7eba](https://github.com/skopevoj/spoti.pw/commit/48b7ebaaf212de1d69fe45f567b8cb938119e99a))
* the artist page's liked row, carousels and See more fade no longer paint black bands over its colour ([1349340](https://github.com/skopevoj/spoti.pw/commit/134934027f7d66eb0478551114f6093dfaa5eb50))
* the home screen widget shows what is playing again, Spotify's App Groups moved into one the re-signed IPA has ([4b63f35](https://github.com/skopevoj/spoti.pw/commit/4b63f3599eb55efccd37d0e5162dd4c13d4e355a))
* the now playing bar and the tab bar keep their glass while the player closes, live glass behind Spotify's rendered stand-ins ([f1d184d](https://github.com/skopevoj/spoti.pw/commit/f1d184d416d4b7d337af643cb10c1c7d9f207ebc))

## [0.18.0](https://github.com/skopevoj/spoti.pw/compare/v0.17.0...v0.18.0) (2026-09-18)


### Features

* add backup settings ([daaf445](https://github.com/skopevoj/spoti.pw/commit/daaf445de51e72cd54fd599b5773c6fe9bba3056))
* add live activity lyrics ([94360e9](https://github.com/skopevoj/spoti.pw/commit/94360e98f6c1b06ad96fa43fb4674ae2f84ffdc1))
* add LRCLIB as the floor under the other lyrics sources ([ab78945](https://github.com/skopevoj/spoti.pw/commit/ab78945ecc114e3057af446c9d233d3e8f54cd1b))
* add new record trees flag ([8bbdb6e](https://github.com/skopevoj/spoti.pw/commit/8bbdb6e4eb224df8a7835586848df642068450db))
* Apple Music style lyrics only in the redesign and always on there, the native karaoke copy gone, and AGENTS.md and CLAUDE.md for agents ([cc24a25](https://github.com/skopevoj/spoti.pw/commit/cc24a25e29eaee1b103ca4019747884d3b3793b3))
* block the ad card under the player and make crossfade and automix play ([55c3c60](https://github.com/skopevoj/spoti.pw/commit/55c3c60f7726e10e1e3bd3e5d0984b56c003e56a))
* declutter the album page and put its blurred cover behind the header ([f414321](https://github.com/skopevoj/spoti.pw/commit/f414321444edb8e8261429677c42560f420c93fd))
* declutter the artist page and fade its photo into a blur ([d169287](https://github.com/skopevoj/spoti.pw/commit/d1692876dcd2f7290cff6da4e5d4f46cb2560f10))
* Home's shortcut tiles hold their cover inset on a surface tinted faintly by it, instead of the stretched blur ([3de8ea1](https://github.com/skopevoj/spoti.pw/commit/3de8ea1431ebca3243c72a282108c829dfadcb71))
* lyrics from a list of sources you put in order, and the word timing CJK always had ([e0e0076](https://github.com/skopevoj/spoti.pw/commit/e0e0076609927a44f9886c4fd07554eda844a297))
* lyrics from Musixmatch, with word timing from NetEase ([f640a2f](https://github.com/skopevoj/spoti.pw/commit/f640a2fd180b557bfe79f2663ed73cdcf70b0733))
* lyrics from the sources for tracks Spotify has none for ([11e6536](https://github.com/skopevoj/spoti.pw/commit/11e6536a42f83fc5fef6eb0052aff489afbcc5a4))
* navbar hide labels ([d4ebbd0](https://github.com/skopevoj/spoti.pw/commit/d4ebbd026879ba6e3a023576004f285bcbe6ba30))
* now playing hide device ([73f07e5](https://github.com/skopevoj/spoti.pw/commit/73f07e5652f9d8226458d4e8f304dc4938d31a0a))
* one Redesigned UI switch in place of Liquid Glass UI, glowing, with what it changes behind its info button ([2f8a8b8](https://github.com/skopevoj/spoti.pw/commit/2f8a8b81b54b3056ce887c17320bad14c3fc82f9))
* open Mod Settings by holding Home on the tab bar ([cd42edf](https://github.com/skopevoj/spoti.pw/commit/cd42edf49b5331292cf0594618770686a1b0c8de))
* pick the native or the redesigned player from tabs on the Player page, and drop the artist redesign ([21df22c](https://github.com/skopevoj/spoti.pw/commit/21df22cd6bbf223b51c83fd9912f29cb8b9ce0e8))
* put the blurred cover behind the playlist header ([c3039da](https://github.com/skopevoj/spoti.pw/commit/c3039dacf3b62c199c42a51b0528ba7c81a58619))
* put the sung line in the system now playing instead of a Live Activity ([0a75065](https://github.com/skopevoj/spoti.pw/commit/0a750651b5efd31c8944f28fdbf4c70eed08c479))
* record clean view trees screen by screen, each marked with the mod's settings ([98ba047](https://github.com/skopevoj/spoti.pw/commit/98ba047a5d71b791be5676202d9d6e7805fd9726))
* redesigned Home, decluttered to music on black, and a hang sampler for FLEX builds ([7168f76](https://github.com/skopevoj/spoti.pw/commit/7168f76919b6d0ee9a595060d59e869e190838f4))
* redesigned player and artist page behind their own switches (work in progress) ([bacc0df](https://github.com/skopevoj/spoti.pw/commit/bacc0df4be3a4f62689a3a9ca72b82b0919276ed))
* redesigned Search, the Browse page down to its categories on Liquid Glass tinted by their own colour ([e18311b](https://github.com/skopevoj/spoti.pw/commit/e18311b771520312b8631397809abb44c8c6c8cf))
* releases cut by Release Please with the .deb attached, and the … ([4f6fcdd](https://github.com/skopevoj/spoti.pw/commit/4f6fcdd16c82044463c065fcb4ed18e4a9c19bb3))
* releases cut by Release Please with the .deb attached, and the Updates row asks GitHub for the latest one ([349c5cf](https://github.com/skopevoj/spoti.pw/commit/349c5cf2c338fd58e44a248b2525608a932304c6))
* smooth the karaoke word sweep and lift ([dba0bcc](https://github.com/skopevoj/spoti.pw/commit/dba0bcc20971ef62754f833a5be4612f99af231e))
* soften the iOS 27 blur band under the top bar ([b7ca59e](https://github.com/skopevoj/spoti.pw/commit/b7ca59e275d5f9d40ec01dc99e0cde5085a904b6))
* speed and pitch sliders in the redesigned player's more menu, done on Spotify's audio between its mixer and its output ([c3fccc1](https://github.com/skopevoj/spoti.pw/commit/c3fccc1040f416f9f2b9a2faad4b806de1845c83))
* split Home & Library settings into Playlists, Library, Album and Artist pages ([927ed34](https://github.com/skopevoj/spoti.pw/commit/927ed34b6980e74da1b5e004e0a68469a3cc2cac))
* sweep the lyrics card under the player word by word too ([3dab9e9](https://github.com/skopevoj/spoti.pw/commit/3dab9e9a91bdd3cf071910d24937406a5800e3cf))
* the line being sung as a Live Activity in the redesign, on the lock screen and in the Dynamic Island ([900a64a](https://github.com/skopevoj/spoti.pw/commit/900a64ae5265c2142e32f66cb950ba9f02f8324e))
* the Live Activity on a page of its own, showing the lyrics, the queue or a control menu ([01111bb](https://github.com/skopevoj/spoti.pw/commit/01111bbf858171a4e9066ae37eede197f03c8f19))
* the lyrics in the redesigned player itself, the way the Music app shows them, and the player one screen that does not scroll ([d58d811](https://github.com/skopevoj/spoti.pw/commit/d58d811e58efc87f989940c9c4816e148e9dea06))
* the redesign always black with an accent colour of its own, and a restart offered when Redesigned UI flips ([8b43d26](https://github.com/skopevoj/spoti.pw/commit/8b43d264023c83693acbb8c8570075f63307d9ed))
* the redesigned album page, the Music app's layout laid over Spotify's own, and nothing under the tracks but the album itself ([dd8f4cd](https://github.com/skopevoj/spoti.pw/commit/dd8f4cdba7c319ecb33c3dfac8670b6e6daa64e2))
* the redesigned library, one large title and no filter pills over Spotify's own list ([63b5f12](https://github.com/skopevoj/spoti.pw/commit/63b5f12fc08f853dca157a9af49591290c2b3c4d))
* the redesigned playlist page, the Music app's layout laid over Spotify's own header ([87a8cd9](https://github.com/skopevoj/spoti.pw/commit/87a8cd92192c0dbfd6f9549a155404ea610b56df))
* the Redesigned UI switch shows its rainbow while off, and its ⓘ says in two lines what each look is ([b828ce1](https://github.com/skopevoj/spoti.pw/commit/b828ce138f90faef8ef04ecf6a883031aea26c3f))
* the welcome tour as a pick between the redesign and the legacy look, with Hold Home for settings ([083395b](https://github.com/skopevoj/spoti.pw/commit/083395b050f898bdb9f6a0e74f80a44915036340))
* the welcome tour down to one page, Redesigned UI offered switched on ([9dd74bf](https://github.com/skopevoj/spoti.pw/commit/9dd74bfa43f4554efb56f65e5954deb5db5e8d4c))
* the welcome tour warns the redesign is a beta, with a link to report bugs ([83b1fd3](https://github.com/skopevoj/spoti.pw/commit/83b1fd36dcfcff4bc26b72e11cf12efc1baca8ba))
* turn the redesigned player's play glyph at the tap, and keep the Player page's shared rows above the player tabs ([53ebda6](https://github.com/skopevoj/spoti.pw/commit/53ebda6959ef47e87dd454548edbe4aac5cb35f4))
* Vibrations in the redesign, taps for the player's controls and Music Haptics played along with the song ([387533d](https://github.com/skopevoj/spoti.pw/commit/387533dcdc60b68698c8b5ae1d860f77ac0a2a1e))


### Fixes

* clean up now playing settings ([ee23334](https://github.com/skopevoj/spoti.pw/commit/ee23334271e56214628bb6d504298d4a77684ca7))
* flashing hiding components ([2a74f83](https://github.com/skopevoj/spoti.pw/commit/2a74f83c3c90acb00d05a6375cec7d7aa8cadb03))
* gather App Intents protocols with the flag Xcode 26 swiftc accepts ([4d0328a](https://github.com/skopevoj/spoti.pw/commit/4d0328aa05bda5f8d2b235392dcd0ad40f17c8a4))
* Home's shelf headings held on Spotify's own label instead of a frame ([bbaaf50](https://github.com/skopevoj/spoti.pw/commit/bbaaf501f92a19c34f390f383195e079f826b486))
* keep the karaoke fade over the lines as the page scrolls ([7f4ea5d](https://github.com/skopevoj/spoti.pw/commit/7f4ea5d66cf337b9ca35b50d466bccefec0e2f68))
* Liked Songs laid out like a playlist, its title centred, Shuffle Play in the middle with its glyph, and no blue band as it scrolls ([b203f20](https://github.com/skopevoj/spoti.pw/commit/b203f20e9cd5463a029fba7064ad40dc64c13b90))
* pipeline issue ([1dd3070](https://github.com/skopevoj/spoti.pw/commit/1dd30701146ca52f3dda44a2d38ed397f88ada61))
* pipeline makelevel ([6895a4e](https://github.com/skopevoj/spoti.pw/commit/6895a4e19f3b895dc54b67bd1d361b2393a2ffa6))
* the album page's black band under the title as it scrolled, and its field taking Spotify's colour where Spotify has one ([8dc7a7f](https://github.com/skopevoj/spoti.pw/commit/8dc7a7f0ef98d84ee00bd533d7ed1af5c2968ab3))
* the playlist's action row half arranged after opening, its buttons moved by a transform Spotify's layout leaves alone ([9dd784e](https://github.com/skopevoj/spoti.pw/commit/9dd784e11e9f242b503a16724722f200655cdbe8))
* the playlist's colour wash and play disc back over the picture after pressing Play ([8666f7b](https://github.com/skopevoj/spoti.pw/commit/8666f7b4300c6da841930c59783c267b069c540b))
* the playlist's picture stopped short of the title, and Spotify's play disc showed while the page opened ([3007e05](https://github.com/skopevoj/spoti.pw/commit/3007e0564651149508bddf90d446e0caca52b666))
* udpate makefile to support .swift ([82bb7b5](https://github.com/skopevoj/spoti.pw/commit/82bb7b54e4016a80f8915e99cf7e77d189b833c8))


### Performance

* karaoke line views for the lines in sight only, and no blur on the card ([28f2323](https://github.com/skopevoj/spoti.pw/commit/28f23235688d486c424343ca68de6a9f5999b282))
* let the player open and close smoothly with the karaoke card under it ([103cf88](https://github.com/skopevoj/spoti.pw/commit/103cf886f6f354fae0b6d02cc4000c7868a2247b))
* measure the karaoke song off the main thread and make its line views a few a frame ([9bbec02](https://github.com/skopevoj/spoti.pw/commit/9bbec027c3ca6308b7d2f09addafa61e3563d28a))
