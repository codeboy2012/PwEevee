#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Mods.h"
#import "EeveeSurfaces.h"
#import "EeveeSponsorBlock.h"
#import "Shared/AdBlock/AdBlock.h"

NSNotificationName const SGEeveeSettingsChangedNotification = @"SGEeveeSettingsChangedNotification";

#pragma mark - what is in the app

BOOL SGEeveeEnvFlag(NSString *name) {
    const char *value = getenv(name.UTF8String);
    if (!value) return NO;
    NSString *flag = [@(value) lowercaseString];
    return [flag isEqualToString:@"1"] || [flag isEqualToString:@"true"]
        || [flag isEqualToString:@"yes"] || [flag isEqualToString:@"y"];
}

#pragma mark - EeveeSpotify

// What the installed build says it is. A bundled copy keeps its bundle beside Spotify's app instead of
// under /Library, and that is the path this build ships; the rootless and installed paths stay as fallbacks.
static NSString *eeveeVersion(void) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    NSString *resource = NSBundle.mainBundle.resourcePath;
    if (resource.length) [paths addObject:[resource stringByAppendingPathComponent:@"EeveeSpotify.bundle"]];
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    if (bundlePath.length) [paths addObject:[bundlePath stringByAppendingPathComponent:@"EeveeSpotify.bundle"]];
    [paths addObjectsFromArray:@[@"/Library/Application Support/EeveeSpotify.bundle",
                                 @"/var/jb/Library/Application Support/EeveeSpotify.bundle"]];
    for (NSString *path in paths) {
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[path stringByAppendingPathComponent:@"Info.plist"]];
        NSString *version = info[@"CFBundleShortVersionString"];
        if (version.length) return version;
    }
    // The bundle this build ships carries no version key. The component manifest written into the app's
    // Info.plist does, and it is the version the package actually injected.
    id components = NSBundle.mainBundle.infoDictionary[@"PwEeveeComponents"];
    if ([components isKindOfClass:NSDictionary.class]) {
        NSString *version = components[@"EeveeSpotify"];
        if ([version isKindOfClass:NSString.class] && version.length) return version;
    }
    return SGEeveeSpotifyInBuild() ? @"Bundled" : @"Not installed";
}

NSString *SGEeveeSpotifyVersion(void) {
    return eeveeVersion();
}

NSString *SGEeveeLocalizedString(NSString *key) {
    if (!key.length) return nil;
    static NSArray<NSBundle *> *bundles;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        NSString *resource = NSBundle.mainBundle.resourcePath;
        if (resource.length) [paths addObject:[resource stringByAppendingPathComponent:@"EeveeSpotify.bundle"]];
        NSString *bundlePath = NSBundle.mainBundle.bundlePath;
        if (bundlePath.length) [paths addObject:[bundlePath stringByAppendingPathComponent:@"EeveeSpotify.bundle"]];
        [paths addObjectsFromArray:@[@"/Library/Application Support/EeveeSpotify.bundle",
                                     @"/var/jb/Library/Application Support/EeveeSpotify.bundle"]];
        NSMutableArray<NSBundle *> *found = [NSMutableArray array];
        for (NSString *path in paths) {
            NSBundle *bundle = [NSBundle bundleWithPath:path];
            if (bundle) [found addObject:bundle];
        }
        bundles = found;
    });
    for (NSBundle *bundle in bundles) {
        NSString *value = [bundle localizedStringForKey:key value:nil table:nil];
        if (value.length && ![value isEqualToString:key]) return value;
    }
    return nil;
}

// A switch PwEevee writes directly to EeveeSpotify's UserDefaults. The defaults are what EeveeSpotify
// reads, so changing one here is the same as changing it in its own SwiftUI settings.
static SGModRow *eeveeSwitch(NSString *key, NSString *title, NSString *detail, BOOL defaultOn) {
    SGModRow *row = defaultOn ? SGSwitchRow(title, detail, key) : SGOptionRow(title, detail, key);
    row.changed = ^(BOOL on) {
        [NSNotificationCenter.defaultCenter postNotificationName:SGEeveeSettingsChangedNotification object:nil];
    };
    return row;
}

static SGModRow *eeveeSymbol(SGModRow *row, NSString *symbol) {
    row.symbol = symbol;
    return row;
}

#pragma mark - values EeveeSpotify reads

static void eeveePost(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGEeveeSettingsChangedNotification object:nil];
}

static id eeveeStored(NSString *key);

static void eeveePostSponsor(NSString *name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
    eeveePost();
}

// EeveeSpotify stores submissions by episode; its page counts segments, not episodes.
static NSInteger eeveeSponsorSubmissionCount(void) {
    id value = eeveeStored(@"sponsorBlockMySubmissions");
    if ([value isKindOfClass:NSData.class]) value = [NSJSONSerialization JSONObjectWithData:value options:0 error:NULL];
    if (![value isKindOfClass:NSDictionary.class]) return 0;
    NSInteger count = 0;
    for (id list in [value allValues]) if ([list isKindOfClass:NSArray.class]) count += (NSInteger)[list count];
    return count;
}

// A reset or a preset changes values that an already-visible page drew; reload after the tap settles.
static void eeveeRedraw(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    });
}

static NSUserDefaults *eeveeStore(void) {
    return NSUserDefaults.standardUserDefaults;
}

static id eeveeStored(NSString *key) {
    return [eeveeStore() objectForKey:key];
}

static BOOL eeveeBoolObject(id value, BOOL fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}

static BOOL eeveeBoolValue(NSString *key, BOOL fallback) {
    return eeveeBoolObject(eeveeStored(key), fallback);
}

static NSInteger eeveeIntValue(NSString *key, NSInteger fallback) {
    id value = eeveeStored(key);
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : fallback;
}

static NSString *eeveeStringValue(NSString *key, NSString *fallback) {
    id value = eeveeStored(key);
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

static void eeveeWriteInt(NSString *key, NSInteger value) {
    [eeveeStore() setInteger:value forKey:key];
    eeveePost();
}

static void eeveeWriteString(NSString *key, NSString *value) {
    if (value.length) [eeveeStore() setObject:value forKey:key];
    else [eeveeStore() removeObjectForKey:key];
    eeveePost();
}

// EeveeSpotify's @UserDefault wrapper stores Codable groups as JSON Data, not as a plist dictionary.
// Read raw arrays/dictionaries too, so older files and a hand-written value still decode.
static id eeveeJSONValue(NSString *key) {
    id stored = eeveeStored(key);
    if (!stored) return nil;
    if ([stored isKindOfClass:NSDictionary.class] || [stored isKindOfClass:NSArray.class]) return stored;
    NSData *data = [stored isKindOfClass:NSData.class] ? stored
                 : [stored isKindOfClass:NSString.class] ? [stored dataUsingEncoding:NSUTF8StringEncoding] : nil;
    if (!data) return nil;
    id value = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL];
    return value;
}

static NSMutableDictionary *eeveeJSONDictionary(NSString *key, NSDictionary *defaults) {
    NSMutableDictionary *dictionary = defaults ? [defaults mutableCopy] : [NSMutableDictionary dictionary];
    id read = eeveeJSONValue(key);
    if ([read isKindOfClass:NSDictionary.class]) [dictionary addEntriesFromDictionary:read];
    return dictionary;
}

static NSMutableArray *eeveeJSONArray(NSString *key, NSArray *fallback) {
    id read = eeveeJSONValue(key);
    return [read isKindOfClass:NSArray.class] ? [read mutableCopy] : (fallback ? [fallback mutableCopy] : [NSMutableArray array]);
}

static BOOL eeveeWriteJSON(NSString *key, id object) {
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:&error];
    if (!data) {
        SGLog(@"eevee settings: cannot encode %@: %@", key, error.localizedDescription);
        return NO;
    }
    [eeveeStore() setObject:data forKey:key];
    eeveePost();
    // EeveeSpotify's live tab bar observes this name; its own editor posts it after every change.
    if ([key isEqualToString:@"eeveeTabBarOptions"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"EeveeTabBarOptionsChanged" object:nil];
    }
    return YES;
}

static NSString *eeveeMirrorKey(NSString *key, NSString *field) {
    return [NSString stringWithFormat:@"spotifyglass.eevee.mirror.%@.%@", key, field];
}

static void eeveeMirrorSet(NSString *key, NSString *field, BOOL on) {
    [eeveeStore() setBool:on forKey:eeveeMirrorKey(key, field)];
}

// Children of a JSON switch wait on its mirror key. A page reload reuses the child rows rather than
// rebuilding them, so the parent must move those mirrors too.
static void eeveeUpdateWaits(NSArray<SGModRow *> *rows, BOOL on) {
    for (SGModRow *row in rows) if (row.waitsOn) [eeveeStore() setBool:on forKey:row.waitsOn];
}

// A native switch for one Bool inside a Codable group. The switch writes a tiny mirror key; its changed
// block then writes the group itself, preserving every field PwEevee does not know about.
static SGModRow *eeveeJSONSwitch(NSString *title, NSString *subtitle, NSString *key, NSString *field, BOOL fallback, NSDictionary *defaults) {
    id read = eeveeJSONValue(key);
    NSDictionary *dictionary = [read isKindOfClass:NSDictionary.class] ? read : nil;
    BOOL on = eeveeBoolObject(dictionary[field], fallback);
    eeveeMirrorSet(key, field, on);
    SGModRow *row = SGSwitchRow(title, subtitle, eeveeMirrorKey(key, field));
    row.defaultOn = fallback;
    row.changed = ^(BOOL value) {
        NSMutableDictionary *dictionary = eeveeJSONDictionary(key, defaults);
        dictionary[field] = @(value);
        eeveeWriteJSON(key, dictionary);
    };
    return row;
}

// The same switch for one value in a top-level JSON array. `fallback` is only used before the key exists.
static SGModRow *eeveeJSONArraySwitch(NSString *title, NSString *subtitle, NSString *key, NSString *value, NSArray *fallback) {
    NSArray *read = eeveeJSONValue(key) ? eeveeJSONArray(key, fallback) : fallback;
    BOOL on = [read containsObject:value];
    NSString *mirror = eeveeMirrorKey(key, value);
    [eeveeStore() setBool:on forKey:mirror];
    SGModRow *row = SGSwitchRow(title, subtitle, mirror);
    row.defaultOn = on;
    row.changed = ^(BOOL selected) {
        NSMutableArray *array = eeveeJSONArray(key, fallback);
        [array removeObject:value];
        if (selected) [array addObject:value];
        eeveeWriteJSON(key, array);
    };
    return row;
}

static SGModRow *eeveeJSONArrayFieldSwitch(NSString *title, NSString *key, NSString *field, NSString *value,
                                           NSArray *fallback, NSDictionary *defaults) {
    NSDictionary *read = [eeveeJSONValue(key) isKindOfClass:NSDictionary.class] ? eeveeJSONValue(key) : nil;
    NSArray *stored = [read[field] isKindOfClass:NSArray.class] ? read[field] : fallback;
    BOOL on = [stored containsObject:value];
    NSString *mirror = eeveeMirrorKey(key, [field stringByAppendingFormat:@".%@", value]);
    [eeveeStore() setBool:on forKey:mirror];
    SGModRow *row = SGSwitchRow(title, nil, mirror);
    row.defaultOn = on;
    row.changed = ^(BOOL selected) {
        NSMutableDictionary *dictionary = eeveeJSONDictionary(key, defaults);
        NSArray *current = [dictionary[field] isKindOfClass:NSArray.class] ? dictionary[field] : fallback;
        NSMutableArray *array = current ? [current mutableCopy] : [NSMutableArray array];
        [array removeObject:value];
        if (selected) [array addObject:value];
        dictionary[field] = array;
        eeveeWriteJSON(key, dictionary);
    };
    return row;
}

