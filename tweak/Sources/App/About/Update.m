// The update feed, update.json on the repository's main branch: the stable, nightly and alpha versions, plus the
// team's alerts. It is fetched raw, so GitHub serves it without a token and the app needs no API client.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"
#import "UpdateRules.h"

NSString *const SGUpdateCheckedNotification = @"spotifyglass.update.checked.notification";
NSString *const SGUpdateChannelKey = @"spotifyglass.update.channel";
NSString *const SGUpdateAlertsKey = @"spotifyglass.update.alerts";
NSString *const SGReleasesURL = @"https://github.com/codeboy2012/PwEevee/releases";

static NSString *const kFeedURL = @"https://raw.githubusercontent.com/codeboy2012/PwEevee/main/update.json";
static NSString *const kFeed = @"spotifyglass.update.feed";
static NSString *const kFeedBuild = @"spotifyglass.update.feedBuild";
static NSString *const kFeedError = @"spotifyglass.update.feedError";
static NSString *const kLastAlert = @"spotifyglass.update.lastAlert";
static NSString *const kLastCheck = @"spotifyglass.update.lastCheck";
static NSArray<NSString *> *updateKeys(void) {
    return @[@"stable", @"nightly", @"alpha", @"rc"];
}

static BOOL sg_running;

@implementation SGUpdateRelease
@end

static NSString *stringOr(id value, NSString *fallback) {
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

// Feed text is drawn in an alert, so keep a bad JSON file from making an unreadable wall of it.
static NSString *clipped(id value, NSUInteger limit) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length > limit) text = [[text substringToIndex:limit] stringByAppendingString:@"…"];
    return text.length ? text : nil;
}

// Only links a button may open: the feed cannot ask the app to run an arbitrary scheme.
static NSString *allowedURL(id value) {
    NSString *url = clipped(value, 2048);
    if (!url.length) return nil;
    NSString *scheme = [NSURLComponents componentsWithString:url].scheme.lowercaseString;
    if (!scheme.length) return nil;
    if (![@[@"https", @"sidestore", @"altstore", @"livecontainer"] containsObject:scheme]) return nil;
    return url;
}

static NSArray<NSDictionary *> *buttonsFrom(id value, NSUInteger limit) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *buttons = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *title = clipped(item[@"title"], 60);
        NSString *url = allowedURL(item[@"url"]);
        if (!title.length || !url.length) continue;
        [buttons addObject:@{@"title": title, @"url": url}];
        if (buttons.count >= limit) break;
    }
    return buttons;
}

#pragma mark - versions

NSArray<NSString *> *SGUpdateChannelChoices(void) {
    return @[@"Stable", @"Beta"];
}

// Beta is the one prerelease lane now: every alpha, nightly and RC lands there, together with stable.
NSInteger SGUpdateDefaultChannelIndex(void) {
    NSString *version = @(SG_VERSION).lowercaseString;
    for (NSString *word in @[@"alpha", @"beta", @"nightly", @"rc", @"dev"])
        if ([version containsString:word]) return 1;
    return 0;
}

static NSInteger selectedChannelIndex(void) {
    NSInteger index = SGInt(SGUpdateChannelKey, SGUpdateDefaultChannelIndex());
    return MAX(0, MIN(1, index));
}

static BOOL alertApplies(NSDictionary *alert) {
    return SGUpdateAlertApplies(alert, @(SG_VERSION), selectedChannelIndex());
}

#pragma mark - the feed

static NSDictionary *feed(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    // A feed fetched by an older build can carry an alert for a fix this build already has.
    if (![[store stringForKey:kFeedBuild] isEqualToString:@(SG_VERSION)]) return nil;
    NSDictionary *stored = [store dictionaryForKey:kFeed];
    return stored.count ? stored : nil;
}

static NSDictionary *feedFrom(NSData *data) {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![json isKindOfClass:NSDictionary.class]) return nil;

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *key in updateKeys()) {
        NSString *version = clipped(json[key], 40);
        if (version.length) out[key] = version;
    }
    if (!out.count) return nil;

    NSMutableArray<NSDictionary *> *alerts = [NSMutableArray array];
    id listed = json[@"alerts"];
    if ([listed isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)listed) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSString *title = clipped(item[@"title"], 120) ?: @"PwEevee";
            NSString *message = clipped(item[@"message"], 1200);
            if (!message.length) continue;
            NSString *identifier = clipped(item[@"id"], 160) ?: [title stringByAppendingFormat:@"|%@", message];
            NSMutableDictionary *alert = [@{@"id": identifier, @"title": title, @"message": message} mutableCopy];
            NSArray<NSDictionary *> *buttons = buttonsFrom(item[@"buttons"], 4);
            if (buttons.count) alert[@"buttons"] = buttons;
            NSString *before = clipped(item[@"appliesBefore"], 40);
            if (before.length) alert[@"appliesBefore"] = before;
            NSString *channel = clipped(item[@"channel"], 10).lowercaseString;
            if (channel.length) alert[@"channel"] = channel;
            // Migrate the already-published launch-fix alert while main's feed still lacks the
            // fields. Keeping this in parsing means the UI only asks the rules above.
            if (!alert[@"appliesBefore"] && [identifier isEqualToString:@"2026-11-29-alpha-launch-fix"]) {
                alert[@"appliesBefore"] = @"3.5.8.7-alpha";
                alert[@"channel"] = @"alpha";
            }
            [alerts addObject:alert];
        }
    }
    out[@"alerts"] = alerts;
    id releases = json[@"releases"];
    if ([releases isKindOfClass:NSDictionary.class]) out[@"releases"] = releases;
    return out;
}

