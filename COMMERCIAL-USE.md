# PwEevee: commercial use, attribution, and what the licence allows

Effective 28 November 2026. This replaces the policy of 27 November 2026, which required written
authorization for commercial use; that requirement has been withdrawn (see the last section).

PwEevee is free software under the **GNU General Public License, version 3.0**. The full text is
in [LICENSE](LICENSE), and that licence is what governs what you may do with this repository.
This document explains what it means in practice, records the attribution PwEevee asks for, and
says which parts of the repository are not PwEevee's to license. It adds no condition to the
licence and takes none away; where it and `LICENSE` ever disagree, `LICENSE` governs.

## You may sell PwEevee

GPL-3.0 is a free-software licence, not a non-commercial one. Nothing in it forbids selling a
copy, or a build made from it, and a licence that added "no commercial use" would no longer be
GPL-3.0. Paid IPAs, paid signing services, paid support and paid forks are all permitted, and
none of them needs PwEevee's permission — there is no authorization to request.

Selling it does carry the licence's conditions:

1. **Ship the source.** Everyone you hand a build to gets the complete corresponding source of
   the version you built, plus what is needed to build it. This repository at the commit you
   built is enough.
2. **Keep the licence and the notices.** `LICENSE` travels with what you distribute, the
   copyright notices stay, and your own changes are marked as yours.
3. **Stay under GPL-3.0.** Derivative works you distribute are licensed under GPL-3.0 too, with
   no extra terms on top — no field-of-use limit, no requirement to pay you before getting the
   source, no added restriction on the people you pass it to.
4. **Do not present it as PwEevee.** The licence grants no rights in the PwEevee name or its app
   icon, so a paid build must not be sold *as* PwEevee or as approved by it; give it its own name
   and keep the attribution factual. GPL-3.0 §7(e) is the clause that leaves trademark rights
   out of the grant.
5. **Mind the third parties.** Some material here is not PwEevee's, and its terms can be stricter
   than GPL-3.0 — Chroma's icons, in particular, may not be used commercially at all. See the
   table below.

## The attribution PwEevee asks for

This is what the project would like, not a condition of the licence and not something anyone has
to ask about: if you publish a build or a fork, say where it came from — a link to
<https://github.com/codeboy2012/PwEevee> and a line that it is GPL-3.0 and free software. It
costs a sentence, and it keeps the project findable.

## What is not PwEevee's to license

| Material | Licence | Where |
|---|---|---|
| Chroma's icons, from chroma.pw / spoti.pw | PolyForm Strict License 1.0.0 — **no commercial use** | `icons/Chroma/` |
| EeveeSpotify | GPL-3.0 | `vendor/eevee/com.eevee.spotify_*.deb` |
| Downloads engine (Pixie, from Vitrine-Pixie) | GPL-3.0 | `extension/Downloads/` |
| WDL audio library (EEL2) | Cockos licence (zlib-style) | `vendor/audio/wdl/` |
| autoflex | as its author publishes it — the package ships no licence file | `vendor/com.hopeless.autoflex_*.deb` |
| Spotify itself: its app, marks and artwork | Spotify AB — not licensed here, not distributed here | built against an IPA you supply |

Each upstream's own licence file travels with the copy vendored in `vendor/`, or is fetched by
the build, rather than being duplicated into this repository. If a file states its own licence,
that file's licence governs it.

Because Chroma's icons are under PolyForm Strict 1.0.0, a commercial build has to leave them
out: `icons/Chroma/` is not covered by PwEevee's GPL-3.0 and cannot be sold.

PwEevee does not distribute Spotify's app. Everything here is a tweak and packaging that is
built against a Spotify IPA the builder supplies; what that means for you is between you and
Spotify.

## Why the earlier policy is gone

Until 28 November 2026 this file required explicit written authorization for any commercial use
and threatened enforcement without it. PwEevee's own code is now published under GPL-3.0, and
that licence does not permit an extra "commercial use needs permission" term on top of it — the
old policy was, for the code it claimed to cover, unenforceable and contradicted the licence the
repository ships. It is withdrawn here in full. If you were waiting on an authorization, you do
not need one: follow `LICENSE` and you are done.

Questions about any of this, or a commercial build you want listed as an official one, are
welcome at <https://github.com/codeboy2012/PwEevee/issues>.
