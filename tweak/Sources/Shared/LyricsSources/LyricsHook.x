#import "Core/SGCore.h"
#import "Core/SGURLSession.h"
#import "LyricsSources.h"
#import "Shared/AdBlock/Protobuf.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Headers/SPTPlayer.h"
#import <os/lock.h>

// Its lyrics are offered wherever Spotify offers lyrics at all.
static NSString *const kDonorTrack = @"0VjIjW4GlUZAMYd2vXMi3b";
static NSString *const kLyricsPath = @"/color-lyrics/v2/track/";
static NSString *const kCardListPath = @"/scrollsita/";
static NSString *const kTrackPrefix = @"spotify:track:";
// On a request sent to the donor, the track it really asks for.
static NSString *const kDonorForKey = @"spotifyglass.lyricsDonorFor";
static NSString *const kUnnamedProvider = @"PwEevee";

typedef void (^SGDisposition)(NSURLSessionResponseDisposition disposition);
typedef void (^SGForwardResponse)(NSURLResponse *response, SGDisposition handler);
typedef void (^SGForwardEnd)(NSError *error);

typedef NS_ENUM(NSInteger, SGLyricsTaskKind) {
    SGLyricsTaskCardList,   // scrollsita, answered 200
    SGLyricsTaskSpotify,    // Spotify's own 200
    SGLyricsTaskDonor,      // the donor's 200, for a track Spotify has none for
    SGLyricsTaskMissing,    // anything but a 200
};

@interface SGLyricsTaskState : NSObject
@property (nonatomic) SGLyricsTaskKind kind;
@property (nonatomic, copy) NSString *track;
@property (nonatomic) NSInteger status;
@property (nonatomic) BOOL donor, artwork;
@property (nonatomic, strong) NSMutableData *body;     // collected, none of it forwarded
@property (nonatomic) BOOL dropping;                   // the server's bytes go nowhere
@property (nonatomic) BOOL held, delivering, ended;
@property (nonatomic, strong) SGLyricsResult *chain;   // what a donor 200 was let through on
@property (nonatomic, strong) NSData *handing;         // the body this file is giving Spotify's delegate
@property (nonatomic, copy) SGDisposition realHandler;
@property (nonatomic) BOOL bodyGiven, chose;
@property (nonatomic) NSURLSessionResponseDisposition choice;
@end

@implementation SGLyricsTaskState
@end

static char kStateKey, kAnswerKey;
static NSData *sg_sectionTemplate;
static os_unfair_lock sg_templateLock = OS_UNFAIR_LOCK_INIT;

