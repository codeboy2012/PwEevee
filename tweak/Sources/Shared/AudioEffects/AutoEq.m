// AutoEq's headphone corrections, read straight from its public repository: github.com/jaakkopasanen/AutoEq,
// MIT License, Copyright (c) 2018-2022 Jaakko Pasanen. Nothing of it ships in the mod; results/INDEX.md and
// the chosen headphone's GraphicEQ file are downloaded when asked for.
//
// INDEX.md, as of October 2026, is a heading and a note, then one line per result:
//     - [1MORE Quad Driver](./crinacle/711%20in-ear/1MORE%20Quad%20Driver) by crinacle on 711
// and the folder holds "<folder's last part> GraphicEQ.txt", one "GraphicEQ: 20 -0.2; 21 -0.2; ..." line.
// The file is named after the folder, not the name in brackets: the name can carry a target the folder
// does not.
#import "Core/SGLog.h"
#import "AudioEffects.h"
#import "AudioEffectsPresets.h"
#import "SGDSPFilters.h"

// raw.githubusercontent.com answers the index and the correction files, but it is not reachable from
// every network. jsDelivr serves the same repository through its own CDN. Both are asked at once and
// the first answer wins, so a blocked GitHub neither fails the page nor costs a timeout before the mirror.
static NSArray<NSString *> *resultRoots(void) {
    static NSArray<NSString *> *roots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        roots = @[
            @"https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results/",
            @"https://cdn.jsdelivr.net/gh/jaakkopasanen/AutoEq@master/results/",
        ];
    });
    return roots;
}

static NSArray<NSURL *> *urlsFor(NSString *relative) {
    if (!relative.length) return @[];
    NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:resultRoots().count];
    for (NSString *root in resultRoots()) {
        NSURL *url = [NSURL URLWithString:[root stringByAppendingString:relative]];
        if (url) [urls addObject:url];
    }
    return urls;
}

static const NSTimeInterval kIndexLife = 30 * 24 * 3600;

@implementation SGAutoEqHeadphone
@end

NSArray<SGAutoEqHeadphone *> *SGAutoEqParseIndex(NSString *markdown) {
    NSMutableArray<SGAutoEqHeadphone *> *headphones = [NSMutableArray array];
    [markdown enumerateLinesUsingBlock:^(NSString *line, BOOL *stop) {
        if (![line hasPrefix:@"- ["]) return;
        // The last "](./" and the last ") by ": names hold brackets and folders parentheses.
        NSRange link = [line rangeOfString:@"](./" options:NSBackwardsSearch];
        NSRange by = [line rangeOfString:@") by " options:NSBackwardsSearch];
        if (link.location == NSNotFound || by.location == NSNotFound || by.location <= NSMaxRange(link)) return;
        SGAutoEqHeadphone *headphone = [SGAutoEqHeadphone new];
        headphone.name = [line substringWithRange:NSMakeRange(3, link.location - 3)];
        headphone.path = [line substringWithRange:NSMakeRange(NSMaxRange(link), by.location - NSMaxRange(link))];
        headphone.source = [line substringFromIndex:NSMaxRange(by)];
        if (headphone.name.length && headphone.path.length) [headphones addObject:headphone];
    }];
    return headphones;
}

