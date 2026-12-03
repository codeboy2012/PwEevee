// The stats.fm pages. A period page is built after its totals and tops arrive, so a tap opens one
// page with everything rather than a page whose sections appear one by one. The account is a public
// profile username, which is all the requests need.
#import "StatsFMPage.h"
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"

static UIViewController *SGStatsFMStatsPage(SGStatsFMRange range, SGStatsFMStats *stats);
static UIViewController *SGStatsFMHistoryPage(NSArray<SGStatsFMStream *> *streams);

static NSString *durationText(int64_t ms) {
    int64_t minutes = ms / 60000;
    if (minutes < 60) return [NSString stringWithFormat:@"%lld min", minutes];
    return [NSString stringWithFormat:@"%lld h %lld min", minutes / 60, minutes % 60];
}

static NSString *playsText(NSUInteger plays) {
    return [NSString stringWithFormat:plays == 1 ? @"%lu play" : @"%lu plays", (unsigned long)plays];
}

static NSString *rangeName(SGStatsFMRange range) {
    switch (range) {
        case SGStatsFMRangeWeeks: return @"4 weeks";
        case SGStatsFMRangeMonths: return @"6 months";
        case SGStatsFMRangeLifetime: return @"All time";
    }
    return @"4 weeks";
}

static void showAlert(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSString *dateText(NSDate *date) {
    if (!date) return nil;
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [NSDateFormatter new];
        formatter.dateFormat = @"d MMM, HH:mm";
        formatter.locale = NSLocale.currentLocale;
    });
    return [formatter stringFromDate:date];
}

static void redrawPage(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
}

#pragma mark - account

static void connectAccount(void) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"stats.fm account"
        message:@"Enter the username from your stats.fm profile. PwEevee only reads public profiles: make yours public in stats.fm's privacy settings first."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = SGStatsFMUsername();
        field.placeholder = @"username";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Connect" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) {
        NSString *name = alert.textFields.firstObject.text;
        SGStatsFMConnect(name, ^(BOOL connected, NSString *message) {
            if (!connected) {
                showAlert(@"Could not connect", message ?: @"That profile could not be read.");
                return;
            }
            redrawPage();
        });
    }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

#pragma mark - loading

static BOOL requireAccount(void) {
    if (SGStatsFMConnected()) return YES;
    showAlert(@"Connect stats.fm", @"Connect your public stats.fm profile above first.");
    return NO;
}

static void openStats(SGStatsFMRange range) {
    if (!requireAccount()) return;
    UIViewController *host = SGTopController();
    SGStatsFMStats *cached = SGStatsFMCachedStats(range);
    if (cached) {
        SGShowPage(host, SGStatsFMStatsPage(range, cached));
        return;
    }
    UIAlertController *loading = [UIAlertController alertControllerWithTitle:rangeName(range)
        message:@"Loading stats.fm's totals and tops…" preferredStyle:UIAlertControllerStyleAlert];
    __block BOOL cancelled = NO;
    [loading addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                                              handler:^(UIAlertAction *action) { cancelled = YES; }]];
    // Start the request only once the alert is actually on screen: a cached or disconnected reply
    // arrives synchronously and would otherwise dismiss an alert that has not been presented yet.
    [host presentViewController:loading animated:YES completion:^{
        if (cancelled) return;
        SGStatsFMFetchStats(range, ^(SGStatsFMStats *stats, NSString *message) {
            if (cancelled) return;
            [loading dismissViewControllerAnimated:YES completion:^{
                if (cancelled) return;
                if (!stats) {
                    showAlert(@"Could not load stats.fm", message ?: @"stats.fm did not return any listening statistics.");
                    return;
                }
                SGShowPage(host, SGStatsFMStatsPage(range, stats));
            }];
        });
    }];
}

