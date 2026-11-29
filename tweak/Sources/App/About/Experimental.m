// The experimental page: Chroma 1.2.0-beta.3's free features, brought over one at a time, and an honest list of
// what is still missing. Nothing here pretends to work: a row that opens a ported feature opens it, and a row for
// something not ported says "Not yet" and what it would need.
//
// The rule this page follows, from Chroma's own release notes: its Plus-only parts are skipped, and anything this
// build already had — line meanings, vibrations, animated artwork on the player and lock screen, artist logos,
// the lyrics pages — is left exactly as it is, never replaced by a port of Chroma's version.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "About.h"

static SGModRow *ported(NSString *title, NSString *subtitle, NSString *(^value)(void), UIViewController *(^page)(void)) {
    SGModRow *row = SGPageRow(title, page);
    row.subtitle = subtitle;
    row.value = value;
    row.symbol = @"checkmark.circle";
    return row;
}

static SGModRow *waiting(NSString *title, NSString *needs) {
    SGModRow *row = SGStatRow(title, ^NSString *{ return @"Not yet"; });
    row.subtitle = needs;
    row.symbol = @"hourglass";
    return row;
}

UIViewController *SGExperimentalPage(void) {
    SGModRow *balance = ported(@"Balance",
        @"A switch and a Left / right slider in Audio effects, so uneven headphones or ears can be evened out",
        ^NSString *{ return SGDSPSwitch(SGKeyDSPBalance) ? @"On" : @"Off"; },
        ^UIViewController *{ return SGDSPSettingsPage(); });
    SGModRow *backup = ported(@"Settings backup",
        @"Export every preference — your audio presets included — to one JSON file, and read it back",
        ^NSString *{ return @"Maintenance"; },
        ^UIViewController *{ return SGSettingsBackupPage(); });

    // Experimental: it hooks every image view's image, and reaches a cover only when the image is the playing
    // track's own artwork, so it can miss a cover and never shows another track's.
    SGModRow *covers = SGOptionRow(@"Animated covers everywhere",
        @"Draws the playing track's moving artwork over its cover in the now playing bar, the queue, artist "
        @"pages, Home, Your Library and Search · experimental, may miss or stutter", SGKeyMotionEverywhere);
    covers.symbol = @"play.rectangle";
    covers.changed = ^(BOOL on) { SGMotionEverywhereApply(); };
    SGModRow *pick = waiting(@"Pick your covers",
        @"Needs a stored picture or clip per album, and the list covers to read it");
    SGModRow *editor = waiting(@"Logo editor",
        @"The build draws artist logos already; trimming, one colour and background removal need the editor");
    SGModRow *bars = waiting(@"Bars on the playing row",
        @"Needs the spectrum the Visualizer reads, drawn inside a single library row");
    SGModRow *countdown = waiting(@"Upcoming album countdown",
        @"Needs the album page to take a release date it has not been given yet");
    SGModRow *headers = waiting(@"Page header layouts",
        @"Album, playlist and artist pages pick a header; needs those pages' own headers rebuilt");
    SGModRow *tabs = waiting(@"Tab bar arrangement",
        @"Needs Spotify's tab bar items to be reorderable from settings");
    SGModRow *source = waiting(@"Lyrics source on a long press",
        @"The lyrics button is not ours to attach to yet; the source is on the Player page meanwhile");
    SGModRow *wav = waiting(@"WAV in Your files",
        @"Spotify's own importer decides the file types; the mod does not own that picker");

    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Experimental"
        intro:@"Everything here comes from Chroma 1.2.0-beta.3's free features and is still being brought over. "
              @"These are experiments: they may not work, may look wrong, or may be unstable, and a row marked "
              @"\"Not yet\" does nothing at all. Nothing here is on until you turn it on, and nothing here replaces "
              @"a setting this build already had."
        sections:@[
            SGNotedSection(@"Read first", @[],
                @"Chroma keeps part of its feature set behind its Plus pass: shared logos, covers and Community "
                @"sources, and the square cover in the Music-style mini player. Those are not ported and are not "
                @"here to be unlocked — they are for v4 to re-create as PwEevee's own. If a port looks broken, turn "
                @"it off and send the diagnostics log from Maintenance; a crash report helps more than the log."),
            SGNotedSection(@"Ported so far", @[balance, backup],
                @"These two work as the pages say; they are the first of the set."),
            SGNotedSection(@"Covers", @[covers],
                @"A cover is animated only when the picture in it is the playing track's own artwork, so a list "
                @"sometimes keeps the still one. Turn this off if a list cell stutters: a video plays per cover."),
            SGNotedSection(@"Still to port", @[pick, editor, bars, countdown, headers, tabs, source, wav],
                @"Each one is a part of the app of its own, so they arrive one at a time rather than as switches "
                @"that do nothing. The order is mine to suggest and yours to set."),
        ]
        footer:nil];
    page.hidesModeNote = YES;
    return page;
}