// Decoded and encoded again: INDEX.md leaves some characters raw ("$", "&", parentheses) that a URL may not.
static NSArray<NSURL *> *graphicEqURLs(NSString *path) {
    NSString *folder = path.stringByRemovingPercentEncoding ?: path;
    NSString *file = [NSString stringWithFormat:@"%@/%@ GraphicEQ.txt", folder, folder.lastPathComponent];
    NSString *encoded = [file stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    return urlsFor(encoded);
}

NSURL *SGAutoEqGraphicEqURL(NSString *path) {
    return graphicEqURLs(path).firstObject;
}

NSString *SGAutoEqNameOf(NSString *path) {
    NSString *folder = path.stringByRemovingPercentEncoding ?: path;
    return folder.lastPathComponent;
}

NSArray<SGAutoEqHeadphone *> *SGAutoEqSearch(NSArray<SGAutoEqHeadphone *> *all, NSString *query) {
    NSStringCompareOptions loose = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    NSArray<NSString *> *words = [query componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    words = [words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    if (!words.count) return all;
    NSMutableArray<SGAutoEqHeadphone *> *found = [NSMutableArray array];
    for (SGAutoEqHeadphone *headphone in all) {
        NSString *text = [NSString stringWithFormat:@"%@ %@", headphone.name, headphone.source];
        BOOL match = YES;
        for (NSString *word in words) match = match && [text rangeOfString:word options:loose].location != NSNotFound;
        if (match) [found addObject:headphone];
    }
    return found;
}

#pragma mark - downloads

static NSURL *cachedIndex(void) {
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder = [[caches URLByAppendingPathComponent:@"spoti.pw" isDirectory:YES] URLByAppendingPathComponent:@"AutoEq" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    return [folder URLByAppendingPathComponent:@"INDEX.md"];
}

// Both sources start together: a blocked GitHub no longer costs a full timeout before jsDelivr is even
// asked, and the first 200 answer wins. The slower task is canceled. `done` on URLSession's queue, once.
static void fetchText(NSArray<NSURL *> *urls, void (^done)(NSString *text, NSString *error)) {
    if (!urls.count) {
        done(nil, @"AutoEq has no source to ask.");
        return;
    }
    NSMutableArray<NSURLSessionDataTask *> *tasks = [NSMutableArray arrayWithCapacity:urls.count];
    NSObject *lock = [NSObject new];
    __block BOOL finished = NO;
    __block NSUInteger pending = urls.count;
    __block NSString *lastWhy = nil;
    for (NSURL *url in urls) {
        NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
        NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
            NSString *text = status == 200 && data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
            NSString *why = text ? nil : error ? error.localizedDescription : [NSString stringWithFormat:@"the server answered %ld", (long)status];
            BOOL success = text != nil;
            BOOL report = NO;
            @synchronized (lock) {
                if (finished) return;
                if (success) {
                    finished = YES;
                    report = YES;
                } else {
                    if (why) lastWhy = why;
                    if (--pending == 0) {
                        finished = YES;
                        report = YES;
                    }
                }
            }
            if (!report) {
                if (why) SGLog(@"autoeq: %@ failed (%@)", url.host ?: url.path, why);
                return;
            }
            if (success) {
                for (NSURLSessionDataTask *other in tasks) [other cancel];
                done(text, nil);
            } else {
                NSString *message = lastWhy.length ? [NSString stringWithFormat:@"AutoEq did not answer from GitHub or its mirror (%@).", lastWhy]
                                                    : @"AutoEq did not answer from GitHub or its mirror.";
                done(nil, message);
            }
        }];
        if (task) [tasks addObject:task];
    }
    // If a hook refused every task, there is nothing to wait for. A refused one among the rest is
    // treated as an answer that never came, so the surviving task still decides the result.
    if (!tasks.count) {
        done(nil, @"AutoEq's download could not be started.");
        return;
    }
    pending = tasks.count;
    for (NSURLSessionDataTask *task in tasks) [task resume];
}

// EeveeSpotify downloads a headphone's parametric correction, not its GraphicEQ: the same index, but the
// "<folder> ParametricEQ.txt" file. Its own equalizer stores these filters per audio output.
static NSArray<NSURL *> *parametricEqURLs(NSString *path) {
    NSString *folder = path.stringByRemovingPercentEncoding ?: path;
    NSString *file = [NSString stringWithFormat:@"%@/%@ ParametricEQ.txt", folder, folder.lastPathComponent];
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/"];
    NSString *encoded = [file stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    return urlsFor(encoded);
}

NSArray<NSDictionary<NSString *, id> *> *SGAutoEqParseParametric(NSString *text) {
    static NSRegularExpression *expression;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        expression = [NSRegularExpression regularExpressionWithPattern:@"^Filter\\s+\\d+:\\s+ON\\s+([A-Z]+)\\s+Fc\\s+([0-9.]+)\\s*Hz\\s+Gain\\s+(-?[0-9.]+)\\s*dB\\s+Q\\s+([0-9.]+)"
            options:NSRegularExpressionAnchorsMatchLines error:NULL];
    });
    if (!expression || !text.length) return nil;
    NSMutableArray<NSDictionary<NSString *, id> *> *filters = [NSMutableArray array];
    __block BOOL unknown = NO;
    [expression enumerateMatchesInString:text options:0 range:NSMakeRange(0, text.length) usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        if (!match) return;
        NSString *(^field)(NSInteger) = ^NSString *(NSInteger index) {
            NSRange range = [match rangeAtIndex:index];
            return range.location == NSNotFound ? @"" : [text substringWithRange:range];
        };
        NSString *kind = field(1);
        NSString *mapped = [kind isEqualToString:@"PK"] ? @"peak"
                        : [kind isEqualToString:@"LSC"] ? @"lowShelf"
                        : [kind isEqualToString:@"HSC"] ? @"highShelf" : nil;
        double frequency = field(2).doubleValue, gain = field(3).doubleValue, q = field(4).doubleValue;
        if (!mapped || frequency <= 0 || q <= 0) { unknown = YES; return; }
        [filters addObject:@{@"kind": mapped, @"frequency": @(frequency), @"gain": @(gain), @"q": @(q)}];
    }];
    NSUInteger enabled = 0;
    for (NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if ([line rangeOfString:@"^Filter\\s+\\d+:\\s+ON\\b" options:NSRegularExpressionSearch].location != NSNotFound) enabled++;
    }
    if (unknown || !filters.count || filters.count != enabled) return nil;
    return filters;
}

