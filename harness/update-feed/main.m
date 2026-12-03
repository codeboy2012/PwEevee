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
        require(!SGUpdateOffers(@"3.5.8.7-alpha", @"3.5.8.7-alpha"), @"A latest alpha is not offered again");
        require(!SGUpdateOffers(@"3.5.9", @"3.5.9"), @"A latest stable build is not offered again");
        require(SGUpdateOffers(@"3.5.9", @"3.1.6.1"), @"A newer stable is offered to an older build");

        NSDictionary *current = @{@"appliesBefore": @"3.5.8.7-alpha", @"channel": @"alpha"};
        require(SGUpdateAlertApplies(current, @"3.5.8-alpha", 2), @"The launch alert reaches older alphas");
        require(!SGUpdateAlertApplies(current, @"3.5.8.7-alpha", 2), @"The launch alert is absent on the fixed alpha");
        require(!SGUpdateAlertApplies(current, @"3.5.8.7", 2), @"The launch alert is absent on its release");
        require(!SGUpdateAlertApplies(current, @"3.5.8-alpha", 0), @"The launch alert stays off the stable channel");
        require(!SGUpdateAlertApplies(current, @"3.5.9", 2), @"The launch alert stops at the stable build");
        require(SGUpdateAlertApplies(@{}, @"3.5.8.7-alpha", 2), @"An alert without constraints applies");
        puts("PASS: version ordering, tag stripping and alert version/channel gating");
    }
    return 0;
}
