// The parts of the update feed that can be checked without a network or a view: version ordering,
// and whether an alert belongs to this build and channel.
#import <Foundation/Foundation.h>

NSString *SGVersionWithoutTag(NSString *version);
BOOL SGVersionIsNewer(NSString *candidate, NSString *current);

// The whole "should this build be offered" rule: the feed's release must exist and be newer than the
// running build. Equal versions are not an update, which is what keeps a latest build quiet.
BOOL SGUpdateOffers(NSString *candidate, NSString *current);

// channel: 0 stable, 1 nightly, 2 alpha. An alert with no appliesBefore and no channel applies to all.
BOOL SGUpdateAlertApplies(NSDictionary *alert, NSString *version, NSInteger channel);