static SGModRow *eeveeJSONMenu(NSString *title, NSString *key, NSString *field, NSArray<NSString *> *names,
                               NSArray *values, id fallback, NSDictionary *defaults) {
    SGModRow *row = SGMenuRow(title, names, ^NSString *{
        NSDictionary *dictionary = [eeveeJSONValue(key) isKindOfClass:NSDictionary.class] ? eeveeJSONValue(key) : nil;
        id value = dictionary[field];
        NSUInteger index = value ? [values indexOfObject:value] : NSNotFound;
        if (index == NSNotFound) index = fallback ? [values indexOfObject:fallback] : NSNotFound;
        return index != NSNotFound && index < names.count ? names[index] : names.firstObject;
    }, ^(NSInteger index) {
        if (index < 0 || (NSUInteger)index >= values.count) return;
        NSMutableDictionary *dictionary = eeveeJSONDictionary(key, defaults);
        dictionary[field] = values[(NSUInteger)index];
        eeveeWriteJSON(key, dictionary);
    });
    return row;
}

#pragma mark - prompts

static void eeveePrompt(NSString *title, NSString *message, NSString *current, NSString *placeholder,
                        UIKeyboardType keyboard, void (^save)(NSString *text)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current;
        field.placeholder = placeholder;
        field.keyboardType = keyboard;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (save) save(text ?: @"");
    }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void eeveeTell(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void eeveeConfirm(NSString *title, NSString *message, NSString *confirm, void (^act)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:confirm style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        if (act) act();
    }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSString *eeveeHexColor(NSInteger rgb) {
    if (rgb < 0) return @"Spotify green";
    return [NSString stringWithFormat:@"#%06lX", (unsigned long)(rgb & 0xFFFFFF)];
}

static NSInteger eeveeRGBFromHex(NSString *text) {
    NSString *hex = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([hex hasPrefix:@"#"]) hex = [hex substringFromIndex:1];
    if (hex.length != 6) return -1;
    unsigned int value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:hex];
    if (![scanner scanHexInt:&value] || !scanner.isAtEnd) return -1;
    return (NSInteger)value;
}

static SGModRow *eeveeTopStringRow(NSString *title, NSString *subtitle, NSString *key, NSString *fallback, NSString *placeholder) {
    return SGStatActionRow(title, subtitle, ^NSString *{
        NSString *value = eeveeStringValue(key, fallback);
        return value.length ? value : fallback;
    }, ^{
        eeveePrompt(title, nil, eeveeStringValue(key, fallback), placeholder, UIKeyboardTypeDefault, ^(NSString *text) {
            eeveeWriteString(key, text);
        });
    });
}

static SGModRow *eeveeJSONStringRow(NSString *title, NSString *subtitle, NSString *key, NSString *field, NSString *fallback, NSDictionary *defaults) {
    return SGStatActionRow(title, subtitle, ^NSString *{
        NSDictionary *dictionary = [eeveeJSONValue(key) isKindOfClass:NSDictionary.class] ? eeveeJSONValue(key) : nil;
        id value = dictionary[field];
        return [value isKindOfClass:NSString.class] && [value length] ? value : fallback;
    }, ^{
        NSDictionary *dictionary = [eeveeJSONValue(key) isKindOfClass:NSDictionary.class] ? eeveeJSONValue(key) : nil;
        id current = dictionary[field];
        eeveePrompt(title, nil, [current isKindOfClass:NSString.class] ? current : fallback, fallback, UIKeyboardTypeDefault, ^(NSString *text) {
            NSMutableDictionary *next = eeveeJSONDictionary(key, defaults);
            next[field] = text.length ? text : (fallback ?: @"");
            eeveeWriteJSON(key, next);
        });
    });
}

static SGModRow *eeveeSymbol(SGModRow *row, NSString *symbol);

#pragma mark - flags

static NSMutableDictionary *eeveeFlagOverrides(void) {
    id value = [eeveeStore() dictionaryForKey:@"eeveeFlagOverrides"];
    return [value isKindOfClass:NSDictionary.class] ? [value mutableCopy] : [NSMutableDictionary dictionary];
}

static SGModRow *eeveeFlagRow(NSString *title, NSString *key) {
    NSArray<NSString *> *names = @[@"Automatic", @"On", @"Off"];
    SGModRow *row = SGMenuRow(title, names, ^NSString *{
        id value = eeveeFlagOverrides()[key];
        if (!value) return names[0];
        return eeveeBoolObject(value, NO) ? names[1] : names[2];
    }, ^(NSInteger index) {
        NSMutableDictionary *overrides = eeveeFlagOverrides();
        if (index == 0) [overrides removeObjectForKey:key];
        else overrides[key] = @(index == 1);
        [eeveeStore() setObject:overrides forKey:@"eeveeFlagOverrides"];
        eeveePost();
    });
    row.symbol = @"flag";
    row.info = @"Automatic leaves Spotify's own value. On and Off force it after the next Spotify restart.";
    return row;
}

#pragma mark - defaults

static NSDictionary *eeveeLyricsDefaults(void) {
    return @{@"romanization": @NO, @"lrclibUrl": @"https://lrclib.net/api",
             @"geniusFallback": @YES, @"showFallbackReasons": @YES, @"hideOnError": @NO};
}
static NSDictionary *eeveeKaraokeDefaults(void) {
    return @{@"enabled": @YES, @"textAlignment": @"center", @"reversedDirection": @NO, @"blurIntensity": @1.5};
}
static NSDictionary *eeveeLyricsColorsDefaults(void) {
    return @{@"displayOriginalColors": @YES, @"useStaticColor": @NO, @"staticColor": @"", @"normalizationFactor": @0.5};
}
static NSDictionary *eeveeSponsorDefaults(void) {
    return @{@"enabled": @NO, @"logOnly": @NO, @"showOverlay": @YES, @"showToast": @NO,
             @"respectManualSeek": @NO, @"serverURL": @"https://sponsor.ajay.app",
             @"minSegmentDuration": @1.0, @"toastDuration": @2.2, @"showSkipFeedbackButtons": @YES,
             @"autoSkipMySubmissions": @YES, @"verboseLogging": @NO,
             @"categories": @{@"sponsor": @"autoSkip", @"selfpromo": @"autoSkip", @"interaction": @"autoSkip",
                              @"intro": @"disabled", @"outro": @"disabled", @"preview": @"disabled",
                              @"hook": @"disabled", @"filler": @"disabled", @"exclusive_access": @"disabled"},
             @"colors": @{@"sponsor": @"#00d400", @"selfpromo": @"#ffff00", @"interaction": @"#cc00ff",
                          @"intro": @"#00ffff", @"outro": @"#0202ed", @"preview": @"#008fd6",
                          @"hook": @"#009088", @"filler": @"#7300ff", @"exclusive_access": @"#008a5c"}};
}
static NSDictionary *eeveeGlassDefaults(void) {
    return @{@"enabled": @NO, @"spotifyGlass": @YES, @"tabBar": @YES, @"nowPlayingBar": @YES,
             @"newPlayerDesign": @NO, @"search": @YES, @"home": @YES, @"playlist": @YES, @"lyricsView": @YES};
}
static NSDictionary *eeveePlayerDefaults(void) {
    return @{@"backdrop": @YES, @"glassLyricsCard": @YES};
}
static NSDictionary *eeveeExtrasDefaults(void) {
    return @{@"doubleTap": @"off", @"threeZones": @YES, @"haptics": @NO};
}
static NSDictionary *eeveeNPBDefaults(void) {
    return @{@"albumTint": @YES, @"roundArtwork": @NO, @"hideConnect": @NO};
}
static NSDictionary *eeveePlaylistDefaults(void) {
    return @{@"fullCover": @NO, @"dividers": @NO, @"hideFind": @NO};
}
static NSDictionary *eeveeExperimentsDefaults(void) {
    return @{@"showInstagramDestination": @NO, @"liveContainerSharing": @YES};
}
static NSDictionary *eeveeGradientDefaults(void) {
    return @{@"enabled": @NO, @"strength": @1, @"height": @1};
}

#pragma mark - pages

static UIViewController *eeveePatchingPage(void);
static UIViewController *eeveeLyricsPage(void);
static UIViewController *eeveeSponsorPage(void);
static UIViewController *eeveeSponsorAdvancedPage(void);
static UIViewController *eeveeAppearancePage(void);
static UIViewController *eeveeBackgroundPage(void);
static UIViewController *eeveeGlassPage(void);
static UIViewController *eeveeNowPlayingBarPage(void);
static UIViewController *eeveePlayerPage(void);
static UIViewController *eeveePlayerHiddenPage(void);
static UIViewController *eeveePlaylistPage(void);
static UIViewController *eeveeArtistPage(void);
static UIViewController *eeveeHomePage(void);
static UIViewController *eeveeCustomizationPage(void);
static UIViewController *eeveeFeaturesPage(void);
static UIViewController *eeveeExperimentsPage(void);
static UIViewController *eeveeMiscellaneousPage(void);

static SGModRow *eeveePageRow(NSString *title, NSString *symbol, UIViewController *(^page)(void)) {
    return eeveeSymbol(SGPageRow(title, page), symbol);
}

// AppIcon.m is App-layer, which Shared may not import. The page class is found at runtime so the
// existing PwEevee icon picker stays the one owner of the icon.

// Patching is where EeveeSpotify's own premium spoof is turned on or off. PwEevee's Spoof Premium is a
// fallback for builds without EeveeSpotify, so it is never silently substituted while EeveeSpotify is here.
static UIViewController *eeveePatchingPage(void) {
    NSString *mirror = eeveeMirrorKey(@"patchType", @"disabled");
    BOOL disabled = eeveeIntValue(@"patchType", 2) == 1;
    [eeveeStore() setBool:disabled forKey:mirror];
    SGModRow *off = SGSwitchRow(@"Do not patch premium", @"Turn EeveeSpotify's premium patching off", mirror);
    off.defaultOn = NO;
    off.symbol = @"hammer.fill";
    off.changed = ^(BOOL value) {
        eeveeWriteInt(@"patchType", value ? 1 : 2);
    };

    SGModRow *overwrite = eeveeSymbol(eeveeSwitch(@"overwriteConfiguration", @"Replace remote configuration",
        @"Use EeveeSpotify's cached premium configuration", NO), @"arrow.triangle.2.circlepath");
    SGModRow *shuffle = eeveeSymbol(eeveeSwitch(@"trueShuffleEnabled", @"True shuffle",
        @"Shuffle without playing a track twice", NO), @"shuffle");
    overwrite.visible = ^BOOL { return eeveeIntValue(@"patchType", 2) != 1; };
    shuffle.visible = overwrite.visible;
    SGModRow *primary = eeveeSymbol(SGStatRow(@"Premium spoofing", ^NSString *{
        return eeveeIntValue(@"patchType", 2) == 1 ? @"EeveeSpotify · off" : @"EeveeSpotify · primary";
    }), @"checkmark.seal.fill");
    SGModRow *fallback = eeveeSymbol(SGStatRow(@"PwEevee fallback", ^NSString *{
        if (eeveeIntValue(@"patchType", 2) == 1) return @"EeveeSpotify patching is off";
        return SGEeveeSpotifyInBuild() ? @"Only if EeveeSpotify is unavailable" : @"Spoof Premium";
    }), @"arrow.triangle.branch");
    return [[SGModPage alloc] initWithTitle:@"Patching"
        intro:@"EeveeSpotify's premium spoof is the primary one. PwEevee's Spoof Premium is kept as a fallback for a build without EeveeSpotify, or when its patching is turned off here."
        sections:@[
            SGNotedSection(nil, @[primary, fallback, off], @"EeveeSpotify owns requests and the account configuration while it is enabled. PwEevee does not rewrite the same responses over it."),
            SGNotedSection(nil, @[overwrite, shuffle], SGRestartNote),
        ] footer:nil];
}

static NSInteger eeveeLyricsSource(void) {
    return eeveeIntValue(@"lyricsSource", 5);
}

