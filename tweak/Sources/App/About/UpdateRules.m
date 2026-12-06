#import "UpdateRules.h"

static NSString *stringOr(id value, NSString *fallback) {
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

NSString *SGVersionWithoutTag(NSString *version) {
    return [version hasPrefix:@"v"] ? [version substringFromIndex:1] : version;
}

static NSString *prereleaseOf(NSString *version) {
    NSRange dash = [version rangeOfString:@"-"];
    return dash.location == NSNotFound ? @"" : [version substringFromIndex:dash.location + 1];
}

static BOOL numeric(NSString *token) {
    if (!token.length) return NO;
    for (NSUInteger i = 0; i < token.length; i++) {
        unichar c = [token characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

// "rc.10" against "rc.2" is ten against two, not "1" against "2"; the shorter prerelease is the
// earlier one, so 3.5.9-rc is before 3.5.9-rc.1.
static NSComparisonResult comparePrerelease(NSString *left, NSString *right) {
    NSArray<NSString *> *a = [left componentsSeparatedByString:@"."];
    NSArray<NSString *> *b = [right componentsSeparatedByString:@"."];
    NSUInteger count = MAX(a.count, b.count);
    for (NSUInteger i = 0; i < count; i++) {
        if (i >= a.count) return NSOrderedAscending;
        if (i >= b.count) return NSOrderedDescending;
        NSString *x = a[i], *y = b[i];
        BOOL xn = numeric(x), yn = numeric(y);
        if (xn && yn) {
            long long xi = x.longLongValue, yi = y.longLongValue;
            if (xi != yi) return xi < yi ? NSOrderedAscending : NSOrderedDescending;
        } else if (xn != yn) {
            // A number sorts before a word, the way semver reads a prerelease.
            return xn ? NSOrderedAscending : NSOrderedDescending;
        } else {
            NSComparisonResult order = [x caseInsensitiveCompare:y];
            if (order != NSOrderedSame) return order;
        }
    }
    return NSOrderedSame;
}

// "3.5.8-alpha" against "3.5.8": the core numbers position by position, then a release over a prerelease.
BOOL SGVersionIsNewer(NSString *candidate, NSString *current) {
    NSString *left = SGVersionWithoutTag((candidate ?: @"").lowercaseString);
    NSString *right = SGVersionWithoutTag((current ?: @"").lowercaseString);
    NSArray<NSString *> *leftNumbers = [[left componentsSeparatedByString:@"-"][0] componentsSeparatedByString:@"."];
    NSArray<NSString *> *rightNumbers = [[right componentsSeparatedByString:@"-"][0] componentsSeparatedByString:@"."];
    for (NSUInteger i = 0; i < MAX(leftNumbers.count, rightNumbers.count); i++) {
        NSInteger a = i < leftNumbers.count ? leftNumbers[i].integerValue : 0;
        NSInteger b = i < rightNumbers.count ? rightNumbers[i].integerValue : 0;
        if (a != b) return a > b;
    }
    NSString *leftPre = prereleaseOf(left), *rightPre = prereleaseOf(right);
    if (!leftPre.length && rightPre.length) return YES;
    if (leftPre.length && !rightPre.length) return NO;
    return comparePrerelease(leftPre, rightPre) == NSOrderedDescending;
}

BOOL SGUpdateOffers(NSString *candidate, NSString *current) {
    return candidate.length > 0 && SGVersionIsNewer(candidate, current);
}

BOOL SGUpdateChannelIncludes(NSInteger selected, NSInteger releaseChannel) {
    return selected == 0 ? releaseChannel == 0
                         : selected == 1 && releaseChannel >= 0 && releaseChannel <= 3;
}

NSString *SGUpdateNewestVersion(NSDictionary<NSString *, NSString *> *versions, NSInteger channel) {
    static NSArray<NSString *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @[@"stable", @"nightly", @"alpha", @"rc"]; });
    if (channel != 0 && channel != 1) return nil;
    NSString *best = nil;
    NSInteger count = channel == 0 ? 1 : (NSInteger)keys.count;
    for (NSInteger i = 0; i < count; i++) {
        NSString *version = versions[keys[i]];
        if (![version isKindOfClass:NSString.class] || !version.length) continue;
        if (!best || SGVersionIsNewer(version, best)) best = version;
    }
    return best;
}

BOOL SGUpdateAlertApplies(NSDictionary *alert, NSString *version, NSInteger channel) {
    NSString *before = stringOr(alert[@"appliesBefore"], nil);
    if (before.length && !SGVersionIsNewer(before, version)) return NO;
    NSString *wanted = stringOr(alert[@"channel"], nil).lowercaseString;
    if (wanted.length) {
        NSInteger wantedChannel = -1;
        if ([wanted isEqualToString:@"stable"]) wantedChannel = 0;
        else if ([wanted isEqualToString:@"beta"] || [wanted isEqualToString:@"nightly"]
                 || [wanted isEqualToString:@"alpha"] || [wanted isEqualToString:@"rc"]) wantedChannel = 1;
        if (wantedChannel < 0 || !SGUpdateChannelIncludes(channel, wantedChannel)) return NO;
    }
    return YES;
}
