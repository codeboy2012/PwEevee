# PwEevee simulator harness

The tweak's own pages, built as a plain UIKit app you can run in the iOS Simulator. It exists so anyone can open
the project, read and change the settings interface, and see the result without Spotify, a jailbreak, a signing
certificate or a phone. Spotify itself cannot go in the Simulator as it stands: the app PwEevee patches is the
arm64 **device** build — `Payload/Spotify.app/Spotify` is a Mach-O arm64 executable whose `DTPlatformName` is
`iphoneos` — so there is no Simulator slice to run. Rewriting that binary's platform can make a device app run
in an arm64 Simulator, which takes an Apple Silicon Mac and has no published result for Spotify; see
[Could the real Spotify run in the Simulator?](#could-the-real-spotify-run-in-the-simulator) below. The copy
the pipeline starts from is decrypted, which is what makes injecting a dylib possible at all; an App Store copy
is not, and that is a separate problem from the missing Simulator slice. Decrypted is not the same as
Simulator-buildable, which is exactly why this harness is made of the tweak's sources rather than of Spotify.

PwEevee is free software under the [GNU GPL v3.0](../LICENSE), and that covers this harness too: you may build
it, change it, publish it and sell it, as long as the GPL's conditions travel with it — the source, the notices,
and the same licence for what you distribute. The licence grants no rights in the PwEevee name or icon, so a paid
build has to be its own thing rather than "PwEevee". See [`../COMMERCIAL-USE.md`](../COMMERCIAL-USE.md), and for
contributions [`../CLA.md`](../CLA.md).

## Open it

    open simulator/PwEeveeSim.xcodeproj

Choose any iPhone simulator and press Run. From a terminal:

    xcodebuild -project simulator/PwEeveeSim.xcodeproj -scheme PwEeveeSim \
        -configuration Debug -sdk iphonesimulator \
        -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build

The app is `com.pweevee.simulator` and its list has three rows:

- **Audio effects** — the real `SGDSPSettingsPage()`: the effects, the presets and headphones rows, the curve
  editors, the file libraries and the engine's own curve maths.
- **PwEevee settings** — `SGModSettingsPage()` from `App/ModSettings.m`, the page Spotify is injected with. Not a
  copy and not a subset: the same file the tweak builds, so every section and row is the phone's list. Its Logos
  half (`App/ModSettingsHooks.x`) is not compiled here — there is no Spotify to hook — and the pages it opens that
  are not in this target say so plainly (`PwEeveeSim/SettingsStubs.m`); Audio effects is real.
- **Sources** — `SGSourcesPageMake` from `Settings/SGSourcesPage.m`, a page factory brought in whole with nothing
  stubbed, kept in `PwEeveeSim/SourcesDemo.m`. It is the pattern for bringing a page in: a page with no Spotify
  and no Logos in it needs only a file list entry and a row.

Either page can be opened straight away, which is how the screenshots below were taken and how a script drives it:

    xcrun simctl launch <udid> com.pweevee.simulator -page settings
    xcrun simctl launch <udid> com.pweevee.simulator -page audio
    xcrun simctl launch <udid> com.pweevee.simulator -page sources

## Which architecture it builds for

The iOS Simulator is a macOS process, so it runs in the Mac's own architecture: **arm64 on Apple Silicon, x86_64 on
an Intel Mac**. An Intel Mac has no arm64 Simulator to choose — nothing in it can execute arm64 — and Rosetta only
ever translates one way, x86_64 code running on Apple Silicon. The two are not interchangeable, and picking the
wrong one is what most "wrong architecture" build failures come down to.

This harness needs no special handling either way: it is Objective-C compiled from the tweak's sources against
Apple's frameworks, with no prebuilt binary, no CocoaPods and no `EXCLUDED_ARCHS`. The project sets
`SDKROOT = iphoneos` with `ONLY_ACTIVE_ARCH = YES`, so a Debug build simply takes the architecture of the Simulator
you picked.

| Mac | Simulator you choose | What is built | When to choose it |
|---|---|---|---|
| Apple Silicon | any iPhone, no label | arm64, native | the normal case: fastest launch, lowest power |
| Apple Silicon | one labelled **(Rosetta)** | x86_64, translated | only for a dependency that ships an x86_64-only Simulator slice |
| Intel | any iPhone | x86_64, native to that Mac | the only option there; there is no arm64 Simulator |

The screenshots above were taken on an Intel Mac, so they show the x86_64 build; the pages are identical either way.

If a build on Apple Silicon insists on x86_64, something told it to — an `EXCLUDED_ARCHS[sdk=iphonesimulator*] =
arm64` (a Podfile `post_install` is the usual culprit), a pinned `ARCHS`, or a dependency whose Simulator slice is
x86_64 only. This harness has none of those, so the fix is to look at the settings rather than reach for Rosetta.
To be explicit either way:

    # the native slice, on Apple Silicon
    xcodebuild -project simulator/PwEeveeSim.xcodeproj -scheme PwEeveeSim -configuration Debug \
        -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
        ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build

    # an Intel Mac, or the (Rosetta) simulator on Apple Silicon
    xcodebuild -project simulator/PwEeveeSim.xcodeproj -scheme PwEeveeSim -configuration Debug \
        -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
        ARCHS=x86_64 ONLY_ACTIVE_ARCH=NO build

A link error that names the other slice — "building for iOS Simulator, but linking in object file built for
iOS Simulator-x86_64", or the arm64 mirror of it — is that mismatch and nothing more: the object being linked was
built for a different architecture than the one selected.

## Could the real Spotify run in the Simulator?

People do get App Store apps into the Simulator, by rewriting the Mach-O so it stops claiming to be a device build.
dyld refuses an unpatched one with "Binary with wrong platform"; [the original
write-up](https://jhftss.github.io/Run-any-iOS-Apps-in-the-Xcode-Simulator) names the three load commands that say
so — `LC_BUILD_VERSION`'s platform becomes 7 (`PLATFORM_IOSSIMULATOR`), and `LC_ENCRYPTION_INFO` and
`LC_VERSION_MIN_*` are dropped — after which the bundle is ad-hoc signed and installed with `xcrun simctl install`.
[simforge](https://github.com/EthanArbuckle/simforge) packages that as a command and adds `simforge launch --dylib`,
which converts a tweak and injects it in one step;
[simforger](https://github.com/matteozappia/simforger) and
[arm64_to_iossimulator](https://github.com/pawlaszczyk/arm64_to_iossimulator) are the same idea in a wrapper, and
[ipakeep](https://deepwiki.com/seifreed/ipakeep/4-ios-simulator-integration) carries the pipeline inside a larger
IPA tool.

Two conditions come with it: a **decrypted** bundle, because the patch removes the encryption marker without
decrypting anything, and an **Apple Silicon** Mac, because the patched binary is still arm64 and the Simulator on an
Intel Mac is x86_64 — there the check is not dyld's to pass but the CPU's, and it cannot be passed.

Published results, from those tools' own tables: YouTube (19.34.2), Discord (247.0), TikTok, X (9.2), WeChat,
Tinder (15.17.0) and SQLiteFlow launch. Instagram, Facebook and WhatsApp crash at once with `Symbol not found:
__MXSignpostMetricsSnapshot` — MetricKit exports that for iOS but not for the Simulator's runtime.

Spotify has no published result either way, and the binaries here are only promising rather than proof. What
`ipa/9.1.90-base.ipa` shows: `Spotify` declares `LC_BUILD_VERSION platform 2` (device, minos 16.1, SDK 27.0), so it
is the patchable kind; it imports no `MXSignpost` symbol, so it is clear of that crash; and every binary in the
bundle — the app, `SpotifyShared`, `MetaSmartGlassesKit`, `CydiaSubstrate` and the three dylibs — is arm64 with
`cryptid 0`, so nothing is left encrypted to trip over. Playback, not the interface, is what would probably fail:
the audio keys come from a DRM path a Simulator does not provide. That last part is a guess, since the attempt has
not been reported on 9.1.90 or anywhere else.

If the goal is to see stock Spotify on a Mac, the shorter road is sideloading the iPadOS app on an Apple Silicon Mac,
which is what EeveeSpotify's FAQ suggests, rather than a Simulator. Getting the app running in a Simulator is only
half of what this project would need of it, though: PwEevee hooks through Orion's substrate backend, and the next
section is about why that does not carry over. The harness stays the way to see the pages.

## Getting the real app in, on an Apple Silicon Mac

`run-in-sim.sh` and `patch-for-sim.py` go that other way, ready for the day an arm64 Mac is in reach. Neither
modifies the IPA or the dylib: the bundle is extracted to a temporary copy and everything happens there.

    simulator/run-in-sim.sh -c -i PwEevee-3.5.7-alpha.ipa   # convert only; works on any Mac
    simulator/run-in-sim.sh -i PwEevee-3.5.7-alpha.ipa      # convert, install, launch
    simulator/run-in-sim.sh -i ipa/9.1.90-base.ipa          # the stock app, no tweak in it

`patch-for-sim.py` walks the bundle and, for every Mach-O, thins a fat binary to its arm64 slice with `lipo -thin`
and then runs `vtool -set-build-version iossim <minos> <sdk> -replace`; marks each `Info.plist` as a Simulator build
(`CFBundleSupportedPlatforms`, `DTPlatformName`, `DTSDKName`), because InstallCoordination otherwise refuses the
bundle with "Needs to Be Updated"; and ad-hoc signs the binaries and bundles, deepest first.

On the released `PwEevee-3.5.7-alpha.ipa`: **16 binaries converted** (one of them a fat framework thinned to arm64
first), **1 skipped, 0 failed**, and the app's signature verifies. The skip is `CydiaSubstrate`, which carries only
the legacy `LC_VERSION_MIN_IPHONEOS` — vtool cannot re-mark that ("version min unsupported for platform: iossim"), so
it stays a device binary. On the stock `9.1.90-base.ipa` it is 12 converted and the same one skipped.

### The tweak still will not hook in there

`EeveeSpotify.dylib` converts cleanly — 1 converted, 0 failed, `platform IOSSIMULATOR`, signature valid — but
converting it is not the same as it working. Its hooks are set up through `Orion.Backends.Substrate`, and
`Orion.framework` links `CydiaSubstrate.framework/CydiaSubstrate` (weakly). That is the one binary in the bundle that
cannot be converted, so in a Simulator the dylib would load and find no hooking backend behind it: no Spotify method
would be patched. Injection buys a loaded dylib there, not a working mod.

That is also why `-d` refuses a loose dylib against the stock IPA, which carries neither `Orion.framework` nor
`EeveeSwiftProtobuf.framework`: it names the missing `@rpath` dependencies and points at a built IPA, whose
`Frameworks/` already has them.

Checked here, on the Intel Mac — because it is the part that can be: conversion, thinning, plists and the ad-hoc
signature all verify, and `simctl install` stops at `Failed to find matching arch for input file: … /Spotify`
(IXUserPresentableErrorDomain, code 4), which is the architecture check and not the conversion. What happens on an
Apple Silicon Mac once that check passes is untested.

## What it looks like

Both pages, from an iPhone 17 Pro on iOS 26.3:

![PwEevee settings](screenshots/settings.png)
![Audio effects](screenshots/audio-effects.png)
![Sources](screenshots/sources.png)

## What is in it

| In the harness | From the tweak |
|---|---|
| `PwEeveeSim/main.m`, `AppDelegate.m` | the app shell, the list of pages, and `-page` |
| `PwEeveeSim/SourcesDemo.m` | the Sources page, built from the tweak's own page factory |
| `PwEeveeSim/SettingsStubs.m` | the pages the settings page opens that this target does not compile, and the values its rows read |
| `PwEeveeSim/SGVersion.h` | `SG_VERSION`, written by the generator: Xcode strips the quotes out of a preprocessor definition |
| `PwEeveeSim/stubs.m` | stand-ins for the engine and the presets pages the target does not compile |
| `Core/SGLog.m`, `SGPrefs.m`, `SGViewTree.m`, `SGFlagForce.m`, `SGUIMode.m` | preferences, logging, view trees |
| `Settings/SGPage.m`, `SGPageStyle.m`, `SGModPage.m`, `SGMarquee.m`, `SGOrderPage.m`, `SGSourcesPage.m` | the page framework every settings page draws with, and the Sources page factory |
| `App/ModSettings.m` | the settings page Spotify is injected with: every section, every row |
| `Shared/AudioEffects/AudioEffectsSettings.m`, `AudioEffectsPage.m`, `SGDSPCurveView.m`, `AudioEffectsLibraryPage.m`, `SGDSPFilters.m` | the Audio effects page, its curves and its library pages |

`make-xcodeproj.py` writes the project: the file lists at its top are the truth, so adding a source is a one-line
edit and a re-run rather than a hand-edited `project.pbxproj`.

`patch-for-sim.py` and `run-in-sim.sh` are the reverse: they put the real Spotify app in a Simulator, on an Apple
Silicon Mac — see [Getting the real app in](#getting-the-real-app-in-on-an-apple-silicon-mac).

    cd simulator && python3 make-xcodeproj.py

## Adding a page

1. Put the page's plain `.m` files in `TWEAK_SOURCES` in `make-xcodeproj.py` — pages written as Logos (`.x`) cannot
   be compiled by Xcode, so a harness for one of those needs its hooks stubbed, the way `stubs.m` does for the
   engine.
2. Re-run the generator and add a row to `_rows` in `PwEeveeSim/AppDelegate.m`, with the index it lands on returning
   the page from `didSelectRowAtIndexPath:` and the same name under `-page`.
3. Build. A page that reaches for a Spotify class still compiles — the call is a message to a class looked up at
   runtime — and draws with the defaults its code was written for.

## What it is not

- Not Spotify: nothing hooks anything here, so no Spotify screen is restyled and no audio effect runs.
- Not a substitute for a device test: what it checks is layout, wording and the pages' own logic. The audio
  engine, Spotify's fonts and every hook are only real on the phone.
