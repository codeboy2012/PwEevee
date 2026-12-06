// Player redesign: the lyrics come to the player itself, the way the Music app shows them. The player
// is one screen and does not scroll (PlayerScroll.x), so the footer's lyrics glyph is the only way to
// them: it shrinks the cover into a thumbnail at the top of the artwork band, lifts the track's title
// up beside it, and fades the Apple Music style lines (Redesigned/Lyrics/SGRKaraokeView.h) into the
// room that frees between the title and the progress bar. Tapping it again puts the cover back.
//
// Nothing of Spotify's is taken apart for it. The cover is the Kit's now playing artwork drawn again
// in a view of the redesign's own, flown from where Spotify's cover is drawn to where the thumbnail
// belongs, while Spotify's list of covers goes to alpha 0 underneath: one view to move instead of a
// paging list of them, and the two pictures are the same one, so the swap is not seen. The title row
// is Spotify's own unit translated, the way PlayerFooter.x moves the footer's controls -- a transform
// survives the stack view laying its arranged views out again -- with a mask over it where the controls
// it moved toward begin, so a long title fades out before them instead of running under them. The row
// of chips over it (Switch to video) goes while the lines are up, since they take the room it sits in.
//
// Tree (trees/clean/player/01.txt): SPTNowPlayingView (:26) holds the content layers, the header row
// (:91), and id=npv.bottomStackView {0, 576.67, 402, 236} (:127) whose arranged views are the
// information unit {0, 0, 402, 64} (:160, the title, the artist and the add button), the duration unit
// {0, 64, 402, 40} (:209), the controls (:240) and the footer (:295). The title is
// id=now-playing-title-label and the artist id=now-playing-subtitle-label (:174, :185), both inside one
// arranged element view {12, 2.33, 304, 43.33} of the unit's row. Every measurement here is taken from
// the views themselves, since a player with a volume row or another mode's units has other numbers.
//
// The geometry is re-applied on every layout pass of the units, since a new track rebuilds the
// elements inside them, and it is undone before the player closes: the bar morphs back into a full
// size cover, which a thumbnail would not match.
#import <UIKit/UIGestureRecognizerSubclass.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Redesigned/Lyrics/SGRSingControl.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Sing/SGSingController.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "Shared/Player/PlayerState.h"
#import "Player.h"

static const CGFloat kThumbSide = 72;          // the cover once the lyrics are up
static const CGFloat kThumbGap = 16;           // between the thumbnail and the title beside it
static const CGFloat kTitleGap = 12;           // between the title and the controls at the trailing edge
static const CGFloat kTitleFade = 20;          // over how much of its end a title too long to fit fades out
static const CGFloat kThumbTop = 8;            // below the top of the artwork band
static const CGFloat kLyricsTop = 20;          // between the title row and the first line
static const CGFloat kLyricsBottom = 8;        // above the progress bar
// The lines are a surface arriving, not something moving: they come up from just under full size as the
// room for them opens, and go at once when it closes. An exit the eye waits through reads as a stall.
static const CGFloat kLyricsEnterScale = 0.96;
static const NSTimeInterval kLyricsIn = 0.3, kLyricsInDelay = 0.12, kLyricsOut = 0.16;
// A track that changes while the lines are up has this long to bring its own before they are put away. A
// look for them still running then is waited out, since a local file's sources are asked one after another,
// up to 6 s each, with a Musixmatch token fetched first the first time.
static const NSTimeInterval kLyricsGrace = 3;
// Below this the player has not laid out yet and nothing can be measured from it.
static const CGFloat kLivingHeight = 200;
// The lines on their own: the controls under them fade after this long without a touch.
static const NSTimeInterval kRest = 4;

static char kOverlayKey, kPlateKey, kTitleKey, kArtistKey, kStackKey;
static BOOL sg_open;
static BOOL sg_moving;                      // the transition is in flight, so no layout pass may re-place it
static __weak UIView *sg_host;              // SPTNowPlayingView
static __weak UIViewController *sg_info, *sg_duration, *sg_floating;
static __weak UIView *sg_titleElement;      // the arranged element view holding the title and the artist
static __weak UIViewController *sg_player;  // NowPlayingViewController, whose units the controls are
static BOOL sg_alone;                       // the lines have the player to themselves
static BOOL sg_touching;                    // a finger is on the player, which holds the clock (SGRPlayerTouchWatcher)
static BOOL sg_singHolding;                 // Sing's open capsule or explanation holds the controls up
static NSTimer *sg_rest;
static __weak UIGestureRecognizer *sg_wake; // on the player, on while alone: the tap that brings the controls back
@class SGRPlayerLyricsOverlay;
static void syncSingControl(SGRPlayerLyricsOverlay *overlay);
static void restartRest(void);
static UIView *infoUnitView(void);
static BOOL sg_usableUnit(UIView *view);

#pragma mark - the overlay

// The thumbnail and the lines, side by side under one view so the lines' own view has no sibling of
// ours to hide: SGRKaraokeView takes the whole of whatever it is put in and dims what is next to it.
@interface SGRPlayerLyricsOverlay : UIView
@property (nonatomic, readonly) UIView *thumb;       // the cover, at full size, moved by its transform
@property (nonatomic, readonly) UIImageView *cover;
@property (nonatomic, readonly) UIView *stage;       // holds the lines' view alone
@property (nonatomic, readonly) SGRKaraokeView *lyrics;
@end

@implementation SGRPlayerLyricsOverlay {
    UIView *_thumb, *_stage;
    UIImageView *_cover;
    SGRKaraokeView *_lyrics;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _thumb = [[UIView alloc] initWithFrame:CGRectZero];
    // A tap on the cover beside the lines brings the full player back.
    [_thumb addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(sgr_thumbTapped)]];
    _thumb.isAccessibilityElement = YES;
    _thumb.accessibilityLabel = @"Show the player";
    _thumb.accessibilityTraits = UIAccessibilityTraitButton;
    _cover = [[UIImageView alloc] initWithFrame:CGRectZero];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_thumb addSubview:_cover];
    _stage = [[UIView alloc] initWithFrame:CGRectZero];
    [self addSubview:_stage];
    [self addSubview:_thumb];
    return self;
}

- (void)sgr_thumbTapped {
    if (SGRPlayerLyricsOpen() && !sg_moving) SGRPlayerToggleLyrics();
}

- (UIView *)thumb { return _thumb; }
- (UIImageView *)cover { return _cover; }
- (UIView *)stage { return _stage; }

// The lines seek when they are tapped and the thumbnail brings the player back, so everywhere else the
// overlay would only swallow touches: a view that takes them does, even with nothing on it.
//
// What it hands them to instead is the title row. Translated to the top of the player it is drawn well
// outside the stack view it is arranged in, and UIKit stops looking at a view whose bounds the touch is
// not in, so the add button and the menu that rode up with it are past Spotify's own reach. Asked here
// directly, the row answers for where it is drawn.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit != self) return hit;
    UIView *row = SGRPlayerLyricsOpen() ? infoUnitView() : nil;
    UIView *inRow = sg_usableUnit(row) ? [row hitTest:[row convertPoint:point fromView:self] withEvent:event] : nil;
    return inRow == row ? nil : inRow;
}

