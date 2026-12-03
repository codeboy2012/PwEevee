// stats.fm, connected by the username of a public profile. Its public API needs no token for the
// listening totals, tops and recent history this reads; a private profile is reported as such.
#import <Foundation/Foundation.h>

#define SGKeyStatsFMUsername @"spotifyglass.statsfm.username"
#define SGKeyStatsFMPlayCount @"spotifyglass.statsfm.playCount"

extern NSNotificationName const SGStatsFMAccountDidChangeNotification;
extern NSNotificationName const SGStatsFMDataDidChangeNotification;
extern NSNotificationName const SGStatsFMPlayerSettingDidChangeNotification;

typedef NS_ENUM(NSInteger, SGStatsFMRange) {
    SGStatsFMRangeWeeks,      // the last 4 weeks
    SGStatsFMRangeMonths,     // the last 6 months
    SGStatsFMRangeLifetime,   // everything stats.fm has
};

@interface SGStatsFMTop : NSObject
@property (nonatomic) NSInteger position;
@property (nonatomic, copy) NSString *name, *detail;
@property (nonatomic) NSUInteger plays;
@property (nonatomic) int64_t ms;
@end

@interface SGStatsFMStats : NSObject
@property (nonatomic) NSUInteger plays, tracks, artists, albums;
@property (nonatomic) int64_t ms;
@property (nonatomic, copy) NSArray<SGStatsFMTop *> *topTracks, *topArtists;
@end

@interface SGStatsFMStream : NSObject
@property (nonatomic, copy) NSString *name, *artist, *album, *spotifyURI;
@property (nonatomic, strong) NSNumber *catalogID;
@property (nonatomic, strong) NSDate *date;
@end

NSString *SGStatsFMUsername(void);
BOOL SGStatsFMConnected(void);
// Checks that the username names a public profile before storing it. The message is suitable for an
// alert when it does not.
void SGStatsFMConnect(NSString *username, void (^done)(BOOL connected, NSString *message));
void SGStatsFMDisconnect(void);

// What has been fetched for the current account, or nil. Statistics are kept for five minutes.
SGStatsFMStats *SGStatsFMCachedStats(SGStatsFMRange range);
NSString *SGStatsFMSummary(SGStatsFMRange range);
void SGStatsFMFetchStats(SGStatsFMRange range, void (^done)(SGStatsFMStats *stats, NSString *message));

// Recent plays, newest first; nil until fetched. History is kept for a minute.
NSArray<SGStatsFMStream *> *SGStatsFMCachedHistory(void);
void SGStatsFMFetchHistory(void (^done)(NSArray<SGStatsFMStream *> *streams, NSString *message));

// The current track's all-time play count. `found` is NO when the account is private, the track is
// not in stats.fm's catalog, or there is no connected account; `failed` means a request failed and
// the caller may retry. It is fetched for each track activation rather than cached for the session,
// so a replay or a retry asks again.
void SGStatsFMPlayCount(NSString *title, NSString *artist, NSString *uri,
                        void (^done)(NSUInteger count, BOOL found, BOOL failed));
