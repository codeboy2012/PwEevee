#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Mods.h"
#import "Shared/AdBlock/AdBlock.h"

NSNotificationName const SGOtherModsChangedNotification = @"SGOtherModsChangedNotification";

#pragma mark - what is in the app

// Only loaded code counts, never a resource file's name: an IPA can keep EeveeSpotify's icons after its
// dylib is gone. EeveeSpotify ships as EeveeSpotify.dylib, but an IPA builder can rename it or wrap it as
// EeveeSpotify.framework, so its Swift settings page, which every fork keeps under the module
// EeveeSpotify, counts as well. It may load after the mod, so a NO is asked again once more images load.
BOOL SGEeveeSpotifyInjected(void) {
    static BOOL found;
    static uint32_t looked;
    uint32_t images = _dyld_image_count();
    if (found) return YES;
    // A NO is only good until another image loads: EeveeSpotify can register after our first request.
    if (images == looked) return NO;
    looked = images;
    if (objc_getClass("_TtC12EeveeSpotify27EeveeSettingsViewController") != Nil) found = YES;
    for (uint32_t i = 0; i < images && !found; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        NSString *path = @(name);
        NSString *file = path.lastPathComponent;
        if ([file hasPrefix:@"EeveeSpotify"]
            && ([file.pathExtension isEqualToString:@"dylib"] || [path containsString:@".framework/"])) found = YES;
    }
    if (found) SGLog(@"other mods: EeveeSpotify is injected");
    return found;
}

BOOL SGEeveeEnvFlag(NSString *name) {
    const char *value = getenv(name.UTF8String);
    if (!value) return NO;
    NSString *flag = [@(value) lowercaseString];
    return [flag isEqualToString:@"1"] || [flag isEqualToString:@"true"]
        || [flag isEqualToString:@"yes"] || [flag isEqualToString:@"y"];
}

BOOL SGEeveeSpotifyPresent(void) {
    // A NO from the first request is not final: EeveeSpotify can load after it, and deciding too
    // early used to leave PwEevee buffering a bootstrap Eevee also buffered. Loaded code is asked
    // again each time; the disk/defaults checks are done once, since an external copy's bundle is
    // already on disk when its dylib is still waiting to register.
    static BOOL present, checkedFiles;
    if (present) return YES;
    if (SGEeveeSpotifyInjected()) {
        present = YES;
    } else {
        NSArray *bundled = NSBundle.mainBundle.infoDictionary[@"PwEeveeBundledMods"];
        if ([bundled isKindOfClass:NSArray.class] && [bundled containsObject:@"EeveeSpotify"]) present = YES;
    }
    if (!present && !checkedFiles) {
        checkedFiles = YES;
        NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
        present = [store objectForKey:@"EeveeSpotify_LastBannerVersion"] != nil
               || [NSFileManager.defaultManager fileExistsAtPath:@"/Library/Application Support/EeveeSpotify.bundle"]
               || [NSFileManager.defaultManager fileExistsAtPath:@"/var/jb/Library/Application Support/EeveeSpotify.bundle"];
    }
    if (present) SGLog(@"other mods: EeveeSpotify is in the app");
    return present;
}

#pragma mark - EeveeSpotify

// The keys PwEevee decides, the page that decides them, and the value EeveeSpotify is left with. Taken from
// EeveeSpotify 7.5.1: UserDefaults+Extension.swift, Theme.swift, TelemetryBlock.x.swift, PatchingSettingsView.
typedef struct {
    NSString *__unsafe_unretained key, *__unsafe_unretained owner;
    NSNumber *__unsafe_unretained off;   // what its own settings page would store for off
} SGYieldedSetting;

static const SGYieldedSetting kYielded[] = {
    {@"localPlaylistDownloadEnabled", @"Downloads", @NO},
    {@"eeveeAmoled", @"Appearance", @NO},
    {@"eeveeBlockTelemetry", @"Premium, ads & privacy", @NO},
    {@"overwriteConfiguration", @"Premium, ads & privacy", @NO},
    // lyricsType holds a LyricsSource raw value: genius 0, lrclib 1, musixmatch 2, petit 3, notReplaced 4.
    // 4 is .notReplaced — Spotify's own lyrics, unreplaced — which leaves PwEevee's as the ones that draw.
    {@"lyricsType", @"Lyrics", @4},
};