// Made on the first tap and kept afterward: it measures the song for its width before it can place a
// line, so a view built again on every tap would show nothing for the first frames. Out of the window
// it costs nothing -- its display link only runs while it is in one.
- (SGRKaraokeView *)lyrics {
    if (!_lyrics) {
        _lyrics = [[SGRKaraokeView alloc] initWithFrame:_stage.bounds];
        _lyrics.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        // Sing's mic stays while the lines are on their own, moving down with them (setAlone).
        _lyrics.keepsSing = YES;
    }
    if (_lyrics.superview != _stage) [_stage addSubview:_lyrics];
    _lyrics.frame = _stage.bounds;
    return _lyrics;
}

@end

static SGRPlayerLyricsOverlay *overlayIn(UIView *host) {
    SGRPlayerLyricsOverlay *overlay = objc_getAssociatedObject(host, &kOverlayKey);
    if (!overlay) {
        overlay = [[SGRPlayerLyricsOverlay alloc] initWithFrame:host.bounds];
        objc_setAssociatedObject(host, &kOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // On top of the player: it reaches from under the header row down to the progress bar, so it is over
    // the covers and the gradients and clear of every control. Under them instead, the mixing background
    // Spotify keeps between the two (01.txt:72) would be free to draw over the lines.
    // Kept on top here and in replace(): Spotify adds Mix's transition cards later, over the lines.
    if (overlay.superview != host) [host addSubview:overlay];
    else if (host.subviews.lastObject != overlay) [host bringSubviewToFront:overlay];
    return overlay;
}

#pragma mark - the measurements

typedef struct {
    BOOL ok;
    CGRect cover;     // where Spotify draws the cover now, in the player
    CGRect thumb;     // where it goes
    CGRect stage;     // where the lines go
    CGFloat lift;     // how far the title row rises
    CGFloat shift;    // how far the title slides right to clear the thumbnail, 0 when it sits under it
} SGRLyricsLayout;

// What a view's frame would be with the translation this file put on it left out.
static CGRect untransformed(UIView *view, UIView *host) {
    CGRect frame = SGFrameIn(view, host);
    CGAffineTransform t = view.transform;
    return CGRectOffset(frame, -t.tx, -t.ty);
}

// A controller can exist before its SwiftUI content has a frame. Treat that wrapper as missing so the
// view-tree fallbacks below can find the arranged unit that is actually laid out.
static BOOL sg_usableUnit(UIView *view) {
    if (!view || view.hidden || view.alpha < 0.01) return NO;
    CGSize size = view.bounds.size;
    return size.width >= 1 && size.height >= 1;
}

// The units Spotify lays the player out with, found from the views when their controllers have not
// reported yet: the title label names the information unit, and the unit below it is the duration.
static UIView *infoUnitView(void) {
    UIView *info = sg_info.viewIfLoaded;
    if (sg_usableUnit(info)) return info;
    UIView *host = sg_host;
    if (!host) return nil;
    UIView *stack = SGRFindByIdentifier(host, @"npv.bottomStackView", &kStackKey);
    UIView *title = SGRFindByIdentifier(host, @"now-playing-title-label", &kTitleKey);
    if (stack && title) {
        for (UIView *v = title; v && v != stack; v = v.superview) {
            if (v.superview == stack) {
                if (sg_usableUnit(v)) return v;
                break;
            }
        }
    }
    // A player without the identifier: the arranged view of a vertical stack that holds the title.
    for (UIView *v = title; v && v != host; v = v.superview) {
        if (![v.superview isKindOfClass:UIStackView.class]) continue;
        UIStackView *owner = (UIStackView *)v.superview;
        if (owner.axis == UILayoutConstraintAxisVertical && [owner.arrangedSubviews containsObject:v]
            && owner.arrangedSubviews.count >= 4 && sg_usableUnit(v)) return v;
    }
    // The bottom stack's own order is information, duration, controls, footer. Its first arranged
    // view is the title row even when Spotify has renamed the label this file looks for.
    if ([stack isKindOfClass:UIStackView.class] && ((UIStackView *)stack).arrangedSubviews.count >= 2) {
        UIView *candidate = ((UIStackView *)stack).arrangedSubviews.firstObject;
        if (sg_usableUnit(candidate)) return candidate;
    }
    __block UIView *first = nil;
    SGForEachView(host, ^(UIView *view) {
        if (first || ![view isKindOfClass:UIStackView.class]) return;
        UIStackView *candidate = (UIStackView *)view;
        if (candidate.axis == UILayoutConstraintAxisVertical && candidate.arrangedSubviews.count >= 4)
            first = candidate.arrangedSubviews.firstObject;
    });
    return sg_usableUnit(first) ? first : nil;
}

static UIView *durationUnitView(UIView *info) {
    UIView *duration = sg_duration.viewIfLoaded;
    if (sg_usableUnit(duration)) return duration;
    UIView *host = sg_host;
    UIView *stack = SGRFindByIdentifier(host, @"npv.bottomStackView", &kStackKey);
    if (info && [info.superview isKindOfClass:UIStackView.class]) {
        UIStackView *owner = (UIStackView *)info.superview;
        NSArray<UIView *> *views = owner.arrangedSubviews;
        NSUInteger index = [views indexOfObject:info];
        // Only a vertical unit row has the duration after the title; the artist row is horizontal.
        BOOL bottom = owner == stack || (owner.axis == UILayoutConstraintAxisVertical && views.count >= 4);
        if (bottom && index != NSNotFound && index + 1 < views.count) {
            UIView *next = views[index + 1];
            if (sg_usableUnit(next)) return next;
        }
    }
    if ([stack isKindOfClass:UIStackView.class] && ((UIStackView *)stack).arrangedSubviews.count >= 2) {
        UIView *next = ((UIStackView *)stack).arrangedSubviews[1];
        if (sg_usableUnit(next)) return next;
    }
    UIView *time = SGRFindByIdentifier(host, @"now-playing-time-take-label", NULL);
    if (stack && time) {
        for (UIView *v = time; v && v != stack; v = v.superview) {
            if (v.superview == stack) {
                if (sg_usableUnit(v)) return v;
                break;
            }
        }
    }
    return nil;
}

// The artwork band when the cover cannot be measured: the room between the header and the title row.
// The thumbnail still lands at the top of it, so the lines open rather than the tap doing nothing.
static CGRect artworkAreaFallback(UIView *host, CGRect row) {
    CGRect safe = UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets);
    CGFloat top = CGRectGetMinY(safe) + 50;
    CGFloat bottom = CGRectGetMinY(row);
    if (bottom - top < kThumbSide + 24) top = MAX(CGRectGetMinY(safe), bottom - kThumbSide - 24);
    return CGRectMake(CGRectGetMinX(safe), top, MAX(safe.size.width, 1), MAX(bottom - top, 0));
}

static SGRLyricsLayout layoutIn(UIView *host) {
    SGRLyricsLayout l = {0};
    UIView *info = infoUnitView();
    UIView *duration = info ? durationUnitView(info) : nil;
    UIView *title = sg_usableUnit(sg_titleElement) ? sg_titleElement : nil;
    if (!host || host.bounds.size.height < kLivingHeight || !sg_usableUnit(info)) return l;
    CGRect row = untransformed(info, host);
    if (row.size.width < 1 || row.size.height < 1) return l;
    CGRect bar = sg_usableUnit(duration) ? untransformed(duration, host) : CGRectNull;
    CGRect area = SGRPlayerArtworkAreaIn(host), cover = SGRPlayerCoverFrameIn(host);
    BOOL measuredCover = !CGRectIsNull(cover) && cover.size.width > 0 && cover.size.height > 0;
    if (CGRectIsNull(area) || area.size.width < 1 || area.size.height < 1) area = artworkAreaFallback(host, row);
    // The thumbnail takes the title's own leading edge, so the two line up down the page.
    CGFloat leading = title ? CGRectGetMinX(untransformed(title, host)) : CGRectGetMinX(area) + SGRSideMargin;
    if (leading < CGRectGetMinX(area) || leading + kThumbSide > CGRectGetMaxX(area)) leading = CGRectGetMinX(area) + SGRSideMargin;
    l.thumb = CGRectMake(leading, CGRectGetMinY(area) + kThumbTop, kThumbSide, kThumbSide);
    // Beside the thumbnail when the title can be moved clear of it, under it when it cannot be found.
    CGFloat top = title ? CGRectGetMidY(l.thumb) - row.size.height / 2 : CGRectGetMaxY(l.thumb) + SGRGrid;
    l.lift = MIN(0, top - CGRectGetMinY(row));
    l.shift = title ? kThumbSide + kThumbGap : 0;
    CGFloat lines = MAX(CGRectGetMaxY(l.thumb), top + row.size.height) + kLyricsTop;
    // The duration unit can still be a zero-sized wrapper before its own layout, even when the title
    // row is measured. End the lines at the title row then, instead of asking for a negative stage.
    CGFloat bottom = CGRectIsNull(bar) ? CGRectGetMaxY(row) : CGRectGetMinY(bar);
    if (bottom <= CGRectGetMaxY(row)) bottom = CGRectGetMaxY(row);
    l.stage = CGRectMake(CGRectGetMinX(area), lines, area.size.width, bottom - kLyricsBottom - lines);
    l.cover = measuredCover ? cover : l.thumb;
    l.ok = l.stage.size.width >= 1 && l.stage.size.height > kLivingHeight / 2;
    return l;
}
#pragma mark - the title row

// Where the row's trailing controls start, in the unit's coordinates: the nearest arranged view on the
// trailing side of the title that is still there to be seen. The title may not reach it.
static CGFloat trailingEdgeIn(UIView *info) {
    UIView *title = sg_titleElement, *row = title.superview;
    if (!title || !row) return CGFLOAT_MAX;
    CGFloat titleLeft = CGRectGetMinX(untransformed(title, info));
    CGFloat limit = CGRectGetMaxX(SGFrameIn(row, info));
    for (UIView *view in row.subviews) {
        if (view == title || view.hidden || view.alpha < 0.01 || view.bounds.size.width < 1) continue;
        CGFloat x = CGRectGetMinX(SGFrameIn(view, info));
        if (x > titleLeft && x < limit) limit = x;
    }
    return limit;
}

// The title moved right by the thumbnail would run into the add button beside it, and it cannot simply
// be narrowed: Spotify lays its marquee labels out with constraints, which put the width back the next
// time anything in the row lays out -- and a long title, being a marquee, lays out often. A mask on the
// element takes no part in that, so it holds between passes, and it fades the title out where Spotify's
// own fade would have been rather than cutting it.
static void clipTitle(UIView *element, CGFloat width) {
    CGRect bounds = element.bounds;
    if (width >= bounds.size.width - 0.5 || bounds.size.height < 1) {
        element.layer.mask = nil;
        return;
    }
    CAGradientLayer *mask = [element.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)element.layer.mask : nil;
    if (!mask) {
        mask = [CAGradientLayer layer];
        mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
        mask.startPoint = CGPointMake(0, 0.5);
        mask.endPoint = CGPointMake(1, 0.5);
        element.layer.mask = mask;
    }
    CGFloat fade = MIN(kTitleFade, width);
    CGRect frame = CGRectMake(0, 0, MAX(0, width), bounds.size.height);
    if (CGRectEqualToRect(frame, mask.frame)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.frame = frame;
    mask.locations = @[@0, @(width > 0 ? (width - fade) / width : 0), @1];
    [CATransaction commit];
}

// The unit's row lays its arranged views out after the unit's own pass, so the transforms go on after it.
static void placeTitleRow(SGRLyricsLayout l) {
    UIView *info = infoUnitView();
    if (!sg_usableUnit(info)) return;
    [SGRowIn(info) layoutIfNeeded];
    CGFloat lift = sg_open ? l.lift : 0, shift = sg_open ? l.shift : 0;
    CGAffineTransform rise = CGAffineTransformMakeTranslation(0, round(lift));
    if (!CGAffineTransformEqualToTransform(info.transform, rise)) info.transform = rise;
    UIView *title = sg_usableUnit(sg_titleElement) ? sg_titleElement : nil;
    if (!title) return;
    CGAffineTransform slide = CGAffineTransformMakeTranslation(round(shift), 0);
    if (!CGAffineTransformEqualToTransform(title.transform, slide)) title.transform = slide;
    // Closed it reaches as far as Spotify meant it to; moved, only as far as the controls it moved toward.
    CGFloat room = CGFLOAT_MAX;
    if (sg_open) room = trailingEdgeIn(info) - kTitleGap - (CGRectGetMinX(untransformed(title, info)) + shift);
    clipTitle(title, room);
}

#pragma mark - opening and closing

BOOL SGRPlayerLyricsAvailable(void) {
    NSString *track = SGKaraokePlayingTrack();
    return track != nil && SGKaraokeLinesForTrack(track) != nil;
}

BOOL SGRPlayerLyricsOpen(void) {
    return sg_open;
}

// The lines stop where the controls start. The stage only reaches past them where they are away, faded with
// the lines alone, and a player that could not be measured keeps the stage at the height it last had, which is
// the height the controls gave up while they were gone. A mask on the stage rather than a shorter frame, so
// nothing re-anchors the sung line.
static const CGFloat kLinesFade = 40;

static void clipStageAboveControls(SGRPlayerLyricsOverlay *overlay) {
    UIView *info = infoUnitView();
    UIView *stage = overlay.stage, *bar = info ? durationUnitView(info) : nil;
    CGFloat height = overlay.stage.bounds.size.height;
    // While the lines are alone the controls are faded and the stage runs down to the bottom of the
    // safe area. A mask measured against the progress bar then hides the very lines the alone stage
    // made room for: it was applied before fadeControls, with the bar still visible, and stayed after
    // the fade. That made the lyrics vanish at the 4 s rest and again on any scroll, which fades the
    // controls the same way (PlayerLyrics.x, setAlone).
    if (sg_alone) {
        stage.layer.mask = nil;
        return;
    }
    CGFloat room = height;
    if (sg_usableUnit(bar) && bar.alpha > 0.01) {
        room = CGRectGetMinY([bar convertRect:bar.bounds toView:stage]) - kLyricsBottom;
    }
    if (height < 1 || room >= height - 0.5) {
        stage.layer.mask = nil;
        return;
    }
    CAGradientLayer *mask = [stage.layer.mask isKindOfClass:CAGradientLayer.class] ? (CAGradientLayer *)stage.layer.mask : nil;
    if (!mask) {
        mask = [CAGradientLayer layer];
        mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
        mask.startPoint = CGPointMake(0.5, 0);
        mask.endPoint = CGPointMake(0.5, 1);
        stage.layer.mask = mask;
    }
    CGFloat fade = MIN(kLinesFade, MAX(0, room));
    CGRect frame = CGRectMake(0, 0, MAX(stage.bounds.size.width, 1), height);
    NSArray<NSNumber *> *locations = @[@0, @(MAX(0, room - fade) / height), @(MIN(1, MAX(0, room) / height))];
    if (CGRectEqualToRect(frame, mask.frame) && [mask.locations isEqualToArray:locations]) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.frame = frame;
    mask.locations = locations;
    [CATransaction commit];
}

// Puts the overlay's own views where the measurements say, without animating. The thumbnail is laid out
// at the size and place Spotify draws its cover at and moved by its transform alone, so a pass that
// runs while it is up leaves it exactly where the eye has it: the two are worked out from one
// measurement. Bounds and a center, not a frame, since both views can be under a transform.
static void place(SGRPlayerLyricsOverlay *overlay, UIView *host, SGRLyricsLayout l) {
    overlay.frame = CGRectUnion(l.cover, CGRectUnion(l.thumb, l.stage));
    CGRect cover = [overlay convertRect:l.cover fromView:host], stage = [overlay convertRect:l.stage fromView:host];
    overlay.thumb.bounds = (CGRect){CGPointZero, cover.size};
    overlay.thumb.center = CGPointMake(CGRectGetMidX(cover), CGRectGetMidY(cover));
    overlay.cover.frame = overlay.thumb.bounds;
    SGRShadowPlate *plate = SGRShadowPlateIn(overlay.thumb, &kPlateKey);
    plate.bounds = overlay.thumb.bounds;
    plate.center = CGPointMake(CGRectGetMidX(overlay.thumb.bounds), CGRectGetMidY(overlay.thumb.bounds));
    overlay.stage.bounds = (CGRect){CGPointZero, stage.size};
    overlay.stage.center = CGPointMake(CGRectGetMidX(stage), CGRectGetMidY(stage));
    overlay.lyrics.frame = overlay.stage.bounds;
    overlay.lyrics.extrasEnabled = SGEnabled(SGRKeyPlayerTranslateButton);
    syncSingControl(overlay);
    clipStageAboveControls(overlay);
}

// Where the thumbnail's view has to go to land on `l.thumb`, as a transform about its own center: the
// shadow and the corners travel with it that way, instead of a shadow redrawn on every frame.
static CGAffineTransform thumbTransform(SGRLyricsLayout l) {
    CGFloat scale = l.cover.size.width > 0 ? l.thumb.size.width / l.cover.size.width : 1;
    CGAffineTransform move = CGAffineTransformMakeTranslation(round(CGRectGetMidX(l.thumb) - CGRectGetMidX(l.cover)),
                                                             round(CGRectGetMidY(l.thumb) - CGRectGetMidY(l.cover)));
    return CGAffineTransformConcat(CGAffineTransformMakeScale(scale, scale), move);
}

// The corners as they will be drawn: a radius under a scale is drawn scaled, so the thumbnail asks for
// the radius it wants divided by the shrink, and the two ends of the animation are 12pt and 8pt corners.
static CGFloat thumbRadius(SGRLyricsLayout l, BOOL open) {
    if (!open) return SGRRadiusArtwork;
    CGFloat scale = l.cover.size.width > 0 ? l.thumb.size.width / l.cover.size.width : 1;
    return scale > 0 ? SGRRadiusCover / scale : SGRRadiusArtwork;
}

#pragma mark - the lines on their own

// After kRest without a touch while the song plays, the controls under the lines fade and the lines grow
// down into their room, the way the Music app leaves its lyrics alone. The header row, the thumbnail and
// the title row stay, so the song playing is still named, and stay Spotify's and the thumbnail's to touch.
// The lines scroll as they always do and leave the controls hidden; a tap brings them back and is not a
// seek. A pause brings them back and keeps them; VoiceOver, a sheet over the player and the app in the
// background keep them up. A scroll through the lines hides them at once. Sing's mic stays with the lines,
// and a touch on it is the mic's: it does not bring the controls back.
//
// The tap is a recognizer on the player that recognizes with any other, so the thumbnail's tap closes the
// lyrics the same time it brings the controls back, and a button takes its own tap: UIKit gives a control
// its tap over a tap recognizer above it. A drag or a second finger fails it. The lines' own tap, the one
// that seeks, is off while they are alone, which holds whichever of the two would have finished first.

// The controls under the lines: every view of Spotify's bottom stack but the title row and the chips (gone
// while the lines are up), which is the progress bar, the buttons, the footer and a volume row where the
// phone has one. Each fades by its alpha and the stack is left alone, since the title row is in it too.
// Without the stack, the units of the first three. Only views on screen are taken, and only the ones
// faded (sg_faded) come back, so nothing Spotify keeps hidden is shown.
static NSHashTable<UIView *> *sg_faded;

static NSArray<UIView *> *controlViews(void) {
    UIView *info = infoUnitView(), *floating = sg_floating.viewIfLoaded;
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    UIView *stack = SGRFindByIdentifier(sg_host, @"npv.bottomStackView", &kStackKey);
    if (stack) {
        for (UIView *view in stack.subviews) {
            if ([info isDescendantOfView:view] || [floating isDescendantOfView:view]) continue;
            if (!view.hidden && view.alpha > 0.01) [views addObject:view];
        }
        return views;
    }
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"DurationElementUnit", @"PlaybackControlsElementsUnit", @"FooterElementsUnit"];
    });
    // A unit's view answers to its controller as its next responder, wherever the unit sits in the tree.
    SGForEachView(sg_host, ^(UIView *view) {
        UIResponder *owner = view.nextResponder;
        if (![owner isKindOfClass:UIViewController.class] || ((UIViewController *)owner).viewIfLoaded != view) return;
        NSString *name = NSStringFromClass(owner.class);
        for (NSString *unit in names) {
            if ([name hasSuffix:unit] && !view.hidden && view.alpha > 0.01) [views addObject:view];
        }
    });
    return views;
}

