// Animated covers everywhere (experimental): the playing track's moving artwork drawn over its cover wherever a
// list shows that cover — the now playing bar, the queue, an artist page, Home, Your Library, Search. The clip is
// the one the player already plays and keeps (AnimatedArtwork.h's SGMotionClipFor, the Canvas or Apple Music's
// animated cover), so nothing is downloaded twice and nothing else decides what a cover looks like.
//
// Which view is "the playing track's cover": the image a list puts in its image view is matched against the
// artwork the player published for the track — the same UIImage or, far more often, the same decoded CGImage out
// of Spotify's cache. A cover that is a different decode of the same artwork is not matched, so this can miss;
// it never matches a different track's cover, which is the failure that matters. Off by default, and marked
// experimental in settings. A cover's clip is taken away again when the view is given an image that is not the
// playing artwork, when the view leaves its window, and while Spotify is in the background: a recycled cell must
// never keep the previous track's video running over the cover that replaced it.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

@class SPTPlayerTrack;

// A list cover is small: 512 px is more than any of them shows, and a quarter of the player's own download.
static const CGFloat kCoverPixels = 512;

// Spotify is in the background: every cover's player is paused, and nothing new starts until it comes back.
static BOOL sg_background;

#pragma mark - one clip over one cover

// A view whose layer is the player's: UIKit resizes it with the cover, which a bare CALayer cannot be asked to do
// on iOS (CALayer's autoresizingMask is unavailable there).
@interface SGMotionVideoView : UIView
@end

@implementation SGMotionVideoView
+ (Class)layerClass {
    return AVPlayerLayer.class;
}
@end

@interface SGMotionCover : NSObject
- (instancetype)initWithHost:(UIView *)host clip:(NSURL *)clip;
- (void)play:(NSURL *)clip;
- (void)pause;
- (void)resume;
- (void)stop;
@end

@implementation SGMotionCover {
    AVQueuePlayer *_player;
    AVPlayerLooper *_looper;
    SGMotionVideoView *_video;
    NSURL *_clip;
}

- (instancetype)initWithHost:(UIView *)host clip:(NSURL *)clip {
    if (!(self = [super init])) return nil;
    _video = [SGMotionVideoView new];
    _video.frame = host.bounds;
    _video.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _video.userInteractionEnabled = NO;
    ((AVPlayerLayer *)_video.layer).videoGravity = AVLayerVideoGravityResizeAspectFill;
    [host addSubview:_video];
    [self play:clip];
    return self;
}

// A fresh looper per clip: an AVPlayerItem cannot be handed to a second looper, and the old player and its item
// are released with the assignments. The same clip again is the same player — a cell that scrolls back in must not
// start its cover over from the first frame.
- (void)play:(NSURL *)clip {
    if (!clip) return;
    if (_player && _looper && [_clip isEqual:clip]) {
        [self resume];
        return;
    }
    AVQueuePlayer *player = [AVQueuePlayer new];
    player.muted = YES;
    player.actionAtItemEnd = AVPlayerActionAtItemEndAdvance;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:clip];
    _looper = [AVPlayerLooper playerLooperWithPlayer:player templateItem:item];
    _player = player;
    _clip = clip;
    ((AVPlayerLayer *)_video.layer).player = player;
    [self resume];
}

// A paused player holds the frame it had, so a cover that comes back from the background shows its cover rather
// than a black rectangle, and nothing is decoded while Spotify is not on screen.
- (void)pause {
    [_player pause];
}

- (void)resume {
    if (!_player || sg_background) return;
    [_player play];
}

- (void)stop {
    [_player pause];
    ((AVPlayerLayer *)_video.layer).player = nil;
    [_video removeFromSuperview];
    _looper = nil;
    _player = nil;
    _clip = nil;
}

- (void)dealloc {
    [self stop];
}
@end

#pragma mark - the covers it knows

static char kCoverKey;
static NSHashTable<UIView *> *sg_hosts;   // weak: a cell that went away took its cover with it
static NSURL *sg_clip;                    // the playing track's clip, nil until the walk finds one
static NSString *sg_uri;
static UIImage *sg_artwork;               // the image that means "this view is the playing track's cover"
static BOOL sg_walking;

BOOL SGMotionEverywhereOn(void) {
    return SGFlag(SGKeyMotionEverywhere, NO);
}

