# Player harness

Spotify's full screen player mocked under its own class names and accessibility identifiers
(from `trees/clean/player/01.txt`), so the redesign's player can be laid out, animated and
looked at on the Mac without the phone.

    THEOS=$HOME/theos ./build.sh
    xcrun simctl install <udid> build/PlayerHarness.app
    SIMCTL_CHILD_HARNESS_SCENARIO=artwork xcrun simctl launch --console-pty <udid> com.vojta.playerharness
    xcrun simctl io <udid> screenshot shot.png

Launch it on an iOS 26 simulator by UDID. The iOS 27 runtime kills an app that has a scene manifest but
no scene delegate. `SRC=<another checkout>/tweak/Sources OUT=<dir> ./build.sh` builds it against other
sources, for example an older commit, to see a bug before its fix.

`build.sh` runs `logos.pl -c generator=internal` over `PlayerLyrics.x`, `PlayerArtwork.x`,
`PlayerFooter.x`, `PlayerScroll.x`, `PlayerField.x` and the Kit's `SGRBridges.x`, and links them with
the real `Core/`, `Redesigned/Kit/` and `SGRKaraokeView`. `stubs.m` stands in for the hooks the harness
does not compile (the Kit's accent and repaint, the rest of the player, the lyrics store, the haptics)
and plays a mock player: `SGRHarnessSetTrack` reports a track, with the image ids Spotify's metadata
carries, to every state observer. A song of ten timed lines plays on from launch. `main.m` also answers
for i.scdn.co through an `NSURLProtocol` handed to every session, so each picture the Kit fetches can
come late, out of order, or not at all.

`HARNESS_SCENARIO` picks what the harness does:

- `lyrics` (default) opens the lyrics at 2 s, closes them at 6 and opens them again at 10.
- `look` plays one track, then a track from another album at 8 s, whose picture reaches the screens
  0.4 s later. It shows the field, the moving background and its crossfade, and the footer row. At 3 s
  it logs whether touches on the lowered footer row (issue #54) still reach it. It also checks that
  Connect's device name is hidden and the control is clipped to its glyph (issue #15), that a real
  window hit in the glyph's slot reaches Connect and its sibling action, and that a label added after
  layout is hidden on the next pass.
- `dj` checks the Spotify DJ units (issue #14): the head's unlabelled PlayButtonView and the older
  SPTNowPlayingHeadUnitView buttons get the redesigned glyphs, and the footer keeps its DJ button while
  Share and Connect's name go and the lyrics glyph arrives.
- `djduplicate` is issue #14's duplicate shape: stock skip views drawing the bar-and-triangle plus real
  styled buttons for previous and next, including a stock parent containing the styled button, a hidden
  stock control beside a visible wrapper, an unlabelled button under a labelled wrapper with drawn
  art and a layer, and a head laid out before it is attached to the window. Both roles are found and
  styled, duplicates are put away without taking the usable button with them, and the labelled
  wrapper's art and layer go. It logs `DJ duplicate checks: ... PASS` or `FAIL`.
- `artwork` is issue #58. Tracks change while the covers on screen lag behind (3.5 s late, past the
  Kit's last look), two skips come in a row with the older picture answering last, and one track plays
  offline. Each step checks by colour that the Kit and the field show that track's picture, and the log
  ends with `artwork checks: n of 4 right -- PASS` or `FAIL`. Before the fix it read 1 of 4.

`HARNESS_VOLUME=0` leaves out the volume row that the phone has and the tree does not.

A screen recording is the way to see a move:

    xcrun simctl io <udid> recordVideo -f run.mp4      # ^C to stop
    ffmpeg -ss 7.4 -t 2.2 -i run.mp4 -vf "fps=5,scale=180:-1,tile=11x1" -frames:v 1 strip.png

It also lays every unit out once a second, which is what the transforms on Spotify's title row and the
narrowed marquee labels have to survive.

What it does not cover: the real element framework's autolayout, Spotify's own scrolled layout, the
player's open and close transition, and Spotify's real image loading.