static void fadeControls(BOOL faded) {
    if (!sg_faded) sg_faded = [NSHashTable weakObjectsHashTable];
    if (faded) {
        for (UIView *view in controlViews()) {
            view.alpha = 0;
            [sg_faded addObject:view];
        }
    } else {
        for (UIView *view in sg_faded) view.alpha = 1;
        [sg_faded removeAllObjects];
    }
}

BOOL SGRLyricsFadedView(UIView *view) {
    return view && sg_faded && [sg_faded containsObject:view];
}

// Where the lines go on their own: from where they start under the title row down to the bottom of the
// safe area, over the controls that faded.
static CGRect aloneStage(UIView *host, SGRLyricsLayout l) {
    CGRect safe = UIEdgeInsetsInsetRect(host.bounds, host.safeAreaInsets);
    return CGRectMake(CGRectGetMinX(l.stage), CGRectGetMinY(l.stage), l.stage.size.width,
                      CGRectGetMaxY(safe) - kLyricsBottom - CGRectGetMinY(l.stage));
}

// The lines' tap seeks, so it is off while they are alone. Back on a turn of the run loop later: the tap
// that brought the controls back is still being handed round, and must not reach it.
static void letLinesSeek(SGRPlayerLyricsOverlay *overlay, BOOL seek) {
    void (^apply)(void) = ^{
        if (seek == sg_alone) return;   // alone again since
        for (UIGestureRecognizer *recognizer in overlay.lyrics.gestureRecognizers) {
            if ([recognizer isKindOfClass:UITapGestureRecognizer.class]) recognizer.enabled = seek;
        }
    };
    if (seek) dispatch_async(dispatch_get_main_queue(), apply);
    else apply();
}

