// The stats.fm API, the account's public profile name, and the small in-memory cache the settings
// pages and player badge share. Every request is unauthenticated: stats.fm serves public profiles this
// way, and a private one is reported as unreadable rather than asked for a token.
#import "StatsFM.h"

NSNotificationName const SGStatsFMAccountDidChangeNotification = @"SGStatsFMAccountDidChangeNotification";
NSNotificationName const SGStatsFMDataDidChangeNotification = @"SGStatsFMDataDidChangeNotification";
NSNotificationName const SGStatsFMPlayerSettingDidChangeNotification = @"SGStatsFMPlayerSettingDidChangeNotification";

@implementation SGStatsFMTop
@end

@implementation SGStatsFMStats
@end

@implementation SGStatsFMStream
@end

static NSString *const SGStatsFMBase = @"https://api.stats.fm/api/v1";
static const NSTimeInterval SGStatsCacheAge = 300, SGHistoryCacheAge = 60;

static NSString *SGStatsFMString(id value) {
    return [value isKindOfClass:NSString.class] ? (NSString *)value : nil;
}

static NSArray *SGStatsFMArray(id value) {
    return [value isKindOfClass:NSArray.class] ? (NSArray *)value : @[];
}

static NSDictionary *SGStatsFMDictionary(id value) {
    return [value isKindOfClass:NSDictionary.class] ? (NSDictionary *)value : nil;
}

static NSUInteger SGStatsFMUInt(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value unsignedIntegerValue];
    if ([value isKindOfClass:NSString.class]) return (NSUInteger)[(NSString *)value longLongValue];
    return 0;
}

static int64_t SGStatsFMInt64(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value longLongValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value longLongValue];
    return 0;
}

static NSString *SGStatsFMTrim(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *SGStatsFMEncode(NSString *text) {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
    return [text stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

static NSString *SGStatsFMNormalize(NSString *text) {
    if (!text.length) return @"";
    NSString *folded = [text stringByFoldingWithOptions:NSDiacriticInsensitiveSearch
                                                 locale:NSLocale.currentLocale];
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < folded.length; i++) {
        unichar c = [folded characterAtIndex:i];
        if ([[NSCharacterSet alphanumericCharacterSet] characterIsMember:c]) [out appendFormat:@"%C", c];
    }
    return out.lowercaseString;
}

static NSString *SGStatsFMJoin(NSArray *artists) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (id artist in artists) {
        NSDictionary *entry = SGStatsFMDictionary(artist);
        NSString *name = SGStatsFMString(entry[@"name"]);
        if (name.length) [names addObject:name];
    }
    return [names componentsJoinedByString:@", "];
}

static NSString *SGStatsFMDuration(int64_t ms) {
    int64_t minutes = ms / 60000;
    if (minutes < 60) return [NSString stringWithFormat:@"%lld min", minutes];
    return [NSString stringWithFormat:@"%lld h %lld min", minutes / 60, minutes % 60];
}

static NSString *SGStatsFMPeriod(SGStatsFMRange range) {
    switch (range) {
        case SGStatsFMRangeWeeks: return @"weeks";
        case SGStatsFMRangeMonths: return @"months";
        case SGStatsFMRangeLifetime: return @"lifetime";
    }
    return @"weeks";
}

#pragma mark - requests

static void SGStatsFMGet(NSString *path, void (^done)(NSDictionary *json, NSString *message)) {
    NSURL *url = [NSURL URLWithString:[SGStatsFMBase stringByAppendingString:path]];
    if (!url) {
        if (done) done(nil, @"stats.fm could not be reached.");
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    request.HTTPMethod = @"GET";
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"PwEevee" forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class]
            ? ((NSHTTPURLResponse *)response).statusCode : 0;
        NSDictionary *json = nil;
        if (data.length) {
            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([parsed isKindOfClass:NSDictionary.class]) json = parsed;
        }
        NSString *message = nil;
        if (error) message = error.localizedDescription;
        else if (status == 401 || status == 403) {
            message = @"stats.fm did not allow reading this profile. Make it public and try again.";
        } else if (status == 404) {
            message = @"stats.fm could not find that public profile.";
        } else if (status == 429) {
            message = @"stats.fm is limiting requests. Try again in a minute.";
        } else if (status < 200 || status >= 300) {
            NSString *served = SGStatsFMString(json[@"message"]) ?: SGStatsFMString(json[@"error"]);
            message = served.length ? served
                : [NSString stringWithFormat:@"stats.fm returned error %ld.", (long)status];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (done) done(json, message);
        });
    }];
    [task resume];
}

