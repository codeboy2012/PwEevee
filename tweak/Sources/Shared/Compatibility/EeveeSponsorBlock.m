// SponsorBlock reporting, the last two rows that used to open EeveeSpotify's own settings:
// "Mark a segment" and "SponsorBlock account and drafts".
//
// The storage is EeveeSpotify's, byte for byte: sponsorBlockPendingSegments is JSON Data keyed by episode
// with SponsorBlockPendingSegment values (its createdAt is a Date, which JSONEncoder writes as seconds since
// 2001), sponsorBlockUserID is the 36-character ID it sends, sponsorBlockHiddenSegments is a plain string
// array, and sponsorBlockMySubmissions is the Codable local-submission dictionary its skipper merges into the
// episode. The submit request is its POST /api/skipSegments body, including service=Spotify and the segments
// array form the server requires.
#import "EeveeSponsorBlock.h"
#import "Mods.h"
#import "Core/SGLog.h"
#import "Headers/SPTPlayer.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"

// Declared by Shared/Lyrics/Lyrics.h; importing that whole header here would only be for this one function.
id SGKaraokePlayer(void);

static NSString *const SGBPendingKey = @"sponsorBlockPendingSegments";
static NSString *const SGBSubmissionsKey = @"sponsorBlockMySubmissions";
static NSString *const SGBHiddenKey = @"sponsorBlockHiddenSegments";
static NSString *const SGBUserKey = @"sponsorBlockUserID";
static NSString *const SGBOptionsKey = @"sponsorBlockOptions";
static NSString *const SGBServerDefault = @"https://sponsor.ajay.app";

#pragma mark - storage

static NSUserDefaults *SGBStore(void) {
    return NSUserDefaults.standardUserDefaults;
}

static void SGBPost(NSString *name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
}

static id SGBJSON(NSString *key) {
    id stored = [SGBStore() objectForKey:key];
    if ([stored isKindOfClass:NSDictionary.class] || [stored isKindOfClass:NSArray.class]) return stored;
    NSData *data = [stored isKindOfClass:NSData.class] ? stored
                 : [stored isKindOfClass:NSString.class] ? [stored dataUsingEncoding:NSUTF8StringEncoding] : nil;
    return data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL] : nil;
}

static BOOL SGBWriteJSON(NSString *key, id object) {
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:&error];
    if (!data) {
        SGLog(@"sponsorblock: cannot encode %@: %@", key, error.localizedDescription);
        return NO;
    }
    [SGBStore() setObject:data forKey:key];
    return YES;
}

static NSMutableDictionary *SGBPendingAll(void) {
    id value = SGBJSON(SGBPendingKey);
    if (![value isKindOfClass:NSDictionary.class]) return [NSMutableDictionary dictionary];
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (id episode in value) {
        id list = value[episode];
        if (![episode isKindOfClass:NSString.class] || ![list isKindOfClass:NSArray.class]) continue;
        NSMutableArray *drafts = [NSMutableArray array];
        for (id draft in list) if ([draft isKindOfClass:NSDictionary.class]) [drafts addObject:[draft mutableCopy]];
        all[episode] = drafts;
    }
    return all;
}

static void SGBWritePending(NSDictionary *all) {
    if (SGBWriteJSON(SGBPendingKey, all)) {
        SGBPost(@"EeveeSponsorBlockPendingChanged");
        SGBPost(SGEeveeSettingsChangedNotification);
    }
}

static NSArray<NSDictionary *> *SGBPendingFor(NSString *episode) {
    NSArray *list = SGBPendingAll()[episode];
    return [list isKindOfClass:NSArray.class] ? list : @[];
}

static BOOL SGBDraftReady(NSDictionary *draft) {
    id end = draft[@"end"];
    return [end isKindOfClass:NSNumber.class] && [end doubleValue] > [draft[@"start"] doubleValue];
}

static void SGBUpsertPending(NSMutableDictionary *draft) {
    NSString *episode = draft[@"episodeID"];
    NSString *identifier = draft[@"id"];
    if (![episode isKindOfClass:NSString.class] || ![identifier isKindOfClass:NSString.class]) return;
    NSMutableDictionary *all = SGBPendingAll();
    NSMutableArray *list = [all[episode] isKindOfClass:NSMutableArray.class] ? all[episode] : [NSMutableArray array];
    NSUInteger index = NSNotFound;
    for (NSUInteger i = 0; i < list.count; i++) {
        if ([list[i][@"id"] isEqual:identifier]) { index = i; break; }
    }
    if (index == NSNotFound) [list addObject:draft];
    else list[index] = draft;
    all[episode] = list;
    SGBWritePending(all);
}