static void setAlone(BOOL alone, BOOL animated);

// A sheet, a menu or an alert over the player: the top controller on screen is not one the player is drawn
// in. The queue, devices and ⋯ sheets can be presented from the player's topmost parent rather than the
// player, which the player's own presentedViewController would miss, and Sing's explanation is an alert on
// the top controller (SGRSingControl.m).
static BOOL coveredBySheet(void) {
    UIViewController *top = SGTopController();
    UIView *host = sg_host;
    if (!top.viewIfLoaded || !host || [host isDescendantOfView:top.viewIfLoaded]) return NO;
    static NSUInteger logged;
    if (logged++ < 3) SGLog(@"redesign player: %@ over the player keeps the controls up", NSStringFromClass(top.class));
    return YES;
}

// Whether the clock runs: the lines up with the controls, the song playing with the app in front, no finger
// on the player and VoiceOver off (which keeps the controls up, and starts the clock again when it goes).
static BOOL mayCount(void) {
    SPTPlayerState *state = SGPlayerState();
    UIView *host = sg_host;
    return SGEnabled(SGRKeyLyricsAutoHide) && sg_open && !sg_alone && !sg_touching && !sg_singHolding && host.window && state && !state.isPaused
        && !UIAccessibilityIsVoiceOverRunning()
        && UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

// Whether the controls may fade as it runs out: not under a sheet, nor while Sing gets ready.
static BOOL mayRest(void) {
    return mayCount() && !coveredBySheet() && SGSingCurrentState() != SGSingPreparing;
}

// The clock starts again at every touch. Run out while something keeps the controls up (a sheet, Sing getting
// ready, lines still being measured), it starts over, so they fade once that has gone.
static void restartRest(void) {
    [sg_rest invalidate];
    sg_rest = nil;
    if (!mayCount()) return;
    sg_rest = [NSTimer scheduledTimerWithTimeInterval:kRest repeats:NO block:^(NSTimer *timer) {
        sg_rest = nil;
        if (mayRest()) setAlone(YES, YES);
        if (!sg_alone) restartRest();
    }];
}

static void singHolding(BOOL holding) {
    if (holding == sg_singHolding) return;
    sg_singHolding = holding;
    if (holding) {
        [sg_rest invalidate];
        sg_rest = nil;
    } else if (!sg_alone) {
        restartRest();
    }
}

static void syncSingControl(SGRPlayerLyricsOverlay *overlay) {
    if (!overlay) return;
    if (!SGEnabled(SGRKeyPlayerKaraokeButton)) {
        SGRSingControlRemoveForPage(overlay.stage);
        return;
    }
    __weak SGRPlayerLyricsOverlay *weakOverlay = overlay;
    SGRSingControlForPage(overlay.stage, overlay.lyrics.frame, sg_alone, ^(BOOL holding) {
        if (weakOverlay) singHolding(holding);
    });
}

@interface SGRPlayerTouchWatcher : UIGestureRecognizer <UIGestureRecognizerDelegate>
@end

// Sees every touch on the player and takes none. It never recognizes: it holds the clock while a finger is
// down, so a hold on Sing's slider that runs past the rest fades nothing under it, and starts the clock once
// the last finger lifts. Nothing can end its watch early, or a scroll or a hold that recognized would start
// the clock under the finger.
@implementation SGRPlayerTouchWatcher
- (instancetype)init {
    if (!(self = [super initWithTarget:nil action:nil])) return nil;
    self.delegate = self;
    self.cancelsTouchesInView = NO;
    self.delaysTouchesBegan = NO;
    self.delaysTouchesEnded = NO;
    return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    sg_touching = YES;
    [sg_rest invalidate];
    sg_rest = nil;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self lifted:event];
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self lifted:event];
}
- (void)lifted:(UIEvent *)event {
    for (UITouch *touch in [event touchesForGestureRecognizer:self]) {
        if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) return;
    }
    self.state = UIGestureRecognizerStateFailed;
}
// After the last finger, or the watch ended any other way.
- (void)reset {
    [super reset];
    if (!sg_touching) return;
    sg_touching = NO;
    if (!sg_alone) restartRest();
}
@end