void SGAutoEqLoadParametric(SGAutoEqHeadphone *headphone, void (^done)(NSArray<NSDictionary<NSString *, id> *> *, NSString *)) {
    if (!headphone.path.length) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, @"AutoEq has no correction file for that headphone."); });
        return;
    }
    NSArray<NSURL *> *urls = parametricEqURLs(headphone.path);
    if (!urls.count) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil, @"AutoEq has no source to ask."); });
        return;
    }
    fetchText(urls, ^(NSString *text, NSString *error) {
        NSArray<NSDictionary<NSString *, id> *> *filters = SGAutoEqParseParametric(text);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (filters.count) done(filters, nil);
            else done(nil, error.length ? error : @"AutoEq's correction has no filters this build can read.");
        });
    });
}

void SGAutoEqLoadIndex(BOOL refresh, void (^done)(NSArray<SGAutoEqHeadphone *> *, NSString *)) {
    NSURL *cache = cachedIndex();
    NSDate *saved = [NSFileManager.defaultManager attributesOfItemAtPath:cache.path error:nil].fileModificationDate;
    void (^fromCache)(NSString *) = ^(NSString *why) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *text = [NSString stringWithContentsOfURL:cache encoding:NSUTF8StringEncoding error:nil];
            NSArray<SGAutoEqHeadphone *> *headphones = text ? SGAutoEqParseIndex(text) : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                // A failed refresh still says so over the saved list.
                done(headphones.count ? headphones : nil, why ?: (headphones.count ? nil : @"The saved list could not be read"));
            });
        });
    };
    if (saved && !refresh && -saved.timeIntervalSinceNow < kIndexLife) {
        fromCache(nil);
        return;
    }
    // Its 8850 lines are read and saved off the main thread, which has only the answer.
    fetchText(urlsFor(@"INDEX.md"), ^(NSString *text, NSString *error) {
        // A page that answers but holds no headphones is not kept over a good copy.
        NSArray<SGAutoEqHeadphone *> *headphones = text ? SGAutoEqParseIndex(text) : nil;
        if (!headphones.count) {
            fromCache(error ?: @"AutoEq's list has no headphones in it");
            return;
        }
        [text writeToURL:cache atomically:YES encoding:NSUTF8StringEncoding error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{ done(headphones, nil); });
    });
}

#pragma mark - a correction per output

static NSString *sg_outputUID, *sg_outputName;

static NSDictionary<NSString *, NSDictionary *> *outputs(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyDSPOutputs];
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static void setOutput(NSString *uid, NSDictionary *entry) {
    NSMutableDictionary *all = [outputs() mutableCopy];
    all[uid] = entry;
    [NSUserDefaults.standardUserDefaults setObject:all forKey:SGKeyDSPOutputs];
}

static NSString *followed(void) {
    return [NSUserDefaults.standardUserDefaults stringForKey:SGKeyDSPOutputFollowed] ?: @"";
}

static void setFollowed(NSString *uid) {
    [NSUserDefaults.standardUserDefaults setObject:uid ?: @"" forKey:SGKeyDSPOutputFollowed];
}

