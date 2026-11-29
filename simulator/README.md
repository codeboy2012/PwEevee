# PwEevee simulator harness

The tweak's own pages, built as a plain UIKit app you can run in the iOS Simulator. It exists so anyone can open
the project, read and change the settings interface, and see the result without Spotify, a jailbreak, a signing
certificate or a phone. Spotify itself cannot go in the Simulator, and no amount of setup changes that: the
app PwEevee patches is the arm64 **device** build — `Payload/Spotify.app/Spotify` is a Mach-O arm64 executable
whose `DTPlatformName` is `iphoneos` — so there is no Simulator slice to run on any Mac, Apple Silicon
included. The copy the pipeline starts from is decrypted, which is what makes injecting a dylib possible at
all; an App Store copy is not, and that is a separate problem from the missing Simulator slice. Decrypted is
not the same as Simulator-buildable, which is exactly why this harness is made of the tweak's sources rather
than of Spotify.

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