@interface SGRPlayerWake : UITapGestureRecognizer <UIGestureRecognizerDelegate>
@end

// Takes no touch from anything under it, and lets every other recognizer have the same tap.
@implementation SGRPlayerWake
- (instancetype)init {
    if (!(self = [super initWithTarget:nil action:nil])) return nil;
    [self addTarget:self action:@selector(sgr_woke)];
    self.delegate = self;
    self.cancelsTouchesInView = NO;
    self.delaysTouchesEnded = NO;
    self.enabled = NO;
    return self;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
// Sing's mic and its slider stay while the lines are alone, and a touch on them is theirs alone.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v; v = v.superview) {
        if ([v isKindOfClass:NSClassFromString(@"SGRSingControl")]) return NO;
    }
    return YES;
}
- (void)sgr_woke {
    setAlone(NO, YES);
    restartRest();
}
@end

static void setAlone(BOOL alone, BOOL animated) {
    UIView *host = sg_host;
    if (alone == sg_alone || !host || (alone && !sg_open)) return;
    SGRLyricsLayout l = layoutIn(host);
    // Going alone needs somewhere to put the lines. Coming back never waits for it: the controls and the
    // lines' tap are given back even when the player can no longer be measured.
    if (alone && !l.ok) return;
    sg_alone = alone;
    if (alone) {
        [sg_rest invalidate];
        sg_rest = nil;
        l.stage = aloneStage(host, l);
    }
    SGRPlayerLyricsOverlay *overlay = objc_getAssociatedObject(host, &kOverlayKey);
    // Layout and opacity have their own timing; Reduce Motion dissolves the layout in place.
    void (^move)(void) = ^{
        if (!overlay.superview || !l.ok) return;
        place(overlay, host, l);
        overlay.thumb.transform = thumbTransform(l);
        // The lines take the new height in this same spring, so the sung line rides with the stage rather than
        // springing to the new anchor at the next line (SGRKaraokeView's layoutSubviews).
        [overlay.lyrics layoutIfNeeded];
    };
    void (^fade)(void) = ^{
        if (overlay.superview) overlay.lyrics.extrasHidden = alone;
        fadeControls(alone);
        // After the bar's alpha too, not before it: the mask covers the lines' room above the progress
        // bar, and when the lines are alone there is nothing left to clip them above (clipStageAboveControls).
        if (overlay.superview) clipStageAboveControls(overlay);
    };
    sg_wake.enabled = alone;
    if (overlay) letLinesSeek(overlay, !alone);
    if (animated) {
        SGRAnimateLayout(host, move, nil);
        // Going, the controls take their time, since nobody waits on them; coming back at a touch, they answer at
        // once, from wherever the fade out has got to.
        SGRAnimate(alone ? SGRMotionFade : SGRMotionRespond, fade, nil);
    } else {
        move();
        fade();
    }
    SGLog(@"redesign player: the lines %@", alone ? @"on their own" : @"with the controls");
}

// A tap that lands before the units, the artwork or the lines have been laid out would otherwise do
// nothing at all. The open is remembered and tried again on the next runs of the main loop, until the
// player can be measured or the track has no lines after all.
static BOOL sg_openPending, sg_openRetryScheduled, sg_openRetrying;
static NSInteger sg_openTries;
static NSString *sg_openTrack;