static void changed(void) {
    // An apply runs on URLSession's queue; the pages listening for this answer on the main one.
    if (NSThread.isMainThread) {
        [NSNotificationCenter.defaultCenter postNotificationName:SGAutoEqOutputsChangedNotification object:nil];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:SGAutoEqOutputsChangedNotification object:nil];
        });
    }
}

// A headphone's correction is what the Graphic EQ plays, rather than nothing or the user's own curve.
static BOOL correctionInUse(void) {
    return SGDSPSwitch(SGKeyDSPGraphicEq) && SGDSPGraphicEqPath().length;
}

// Everything an apply changes, kept so a curve the engine refuses can put the previous one back:
// the stored curve, both switches, and the current output's remembered pick.
static NSDictionary *applyState(void) {
    NSString *uid = sg_outputUID ?: @"";
    NSDictionary *entry = uid.length ? outputs()[uid] : nil;
    return @{
        @"nodes": SGDSPString(SGKeyDSPGraphicEqNodes) ?: @"",
        @"path": SGDSPGraphicEqPath(),
        @"geq": @(SGDSPSwitch(SGKeyDSPGraphicEq)),
        @"master": @(SGDSPSwitch(SGKeyDSP)),
        @"uid": uid,
        @"entry": entry ?: @{},
        @"followed": followed(),
    };
}

static void restoreState(NSDictionary *state) {
    if (![state isKindOfClass:NSDictionary.class]) return;
    SGDSPSetString(SGKeyDSPGraphicEqNodes, state[@"nodes"] ?: @"");
    SGDSPSetGraphicEqPath(state[@"path"] ?: @"");
    SGDSPSetSwitch(SGKeyDSPGraphicEq, [state[@"geq"] boolValue]);
    if (SGDSPSwitch(SGKeyDSP) != [state[@"master"] boolValue]) SGDSPSetSwitch(SGKeyDSP, [state[@"master"] boolValue]);
    NSString *uid = state[@"uid"];
    if (uid.length) {
        NSDictionary *entry = state[@"entry"];
        if ([entry isKindOfClass:NSDictionary.class] && entry.count) {
            setOutput(uid, entry);
        } else {
            NSMutableDictionary *all = [outputs() mutableCopy];
            [all removeObjectForKey:uid];
            [NSUserDefaults.standardUserDefaults setObject:all forKey:SGKeyDSPOutputs];
        }
        setFollowed(state[@"followed"] ?: @"");
    }
    changed();
}

static NSObject *applyLock;
static NSDictionary *lastApply;

static NSObject *applyLockForUse(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        applyLock = [NSObject new];
    });
    return applyLock;
}

void SGAutoEqUndoApply(void) {
    NSDictionary *state;
    @synchronized (applyLockForUse()) {
        state = lastApply;
        lastApply = nil;
    }
    if (state) restoreState(state);
}

static void takeOff(void) {
    if (!correctionInUse()) return;
    SGDSPSetGraphicEqPath(@"");
    SGDSPSetSwitch(SGKeyDSPGraphicEq, NO);
}

// The output playing now remembers what the Graphic EQ plays, when it is remembered.
static void rememberPick(void) {
    if (!sg_outputUID.length || !outputs()[sg_outputUID]) return;
    BOOL on = correctionInUse();
    setOutput(sg_outputUID, @{@"name": sg_outputName ?: sg_outputUID, @"path": on ? SGDSPGraphicEqPath() : @"",
                              @"nodes": on ? SGDSPString(SGKeyDSPGraphicEqNodes) : @""});
    setFollowed(sg_outputUID);
    changed();
}

BOOL SGAutoEqApplyText(NSString *path, NSString *text) {
    NSString *line = SGDSPGraphicEqLine(text);
    if (!line || !path.length) return NO;
    // The engine's own parser is the authority on what it can play. Checking it here means a file that
    // parses as text but not as a GraphicEQ is reported now, instead of becoming a red row on the page
    // behind this one after the spinner has already stopped.
    SGDSPGraphicCurve curve;
    if (!SGDSPParseGraphicEq(line.UTF8String, &curve)) return NO;
    SGDSPFreeGraphicEq(&curve);
    NSDictionary *previous = applyState();
    SGDSPSetString(SGKeyDSPGraphicEqNodes, line);
    SGDSPSetGraphicEqPath(path);
    SGDSPSetSwitch(SGKeyDSPGraphicEq, YES);
    // The correction is meant to be heard: the master switch, off until asked for, comes on with it.
    if (!SGDSPSwitch(SGKeyDSP)) SGDSPSetSwitch(SGKeyDSP, YES);
    rememberPick();
    @synchronized (applyLockForUse()) {
        lastApply = previous;
    }
    return YES;
}