#pragma mark - account

static NSMutableDictionary<NSNumber *, SGStatsFMStats *> *sg_statsCache;
static NSMutableDictionary<NSNumber *, NSDate *> *sg_statsTimes;
static NSArray<SGStatsFMStream *> *sg_history;
static NSDate *sg_historyTime;
static NSMutableDictionary<NSString *, id> *sg_playCounts;
static NSMutableDictionary<NSString *, NSMutableArray<id> *> *sg_waitingCounts;
static NSUInteger sg_generation;

static void SGStatsFMClearCaches(void) {
    sg_generation++;
    [sg_statsCache removeAllObjects];
    [sg_statsTimes removeAllObjects];
    sg_history = nil;
    sg_historyTime = nil;
    [sg_playCounts removeAllObjects];
    [sg_waitingCounts removeAllObjects];
}

NSString *SGStatsFMUsername(void) {
    NSString *name = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyStatsFMUsername];
    name = SGStatsFMTrim(name);
    return name.length ? name : nil;
}

BOOL SGStatsFMConnected(void) {
    return SGStatsFMUsername() != nil;
}

void SGStatsFMConnect(NSString *username, void (^done)(BOOL connected, NSString *message)) {
    NSString *raw = SGStatsFMTrim(username);
    if ([raw hasPrefix:@"@"]) raw = [raw substringFromIndex:1];
    if ([raw containsString:@"/"]) {
        NSURLComponents *parts = [NSURLComponents componentsWithString:raw];
        raw = (parts.path ?: raw).lastPathComponent;
    }
    raw = SGStatsFMTrim(raw);
    if (!raw.length || [raw rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) {
        if (done) done(NO, @"Enter the username from your stats.fm profile.");
        return;
    }

    NSString *path = [NSString stringWithFormat:@"/users/%@", SGStatsFMEncode(raw)];
    SGStatsFMGet(path, ^(NSDictionary *json, NSString *message) {
        NSDictionary *item = SGStatsFMDictionary(json[@"item"]);
        if (message || !item) {
            if (done) done(NO, message ?: [NSString stringWithFormat:@"No public stats.fm profile named @%@.", raw]);
            return;
        }
        NSString *custom = SGStatsFMString(item[@"customId"]);
        NSString *stored = custom.length ? custom : raw;
        [NSUserDefaults.standardUserDefaults setObject:stored forKey:SGKeyStatsFMUsername];
        SGStatsFMClearCaches();
        [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMAccountDidChangeNotification object:nil];
        [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMDataDidChangeNotification object:nil];
        if (done) done(YES, nil);
    });
}

void SGStatsFMDisconnect(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:SGKeyStatsFMUsername];
    SGStatsFMClearCaches();
    [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMAccountDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMDataDidChangeNotification object:nil];
}

#pragma mark - totals and tops

static NSArray<SGStatsFMTop *> *SGStatsFMTops(NSArray *rows, BOOL artists) {
    NSMutableArray<SGStatsFMTop *> *out = [NSMutableArray array];
    [rows enumerateObjectsUsingBlock:^(id value, NSUInteger index, BOOL *stop) {
        NSDictionary *row = SGStatsFMDictionary(value);
        NSDictionary *entity = SGStatsFMDictionary(artists ? row[@"artist"] : row[@"track"]);
        NSString *name = SGStatsFMString(entity[@"name"]);
        if (!name.length) return;
        SGStatsFMTop *top = [SGStatsFMTop new];
        top.position = (NSInteger)SGStatsFMUInt(row[@"position"]);
        if (top.position <= 0) top.position = (NSInteger)index + 1;
        top.name = name;
        top.plays = SGStatsFMUInt(row[@"streams"]);
        top.ms = SGStatsFMInt64(row[@"playedMs"]);
        if (!artists) {
            top.detail = SGStatsFMJoin(SGStatsFMArray(entity[@"artists"]));
            NSArray *spotify = SGStatsFMArray(SGStatsFMDictionary(entity[@"externalIds"])[@"spotify"]);
            NSString *track = SGStatsFMString(spotify.firstObject);
            if (track.length) top.spotifyURI = [NSString stringWithFormat:@"spotify:track:%@", track];
        }
        [out addObject:top];
    }];
    return out;
}

