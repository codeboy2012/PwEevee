#import <Foundation/Foundation.h>
#import "App/About/UpdateRules.h"

static void require(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        require([SGVersionWithoutTag(@"v3.5.8.7-alpha") isEqualToString:@"3.5.8.7-alpha"], @"Tags are stripped");
        require(SGVersionIsNewer(@"3.5.8.7-alpha", @"3.5.8-alpha"), @"The fourth number is newer");
        require(SGVersionIsNewer(@"3.5.8.7-alpha", @"3.5.7-alpha"), @"A higher minor is newer");
        require(!SGVersionIsNewer(@"3.5.8.7-alpha", @"3.5.8.7-alpha"), @"Equal versions are not newer");
        require(!SGVersionIsNewer(@"3.5.8.7-alpha", @"3.5.8.7"), @"A prerelease is older than its release");
        require(SGVersionIsNewer(@"3.5.9", @"3.5.8.7-alpha"), @"The stable 3.5.9 is newer than the last alpha");
        require(!SGVersionIsNewer(@"3.5.9", @"3.5.9"), @"The stable build does not update itself");
        require(SGVersionIsNewer(@"3.5.9", @"3.5.8.7"), @"A stable release is newer than its prerelease");
        require(SGVersionIsNewer(@"3.5.9-rc.10", @"3.5.9-rc.2"), @"A two-digit prerelease compares as a number");
        require(!SGVersionIsNewer(@"3.5.9-rc.2", @"3.5.9-rc.10"), @"A lower prerelease is not newer");
        require(SGVersionIsNewer(@"3.5.9-alpha.2", @"3.5.9-alpha"), @"A longer prerelease is newer");
        require(!SGVersionIsNewer(@"3.5.9-alpha", @"3.5.9-alpha.2"), @"A shorter prerelease is older");
        require(!SGUpdateOffers(@"3.5.8.7-alpha", @"3.5.8.7-alpha"), @"A latest alpha is not offered again");
        require(!SGUpdateOffers(@"3.5.9", @"3.5.9"), @"A latest stable build is not offered again");
        require(SGUpdateOffers(@"3.5.9", @"3.1.6.1"), @"A newer stable is offered to an older build");

        require(SGUpdateChannelIncludes(0, 0) && !SGUpdateChannelIncludes(0, 1) &&
                !SGUpdateChannelIncludes(0, 2) && !SGUpdateChannelIncludes(0, 3),
                @"Stable carries stable releases only");
        require(SGUpdateChannelIncludes(1, 0) && SGUpdateChannelIncludes(1, 1) &&
                SGUpdateChannelIncludes(1, 2) && SGUpdateChannelIncludes(1, 3),
                @"Beta carries RC, alpha, nightly and stable releases");
        require(!SGUpdateChannelIncludes(2, 0), @"An unknown channel carries nothing");

        NSDictionary *releases = @{@"stable": @"3.1.6.1", @"nightly": @"2.1.0-pre",
                                   @"alpha": @"3.5.8.7-alpha", @"rc": @"3.5.9-rc.4"};
        require([SGUpdateNewestVersion(releases, 0) isEqualToString:@"3.1.6.1"], @"Stable picks the stable release");
        require([SGUpdateNewestVersion(releases, 1) isEqualToString:@"3.5.9-rc.4"],
                @"Beta picks the RC when it is newest");
        NSDictionary *newerNightly = @{@"stable": @"3.1.6.1", @"nightly": @"3.2.0-pre", @"rc": @"3.1.0-rc.1"};
        require([SGUpdateNewestVersion(newerNightly, 1) isEqualToString: @"3.2.0-pre"],
                @"Beta takes the newer nightly over an older RC");
        require(SGUpdateNewestVersion(@{}, 1) == nil, @"No releases means nothing to offer");

        NSDictionary *stableAlert = @{@"channel": @"stable"};
        require(SGUpdateAlertApplies(stableAlert, @"3.5.8.7-alpha", 0), @"A stable alert reaches stable");
        require(SGUpdateAlertApplies(stableAlert, @"3.5.8.7-alpha", 1), @"A stable alert reaches beta");
        NSDictionary *nightlyAlert = @{@"channel": @"nightly"};
        require(!SGUpdateAlertApplies(nightlyAlert, @"3.5.8.7-alpha", 0), @"A nightly alert stays off stable");
        require(SGUpdateAlertApplies(nightlyAlert, @"3.5.8.7-alpha", 1), @"A nightly alert reaches beta");
        NSDictionary *alphaAlert = @{@"channel": @"alpha"};
        require(!SGUpdateAlertApplies(alphaAlert, @"3.5.8.7-alpha", 0), @"An alpha alert stays off stable");
        require(SGUpdateAlertApplies(alphaAlert, @"3.5.8.7-alpha", 1), @"An alpha alert reaches beta");
        NSDictionary *rcAlert = @{@"channel": @"rc"};
        require(!SGUpdateAlertApplies(rcAlert, @"3.5.9-rc.4", 0), @"An RC alert stays off stable");
        require(SGUpdateAlertApplies(rcAlert, @"3.5.9-rc.4", 1), @"An RC alert reaches beta");
        require(!SGUpdateAlertApplies(@{@"channel": @"unknown"}, @"3.5.8.7-alpha", 1), @"An unknown alert channel matches nothing");

        NSDictionary *current = @{@"appliesBefore": @"3.5.8.7-alpha", @"channel": @"alpha"};
        require(SGUpdateAlertApplies(current, @"3.5.8-alpha", 1), @"The launch alert reaches older builds on beta");
        require(!SGUpdateAlertApplies(current, @"3.5.8.7-alpha", 1), @"The launch alert is absent on the fixed alpha");
        require(!SGUpdateAlertApplies(current, @"3.5.8.7", 1), @"The launch alert is absent on its release");
        require(!SGUpdateAlertApplies(current, @"3.5.8-alpha", 0), @"The launch alert stays off the stable channel");
        require(!SGUpdateAlertApplies(current, @"3.5.9", 1), @"The launch alert stops at the stable build");
        require(SGUpdateAlertApplies(@{}, @"3.5.8.7-alpha", 1), @"An alert without constraints applies");
        puts("PASS: version ordering, channel release sets, tag stripping and alert gating");
    }
    return 0;
}