// The bodies and the URLSession completions leave this file here, not on the main queue: a handler
// another tweak installed can wait on the main queue, and calling it from there would deadlock the
// player. The queue is serial, so the callbacks keep the order the session gave them.
static dispatch_queue_t replyQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("spotifyglass.lyrics.reply", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

// The delegate queue is normally a session's own, but a session can be made to call back on main. A
// lyrics completion can reach another tweak's handler, so it goes here whenever the caller is main.
static void forwardReply(SGForwardResponse forward, NSURLResponse *response, SGDisposition handler) {
    if (![NSThread isMainThread]) {
        forward(response, handler);
        return;
    }
    dispatch_async(replyQueue(), ^{ forward(response, handler); });
}

static void forwardEnd(SGForwardEnd forward, NSError *error) {
    if (![NSThread isMainThread]) {
        forward(error);
        return;
    }
    dispatch_async(replyQueue(), ^{ forward(error); });
}

#pragma mark - reading requests

static NSString *lyricsTrack(NSURL *url) {
    NSString *path = url.path;
    NSRange marker = [path rangeOfString:kLyricsPath];
    if (marker.location == NSNotFound) return nil;
    NSString *rest = [path substringFromIndex:NSMaxRange(marker)];
    NSRange slash = [rest rangeOfString:@"/"];
    NSString *track = slash.location == NSNotFound ? rest : [rest substringToIndex:slash.location];
    return track.length ? track : nil;
}

static NSString *cardListTrack(NSURL *url) {
    if (![url.path containsString:kCardListPath]) return nil;
    for (NSString *component in url.pathComponents) {
        NSString *uri = component.stringByRemovingPercentEncoding ?: component;
        if ([uri hasPrefix:kTrackPrefix] && uri.length > kTrackPrefix.length) return [uri substringFromIndex:kTrackPrefix.length];
    }
    return nil;
}

static NSString *donorFor(NSURLRequest *request) {
    id track = request ? [NSURLProtocol propertyForKey:kDonorForKey inRequest:request] : nil;
    return [track isKindOfClass:NSString.class] && [track length] ? track : nil;
}

static NSString *trackOf(SPTPlayerTrack *track) {
    id uri = track.URI;
    NSString *text = [uri isKindOfClass:NSURL.class] ? [uri absoluteString] : [uri description];
    return [text hasPrefix:kTrackPrefix] && text.length > kTrackPrefix.length ? [text substringFromIndex:kTrackPrefix.length] : nil;
}

static NSURL *urlOf(NSURLSessionTask *task) {
    return SGURLSessionTaskURL(task);
}

#pragma mark - the donor

static NSURLRequest *donorRequestFor(NSURLRequest *request) {
    // EeveeSpotify loaded after this tweak: its lyrics answer Spotify's request, and a second donor
    // or prefetch beside it is what the conflict rule exists to prevent.
    if (SGLyricsStandAsideForEevee()) return nil;
    NSString *address = request.URL.absoluteString;
    if (![address containsString:kLyricsPath]) return nil;
    if ([NSURLProtocol propertyForKey:SGLyricsOwnRequestKey inRequest:request] || donorFor(request)) return nil;
    NSString *track = lyricsTrack(request.URL);
    if (!track || [track isEqualToString:kDonorTrack]) return nil;
    if (SGLyricsSpotifyHas(track) != 0 || !SGLyricsMayHave(track)) return nil;
    NSRange range = [address rangeOfString:[kLyricsPath stringByAppendingString:track]];
    if (range.location == NSNotFound) return nil;
    NSString *donorAddress = [address stringByReplacingCharactersInRange:range withString:[kLyricsPath stringByAppendingString:kDonorTrack]];
    NSURL *url = [NSURL URLWithString:donorAddress];
    if (!url) return nil;
    NSMutableURLRequest *donor = [request mutableCopy];
    donor.URL = url;
    [NSURLProtocol setProperty:track forKey:kDonorForKey inRequest:donor];
    SGLog(@"lyrics: Spotify has none for %@, its request goes to the donor", track);
    SGLyricsPrefetch(track);
    return donor;
}

#pragma mark - bodies

static NSData *defaultColours(void) {
    return SGPBSerialize(@[SGPBVarint(1, 0xFF535353u), SGPBVarint(2, 0xFF000000u), SGPBVarint(3, 0xFFFFFFFFu)]);
}

static NSData *coloursIn(NSData *body) {
    SGPBField *colours = SGPBFirst(SGPBParse(body), 2);
    return colours.wire == 2 ? colours.payload : nil;
}

static BOOL isJSON(NSData *body) {
    return body.length && ((const uint8_t *)body.bytes)[0] == '{';
}

static NSData *pageBody(SGLyricsResult *chain, NSData *colours) {
    NSMutableArray<SGPBField *> *lyrics = [NSMutableArray array];
    if (chain.synced) [lyrics addObject:SGPBVarint(1, 1)];
    NSArray<NSNumber *> *starts = chain.starts;
    NSInteger (^startOf)(NSUInteger) = ^NSInteger(NSUInteger i) { return i < starts.count ? MAX([starts[i] integerValue], 0) : 0; };
    // Spotify's page takes its lines in time order, and a source can list one out of it (a chorus written
    // once with its repeats after it): they go in by their starts, lines starting together as they came.
    NSMutableArray<NSNumber *> *order = [NSMutableArray arrayWithCapacity:chain.texts.count];
    for (NSUInteger i = 0; i < chain.texts.count; i++) [order addObject:@(i)];
    if (chain.synced) {
        [order sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            NSInteger x = startOf(a.unsignedIntegerValue), y = startOf(b.unsignedIntegerValue);
            return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
        }];
    }
    for (NSNumber *index in order) {
        NSString *text = chain.texts[index.unsignedIntegerValue];
        NSData *line = SGPBSerialize(@[SGPBVarint(1, (uint64_t)startOf(index.unsignedIntegerValue)),
                                       SGPBString(2, [text isKindOfClass:NSString.class] ? text : @"")]);
        [lyrics addObject:SGPBBytes(2, line)];
    }
    // The footer names whoever's text this is, which the terms of some sources ask for (SpicyLyrics.m).
    NSString *provider = chain.pageProvider ?: chain.provider;
    [lyrics addObject:SGPBString(5, provider.length ? provider : kUnnamedProvider)];
    return SGPBSerialize(@[SGPBBytes(1, SGPBSerialize(lyrics)), SGPBBytes(2, colours ?: defaultColours())]);
}