// A mod that came inside this IPA rather than being installed beside PwEevee; scripts/pipeline.sh writes
// the list into Info.plist from what it injected.
static BOOL bundled(NSString *name) {
    NSArray *list = NSBundle.mainBundle.infoDictionary[@"PwEeveeBundledMods"];
    return [list isKindOfClass:NSArray.class] && [list containsObject:name];
}

// The two settings: whether duplicates may stay on, and whether the person was told what that means. Both
// must be set, so flipping one key by hand cannot skip the warning.
static NSString *const kDuplicatesAllowed = @"spotifyglass.otherMods.duplicatesAllowed";
static NSString *const kDuplicatesAccepted = @"spotifyglass.otherMods.duplicatesAccepted";

BOOL SGOtherModsDuplicatesAllowed(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    return [store boolForKey:kDuplicatesAllowed] && [store boolForKey:kDuplicatesAccepted];
}

// PwEevee's App icon page decides the icon, so EeveeSpotify's own pick is cleared rather than left set.
static NSString *const kEeveeIconKey = @"EeveeSelectedAppIconName";

// A row for one of EeveeSpotify's switches: its key, its own default, and who owns it here (nil: nobody).
// PwEevee owns a duplicate of it unless duplicate mods were allowed, and then the row is the person's.
static SGModRow *imported(NSString *key, NSString *title, NSString *detail, BOOL onUntilOff, NSString *owner) {
    BOOL allowed = SGOtherModsDuplicatesAllowed();
    NSString *subtitle = owner && !allowed ? [NSString stringWithFormat:@"%@ · set in PwEevee", detail] : detail;
    SGModRow *row = onUntilOff ? SGSwitchRow(title, subtitle, key) : SGOptionRow(title, subtitle, key);
    if (!owner || allowed) return row;
    row.locked = YES;
    row.info = [NSString stringWithFormat:@"PwEevee owns this: its %@ page has the switch that counts. EeveeSpotify's copy is kept off so the two cannot disagree.", owner];
    return row;
}

static NSArray<SGModSection *> *eeveeSections(void) {
    if (!SGEeveeSpotifyPresent()) {
        return @[SGNotedSection(nil, @[
            SGStatRow(@"EeveeSpotify", ^{ return @"Not installed"; }),
        ], @"Install EeveeSpotify (com.eevee.spotify) and open Spotify again: its switches then appear here, "
           "with the ones PwEevee owns greyed out and off.")];
    }
    SGModRow *icon = SGStatRow(@"App icon", ^{ return SGOtherModsDuplicatesAllowed() ? @"Allow duplicate mods" : @"PwEevee › App icon"; });
    SGModRow *lyrics = SGStatRow(@"Lyrics", ^{ return SGOtherModsDuplicatesAllowed() ? @"Left to its own page" : @"Off · PwEevee's"; });
    return @[
        SGNotedSection(@"Look", @[
            imported(@"darkPopUps", @"Dark pop-ups", @"EeveeSpotify's own alerts drawn dark", YES, nil),
            imported(@"iconNamePrettify", @"Prettify names", @"Spaces instead of underscores in titles", YES, nil),
            imported(@"eeveeAmoled", @"AMOLED black", @"Pure black behind every screen", NO, @"Appearance"),
            imported(@"eeveeRoundedArtwork", @"Rounded artwork", @"Rounded playlist and album covers", NO, nil),
            imported(@"eeveeHideJam", @"Hide Jam", @"Removes the Jam entry points", NO, nil),
        ], nil),
        SGNotedSection(@"Behaviour", @[
            imported(@"trueShuffleEnabled", @"True shuffle", @"Shuffle without repeating a track", NO, nil),
            imported(@"cleanShareLinks", @"Clean shared links", @"Strips si= from links you share", NO, nil),
            imported(@"localPlaylistDownloadEnabled", @"Download playlists locally", @"Saves playlists to Files", YES, @"Downloads"),
            imported(@"PixieOfflineLyricsEnabled", @"Offline lyrics", @"Keeps lyrics with the songs", NO, nil),
            imported(@"debugLoggingEnabled", @"Debug logging", @"Verbose log for bug reports", NO, nil),
        ], nil),
        SGNotedSection(@"Privacy and premium", @[
            imported(@"eeveeBlockTelemetry", @"Block telemetry", @"Stops Spotify's analytics", NO, @"Premium, ads & privacy"),
            imported(@"eeveeBlockRatingPrompts", @"Block rating prompts", @"No App Store review pop-ups", NO, nil),
            imported(@"overwriteConfiguration", @"Replace remote configuration", @"Uses the cached premium configuration", NO, @"Premium, ads & privacy"),
            icon,
        ], @"Its lyrics, sponsor block, patch type, accent and app icon are stored as encoded groups; those stay "
           "on EeveeSpotify's own page rather than being written in a shape PwEevee cannot check."),
        SGNotedSection(@"PwEevee takes these", @[
            lyrics,
        ], @"EeveeSpotify's lyrics are set to Spotify's own source (its lyricsType is .notReplaced, 4), the setting "
           "its own page calls Spotify, so nothing of its replaces the lyrics and PwEevee's are the ones that draw. "
           "Its sponsor block, patch type and accent stay on its own page: they are encoded groups, and writing them "
           "in a shape PwEevee cannot check could break its settings screen."),
    ];
}