static void noteBlockedOpen(void);

static void retryBlockedOpen(void) {
    sg_openRetryScheduled = NO;
    if (!sg_openPending || sg_open) return;
    NSString *playing = SGKaraokePlayingTrack();
    if (!sg_openTrack) sg_openTrack = playing;
    if (sg_openTrack && playing && ![playing isEqualToString:sg_openTrack]) {
        sg_openPending = NO;
        sg_openTries = 0;
        sg_openTrack = nil;
        return;
    }
    if (sg_openTries >= 10) {
        sg_openPending = NO;
        sg_openTries = 0;
        sg_openTrack = nil;
        return;
    }
    sg_openTries++;
    sg_openRetrying = YES;
    SGRPlayerToggleLyrics();
    sg_openRetrying = NO;
    // The toggle may have been refused before it reached setOpen; keep the tap alive until the cap.
    if (sg_openPending && !sg_open) noteBlockedOpen();
}

static void noteBlockedOpen(void) {
    sg_openPending = YES;
    if (!sg_openTrack) sg_openTrack = SGKaraokePlayingTrack();
    if (sg_openRetryScheduled) return;
    sg_openRetryScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        retryBlockedOpen();
    });
}

static void setOpen(BOOL open, BOOL animated) {
    UIView *host = sg_host;
    if (open == sg_open) return;
    // A retry is not a new tap: keep its count so the cap can end it. A tap starts the count over.
    if (!sg_openRetrying) {
        sg_openTries = 0;
        sg_openTrack = nil;
    }
    sg_openPending = NO;
    if (!host) {
        SGLog(@"redesign player: the lyrics were asked for before the player laid out");
        if (open) noteBlockedOpen();
        return;
    }
    SGRLyricsLayout l = layoutIn(host);
    if (open && !l.ok) {
        UIView *info = infoUnitView(), *duration = info ? durationUnitView(info) : nil;
        CGRect row = info ? untransformed(info, host) : CGRectNull;
        CGRect bar = duration ? untransformed(duration, host) : CGRectNull;
        SGLog(@"redesign player: the lyrics have nowhere to go (stage %.0fx%.0f, lift %.0f; host %.0fx%.0f, info %@, duration %@, area %@, cover %@)",
              l.stage.size.width, l.stage.size.height, l.lift, host.bounds.size.width, host.bounds.size.height,
              NSStringFromCGRect(row), NSStringFromCGRect(bar),
              NSStringFromCGRect(SGRPlayerArtworkAreaIn(host)), NSStringFromCGRect(SGRPlayerCoverFrameIn(host)));
        noteBlockedOpen();
        return;
    }
    // The thumbnail is the Kit's picture drawn again, and Spotify's cover goes as it appears: without a
    // picture there would be a hole where the cover was, so the cover stays and the lyrics wait.
    UIImage *picture = SGRNowPlayingArtwork(NULL, NULL);
    if (open && !picture) {
        SGLog(@"redesign player: no artwork read yet, the lyrics stay down");
        noteBlockedOpen();
        return;
    }
    if (!open) setAlone(NO, NO);
    sg_open = open;
    SGRPlayerLyricsChanged();

    SGRPlayerLyricsOverlay *overlay = overlayIn(host);
    place(overlay, host, l);
    CGAffineTransform away = thumbTransform(l);
    // Over an animated artwork the cover is hidden, so the thumbnail fades where it sits rather than flying
    // to or from an empty slot.
    BOOL fades = SGRPlayerMotionShowing();
    // The state it starts from, so the animation has both ends of every value and nothing jumps into it.
    overlay.thumb.transform = open && !fades ? CGAffineTransformIdentity : away;
    overlay.thumb.alpha = open && fades ? 0 : 1;
    overlay.cover.layer.cornerRadius = thumbRadius(l, fades || !open);
    // Under Reduce Motion the lines only fade, without growing.
    CGAffineTransform entering = SGRReduceMotion() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(kLyricsEnterScale, kLyricsEnterScale);
    if (open) {
        overlay.cover.image = SGRNowPlayingArtwork(NULL, NULL);
        overlay.stage.alpha = 0;
        overlay.stage.transform = entering;
        // Not under VoiceOver, which keeps the controls up, nor under a sheet.
        overlay.lyrics.browsingBegan = ^{
            if (!UIAccessibilityIsVoiceOverRunning() && !coveredBySheet()) setAlone(YES, YES);
        };
        // Spotify's cover goes the moment the redesign's own takes its place: the same picture at the
        // same size with the same corners, so there is nothing to see in the swap. Coming back it waits
        // for the thumbnail to land on it, or the two would be on screen at once, one of them half size.
        SGRPlayerSetLyricsCoverHidden(YES);
    }

    // Moves and fades apart, as in setAlone: Reduce Motion takes the move and keeps the thumbnail's fade over
    // an animated artwork and the chips'.
    void (^move)(void) = ^{
        overlay.thumb.transform = open || fades ? away : CGAffineTransformIdentity;
        overlay.cover.layer.cornerRadius = thumbRadius(l, open || fades);
        placeTitleRow(l);
    };
    void (^fade)(void) = ^{
        overlay.thumb.alpha = !open && fades ? 0 : 1;
        sg_floating.viewIfLoaded.alpha = open ? 0 : 1;
    };
    void (^show)(void) = ^{
        overlay.stage.alpha = open ? 1 : 0;
        overlay.stage.transform = open ? CGAffineTransformIdentity : entering;
    };
    void (^settled)(BOOL) = ^(BOOL finished) {
        sg_moving = NO;
        if (sg_open) return;   // opened again while it was going away
        SGRSingControlRemoveForPage(overlay.stage);
        SGRPlayerSetLyricsCoverHidden(NO);
        [overlay removeFromSuperview];
    };

    if (!animated) {
        move();
        fade();
        show();
        settled(YES);
    } else {
        sg_moving = YES;
        // Settled once both the layout transition and the fade are done.
        __block NSInteger running = 2;
        void (^done)(BOOL) = ^(BOOL finished) {
            if (--running == 0) settled(finished);
        };
        SGRAnimateLayout(host, move, done);
        SGRAnimate(SGRMotionFade, fade, done);
        // The lines come in behind the cover leaving, and go before it comes back.
        [UIView animateWithDuration:open ? kLyricsIn : kLyricsOut delay:open ? kLyricsInDelay : 0
                            options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState
                         animations:show completion:nil];
    }
    if (open) restartRest();
    else {
        [sg_rest invalidate];
        sg_rest = nil;
        // The landscape screen shows these lines, so it goes with them (a track without lyrics came on).
        SGRPlayerShowLandscape(NO);
    }
    SGLog(@"redesign player: lyrics %@, thumbnail %.0fx%.0f at %.0f,%.0f, title row up %.0f and right %.0f, lines %.0fx%.0f",
          open ? @"up" : @"away", l.thumb.size.width, l.thumb.size.height, l.thumb.origin.x, l.thumb.origin.y,
          -l.lift, l.shift, l.stage.size.width, l.stage.size.height);
}

void SGRPlayerToggleLyrics(void) {
    // A user tap starts a new attempt budget; only the retry timer may consume it. Without this, taps
    // made before the lines arrive exhausted the ten retries and swallowed the tap that came later.
    if (!sg_open && !sg_openRetrying) {
        sg_openTries = 0;
        sg_openTrack = nil;
    }
    // The button can be tapped before the first lines arrive; the open is remembered until they do.
    if (!sg_open && !SGRPlayerLyricsAvailable()) {
        noteBlockedOpen();
        return;
    }
    setOpen(!sg_open, YES);
}