static NSString *timingName(NSArray<SGKaraokeLine *> *lines) {
    switch (SGKaraokeLinesTiming(lines)) {
        case SGKaraokeTimingWords: return @"word timed";
        case SGKaraokeTimingLine: return @"line timed";
        default: return @"untimed";
    }
}

static NSData *decide(NSString *track, SGLyricsResult *chain, NSData *spotifyBody, BOOL donor, NSData *colours) {
    NSArray<SGKaraokeLine *> *spotifyLines = spotifyBody ? SGKaraokeLinesFromBody(spotifyBody) : nil;
    if (!spotifyLines.count) spotifyLines = nil;
    SGKaraokeTiming spotifyTiming = SGKaraokeLinesTiming(spotifyLines);
    BOOL replace = chain.texts.count && (chain.synced || spotifyTiming == SGKaraokeTimingNone);
    NSData *page = replace ? pageBody(chain, colours) : nil;

    NSArray<SGKaraokeLine *> *viewLines = nil;
    NSString *credit = chain.provider;
    if (chain.karaokeLines.count && (!spotifyLines || SGKaraokeLinesTiming(chain.karaokeLines) <= spotifyTiming)) {
        viewLines = chain.karaokeLines;
    } else if (spotifyLines) {
        viewLines = spotifyLines;
        credit = @"Spotify";
    }
    if (viewLines) SGKaraokeKeepLines(track, viewLines);
    SGLyricsSetCredit(track, credit);
    // Spotify's JSON may have the song timed where its page does not.
    if (!donor && spotifyBody.length && SGKaraokeLinesTiming(viewLines) == SGKaraokeTimingNone) SGKaraokeAskSpotifyForTiming(track);

    NSString *provider = chain.provider.length ? chain.provider : kUnnamedProvider;
    NSString *pageGets = page ? [NSString stringWithFormat:@"%@'s lines", provider] : spotifyBody ? @"Spotify's own" : @"none";
    NSString *viewGets = viewLines ? [NSString stringWithFormat:@"%@'s lines, %@", viewLines == spotifyLines ? @"Spotify" : provider, timingName(viewLines)] : @"nothing";
    SGLog(@"lyrics: page of %@ gets %@; the lyrics view gets %@", track, pageGets, viewGets);
    return page;
}

#pragma mark - the card list

static NSData *sectionTemplate(NSData *latest) {
    os_unfair_lock_lock(&sg_templateLock);
    if (latest) sg_sectionTemplate = [latest copy];
    NSData *template = sg_sectionTemplate;
    os_unfair_lock_unlock(&sg_templateLock);
    return template;
}

static BOOL isLyricsSection(NSData *section) {
    for (SGPBField *field in SGPBParse(section)) {
        if (field.number == 5 && field.wire == 2) return YES;
    }
    return NO;
}

static NSData *lyricsSection(NSString *track) {
    NSData *lyrics = SGPBSerialize(@[SGPBString(1, [kTrackPrefix stringByAppendingString:track])]);
    NSMutableArray<SGPBField *> *fields = SGPBParse(sectionTemplate(nil));
    for (SGPBField *field in fields) {
        if (field.number != 5 || field.wire != 2) continue;
        field.payload = lyrics;
        return SGPBSerialize(fields);
    }
    return SGPBSerialize(@[SGPBBytes(5, lyrics)]);
}