static void openHistory(void) {
    if (!requireAccount()) return;
    UIViewController *host = SGTopController();
    NSArray<SGStatsFMStream *> *cached = SGStatsFMCachedHistory();
    if (cached) {
        SGShowPage(host, SGStatsFMHistoryPage(cached));
        return;
    }
    UIAlertController *loading = [UIAlertController alertControllerWithTitle:@"Listening history"
        message:@"Loading the newest 50 plays from stats.fm…" preferredStyle:UIAlertControllerStyleAlert];
    __block BOOL cancelled = NO;
    [loading addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel
                                              handler:^(UIAlertAction *action) { cancelled = YES; }]];
    [host presentViewController:loading animated:YES completion:^{
        if (cancelled) return;
        SGStatsFMFetchHistory(^(NSArray<SGStatsFMStream *> *streams, NSString *message) {
            if (cancelled) return;
            [loading dismissViewControllerAnimated:YES completion:^{
                if (cancelled) return;
                if (!streams) {
                    showAlert(@"Could not load history", message ?: @"stats.fm did not return any recent plays.");
                    return;
                }
                SGShowPage(host, SGStatsFMHistoryPage(streams));
            }];
        });
    }];
}

#pragma mark - period page

static UIViewController *SGStatsFMStatsPage(SGStatsFMRange range, SGStatsFMStats *stats) {
    NSMutableArray<SGModRow *> *totals = [NSMutableArray array];
    [totals addObject:SGStatRow(@"Listening time", ^NSString *{ return durationText(stats.ms); })];
    [totals addObject:SGStatRow(@"Plays", ^NSString *{ return playsText(stats.plays); })];
    [totals addObject:SGStatRow(@"Library",
        ^NSString *{ return [NSString stringWithFormat:@"%lu tracks · %lu artists · %lu albums",
            (unsigned long)stats.tracks, (unsigned long)stats.artists, (unsigned long)stats.albums]; })];

    NSMutableArray<SGModRow *> *tracks = [NSMutableArray array];
    for (SGStatsFMTop *top in stats.topTracks) {
        SGModRow *row = SGStatRow([NSString stringWithFormat:@"%ld. %@", (long)top.position, top.name],
            ^NSString *{ return playsText(top.plays); });
        if (top.ms) {
            row.subtitle = top.detail.length ? [NSString stringWithFormat:@"%@ · %@", top.detail, durationText(top.ms)]
                                             : durationText(top.ms);
        } else {
            row.subtitle = top.detail.length ? top.detail : nil;
        }
        [tracks addObject:row];
    }
    if (!tracks.count) [tracks addObject:SGStatRow(@"Nothing in this period", nil)];

    NSMutableArray<SGModRow *> *artists = [NSMutableArray array];
    for (SGStatsFMTop *top in stats.topArtists) {
        SGModRow *row = SGStatRow([NSString stringWithFormat:@"%ld. %@", (long)top.position, top.name],
            ^NSString *{ return playsText(top.plays); });
        row.subtitle = top.ms ? durationText(top.ms) : nil;
        [artists addObject:row];
    }
    if (!artists.count) [artists addObject:SGStatRow(@"Nothing in this period", nil)];

    SGModRow *history = SGStatActionRow(@"Listening history", @"The newest 50 plays from stats.fm",
        ^NSString *{ return SGStatsFMCachedHistory() ? @"Open" : @"Load"; }, ^{ openHistory(); });
    history.symbol = @"clock.arrow.circlepath";
    history.refreshOn = SGStatsFMDataDidChangeNotification;

    SGModPage *page = [[SGModPage alloc] initWithTitle:[NSString stringWithFormat:@"stats.fm · %@", rangeName(range)]
        intro:@"These are stats.fm's own counts for your account, not PwEevee's local play log."
        sections:@[
            SGSection(nil, totals),
            SGSection(@"Top tracks", tracks),
            SGSection(@"Top artists", artists),
            SGSection(nil, @[history]),
        ]
        footer:@"Stats.fm only counts plays it has imported or synced, so its totals can be lower than PwEevee's Listening stats. Top lists show the first 10; history shows the newest 50 plays."];
    return page;
}

#pragma mark - history page

