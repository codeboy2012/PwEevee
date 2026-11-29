# PwEevee simulator harness

The tweak's own pages, built as a plain UIKit app you can run in the iOS Simulator. It exists so anyone can open
the project, read and change the settings interface, and see the result without Spotify, a jailbreak, a signing
certificate or a phone. Spotify itself cannot go in the Simulator (its app is an arm64 device binary, and the
Simulator on an Intel Mac is x86_64), which is exactly why this harness is made of the tweak's sources rather than
of Spotify.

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
