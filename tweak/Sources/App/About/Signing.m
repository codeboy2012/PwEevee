#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"
#import "App/Onboarding/Onboarding.h"
#import <dlfcn.h>

NSString *const SGSigningHelpURL = @"https://github.com/codeboy2012/PwEevee#signing";

static NSString *const kWarned = @"spotifyglass.signing.warned";
static BOOL sg_fixPending;

NSString *SGSigningAppIdentifier(void) {
    static NSString *cached;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY);
        if (!security) return;
        CFTypeRef (*createFromSelf)(CFAllocatorRef) = dlsym(security, "SecTaskCreateFromSelf");
        CFTypeRef (*copyValue)(CFTypeRef, CFStringRef, CFErrorRef *) = dlsym(security, "SecTaskCopyValueForEntitlement");
        if (!createFromSelf || !copyValue) return;
        CFTypeRef task = createFromSelf(NULL);
        if (!task) return;
        CFTypeRef value = copyValue(task, CFSTR("application-identifier"), NULL);
        CFRelease(task);
        if (!value) return;
        if (CFGetTypeID(value) == CFStringGetTypeID()) {
            NSString *identifier = (__bridge NSString *)value;
            NSRange dot = [identifier rangeOfString:@"."];   // drop the team prefix
            cached = dot.location == NSNotFound ? [identifier copy]
                                               : [identifier substringFromIndex:dot.location + 1];
        }
        CFRelease(value);
    });
    return cached;
}

// Unreadable counts as fine: a guess here would cry wolf at a build that works.
BOOL SGSigningOpensFromLockScreen(void) {
    NSString *appID = SGSigningAppIdentifier();
    return !appID || [appID isEqualToString:NSBundle.mainBundle.bundleIdentifier];
}

static void showFix(void) {
    NSString *appID = SGSigningAppIdentifier();
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"?";
    UIViewController *top = SGTopController();
    if (!appID || !top) return;
    NSString *message = [NSString stringWithFormat:
        @"Sign Spotify again with the bundle id set to\n\n%@\n\n"
        @"In Feather that is the Identifier field; leave PPQ protection off, it appends a random "
        @"string and breaks this again.\n\n"
        @"Why: this build is installed as %@ but signed under the App ID %@. iOS opens the now "
        @"playing card by the App ID, so it asks for an app that is not there. Nothing else in the "
        @"mod is affected.", appID, bundleID, appID];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"The lock screen cannot open Spotify"
                                                                  message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Copy the bundle id" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string = appID;
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Read more" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        SGOpenURL(SGSigningHelpURL);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

// nil while the signature is sound, which is what keeps the row out of Mod Settings entirely.
SGModRow *SGSigningWarningRow(void) {
    if (SGSigningOpensFromLockScreen()) return nil;
    return SGWarningRow(@"The lock screen cannot open Spotify",
                        @"Tap for the fix",
                        ^{ showFix(); });
}

void SGCheckSigningOnce(void) {
    if (SGSigningOpensFromLockScreen()) return;
    if (SGFlag(SGKeyHideSigningWarning, NO)) return;
    NSString *appID = SGSigningAppIdentifier();
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    SGLog(@"signing: installed as %@ but signed under %@; the now playing card cannot open this build",
          NSBundle.mainBundle.bundleIdentifier, appID);
    if ([[store stringForKey:kWarned] isEqualToString:appID]) return;
    [store setObject:appID forKey:kWarned];

    // The first activation, plus a moment for Spotify's own start-up screens to get out of the way.
    __block id token = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                                      object:nil
                                                                       queue:nil
                                                                  usingBlock:^(NSNotification *note) {
        [NSNotificationCenter.defaultCenter removeObserver:token];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            // The welcome tour has the screen; it shows the fix when it goes.
            if (SGOnboardingShowing()) sg_fixPending = YES;
            else showFix();
        });
    }];
}

void SGShowSigningFixIfPending(void) {
    if (!sg_fixPending) return;
    sg_fixPending = NO;
    showFix();
}

#pragma mark - when the signature runs out