static NSData *amendedCardList(NSData *body, NSString *track) {
    NSMutableArray<SGPBField *> *top = SGPBParse(body);
    SGPBField *structure = SGPBFirst(top, 1);
    NSArray<SGPBField *> *sections = structure.wire == 2 ? SGPBParse(structure.payload) : nil;
    if (!sections) {
        SGLog(@"scrollsita: the card list of %@ could not be read, %lu bytes", track, (unsigned long)body.length);
        return body;
    }
    for (SGPBField *section in sections) {
        if (section.number != 1 || section.wire != 2 || !isLyricsSection(section.payload)) continue;
        sectionTemplate(section.payload);
        return body;
    }
    if (!SGLyricsMayHave(track)) return body;
    NSMutableData *amended = [SGPBSerialize(@[SGPBBytes(1, lyricsSection(track))]) mutableCopy];
    [amended appendData:structure.payload];
    structure.payload = amended;
    SGLog(@"scrollsita: lyrics section added for %@", track);
    return SGPBSerialize(top);
}

#pragma mark - the task's own -response

static Method ownMethod(Class cls, SEL selector) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    Method own = NULL;
    for (unsigned int i = 0; i < count && !own; i++) {
        if (method_getName(methods[i]) == selector) own = methods[i];
    }
    free(methods);
    return own;
}

static void answerAs(NSURLSessionTask *task, NSHTTPURLResponse *response) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SEL selector = @selector(response);
        for (Class cls = object_getClass(task); cls; cls = class_getSuperclass(cls)) {
            Method method = ownMethod(cls, selector);
            if (!method) continue;
            NSURLResponse *(*original)(id, SEL) = (NSURLResponse *(*)(id, SEL))method_getImplementation(method);
            method_setImplementation(method, imp_implementationWithBlock(^NSURLResponse *(id me) {
                return objc_getAssociatedObject(me, &kAnswerKey) ?: original(me, selector);
            }));
            SGLog(@"lyrics: -response answered on %s", class_getName(cls));
            return;
        }
    });
    objc_setAssociatedObject(task, &kAnswerKey, response, OBJC_ASSOCIATION_RETAIN);
}

#pragma mark - replies

static SGLyricsTaskState *stateOf(NSURLSessionTask *task) {
    id state = objc_getAssociatedObject(task, &kStateKey);
    return [state isKindOfClass:SGLyricsTaskState.class] ? state : nil;
}

static void give(id delegate, NSURLSession *session, NSURLSessionDataTask *task, SGLyricsTaskState *state, NSData *body) {
    if (!body.length) return;
    @synchronized (state) { state.handing = body; }
    [delegate URLSession:session dataTask:task didReceiveData:body];
    @synchronized (state) { state.handing = nil; }
}

// Under @synchronized on the state. None once the task has ended.
static SGDisposition takeHandler(SGLyricsTaskState *state) {
    SGDisposition handler = state.ended ? nil : state.realHandler;
    state.realHandler = nil;
    return handler;
}

static SGLyricsTaskState *classify(NSURLSessionTask *task, NSURLResponse *response) {
    NSURLRequest *original = SGURLSessionTaskRequest(task, YES), *current = SGURLSessionTaskRequest(task, NO);
    NSString *originalAddress = original.URL.absoluteString, *currentAddress = current.URL.absoluteString;
    BOOL lyrics = [originalAddress containsString:kLyricsPath] || [currentAddress containsString:kLyricsPath];
    BOOL cards = [(currentAddress ?: originalAddress) containsString:kCardListPath];
    if (!lyrics && !cards) return nil;

    SGLyricsTaskState *state = [SGLyricsTaskState new];
    state.status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
    NSString *cardTrack = cards ? cardListTrack(urlOf(task)) : nil;
    if (cardTrack) {
        if (state.status != 200) return nil;
        state.kind = SGLyricsTaskCardList;
        state.track = cardTrack;
        state.body = [NSMutableData data];
        return state;
    }

    NSString *track = donorFor(original) ?: donorFor(current);
    state.donor = track != nil;
    if (!track) track = lyricsTrack(original.URL) ?: lyricsTrack(current.URL);
    if (!track) return nil;
    state.track = track;
    SGLog(@"lyrics: Spotify answered %ld for %@%@", (long)state.status, track, state.donor ? @" through the donor" : @"");
    if (state.status == 200 && !state.donor) {
        state.kind = SGLyricsTaskSpotify;
        state.body = [NSMutableData data];
        return state;
    }
    state.kind = state.status == 200 ? SGLyricsTaskDonor : SGLyricsTaskMissing;
    state.artwork = state.donor && [current.URL.path containsString:@"/image/"];
    state.held = YES;
    state.dropping = YES;
    return state;
}