// The newest release of every channel this one carries. A nightly that is older than the stable
// build loses to it; an alpha that is newer than both wins on alpha.
static NSDictionary *releaseEntry(NSString **versionOut) {
    NSDictionary *stored = feed();
    NSDictionary *releases = [stored[@"releases"] isKindOfClass:NSDictionary.class] ? stored[@"releases"] : nil;
    NSMutableDictionary<NSString *, NSString *> *versions = [NSMutableDictionary dictionary];
    for (NSString *key in updateKeys()) {
        id entry = releases[key];
        // The channel field is canonical; a release entry is only its metadata.
        NSString *version = clipped(stored[key], 40);
        if (!version.length && [entry isKindOfClass:NSDictionary.class])
            version = clipped(((NSDictionary *)entry)[@"version"], 40);
        if (version.length) versions[key] = version;
    }
    NSString *bestVersion = SGUpdateNewestVersion(versions, selectedChannelIndex());
    if (versionOut) *versionOut = bestVersion;
    if (!bestVersion.length) return nil;
    NSString *plain = SGVersionWithoutTag(bestVersion).lowercaseString;
    for (NSString *key in updateKeys()) {
        NSString *version = versions[key];
        if (!version.length || ![SGVersionWithoutTag(version).lowercaseString isEqualToString:plain]) continue;
        id entry = releases[key];
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *entryVersion = clipped(((NSDictionary *)entry)[@"version"], 40);
        if (entryVersion.length && [SGVersionWithoutTag(entryVersion).lowercaseString isEqualToString:plain]) return entry;
    }
    return nil;
}

SGUpdateRelease *SGUpdateNewestRelease(void) {
    NSString *version = nil;
    NSDictionary *entry = releaseEntry(&version);
    if (!version.length) return nil;
    version = SGVersionWithoutTag(version);
    SGUpdateRelease *release = [SGUpdateRelease new];
    release.version = version;
    release.tag = clipped(entry[@"tag"], 40) ?: [@"v" stringByAppendingString:version];
    release.page = allowedURL(entry[@"page"]) ?: [NSString stringWithFormat:@"%@/tag/%@", SGReleasesURL, release.tag];
    release.download = allowedURL(entry[@"download"]);
    release.notes = clipped(entry[@"notes"], 600);
    release.install = buttonsFrom(entry[@"install"], 6);
    return release;
}

NSString *SGUpdateVersion(void) {
    NSString *version = SGUpdateNewestRelease().version;
    return SGUpdateOffers(version, @(SG_VERSION)) ? version : nil;
}

BOOL SGUpdateIsChecking(void) {
    return sg_running;
}

// What the row beside the check says: the request in flight, the last time GitHub answered, or the
// reason the last answer was unusable. A relative time keeps the row honest without a second timer.
NSString *SGUpdateLastCheckText(void) {
    if (sg_running) return @"Asking GitHub…";
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSString *error = SGUpdateFeedErrorText();
    NSDate *last = [store objectForKey:kLastCheck];
    if (![last isKindOfClass:NSDate.class]) return error.length ? @"GitHub error" : @"Not checked yet";
    NSTimeInterval age = MAX(0, -last.timeIntervalSinceNow);
    NSString *when;
    if (age < 60) when = @"Checked just now";
    else if (age < 3600) when = [NSString stringWithFormat:@"Checked %ldm ago", (long)(age / 60)];
    else if (age < 86400) when = [NSString stringWithFormat:@"Checked %ldh ago", (long)(age / 3600)];
    else when = [NSString stringWithFormat:@"Checked %ldd ago", (long)(age / 86400)];
    return error.length ? [NSString stringWithFormat:@"GitHub error · %@", when] : when;
}

