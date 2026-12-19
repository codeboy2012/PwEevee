# PwEevee v4 Roadmap

PwEevee 4.0 is an upcoming update focused on expanding the app's interface choices, improving customization, and refining the listening experience.

**PwEevee 4.0 has not been released.** This roadmap describes planned additions and areas being explored. Features and details may change during development, and inclusion in the initial release is not guaranteed.

## Interface choices

- Add a third Apple Music-inspired interface alongside the existing Native and Redesigned interfaces.
- Keep both existing interfaces available; the new interface is an additional option, not a replacement.
- Bring the new design across Home, Library, Search, playlists, albums, artists, the mini-player, and Now Playing.
- Keep all three interfaces connected to the same Spotify account, playback, queue, liked music, and playlists.
- Make switching interface choices change the presentation without creating a separate music session or library.
- Explore additional player and presentation layouts without forcing changes to the established visual identities of Native and Redesigned.

See [V4-REDESIGN.md](V4-REDESIGN.md) for more detail about the planned third interface.

## Player and listening experience

- Explore additional player layouts and presentation options.
- Improve mini-player interactions, including smoother transitions between compact and expanded player states.
- Explore more expressive mini-player animations and touch feedback.
- Refine the mini-player's compact-to-expanded transition and interaction behavior.
- Add more choices for the playback progress indicator, including customizable indicator styles and optional symbol-based thumb designs.
- Improve progress-indicator responsiveness and live preference updates.
- Improve artwork transitions and explore dynamic artwork-based backgrounds.
- Continue refining playback controls, queue interactions, and listening-state presentation.
- Improve offline-status presentation with a clear, unobtrusive floating indicator.
- Keep the mini-player, Now Playing, and queue connected to the same active Spotify playback state.

## Lyrics

- Continue improving the full-screen lyrics experience.
- Explore per-song timing adjustments and word-synchronization customization.
- Add more lyrics color and appearance options while keeping text readable.
- Improve offline lyrics availability and handling.
- Make lyrics provider selection and fallback behavior more resilient, including better filtering of unverified or placeholder matches.
- Explore better handling of alternate lyric forms, including romanization where available.
- Continue refining lyrics background blur and related presentation options.

## Home, Library, and browsing

- Expand Home and browsing customization.
- Explore a Home shelf editor so users can hide, reorder, or arrange supported sections.
- Add more Library organization options.
- Explore additional playlist and album presentation customization.
- Continue improving the presentation of albums, playlists, artists, and music collections.
- Refine navigation, shared sheets, contextual menus, and tab presentation.
- Keep Spotify-backed playlists and collections accessible and functional.

## App icons, widgets, and appearance

- Add a separate collection of iridescent, glass-inspired app icons.
- Include light, dark, colorful, and monochrome design variations.
- Preserve the existing icon artwork without applying glass effects or replacing current designs.
- Improve icon selection behavior across light and dark appearance.
- Continue refining appearance options, including additional presets and automatic accent/foreground contrast.
- Explore per-interface appearance preferences where they make sense.
- Continue improving the app's widgets as an app-wide feature, with attention to useful states and consistency.
- Keep app icon and widget improvements independent of the choice of in-app interface.

## Local audio and storage

- Improve importing and accessing local audio.
- Continue improving local media integration with the listening experience, including a more convenient way to import audio files.
- Add controls for automatically clearing regenerable PwEevee cache data.
- Keep user content and Spotify downloads separate from cache cleanup.
- Improve cache management while limiting automatic cleanup to regenerable PwEevee cache data.
- Refine download and storage diagnostics.
- Explore clearer download and storage diagnostics.

## Apple Watch, CarPlay, and system integrations

- Continue development of Apple Watch integration and compatibility.
- Explore further improvements to the Watch listening experience and coordination with the iPhone app.
- Improve companion-state coordination and clarify Watch installation requirements.
- Continue work toward CarPlay integration, including improvements to the CarPlay Dashboard experience where supported.
- Explore improvements to Live Activities and their playback information.
- Explore Shortcuts and App Intents for supported playback and app actions.
- Continue exploring iPhone Duo support as an app-wide platform capability.

Availability may depend on device compatibility, signing, entitlements, APIs, and platform limitations.

## Languages and accessibility

- Expand localization across the app.
- Improve language handling and consistency.
- Continue refining light and dark appearance.
- Improve accessibility, readability, and consistency across all three interfaces.
- Apply platform accessibility improvements across the app while preserving the distinct visual identities of the existing interfaces.

## Reliability, diagnostics, and compatibility

- Improve Spotify version compatibility detection and communicate compatibility limitations more clearly.
- Add clearer diagnostics for feature availability and unsupported capabilities.
- Refine error handling and user-facing feedback.
- Improve settings migration and preserve user preferences across updates.
- Explore settings backup and restore.
- Continue improving performance, responsiveness, and memory use.
- Improve consistency across shared features and interface choices.
- Improve macOS installation workflows, including device discovery, signing preparation, and Watch-aware IPA handling where supported.
- Verify important workflows, packaging, and installation behavior before release.
- Document known limitations and compatibility requirements clearly.

## Release direction

The v4 release will bring together the additions that are ready and have been verified. This roadmap is a guide to development priorities, not a release schedule or a promise that every listed detail will ship in the first v4 release.

There are no release dates stated here. PwEevee 4.0 will be announced as released only when a public release is actually published.

---

For a closer look at the planned interface addition, see [V4-REDESIGN.md](V4-REDESIGN.md).