static void answerDonor(NSURLSessionDataTask *task, SGLyricsTaskState *state, SGLyricsResult *chain,
                        NSURLResponse *response, SGDisposition handler, SGForwardResponse forward) {
    if (chain.texts.count) {
        @synchronized (state) {
            state.chain = chain;
            state.body = [NSMutableData data];
        }
        forward(response, handler);
        return;
    }
    decide(state.track, chain, nil, YES, nil);
    SGLog(@"lyrics: no source has lyrics for %@, it ends in a 404", state.track);
    NSHTTPURLResponse *notFound = [[NSHTTPURLResponse alloc] initWithURL:urlOf(task) statusCode:404 HTTPVersion:@"HTTP/2.0" headerFields:nil];
    answerAs(task, notFound);
    forward(notFound, handler);
}

static void answerMissing(id delegate, NSURLSession *session, NSURLSessionDataTask *task, SGLyricsTaskState *state,
                          SGLyricsResult *chain, NSURLResponse *response, SGDisposition handler, SGForwardResponse forward) {
    NSData *page = decide(state.track, chain, nil, state.donor, nil);
    if (!page) {
        SGLog(@"lyrics: no source has lyrics for %@ either, it ends in Spotify's own %ld", state.track, (long)state.status);
        @synchronized (state) { state.dropping = NO; }
        forward(response, handler);
        return;
    }
    NSDictionary<NSString *, NSString *> *headers = @{
        @"Content-Type": @"application/protobuf",
        @"Content-Length": [NSString stringWithFormat:@"%lu", (unsigned long)page.length],
    };
    NSHTTPURLResponse *found = [[NSHTTPURLResponse alloc] initWithURL:urlOf(task) statusCode:200 HTTPVersion:@"HTTP/2.0" headerFields:headers];
    @synchronized (state) { state.realHandler = handler; }
    answerAs(task, found);
    forward(found, ^(NSURLSessionResponseDisposition choice) {
        SGDisposition release = nil;
        @synchronized (state) {
            if (state.chose) return;
            state.chose = YES;
            state.choice = choice;
            if (state.bodyGiven) release = takeHandler(state);
        }
        if (release) release(choice);
    });
    give(delegate, session, task, state, page);
    SGDisposition release = nil;
    NSURLSessionResponseDisposition choice;
    @synchronized (state) {
        state.bodyGiven = YES;
        choice = state.choice;
        if (state.chose) release = takeHandler(state);
    }
    if (release) release(choice);
}

// The reply queue, when the chain has answered for a held task. A task that ended meanwhile gets nothing.
static void answerHeld(id delegate, NSURLSession *session, NSURLSessionDataTask *task, SGLyricsTaskState *state,
                       SGLyricsResult *chain, NSURLResponse *response, SGDisposition handler, SGForwardResponse forward) {
    BOOL ended, cancelled = NO;
    @synchronized (state) {
        ended = state.ended;
        if (!ended) cancelled = task.state == NSURLSessionTaskStateCanceling || task.state == NSURLSessionTaskStateCompleted;
        if (!ended && !cancelled) {
            state.held = NO;
            state.delivering = YES;
        }
    }
    if (ended || cancelled) {
        SGLog(@"lyrics: the request for %@ ended before the sources answered, nothing delivered", state.track);
        // URLSession holds the end of a canceled task back until it has a disposition.
        if (cancelled) handler(NSURLSessionResponseCancel);
        return;
    }
    if (state.kind == SGLyricsTaskDonor) answerDonor(task, state, chain, response, handler, forward);
    else answerMissing(delegate, session, task, state, chain, response, handler, forward);
    @synchronized (state) { state.delivering = NO; }
}