// What the installed build says it is, from the bundle beside its dylib (rootless keeps it under /var/jb).
static NSString *eeveeVersion(void) {
    for (NSString *path in @[@"/Library/Application Support/EeveeSpotify.bundle",
                             @"/var/jb/Library/Application Support/EeveeSpotify.bundle"]) {
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[path stringByAppendingPathComponent:@"Info.plist"]];
        NSString *version = info[@"CFBundleShortVersionString"];
        if (version.length) return version;
    }
    return @"Installed";
}

static UIViewController *eeveePage(void) {
    SGModRow *build = SGStatRow(@"Build", ^{ return eeveeVersion(); });
    SGModRow *dylib = SGStatRow(@"Tweak", ^{ return @"EeveeSpotify · com.eevee.spotify"; });
    SGModRow *shipped = SGStatRow(@"In this build", ^{ return bundled(@"EeveeSpotify") ? @"Bundled" : @"Installed"; });
    return [[SGModPage alloc] initWithTitle:@"EeveeSpotify"
        intro:@"EeveeSpotify's settings, read and written where it keeps them."
        sections:[eeveeSections() arrayByAddingObject:SGSection(@"Tweak", @[dylib, build, shipped])]
        footer:@"Greyed switches belong to PwEevee and are turned off in EeveeSpotify while PwEevee is installed. "
               "The switches here are its own, so changing one is the same as changing it there."];
}

// Turning duplicates on is a second decision: the switch is put back and the warning asked before anything
// is stored, so a tap on its own never allows them.
static void askDuplicates(void) {
    UIViewController *top = SGTopController();
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Allow duplicate mods?"
        message:@"Both mods will keep their own copy of a setting PwEevee also has, and both will run their "
                "patches on the same Spotify screens. That can break Spotify, and a bug report filed with this on "
                "while both copies of a setting were on is closed as invalid.\n\nOnly turn it on to test something, "
                "and turn it off again after."
        preferredStyle:UIAlertControllerStyleAlert];
    // The tap on the switch already wrote the key and flipped it, so an answer of no has to write it back
    // and ask the page to draw the row again; otherwise the switch stays on with nothing allowed.
    [alert addAction:[UIAlertAction actionWithTitle:@"Keep them off" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        SGSetEnabled(kDuplicatesAllowed, NO);
        [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"I understand, allow" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGSetEnabled(kDuplicatesAccepted, YES);
        SGSetEnabled(kDuplicatesAllowed, YES);
        SGLog(@"other mods: duplicate mods allowed");
        [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    }]];
    [top presentViewController:alert animated:YES completion:nil];
}