static SGStatsFMStats *SGStatsFMStatsFrom(NSDictionary *totals, NSDictionary *tracks, NSDictionary *artists) {
    SGStatsFMStats *stats = [SGStatsFMStats new];
    stats.ms = SGStatsFMInt64(totals[@"durationMs"]);
    if (!stats.ms) stats.ms = SGStatsFMInt64(SGStatsFMDictionary(totals[@"playedMs"])[@"sum"]);
    stats.plays = SGStatsFMUInt(totals[@"count"]);
    NSDictionary *cardinality = SGStatsFMDictionary(totals[@"cardinality"]);
    stats.tracks = SGStatsFMUInt(cardinality[@"tracks"]);
    stats.artists = SGStatsFMUInt(cardinality[@"artists"]);
    stats.albums = SGStatsFMUInt(cardinality[@"albums"]);
    stats.topTracks = SGStatsFMTops(SGStatsFMArray(tracks[@"items"]), NO);
    stats.topArtists = SGStatsFMTops(SGStatsFMArray(artists[@"items"]), YES);
    return stats;
}

SGStatsFMStats *SGStatsFMCachedStats(SGStatsFMRange range) {
    if (!SGStatsFMConnected()) return nil;
    NSNumber *key = @(range);
    SGStatsFMStats *stats = sg_statsCache[key];
    if (!stats) return nil;
    NSDate *time = sg_statsTimes[key];
    if (!time || -time.timeIntervalSinceNow > SGStatsCacheAge) {
        [sg_statsCache removeObjectForKey:key];
        [sg_statsTimes removeObjectForKey:key];
        return nil;
    }
    return stats;
}

NSString *SGStatsFMSummary(SGStatsFMRange range) {
    SGStatsFMStats *stats = SGStatsFMCachedStats(range);
    return stats ? SGStatsFMDuration(stats.ms) : nil;
}

void SGStatsFMFetchStats(SGStatsFMRange range, void (^done)(SGStatsFMStats *stats, NSString *message)) {
    if (!SGStatsFMConnected()) {
        if (done) done(nil, @"Connect a stats.fm account first.");
        return;
    }
    SGStatsFMStats *cached = SGStatsFMCachedStats(range);
    if (cached) {
        if (done) done(cached, nil);
        return;
    }
    if (!sg_statsCache) sg_statsCache = [NSMutableDictionary dictionary];
    if (!sg_statsTimes) sg_statsTimes = [NSMutableDictionary dictionary];
    NSString *account = SGStatsFMUsername();
    NSString *period = SGStatsFMPeriod(range);
    NSUInteger generation = sg_generation;
    __block NSDictionary *totals, *tracks, *artists;
    __block NSString *failure;
    dispatch_group_t group = dispatch_group_create();
    void (^get)(NSString *, void (^)(id)) = ^(NSString *path, void (^take)(id)) {
        dispatch_group_enter(group);
        SGStatsFMGet(path, ^(NSDictionary *json, NSString *message) {
            if (message && !failure) failure = message;
            take(json[@"items"]);
            dispatch_group_leave(group);
        });
    };
    // Totals are an object; each top list is an array under the same `items` key.
    get([NSString stringWithFormat:@"/users/%@/streams/stats?range=%@",
            SGStatsFMEncode(account), period], ^(id items) { totals = SGStatsFMDictionary(items); });
    get([NSString stringWithFormat:@"/users/%@/top/tracks?range=%@&limit=10&orderBy=count",
            SGStatsFMEncode(account), period], ^(id items) { tracks = @{@"items": SGStatsFMArray(items)}; });
    get([NSString stringWithFormat:@"/users/%@/top/artists?range=%@&limit=10&orderBy=count",
            SGStatsFMEncode(account), period], ^(id items) { artists = @{@"items": SGStatsFMArray(items)}; });
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (generation != sg_generation) {
            if (done) done(nil, @"The stats.fm account changed.");
            return;
        }
        if (failure || !totals) {
            if (done) done(nil, failure ?: @"stats.fm did not return listening statistics.");
            return;
        }
        SGStatsFMStats *stats = SGStatsFMStatsFrom(totals, tracks, artists);
        sg_statsCache[@(range)] = stats;
        sg_statsTimes[@(range)] = [NSDate date];
        [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMDataDidChangeNotification object:nil];
        if (done) done(stats, nil);
    });
}