void SGAutoEqTakeOff(void) {
    takeOff();
    rememberPick();
}

void SGAutoEqOutputChanged(NSString *uid, NSString *name) {
    if (!uid.length || [uid isEqualToString:sg_outputUID]) return;
    sg_outputUID = [uid copy];
    sg_outputName = name.length ? [name copy] : sg_outputUID;
    NSDictionary *entry = outputs()[uid];
    if (entry) {
        if (![entry[@"name"] isEqual:sg_outputName]) {
            NSMutableDictionary *renamed = [entry mutableCopy];
            renamed[@"name"] = sg_outputName;
            setOutput(uid, renamed);
        }
        NSString *path = entry[@"path"], *nodes = entry[@"nodes"];
        if (path.length && nodes.length) {
            SGDSPSetString(SGKeyDSPGraphicEqNodes, nodes);
            SGDSPSetGraphicEqPath(path);
            SGDSPSetSwitch(SGKeyDSPGraphicEq, YES);
            SGLog(@"autoeq: %@ connected, its correction %@ on%@", sg_outputName, SGAutoEqNameOf(path), SGDSPSwitch(SGKeyDSP) ? @"" : @" (Audio effects are off)");
        } else {
            takeOff();
            SGLog(@"autoeq: %@ connected, None remembered for it", sg_outputName);
        }
        setFollowed(uid);
    } else if (followed().length) {
        // The correction came on for another output; this one has none.
        if (correctionInUse()) SGLog(@"autoeq: %@ connected, with no correction remembered: %@ off", sg_outputName, SGAutoEqNameOf(SGDSPGraphicEqPath()));
        takeOff();
        setFollowed(@"");
    }
    changed();
}

NSString *SGAutoEqOutputUID(void) {
    return sg_outputUID;
}

NSString *SGAutoEqOutputName(void) {
    return sg_outputName;
}

void SGAutoEqRememberOutput(BOOL remember) {
    if (!sg_outputUID.length) return;
    if (!remember) {
        SGAutoEqForgetOutput(sg_outputUID);
        return;
    }
    setOutput(sg_outputUID, @{@"name": sg_outputName, @"path": @"", @"nodes": @""});
    rememberPick();
}

BOOL SGAutoEqOutputRemembered(NSString *uid) {
    return uid.length && outputs()[uid] != nil;
}

// What plays stays: forgetting an output does not take its correction off now.
void SGAutoEqForgetOutput(NSString *uid) {
    if (!uid.length) return;
    NSMutableDictionary *all = [outputs() mutableCopy];
    [all removeObjectForKey:uid];
    [NSUserDefaults.standardUserDefaults setObject:all forKey:SGKeyDSPOutputs];
    if ([followed() isEqualToString:uid]) setFollowed(@"");
    changed();
}

NSArray<NSDictionary<NSString *, NSString *> *> *SGAutoEqRememberedOutputs(void) {
    NSMutableArray *list = [NSMutableArray array];
    [outputs() enumerateKeysAndObjectsUsingBlock:^(NSString *uid, NSDictionary *entry, BOOL *stop) {
        if (![entry isKindOfClass:NSDictionary.class]) return;
        [list addObject:@{@"uid": uid, @"name": entry[@"name"] ?: uid, @"path": entry[@"path"] ?: @""}];
    }];
    [list sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)]]];
    return list;
}

void SGAutoEqApply(SGAutoEqHeadphone *headphone, void (^done)(NSString *)) {
    NSArray<NSURL *> *urls = graphicEqURLs(headphone.path);
    if (!urls.count) {
        done(@"Its address could not be made");
        return;
    }
    fetchText(urls, ^(NSString *text, NSString *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) done(error);
            else done(SGAutoEqApplyText(headphone.path, text) ? nil : @"The file is not a GraphicEQ line");
        });
    });
}