// Called for every image view in the app, so a view that never had a cover costs one lookup and nothing else.
static void detach(UIView *host) {
    SGMotionCover *cover = objc_getAssociatedObject(host, &kCoverKey);
    if (!cover) return;
    [cover stop];
    objc_setAssociatedObject(host, &kCoverKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [sg_hosts removeObject:host];
}

static void attach(UIView *host) {
    if (!sg_clip) return;
    SGMotionCover *cover = objc_getAssociatedObject(host, &kCoverKey);
    if (cover) {
        [cover play:sg_clip];
    } else {
        cover = [[SGMotionCover alloc] initWithHost:host clip:sg_clip];
        objc_setAssociatedObject(host, &kCoverKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [sg_hosts addObject:host];
    SGLog(@"motion everywhere: clip over a %.0fx%.0f cover", host.bounds.size.width, host.bounds.size.height);
}

// Whether this image is the playing track's: the same object, or the same decode of it, which is what a list's
// image view usually gets out of Spotify's cache.
static BOOL isPlayingArtwork(UIImage *image) {
    if (!image || !sg_artwork) return NO;
    if (image == sg_artwork) return YES;
    return image.CGImage && sg_artwork.CGImage && image.CGImage == sg_artwork.CGImage;
}

#pragma mark - Spotify in the background

static NSArray *sg_backgroundObservers;

static void watchBackground(void) {
    if (sg_backgroundObservers) return;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    sg_backgroundObservers = @[
        [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil
                        usingBlock:^(NSNotification *note) {
            sg_background = YES;
            for (UIView *host in sg_hosts.allObjects)
                [(SGMotionCover *)objc_getAssociatedObject(host, &kCoverKey) pause];
        }],
        [center addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil
                        usingBlock:^(NSNotification *note) {
            sg_background = NO;
            if (!SGMotionEverywhereOn()) return;
            for (UIView *host in sg_hosts.allObjects)
                [(SGMotionCover *)objc_getAssociatedObject(host, &kCoverKey) resume];
        }],
    ];
}

#pragma mark - following the player

@interface SGMotionEverywhereWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGMotionEverywhereWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGMotionEverywhereOn()) return;
    NSString *uri = SGURIString(state.track.URI);
    if (!uri.length) return;
    if (![uri isEqualToString:sg_uri]) {
        sg_uri = [uri copy];
        sg_clip = nil;
        sg_artwork = SGRNowPlayingArtwork(NULL, NULL);
        for (UIView *host in sg_hosts.allObjects) detach(host);
        [sg_hosts removeAllObjects];
    }
    if (sg_clip || sg_walking) return;
    sg_walking = YES;
    SPTPlayerTrack *track = state.track;
    SGMotionClipFor(uri, SGMotionCanvasIn(track.metadata), track.artistName, nil, SGMotionSquare, kCoverPixels,
                    ^(NSURL *file, NSString *source) {
        sg_walking = NO;
        if (!file || ![uri isEqualToString:sg_uri] || !SGMotionEverywhereOn()) return;
        sg_clip = file;
        NSString *identity = nil;
        sg_artwork = SGRNowPlayingArtwork(NULL, &identity);
        SGLog(@"motion everywhere: %@ has a clip from %@", uri, source ?: @"a source");
    });
}
@end

static SGMotionEverywhereWatcher *sg_watcher;

void SGMotionEverywhereApply(void) {
    if (!SGMotionEverywhereOn()) {
        for (UIView *host in sg_hosts.allObjects) detach(host);
        [sg_hosts removeAllObjects];
        sg_clip = nil;
        sg_uri = nil;
        SGLog(@"motion everywhere: off");
        return;
    }
    if (!sg_hosts) sg_hosts = [NSHashTable weakObjectsHashTable];
    sg_background = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
    watchBackground();
    if (!sg_watcher) {
        sg_watcher = [SGMotionEverywhereWatcher new];
        SGAddPlayerStateObserver(sg_watcher);
    }
    sg_uri = nil;   // the next state change walks the playing track again
    SGLog(@"motion everywhere: on");
}

#pragma mark - every cover that is set

%hook UIImageView
- (void)setImage:(UIImage *)image {
    %orig;
    if (!SGMotionEverywhereOn()) return;
    // A different track's cover, or no cover at all: the clip here belongs to the image that just left.
    if (!isPlayingArtwork(image)) {
        detach(self);
        return;
    }
    if (!sg_clip || self.bounds.size.width < 32 || self.bounds.size.height < 32) return;
    attach(self);
}

// A cell that scrolled out of its table, a bar that was torn down: nothing of this view's keeps playing.
- (void)didMoveToWindow {
    %orig;
    if (!SGMotionEverywhereOn()) return;
    if (!self.window) {
        detach(self);
        return;
    }
    if (!sg_clip || self.bounds.size.width < 32 || self.bounds.size.height < 32) return;
    if (!isPlayingArtwork(self.image)) return;
    attach(self);
}
%end