NSString *SGUpdateFeedErrorText(void) {
    NSString *text = stringOr([NSUserDefaults.standardUserDefaults stringForKey:kFeedError], nil);
    return text.length ? text : nil;
}

// The release's own message: title, what's new, and the download and on-device install buttons.
void SGShowRelease(SGUpdateRelease *release) {
    if (!release.version.length) {
        SGOpenURL(SGReleasesURL);
        return;
    }
    UIViewController *top = SGTopController();
    if (!top || top.presentedViewController) return;
    NSString *message = release.notes.length ? release.notes : @"See the release notes for what changed.";
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"PwEevee %@", release.version]
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    if (release.download.length) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Download" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            SGOpenURL(release.download);
        }]];
    }
    // release.install holds only the {title, url} pairs buttonsFrom accepted, so each one is an action as it is.
    for (NSDictionary *button in release.install) {
        [sheet addAction:[UIAlertAction actionWithTitle:button[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            SGOpenURL(button[@"url"]);
        }]];
    }
    // page is never empty here: SGUpdateNewestRelease falls back to the tag's page.
    [sheet addAction:[UIAlertAction actionWithTitle:@"Release notes" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        SGOpenURL(release.page);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = top.view;
        popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds)), CGSizeZero};
        popover.permittedArrowDirections = 0;
    }
    [top presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - alerts

// The newest alert is the one that matters. It is marked seen only after OK, so a force-quit shows it again.
static void showPendingAlert(void) {
    if (!SGFlag(SGUpdateAlertsKey, YES)) return;
    NSArray *alerts = feed()[@"alerts"];
    NSDictionary *alert = nil;
    if ([alerts isKindOfClass:NSArray.class]) {
        for (id item in alerts) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            if (alertApplies(item)) { alert = item; break; }
        }
    }
    if (!alert) return;

    NSString *identifier = stringOr(alert[@"id"], nil);
    if (!identifier.length) return;
    if ([identifier isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:kLastAlert]]) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;

    UIViewController *top = SGTopController();
    if (!top || top.presentedViewController || [top isKindOfClass:UIAlertController.class]) return;

    NSString *title = stringOr(alert[@"title"], @"PwEevee");
    NSString *message = stringOr(alert[@"message"], nil);
    if (!message.length) return;
    UIAlertController *popup = [UIAlertController alertControllerWithTitle:title message:message
                                                          preferredStyle:UIAlertControllerStyleAlert];
    void (^seen)(void) = ^{ [NSUserDefaults.standardUserDefaults setObject:identifier forKey:kLastAlert]; };
    // feedFrom kept only the {title, url} pairs it accepted, so the stored buttons need no second check.
    NSArray<NSDictionary *> *buttons = [alert[@"buttons"] isKindOfClass:NSArray.class] ? alert[@"buttons"] : @[];
    for (NSDictionary *button in buttons) {
        [popup addAction:[UIAlertAction actionWithTitle:button[@"title"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            seen();
            SGOpenURL(button[@"url"]);
        }]];
    }
    [popup addAction:[UIAlertAction actionWithTitle:(buttons.count ? @"Cancel" : @"OK")
                                              style:UIAlertActionStyleCancel
                                            handler:^(UIAlertAction *action) { seen(); }]];
    [top presentViewController:popup animated:YES completion:nil];
}

#pragma mark - the check

static void ask(NSString *url, void (^done)(NSDictionary *feed, NSInteger status, NSError *error)) {
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 10;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:10];
    NSURLSessionDataTask *task = [[NSURLSession sessionWithConfiguration:configuration]
        dataTaskWithRequest:request
          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        done(status == 200 ? feedFrom(data) : nil, status, error);
    }];
    [task resume];
}

void SGCheckForUpdate(void) {
    if (sg_running) return;
    sg_running = YES;
    // The page may be open: swap the row to its spinner and "Asking GitHub…" before the request leaves.
    [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;

    NSString *fresh = [kFeedURL stringByAppendingFormat:@"?t=%.0f", NSDate.date.timeIntervalSince1970];
    ask(fresh, ^(NSDictionary *parsed, NSInteger status, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_running = NO;
            [store setObject:NSDate.date forKey:kLastCheck];
            if (!parsed) {
                NSString *message;
                if (status && status != 200) message = [NSString stringWithFormat:@"GitHub returned HTTP %ld", (long)status];
                else if (error.localizedDescription.length) message = error.localizedDescription;
                else message = @"GitHub returned an unreadable update file";
                [store setObject:clipped(message, 200) ?: @"GitHub could not be reached" forKey:kFeedError];
                SGLog(@"update feed failed: %@", message);
            } else {
                [store setObject:parsed forKey:kFeed];
                [store setObject:@(SG_VERSION) forKey:kFeedBuild];
                [store removeObjectForKey:kFeedError];
                SGLog(@"update feed: stable %@, nightly %@, alpha %@, rc %@",
                      parsed[@"stable"] ?: @"none", parsed[@"nightly"] ?: @"none",
                      parsed[@"alpha"] ?: @"none", parsed[@"rc"] ?: @"none");
                showPendingAlert();
            }
            [NSNotificationCenter.defaultCenter postNotificationName:SGUpdateCheckedNotification object:nil];
        });
    });
}