static void SGBRemovePending(NSString *identifier, NSString *episode) {
    if (!identifier.length || !episode.length) return;
    NSMutableDictionary *all = SGBPendingAll();
    NSMutableArray *list = [all[episode] isKindOfClass:NSMutableArray.class] ? all[episode] : nil;
    if (!list) return;
    for (NSInteger i = (NSInteger)list.count - 1; i >= 0; i--) {
        if ([list[(NSUInteger)i][@"id"] isEqual:identifier]) [list removeObjectAtIndex:(NSUInteger)i];
    }
    if (list.count) all[episode] = list;
    else [all removeObjectForKey:episode];
    SGBWritePending(all);
}

static NSArray<NSString *> *SGBHidden(void) {
    NSArray *plain = [SGBStore() stringArrayForKey:SGBHiddenKey];
    if (plain) return plain;
    id value = SGBJSON(SGBHiddenKey);
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSString *> *hidden = [NSMutableArray array];
    for (id item in value) if ([item isKindOfClass:NSString.class]) [hidden addObject:item];
    return hidden;
}

static void SGBWriteHidden(NSArray<NSString *> *hidden) {
    [SGBStore() setObject:hidden forKey:SGBHiddenKey];
    SGBPost(@"EeveeSponsorBlockHiddenChanged");
    SGBPost(SGEeveeSettingsChangedNotification);
}

static NSMutableDictionary *SGBSubmissionsAll(void) {
    id value = SGBJSON(SGBSubmissionsKey);
    if (![value isKindOfClass:NSDictionary.class]) return [NSMutableDictionary dictionary];
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (id episode in value) {
        id list = value[episode];
        if (![episode isKindOfClass:NSString.class] || ![list isKindOfClass:NSArray.class]) continue;
        NSMutableArray *segments = [NSMutableArray array];
        for (id segment in list) if ([segment isKindOfClass:NSDictionary.class]) [segments addObject:[segment mutableCopy]];
        all[episode] = segments;
    }
    return all;
}

static void SGBWriteSubmissions(NSDictionary *all) {
    if (SGBWriteJSON(SGBSubmissionsKey, all)) {
        SGBPost(@"EeveeSponsorBlockMySubmissionsChanged");
        SGBPost(SGEeveeSettingsChangedNotification);
    }
}

static NSNumber *SGBDateStamp(void) {
    return @([NSDate.date timeIntervalSinceReferenceDate]);
}

static NSString *SGBNewUUID(void) {
    return NSUUID.UUID.UUIDString;
}

static NSString *SGBFreshUserID(void) {
    static NSString *const alphabet = @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    NSMutableString *fresh = [NSMutableString stringWithCapacity:36];
    for (NSInteger i = 0; i < 36; i++) [fresh appendFormat:@"%C", [alphabet characterAtIndex:arc4random_uniform((uint32_t)alphabet.length)]];
    return fresh;
}

static NSString *SGBUserID(void) {
    NSString *stored = [SGBStore() stringForKey:SGBUserKey];
    if (stored.length >= 32) return stored;
    NSString *fresh = SGBFreshUserID();
    [SGBStore() setObject:fresh forKey:SGBUserKey];
    return fresh;
}

static void SGBSetUserID(NSString *identifier) {
    [SGBStore() setObject:identifier forKey:SGBUserKey];
    SGBPost(SGEeveeSettingsChangedNotification);
}