static void refreshPlayerInfoLabels(void) {
    UIView *host = sg_host;
    if (!host) host = sg_info.viewIfLoaded;
    if (!host) return;
    SPTPlayerTrack *track = SGPlayerState().track;
    if (!track) return;
    NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
    NSString *albumURI = [metadata[@"album_uri"] isKindOfClass:NSString.class] ? metadata[@"album_uri"] : nil;
    NSDictionary *edit = SGTrackEditFor(SGURIString(track.URI), albumURI);
    NSString *titleText = [edit[@"title"] isKindOfClass:NSString.class] && ((NSString *)edit[@"title"]).length ? edit[@"title"] : track.trackTitle;
    NSString *artistText = [edit[@"artist"] isKindOfClass:NSString.class] && ((NSString *)edit[@"artist"]).length ? edit[@"artist"] : track.artistName;
    UILabel *title = (UILabel *)SGRFindByIdentifier(host, @"now-playing-title-label", &kTitleKey);
    UILabel *artist = (UILabel *)SGRFindByIdentifier(host, @"now-playing-subtitle-label", &kArtistKey);
    if ([title isKindOfClass:UILabel.class] && titleText.length && ![title.text isEqualToString:titleText]) title.text = titleText;
    if ([artist isKindOfClass:UILabel.class] && artistText.length && ![artist.text isEqualToString:artistText]) artist.text = artistText;
}

%hook UILabel
- (void)setText:(NSString *)text {
    NSString *identifier = self.accessibilityIdentifier;
    if ([identifier isEqualToString:@"now-playing-title-label"] || [identifier isEqualToString:@"now-playing-subtitle-label"] ) {
        SPTPlayerTrack *track = SGPlayerState().track;
        NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
        NSString *albumURI = [metadata[@"album_uri"] isKindOfClass:NSString.class] ? metadata[@"album_uri"] : nil;
        NSDictionary *edit = track ? SGTrackEditFor(SGURIString(track.URI), albumURI) : nil;
        NSString *custom = [identifier isEqualToString:@"now-playing-title-label"] ? edit[@"title"] : edit[@"artist"];
        if ([custom isKindOfClass:NSString.class] && custom.length) text = custom;
        else if ([identifier isEqualToString:@"now-playing-title-label"] && track.trackTitle.length) text = track.trackTitle;
        else if ([identifier isEqualToString:@"now-playing-subtitle-label"] && track.artistName.length) text = track.artistName;
    }
    %orig(text);
}
%end

// A layout pass, a new track or a turn of the phone: the state is put back where it belongs without
// animating, since the frames it is measured from have just changed.
static void replace(void) {
    UIView *host = sg_host;
    refreshPlayerInfoLabels();
    if (!host || sg_moving) return;   // a pass in the middle of the transition would cut it short
    static NSUInteger lookedAgain;
    SGRLyricsLayout l = layoutIn(host);
    if (sg_open && !l.ok) {
        // A new track rebuilds the units' views, and the pass that runs before those have laid out measures
        // nothing: left there, the lines keep the room they last had -- the stage over the controls when they
        // were alone, with new controls drawn back over it -- and no further pass is coming on an idle screen.
        // Asked for again on the next turns, until the player measures.
        static BOOL logged;
        if (!logged) {
            logged = YES;
            SGLog(@"redesign player: the lyrics could not be measured again (stage %.0fx%.0f, lift %.0f)", l.stage.size.width, l.stage.size.height, l.lift);
        }
        if (lookedAgain++ < 20) {
            __weak UIView *weakHost = host;
            dispatch_async(dispatch_get_main_queue(), ^{ [weakHost setNeedsLayout]; });
        }
        SGRPlayerLyricsOverlay *overlay = objc_getAssociatedObject(host, &kOverlayKey);
        if (overlay.superview) clipStageAboveControls(overlay);
        return;
    }
    lookedAgain = 0;
    placeTitleRow(l);
    sg_floating.viewIfLoaded.alpha = sg_open ? 0 : 1;
    if (!sg_open) return;
    SGRPlayerLyricsOverlay *overlay = objc_getAssociatedObject(host, &kOverlayKey);
    if (!overlay.superview) return;
    if (overlay.superview == host && host.subviews.lastObject != overlay) [host bringSubviewToFront:overlay];
    if (sg_alone) {
        l.stage = aloneStage(host, l);
        fadeControls(YES);
    }
    place(overlay, host, l);
    overlay.thumb.transform = thumbTransform(l);
    overlay.cover.layer.cornerRadius = thumbRadius(l, YES);
    overlay.lyrics.frame = overlay.stage.bounds;
    SGRPlayerSetLyricsCoverHidden(YES);
}

#pragma mark - the units

%hook _TtC19NowPlaying_ViewImpl24NowPlayingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host || host.bounds.size.height < kLivingHeight) return;
    sg_player = (UIViewController *)self;
    if (sg_host != host) {
        sg_host = host;
        [host addGestureRecognizer:[SGRPlayerTouchWatcher new]];
        SGRPlayerWake *wake = [SGRPlayerWake new];
        [host addGestureRecognizer:wake];
        sg_wake = wake;
        SGLog(@"redesign player: the lyrics have the player's view %.0fx%.0f", host.bounds.size.width, host.bounds.size.height);
    }
    replace();
}

// The bar morphs back out of a full size cover as the player closes, so the thumbnail is put away first.
- (void)viewWillDisappear:(BOOL)animated {
    sg_openPending = NO;
    sg_openTrack = nil;
    if (sg_open) setOpen(NO, NO);
    %orig;
}
%end

static void watchInfo(UIViewController *unit) {
    sg_info = unit;
    UIView *host = unit.viewIfLoaded;
    // The title and the artist are two labels of one arranged element view, which is what moves.
    UIView *label = SGRFindByIdentifier(host, @"now-playing-title-label", &kTitleKey);
    UIView *element = nil;
    for (UIView *v = label; v && v != host; v = v.superview) {
        if ([v.superview isKindOfClass:UIStackView.class]) { element = v; break; }
    }
    if (element && sg_titleElement != element) {
        sg_titleElement = element;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"redesign player: the title rides on %@ %@", NSStringFromClass(element.class), NSStringFromCGRect(element.frame)); });
    }
    // DJ has no save control of its own. Placing a glyph from its information unit makes the normal
    // player's save the anchor, which only leaves an ambiguous, covered glyph under the DJ screen.
    if (![NSStringFromClass(unit.class) containsString:@"DJMInformation"]) SGRPlayerPlaceDeviceGlyph(unit);
    replace();
}

static void watchDuration(UIViewController *unit) {
    sg_duration = unit;
    replace();
}

// The information and DJ information units do not implement viewDidLayoutSubviews; their views are
// observed instead, which also keeps the device glyph beside the save button after every relayout.
static void observeInfo(UIViewController *unit) {
    UIView *host = unit.viewIfLoaded;
    if (!host) return;
    __weak UIViewController *weakUnit = unit;
    SGRObserveLayout(host, ^(UIView *view) {
        UIViewController *strongUnit = weakUnit;
        if (strongUnit && strongUnit.viewIfLoaded == view) watchInfo(strongUnit);
    });
    dispatch_async(dispatch_get_main_queue(), ^{ if (weakUnit) watchInfo(weakUnit); });
}

