// The parts of the update feed that can be checked without a network or a view: version ordering,
// which releases a channel is offered, and whether an alert belongs to this build and channel.
#import <Foundation/Foundation.h>

NSString *SGVersionWithoutTag(NSString *version);
BOOL SGVersionIsNewer(NSString *candidate, NSString *current);

// The whole "should this build be offered" rule: the feed's release must exist and be newer than the
// running build. Equal versions are not an update, which is what keeps a latest build quiet.
BOOL SGUpdateOffers(NSString *candidate, NSString *current);

// channel: 0 stable, 1 beta. releaseChannel: 0 stable, 1 nightly, 2 alpha, 3 rc.
// Stable carries stable only; Beta carries every published release, including release candidates.
BOOL SGUpdateChannelIncludes(NSInteger selected, NSInteger releaseChannel);

// The newest of the versions a channel carries, by the channel's key: stable, nightly, alpha, rc.
// Returned exactly as given, nil when none of them has a version.
NSString *SGUpdateNewestVersion(NSDictionary<NSString *, NSString *> *versions, NSInteger channel);

// An alert with no appliesBefore and no channel applies to all. A stable alert reaches both channels;
// an alpha, nightly, rc or beta alert stays on Beta. The old names still parse for published feeds.
BOOL SGUpdateAlertApplies(NSDictionary *alert, NSString *version, NSInteger channel);
