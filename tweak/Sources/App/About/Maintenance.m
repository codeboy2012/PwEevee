#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Compatibility/EeveeSurfaces.h"
#import "About.h"

// Everything here changes PwEevee's own data: the settings it stores, the files it draws or downloads
// again, the diagnostics log it keeps for bug reports and the covers an edit of a local file added.
// Spotify's account, playlists and downloads are not the mod's to reset, imported fonts are kept, and
// none of this removes the installation.

static NSString *const kFolder = @"spoti.pw";

// What Clear Cache takes: the files the mod can draw or download again, never a setting.
static NSArray<NSString *> *regenerablePaths(void) {
    return @[@"Motion", @"Lyrics", @"LockArtwork", @"Translations", @"AutoEq/INDEX.md", @"AdBlock/live-config.txt"];
}

// What Full Data Reset adds to that: the log and the pictures local files edits wrote.
static NSArray<NSString *> *supportPaths(void) {
    return @[@"diagnostics.log", @"Local file covers", @"Track artwork"];
}

static NSURL *inFolder(NSURL *root) {
    return root ? [root URLByAppendingPathComponent:kFolder isDirectory:YES] : nil;
}

static NSURL *cacheFolder(void) {
    return inFolder([NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject);
}

static NSURL *supportFolder(void) {
    return inFolder([NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject);
}

static unsigned long long bytesAt(NSURL *url) {
    NSFileManager *files = NSFileManager.defaultManager;
    BOOL directory = NO;
    if (!url || ![files fileExistsAtPath:url.path isDirectory:&directory]) return 0;
    if (!directory) {
        NSDictionary *attributes = [files attributesOfItemAtPath:url.path error:NULL];
        return [attributes[NSFileSize] unsignedLongLongValue];
    }
    unsigned long long total = 0;
    NSDirectoryEnumerator *walk = [files enumeratorAtURL:url includingPropertiesForKeys:@[NSURLFileSizeKey]
                                                 options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
    for (NSURL *item in walk) {
        NSNumber *size = nil;
        if ([item getResourceValue:&size forKey:NSURLFileSizeKey error:NULL] && size) total += size.unsignedLongLongValue;
    }
    return total;
}

static unsigned long long bytesUnder(NSURL *folder, NSArray<NSString *> *relativePaths) {
    unsigned long long total = 0;
    for (NSString *relative in relativePaths) total += bytesAt([folder URLByAppendingPathComponent:relative]);
    return total;
}

static NSString *sizeText(unsigned long long bytes) {
    if (!bytes) return @"Zero KB";
    if (bytes < 1024 * 1024) return [NSString stringWithFormat:@"%llu KB", (bytes + 1023) / 1024];
    return [NSString stringWithFormat:@"%.1f MB", bytes / (1024.0 * 1024.0)];
}

static void report(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

// Every key the mod writes is under one prefix, so its own data can be cleared without touching Spotify's.
// The mode is left alone by a settings reset: it is a choice, not a preference to go back to a default.
static NSUInteger clearSettings(BOOL keepMode) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSUInteger removed = 0;
    for (NSString *key in [store persistentDomainForName:NSBundle.mainBundle.bundleIdentifier].allKeys) {
        if (![key hasPrefix:@"spotifyglass."]) continue;
        if (keepMode && [key isEqualToString:SGKeyStock]) continue;
        [store removeObjectForKey:key];
        removed++;
    }
    return removed;
}

static NSUInteger removeFiles(NSURL *folder, NSArray<NSString *> *relativePaths) {
    NSUInteger removed = 0;
    NSFileManager *files = NSFileManager.defaultManager;
    for (NSString *relative in relativePaths) {
        NSURL *url = [folder URLByAppendingPathComponent:relative];
        if (![files fileExistsAtPath:url.path]) continue;
        NSError *error = nil;
        if ([files removeItemAtURL:url error:&error]) removed++;
        else SGLog(@"maintenance: could not remove %@ (%@)", relative, error.localizedDescription ?: @"unknown error");
    }
    return removed;
}

static void confirmResetSettings(void) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset all PwEevee settings?"
        message:@"Every switch goes back to its default, and flag overrides and the tab bar layout are cleared. "
                @"The mode, local files edits, downloads, imported fonts and your Spotify account are kept. "
                @"Spotify closes now so the defaults are the ones in effect."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset and restart" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSUInteger removed = clearSettings(YES);
        SGLog(@"maintenance: reset %lu setting keys", (unsigned long)removed);
        SGRestartSpotify();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void confirmClearCache(void) {
    NSString *size = sizeText(bytesUnder(cacheFolder(), regenerablePaths()));
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear the cache?"
        message:[NSString stringWithFormat:@"Removes %@ of artwork, lyrics, translations and AutoEq data the mod draws "
                                           @"or downloads again. Settings, local files edits, downloads, imported fonts "
                                           @"and your Spotify account are kept.", size]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear cache" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSUInteger removed = removeFiles(cacheFolder(), regenerablePaths());
        SGLog(@"maintenance: cleared %lu cache item(s)", (unsigned long)removed);
        report(@"Cache cleared", [NSString stringWithFormat:@"Removed %lu item(s). Spotify downloads and Spotify's own "
                                                            @"caches were left untouched.", (unsigned long)removed]);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void confirmFullReset(void) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset all PwEevee data?"
        message:@"Removes every PwEevee setting, its caches, its diagnostics log and the pictures local files edits "
                @"added. Imported fonts, Spotify's account, playlists and downloads stay, and the mod stays installed. "
                @"This cannot be undone, so keep a backup first."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset everything" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSUInteger keys = clearSettings(NO);
        NSUInteger caches = removeFiles(cacheFolder(), regenerablePaths());
        NSUInteger support = removeFiles(supportFolder(), supportPaths());
        SGLog(@"maintenance: full reset, %lu keys, %lu cache item(s), %lu file(s)", (unsigned long)keys,
              (unsigned long)caches, (unsigned long)support);
        SGRestartSpotify();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

UIViewController *SGMaintenancePage(void) {
    SGModRow *modeSwitch = SGHideRow(@"Disable All PwEevee Tweaks",
        @"Regular Spotify Mode: keeps every setting, stops applying them until you turn this off", SGKeyStock);
    modeSwitch.symbol = @"power";
    modeSwitch.changed = ^(BOOL on) {
        SGLog(@"maintenance: regular Spotify mode %@", on ? @"on" : @"off");
    };
    SGModRow *mode = SGStatRow(@"Mode in effect", ^NSString *{
        return SGFlag(SGKeyStock, NO) ? @"Regular Spotify" : @"PwEevee";
    });

    SGModRow *reset = SGActionRow(@"Reset All PwEevee Settings",
        @"Preferences only; Local files edits, downloads and your account are kept", ^{ confirmResetSettings(); });
    reset.color = UIColor.systemOrangeColor;
    reset.symbol = @"arrow.counterclockwise";

    SGModRow *clear = SGActionRow(@"Clear Cache", @"Regenerable artwork, translations and AutoEq data", ^{
        confirmClearCache();
    });
    clear.symbol = @"externaldrive";
    clear.value = ^NSString *{ return sizeText(bytesUnder(cacheFolder(), regenerablePaths())); };

    SGModRow *full = SGActionRow(@"Full Data Reset",
        @"Destructive: settings, Local files edits, logs and caches; keep a backup first", ^{ confirmFullReset(); });
    full.color = SGRed();
    full.symbol = @"trash";

    SGModRow *backup = SGPageRow(@"Settings backup", ^UIViewController *{ return SGSettingsBackupPage(); });
    backup.symbol = @"externaldrive.badge.timemachine";
    // EeveeSpotify's Full Reset was behind its own Settings tab. PwEevee's Maintenance page owns it now; it
    // wipes Spotify's keychain entries, defaults, sandbox and App Group containers, then signs out.
    SGModRow *eeveeReset = SGPageRow(@"EeveeSpotify Full Reset", ^UIViewController *{ return SGEeveeFullResetPage(); });
    eeveeReset.symbol = @"exclamationmark.triangle";
    eeveeReset.value = ^NSString *{ return @"Signs out and erases"; };
    eeveeReset.color = SGRed();
    SGModRow *build = SGStatRow(@"PwEevee build", ^NSString *{ return [NSString stringWithFormat:@"%@ · %@", SGBuildVersion(), SGBuildCodename()]; });
    build.symbol = @"shippingbox";

    SGModRow *account = SGStatRow(@"Spotify account & session", ^NSString *{ return @"Spotify's own"; });
    SGModRow *downloads = SGStatRow(@"Spotify downloads", ^NSString *{ return @"Left in place"; });
    SGModRow *fonts = SGStatRow(@"Imported fonts & effects", ^NSString *{ return @"Kept"; });

    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Maintenance"
        intro:@"Everything here changes PwEevee's own data. Spotify's account, playlists and downloads are not "
               "PwEevee's to reset."
        sections:@[
            SGNotedSection(@"Regular Spotify Mode", @[modeSwitch, mode],
                @"Regular Spotify Mode gates every feature the registry knows. It cannot unload what was injected "
                @"before launch: the Pixie download engine, three text patches in Spotify's executable, and "
                @"EeveeSpotify's premium/ad payload. Spotify's own saved login is likewise outside PwEevee's reach. A "
                @"restart is what makes a mode change take effect; hooks are never removed while Spotify runs."),
            SGNotedSection(@"Reset", @[reset, clear, full, eeveeReset],
                @"Each action has its own scope. None of them deletes Spotify playlists, account data, your own audio "
                @"files or imported fonts, and none of them removes the PwEevee installation. EeveeSpotify Full Reset "
                @"is the exception: it erases Spotify's own keychain, defaults and containers and signs you out."),
            SGNotedSection(@"Backup", @[backup],
                @"Export every PwEevee preference to one JSON file and read it back — audio presets included. Do this "
                @"before a Full Data Reset: the reset cannot be undone."),
            SGNotedSection(@"This build", @[build],
                @"The version and codename every PwEevee component in this IPA reports. EeveeSpotify keeps its "
                @"upstream version because PwEevee does not rewrite another project's identity."),
            SGNotedSection(@"Not reset here", @[account, downloads, fonts],
                @"PwEevee cannot end Spotify's account session from inside the app: Spotify owns that login, and the "
                @"mod does not touch its keychain items or account database. These resets clear PwEevee's local data "
                @"and settings; use Spotify's own Log out if you also want to sign out."),
        ]
        footer:nil];
    page.hidesModeNote = YES;   // the switch is on this page: the notice would be telling it about itself
    return page;
}
