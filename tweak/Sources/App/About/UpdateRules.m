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
    return [leftPre compare:rightPre] == NSOrderedDescending;
}

BOOL SGUpdateOffers(NSString *candidate, NSString *current) {
    return candidate.length > 0 && SGVersionIsNewer(candidate, current);
}

BOOL SGUpdateAlertApplies(NSDictionary *alert, NSString *version, NSInteger channel) {
    NSString *before = stringOr(alert[@"appliesBefore"], nil);
    if (before.length && !SGVersionIsNewer(before, version)) return NO;
    NSString *wanted = stringOr(alert[@"channel"], nil).lowercaseString;
    if (wanted.length) {
        NSString *selected = channel == 1 ? @"nightly" : (channel == 2 ? @"alpha" : @"stable");
        if (![wanted isEqualToString:selected]) return NO;
    }
    return YES;
}