static NSDictionary *SGBOptions(void) {
    id value = SGBJSON(SGBOptionsKey);
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static NSString *SGBServer(void) {
    NSString *server = SGBOptions()[@"serverURL"];
    if (![server isKindOfClass:NSString.class] || !server.length) return SGBServerDefault;
    return server;
}

#pragma mark - categories and formatting

static NSArray<NSString *> *SGBCategories(void) {
    return @[@"sponsor", @"selfpromo", @"interaction", @"intro", @"outro", @"preview", @"hook", @"filler", @"exclusive_access"];
}

static NSString *SGBName(NSString *category) {
    NSDictionary *names = @{@"sponsor": @"Sponsor", @"selfpromo": @"Self-Promo", @"interaction": @"Interaction",
                            @"intro": @"Intro", @"outro": @"Outro", @"preview": @"Preview", @"hook": @"Hook",
                            @"filler": @"Filler", @"exclusive_access": @"Exclusive Access"};
    return names[category] ?: category;
}

static NSString *SGBTime(double seconds) {
    if (!isfinite(seconds) || seconds < 0) seconds = 0;
    NSInteger whole = (NSInteger)floor(seconds);
    NSInteger hours = whole / 3600, minutes = (whole % 3600) / 60;
    double secs = seconds - hours * 3600 - minutes * 60;
    if (hours) return [NSString stringWithFormat:@"%ld:%02ld:%05.2f", (long)hours, (long)minutes, secs];
    return [NSString stringWithFormat:@"%ld:%05.2f", (long)minutes, secs];
}

static double SGBNumber(id value, double fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : fallback;
}

#pragma mark - player

static SPTPlayerState *SGBState(void) {
    SPTPlayerState *state = SGPlayerState();
    if (state) return state;
    id player = SGKaraokePlayer();
    if ([player respondsToSelector:@selector(state)]) return [(id<SPTPlayer>)player state];
    return nil;
}

static NSString *SGBEpisodeID(SPTPlayerState *state) {
    NSString *uri = SGURIString(state.track.URI);
    if (![uri isKindOfClass:NSString.class] || !uri.length) return nil;
    if ([uri hasPrefix:@"spotify:episode:"]) return [uri substringFromIndex:@"spotify:episode:".length];
    NSRange marker = [uri rangeOfString:@"/episode/"];
    if (marker.location == NSNotFound) return nil;
    NSString *rest = [uri substringFromIndex:NSMaxRange(marker)];
    return [rest componentsSeparatedByString:@"?"].firstObject;
}

static double SGBSeconds(double raw) {
    return isfinite(raw) && raw > 0 ? raw : 0;
}

static double SGBPosition(SPTPlayerState *state) {
    return SGBSeconds([state respondsToSelector:@selector(position)] ? state.position : 0);
}

static double SGBDuration(SPTPlayerState *state) {
    return SGBSeconds([state respondsToSelector:@selector(duration)] ? state.duration : 0);
}

#pragma mark - alerts

static void SGBTellThen(NSString *title, NSString *message, void (^done)(void)) {
    void (^present)(void) = ^{
        UIViewController *host = SGTopController();
        if (!host) { if (done) done(); return; }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (done) done();
        }]];
        [host presentViewController:alert animated:YES completion:nil];
    };
    // A mark action runs on the main thread. Presenting at once keeps the next tap from racing the alert.
    if (NSThread.isMainThread) present();
    else dispatch_async(dispatch_get_main_queue(), present);
}

static void SGBTell(NSString *title, NSString *message) {
    SGBTellThen(title, message, nil);
}

// The first mark's short, non-blocking confirmation. A modal here would make the user dismiss it
// before marking the end, and a quick second tap could race the alert onto the form.
static void SGBToast(NSString *message) {
    if (!message.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *top = SGTopController();
        UIWindow *window = top.view.window;
        if (!window) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:UIWindowScene.class]) continue;
                for (UIWindow *candidate in ((UIWindowScene *)scene).windows) if (candidate.isKeyWindow) { window = candidate; break; }
                if (window) break;
            }
        }
        if (!window) return;
        UIFont *font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        CGFloat maxWidth = MIN(320, window.bounds.size.width - 48);
        CGRect rect = [message boundingRectWithSize:CGSizeMake(maxWidth - 32, CGFLOAT_MAX)
            options:NSStringDrawingUsesLineFragmentOrigin
            attributes:@{NSFontAttributeName: font}
            context:nil];
        UILabel *label = [UILabel new];
        label.font = font;
        label.textColor = UIColor.whiteColor;
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 0;
        label.text = message;
        label.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.96];
        label.layer.cornerRadius = 14;
        label.layer.masksToBounds = YES;
        label.frame = CGRectMake(0, 0, ceil(rect.size.width) + 32, ceil(rect.size.height) + 24);
        label.center = CGPointMake(window.bounds.size.width / 2, window.bounds.size.height - window.safeAreaInsets.bottom - 96);
        label.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        label.userInteractionEnabled = NO;
        label.alpha = 0;
        [window addSubview:label];
        [UIView animateWithDuration:0.18 animations:^{ label.alpha = 1; } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.25 animations:^{ label.alpha = 0; } completion:^(BOOL done) { [label removeFromSuperview]; }];
            });
        }];
    });
}

static void SGBConfirm(NSString *title, NSString *message, NSString *confirm, void (^act)(void)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *host = SGTopController();
        if (!host) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:confirm style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            if (act) act();
        }]];
        [host presentViewController:alert animated:YES completion:nil];
    });
}

static UINavigationController *SGBNavigationForPage(UIViewController *page) {
    UINavigationController *navigation = page.navigationController;
    if (navigation) return navigation;
    if ([page.parentViewController isKindOfClass:UINavigationController.class]) return (UINavigationController *)page.parentViewController;
    UIViewController *top = SGTopController();
    if ([top isKindOfClass:UINavigationController.class] && ((UINavigationController *)top).topViewController == page) {
        return (UINavigationController *)top;
    }
    return nil;
}