%hook _TtC20NowPlaying_ModesImpl23InformationElementsUnit
- (void)viewDidLoad {
    %orig;
    observeInfo((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    watchInfo((UIViewController *)self);
}
%end

static void observeDuration(UIViewController *unit) {
    UIView *host = unit.viewIfLoaded;
    if (!host) return;
    __weak UIViewController *weakUnit = unit;
    SGRObserveLayout(host, ^(UIView *view) {
        UIViewController *strongUnit = weakUnit;
        if (strongUnit && strongUnit.viewIfLoaded == view) watchDuration(strongUnit);
    });
    dispatch_async(dispatch_get_main_queue(), ^{ if (weakUnit) watchDuration(weakUnit); });
}

%hook _TtC20NowPlaying_ModesImpl19DurationElementUnit
- (void)viewDidLoad {
    %orig;
    observeDuration((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    watchDuration((UIViewController *)self);
}
%end

// DJ mode has information and duration units of its own, with the same labels and slider underneath.
// Watch them through their loading methods and their views' layout, not viewDidLayoutSubviews (which
// they never implement), so the redesign's title row and progress measure and move in DJ playback.
%hook _TtC19Endless_DJMusicImpl32DJMInformationUnitViewController
- (void)viewDidLoad {
    %orig;
    observeInfo((UIViewController *)self);
}
%end

%hook _TtC19Endless_DJMusicImpl23DJMDurationElementsUnit
- (void)viewDidLoad {
    %orig;
    observeDuration((UIViewController *)self);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    watchDuration((UIViewController *)self);
}
%end

// The chips over the title (Switch to video and whatever else a track brings) sit in the middle of the
// room the lines take, so they go while the lines are up. The row keeps its height: the rest of the
// bottom stack stays where it was, which is the whole point of lifting only the title out of it.
%hook _TtC20NowPlaying_ModesImpl20FloatingElementsUnit
- (void)viewDidLayoutSubviews {
    %orig;
    sg_floating = (UIViewController *)self;
    replace();
}
%end

#pragma mark - the track changing under them

@interface SGRPlayerLyricsWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGRPlayerLyricsWatcher {
    NSString *_track;
    BOOL _graceOver;   // the track playing has had its kLyricsGrace
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    // An edit of a local file's names gives it a new lyrics key, and the sources search again under it.
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(editsChanged:) name:SGLocalFileEditsDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(linesKept:) name:SGKaraokeLinesDidChangeNotification object:nil];
    return self;
}

// A rename is looked up like a new track, so lines that stay up with none for the new names go once the
// look for them ends, as a new track's do after the grace.
- (void)editsChanged:(NSNotification *)note {
    SPTPlayerState *state = SGPlayerState();
    NSString *track = SGURIString(state.track.URI);
    id album = state.track.metadata[@"album_uri"];
    NSString *albumURI = [album isKindOfClass:NSString.class] ? album : nil;
    NSString *editedTrack = [note.object isKindOfClass:NSString.class] ? note.object : nil;
    NSString *editedAlbum = [note.userInfo[@"albumURI"] isKindOfClass:NSString.class] ? note.userInfo[@"albumURI"] : nil;
    if (![editedTrack isEqualToString:track] && ![editedAlbum isEqualToString:albumURI]) return;
    SGRPlayerLyricsChanged();
}

// Lines kept for the track playing, or the look for them over with none. The glyph is told only when they
// are here, since SGRPlayerLyricsChanged sets the animated artwork's blur each time.
- (void)linesKept:(NSNotification *)note {
    if (SGRPlayerLyricsAvailable()) {
        SGRPlayerLyricsChanged();
        return;
    }
    if ([note.object isEqual:SGKaraokePlayingTrack()]) [self closeIfNone];
}

// The lines go once the grace is over and nothing is looking for the track's own any more.
- (void)closeIfNone {
    if (!_graceOver || !sg_open || SGRPlayerLyricsAvailable() || SGKaraokeLooking(SGKaraokePlayingTrack())) return;
    NSString *playingTrack = SGURIString(SGPlayerState().track.URI);
    if (!playingTrack || ![playingTrack isEqualToString:_track]) return;
    SGLog(@"redesign player: no lyrics for the track that came on, the cover is back");
    setOpen(NO, YES);
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    refreshPlayerInfoLabels();
    dispatch_async(dispatch_get_main_queue(), ^{ refreshPlayerInfoLabels(); });
    // A pause brings the controls back and keeps them; playing again starts the clock.
    if (state.isPaused) {
        setAlone(NO, YES);
        [sg_rest invalidate];
        sg_rest = nil;
    } else if (!sg_rest && !sg_alone) {
        restartRest();
    }
    NSString *track = SGURIString(state.track.URI);
    if (!track || [track isEqualToString:_track]) return;
    _track = track;
    _graceOver = NO;
    SGRPlayerLyricsChanged();
    // Playback state and the lyrics cache can publish a track on adjacent callbacks.
    for (NSNumber *wait in @[@0.25, @1]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if ([self->_track isEqualToString:track]) SGRPlayerLyricsChanged();
        });
    }
    // The lines already up wait out a grace for the new track's before they go, a track after it its own.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLyricsGrace * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (![self->_track isEqualToString:track]) return;
        self->_graceOver = YES;
        [self closeIfNone];
    });
}

@end

static SGRPlayerLyricsWatcher *sg_watcher;

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    sg_watcher = [SGRPlayerLyricsWatcher new];
    SGAddPlayerStateObserver(sg_watcher);
    [NSNotificationCenter.defaultCenter addObserverForName:SGLocalFileEditsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        refreshPlayerInfoLabels();
        dispatch_async(dispatch_get_main_queue(), ^{ refreshPlayerInfoLabels(); });
    }];
    // In the background the controls stay up; back in front the clock starts again.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        setAlone(NO, NO);
        [sg_rest invalidate];
        sg_rest = nil;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:SGSingDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        if (!sg_open || !sg_host) return;
        syncSingControl(objc_getAssociatedObject(sg_host, &kOverlayKey));
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        restartRest();
        // The lyrics button asked again on the way back and twice after, as the lines can land in the meantime;
        // it stayed dimmed after an instrumental heard in the background.
        SGRPlayerLyricsChanged();
        for (NSNumber *wait in @[@1, @3]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SGRPlayerLyricsChanged(); });
        }
    }];
    // VoiceOver keeps the controls up: turned on, it brings them back.
    [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityVoiceOverStatusDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        setAlone(NO, YES);
        restartRest();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:SGRNowPlayingArtworkDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
        if (!sg_open) return;
        SGRPlayerLyricsOverlay *overlay = objc_getAssociatedObject(sg_host, &kOverlayKey);
        overlay.cover.image = SGRNowPlayingArtwork(NULL, NULL);
    }];
    SGRequireClasses(@[
        @"_TtC19NowPlaying_ViewImpl24NowPlayingViewController",
        @"_TtC20NowPlaying_ModesImpl23InformationElementsUnit",
        @"_TtC20NowPlaying_ModesImpl19DurationElementUnit",
        @"_TtC20NowPlaying_ModesImpl20FloatingElementsUnit",
        @"_TtC19Endless_DJMusicImpl32DJMInformationUnitViewController",
        @"_TtC19Endless_DJMusicImpl23DJMDurationElementsUnit",
    ]);
}