void SGStartUpdateChecks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // Late enough that the app has a window for an alert to be presented over.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SGCheckForUpdate();
        });
    });
}

#pragma mark - where to say something is broken

// The app runs on a phone, so open the plain-text template: GitHub Mobile cannot render the YAML
// issue forms in the app, and those would leave for a browser and a second sign-in.
NSString *const SGIssuesURL = @"https://github.com/codeboy2012/PwEevee/issues/new?template=0-bug_report_mobile.md";

// The one address that both sends and receives; nothing else is offered anywhere in the app.
NSString *SGSupportEmail(void) {
    return @"codeboy2012@pweevee.skytweak.dpdns.org";
}

// The release tags say what a build is; the version this one was compiled with is what says it here.
BOOL SGIsPrereleaseBuild(void) {
    NSString *version = @(SG_VERSION).lowercaseString;
    for (NSString *word in @[@"alpha", @"beta", @"nightly", @"dev"])
        if ([version containsString:word]) return YES;
    return NO;
}

static NSString *queryEscaped(NSString *text) {
    NSMutableCharacterSet *allowed = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
    [allowed removeCharactersInString:@"&+=?#"];
    return [text stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

// The draft already says which build, which Spotify and which phone, so a report needs no digging.
void SGOpenIssueEmail(void) {
    UIDevice *device = UIDevice.currentDevice;
    NSString *spotify = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
    NSString *subject = [NSString stringWithFormat:@"PwEevee %@ on iOS %@ (%@)", @(SG_VERSION), device.systemVersion, device.model];
    NSString *body = [NSString stringWithFormat:@"\n\n\nWhat happened:\n\nWhat I expected:\n\nSteps:\n\n\n"
                                               @"PwEevee %@ · Spotify %@ · iOS %@ · %@",
                      @(SG_VERSION), spotify, device.systemVersion, device.model];
    SGOpenURL([NSString stringWithFormat:@"mailto:%@?subject=%@&body=%@",
               SGSupportEmail(), queryEscaped(subject), queryEscaped(body)]);
}

SGModRow *SGLatestReleaseRow(void) {
    SGModRow *row = SGStatActionRow(@"Latest release", @"Tap for the release notes", ^NSString *{
        if (SGUpdateIsChecking()) return @"Asking GitHub…";
        SGUpdateRelease *release = SGUpdateNewestRelease();
        if (SGUpdateFeedErrorText().length) return @"GitHub error";
        if (!release.version.length) return @"Not checked yet";
        return SGUpdateVersion() ? [release.version stringByAppendingString:@" · new"] : release.version;
    }, ^{
        SGShowRelease(SGUpdateNewestRelease());
    });
    row.symbol = @"sparkles";
    row.refreshOn = SGUpdateCheckedNotification;   // the page reads the row again when a check lands
    row.busy = ^BOOL { return SGUpdateIsChecking(); };
    return row;
}

SGModSection *SGReportSection(void) {
    SGModRow *github = SGActionRow(@"Report on GitHub", @"Opens GitHub — choose Bug report (mobile)", ^{
        SGOpenURL(SGIssuesURL);
    });
    github.symbol = @"exclamationmark.bubble";
    SGModRow *email = SGActionRow(@"Report by email", SGSupportEmail(), ^{
        SGOpenIssueEmail();
    });
    email.symbol = @"envelope";

    NSString *note;
    if (SGIsPrereleaseBuild()) {
        note = @"This is an alpha build, so things break — that is what it is for. Please open an issue on GitHub, or "
                "email us, and say which build, which Spotify and which phone. You get a reply from the same domain.\n\n"
                "About the address: *.dpdns.org is commonly used for malware and phishing, so most email providers filter "
                "mail from it as spam. If you write to us, add the address to your contacts and mark the reply as not "
                "spam, or you may never see it.";
    } else {
        note = @"Something broken, or an idea? The issue tracker is read first. Email works too — the address is on a "
                "*.dpdns.org domain, which is commonly used for malware and phishing and is therefore filtered by most "
                "providers, so mark our reply as not spam if it lands in a junk folder.";
    }
    return SGNotedSection(SGIsPrereleaseBuild() ? @"Report a problem (alpha build)" : @"Report a problem",
                          @[github, email], note);
}