static void SGBClosePresenter(UIViewController *presenter) {
    if (!presenter) return;
    UIViewController *presented = presenter.presentedViewController;
    if (presented) {
        if ([presented isKindOfClass:UINavigationController.class]) {
            UINavigationController *navigation = (UINavigationController *)presented;
            if ([navigation.topViewController.restorationIdentifier isEqualToString:@"SGEeveeSponsorSubmit"]) {
                [presenter dismissViewControllerAnimated:YES completion:nil];
            }
        }
        return;
    }
    UINavigationController *navigation = presenter.navigationController;
    if (navigation && [navigation.topViewController.restorationIdentifier isEqualToString:@"SGEeveeSponsorSubmit"]) {
        [navigation popViewControllerAnimated:YES];
    }
}

static void SGBClosePage(UIViewController *page, UIViewController *presenter) {
    if (!page) {
        SGBClosePresenter(presenter);
        return;
    }
    UINavigationController *navigation = SGBNavigationForPage(page);
    if (navigation && navigation.topViewController == page) {
        if (navigation.viewControllers.count > 1) {
            [navigation popViewControllerAnimated:YES];
            return;
        }
        UIViewController *owner = navigation.presentingViewController ?: presenter;
        if (owner && owner.presentedViewController == navigation) {
            [owner dismissViewControllerAnimated:YES completion:nil];
            return;
        }
        [navigation dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    if (presenter && presenter.presentedViewController) {
        SGBClosePresenter(presenter);
        return;
    }
    if (page.presentingViewController) {
        [page.presentingViewController dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    [page dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - network

static NSURLSession *SGBSession(void) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        configuration.timeoutIntervalForRequest = 10;
        configuration.timeoutIntervalForResource = 12;
        configuration.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        session = [NSURLSession sessionWithConfiguration:configuration];
    });
    return session;
}

static void SGBSubmit(NSString *episode, double start, double end, NSString *category, double duration,
                      void (^done)(BOOL ok, NSString *error)) {
    NSURLComponents *components = [NSURLComponents componentsWithString:[SGBServer() stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
    if (!components) { done(NO, @"The SponsorBlock server URL is not valid."); return; }
    components.path = @"/api/skipSegments";
    components.query = nil;
    NSMutableDictionary *body = [@{
        @"service": @"Spotify",
        @"videoID": episode,
        @"userID": SGBUserID(),
        @"segments": @[@{@"segment": @[@(start), @(end)], @"category": category, @"actionType": @"skip"}],
        @"userAgent": [NSString stringWithFormat:@"EeveeSpotify/%@", SGEeveeSpotifyVersion() ?: @"3.6.0"],
    } mutableCopy];
    if (duration > 0) body[@"videoDuration"] = @(duration);
    NSError *error = nil;
    NSData *payload = [NSJSONSerialization dataWithJSONObject:body options:0 error:&error];
    if (!payload || !components.URL) { done(NO, @"Could not build the SponsorBlock request."); return; }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:components.URL];
    request.HTTPMethod = @"POST";
    request.HTTPBody = payload;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:body[@"userAgent"] forHTTPHeaderField:@"User-Agent"];
    [request setValue:@"EeveeSpotify-SponsorBlock/1" forHTTPHeaderField:@"X-CLIENT-NAME"];
    SGLog(@"[SPONSORBLOCK] submit %@ %@ %@ -> %@", episode, SGBTime(start), SGBTime(end), components.URL);
    [[SGBSession() dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *transport) {
        NSString *detail = nil;
        BOOL ok = NO;
        if (transport) {
            detail = transport.localizedDescription;
        } else if ([response isKindOfClass:NSHTTPURLResponse.class]) {
            NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
            ok = status >= 200 && status < 300;
            if (!ok) {
                NSString *text = data.length ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
                detail = text.length ? [NSString stringWithFormat:@"HTTP %ld: %@", (long)status, [text substringToIndex:MIN(text.length, 300)]]
                                     : [NSString stringWithFormat:@"HTTP %ld", (long)status];
            }
        } else {
            detail = @"No answer from the SponsorBlock server.";
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(ok, detail); });
    }] resume];
}

#pragma mark - submission form

static UIViewController *SGEeveeSponsorSubmitPage(NSDictionary *draft, double duration, UIViewController *presenter) {
    NSString *episode = draft[@"episodeID"];
    NSString *identifier = [draft[@"id"] isKindOfClass:NSString.class] ? draft[@"id"] : SGBNewUUID();
    NSString *initialCategory = [draft[@"category"] isKindOfClass:NSString.class] ? draft[@"category"] : @"sponsor";
    if (![SGBCategories() containsObject:initialCategory]) initialCategory = @"sponsor";
    double requestedStart = SGBNumber(draft[@"start"], 0);
    BOOL hasEnd = [draft[@"end"] isKindOfClass:NSNumber.class];
    double requestedEnd = hasEnd ? SGBNumber(draft[@"end"], requestedStart + 30) : requestedStart + 30;
    double safeDuration = isfinite(duration) && duration > 0 ? MAX(duration, 1.0) : 0;
    double cap = safeDuration > 0 ? safeDuration : MAX(MAX(1.0, requestedEnd), requestedStart + 30.0);
    double start = MIN(MAX(0, requestedStart), cap);
    double end = MIN(MAX(hasEnd ? requestedEnd : start + 30, start + 0.1), cap);
    if (end < start) end = start;
    __block double chosenStart = start, chosenEnd = end;
    __block NSString *chosenCategory = initialCategory;
    __block double actualDuration = safeDuration;
    __block BOOL submitting = NO;
    __weak SGModPage *weakPage = nil;
    __weak UIViewController *weakPresenter = presenter;
    id createdAt = [draft[@"createdAt"] isKindOfClass:NSNumber.class] ? draft[@"createdAt"] : SGBDateStamp();

    SGModRow *startRow = SGSliderRow(@"Start", @"Where the segment begins", 0, cap, 0.1, ^double { return chosenStart; },
        ^(double value) { chosenStart = value; }, ^NSString *(double value) { return SGBTime(value); });
    startRow.symbol = @"arrow.right.to.line";
    SGModRow *endRow = SGSliderRow(@"End", @"Where the segment ends", 0, cap, 0.1, ^double { return chosenEnd; },
        ^(double value) { chosenEnd = value; }, ^NSString *(double value) { return SGBTime(value); });
    endRow.symbol = @"arrow.left.to.line";
    NSMutableArray<NSString *> *categoryNames = [NSMutableArray array];
    for (NSString *key in SGBCategories()) [categoryNames addObject:SGBName(key)];
    SGModRow *categoryRow = SGMenuRow(@"Category", categoryNames,
        ^NSString *{ return SGBName(chosenCategory); },
        ^(NSInteger index) {
            NSArray<NSString *> *categories = SGBCategories();
            if (index >= 0 && (NSUInteger)index < categories.count) chosenCategory = categories[(NSUInteger)index];
            [weakPage.tableView reloadData];
        });
    categoryRow.symbol = @"tag";
    SGModRow *durationRow = SGStatRow(@"Duration", ^NSString *{ return SGBTime(fabs(chosenEnd - chosenStart)); });
    durationRow.symbol = @"clock";
    SGModRow *reverseWarning = SGActionRow(@"End is before start", @"Saving swaps these values; submitting waits until the end is after the start.", nil);
    reverseWarning.symbol = @"arrow.left.arrow.right";
    reverseWarning.color = UIColor.orangeColor;
    reverseWarning.visible = ^BOOL { return chosenEnd < chosenStart; };
    SGModRow *shortWarning = SGActionRow(@"Segment is too short", @"Move the start and end apart by more than 0.3 seconds.", nil);
    shortWarning.symbol = @"exclamationmark.triangle";
    shortWarning.color = SGRed();
    shortWarning.visible = ^BOOL { return fabs(chosenEnd - chosenStart) <= 0.3; };

    void (^reloadPage)(void) = ^{ [weakPage.tableView reloadData]; };
    void (^nudge)(BOOL, double) = ^(BOOL isStart, double delta) {
        if (isStart) chosenStart = MIN(MAX(0, chosenStart + delta), cap);
        else chosenEnd = MIN(MAX(0, chosenEnd + delta), cap);
        reloadPage();
    };
    void (^showAdjust)(BOOL) = ^(BOOL isStart) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:(isStart ? @"Adjust start" : @"Adjust end")
            message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        void (^add)(NSString *, double) = ^(NSString *label, double delta) {
            [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                nudge(isStart, delta);
            }]];
        };
        add(@"−5 seconds", -5);
        add(@"−1 second", -1);
        add(@"−0.1 seconds", -0.1);
        add(@"+0.1 seconds", 0.1);
        add(@"+1 second", 1);
        add(@"+5 seconds", 5);
        [sheet addAction:[UIAlertAction actionWithTitle:@"Set to playhead now" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            SPTPlayerState *state = SGBState();
            if (!state || ![SGBEpisodeID(state) isEqualToString:episode]) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    SGBTell(@"Another episode", @"Play this episode to use its playhead.");
                });
                return;
            }
            double live = SGBPosition(state);
            if (safeDuration > 0) live = MIN(live, cap);
            if (isStart) chosenStart = live;
            else chosenEnd = live;
            reloadPage();
        }]];
        if (!isStart) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"Set to start +30 seconds" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                chosenEnd = MIN(cap, chosenStart + 30);
                reloadPage();
            }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        UIViewController *host = weakPage ?: SGTopController();
        UIPopoverPresentationController *popover = sheet.popoverPresentationController;
        if (popover) {
            popover.sourceView = host.view;
            popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
        }
        [host presentViewController:sheet animated:YES completion:nil];
    };
    SGModRow *adjustStart = SGActionRow(@"Adjust start", @"±5s, ±1s, ±0.1s, or the current playhead", ^{ showAdjust(YES); });
    adjustStart.symbol = @"arrow.right.to.line";
    SGModRow *adjustEnd = SGActionRow(@"Adjust end", @"±5s, ±1s, ±0.1s, the playhead, or start +30s", ^{ showAdjust(NO); });
    adjustEnd.symbol = @"arrow.left.to.line";

    SGModRow *save = SGActionRow(@"Save draft", @"Keep this segment on this iPhone", ^{
        if (submitting) return;
        double lo = MIN(chosenStart, chosenEnd), hi = MAX(chosenStart, chosenEnd);
        NSMutableDictionary *copy = [draft mutableCopy];
        copy[@"id"] = identifier;
        copy[@"episodeID"] = episode;
        copy[@"start"] = @(lo);
        copy[@"end"] = @(hi);
        copy[@"category"] = chosenCategory;
        copy[@"actionType"] = @"skip";
        copy[@"createdAt"] = createdAt;
        SGBUpsertPending(copy);
        SGBClosePage(weakPage, weakPresenter);
    });
    save.symbol = @"tray.and.arrow.down";
    SGModRow *submit = SGActionRow(@"Submit segment", @"Send this podcast segment to SponsorBlock", ^{
        if (submitting) return;
        if (chosenEnd < chosenStart) {
            SGBTell(@"End is before start", @"Move the end after the start before submitting.");
            return;
        }
        double lo = MIN(chosenStart, chosenEnd), hi = MAX(chosenStart, chosenEnd);
        if (hi <= lo + 0.3) {
            SGBTell(@"Segment too short", @"Move the start and end apart by more than 0.3 seconds.");
            return;
        }
        NSMutableDictionary *copy = [draft mutableCopy];
        copy[@"id"] = identifier;
        copy[@"episodeID"] = episode;
        copy[@"start"] = @(lo);
        copy[@"end"] = @(hi);
        copy[@"category"] = chosenCategory;
        copy[@"actionType"] = @"skip";
        copy[@"createdAt"] = createdAt;
        SGBUpsertPending(copy);
        NSString *submittedCategory = [chosenCategory copy];
        submitting = YES;
        [weakPage.tableView reloadData];
        SGBSubmit(episode, lo, hi, submittedCategory, actualDuration, ^(BOOL ok, NSString *error) {
            submitting = NO;
            BOOL visible = (weakPage && weakPage.viewIfLoaded.window != nil) || (weakPresenter && weakPresenter.viewIfLoaded.window != nil);
            if (!ok) {
                [weakPage.tableView reloadData];
                if (visible) SGBTell(@"Could not submit", error ?: @"SponsorBlock did not accept the segment.");
                return;
            }
            SGBRemovePending(identifier, episode);
            NSMutableDictionary *all = SGBSubmissionsAll();
            NSMutableArray *list = [all[episode] isKindOfClass:NSMutableArray.class] ? all[episode] : [NSMutableArray array];
            [list addObject:@{@"id": SGBNewUUID(), @"episodeID": episode, @"start": @(lo), @"end": @(hi),
                              @"category": submittedCategory, @"createdAt": SGBDateStamp()}];
            all[episode] = list;
            SGBWriteSubmissions(all);
            [weakPage.tableView reloadData];
            if (visible) {
                // Close first, then confirm on the page underneath; a modal left open here is a dead end.
                SGBClosePage(weakPage, weakPresenter);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    SGBTell(@"Submitted", @"SponsorBlock accepted the segment.");
                });
            }
        });
    });
    submit.symbol = @"paperplane";
    submit.value = ^NSString *{ return submitting ? @"Sending…" : nil; };
    submit.enabled = ^BOOL { return !submitting; };
    save.enabled = ^BOOL { return !submitting; };
    SGModRow *discard = SGActionRow(@"Discard draft", @"Delete this segment without submitting", ^{
        if (submitting) return;
        SGBConfirm(@"Discard this draft?", @"The segment is removed from this iPhone.", @"Discard", ^{
            SGBRemovePending(identifier, episode);
            SGBClosePage(weakPage, weakPresenter);
        });
    });
    discard.symbol = @"trash";
    discard.color = SGRed();
    discard.enabled = ^BOOL { return !submitting; };

    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Report Segment"
        intro:[NSString stringWithFormat:@"Episode %@. Both times can be changed before submitting.", episode]
        sections:@[SGSection(@"Times", @[startRow, endRow, durationRow, reverseWarning, shortWarning]),
                    SGSection(@"Adjust", @[adjustStart, adjustEnd]),
                    SGSection(@"Category", @[categoryRow]),
                    SGNotedSection(nil, @[submit, save], @"Submitted segments are stored as skip segments on this client."),
                    SGSection(nil, @[discard])]
        footer:@"SponsorBlock submissions are public on sponsor.ajay.app and subject to its review."];
    page.restorationIdentifier = @"SGEeveeSponsorSubmit";
    weakPage = page;
    return page;
}