#pragma mark - history

NSArray<SGStatsFMStream *> *SGStatsFMCachedHistory(void) {
    if (!SGStatsFMConnected() || !sg_history) return nil;
    if (!sg_historyTime || -sg_historyTime.timeIntervalSinceNow > SGHistoryCacheAge) {
        sg_history = nil;
        sg_historyTime = nil;
        return nil;
    }
    return sg_history;
}

void SGStatsFMFetchHistory(void (^done)(NSArray<SGStatsFMStream *> *streams, NSString *message)) {
    if (!SGStatsFMConnected()) {
        if (done) done(nil, @"Connect a stats.fm account first.");
        return;
    }
    NSArray<SGStatsFMStream *> *cached = SGStatsFMCachedHistory();
    if (cached) {
        if (done) done(cached, nil);
        return;
    }
    NSString *account = SGStatsFMUsername();
    NSUInteger generation = sg_generation;
    NSString *path = [NSString stringWithFormat:@"/users/%@/streams/recent?limit=50",
        SGStatsFMEncode(account)];
    SGStatsFMGet(path, ^(NSDictionary *json, NSString *message) {
        if (generation != sg_generation) {
            if (done) done(nil, @"The stats.fm account changed.");
            return;
        }
        if (message) {
            if (done) done(nil, message);
            return;
        }
        NSMutableArray<SGStatsFMStream *> *streams = [NSMutableArray array];
        NSISO8601DateFormatter *fractional = [NSISO8601DateFormatter new];
        fractional.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        NSISO8601DateFormatter *plain = [NSISO8601DateFormatter new];
        for (id value in SGStatsFMArray(json[@"items"])) {
            NSDictionary *row = SGStatsFMDictionary(value);
            NSDictionary *track = SGStatsFMDictionary(row[@"track"]);
            NSString *name = SGStatsFMString(track[@"name"]);
            if (!name.length) continue;
            SGStatsFMStream *stream = [SGStatsFMStream new];
            stream.name = name;
            stream.artist = SGStatsFMJoin(SGStatsFMArray(track[@"artists"]));
            stream.album = SGStatsFMString(SGStatsFMDictionary(SGStatsFMArray(track[@"albums"]).firstObject)[@"name"]);
            NSArray *spotify = SGStatsFMArray(SGStatsFMDictionary(track[@"externalIds"])[@"spotify"]);
            NSString *trackID = SGStatsFMString(spotify.firstObject);
            if (trackID.length) stream.spotifyURI = [NSString stringWithFormat:@"spotify:track:%@", trackID];
            stream.ms = SGStatsFMInt64(row[@"playedMs"]);
            NSString *end = SGStatsFMString(row[@"endTime"]);
            stream.date = end.length ? ([fractional dateFromString:end] ?: [plain dateFromString:end]) : nil;
            [streams addObject:stream];
        }
        sg_history = streams;
        sg_historyTime = [NSDate date];
        [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMDataDidChangeNotification object:nil];
        if (done) done(streams, nil);
    });
}

#pragma mark - one track's play count

static NSString *SGStatsFMIDFromURI(NSString *uri) {
    if (!uri.length) return nil;
    if ([uri containsString:@"/"]) return uri.lastPathComponent;
    NSArray *parts = [uri componentsSeparatedByString:@":"];
    return parts.count ? parts.lastObject : nil;
}

static NSDictionary *SGStatsFMMatchTrack(NSArray *rows, NSString *title, NSString *artist, NSString *spotifyID) {
    NSString *wantedTitle = SGStatsFMNormalize(title);
    NSString *wantedArtist = SGStatsFMNormalize(artist);
    NSDictionary *fallback = nil;
    for (id value in rows) {
        NSDictionary *row = SGStatsFMDictionary(value);
        if (!row) continue;
        NSArray *spotify = SGStatsFMArray(SGStatsFMDictionary(row[@"externalIds"])[@"spotify"]);
        if (spotifyID.length && [spotify containsObject:spotifyID]) return row;
        NSString *name = SGStatsFMNormalize(SGStatsFMString(row[@"name"]));
        if (!name.length || !wantedTitle.length) continue;
        BOOL titleMatch = [name isEqualToString:wantedTitle]
            || (wantedTitle.length >= 4 && [name containsString:wantedTitle])
            || (name.length >= 4 && [wantedTitle containsString:name]);
        if (!titleMatch) continue;
        NSString *names = SGStatsFMNormalize(SGStatsFMJoin(SGStatsFMArray(row[@"artists"])));
        BOOL artistMatch = !wantedArtist.length || [names containsString:wantedArtist]
            || (names.length >= 4 && [wantedArtist containsString:names]);
        if (!artistMatch) continue;
        if (!fallback || [SGStatsFMNormalize(SGStatsFMString(row[@"name"])) isEqualToString:wantedTitle]) fallback = row;
        if ([name isEqualToString:wantedTitle]) break;
    }
    return fallback;
}

