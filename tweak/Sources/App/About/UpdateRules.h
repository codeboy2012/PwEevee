// The parts of the update feed that can be checked without a network or a view: version ordering,
// which releases a channel is offered, and whether an alert belongs to this build and channel.
#import <Foundation/Foundation.h>

NSString *SGVersionWithoutTag(NSString *version);
BOOL SGVersionIsNewer(NSString *candidate, NSString *current);

// The whole "should this build be offered" rule: the feed's release must exist and be newer than the
// running build. Equal versions are not an update, which is what keeps a latest build quiet.
BOOL SGUpdateOffers(NSString *candidate, NSString *current);

// channel: 0 stable, 1 nightly, 2 alpha. A channel carries its own releases and every one below it:
// stable only stable, nightly nightly and stable, alpha every release.
BOOL SGUpdateChannelIncludes(NSInteger selected, NSInteger releaseChannel);

// The newest of the versions a channel carries, by the channel's key: stable, nightly, alpha.
// Returned exactly as given, nil when none of them has a version.
NSString *SGUpdateNewestVersion(NSDictionary<NSString *, NSString *> *versions, NSInteger channel);

// An alert with no appliesBefore and no channel applies to all. A channel alert follows the same rule
// as a release: a stable alert reaches nightly and alpha too, a nightly alert reaches alpha.
BOOL SGUpdateAlertApplies(NSDictionary *alert, NSString *version, NSInteger channel);