static void receivedResponse(id delegate, NSURLSession *session, NSURLSessionDataTask *task, NSURLResponse *response,
                             SGDisposition handler, SGForwardResponse forward) {
    BOOL known = objc_getAssociatedObject(task, &kStateKey) != nil;
    // A task this file has not taken yet is left alone when EeveeSpotify answers lyrics, even if it
    // loaded after the hooks were installed. A task already held finishes on this file's terms.
    if (!known && SGLyricsStandAsideForEevee()) {
        forward(response, handler);
        return;
    }
    if (known) {
        forwardReply(forward, response, handler);
        return;
    }
    SGLyricsTaskState *state = classify(task, response);
    BOOL held = state.held;
    objc_setAssociatedObject(task, &kStateKey, state ?: NSNull.null, OBJC_ASSOCIATION_RETAIN);
    if (!held) {
        if (state) forwardReply(forward, response, handler);
        else forward(response, handler);
        return;
    }
    SGLyricsFetch(state.track, ^(SGLyricsResult *chain) {
        dispatch_async(replyQueue(), ^{
            answerHeld(delegate, session, task, state, chain, response, handler, forward);
        });
    });
}

static BOOL forwardsData(NSURLSessionTask *task, NSData *data) {
    SGLyricsTaskState *state = stateOf(task);
    if (!state) return YES;
    @synchronized (state) {
        if (data == state.handing) return YES;
        if (state.body) {
            [state.body appendData:data];
            return NO;
        }
        return !state.dropping;
    }
}

// The reply queue.
static void finishSpotify(id delegate, NSURLSession *session, NSURLSessionDataTask *task, SGLyricsTaskState *state,
                          NSData *body, NSError *error, SGForwardEnd forward) {
    if (error) {
        forward(error);
        return;
    }
    if (isJSON(body)) {
        give(delegate, session, task, state, body);
        forward(nil);
        return;
    }
    SGLyricsFetch(state.track, ^(SGLyricsResult *chain) {
        dispatch_async(replyQueue(), ^{
            NSData *page = decide(state.track, chain, body, NO, coloursIn(body));
            give(delegate, session, task, state, page ?: body);
            forward(nil);
        });
    });
}

// The reply queue.
static void finishDonor(id delegate, NSURLSession *session, NSURLSessionDataTask *task, SGLyricsTaskState *state,
                        NSData *body, NSError *error, SGForwardEnd forward) {
    SGLyricsResult *chain;
    @synchronized (state) { chain = state.chain; }
    if (error || !chain) {
        forward(error);
        return;
    }
    // The donor's colors are the track's own only when they were worked out from its artwork.
    NSData *page = decide(state.track, chain, nil, YES, state.artwork ? coloursIn(body) : nil);
    if (!page) {
        SGLog(@"lyrics: no source has lyrics for %@ any more, its request fails", state.track);
        NSString *reason = [NSString stringWithFormat:@"No lyrics source has lyrics for %@", state.track];
        forward([NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorResourceUnavailable userInfo:@{NSLocalizedDescriptionKey: reason}]);
        return;
    }
    give(delegate, session, task, state, page);
    forward(nil);
}