static UIViewController *eeveeLyricsPage(void) {
    NSArray<NSString *> *sourceNames = @[@"SpicyLyrics", @"LRCLIB", @"Genius", @"PetitLyrics"];
    NSArray *sourceValues = @[@5, @1, @0, @3];
    // The source is a plain Int, not a JSON group; give the menu its own storage.
    SGModRow *source = SGMenuRow(@"Lyrics source", sourceNames, ^NSString *{
        NSInteger value = eeveeLyricsSource();
        NSUInteger index = [sourceValues indexOfObject:@(value)];
        return index != NSNotFound ? sourceNames[index] : sourceNames.firstObject;
    }, ^(NSInteger index) {
        if (index >= 0 && (NSUInteger)index < sourceValues.count) eeveeWriteInt(@"lyricsSource", [sourceValues[(NSUInteger)index] integerValue]);
    });
    source.symbol = @"quote.bubble";
    source.visible = ^BOOL { return eeveeLyricsSource() != 4; };

    NSString *notReplacedMirror = eeveeMirrorKey(@"lyricsSource", @"notReplaced");
    BOOL notReplaced = eeveeLyricsSource() == 4;
    [eeveeStore() setBool:notReplaced forKey:notReplacedMirror];
    SGModRow *doNotReplace = SGSwitchRow(@"Do not replace lyrics", @"Keep Spotify's own lyrics", notReplacedMirror);
    doNotReplace.defaultOn = NO;
    doNotReplace.symbol = @"text.badge.xmark";
    doNotReplace.changed = ^(BOOL value) {
        eeveeWriteInt(@"lyricsSource", value ? 4 : 5);
    };

    SGModRow *spicy = eeveeTopStringRow(@"SpicyLyrics API key", @"Blank uses EeveeSpotify's built-in key", @"spicyLyricsApiKey", @"", @"sl_pk_…");
    spicy.visible = ^BOOL { return eeveeLyricsSource() == 5; };
    SGModRow *lrclib = eeveeJSONStringRow(@"LRCLIB API", @"The server lyrics are fetched from", @"lyricsOptions", @"lrclibUrl", @"https://lrclib.net/api", eeveeLyricsDefaults());
    lrclib.visible = ^BOOL { return eeveeLyricsSource() == 1; };

    SGModRow *genius = eeveeJSONSwitch(@"Genius fallback", @"Use Genius when the chosen source has no lyrics", @"lyricsOptions", @"geniusFallback", YES, eeveeLyricsDefaults());
    genius.visible = ^BOOL { NSInteger source = eeveeLyricsSource(); return source != 4 && source != 0; };
    SGModRow *reasons = eeveeJSONSwitch(@"Show fallback reasons", @"Say which source supplied the lyrics", @"lyricsOptions", @"showFallbackReasons", YES, eeveeLyricsDefaults());
    reasons.waitsOn = eeveeMirrorKey(@"lyricsOptions", @"geniusFallback");
    reasons.visible = ^BOOL { NSInteger source = eeveeLyricsSource(); return source != 4 && source != 0; };
    void (^geniusWrite)(BOOL) = genius.changed;
    genius.changed = ^(BOOL value) {
        if (geniusWrite) geniusWrite(value);
        eeveeUpdateWaits(@[reasons], value);
    };
    SGModRow *romanized = eeveeJSONSwitch(@"Romanized lyrics", @"Show Japanese and other scripts in Latin letters", @"lyricsOptions", @"romanization", NO, eeveeLyricsDefaults());
    romanized.visible = ^BOOL { return eeveeLyricsSource() != 4; };
    SGModRow *hideError = eeveeJSONSwitch(@"Hide lyrics on error", @"Hide the panel instead of showing an error", @"lyricsOptions", @"hideOnError", NO, eeveeLyricsDefaults());
    hideError.visible = ^BOOL { return eeveeLyricsSource() != 4; };

    SGModRow *karaoke = eeveeJSONSwitch(@"Karaoke view", @"Word-by-word custom lyrics view", @"karaokeOptions", @"enabled", YES, eeveeKaraokeDefaults());
    karaoke.symbol = @"music.mic";
    karaoke.visible = ^BOOL { NSInteger source = eeveeLyricsSource(); return source != 4 && source != 0; };
    SGModRow *alignment = eeveeJSONMenu(@"Alignment", @"karaokeOptions", @"textAlignment",
        @[@"Leading", @"Center", @"Trailing"], @[@"leading", @"center", @"trailing"], @"center", eeveeKaraokeDefaults());
    alignment.waitsOn = eeveeMirrorKey(@"karaokeOptions", @"enabled");
    alignment.visible = karaoke.visible;
    SGModRow *reversed = eeveeJSONSwitch(@"Reversed direction", @"Move the highlight the other way", @"karaokeOptions", @"reversedDirection", NO, eeveeKaraokeDefaults());
    reversed.waitsOn = alignment.waitsOn;
    reversed.visible = karaoke.visible;
    SGModRow *blur = SGSliderRow(@"Blur intensity", @"Blur behind the karaoke lines", 0, 4, 0.1,
        ^double {
            id dictionary = eeveeJSONValue(@"karaokeOptions");
            id value = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"blurIntensity"] : nil;
            return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 1.5;
        }, ^(double value) {
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"karaokeOptions", eeveeKaraokeDefaults());
            dictionary[@"blurIntensity"] = @(value);
            eeveeWriteJSON(@"karaokeOptions", dictionary);
        }, ^NSString *(double value) { return [NSString stringWithFormat:@"%.1f", value]; });
    blur.waitsOn = alignment.waitsOn;
    blur.visible = karaoke.visible;
    void (^karaokeWrite)(BOOL) = karaoke.changed;
    karaoke.changed = ^(BOOL value) {
        if (karaokeWrite) karaokeWrite(value);
        eeveeUpdateWaits(@[alignment, reversed, blur], value);
    };
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset karaoke options", nil, ^{
        eeveeConfirm(@"Reset karaoke options?", @"Alignment, direction and blur return to their defaults.", @"Reset", ^{
            eeveeWriteJSON(@"karaokeOptions", eeveeKaraokeDefaults());
            eeveeMirrorSet(@"karaokeOptions", @"enabled", YES);
            eeveeUpdateWaits(@[alignment, reversed, blur], YES);
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    reset.visible = karaoke.visible;

    return [[SGModPage alloc] initWithTitle:@"Lyrics"
        intro:@"These are EeveeSpotify's lyrics and custom lyrics view. They are the same switches its own Lyrics page uses."
        sections:@[
            SGNotedSection(nil, @[doNotReplace], SGRestartNote),
            SGNotedSection(@"Source", @[source, spicy, lrclib], @"SpicyLyrics uses its public template key. LRCLIB's address is checked by EeveeSpotify when it fetches lyrics."),
            SGNotedSection(nil, @[genius, reasons, romanized, hideError], nil),
            SGNotedSection(@"Custom lyrics view", @[karaoke, alignment, reversed, blur, reset], @"These options live in EeveeSpotify's karaokeOptions group."),
        ] footer:nil];
}

static NSArray<NSString *> *eeveeSponsorCategories(void) {
    return @[@"sponsor", @"selfpromo", @"interaction", @"intro", @"outro", @"preview", @"hook", @"filler", @"exclusive_access"];
}

static NSString *eeveeSponsorCategoryName(NSString *key) {
    NSDictionary *names = @{@"sponsor": @"Sponsor", @"selfpromo": @"Self-promotion", @"interaction": @"Interaction reminder",
                            @"intro": @"Intro", @"outro": @"Outro", @"preview": @"Preview", @"hook": @"Hook",
                            @"filler": @"Filler", @"exclusive_access": @"Exclusive access"};
    return names[key] ?: key;
}

static SGModRow *eeveeSponsorCategoryRow(NSString *key) {
    NSArray<NSString *> *actions = @[@"Disabled", @"Show only", @"Manual skip", @"Auto skip"];
    NSArray<NSString *> *values = @[@"disabled", @"showOnly", @"manualSkip", @"autoSkip"];
    return SGMenuRow(eeveeSponsorCategoryName(key), actions, ^NSString *{
        id dictionary = eeveeJSONValue(@"sponsorBlockOptions");
        id categories = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"categories"] : nil;
        id value = [categories isKindOfClass:NSDictionary.class] ? categories[key] : nil;
        if (!value) value = eeveeSponsorDefaults()[@"categories"][key];
        NSUInteger index = value ? [values indexOfObject:value] : 0;
        return index != NSNotFound ? actions[index] : actions[0];
    }, ^(NSInteger index) {
        if (index < 0 || (NSUInteger)index >= values.count) return;
        NSMutableDictionary *dictionary = eeveeJSONDictionary(@"sponsorBlockOptions", eeveeSponsorDefaults());
        NSMutableDictionary *categories = [dictionary[@"categories"] isKindOfClass:NSDictionary.class] ? [dictionary[@"categories"] mutableCopy] : [NSMutableDictionary dictionary];
        categories[key] = values[(NSUInteger)index];
        dictionary[@"categories"] = categories;
        eeveeWriteJSON(@"sponsorBlockOptions", dictionary);
    });
}

static SGModRow *eeveeSponsorColorRow(NSString *key) {
    return SGStatActionRow([eeveeSponsorCategoryName(key) stringByAppendingString:@" colour"], nil, ^NSString *{
        id dictionary = eeveeJSONValue(@"sponsorBlockOptions");
        id colors = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"colors"] : nil;
        id value = [colors isKindOfClass:NSDictionary.class] ? colors[key] : nil;
        NSDictionary *fallback = eeveeSponsorDefaults()[@"colors"];
        return [value isKindOfClass:NSString.class] ? value : fallback[key];
    }, ^{
        id dictionary = eeveeJSONValue(@"sponsorBlockOptions");
        id colors = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"colors"] : nil;
        id current = [colors isKindOfClass:NSDictionary.class] ? colors[key] : nil;
        NSDictionary *defaultColors = eeveeSponsorDefaults()[@"colors"];
        NSString *shown = [current isKindOfClass:NSString.class] ? current : (defaultColors[key] ?: @"#00d400");
        eeveePrompt([eeveeSponsorCategoryName(key) stringByAppendingString:@" colour"], @"Use #RRGGBB.", shown, @"#00d400", UIKeyboardTypeASCIICapable, ^(NSString *text) {
            if (eeveeRGBFromHex(text) < 0) return;
            NSMutableDictionary *next = eeveeJSONDictionary(@"sponsorBlockOptions", eeveeSponsorDefaults());
            NSMutableDictionary *nextColors = [next[@"colors"] isKindOfClass:NSDictionary.class] ? [next[@"colors"] mutableCopy] : [NSMutableDictionary dictionary];
            nextColors[key] = text;
            next[@"colors"] = nextColors;
            eeveeWriteJSON(@"sponsorBlockOptions", next);
        });
    });
}

static NSInteger eeveePendingDraftCount(void) {
    id data = eeveeStored(@"sponsorBlockPendingSegments");
    if (![data isKindOfClass:NSData.class]) return 0;
    id decoded = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![decoded isKindOfClass:NSDictionary.class]) return 0;
    NSInteger count = 0;
    for (id list in [decoded allValues]) if ([list isKindOfClass:NSArray.class]) count += (NSInteger)[list count];
    return count;
}

static NSInteger eeveeStoredCount(NSString *key) {
    id value = eeveeStored(key);
    if ([value isKindOfClass:NSArray.class] || [value isKindOfClass:NSDictionary.class]) return (NSInteger)[value count];
    if ([value isKindOfClass:NSData.class]) {
        id decoded = [NSJSONSerialization JSONObjectWithData:value options:0 error:NULL];
        if ([decoded isKindOfClass:NSArray.class] || [decoded isKindOfClass:NSDictionary.class]) return (NSInteger)[decoded count];
    }
    return 0;
}