// A sideloader signs the app with a provisioning profile it drops into the bundle; the profile's
// ExpirationDate is the moment iOS stops opening it. The profile is a CMS envelope around an XML plist,
// so the plist is read out of the bytes rather than through a CMS parser.
static NSDictionary *signingProfile(void) {
    static NSDictionary *profile;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *path = [NSBundle.mainBundle pathForResource:@"embedded" ofType:@"mobileprovision"];
        if (!path) {
            SGLog(@"signing: no embedded profile, so this build has no date to run out");
            return;
        }
        NSData *data = [NSData dataWithContentsOfFile:path];
        NSData *open = [@"<?xml" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *close = [@"</plist>" dataUsingEncoding:NSUTF8StringEncoding];
        NSRange start = [data rangeOfData:open options:0 range:NSMakeRange(0, data.length)];
        if (start.location == NSNotFound) return;
        NSRange end = [data rangeOfData:close options:0 range:NSMakeRange(start.location, data.length - start.location)];
        if (end.location == NSNotFound) return;
        NSRange plistRange = NSMakeRange(start.location, NSMaxRange(end) - start.location);
        id parsed = [NSPropertyListSerialization propertyListWithData:[data subdataWithRange:plistRange]
                                                             options:0 format:NULL error:NULL];
        if (![parsed isKindOfClass:NSDictionary.class]) return;
        profile = parsed;
        SGLog(@"signing: profile %@ expires %@", parsed[@"Name"], parsed[@"ExpirationDate"]);
    });
    return profile;
}

NSDate *SGSigningExpiryDate(void) {
    id value = signingProfile()[@"ExpirationDate"];
    return [value isKindOfClass:NSDate.class] ? value : nil;
}

NSInteger SGSigningDaysLeft(void) {
    NSDate *expiry = SGSigningExpiryDate();
    if (!expiry) return NSIntegerMax;   // no profile: nothing to run out
    NSTimeInterval left = expiry.timeIntervalSinceNow;
    if (left <= 0) return 0;
    return (NSInteger)ceil(left / 86400.0);
}

NSString *SGSigningExpiryText(void) {
    NSDate *expiry = SGSigningExpiryDate();
    if (!expiry) return @"No expiry";
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    NSString *when = [formatter stringFromDate:expiry];
    NSInteger days = SGSigningDaysLeft();
    if (expiry.timeIntervalSinceNow <= 0) return [NSString stringWithFormat:@"%@ · expired", when];
    if (days <= 1) return [NSString stringWithFormat:@"%@ · hours left", when];
    return [NSString stringWithFormat:@"%@ · %ld days left", when, (long)days];
}

static void showRefresh(void) {
    NSDate *expiry = SGSigningExpiryDate();
    UIViewController *top = SGTopController();
    if (!top) return;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateStyle = NSDateFormatterLongStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    NSString *when = expiry ? [formatter stringFromDate:expiry] : @"unknown";
    NSString *message = [NSString stringWithFormat:
        @"This copy of Spotify works until %@. After that date iOS will not open it again until it is "
        @"signed once more.\n\n"
        @"Nothing is lost: sign the same way you installed it (Feather, ESign, SideStore, AltStore or "
        @"Xcode) and install it over this copy. Your PwEevee settings, downloads and the rest stay where "
        @"they are, and you do not need to delete anything first.\n\n"
        @"Doing it a day or two before the date means the app never refuses to open.",
        when];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Signing Spotify again"
                                                                  message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"How to do it" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        SGOpenURL(SGSigningHelpURL);
    }]];
    if (expiry) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Copy the date" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            UIPasteboard.generalPasteboard.string = [formatter stringFromDate:expiry];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Got it" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:sheet animated:YES completion:nil];
}

// In Settings › Mod, and as a red notice on the first page while two days or fewer are left.
SGModRow *SGSigningExpiryRow(void) {
    if (!SGSigningExpiryDate()) return nil;
    SGModRow *row;
    if (SGSigningDaysLeft() <= 2) {
        row = SGWarningRow(@"Sign Spotify again soon", SGSigningExpiryText(), ^{ showRefresh(); });
        row.symbol = @"exclamationmark.triangle.fill";
    } else {
        row = SGStatActionRow(@"Signed until", @"Tap to see more", ^NSString *{ return SGSigningExpiryText(); },
                              ^{ showRefresh(); });
        row.symbol = @"checkmark.seal";
    }
    return row;
}

void SGCheckSigningExpiryOnce(void) {
    NSDate *expiry = SGSigningExpiryDate();
    if (!expiry) return;
    if (SGSigningDaysLeft() > 2) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSDateFormatter *day = [NSDateFormatter new];
    day.dateFormat = @"yyyy-MM-dd";
    NSString *today = [day stringFromDate:NSDate.date];
    if ([[store stringForKey:@"spotifyglass.signing.expiryWarned"] isEqualToString:today]) return;
    [store setObject:today forKey:@"spotifyglass.signing.expiryWarned"];
    SGLog(@"signing: %ld day(s) left, telling the user", (long)SGSigningDaysLeft());

    __block id token = [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                                      object:nil queue:nil
                                                                  usingBlock:^(NSNotification *note) {
        [NSNotificationCenter.defaultCenter removeObserver:token];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            // The welcome tour has the screen; the notice is on Settings until it goes.
            if (SGOnboardingShowing()) return;
            showRefresh();
        });
    }];
}