static void completed(id delegate, NSURLSession *session, NSURLSessionTask *task, NSError *error, SGForwardEnd forward) {
    SGLyricsTaskState *state = stateOf(task);
    if (!state) {
        forward(error);
        return;
    }
    NSURLSessionDataTask *dataTask = (NSURLSessionDataTask *)task;
    NSData *body;
    BOOL held, delivering;
    @synchronized (state) {
        body = state.body;
        state.body = nil;
        held = state.held;
        delivering = state.delivering;
        state.ended = YES;
    }
    if (state.kind == SGLyricsTaskCardList) {
        void (^deliver)(void) = ^{
            if (!error) give(delegate, session, dataTask, state, amendedCardList(body, state.track));
            forward(error);
        };
        if ([NSThread isMainThread]) dispatch_async(replyQueue(), deliver);
        else deliver();
    } else if (state.kind == SGLyricsTaskSpotify) {
        dispatch_async(replyQueue(), ^{
            finishSpotify(delegate, session, dataTask, state, body, error, forward);
        });
    } else if (held) {
        // Ended while the sources walk: the end goes through now, and their answer to nobody.
        forwardEnd(forward, error);
    } else if (state.kind == SGLyricsTaskDonor) {
        dispatch_async(replyQueue(), ^{
            finishDonor(delegate, session, dataTask, state, body, error, forward);
        });
    } else if (delivering) {
        // Behind the response and body the reply queue is handing over.
        dispatch_async(replyQueue(), ^{ forward(error); });
    } else {
        forwardEnd(forward, error);
    }
}

#pragma mark - hooks

%group SGLyricsReplies

%hook SPTDataLoaderService
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(SGDisposition)handler {
    receivedResponse(self, session, task, response, handler, ^(NSURLResponse *given, SGDisposition then) {
        %orig(session, task, given, then);
    });
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (forwardsData(task, data)) %orig;
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    completed(self, session, task, error, ^(NSError *given) {
        %orig(session, task, given);
    });
}
%end

%hook _TtC26Connectivity_HttpClientKit20HttpClientURLSession
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(SGDisposition)handler {
    receivedResponse(self, session, task, response, handler, ^(NSURLResponse *given, SGDisposition then) {
        %orig(session, task, given, then);
    });
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (forwardsData(task, data)) %orig;
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    completed(self, session, task, error, ^(NSError *given) {
        %orig(session, task, given);
    });
}
%end

%end

%group SGLyricsEveryTrack

%hook SPTPlayerTrack
- (NSDictionary *)metadata {
    NSDictionary *metadata = %orig;
    NSString *track = trackOf(self);
    if (!track) return metadata;
    BOOL has = [@"true" isEqual:metadata[@"has_lyrics"]];
    SGLyricsNoteSpotifyHas(track, has);
    SGKaraokeRememberTrack(self);
    if (has || !SGLyricsMayHave(track)) return metadata;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"lyrics: has_lyrics forced on, first for spotify:track:%@", track); });
    NSMutableDictionary *forced = metadata ? [metadata mutableCopy] : [NSMutableDictionary dictionary];
    forced[@"has_lyrics"] = @"true";
    return forced;
}
%end

%hook NSURLSession
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request {
    return %orig(donorRequestFor(request) ?: request);
}
%end

%end

%group SGLyricsLocalSession

%hook __NSURLSessionLocal
- (NSURLSessionDataTask *)dataTaskWithRequest:(NSURLRequest *)request {
    return %orig(donorRequestFor(request) ?: request);
}
%end

%end

%ctor {
    SGLyricsMigrateLegacyKeys();
    if (!SGLyricsEnabled()) return;
    %init(SGLyricsReplies);
    BOOL everyTrack = SGFlag(SGKeyLyricsAllTracks, NO);
    if (everyTrack) {
        SEL selector = @selector(dataTaskWithRequest:);
        Class local = objc_getClass("__NSURLSessionLocal");
        Method own = local ? ownMethod(local, selector) : NULL;
        BOOL hookLocal = own && method_getImplementation(own) != method_getImplementation(class_getInstanceMethod(NSURLSession.class, selector));
        %init(SGLyricsEveryTrack);
        if (hookLocal) %init(SGLyricsLocalSession);
    }
    SGLog(@"lyrics: sources %@, every track %@", [SGLyricsOrder() componentsJoinedByString:@", "], everyTrack ? @"on" : @"off");
    SGRequireClasses(@[@"SPTPlayerTrack", @"SPTDataLoaderService", @"_TtC26Connectivity_HttpClientKit20HttpClientURLSession"]);
}