static void SGStatsFMPerformPlayCount(NSString *title, NSString *artist, NSString *uri,
                                      NSString *account, NSUInteger generation) {
    if (!sg_waitingCounts) sg_waitingCounts = [NSMutableDictionary dictionary];
    void (^finish)(NSUInteger, BOOL) = ^(NSUInteger count, BOOL found) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!sg_playCounts) sg_playCounts = [NSMutableDictionary dictionary];
            if (!sg_waitingCounts) sg_waitingCounts = [NSMutableDictionary dictionary];
            if (generation != sg_generation || ![account isEqualToString:SGStatsFMUsername() ?: @""]) return;
            sg_playCounts[uri] = found ? @(count) : NSNull.null;
            NSArray<id> *callbacks = sg_waitingCounts[uri];
            [sg_waitingCounts removeObjectForKey:uri];
            for (id callback in callbacks) ((void (^)(NSUInteger, BOOL))callback)(count, found);
        });
    };

    NSString *query = title;
    NSRange cut = [query rangeOfString:@" ("];
    if (cut.location != NSNotFound) query = [query substringToIndex:cut.location];
    cut = [query rangeOfString:@" - "];
    if (cut.location != NSNotFound) query = [query substringToIndex:cut.location];
    query = SGStatsFMTrim(query);
    if (!query.length) {
        finish(0, NO);
        return;
    }
    NSString *spotifyID = SGStatsFMIDFromURI(uri);
    NSString *search = [NSString stringWithFormat:@"/search?query=%@&limit=25", SGStatsFMEncode(query)];
    SGStatsFMGet(search, ^(NSDictionary *json, NSString *message) {
        NSDictionary *track = message ? nil
            : SGStatsFMMatchTrack(SGStatsFMArray(SGStatsFMDictionary(json[@"items"])[@"tracks"]),
                                  title, artist, spotifyID);
        NSNumber *trackID = [track[@"id"] isKindOfClass:NSNumber.class] ? track[@"id"] : nil;
        if (!trackID) {
            finish(0, NO);
            return;
        }
        NSString *path = [NSString stringWithFormat:@"/users/%@/streams/tracks/%@/stats?range=lifetime",
            SGStatsFMEncode(account), trackID];
        SGStatsFMGet(path, ^(NSDictionary *json2, NSString *message2) {
            NSDictionary *item = message2 ? nil : SGStatsFMDictionary(json2[@"items"]);
            if (!item) {
                finish(0, NO);
                return;
            }
            finish(SGStatsFMUInt(item[@"count"]), YES);
        });
    });
}

NSUInteger SGStatsFMCachedPlayCount(NSString *uri, BOOL *found) {
    if (found) *found = NO;
    id cached = uri.length ? sg_playCounts[uri] : nil;
    if (!cached) return 0;
    if (found) *found = YES;
    return [cached isKindOfClass:NSNumber.class] ? [cached unsignedIntegerValue] : 0;
}

void SGStatsFMPlayCount(NSString *title, NSString *artist, NSString *uri,
                        void (^done)(NSUInteger count, BOOL found)) {
    if (!done) return;
    if (!SGStatsFMConnected() || !uri.length) {
        done(0, NO);
        return;
    }
    BOOL found = NO;
    NSUInteger cached = SGStatsFMCachedPlayCount(uri, &found);
    if (found) {
        done(cached, YES);
        return;
    }
    if (!sg_waitingCounts) sg_waitingCounts = [NSMutableDictionary dictionary];
    NSMutableArray<id> *waiting = sg_waitingCounts[uri];
    if (waiting) {
        [waiting addObject:[done copy]];
        return;
    }
    sg_waitingCounts[uri] = [NSMutableArray arrayWithObject:[done copy]];
    SGStatsFMPerformPlayCount(title, artist, uri, SGStatsFMUsername(), sg_generation);
}