static SGModRow *eeveeSponsorResetRow(void) {
    SGModRow *row = eeveeSymbol(SGActionRow(@"Reset SponsorBlock", @"Restore its defaults, keeping segments already saved", ^{
        eeveeConfirm(@"Reset SponsorBlock?", @"Categories, colours, server and timing return to EeveeSpotify's defaults.", @"Reset", ^{
            eeveeWriteJSON(@"sponsorBlockOptions", eeveeSponsorDefaults());
            eeveeMirrorSet(@"sponsorBlockOptions", @"enabled", NO);
            eeveeMirrorSet(@"sponsorBlockOptions", @"showOverlay", YES);
            eeveeMirrorSet(@"sponsorBlockOptions", @"showToast", NO);
            eeveeMirrorSet(@"sponsorBlockOptions", @"showSkipFeedbackButtons", YES);
            eeveeMirrorSet(@"sponsorBlockOptions", @"respectManualSeek", NO);
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    row.color = SGRed();
    return row;
}

static UIViewController *eeveeSponsorPage(void) {
    NSMutableArray<SGModRow *> *categories = [NSMutableArray array];
    for (NSString *key in eeveeSponsorCategories()) {
        SGModRow *action = eeveeSponsorCategoryRow(key);
        action.symbol = @"forward.end.fill";
        [categories addObject:action];
        [categories addObject:eeveeSponsorColorRow(key)];
    }
    SGModRow *enabled = eeveeJSONSwitch(@"SponsorBlock", @"Skip sponsor segments in podcasts", @"sponsorBlockOptions", @"enabled", NO, eeveeSponsorDefaults());
    enabled.symbol = @"forward.end.fill";
    SGModRow *overlay = eeveeJSONSwitch(@"Coloured overlay", @"Draw the segment colour on the progress bar", @"sponsorBlockOptions", @"showOverlay", YES, eeveeSponsorDefaults());
    overlay.waitsOn = eeveeMirrorKey(@"sponsorBlockOptions", @"enabled");
    SGModRow *toast = eeveeJSONSwitch(@"Show toast", @"Announce a skipped segment", @"sponsorBlockOptions", @"showToast", NO, eeveeSponsorDefaults());
    toast.waitsOn = overlay.waitsOn;
    SGModRow *buttons = eeveeJSONSwitch(@"Skip toast buttons", @"Offer undo and vote on the toast", @"sponsorBlockOptions", @"showSkipFeedbackButtons", YES, eeveeSponsorDefaults());
    buttons.waitsOn = toast.waitsOn;
    SGModRow *seek = eeveeJSONSwitch(@"Respect manual seek", @"Do not skip after you seek into a segment", @"sponsorBlockOptions", @"respectManualSeek", NO, eeveeSponsorDefaults());
    seek.waitsOn = overlay.waitsOn;

    void (^enabledWrite)(BOOL) = enabled.changed;
    enabled.changed = ^(BOOL value) {
        if (enabledWrite) enabledWrite(value);
        eeveeUpdateWaits(@[overlay, toast, buttons, seek], value);
    };
    SGModRow *drafts = SGStatActionRow(@"Drafts", @"Segments saved on this iPhone", ^NSString *{
        return [NSString stringWithFormat:@"%ld", (long)eeveePendingDraftCount()];
    }, ^{ SGShowPage(SGTopController(), SGEeveeSponsorAccountPage()); });
    drafts.symbol = @"tray.and.arrow.up";
    SGModRow *advanced = eeveeSymbol(SGPageRow(@"Advanced", ^UIViewController *{ return eeveeSponsorAdvancedPage(); }), @"gearshape.2");
    SGModRow *mark = eeveeSymbol(SGActionRow(@"Mark a segment", @"Uses the current episode and playhead", ^{
        SGEeveeSponsorMarkNow();
    }), @"plus.circle");
    SGModRow *help = eeveeSymbol(SGLinkRow(@"How to use SponsorBlock", nil, @"https://github.com/Spot-SponsorBlock/Spot-SponsorBlock-Extension"), @"questionmark.circle");
    return [[SGModPage alloc] initWithTitle:@"SponsorBlock"
        intro:@"Podcast sponsor segments come from SponsorBlock. Categories and colours are the same values EeveeSpotify stores."
        sections:@[
            SGNotedSection(nil, @[enabled, overlay, toast, buttons, seek], @"Each category chooses what happens when a segment starts."),
            SGNotedSection(@"Categories", categories, @"Tap a category to choose Disabled, Show only, Manual skip or Auto skip; the next row is its overlay colour."),
            SGNotedSection(nil, @[drafts, mark, advanced, help, eeveeSponsorResetRow()], nil),
        ] footer:nil];
}

static UIViewController *eeveeSponsorAdvancedPage(void) {
    SGModRow *log = eeveeJSONSwitch(@"Log only", @"Report what SponsorBlock would do without skipping", @"sponsorBlockOptions", @"logOnly", NO, eeveeSponsorDefaults());
    SGModRow *mine = eeveeJSONSwitch(@"Auto-skip my submissions", @"Skip segments you submitted without asking", @"sponsorBlockOptions", @"autoSkipMySubmissions", YES, eeveeSponsorDefaults());
    SGModRow *server = eeveeJSONStringRow(@"Server", @"The SponsorBlock API EeveeSpotify uses", @"sponsorBlockOptions", @"serverURL", @"https://sponsor.ajay.app", eeveeSponsorDefaults());
    SGModRow *minimum = SGSliderRow(@"Minimum segment", @"Segments shorter than this are ignored", 0, 30, 0.5,
        ^double {
            id dictionary = eeveeJSONValue(@"sponsorBlockOptions");
            id value = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"minSegmentDuration"] : nil;
            return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 1.0;
        }, ^(double value) {
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"sponsorBlockOptions", eeveeSponsorDefaults());
            dictionary[@"minSegmentDuration"] = @(value);
            eeveeWriteJSON(@"sponsorBlockOptions", dictionary);
        }, ^NSString *(double value) { return [NSString stringWithFormat:@"%.1f s", value]; });
    SGModRow *toast = SGSliderRow(@"Toast duration", @"How long the skip notice stays up", 1, 8, 0.2,
        ^double {
            id dictionary = eeveeJSONValue(@"sponsorBlockOptions");
            id value = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"toastDuration"] : nil;
            return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 2.2;
        }, ^(double value) {
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"sponsorBlockOptions", eeveeSponsorDefaults());
            dictionary[@"toastDuration"] = @(value);
            eeveeWriteJSON(@"sponsorBlockOptions", dictionary);
        }, ^NSString *(double value) { return [NSString stringWithFormat:@"%.1f s", value]; });
    SGModRow *verbose = eeveeJSONSwitch(@"Verbose logging", @"Write every lookup and decision to the debug log", @"sponsorBlockOptions", @"verboseLogging", NO, eeveeSponsorDefaults());
    SGModRow *clearDrafts = eeveeSymbol(SGActionRow(@"Clear drafts", nil, ^{
        eeveeConfirm(@"Clear SponsorBlock drafts?", @"Every segment waiting to be submitted is deleted.", @"Clear", ^{
            [eeveeStore() removeObjectForKey:@"sponsorBlockPendingSegments"];
            eeveePostSponsor(@"EeveeSponsorBlockPendingChanged");
        });
    }), @"trash");
    clearDrafts.color = SGRed();
    SGModRow *clearHidden = eeveeSymbol(SGStatActionRow(@"Hidden segments", @"Segments you asked SponsorBlock not to show", ^NSString *{
        return [NSString stringWithFormat:@"%ld", (long)eeveeStoredCount(@"sponsorBlockHiddenSegments")];
    }, ^{
        eeveeConfirm(@"Clear hidden segments?", @"Hidden segments will be offered again.", @"Clear", ^{
            [eeveeStore() removeObjectForKey:@"sponsorBlockHiddenSegments"];
            eeveePostSponsor(@"EeveeSponsorBlockHiddenChanged");
        });
    }), @"eye.slash");
    clearHidden.color = SGRed();
    SGModRow *voted = eeveeSymbol(SGStatActionRow(@"Voted segments", nil, ^NSString *{
        return [NSString stringWithFormat:@"%ld", (long)eeveeStoredCount(@"sponsorBlockVotedSegments")];
    }, ^{
        eeveeConfirm(@"Clear voted segments?", @"Your votes stay on SponsorBlock's server; this clears the local record.", @"Clear", ^{
            [eeveeStore() removeObjectForKey:@"sponsorBlockVotedSegments"];
            eeveePostSponsor(@"EeveeSponsorBlockVotedChanged");
        });
    }), @"hand.thumbsup");
    voted.color = SGRed();
    SGModRow *submissions = eeveeSymbol(SGStatActionRow(@"My submissions", nil, ^NSString *{
        return [NSString stringWithFormat:@"%ld", (long)eeveeSponsorSubmissionCount()];
    }, ^{
        eeveeConfirm(@"Clear my submissions?", @"The local record of segments you submitted is deleted.", @"Clear", ^{
            [eeveeStore() removeObjectForKey:@"sponsorBlockMySubmissions"];
            eeveePostSponsor(@"EeveeSponsorBlockMySubmissionsChanged");
        });
    }), @"paperplane");
    submissions.color = SGRed();
    SGModRow *account = eeveeSymbol(SGActionRow(@"SponsorBlock account and drafts", @"The ID, drafts and hidden segments", ^{
        SGShowPage(SGTopController(), SGEeveeSponsorAccountPage());
    }), @"person.text.rectangle");
    return [[SGModPage alloc] initWithTitle:@"SponsorBlock advanced"
        intro:@"Server, timing, logging and the local lists SponsorBlock keeps."
        sections:@[
            SGSection(nil, @[log, mine, server, minimum, toast, verbose]),
            SGSection(nil, @[clearDrafts, clearHidden, voted, submissions, account]),
        ] footer:nil];
}

static NSArray<NSString *> *eeveeDefaultHiddenShelfTitles(void) {
    return @[@"Popular radio", @"Recommended stations", @"Today's biggest hits", @"Today's top hits",
             @"New Music Friday", @"Iconic VMA performances", @"Happy", @"Instrumental"];
}







static SGModRow *eeveeAccentRow(void) {
    return SGStatActionRow(@"Accent colour", @"PwEevee's Appearance can also set this", ^NSString *{
        return eeveeHexColor(eeveeIntValue(@"eeveeAccent", -1));
    }, ^{
        UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Accent colour" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [menu addAction:[UIAlertAction actionWithTitle:@"Spotify green" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [eeveeStore() removeObjectForKey:@"eeveeAccent"];
            eeveePost();
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Custom hex…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSString *current = eeveeIntValue(@"eeveeAccent", -1) >= 0 ? eeveeHexColor(eeveeIntValue(@"eeveeAccent", -1)) : @"#1ED760";
            eeveePrompt(@"Accent colour", @"Use #RRGGBB.", current, @"#1ED760", UIKeyboardTypeASCIICapable, ^(NSString *text) {
                NSInteger rgb = eeveeRGBFromHex(text);
                if (rgb < 0) {
                    eeveeTell(@"That is not a colour", @"Use six hexadecimal digits, for example #1ED760.");
                    return;
                }
                eeveeWriteInt(@"eeveeAccent", rgb);
            });
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        UIViewController *host = SGTopController();
        UIPopoverPresentationController *popover = menu.popoverPresentationController;
        if (popover) {
            popover.sourceView = host.view;
            popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
        }
        [host presentViewController:menu animated:YES completion:nil];
    });
}

static UIViewController *eeveeAppearancePage(void) {
    SGModRow *accent = eeveeSymbol(eeveeAccentRow(), @"paintpalette.fill");
    SGModRow *rounded = eeveeSymbol(eeveeSwitch(@"eeveeRoundedArtwork", @"Rounded artwork", @"Rounded covers throughout Spotify", NO), @"square.on.square");
    SGModRow *background = eeveeSymbol(SGPageRow(@"Background colour", ^UIViewController *{ return eeveeBackgroundPage(); }), @"circle.lefthalf.fill");
    background.value = ^NSString *{
        id dictionary = eeveeJSONValue(@"eeveeHomeGradient");
        BOOL enabled = [dictionary isKindOfClass:NSDictionary.class] ? eeveeBoolObject(dictionary[@"enabled"], NO) : NO;
        return enabled ? @"On" : @"Off";
    };
    SGModRow *glass = eeveeSymbol(SGPageRow(@"Liquid Glass", ^UIViewController *{ return eeveeGlassPage(); }), @"drop.fill");
    glass.value = ^NSString *{
        id dictionary = eeveeJSONValue(@"eeveeLiquidGlassOptions");
        BOOL enabled = [dictionary isKindOfClass:NSDictionary.class] ? eeveeBoolObject(dictionary[@"enabled"], NO) : NO;
        return enabled ? @"On" : @"Off";
    };
    NSMutableArray<SGModRow *> *pages = [NSMutableArray arrayWithObjects:
        eeveePageRow(@"Now Playing Bar", @"play.rectangle.fill", ^{ return eeveeNowPlayingBarPage(); }),
        eeveePageRow(@"Player", @"rectangle.portrait.fill", ^{ return eeveePlayerPage(); }),
        eeveePageRow(@"Playlist", @"music.note.list", ^{ return eeveePlaylistPage(); }),
        eeveePageRow(@"Artist", @"music.mic", ^{ return eeveeArtistPage(); }),
        eeveePageRow(@"Home", @"house.fill", ^{ return eeveeHomePage(); }), nil];
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset appearance", @"Accent and rounded artwork; AMOLED stays with PwEevee", ^{
        eeveeConfirm(@"Reset appearance?", @"The accent returns to Spotify green and rounded artwork turns off.", @"Reset", ^{
            [eeveeStore() removeObjectForKey:@"eeveeAccent"];
            [eeveeStore() setBool:NO forKey:@"eeveeRoundedArtwork"];
            eeveePost();
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Appearance"
        intro:@"EeveeSpotify's theme, background and Liquid Glass pages. PwEevee owns AMOLED and the tab bar, so those are not repeated here."
        sections:@[
            SGNotedSection(@"Theme", @[accent, rounded], @"Accent and rounded artwork are EeveeSpotify's own keys."),
            SGSection(nil, @[background, glass]),
            SGNotedSection(@"Pages", pages, SGRestartNote),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveeBackgroundPage(void) {
    SGModRow *enabled = eeveeJSONSwitch(@"Background colour", @"A soft colour wash or solid fill behind Spotify", @"eeveeHomeGradient", @"enabled", NO, eeveeGradientDefaults());
    enabled.symbol = @"circle.lefthalf.fill";
    NSArray<NSString *> *pageValues = @[@"home", @"library", @"search"];
    NSArray<NSString *> *pageNames = @[@"Home", @"Library", @"Search"];
    NSMutableArray<SGModRow *> *pages = [NSMutableArray array];
    for (NSUInteger i = 0; i < pageValues.count; i++) {
        SGModRow *row = eeveeJSONArrayFieldSwitch(pageNames[i], @"eeveeHomeGradient", @"pages", pageValues[i], @[@"home"], eeveeGradientDefaults());
        row.visible = ^BOOL { return eeveeBoolValue(eeveeMirrorKey(@"eeveeHomeGradient", @"enabled"), NO); };
        row.waitsOn = eeveeMirrorKey(@"eeveeHomeGradient", @"enabled");
        [pages addObject:row];
    }
    SGModRow *follow = eeveeJSONSwitch(@"Follow the album art", @"Take the wash colour from the playing cover", @"eeveeHomeGradient", @"followAlbum", NO, eeveeGradientDefaults());
    follow.waitsOn = eeveeMirrorKey(@"eeveeHomeGradient", @"enabled");
    SGModRow *tint = SGStatActionRow(@"Tint", @"The colour of the wash", ^NSString *{
        id dictionary = eeveeJSONValue(@"eeveeHomeGradient");
        id rgb = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"tintRGB"] : nil;
        return [rgb isKindOfClass:NSNumber.class] ? eeveeHexColor([rgb integerValue]) : @"Accent";
    }, ^{
        UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Background tint" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [menu addAction:[UIAlertAction actionWithTitle:@"Accent" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"eeveeHomeGradient", eeveeGradientDefaults());
            [dictionary removeObjectForKey:@"tintRGB"];
            eeveeWriteJSON(@"eeveeHomeGradient", dictionary);
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Custom hex…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            eeveePrompt(@"Background tint", @"Use #RRGGBB.", @"#1ED760", @"#1ED760", UIKeyboardTypeASCIICapable, ^(NSString *text) {
                NSInteger rgb = eeveeRGBFromHex(text);
                if (rgb < 0) return;
                NSMutableDictionary *dictionary = eeveeJSONDictionary(@"eeveeHomeGradient", eeveeGradientDefaults());
                dictionary[@"tintRGB"] = @(rgb);
                eeveeWriteJSON(@"eeveeHomeGradient", dictionary);
            });
        }]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        UIViewController *host = SGTopController();
        UIPopoverPresentationController *popover = menu.popoverPresentationController;
        if (popover) {
            popover.sourceView = host.view;
            popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
        }
        [host presentViewController:menu animated:YES completion:nil];
    });
    tint.waitsOn = follow.waitsOn;
    SGModRow *style = eeveeJSONMenu(@"Style", @"eeveeHomeGradient", @"solidFill",
        @[@"Gradient", @"Solid"], @[@NO, @YES], @NO, eeveeGradientDefaults());
    style.waitsOn = follow.waitsOn;
    SGModRow *strength = eeveeJSONMenu(@"Strength", @"eeveeHomeGradient", @"strength",
        @[@"Subtle", @"Medium", @"Bold"], @[@0, @1, @2], @1, eeveeGradientDefaults());
    strength.waitsOn = follow.waitsOn;
    SGModRow *height = eeveeJSONMenu(@"Height", @"eeveeHomeGradient", @"height",
        @[@"Short", @"Medium", @"Tall", @"Full"], @[@0, @1, @2, @3], @1, eeveeGradientDefaults());
    height.waitsOn = follow.waitsOn;
    SGModRow *fade = eeveeJSONMenu(@"Fade", @"eeveeHomeGradient", @"fade",
        @[@"Top", @"Middle", @"Low"], @[@0, @1, @2], @0, eeveeGradientDefaults());
    fade.waitsOn = follow.waitsOn;
    void (^backgroundWrite)(BOOL) = enabled.changed;
    enabled.changed = ^(BOOL value) {
        if (backgroundWrite) backgroundWrite(value);
        eeveeUpdateWaits(@[follow, tint, style, strength, height, fade], value);
        eeveeUpdateWaits(pages, value);
    };
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset background", nil, ^{
        eeveeWriteJSON(@"eeveeHomeGradient", eeveeGradientDefaults());
        eeveeMirrorSet(@"eeveeHomeGradient", @"enabled", NO);
        eeveeMirrorSet(@"eeveeHomeGradient", @"followAlbum", NO);
        eeveeMirrorSet(@"eeveeHomeGradient", @"pages.home", YES);
        eeveeMirrorSet(@"eeveeHomeGradient", @"pages.library", NO);
        eeveeMirrorSet(@"eeveeHomeGradient", @"pages.search", NO);
        eeveeRedraw();
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Background colour"
        intro:@"EeveeSpotify's colour wash behind Home, Library and Search."
        sections:@[
            SGSection(nil, @[enabled]),
            SGNotedSection(@"Pages", pages, SGRestartNote),
            SGSection(nil, @[follow, tint, style, strength, height, fade]),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveeGlassPage(void) {
    SGModRow *enabled = eeveeJSONSwitch(@"Liquid Glass", @"EeveeSpotify's glass surfaces", @"eeveeLiquidGlassOptions", @"enabled", NO, eeveeGlassDefaults());
    enabled.symbol = @"drop.fill";
    SGModRow *spotify = eeveeJSONSwitch(@"Spotify surfaces", @"Glass on Spotify's own controls", @"eeveeLiquidGlassOptions", @"spotifyGlass", YES, eeveeGlassDefaults());
    SGModRow *tabBar = eeveeJSONSwitch(@"Tab bar", @"Glass behind the tab bar", @"eeveeLiquidGlassOptions", @"tabBar", YES, eeveeGlassDefaults());
    SGModRow *bar = eeveeJSONSwitch(@"Now Playing Bar", @"Glass behind the mini player", @"eeveeLiquidGlassOptions", @"nowPlayingBar", YES, eeveeGlassDefaults());
    SGModRow *search = eeveeJSONSwitch(@"Search", @"Glass on the Search page", @"eeveeLiquidGlassOptions", @"search", YES, eeveeGlassDefaults());
    SGModRow *home = eeveeJSONSwitch(@"Home", @"Glass on Home", @"eeveeLiquidGlassOptions", @"home", YES, eeveeGlassDefaults());
    SGModRow *playlist = eeveeJSONSwitch(@"Playlists", @"Glass on playlist pages", @"eeveeLiquidGlassOptions", @"playlist", YES, eeveeGlassDefaults());
    SGModRow *lyrics = eeveeJSONSwitch(@"Lyrics view", @"Glass on the custom lyrics view", @"eeveeLiquidGlassOptions", @"lyricsView", YES, eeveeGlassDefaults());
    for (SGModRow *row in @[spotify, tabBar, bar, search, home, playlist, lyrics]) row.waitsOn = eeveeMirrorKey(@"eeveeLiquidGlassOptions", @"enabled");
    void (^glassWrite)(BOOL) = enabled.changed;
    enabled.changed = ^(BOOL value) {
        if (glassWrite) glassWrite(value);
        eeveeUpdateWaits(@[spotify, tabBar, bar, search, home, playlist, lyrics], value);
    };
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset Liquid Glass", nil, ^{
        eeveeWriteJSON(@"eeveeLiquidGlassOptions", eeveeGlassDefaults());
        eeveeMirrorSet(@"eeveeLiquidGlassOptions", @"enabled", NO);
        for (NSString *field in @[@"spotifyGlass", @"tabBar", @"nowPlayingBar", @"search", @"home", @"playlist", @"lyricsView"]) eeveeMirrorSet(@"eeveeLiquidGlassOptions", field, YES);
        eeveeRedraw();
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Liquid Glass"
        intro:@"EeveeSpotify's glass look. It needs iOS 26 and a Spotify build whose controls it supports."
        sections:@[
            SGNotedSection(nil, @[enabled], @"The surfaces below are EeveeSpotify's own glass switches."),
            SGNotedSection(@"Surfaces", @[spotify, tabBar, bar, search, home, playlist, lyrics], SGRestartNote),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveeNowPlayingBarPage(void) {
    SGModRow *tint = eeveeJSONSwitch(@"Album tint", @"Tint the bar with the playing cover", @"eeveeNowPlayingBarOptions", @"albumTint", YES, eeveeNPBDefaults());
    tint.symbol = @"paintbrush.fill";
    SGModRow *round = eeveeJSONSwitch(@"Round artwork", @"Use a circular cover in the bar", @"eeveeNowPlayingBarOptions", @"roundArtwork", NO, eeveeNPBDefaults());
    round.symbol = @"circle.fill";
    SGModRow *hide = eeveeJSONSwitch(@"Hide Connect", @"Remove the device button from the bar", @"eeveeNowPlayingBarOptions", @"hideConnect", NO, eeveeNPBDefaults());
    hide.symbol = @"hifispeaker";
    NSArray<NSArray<NSString *> *> *flagRows = @[
        @[@"Two lines of information", @"ios-feature-nowplayingbar.two_lines_information_unit"],
        @[@"Add button", @"ios-feature-nowplayingbar.add_button"],
        @[@"Queue badge", @"ios-feature-nowplayingbar.queue_badge"],
        @[@"Hold and drag to resize", @"ios-feature-nowplayingbar.hold_and_drag_to_resize"],
        @[@"Video in the mini player", @"ios-feature-nowplaying.video_in_miniplayer"],
        @[@"Cover morph animation", @"ios-feature-nowplaying.bartocoverart_animation_enabled"],
        @[@"Mini player transitions", @"ios-feature-nowplaying.miniplayer_transition_animations"],
    ];
    NSMutableArray<SGModRow *> *flags = [NSMutableArray array];
    for (NSArray<NSString *> *pair in flagRows) [flags addObject:eeveeFlagRow(pair[0], pair[1])];
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset Now Playing Bar", nil, ^{
        eeveeConfirm(@"Reset Now Playing Bar?", @"Its three switches return to EeveeSpotify's defaults; the Spotify flags are cleared too.", @"Reset", ^{
            eeveeWriteJSON(@"eeveeNowPlayingBarOptions", eeveeNPBDefaults());
            eeveeMirrorSet(@"eeveeNowPlayingBarOptions", @"albumTint", YES);
            eeveeMirrorSet(@"eeveeNowPlayingBarOptions", @"roundArtwork", NO);
            eeveeMirrorSet(@"eeveeNowPlayingBarOptions", @"hideConnect", NO);
            NSMutableDictionary *overrides = eeveeFlagOverrides();
            for (NSArray<NSString *> *pair in flagRows) [overrides removeObjectForKey:pair[1]];
            [eeveeStore() setObject:overrides forKey:@"eeveeFlagOverrides"];
            eeveePost();
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Now Playing Bar"
        intro:@"EeveeSpotify's mini player style and the Spotify flags it uses."
        sections:@[
            SGSection(nil, @[tint, round, hide]),
            SGNotedSection(@"Spotify flags", flags, SGRestartNote),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveePlayerPage(void) {
    SGModRow *backdrop = eeveeJSONSwitch(@"Backdrop", @"Show the cover's colour behind the player", @"eeveePlayerOptions", @"backdrop", YES, eeveePlayerDefaults());
    backdrop.symbol = @"photo.fill";
    SGModRow *glass = eeveeJSONSwitch(@"Glass lyrics card", @"Draw the lyrics card in glass", @"eeveePlayerOptions", @"glassLyricsCard", YES, eeveePlayerDefaults());
    glass.symbol = @"quote.bubble.fill";
    SGModRow *hidden = eeveePageRow(@"Hidden parts", @"eye.slash.fill", ^{ return eeveePlayerHiddenPage(); });
    hidden.value = ^NSString *{
        NSDictionary *options = [eeveeJSONValue(@"eeveePlayerOptions") isKindOfClass:NSDictionary.class] ? eeveeJSONValue(@"eeveePlayerOptions") : nil;
        NSArray *parts = [options[@"hidden"] isKindOfClass:NSArray.class] ? options[@"hidden"] : nil;
        return parts.count ? [NSString stringWithFormat:@"%lu hidden", (unsigned long)parts.count] : @"None";
    };
    SGModRow *doubleTap = eeveeJSONMenu(@"Double tap", @"eeveePlayerExtrasOptions", @"doubleTap",
        @[@"Off", @"Seek", @"Skip"], @[@"off", @"seek", @"skip"], @"off", eeveeExtrasDefaults());
    SGModRow *zones = eeveeJSONSwitch(@"Three zones", @"Use left, middle and right tap zones", @"eeveePlayerExtrasOptions", @"threeZones", YES, eeveeExtrasDefaults());
    SGModRow *haptics = eeveeJSONSwitch(@"Haptics", @"Tap feedback on the player", @"eeveePlayerExtrasOptions", @"haptics", NO, eeveeExtrasDefaults());
    SGModRow *newDesign = eeveeJSONSwitch(@"New player design", @"EeveeSpotify's own redesigned player", @"eeveeLiquidGlassOptions", @"newPlayerDesign", NO, eeveeGlassDefaults());
    newDesign.symbol = @"play.circle.fill";
    NSArray<NSArray<NSString *> *> *flagRows = @[
        @[@"Canvas", @"ios-feature-canvas.canvas_enabled"],
        @[@"Sheet-style Now Playing", @"ios-feature-nowplaying.sheet_style_npv"],
        @[@"New header with context menu", @"ios-feature-nowplaying.new_redesign_header_with_context_menu_enabled"],
        @[@"New Now Playing slider", @"ios-feature-encoreexperiments.new_npv_slider_enabled"],
        @[@"Expand sticky header on tap", @"ios-feature-nowplaying.expand_sticky_header_on_tap"],
        @[@"Bottom-sheet queue", @"ios-feature-nowplaying.bottom_sheet_queue_enabled"],
        @[@"Connect bottom sheet", @"ios-feature-nowplaying-elements.enable_connect_bottom_sheet"],
        @[@"Queue flip transition", @"ios-feature-nowplaying.queue_flip_transition_enabled"],
        @[@"Play next in the context menu", @"ios-feature-queue.is_play_next_context_menu_enabled"],
    ];
    NSMutableArray<SGModRow *> *flags = [NSMutableArray array];
    for (NSArray<NSString *> *pair in flagRows) [flags addObject:eeveeFlagRow(pair[0], pair[1])];
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset player", nil, ^{
        eeveeConfirm(@"Reset player options?", @"Backdrop, glass card, hidden parts, gestures and the new design return to their defaults.", @"Reset", ^{
            eeveeWriteJSON(@"eeveePlayerOptions", eeveePlayerDefaults());
            eeveeMirrorSet(@"eeveePlayerOptions", @"backdrop", YES);
            eeveeMirrorSet(@"eeveePlayerOptions", @"glassLyricsCard", YES);
            eeveeWriteJSON(@"eeveePlayerExtrasOptions", eeveeExtrasDefaults());
            eeveeMirrorSet(@"eeveePlayerExtrasOptions", @"threeZones", YES);
            eeveeMirrorSet(@"eeveePlayerExtrasOptions", @"haptics", NO);
            NSMutableDictionary *glassDictionary = eeveeJSONDictionary(@"eeveeLiquidGlassOptions", eeveeGlassDefaults());
            glassDictionary[@"newPlayerDesign"] = @NO;
            eeveeWriteJSON(@"eeveeLiquidGlassOptions", glassDictionary);
            eeveeMirrorSet(@"eeveeLiquidGlassOptions", @"newPlayerDesign", NO);
            for (NSString *part in @[@"lyricsPreview", @"shuffle", @"repeat", @"addTo", @"queue", @"share", @"connect",
                                     @"allCards", @"lyricsCard", @"aboutArtist", @"relatedVideos", @"songDNA", @"liveEvents",
                                     @"exploreArtist", @"releaseCountdown", @"credits", @"merch", @"recommendations"]) {
                eeveeMirrorSet(@"eeveePlayerOptions", [@"hidden." stringByAppendingString:part], NO);
            }
            NSMutableDictionary *overrides = eeveeFlagOverrides();
            for (NSArray<NSString *> *pair in flagRows) [overrides removeObjectForKey:pair[1]];
            [eeveeStore() setObject:overrides forKey:@"eeveeFlagOverrides"];
            eeveePost();
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Player"
        intro:@"EeveeSpotify's player appearance, gestures, hidden controls and the Spotify flags behind it."
        sections:@[
            SGSection(nil, @[backdrop, glass, hidden]),
            SGNotedSection(@"Gestures", @[doubleTap, zones, haptics], nil),
            SGNotedSection(nil, @[newDesign], @"PwEevee's own player redesign is separate and still takes precedence on the screens it covers."),
            SGNotedSection(@"Spotify flags", flags, SGRestartNote),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveePlayerHiddenPage(void) {
    NSArray<NSArray<NSString *> *> *buttons = @[
        @[@"Lyrics preview", @"lyricsPreview", @"quote.bubble"], @[@"Shuffle", @"shuffle", @"shuffle"],
        @[@"Repeat", @"repeat", @"repeat"], @[@"Add to", @"addTo", @"plus.circle"],
        @[@"Queue", @"queue", @"list.bullet"], @[@"Share", @"share", @"square.and.arrow.up"],
        @[@"Connect", @"connect", @"hifispeaker"],
    ];
    NSArray<NSArray<NSString *> *> *cards = @[
        @[@"All cards", @"allCards", @"rectangle.stack"], @[@"Lyrics card", @"lyricsCard", @"quote.bubble"],
        @[@"About the artist", @"aboutArtist", @"person.crop.circle"], @[@"Related videos", @"relatedVideos", @"play.rectangle"],
        @[@"Song DNA", @"songDNA", @"waveform.path.ecg"], @[@"Live events", @"liveEvents", @"calendar"],
        @[@"Explore artist", @"exploreArtist", @"music.mic"], @[@"Release countdown", @"releaseCountdown", @"clock"],
        @[@"Credits", @"credits", @"list.bullet.rectangle"], @[@"Merch", @"merch", @"bag"],
        @[@"Recommendations", @"recommendations", @"sparkles"],
    ];
    NSMutableArray<SGModRow *> *buttonsRows = [NSMutableArray array], *cardRows = [NSMutableArray array];
    for (NSArray<NSString *> *item in buttons) {
        SGModRow *row = eeveeJSONArrayFieldSwitch(item[0], @"eeveePlayerOptions", @"hidden", item[1], nil, eeveePlayerDefaults());
        row.symbol = item[2];
        [buttonsRows addObject:row];
    }
    for (NSArray<NSString *> *item in cards) {
        SGModRow *row = eeveeJSONArrayFieldSwitch(item[0], @"eeveePlayerOptions", @"hidden", item[1], nil, eeveePlayerDefaults());
        row.symbol = item[2];
        [cardRows addObject:row];
    }
    SGModRow *clear = eeveeSymbol(SGActionRow(@"Show every part", nil, ^{
        NSMutableDictionary *dictionary = eeveeJSONDictionary(@"eeveePlayerOptions", eeveePlayerDefaults());
        [dictionary removeObjectForKey:@"hidden"];
        eeveeWriteJSON(@"eeveePlayerOptions", dictionary);
        NSArray *all = [buttons arrayByAddingObjectsFromArray:cards];
        for (NSArray<NSString *> *item in all) eeveeMirrorSet(@"eeveePlayerOptions", [@"hidden." stringByAppendingString:item[1]], NO);
        eeveeRedraw();
    }), @"eye");
    return [[SGModPage alloc] initWithTitle:@"Hidden parts"
        intro:@"The controls and cards EeveeSpotify hides in its player."
        sections:@[
            SGNotedSection(@"Buttons", buttonsRows, nil),
            SGNotedSection(@"Cards", cardRows, SGRestartNote),
            SGSection(nil, @[clear]),
        ] footer:nil];
}

static UIViewController *eeveePlaylistPage(void) {
    SGModRow *cover = eeveeJSONSwitch(@"Full cover", @"Use the playlist cover as the page background", @"eeveePlaylistOptions", @"fullCover", NO, eeveePlaylistDefaults());
    cover.symbol = @"photo.fill";
    SGModRow *dividers = eeveeJSONSwitch(@"Dividers", @"Draw lines between tracks", @"eeveePlaylistOptions", @"dividers", NO, eeveePlaylistDefaults());
    dividers.symbol = @"line.3.horizontal";
    SGModRow *find = eeveeJSONSwitch(@"Hide Find", @"Remove the Find button", @"eeveePlaylistOptions", @"hideFind", NO, eeveePlaylistDefaults());
    find.symbol = @"magnifyingglass";
    NSArray<NSArray<NSString *> *> *parts = @[
        @[@"Description", @"description", @"text.alignleft"], @[@"Creator", @"creator", @"person.crop.circle"],
        @[@"Metadata", @"metadata", @"clock"], @[@"Pills", @"pills", @"capsule"],
    ];
    NSMutableArray<SGModRow *> *hidden = [NSMutableArray array];
    for (NSArray<NSString *> *part in parts) {
        SGModRow *row = eeveeJSONArrayFieldSwitch(part[0], @"eeveePlaylistOptions", @"hidden", part[1], nil, eeveePlaylistDefaults());
        row.symbol = part[2];
        [hidden addObject:row];
    }
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset playlist page", nil, ^{
        eeveeWriteJSON(@"eeveePlaylistOptions", eeveePlaylistDefaults());
        eeveeMirrorSet(@"eeveePlaylistOptions", @"fullCover", NO);
        eeveeMirrorSet(@"eeveePlaylistOptions", @"dividers", NO);
        eeveeMirrorSet(@"eeveePlaylistOptions", @"hideFind", NO);
        for (NSString *part in @[@"description", @"creator", @"metadata", @"pills"]) eeveeMirrorSet(@"eeveePlaylistOptions", [@"hidden." stringByAppendingString:part], NO);
        eeveeRedraw();
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Playlist"
        intro:@"EeveeSpotify's playlist page style."
        sections:@[
            SGNotedSection(nil, @[cover, dividers, find], nil),
            SGNotedSection(@"Hidden parts", hidden, SGRestartNote),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveeArtistPage(void) {
    NSArray<NSArray<NSString *> *> *parts = @[
        @[@"Verified badge", @"verified", @"checkmark.seal"], @[@"Monthly listeners", @"listeners", @"person.2"],
        @[@"Tabs", @"tabs", @"rectangle.split.3x1"],
    ];
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (NSArray<NSString *> *part in parts) {
        SGModRow *row = eeveeJSONArraySwitch(part[0], nil, @"eeveeArtistHidden", part[1], nil);
        row.symbol = part[2];
        [rows addObject:row];
    }
    SGModRow *clear = eeveeSymbol(SGActionRow(@"Show every part", nil, ^{
        eeveeWriteJSON(@"eeveeArtistHidden", @[]);
        for (NSString *part in @[@"verified", @"listeners", @"tabs"]) eeveeMirrorSet(@"eeveeArtistHidden", part, NO);
        eeveeRedraw();
    }), @"eye");
    return [[SGModPage alloc] initWithTitle:@"Artist"
        intro:@"The parts of an artist page EeveeSpotify hides."
        sections:@[SGNotedSection(@"Hidden parts", rows, SGRestartNote), SGSection(nil, @[clear])] footer:nil];
}

static UIViewController *eeveeHomePage(void) {
    NSArray<NSArray<NSString *> *> *parts = @[
        @[@"Shortcuts", @"shortcuts", @"square.grid.2x2"], @[@"Promos", @"promos", @"megaphone"],
        @[@"Previews", @"previews", @"play.square.stack"], @[@"DJ", @"dj", @"waveform"],
        @[@"Pills", @"pills", @"rectangle.3.group"],
    ];
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (NSArray<NSString *> *part in parts) {
        SGModRow *row = eeveeJSONArraySwitch(part[0], nil, @"eeveeHomeHidden", part[1], nil);
        row.symbol = part[2];
        [rows addObject:row];
    }
    // Episode carousels is a plain Bool, not a group.
    SGModRow *episodes = eeveeSwitch(@"eeveeHomeEpisodeCarouselsHidden", @"Episode carousels", @"Hide podcast episode carousels", NO);
    episodes.symbol = @"mic.fill";
    SGModRow *unwanted = eeveeSwitch(@"eeveeHomeRecommendationsHidden", @"Unwanted shelves", @"Hide recommended shelves", NO);
    unwanted.symbol = @"rectangle.stack.badge.minus";
    SGModRow *titles = SGStatActionRow(@"Hidden shelf titles", @"Comma-separated names", ^NSString *{
        id read = eeveeJSONValue(@"eeveeHomeHiddenShelfTitles");
        NSArray *values = [read isKindOfClass:NSArray.class] ? read : eeveeDefaultHiddenShelfTitles();
        return [NSString stringWithFormat:@"%lu", (unsigned long)values.count];
    }, ^{
        id read = eeveeJSONValue(@"eeveeHomeHiddenShelfTitles");
        NSArray *values = [read isKindOfClass:NSArray.class] ? read : eeveeDefaultHiddenShelfTitles();
        NSString *current = [values componentsJoinedByString:@", "];
        eeveePrompt(@"Hidden shelf titles", @"Separate names with commas.", current, @"Made For You, Recently played", UIKeyboardTypeDefault, ^(NSString *text) {
            NSMutableArray *titles = [NSMutableArray array];
            for (NSString *part in [text componentsSeparatedByString:@","]) {
                NSString *trimmed = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                if (trimmed.length) [titles addObject:trimmed];
            }
            eeveeWriteJSON(@"eeveeHomeHiddenShelfTitles", titles);
        });
    });
    titles.symbol = @"list.bullet";
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset Home", nil, ^{
        eeveeWriteJSON(@"eeveeHomeHidden", @[]);
        [eeveeStore() removeObjectForKey:@"eeveeHomeHiddenShelfTitles"];
        [eeveeStore() setBool:NO forKey:@"eeveeHomeEpisodeCarouselsHidden"];
        [eeveeStore() setBool:NO forKey:@"eeveeHomeRecommendationsHidden"];
        for (NSString *part in @[@"shortcuts", @"promos", @"previews", @"dj", @"pills"]) eeveeMirrorSet(@"eeveeHomeHidden", part, NO);
        eeveePost();
        eeveeRedraw();
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Home"
        intro:@"EeveeSpotify's Home declutter switches."
        sections:@[
            SGNotedSection(@"Hidden sections", rows, SGRestartNote),
            SGNotedSection(nil, @[episodes, unwanted, titles], nil),
            SGSection(nil, @[reset]),
        ] footer:nil];
}


static UIViewController *eeveeCustomizationPage(void) {
    SGModRow *original = eeveeJSONSwitch(@"Original colours", @"Let the custom lyrics view use the artwork's colours", @"lyricsColors", @"displayOriginalColors", YES, eeveeLyricsColorsDefaults());
    original.symbol = @"paintpalette.fill";
    original.visible = ^BOOL { return eeveeLyricsSource() != 4; };
    SGModRow *staticColor = eeveeJSONSwitch(@"Static colour", @"Use one colour for the lyrics background", @"lyricsColors", @"useStaticColor", NO, eeveeLyricsColorsDefaults());
    staticColor.visible = original.visible;
    SGModRow *hex = SGStatActionRow(@"Static colour hex", nil, ^NSString *{
        id dictionary = eeveeJSONValue(@"lyricsColors");
        id value = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"staticColor"] : nil;
        return [value isKindOfClass:NSString.class] && [value length] ? value : @"Automatic";
    }, ^{
        eeveePrompt(@"Static colour", @"Use #RRGGBB.", @"#121212", @"#121212", UIKeyboardTypeASCIICapable, ^(NSString *text) {
            if (eeveeRGBFromHex(text) < 0) return;
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"lyricsColors", eeveeLyricsColorsDefaults());
            dictionary[@"staticColor"] = text;
            eeveeWriteJSON(@"lyricsColors", dictionary);
        });
    });
    hex.visible = ^BOOL {
        id dictionary = eeveeJSONValue(@"lyricsColors");
        return eeveeLyricsSource() != 4 && [dictionary isKindOfClass:NSDictionary.class] && eeveeBoolObject(dictionary[@"useStaticColor"], NO);
    };
    SGModRow *factor = SGSliderRow(@"Colour normalisation", @"How strongly the artwork colours are used", 0.2, 0.8, 0.1,
        ^double {
            id dictionary = eeveeJSONValue(@"lyricsColors");
            id value = [dictionary isKindOfClass:NSDictionary.class] ? dictionary[@"normalizationFactor"] : nil;
            return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0.5;
        }, ^(double value) {
            NSMutableDictionary *dictionary = eeveeJSONDictionary(@"lyricsColors", eeveeLyricsColorsDefaults());
            dictionary[@"normalizationFactor"] = @(value);
            eeveeWriteJSON(@"lyricsColors", dictionary);
        }, ^NSString *(double value) { return [NSString stringWithFormat:@"%.1f", value]; });
    factor.visible = ^BOOL {
        id dictionary = eeveeJSONValue(@"lyricsColors");
        return eeveeLyricsSource() != 4 && [dictionary isKindOfClass:NSDictionary.class] && !eeveeBoolObject(dictionary[@"useStaticColor"], NO);
    };
    SGModRow *dark = eeveeSwitch(@"darkPopUps", @"Dark pop-ups", @"Draw EeveeSpotify's alerts in the dark theme", YES);
    dark.symbol = @"moon.fill";
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset colours", nil, ^{
        eeveeWriteJSON(@"lyricsColors", eeveeLyricsColorsDefaults());
        eeveeMirrorSet(@"lyricsColors", @"displayOriginalColors", YES);
        eeveeMirrorSet(@"lyricsColors", @"useStaticColor", NO);
        eeveeRedraw();
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Customization"
        intro:@"The custom lyrics view's colours and EeveeSpotify's pop-ups."
        sections:@[
            SGNotedSection(@"Lyrics colours", @[original, staticColor, hex, factor], @"These are used only while EeveeSpotify replaces Spotify's lyrics."),
            SGSection(nil, @[dark]),
            SGSection(nil, @[reset]),
        ] footer:nil];
}

static UIViewController *eeveeFeaturesPage(void) {
    NSArray<NSArray<NSString *> *> *playback = @[@[@"Trim silence", @"ios-playbackcontrol-playbackspeed-impl.enable_trim_silence"]];
    NSArray<NSArray<NSString *> *> *library = @[
        @[@"Recents", @"ios-feature-yourlibaryx.recents_enabled"],
        @[@"Recents sort order", @"ios-feature-yourlibaryx.recents_sort_order_enabled"],
        @[@"Sort playlists by recently updated", @"ios-feature-yourlibaryx.recently_updated_playlists_sort_enabled"],
        @[@"Sort artists by recently updated", @"ios-feature-yourlibaryx.recently_updated_artists_sort_enabled"],
        @[@"Denser rows", @"ios-feature-yourlibaryx.denser_rows_enabled"],
        @[@"Library settings", @"ios-feature-yourlibaryx.library_settings_enabled"],
        @[@"Your Library Pro", @"ios-feature-yourlibaryx.your_library_pro_enabled"],
        @[@"Shake to shuffle", @"ios-feature-yourlibaryx.shake_to_random_enabled"],
    ];
    NSArray<NSArray<NSString *> *> *lock = @[
        @[@"Like and dislike buttons", @"ios-feature-lockscreen.like_dislike_enabled"],
        @[@"Skip button on podcasts", @"ios-feature-lockscreen.skip_button_on_podcasts"],
        @[@"Chapter skip controls", @"ios-feature-lockscreen.enable_chapter_skip_controls"],
        @[@"Animated artwork", @"ios-feature-lockscreen.animated_artwork_enabled"],
    ];
    NSArray<NSArray<NSString *> *> *sleep = @[
        @[@"Fade out", @"ios-feature-sleeptimer.enable_fade_out"],
        @[@"One minute option", @"ios-feature-sleeptimer.enable_one_minute_option"],
    ];
    NSArray<NSArray<NSString *> *> *home = @[
        @[@"DJ button", @"ios-home-evopage-impl.idj_show_dj_button"],
        @[@"DJ beta badge", @"ios-home-evopage-impl.dj_mdc_beta_badge_enabled"],
    ];
    NSArray<NSArray<NSString *> *> *other = @[@[@"Local files", @"ios-feature-localfiles.documents_enabled"]];
    NSMutableArray<SGModRow *> *playbackRows = [NSMutableArray array], *libraryRows = [NSMutableArray array], *lockRows = [NSMutableArray array],
        *sleepRows = [NSMutableArray array], *homeRows = [NSMutableArray array], *otherRows = [NSMutableArray array];
    for (NSArray<NSString *> *pair in playback) [playbackRows addObject:eeveeFlagRow(pair[0], pair[1])];
    for (NSArray<NSString *> *pair in library) [libraryRows addObject:eeveeFlagRow(pair[0], pair[1])];
    for (NSArray<NSString *> *pair in lock) [lockRows addObject:eeveeFlagRow(pair[0], pair[1])];
    for (NSArray<NSString *> *pair in sleep) [sleepRows addObject:eeveeFlagRow(pair[0], pair[1])];
    for (NSArray<NSString *> *pair in home) [homeRows addObject:eeveeFlagRow(pair[0], pair[1])];
    for (NSArray<NSString *> *pair in other) [otherRows addObject:eeveeFlagRow(pair[0], pair[1])];
    SGModRow *hideJam = eeveeSwitch(@"eeveeHideJam", @"Hide Jam", @"Remove Spotify's Jam entry points", NO);
    hideJam.symbol = @"person.2.slash";
    SGModRow *reset = eeveeSymbol(SGActionRow(@"Reset Spotify Features", nil, ^{
        eeveeConfirm(@"Reset Spotify Features?", @"Every flag on this page returns to Automatic, and Hide Jam turns off.", @"Reset", ^{
            NSMutableDictionary *overrides = eeveeFlagOverrides();
            NSArray<NSArray<NSArray<NSString *> *> *> *groups = @[playback, library, lock, sleep, home, other];
            for (NSArray<NSArray<NSString *> *> *group in groups) for (NSArray<NSString *> *pair in group) [overrides removeObjectForKey:pair[1]];
            [eeveeStore() setObject:overrides forKey:@"eeveeFlagOverrides"];
            [eeveeStore() setBool:NO forKey:@"eeveeHideJam"];
            eeveePost();
            eeveeRedraw();
        });
    }), @"arrow.counterclockwise");
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Spotify Features"
        intro:@"EeveeSpotify's forced Spotify features, written to the same eeveeFlagOverrides dictionary. Automatic leaves the app's own value."
        sections:@[
            SGNotedSection(@"Playback", playbackRows, SGRestartNote),
            SGNotedSection(@"Library", libraryRows, nil),
            SGNotedSection(@"Lock screen", lockRows, nil),
            SGNotedSection(@"Sleep timer", sleepRows, nil),
            SGNotedSection(@"Home", homeRows, nil),
            SGNotedSection(@"Other", otherRows, nil),
            SGSection(nil, @[hideJam]),
            SGSection(nil, @[reset]),
        ] footer:nil];
}


static UIViewController *eeveeExperimentsPage(void) {
    SGModRow *live = eeveeJSONSwitch(@"LiveContainer sharing", @"Share Spotify's data with a LiveContainer copy", @"experimentsOptions", @"liveContainerSharing", YES, eeveeExperimentsDefaults());
    live.symbol = @"shippingbox.fill";
    SGModRow *instagram = eeveeJSONSwitch(@"Instagram share destination", @"Add Instagram to the share sheet", @"experimentsOptions", @"showInstagramDestination", NO, eeveeExperimentsDefaults());
    instagram.symbol = @"camera.fill";
    return [[SGModPage alloc] initWithTitle:@"Experiments"
        intro:@"EeveeSpotify's experimental switches."
        sections:@[SGNotedSection(nil, @[live, instagram], SGRestartNote)] footer:nil];
}

static UIViewController *eeveeMiscellaneousPage(void) {
    SGModRow *telemetry = eeveeSwitch(@"eeveeBlockTelemetry", @"Block telemetry", @"Stop Spotify's analytics", YES);
    telemetry.symbol = @"hand.raised";
    SGModRow *ratings = eeveeSwitch(@"eeveeBlockRatingPrompts", @"Block rating prompts", @"No App Store review pop-ups", YES);
    ratings.symbol = @"star.slash";
    SGModRow *share = eeveeSwitch(@"cleanShareLinks", @"Clean shared links", @"Strip tracking parameters from links", YES);
    share.symbol = @"link";
    SGModRow *restart = eeveeSymbol(SGActionRow(@"Restart Spotify", @"Apply telemetry, ratings and download changes", ^{ SGRestartSpotify(); }), @"arrow.clockwise");
    restart.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Miscellaneous"
        intro:@"Privacy and share links from EeveeSpotify. Local playlist downloads live in PwEevee’s Downloads page."
        sections:@[SGNotedSection(nil, @[telemetry, ratings, share], nil), SGSection(nil, @[restart])] footer:nil];
}

static void eeveeExportLog(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"eeveespotify_debug.log"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        eeveeTell(@"No debug log", @"Turn on Debug logging, reproduce the problem, then export again.");
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:path]] applicationActivities:nil];
    UIViewController *host = SGTopController();
    UIPopoverPresentationController *popover = share.popoverPresentationController;
    if (popover) {
        popover.sourceView = host.view;
        popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
    }
    [host presentViewController:share animated:YES completion:nil];
}

static void eeveeClearLog(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"eeveespotify_debug.log"];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    eeveeTell(@"Debug log cleared", @"The next log starts with the next launch.");
}

static UIViewController *eeveeTroubleshootingPage(void) {
    SGModRow *debug = eeveeSwitch(@"debugLoggingEnabled", @"Debug logging", @"Write EeveeSpotify's debug log", NO);
    debug.symbol = @"ladybug";
    SGModRow *export = eeveeSymbol(SGActionRow(@"Export debug log", @"Share the log file", ^{ eeveeExportLog(); }), @"square.and.arrow.up");
    SGModRow *clear = eeveeSymbol(SGActionRow(@"Clear debug log", nil, ^{ eeveeClearLog(); }), @"trash");
    clear.color = SGRed();
    SGModRow *issues = eeveeSymbol(SGActionRow(@"Common Issues", @"The known playback, login and lyrics problems", ^{
        SGOpenURL(@"https://github.com/jaydenjcpy/EeveeSpotifyReincarnated/blob/Master/common_issues.md");
    }), @"questionmark.circle");
    return [[SGModPage alloc] initWithTitle:@"Troubleshooting"
        intro:@"EeveeSpotify's debug log and common-issues guide."
        sections:@[SGSection(nil, @[debug, export, clear, issues])] footer:nil];
}


UIViewController *SGEeveeSettingsPage(void) {
    if (!SGEeveeSpotifyPresent()) {
        SGModRow *missing = SGWarningRow(@"EeveeSpotify is not in this build", @"Install a PwEevee IPA with EeveeSpotify inside", ^{
            SGOpenURL(@"https://github.com/codeboy2012/PwEevee/releases");
        });
        return [[SGModPage alloc] initWithTitle:@"EeveeSpotify"
            intro:@"PwEevee builds bundle EeveeSpotify. This copy does not have it, so there is nothing here to set."
            sections:@[SGSection(nil, @[missing])] footer:nil];
    }

    SGModRow *build = SGStatRow(@"EeveeSpotify", ^{ return eeveeVersion(); });
    build.symbol = @"hare";
    SGModRow *owner = SGStatRow(@"Settings owner", ^{ return @"PwEevee"; });
    owner.symbol = @"checkmark.seal";
    NSMutableArray<SGModRow *> *listening = [NSMutableArray arrayWithObjects:
        eeveePageRow(@"Patching", @"hammer.fill", ^{ return eeveePatchingPage(); }),
        eeveePageRow(@"Lyrics", @"quote.bubble.fill", ^{ return eeveeLyricsPage(); }),
        eeveePageRow(@"SponsorBlock", @"forward.end.fill", ^{ return eeveeSponsorPage(); }), nil];
    NSMutableArray<SGModRow *> *looks = [NSMutableArray arrayWithObjects:
        eeveePageRow(@"Appearance", @"drop.fill", ^{ return eeveeAppearancePage(); }),
        eeveePageRow(@"Customization", @"paintpalette.fill", ^{ return eeveeCustomizationPage(); }), nil];

    NSMutableArray<SGModRow *> *advanced = [NSMutableArray arrayWithObjects:
        eeveePageRow(@"Spotify Features", @"switch.2", ^{ return eeveeFeaturesPage(); }),
        eeveePageRow(@"Experiments", @"sparkle", ^{ return eeveeExperimentsPage(); }),
        eeveePageRow(@"Miscellaneous", @"ellipsis.circle.fill", ^{ return eeveeMiscellaneousPage(); }), nil];

    SGModRow *troubleshooting = eeveePageRow(@"Troubleshooting", @"ladybug", ^{ return eeveeTroubleshootingPage(); });
    SGModRow *donate = eeveeSymbol(SGLinkRow(@"Support EeveeSpotify", @"The mod's own donation page", @"https://sideloadlabs.github.io/donate/"), @"cup.and.saucer.fill");


    return [[SGModPage alloc] initWithTitle:@"EeveeSpotify"
        intro:@"EeveeSpotify is part of PwEevee, not a second mod. This page is the only place its remaining settings live; its own Settings tab is removed."
        sections:@[
            SGNotedSection(@"EeveeSpotify", @[build, owner], @"PwEevee owns AMOLED, the app icon and the tab bar; EeveeSpotify owns its premium patch, lyrics, SponsorBlock and its remaining appearance pages."),
            SGNotedSection(@"Listening", listening, nil),
            SGNotedSection(@"Looks", looks, nil),
            SGNotedSection(@"Advanced", advanced, nil),
            SGSection(nil, @[troubleshooting]),
            SGSection(nil, @[donate]),
        ] footer:@"PwEevee · EeveeSpotify settings. No account password or token is stored here; every switch is a preference on this iPhone."];
}

#pragma mark - removing EeveeSpotify's settings entry

// EeveeSpotify injects its inline row as a tagged button in the settings collection and a gear as a tagged
// navigation item. The tags are its published implementation details (1338 and 1337); nothing else in this
// app uses them, so hiding only those leaves PwEevee's row and every Spotify item intact.
static void eeveeHideInlineRow(UIView *row) {
    UIView *parent = row.superview;
    static char adjustedKey;
    BOOL adjusted = [objc_getAssociatedObject(row, &adjustedKey) boolValue];
    // Keep the tagged view in place but hidden: EeveeSpotify only re-adds the row when no view with this tag
    // exists, so hiding it is what keeps the settings entry gone across layouts instead of flickering back.
    row.hidden = YES;
    row.userInteractionEnabled = NO;
    row.accessibilityElementsHidden = YES;
    row.frame = CGRectMake(row.frame.origin.x, row.frame.origin.y, row.frame.size.width, 0);
    if (!adjusted && [parent isKindOfClass:UIScrollView.class]) {
        UIScrollView *scroll = (UIScrollView *)parent;
        CGFloat height = 68;   // eeveeInlineRowHeight in EeveeSpotify
        UIEdgeInsets inset = scroll.contentInset;
        UIEdgeInsets indicator = scroll.verticalScrollIndicatorInsets;
        CGFloat oldTop = inset.top;
        inset.top = MAX(0, inset.top - height);
        indicator.top = MAX(0, indicator.top - height);
        scroll.contentInset = inset;
        scroll.verticalScrollIndicatorInsets = indicator;
        // EeveeSpotify parks the list at -inset.top after adding its row; follow the inset back, but only
        // when the list is still at that parked position, so a reader's scroll is not moved.
        if (scroll.contentOffset.y <= -oldTop + 0.5)
            scroll.contentOffset = CGPointMake(scroll.contentOffset.x, -inset.top);
        objc_setAssociatedObject(row, &adjustedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void eeveeHideInlineRows(UIView *root) {
    for (UIView *sub in root.subviews) {
        if (sub.tag == 1338) eeveeHideInlineRow(sub);
        eeveeHideInlineRows(sub);
    }
}

void SGEeveeRemoveSettingsRow(UIView *root) {
    if (root) eeveeHideInlineRows(root);
}

static void eeveeRemoveTaggedItems(UINavigationItem *item) {
    if (!item) return;
    NSMutableArray<UIBarButtonItem *> *right = [item.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    for (UIBarButtonItem *button in right) {
        if (button.tag != 1337) continue;
        // Keep the tagged item so EeveeSpotify's own injector sees it and does not add the gear again, but
        // make it an empty, disabled slot rather than removing the tag.
        button.customView.hidden = YES;
        button.customView = nil;
        button.image = nil;
        button.title = @"";
        button.width = 0;
        button.enabled = NO;
    }
    NSMutableArray<UIBarButtonItem *> *left = [item.leftBarButtonItems mutableCopy] ?: [NSMutableArray array];
    for (UIBarButtonItem *button in left) {
        if (button.tag != 1337) continue;
        button.customView.hidden = YES;
        button.customView = nil;
        button.image = nil;
        button.title = @"";
        button.width = 0;
        button.enabled = NO;
    }
}

void SGEeveeRemoveSettingsEntry(UIViewController *page) {
    if (!page) return;
    SGEeveeRemoveSettingsRow(page.view);
    eeveeRemoveTaggedItems(page.navigationItem);
}

#pragma mark - taking over

// AMOLED and the app icon are owned by PwEevee now, so EeveeSpotify's copies stay off on every launch and
// the two cannot disagree. The local playlist download and the privacy switches are EeveeSpotify's own
// keys, so they are left exactly as the person sets them in PwEevee's pages.
void SGEeveeYieldOnce(void) {
    if (!SGEeveeSpotifyPresent()) return;
    static NSString *const yielded[][2] = {
        {@"eeveeAmoled", @"Appearance"},
    };
    static NSNumber *const off[] = {@NO};
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    BOOL moved = NO;
    for (size_t i = 0; i < sizeof yielded / sizeof *yielded; i++) {
        id current = [store objectForKey:yielded[i][0]];
        if (current && [current isEqual:off[i]]) continue;
        [store setObject:off[i] forKey:yielded[i][0]];
        SGLog(@"eevee: %@ off, PwEevee's %@ decides", yielded[i][0], yielded[i][1]);
        moved = YES;
    }
    // PwEevee's App icon page owns the icon.
    if ([store objectForKey:@"EeveeSelectedAppIconName"])
        [store removeObjectForKey:@"EeveeSelectedAppIconName"];
    if (moved) SGLog(@"eevee: settings ownership refreshed");
}