static UIViewController *SGStatsFMHistoryPage(NSArray<SGStatsFMStream *> *streams) {
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (SGStatsFMStream *stream in streams) {
        // The recent-history response has no listened duration, so the date and artist carry the row.
        SGModRow *row = SGStatRow(stream.name, nil);
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        if (stream.artist.length) [parts addObject:stream.artist];
        if (stream.album.length) [parts addObject:stream.album];
        NSString *when = dateText(stream.date);
        if (when.length) [parts addObject:when];
        row.subtitle = [parts componentsJoinedByString:@" · "];
        [rows addObject:row];
    }
    if (!rows.count) [rows addObject:SGStatRow(@"No recent plays", nil)];
    return [[SGModPage alloc] initWithTitle:@"Listening history"
        intro:@"The newest 50 plays stats.fm has for your account."
        sections:@[SGSection(nil, rows)]
        footer:@"Newest first. A play appears after stats.fm has imported or synced it; stats.fm can lag behind Spotify."];
}

#pragma mark - the page

UIViewController *SGStatsFMSettingsPage(void) {
    NSMutableArray<SGModRow *> *account = [NSMutableArray array];
    SGModRow *username = SGStatActionRow(@"stats.fm account", @"The username of your public profile",
        ^NSString *{ NSString *name = SGStatsFMUsername(); return name ? [@"@" stringByAppendingString:name] : @"Not connected"; },
        ^{ connectAccount(); });
    username.symbol = @"person.crop.circle";
    username.refreshOn = SGStatsFMAccountDidChangeNotification;
    [account addObject:username];

    SGModRow *disconnect = SGActionRow(@"Disconnect", @"Removes the username from this phone", ^{
        SGStatsFMDisconnect();
        redrawPage();
    });
    disconnect.symbol = @"xmark.circle";
    disconnect.color = SGRed();
    disconnect.visible = ^BOOL { return SGStatsFMConnected(); };
    [account addObject:disconnect];

    NSMutableArray<SGModRow *> *listening = [NSMutableArray array];
    NSArray<NSString *> *names = @[@"4 weeks", @"6 months", @"All time"];
    for (NSInteger i = 0; i < 3; i++) {
        SGStatsFMRange range = (SGStatsFMRange)i;
        NSString *name = names[(NSUInteger)i];
        SGModRow *row = SGStatActionRow(name, @"Totals, top tracks and top artists",
            ^NSString *{ return SGStatsFMSummary(range) ?: @"Tap to load"; }, ^{ openStats(range); });
        row.symbol = i == 2 ? @"infinity" : @"calendar";
        row.refreshOn = SGStatsFMDataDidChangeNotification;
        [listening addObject:row];
    }
    SGModRow *history = SGStatActionRow(@"Listening history", @"The newest 50 plays from stats.fm",
        ^NSString *{ NSArray *plays = SGStatsFMCachedHistory();
            return plays ? [NSString stringWithFormat:@"%lu recent", (unsigned long)plays.count] : @"Tap to load"; },
        ^{ openHistory(); });
    history.symbol = @"clock.arrow.circlepath";
    history.refreshOn = SGStatsFMDataDidChangeNotification;
    [listening addObject:history];

    SGModRow *playCount = SGSwitchRow(@"Show play count", @"On the full player's cover, when stats.fm has the track",
                                       SGKeyStatsFMPlayCount);
    playCount.symbol = @"number";
    playCount.changed = ^(BOOL on) {
        (void)on;
        [NSNotificationCenter.defaultCenter postNotificationName:SGStatsFMPlayerSettingDidChangeNotification object:nil];
    };

    return [[SGModPage alloc] initWithTitle:@"stats.fm"
        intro:@"Your stats.fm listening totals, top tracks and artists, recent history, and the playing track's play count on the player."
        sections:@[
            SGSection(@"Account", account),
            SGSection(@"Listening", listening),
            SGSection(@"Now Playing", @[playCount]),
        ]
        footer:@"stats.fm must have a public profile. Its counts can lag behind Spotify and can be lower than PwEevee's local Listening stats; the local log is kept separately."];
}
