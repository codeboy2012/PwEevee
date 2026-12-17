# PwEevee 3.6.2 — Patchs and Fixs

**Stable release · built, untested on a device · published 17 December 2026**

PwEevee 3.6.2 on Spotify 9.2.4 (build 920402656), for iOS 16.1 or later. It is the 3.6.1 tree with the
UUID fix for the tweak not loading, a Downloaded files browser with folder export, and fixes for AutoMix
Smart blend. It has not been installed, launched or played on a physical device.

The repository [README](https://github.com/codeboy2012/PwEevee#readme) has the install, source and rebuild
details; [CHANGELOG.md](https://github.com/codeboy2012/PwEevee/blob/main/CHANGELOG.md) remains the canonical
version-by-version history.

## What changed

- **Tweaks not loading (`missing LC_UUID load command`).** PwEevee linked `spotifyglass.dylib`,
  `SpotifyAudioProbe.dylib`, the Live Activity extension and the Open in Spotify extension with
  `-Wl,-no_uuid`. Current iOS refuses to load an image without `LC_UUID`, so the tweak did not load.
  Every image is now linked with a UUID, and `scripts/package-local.sh` and `scripts/pipeline.sh` run
  `scripts/check-uuid.py` over the whole IPA and fail if any Mach-O lacks one. The `.deb` carries a
  `spotifyglass.dylib` built from the same 3.6.2 sources.
- **Downloaded files in Spotify.** Downloads now has a **Downloaded files** page listing the songs in
  `Documents/Pixie Exports` and `Documents/Lossless`, subfolders included. Tap a song to share it or save it
  to Files; each folder has an **Export** row that copies the whole folder with the Files picker. The
  lossless Downloads list's ⋯ menu also has Share. Both folders stay visible in Files under
  On My iPhone › Spotify (`UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace` are on).
- **AutoMix Smart blend said Premium was required.** The AutoMix flag forcer is registered for the whole
  session and reads the AutoMix switch live, so toggling AutoMix or Smart blend needs no restart and
  disabling AutoMix stops forcing Spotify's flags. The remote-config rewrite now finds the flag list inside
  9.2's wrapped `ResolveResponse` as well as the bare `ResolveConfiguration`, and it hooks both
  `setConfigurationProto:` and `setConfigurationProto:bootstrap:`. With AutoMix and Spoof Premium on,
  `SPTCoreProductState` answers Premium for the mixing entitlements (`mixing-tools=EDIT`,
  `supports_playlist_mixing=1`, crossfade/gapless support), which the Smart blend gate reads.

## Verification

Checked locally:

- `python3 scripts/check-uuid.py out/PwEevee-3.6.2.ipa` reports 18 Mach-O images, 0 without `LC_UUID`.
- The `spotifyglass.dylib` inside `com.spotipw_3.6.2_iphoneos-arm.deb` has an `LC_UUID`.
- `package-local.sh` reports PwEevee 3.6.2, bundled EeveeSpotify 7.5.1, Spotify 9.2.4, and the Downloads
  verification passes.
- The built IPA's `Info.plist` has `UIFileSharingEnabled=true`, `LSSupportsOpeningDocumentsInPlace=true` and
  `PwEeveeVersion=3.6.2`; the built `spotifyglass.dylib` contains the new Downloaded files page and
  product-state keys.
- The tweak builds and reports PwEevee 3.6.2.
- `python3 scripts/update-release-docs.py --check`.

Not verified:

- Installation, launch, tweak loading, the Downloaded files page, folder export or AutoMix Smart blend on a
  device. The exact Smart blend Premium gate was not reproduced; the fix covers the concrete flag,
  configuration-shape and product-state bugs found in the 9.2.4 code and EeveeSpotify 7.5.1.

The IPA is unsigned. PwEevee is GPL-3.0; see the repository licence.

## Files

| File | Size | SHA-256 |
|---|---|---|
| `PwEevee-3.6.2.ipa` | 223,886,012 bytes | `f6ded79bb52ebeb66274c34d5d71ddda20589033e4ba252fd97cfa5918cba0d0` |
| `com.spotipw_3.6.2_iphoneos-arm.deb` | 1,558,756 bytes | `f997d9ea5708761673896e06904ff24c7b3926437e72a40645d3f2f3162d7710` |

`PwEevee-3.6.2.ipa` is the unsigned app IPA for a sideloader; sign it with your own certificate before you
install it. `com.spotipw_3.6.2_iphoneos-arm.deb` is the `spotifyglass` tweak package (`com.spotipw`, version
3.6.2) for a rootful jailbroken device: it puts `spotifyglass.dylib` and its filter plist in
`/Library/MobileSubstrate/DynamicLibraries`; that `.deb` is built from the same 3.6.2 sources as the IPA.
The published 3.6.1 IPA and `.deb` lacked `LC_UUID` on four Mach-O images and are superseded by 3.6.2.

## Device check

- [ ] Install and launch once on a device; confirm the tweak loads and check Downloaded files export and
      AutoMix Smart blend.
