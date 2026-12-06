# PwEevee 3.6.0 — Patchs and Fixs

**Stable release · finished, untested · published 6 December 2026**

PwEevee 3.6.0 on Spotify 9.2.4 (build 920402656), for iOS 16.1 or later. This is the release for the
finished 3.6.0 tree. It has not been installed, launched or played on a physical device.

This file is the copy used for the GitHub release body; [CHANGELOG.md](CHANGELOG.md) remains the canonical
version-by-version history.

## Issues

| Issue | Fix | Status |
|---|---|---|
| [#14 — DJ mode still uses the old Now Playing UI](https://github.com/codeboy2012/PwEevee/issues/14) | DJ mode gets the redesigned header, play/skip controls, duration, lyrics, footer and cover handling; the DJ button stays and Share/the shared-by chip are hidden. | Fixed in code. Player harness passes; no real DJ session. Issue stays open until a device report. |
| [#15 — Custom Lyrics View overlaps the Spotify Connect button](https://github.com/codeboy2012/PwEevee/issues/15) | Connect's device name is hidden and its control is clipped to the footer glyph slot, with a real sibling tap target kept separate from EeveeSpotify's lyrics pill. | Fixed in code. Player harness passes; no real Connect view tree. Issue stays open until a device report. |
| [#16 — the reported 44.1 kHz refusal](https://github.com/codeboy2012/PwEevee/issues/16) | The report's 44.1 kHz refusal is handled in Sing's local audio-route check. Sing now accepts Spotify's local 44.1 or 48 kHz stereo float output and resamples a 48 kHz route around its 44.1 kHz separator. | Code fix in place. Build passes; no real Sing session on a 48 kHz route, and the reporter described it as a login attempt. Issue stays open until a device report confirms the diagnosis. |

The three issues are left open on GitHub because the fixes have not been confirmed on a device. The release is
marked **finished, untested**, not verified.

## What 3.6.0 has

- **EeveeSpotify settings, owned by PwEevee.** The Other mods and Experimental surfaces are gone. One
  EeveeSpotify page reads and writes its switches where it keeps them: look, true shuffle, clean links, local
  playlist downloads, offline lyrics, lyrics provider, debug logging, telemetry, rating prompts, remote
  configuration, and a door to its encoded groups. AMOLED stays with PwEevee's Appearance page.
- **Local playlist downloads are no longer forced off.** PwEevee had been resetting
  `localPlaylistDownloadEnabled` at launch. The switch now stays where the person puts it.
- **Downloads can repair itself.** The page reports the companion's version and can load
  `Frameworks/SpotifyAudioProbe.dylib` explicitly when a signer kept the file but dropped its load command.
  The repair row is on the unavailable page too, and a successful reload replaces that page with the live track
  actions.
- **One design system, drawn into the screens.** The settings pages and the redesigned Spotify screens share the
  warm ink, amber and lavender palette, rounded type and the new PwEevee hero. Home's cards carry a warm
  gradient backing and amber hairline, Library rows are soft cards, the docked player and the minimized tab
  bar's round buttons are warm glass, and the Home header scrim carries the same tint.
- **The EeveeSpotify row tells the truth.** Its version reads the bundle's Info.plist when present and falls
  back to the `PwEeveeComponents` manifest in the app's Info.plist, which is the version this package injected.
- **Every PwEevee component reports 3.6.0.** `spotifyglass`, the Downloads engine, the App Group shim, the
  Turkish translation, the Live Activity and the Safari opener all carry the 3.6.0 stamp in `PwEeveeVersion`;
  EeveeSpotify keeps its upstream 7.5.1 version.
- **Chroma removed from the package.** Its icon group and artwork are gone, leaving 47 alternate icons in
  Official, PwEevee, Eevee and Seasonal, plus the open Community group.

## Install

1. Download `PwEevee-3.6.0.ipa` below.
2. Sign it with AltStore, SideStore, Feather, ESign or Xcode. Nothing here is signed for you.
3. Install it over Spotify, then open **Spotify → Settings → PwEevee settings**.

## Verification

Passed locally:

- `gmake -j4` for the 3.6.0 tweak.
- Player harness build and the `look`, `dj` and `djduplicate` scenarios on an iPhone 17 Pro simulator running
  iOS 26.3. All three log `PASS`, including the #14 duplicate-art shapes and the #15 Connect slot and tap
  checks.
- `python3 -m unittest discover -s harness/release -p 'test_*.py'`: 20 tests, `OK`.
- `python3 scripts/update-release-docs.py --check`: no drift.
- The IPA package verifier and an archive integrity check.

Not verified:

- Installation, launch, playback, the settings UI or any real Spotify screen.
- A real Spotify DJ session (#14).
- A real Connect footer and its tap targets (#15).
- A real Sing session on a 48 kHz output route (#16).
- CarPlay, Apple Watch, Downloads on a device, or signing with a user certificate.

The IPA is unsigned. PwEevee is GPL-3.0; see the repository licence.

## File

| File | Size | SHA-256 |
|---|---|---|
| `PwEevee-3.6.0.ipa` | 224,475,533 bytes | `a8fa0e4fbaacda5bebf59bfab813fd011022a485bfffcdde79d54bbb1c3461a7` |

The local source IPA is `out/PwEevee-3.6.0-committed.ipa`; the release asset is uploaded as
`PwEevee-3.6.0.ipa`, matching the download name the release workflow uses.

## Publish checklist

- [x] Commit and push the 3.6.0 tree.
- [x] Attach `PwEevee-3.6.0.ipa` to the `v3.6.0` release.
- [ ] Install and launch once on a device; record the result.
- [ ] Confirm #14, #15 and #16 on a device, then close those issues if they hold.
- [x] Publish the release; the release workflow writes the stable feed and source from the published asset.
- [x] Bump the stable channel from 3.1.6.1 to 3.6.0.

`update.json` and `source-stable.json` name 3.6.0; install it over 3.1.6.1 or any earlier build.