#pragma mark - mark a segment

void SGEeveeSponsorMarkNow(void) {
    SPTPlayerState *state = SGBState();
    if (!state) {
        SGBTell(@"Nothing is playing", @"Start a podcast episode, then mark the segment while it plays.");
        return;
    }
    NSString *episode = SGBEpisodeID(state);
    if (!episode.length) {
        SGBTell(@"Only podcast episodes", @"SponsorBlock marks segments on podcast episodes, not music tracks.");
        return;
    }
    double duration = SGBDuration(state);
    double position = SGBPosition(state);
    if (duration > 0) position = MIN(position, duration);
    NSArray<NSDictionary *> *pending = SGBPendingFor(episode);
    NSMutableDictionary *active = nil;
    for (NSDictionary *draft in pending) if (!SGBDraftReady(draft)) { active = [draft mutableCopy]; break; }
    NSMutableDictionary *draft;
    if (active) {
        draft = active;
        draft[@"end"] = @(MAX(position, SGBNumber(draft[@"start"], 0) + 0.1));
    } else {
        draft = [@{@"id": SGBNewUUID(), @"episodeID": episode, @"start": @(MAX(0, position)),
                   @"category": @"sponsor", @"actionType": @"skip", @"createdAt": SGBDateStamp()} mutableCopy];
    }
    SGBUpsertPending(draft);
    if (!active) {
        SGBToast([NSString stringWithFormat:@"Start set at %@ · mark again to set the end", SGBTime(position)]);
        return;
    }
    UIViewController *host = SGTopController();
    UIViewController *page = SGEeveeSponsorSubmitPage(draft, duration, host);
    if (host) SGShowPage(host, page);
}