// The spoti.pw PwEevee is forked from, kept as the package rather than as a second mod: it ships the same
// spotifyglass.dylib this build is made of, so injecting both would put two copies of the same classes in one
// app. Its settings came with it into PwEevee, and this page says where each one lives now.
static UIViewController *legacyPage(void) {
    SGModRow *version = SGStatRow(@"Version", ^{ return @"0.23.0-beta"; });
    SGModRow *package = SGStatRow(@"Package", ^{ return @"com.spotipw · spotifyglass.dylib"; });
    SGModRow *shipped = SGStatRow(@"In this build", ^{ return @"Kept, not injected"; });
    SGModRow *ads = SGPageRow(@"Hide ads & spoof premium", ^UIViewController *{ return SGAdsSettingsPage(); });
    ads.value = ^NSString *{ return @"Premium, ads & privacy"; };
    ads.symbol = @"crown";
    return [[SGModPage alloc] initWithTitle:@"Spot.ti (legacy)"
        intro:@"The spoti.pw of before the 1.0 rewrite, the build PwEevee grew out of."
        sections:@[
            SGSection(@"Package", @[version, package, shipped]),
            SGNotedSection(@"Its settings", @[ads],
                @"They are PwEevee's own settings now, so they live in the pages above rather than in a mod of "
                "their own. The package is in the repository at vendor/legacy, and 0.23.0-beta is the last "
                "build before spoti.pw put parts of itself behind Plus."),
        ]
        footer:@"The package cannot be injected beside PwEevee: it is the same spotifyglass.dylib this app "
               "already runs, and two copies of its classes in one process break Spotify."];
}

UIViewController *SGOtherModsPage(void) {
    SGModRow *eevee = SGPageRow(@"EeveeSpotify", ^UIViewController *{ return eeveePage(); });
    eevee.value = ^NSString *{ return SGEeveeSpotifyPresent() ? @"Imported" : @"Not installed"; };
    eevee.symbol = @"hare";
    SGModRow *legacy = SGPageRow(@"Spot.ti (legacy)", ^UIViewController *{ return legacyPage(); });
    legacy.value = ^NSString *{ return @"0.23.0-beta"; };
    legacy.symbol = @"clock.arrow.circlepath";
    SGModRow *allow = SGOptionRow(@"Allow duplicate mods",
        @"Lets the other mod keep settings PwEevee also has · can break Spotify", kDuplicatesAllowed);
    allow.symbol = @"exclamationmark.triangle";
    allow.changed = ^(BOOL on) {
        if (on) { askDuplicates(); return; }
        SGSetEnabled(kDuplicatesAccepted, NO);
        SGOtherModsYieldOnce();   // back to PwEevee's copies being the only ones on
    };
    return [[SGModPage alloc] initWithTitle:@"Other mods"
        intro:@"PwEevee is the mod in charge: where another mod sets the same thing, its switch is here and the "
               "other one is greyed out and off."
        sections:@[
            SGSection(nil, @[eevee, legacy]),
            SGNotedSection(@"Duplicates", @[allow],
                @"Off, the settings both mods have are kept off in the other mod, every launch, and its page "
                "cannot change them. On, both keep their own, and a bug report filed with it on while both copies "
                "of a setting were on is closed as invalid."),
        ]
        footer:nil];
}

#pragma mark - taking over

void SGOtherModsYieldOnce(void) {
    if (!SGEeveeSpotifyPresent()) return;
    // Allowed, its settings are the person's own, warnings and all.
    if (SGOtherModsDuplicatesAllowed()) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSString *done = @"spotifyglass.otherMods.eevee.yielded";
    BOOL first = ![store boolForKey:done];
    BOOL moved = NO;
    // Every launch, not once: switched on in its own page, one of these is off again on the next launch.
    for (size_t i = 0; i < sizeof kYielded / sizeof *kYielded; i++) {
        // Written even when it was never set, since the other mod's own default can be on.
        id current = [store objectForKey:kYielded[i].key];
        if (current && [current isEqual:kYielded[i].off]) continue;
        [store setObject:kYielded[i].off forKey:kYielded[i].key];
        SGLog(@"other mods: EeveeSpotify's %@ off, PwEevee's %@ decides", kYielded[i].key, kYielded[i].owner);
        moved = YES;
    }
    if ([store objectForKey:kEeveeIconKey] && first) [store removeObjectForKey:kEeveeIconKey];
    if (first) [store setBool:YES forKey:done];
    if (first || moved) [NSNotificationCenter.defaultCenter postNotificationName:SGOtherModsChangedNotification object:nil];
}
