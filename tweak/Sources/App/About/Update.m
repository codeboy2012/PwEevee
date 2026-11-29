// GitHub Releases for PwEevee. The settings page checks quietly when it opens and caches the result.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"

// The releases the check reads come from the project's repository.
static NSString *const kGitHubURL = @"https://api.github.com/repos/codeboy2012/PwEevee/releases?per_page=20";
NSString *const SGUpdateCheckedNotification = @"spotifyglass.update.checked.notification";

static NSString *const kLatestRelease = @"spotifyglass.update.pweeevee.latest";

static BOOL sg_running;

@implementation SGUpdateRelease
@end

// "0.14.1" against "0.15": the numbers position by position, a missing one counting zero.
static BOOL isNewer(NSString *candidate, NSString *current) {
    NSArray<NSString *> *left = [candidate componentsSeparatedByString:@"."];
    NSArray<NSString *> *right = [current componentsSeparatedByString:@"."];
    for (NSUInteger i = 0; i < MAX(left.count, right.count); i++) {
        NSInteger a = i < left.count ? left[i].integerValue : 0;
        NSInteger b = i < right.count ? right[i].integerValue : 0;
        if (a != b) return a > b;
    }
    return NO;
}

static NSString *stringOr(id value, NSString *fallback) {
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

#pragma mark - latest release

SGUpdateRelease *SGUpdateNewestRelease(void) {
    NSDictionary *stored = [NSUserDefaults.standardUserDefaults dictionaryForKey:kLatestRelease];
    NSString *version = stringOr(stored[@"version"], nil);
    if (!version.length) return nil;
    SGUpdateRelease *release = [SGUpdateRelease new];
    release.version = version;
    release.url = stringOr(stored[@"url"], nil);
    return release;
}

NSString *SGUpdateVersion(void) {
    NSString *version = SGUpdateNewestRelease().version;
    return version.length && isNewer(version, @(SG_VERSION)) ? version : nil;
}

#pragma mark - the check

// Ignore drafts and pre-releases; compare stable tags rather than trusting API ordering.
static NSDictionary *latestReleaseFrom(NSData *data) {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![json isKindOfClass:NSArray.class]) return nil;
    NSDictionary *latest = nil;
    for (id item in (NSArray *)json) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *release = item;
        if ([release[@"draft"] boolValue] || [release[@"prerelease"] boolValue]) continue;
        NSString *tag = stringOr(release[@"tag_name"], nil);
        if (!tag.length) continue;
        NSString *version = [tag hasPrefix:@"v"] ? [tag substringFromIndex:1] : tag;
        if (!latest || isNewer(version, latest[@"version"])) {
            latest = @{@"version": version, @"url": stringOr(release[@"html_url"], @"")};
        }
    }
    return latest ?: @{};
}

static void ask(NSString *url, void (^done)(NSDictionary *release, NSInteger status, NSError *error)) {
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 10;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:10];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    NSURLSessionDataTask *task = [[NSURLSession sessionWithConfiguration:configuration]
        dataTaskWithRequest:request
          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
                done(status == 200 ? latestReleaseFrom(data) : nil, status, error);
    }];
    [task resume];
}

void SGCheckForUpdate(void) {
    if (sg_running) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;

    sg_running = YES;
    void (^finish)(NSDictionary *, NSInteger, NSError *) = ^(NSDictionary *release, NSInteger status, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_running = NO;
            if (!release) {
                SGLog(@"update check failed: HTTP %ld, %@", (long)status,
                      error.localizedDescription ?: @"no release in the reply");
            } else {
                [store setObject:release forKey:kLatestRelease];
                SGLog(@"update check: the newest is %@, this build is %s", release[@"version"] ?: @"none", SG_VERSION);
            }
            [NSNotificationCenter.defaultCenter postNotificationName:SGUpdateCheckedNotification object:nil];
        });
    };
    SGLog(@"update check: asking PwEevee GitHub Releases");
    ask(kGitHubURL, finish);
}

#pragma mark - where to say something is broken

NSString *const SGReleasesURL = @"https://github.com/codeboy2012/PwEevee/releases";
NSString *const SGIssuesURL = @"https://github.com/codeboy2012/PwEevee/issues/new";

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
        SGUpdateRelease *release = SGUpdateNewestRelease();
        if (!release.version.length) return @"Checking…";
        return SGUpdateVersion() ? [release.version stringByAppendingString:@" · new"] : release.version;
    }, ^{
        SGUpdateRelease *release = SGUpdateNewestRelease();
        SGOpenURL(release.url.length ? release.url : SGReleasesURL);
    });
    row.symbol = @"sparkles";
    row.refreshOn = SGUpdateCheckedNotification;   // the page reads the row again when a check lands
    return row;
}

SGModSection *SGReportSection(void) {
    SGModRow *github = SGActionRow(@"Report on GitHub", @"Opens a new issue on the repository", ^{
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