#pragma mark - account and drafts

@interface SGEeveeSponsorAccountController : SGModPage
@end

@implementation SGEeveeSponsorAccountController

- (instancetype)init {
    return [super initWithTitle:@"SponsorBlock account"
        intro:@"The ID SponsorBlock sends with your submissions, drafts saved on this iPhone, and hidden segments."
        sections:@[] footer:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(storeChanged:) name:@"EeveeSponsorBlockPendingChanged" object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(storeChanged:) name:@"EeveeSponsorBlockHiddenChanged" object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)storeChanged:(NSNotification *)note {
    [self rebuild];
}

- (void)viewWillAppear:(BOOL)animated {
    [self rebuild];
    [super viewWillAppear:animated];
}

- (void)rebuild {
    [self replaceSections:[self sections]];
}

- (NSArray<SGModSection *> *)sections {
    __weak SGEeveeSponsorAccountController *weakSelf = self;
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];

    SGModRow *identity = SGActionRow(@"SponsorBlock ID", @"Tap to copy the ID sent with submissions", ^{
        UIPasteboard.generalPasteboard.string = SGBUserID();
        SGBTell(@"Copied", @"The SponsorBlock ID is on the clipboard.");
    });
    identity.symbol = @"person.text.rectangle";
    SGModRow *regenerate = SGActionRow(@"Regenerate ID", @"Start a fresh local SponsorBlock identity", ^{
        SGBConfirm(@"Regenerate SponsorBlock ID?", @"Your existing submissions stay on the server under the old ID; new ones use the new ID.", @"Regenerate", ^{
            SGBSetUserID(SGBFreshUserID());
            [weakSelf rebuild];
        });
    });
    regenerate.symbol = @"arrow.triangle.2.circlepath";
    regenerate.color = SGRed();
    [sections addObject:SGNotedSection(@"Identity", @[identity, regenerate],
        [NSString stringWithFormat:@"%@\n\nThis ID is not an account and has no password. Keep it if you want to manage these submissions later.", SGBUserID()])];

    NSMutableArray<SGModRow *> *draftRows = [NSMutableArray array];
    NSDictionary *groups = SGBPendingAll();
    NSArray<NSString *> *episodes = [groups.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSUInteger draftCount = 0;
    for (NSString *episode in episodes) {
        NSArray<NSDictionary *> *list = groups[episode];
        if (![list isKindOfClass:NSArray.class] || !list.count) continue;
        NSArray<NSDictionary *> *sorted = [list sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return SGBNumber(a[@"createdAt"], 0) < SGBNumber(b[@"createdAt"], 0) ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSDictionary *draft in sorted) {
            draftCount++;
            NSString *category = [draft[@"category"] isKindOfClass:NSString.class] ? draft[@"category"] : @"sponsor";
            NSString *times = [NSString stringWithFormat:@"%@ → %@", SGBTime(SGBNumber(draft[@"start"], 0)),
                               [draft[@"end"] isKindOfClass:NSNumber.class] ? SGBTime(SGBNumber(draft[@"end"], 0)) : @"—"];
            SGModRow *row = SGActionRow([NSString stringWithFormat:@"%@ · %@", SGBName(category), SGBTime(SGBNumber(draft[@"start"], 0))],
                [NSString stringWithFormat:@"Episode %@ · %@%@", episode, times, SGBDraftReady(draft) ? @" · ready" : @" · incomplete"],
                ^{
                    SPTPlayerState *state = SGBState();
                    double duration = [SGBEpisodeID(state) isEqualToString:episode] ? SGBDuration(state) : 0;
                    SGShowPage(weakSelf, SGEeveeSponsorSubmitPage(draft, duration, weakSelf));
                });
            row.symbol = @"square.and.pencil";
            row.destructiveAction = ^{
                SGBConfirm(@"Discard this draft?", @"The segment is removed from this iPhone.", @"Discard", ^{
                    SGBRemovePending([draft[@"id"] isKindOfClass:NSString.class] ? draft[@"id"] : @"", episode);
                    [weakSelf rebuild];
                });
            };
            [draftRows addObject:row];
        }
    }
    if (!draftCount) {
        SGModRow *empty = SGStatRow(@"No drafts", ^NSString *{ return @"—"; });
        empty.symbol = @"tray";
        [draftRows addObject:empty];
    } else {
        SGModRow *clear = SGActionRow(@"Clear all drafts", @"Delete every segment waiting to be submitted", ^{
            SGBConfirm(@"Clear all drafts?", @"Every local SponsorBlock draft is deleted.", @"Clear", ^{
                [SGBStore() removeObjectForKey:SGBPendingKey];
                SGBPost(@"EeveeSponsorBlockPendingChanged");
                SGBPost(SGEeveeSettingsChangedNotification);
                [weakSelf rebuild];
            });
        });
        clear.symbol = @"trash";
        clear.color = SGRed();
        [draftRows addObject:clear];
    }
    [sections addObject:SGNotedSection([NSString stringWithFormat:@"Drafts (%lu)", (unsigned long)draftCount], draftRows,
        @"A draft is ready when it has an end time. Mark a segment while a podcast plays to add one.")];

    NSMutableArray<SGModRow *> *hiddenRows = [NSMutableArray array];
    NSArray<NSString *> *hidden = [SGBHidden() sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *uuid in hidden) {
        NSString *prefix = uuid.length > 8 ? [uuid substringToIndex:8] : uuid;
        SGModRow *row = SGActionRow([NSString stringWithFormat:@"Unhide %@…", prefix], uuid, ^{
            NSMutableArray<NSString *> *next = [[SGBHidden() filteredArrayUsingPredicate:
                [NSPredicate predicateWithBlock:^BOOL(id item, NSDictionary *bindings) { return ![item isEqualToString:uuid]; }]] mutableCopy];
            SGBWriteHidden(next);
            [weakSelf rebuild];
        });
        row.symbol = @"eye";
        [hiddenRows addObject:row];
    }
    if (!hidden.count) {
        SGModRow *empty = SGStatRow(@"No hidden segments", ^NSString *{ return @"—"; });
        empty.symbol = @"eye.slash";
        [hiddenRows addObject:empty];
    } else {
        SGModRow *clear = SGActionRow(@"Clear hidden segments", @"Offer every hidden segment again", ^{
            SGBConfirm(@"Clear hidden segments?", @"Hidden segments will be offered again.", @"Clear", ^{
                [SGBStore() removeObjectForKey:SGBHiddenKey];
                SGBPost(@"EeveeSponsorBlockHiddenChanged");
                SGBPost(SGEeveeSettingsChangedNotification);
                [weakSelf rebuild];
            });
        });
        clear.symbol = @"trash";
        clear.color = SGRed();
        [hiddenRows addObject:clear];
    }
    [sections addObject:SGNotedSection([NSString stringWithFormat:@"Hidden (%lu)", (unsigned long)hidden.count], hiddenRows,
        @"Hidden segments are never skipped on this iPhone. Unhide one to let SponsorBlock offer it again.")];

    return sections;
}

@end

UIViewController *SGEeveeSponsorAccountPage(void) {
    return [SGEeveeSponsorAccountController new];
}
