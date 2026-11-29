<p align="center">
  <img src="landing/icon.png" width="88" height="88" alt="PwEevee app icon">
</p>

<h1 align="center">PwEevee</h1>

<p align="center">
  <strong>One Spotify build. EeveeSpotify inside. A lot of PwEevee on top.</strong><br>
  PwEevee's own settings, icons and packaging around EeveeSpotify, in one sideloadable IPA.
</p>

PwEevee is an open-source Spotify customization project. It ships EeveeSpotify inside one
IPA, takes the settings both mods share into a single surface, and adds its own app icon
picker, maintenance, diagnostics and packaging work. Chroma was part of earlier builds and
is no longer bundled; its icons are kept as a group in the picker.

> ## This is an alpha
>
> **PwEevee 3.5 is an early, unfinished build.** Features can be missing, incomplete, or
> change without notice, and bugs are expected. It is shared so the work can be tried and
> reported on before 3.5 is finished — it is not a production-ready release.
>
> - **Bugs and requests:** [GitHub Issues](https://github.com/codeboy2012/PwEevee/issues/new/choose).
>   Standard GitHub Issues need a GitHub account.
> - **Private feedback, questions and reports:** [pweevee.feedback@gmail.com](mailto:pweevee.feedback@gmail.com).
>   No account needed.
> - **Known issues:** each alpha's release notes on [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases)
>   list what was verified in that build and what was not.
>
> Never send a password, a token, a certificate or a signing file in a report.

> ## Download troubleshooting
>
> **If you experience problems with downloading, try performing a clean installation of PwEevee and
> Spotify.** Export PwEevee's settings first (**Mod Settings → Mod → Export settings**): a clean
> installation removes the app's data, including PwEevee settings, downloaded music, saved sessions and
> local files kept in the app container.
>
> **Important:** Download functionality is not supported when using the jailbroken/deb installation.
> Use a supported non-jailbroken installation for downloads. Reinstalling does not make downloads work
> on a jailbroken/DEB install — the engine is not part of that package.
>
> What a build verifies, and what it does not, is in that release's notes.

**v3.1.6.1 is the current stable release.** The 3.5 line is in alpha — **3.5.7-alpha** is the build the
repository makes today, on Spotify 9.1.90 — and v4 is being rebuilt from the ground up.

## What the 3.5.7 alpha build has

- **App icons.** 79 icons in six groups — Official, PwEevee, Chroma, Eevee, Community and Seasonal — with a
  search field, a live preview of the icon in use, and a dark picture wherever an icon has a light panel, so
  the list follows light and dark. Community is where icons people publish land: one folder per icon, added
  by pull request.
- **Maintenance**, under Mod. Regular Spotify Mode stops the mod applying anything while keeping every
  setting, and the resets are split by scope: preferences only, cached files, or everything PwEevee wrote.
  Every settings page says so at the top while that mode is on.
- **Other mods.** EeveeSpotify's own switches, read and written where it keeps them, with the ones PwEevee
  owns greyed out; duplicates stay off unless allowed, after a warning, and reports filed with them on are
  closed as invalid.
- **Diagnostics.** Device logs under Mod, settings export and import, and the signing expiry this copy was
  installed with.

## Project Statistics

<div align="center">

<a href="https://github.com/codeboy2012/PwEevee/releases"><img src="https://img.shields.io/github/downloads/codeboy2012/PwEevee/total?style=for-the-badge&amp;label=Downloads" alt="Total GitHub release downloads for PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/forks"><img src="https://img.shields.io/github/forks/codeboy2012/PwEevee?style=for-the-badge&amp;label=Forks" alt="GitHub forks of PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/watchers"><img src="https://img.shields.io/github/watchers/codeboy2012/PwEevee?style=for-the-badge&amp;label=Watchers" alt="GitHub watchers of PwEevee"></a>
<a href="https://github.com/codeboy2012/PwEevee/stargazers"><img src="https://img.shields.io/github/stars/codeboy2012/PwEevee?style=for-the-badge&amp;label=Stars" alt="GitHub stars for PwEevee"></a>

</div>

## Freebuff

Want to build with AI? [Freebuff](https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=rewards_link) lets you join for free and start building with high-end AI models at no cost.

Run your coding workflow locally while AI does the heavy lifting remotely — **AI remote, work local.**

Join for free: https://freebuff.com/?ref=ref-4a833bdc-4d33-4512-b5a6-cdb94b9800a6&via=rewards_link

## Current release — v3.1.6.1

v3.1.6.1 is built on Spotify **9.1.90** and is available now from GitHub Releases.

| | |
|---|---|
| Release | **v3.1.6.1** |
| Spotify base | 9.1.90 |
| iOS | 16.1+ with the legacy UI · iOS 26+ for the Liquid Glass UI |
| Artifact | Unsigned IPA — re-sign it with your sideloader |
| Size | 137.4 MiB (144,105,749 bytes) |
| SHA-256 | `05717c518848bde9b9a2be9a9a85722d3c8d4b6fc9ce010c4e68294728861c56` |

**[Download PwEevee-3.1.6.1.ipa](https://github.com/codeboy2012/PwEevee/releases/download/v3.1.6.1/PwEevee-3.1.6.1.ipa)** ·
[Release notes](https://github.com/codeboy2012/PwEevee/releases/tag/v3.1.6.1) ·
[All releases](https://github.com/codeboy2012/PwEevee/releases)

The release also carries the matching
`com.spotify.client_9.1.90_und3fined.ipa` base for anyone who needs it. For downloads
and release information, GitHub Releases is the source of truth while the website is
being rebuilt.

## v4 is the biggest change yet

v4 is not a reskin or a bundle update. It is a ground-up rebuild of PwEevee's
foundation, experience and website.

The goal stays the same: one Spotify build that brings the best of Chroma and
EeveeSpotify together, with PwEevee's own ideas layered on top. How that feels, how it
is put together, and how much of it is genuinely PwEevee is what changes.

### What's coming

- **Original PwEevee features.** v4 moves beyond integration work and adds ideas that
  do not exist in either upstream project.
- **More customization.** A deeper icon and appearance system, with more ways to make
  Spotify feel like yours.
- **A clearer experience.** Settings, onboarding and diagnostics rebuilt around fewer
  dead ends and plainer language.
- **Integrations that keep up.** Chroma and EeveeSpotify stay distinct projects;
  PwEevee keeps them working together as they evolve.
- **A new website and documentation.** Both are being rebuilt from scratch for v4. The
  old v3 site and its automation will not be restored.

### Sneak peeks

These are directions, not shipped features. Nothing below is in v3.1.6.1, and the
details will change.

| Direction | What we're aiming for |
|---|---|
| One settings surface | Less hunting through separate mod panels. Clearer grouping, clearer words, fewer surprises. |
| A bigger icon system | More ways to match your home screen, with the picker doing more of the work. |
| Upstream, without the guesswork | Clearer compatibility information for Chroma and EeveeSpotify, so you know what works before you install. |
| PwEevee-original ideas | Features that belong to neither upstream. Some are still on the whiteboard. |

### Where this is going

The long-term direction is a PwEevee that is more than a package of upstream tweaks: a
coherent Spotify customization layer with its own identity, its own features and a much
better first-run experience.

The work is organized in phases, not dates. See [ROADMAP.md](ROADMAP.md) for the plan.

## The website is being rebuilt

> **Oh man... You're a little early!**
>
> The PwEevee website is being completely redone right now, and it won't be back for a couple months.
>
> We're preparing for v4, which is going to be our biggest change yet, with tons of new features, improvements, and original additions.
>
> In the meantime, check out our [GitHub Releases](https://github.com/codeboy2012/PwEevee/releases) for the latest downloads and release information.
>
> Thanks for being patient. We have a lot planned for v4!

The temporary landing page lives in [landing/](landing/). It is intentionally separate
from the v4 website, which has not been built yet.

## Development status

v4 is in early development. There is no release date, no public beta and no
feature-complete build. The roadmap describes phases, not a schedule. When there is
something to test, it will be announced on GitHub Releases.

## Star History

<a href="https://www.star-history.com/?repos=codeboy2012%2FPwEevee&type=timeline&releases=&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=codeboy2012/PwEevee&type=timeline&theme=dark&legend=bottom-right" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=codeboy2012/PwEevee&type=timeline&legend=bottom-right" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=codeboy2012/PwEevee&type=timeline&legend=bottom-right" />
 </picture>
</a>

## Licensing

PwEevee is free software under the [GNU General Public License, version 3.0](LICENSE): you can
use it, study it, change it, share it, and sell what you build from it. Selling needs no
permission from PwEevee — the licence is not a non-commercial one — but its conditions travel
with every copy: the complete corresponding source, the notices, and GPL-3.0 for whatever you
distribute. What the licence does not grant is the PwEevee name or its icon, so a paid build has
to stand as its own product rather than as PwEevee.

[Commercial use, attribution and the licence](COMMERCIAL-USE.md) says what that means in
practice and lists the material here that belongs to others: Chroma's icons, which came from
chroma.pw / spoti.pw and stay under PolyForm Strict 1.0.0 — a commercial build has to leave
those out — and EeveeSpotify together with Vitrine-Pixie's Pixie Download Manager (the Downloads
engine), which are GPL-3.0. Revisions and imported files are recorded in the release notes of
the build that carries them.

## Reporting and requests

Use the [issue chooser](https://github.com/codeboy2012/PwEevee/issues/new/choose) for
bugs, crashes, compatibility reports and feature requests. For v3.1.6.1 reports, include
the exact PwEevee, Spotify, iOS and device versions.

## Credits

PwEevee builds on **EeveeSpotify**, and keeps **Chroma**'s (formerly Spoti.pw) icons in its
picker. Chroma's public version information comes from [chroma.pw](https://chroma.pw/). Each
upstream keeps its own identity and licensing; PwEevee does not claim their work as its own.

---

PwEevee is not affiliated with Spotify. Spotify is a trademark of Spotify AB.
