// The playing track's stats.fm play count, on the full player's cover. The badge is the only view
// PwEevee adds there; it follows the cover when the lyrics shrink it and hides when the cover is too
// small to read it. The count itself is asked for once per track, not on every layout pass.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/StatsFM/StatsFM.h"

static char kBadgeKey;
static NSHashTable<UIView *> *sg_covers;

@interface SGStatsFMPlayCountBadge : UIView
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, copy) NSString *uri;
@property (nonatomic) BOOL failed;
@property (nonatomic) NSTimeInterval retryAt;
@end

@implementation SGStatsFMPlayCountBadge

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.58];
    self.layer.cornerRadius = 11;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.hidden = YES;
    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    _label.textColor = UIColor.whiteColor;
    _label.textAlignment = NSTextAlignmentCenter;
    _label.isAccessibilityElement = YES;
    [self addSubview:_label];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = CGRectInset(self.bounds, 8, 0);
}

- (void)showCount:(NSUInteger)count {
    if (!count) {
        self.hidden = YES;
        _label.text = nil;
        return;
    }
    _label.text = [NSString stringWithFormat:count == 1 ? @"%lu play" : @"%lu plays",
                   (unsigned long)count];
    _label.accessibilityLabel = [NSString stringWithFormat:count == 1 ? @"%lu play on stats.fm"
                                                                    : @"%lu plays on stats.fm",
                                 (unsigned long)count];
    self.hidden = NO;
    [self setNeedsLayout];
}

@end

static void placeBadge(SGStatsFMPlayCountBadge *badge, UIView *cover) {
    [badge.label sizeToFit];
    CGFloat width = MAX(42, ceil(badge.label.bounds.size.width) + 18);
    badge.bounds = CGRectMake(0, 0, width, 22);
    badge.center = CGPointMake(12 + width / 2, CGRectGetHeight(cover.bounds) - 23);
    badge.label.frame = badge.bounds;
    // A small cover (the lyrics thumbnail) hides it; a count that has not arrived yet has no text.
    badge.hidden = CGRectGetWidth(cover.bounds) < 200 || !badge.label.text.length;
}

static SGStatsFMPlayCountBadge *badgeIn(UIView *cover) {
    SGStatsFMPlayCountBadge *badge = objc_getAssociatedObject(cover, &kBadgeKey);
    if (badge) return badge;
    badge = [[SGStatsFMPlayCountBadge alloc] initWithFrame:CGRectZero];
    objc_setAssociatedObject(cover, &kBadgeKey, badge, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [cover addSubview:badge];
    if (sg_covers) [sg_covers addObject:cover];
    return badge;
}

static void updateBadge(UIView *cover, BOOL force) {
    if (!cover || CGRectGetWidth(cover.bounds) < 200) {
        SGStatsFMPlayCountBadge *small = objc_getAssociatedObject(cover, &kBadgeKey);
        small.hidden = YES;
        return;
    }
    SGStatsFMPlayCountBadge *badge = badgeIn(cover);
    BOOL on = SGStatsFMConnected() && SGFlag(SGKeyStatsFMPlayCount, YES);
    SPTPlayerState *state = on ? SGPlayerState() : nil;
    NSString *uri = SGURIString(state.track.URI);
    NSString *title = state.track.trackTitle, *artist = state.track.artistName;
    if (!on || !uri.length || !title.length) {
        badge.hidden = YES;
        badge.uri = nil;
        badge.label.text = nil;
        return;
    }

    BOOL retry = badge.failed && [NSDate timeIntervalSinceReferenceDate] >= badge.retryAt;
    if (force || retry || ![badge.uri isEqualToString:uri]) {
        badge.uri = uri;
        badge.failed = NO;
        badge.retryAt = 0;
        badge.hidden = YES;
        badge.label.text = nil;
        // Each activation asks again: a replay must not keep the count from its first play.
        SGStatsFMPlayCount(title, artist ?: @"", uri, ^(NSUInteger count, BOOL known, BOOL failed) {
            if (![badge.uri isEqualToString:uri]) return;
            if (failed) {
                badge.failed = YES;
                badge.retryAt = [NSDate timeIntervalSinceReferenceDate] + 30;
                [badge showCount:0];
                // A single timeout or 429 should not hide the count for the rest of the track.
                __weak UIView *weakCover = badge.superview;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    UIView *cover = weakCover;
                    if (cover) updateBadge(cover, NO);
                });
                return;
            }
            [badge showCount:known ? count : 0];
            placeBadge(badge, badge.superview);
        });
    }
    placeBadge(badge, cover);
}

@interface SGStatsFMPlayerWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGStatsFMPlayerWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    for (UIView *cover in sg_covers.allObjects) updateBadge(cover, NO);
}
@end

static SGStatsFMPlayerWatcher *sg_playerWatcher;

static void refreshAllCovers(void) {
    for (UIView *cover in sg_covers.allObjects) updateBadge(cover, YES);
}

%hook _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView
- (void)viewDidLayoutSubviews {
    %orig;
    updateBadge((UIView *)self, NO);
}
%end

%ctor {
    if (!NSClassFromString(@"_TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView")) return;
    %init;
    sg_covers = [NSHashTable weakObjectsHashTable];
    sg_playerWatcher = [SGStatsFMPlayerWatcher new];
    SGAddPlayerStateObserver(sg_playerWatcher);
    NSArray<NSNotificationName> *names = @[SGStatsFMAccountDidChangeNotification,
                                           SGStatsFMPlayerSettingDidChangeNotification];
    for (NSNotificationName name in names) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) { refreshAllCovers(); }];
    }
}
