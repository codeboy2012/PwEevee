// Player redesign: previous, play and next as bare glyphs, the way the Music app draws them, and the
// timestamps under the slider in digits of one width, so they stop twitching every second.
//
// The glyphs are drawn over Spotify's controls rather than instead of them: each button keeps its
// action, its enabled state, its accessibility and the Gestures zones around it, and the glyph takes no
// touches. Previous and next get theirs inside the button's content view, so the button's own press
// and disabled look carry over; Spotify's icon under it goes transparent on every pass (SPTEncoreIconView
// is a Swift class, which SGRSuppress cannot keep). Play loses its white disc, a plain UIImageView the
// size of the button, which SGRSuppress keeps transparent, and the glyph over it follows the player's state.
//
// Tree (trees/clean/player/01.txt): PlaybackControlsElementsUnit's view holds
// id=SPTNowPlayingPreviousTrackButton 56x56 > UIView > StackView > StackView > SPTEncoreIconView (:257),
// id=SPTNowPlayingPlayButton (PlayButtonView 64x64, :266) > CondensedButton (a UIButton,
// objc-meta-Spotify.txt:207312) > UIImageView 64x64 and a hidden SpinnerView, next to a hidden UIView
// holding a UIImageView (:277), and id=SPTNowPlayingNextTrackButton. DurationElementUnit's view holds
// id=now-playing-time-take-label and id=now-playing-time-remaning-label, SPTEncoreLabels whose UILabel
// is id=...-internal (:227). The sticky header has a play button of its own (:492), which a search
// inside the unit's view never reaches.
#import <UIKit/UIGestureRecognizerSubclass.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Player.h"

static const CGFloat kSkipGlyphSize = 32, kPlayGlyphSize = 44;
// A spinner that is still up this long after a state change is buffering, not a track starting.
static const NSTimeInterval kSpinnerCheck = 0.6;

// After a tap the glyph shows what the tap asked for, and a state still saying the opposite is taken for
// one sent before the player caught up, for this long; after it the player's word is final.
static const NSTimeInterval kTapTrust = 1.2;

static char kPreviousKey, kNextKey, kPlayKey, kGlyphKey, kTakeKey, kRemainingKey;
static __weak UIView *sg_playView;
static __weak UIButton *sg_playButton;
static CFTimeInterval sg_tappedUntil;
static __weak SGRGlyphView *sg_playGlyph;
static __weak UIView *sg_controlsHost;
static BOOL sg_tappedFromPaused;   // the player's state before the tap, so a stale state is not taken for the new one
static BOOL sg_glyphing;

void SGRPlayerVanish(UIView *view) {
    if (!view) return;
    if (view.alpha != 0) view.alpha = 0;
    view.userInteractionEnabled = NO;
    view.accessibilityElementsHidden = YES;
}

static void logMissing(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign player: %@ not found, left as Spotify's", what);
}

static SGRGlyphView *glyphFor(UIView *owner, NSString *symbol, CGFloat size) {
    SGRGlyphView *glyph = objc_getAssociatedObject(owner, &kGlyphKey);
    if (!glyph) {
        glyph = [[SGRGlyphView alloc] initWithSymbol:symbol pointSize:size weight:UIImageSymbolWeightRegular];
        objc_setAssociatedObject(owner, &kGlyphKey, glyph, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return glyph;
}

// Centered by the autoresizing mask as well as here: the unit lays out before the buttons in its row
// have a size, so a center set then is the middle of nothing, (0, 0), and no later pass of the unit's
// comes to move it (trees/continuous/1.txt, 2026-09-17: glyphs at {-23.7, -14.7} in 56pt buttons).
static void keepOnTop(UIView *view, UIView *host) {
    if (view.superview != host) {
        view.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin
                              | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        [host addSubview:view];
    } else if (host.subviews.lastObject != view) {
        [host bringSubviewToFront:view];
    }
    view.center = CGPointMake(CGRectGetMidX(host.bounds), CGRectGetMidY(host.bounds));
}

#pragma mark - previous and next

static UIView *viewOfClass(UIView *host, NSString *name);

static BOOL sg_clearingLegacyIcon;
static void clearLegacyIcon(UIView *button) {
    if (![button respondsToSelector:@selector(setIcon:)]) return;
    // The setter can run applyIcon again; that hook calls us, so guard the re-entry.
    if (sg_clearingLegacyIcon) return;
    sg_clearingLegacyIcon = YES;
    @try {
        [button setValue:nil forKey:@"icon"];
    } @catch (__unused NSException *exception) {
        // A different Spotify build's icon property was not KVC-settable; its image subview is hidden below.
    } @finally {
        sg_clearingLegacyIcon = NO;
    }
}

static void skipGlyph(UIView *host, NSString *identifier, const void *findKey, NSString *symbol) {
    UIView *button = SGRFindByIdentifier(host, identifier, findKey);
    if (!button) button = viewOfClass(host, identifier);
    if (!button) {
        logMissing(identifier);
        return;
    }
    BOOL legacy = [button isKindOfClass:NSClassFromString(@"SPTNowPlayingButton")];
    UIView *content = legacy ? button : button.subviews.firstObject;
    if (!content) content = button;
    SGRGlyphView *glyph = glyphFor(button, symbol, kSkipGlyphSize);
    if (legacy) {
        // SPTNowPlayingButton draws its own icon property rather than the Encore icon view. Clear the
        // property and hide the icon-bearing children; the button itself stays the tap target.
        clearLegacyIcon(button);
        for (UIView *sub in [button.subviews copy]) {
            if (sub == glyph) continue;
            NSString *name = NSStringFromClass(sub.class);
            if ([sub isKindOfClass:UIImageView.class] || [name containsString:@"Icon"] || [name containsString:@"ImageView"]) SGRPlayerVanish(sub);
        }
    } else {
        static Class icon;
        if (!icon) icon = NSClassFromString(@"SPTEncoreIconView");
        SGForEachView(content, ^(UIView *view) {
            if (view != glyph && [view isKindOfClass:icon]) SGRPlayerVanish(view);
        });
    }
    keepOnTop(glyph, content);
}

#pragma mark - play

static BOOL spinnerShowing(UIButton *button) {
    for (UIView *sub in button.subviews) {
        if (!sub.hidden && sub.alpha > 0.01 && [NSStringFromClass(sub.class) containsString:@"SpinnerView"]) return YES;
    }
    return NO;
}

static NSString *symbolFor(BOOL paused) {
    return paused ? @"play.fill" : @"pause.fill";
}

static void playGlyph(UIView *host);

// Every picture under the play button but our glyph: Spotify's disc, the crossfaded snapshots it
// puts over it when play turns to pause, and anything a later build adds. Recursing matters because
// a snapshot can sit under a private holder; the spinner is left alone, since it is Spotify's own
// buffering indicator and is hidden by the state while it shows. Reapplied on every state and
// layout, not only when the glyph is made: Spotify can insert a new snapshot after that.
static void suppressPlayArt(UIView *view) {
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:SGRGlyphView.class]) continue;
        if ([NSStringFromClass(sub.class) containsString:@"Spinner"]) continue;
        if ([sub isKindOfClass:UIImageView.class]) {
            SGRSuppress(sub);
            continue;
        }
        suppressPlayArt(sub);
    }
}

static void refreshPlayGlyph(BOOL animated) {
    SPTPlayerState *state = SGPlayerState();
    if (!state) return;
    SGRGlyphView *glyph = sg_playGlyph;
    UIView *play = sg_playView;
    // Spotify rebuilds the play button on a new track and can take our glyph with it. A state that
    // arrives then must find (or make) the glyph on the button that is on screen, not update a view
    // that has been thrown away.
    if (!glyph || !play || !glyph.window || ![glyph isDescendantOfView:play]) {
        // playGlyph owns the one guard; call it rather than setting the guard here, or it would
        // return without ever making the glyph it was asked for.
        if (sg_controlsHost) playGlyph(sg_controlsHost);
        glyph = sg_playGlyph;
    }
    if (!glyph || !state) return;
    if (sg_playView) suppressPlayArt(sg_playView);
    // The button can be laid out after the glyph was made (often from a zero frame); the mask
    // centers itself, but the center is only written by keepOnTop, so write it again here.
    if (sg_playButton) keepOnTop(glyph, sg_playButton);
    glyph.alpha = spinnerShowing(sg_playButton) ? 0 : 1;
    CFTimeInterval now = CACurrentMediaTime();
    if (now < sg_tappedUntil) {
        // The state the button had before the tap is the one still arriving from the player core;
        // the first state that differs from it is the answer to the tap, even when it disagrees with
        // the optimistic glyph, and is taken at once. The old test ignored that answer until the
        // trust window ran out, which left a pause showing as a play for over a second.
        if (state.isPaused == sg_tappedFromPaused) return;
        sg_tappedUntil = 0;
    }
    NSString *symbol = symbolFor(state.isPaused);
    [glyph setSymbol:symbol animated:animated];
    static NSString *logged;
    if (![logged isEqualToString:symbol]) {
        logged = symbol;
        SGLog(@"redesign player: play glyph %@ (paused %@)", symbol, state.isPaused ? @"yes" : @"no");
    }
}

// The player's state reaches the glyph a beat after the tap (the request goes through the player core
// and comes back as a state), which read as a slow button; Spotify's own disc turns at the touch. So the
// glyph turns at the touch too, and the state settles it after. The state before the tap is remembered:
// without it the old state could arrive a moment later and be read as the answer, or be ignored for the
// whole trust window.
static void playTapped(BOOL before, BOOL hadState) {
    SGRGlyphView *glyph = sg_playGlyph;
    if (!glyph || glyph.alpha == 0) {
        refreshPlayGlyph(NO);
        glyph = sg_playGlyph;
    }
    if (!glyph || glyph.alpha == 0) return;
    SPTPlayerState *state = SGPlayerState();
    BOOL after = state ? state.isPaused : before;
    // The state can have changed before the hook returns. That is already the answer, so use it and
    // do not optimistically turn the glyph away from it.
    BOOL answered = hadState && state && after != before;
    BOOL target = answered ? after : !before;
    if (answered) {
        sg_tappedUntil = 0;
    } else {
        sg_tappedUntil = CACurrentMediaTime() + kTapTrust;
        sg_tappedFromPaused = before;
    }
    [glyph setSymbol:symbolFor(target) animated:YES];
    SGLog(@"redesign player: tap glyph %@ (before %@, state %@)", symbolFor(target), before ? @"paused" : @"playing", answered ? @"answered" : @"pending");
    if (!answered) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kTapTrust * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ refreshPlayGlyph(YES); });
    }
}

// The normal player labels its play button; Spotify DJ's head unit does not. The DJ head can use the
// normal PlayButtonView wrapper or Spotify's older SPTNowPlayingPlayButton (a UIButton subclass whose
// icon is a property, not a child UIButton). The normal identifier wins; otherwise try both classes.
static UIView *viewOfClass(UIView *host, NSString *name) {
    Class cls = NSClassFromString(name);
    if (!cls) return nil;
    __block UIView *found = nil;
    SGForEachView(host, ^(UIView *view) {
        if (!found && [view isKindOfClass:cls]) found = view;
    });
    return found;
}

static UIView *playViewIn(UIView *host) {
    UIView *play = SGRFindByIdentifier(host, @"SPTNowPlayingPlayButton", &kPlayKey);
    if (play) return play;
    for (NSString *name in @[@"_TtC28EncoreConsumerMobile_BaseKit14PlayButtonView",
                             @"SPTNowPlayingPlayButtonV2", @"SPTNowPlayingPlayButton"]) {
        UIView *found = viewOfClass(host, name);
        if (found) return found;
    }
    return nil;
}

static void playGlyph(UIView *host) {
    if (sg_glyphing) return;   // refreshPlayGlyph calls this; do not come back into it
    UIView *play = playViewIn(host);
    if (!play) {
        logMissing(@"SPTNowPlayingPlayButton");
        return;
    }
    // Before the player has reported a state the glyph could only guess, so the disc stays.
    SPTPlayerState *state = SGPlayerState();
    if (!state) return;
    UIButton *button = [play isKindOfClass:UIButton.class] ? (UIButton *)play : nil;
    if (!button) {
        for (UIView *sub in play.subviews) {
            if ([sub isKindOfClass:UIButton.class]) button = (UIButton *)sub;
        }
    }
    if (!button) {
        logMissing(@"the play button's button");
        return;
    }
    UIImageView *disc = nil;
    for (UIView *sub in button.subviews) {
        if ([sub isKindOfClass:UIImageView.class] && CGSizeEqualToSize(sub.bounds.size, button.bounds.size)) disc = (UIImageView *)sub;
    }
    if (!disc) logMissing(@"the play button's disc");
    sg_glyphing = YES;
    // SPTNowPlayingPlayButton's icon is a property, not a child; clear it before suppressing its image
    // children, so the old disc/arrow cannot show under the glyph.
    if ([play isKindOfClass:NSClassFromString(@"SPTNowPlayingButton")]) clearLegacyIcon(play);
    suppressPlayArt(play);

    // Inside the button, over the disc it replaces, so it follows the button's own press.
    SGRGlyphView *glyph = glyphFor(play, symbolFor(state.isPaused), kPlayGlyphSize);
    keepOnTop(glyph, button);
    sg_playView = play;
    sg_playButton = button;
    sg_playGlyph = glyph;
    refreshPlayGlyph(NO);
    sg_glyphing = NO;

    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign player: play glyph over %@ (disc %@ suppressed), spinner %@", NSStringFromClass(play.class), disc ? NSStringFromClass(disc.class) : @"none", spinnerShowing(button) ? @"showing" : @"hidden"); });
}

// Spotify's older buttons can draw their icon again in applyIcon or a later layout, after the one
// pass that cleared it. Keep the glyph on top and the stock icon gone whenever a button we styled
// lays out or applies an icon; the associated glyph is the marker for a button this tweak owns.
static void keepLegacyGlyph(UIView *button) {
    SGRGlyphView *glyph = objc_getAssociatedObject(button, &kGlyphKey);
    if (!glyph) return;
    clearLegacyIcon(button);
    keepOnTop(glyph, button);
    if (button == sg_playView) refreshPlayGlyph(NO);
}

static void stylePlaybackControls(UIView *host) {
    // The unit lays out before its row does, and the glyphs are centered on the buttons in it.
    [SGRowIn(host) layoutIfNeeded];
    sg_controlsHost = host;
    skipGlyph(host, @"SPTNowPlayingPreviousTrackButton", &kPreviousKey, @"backward.fill");
    skipGlyph(host, @"SPTNowPlayingNextTrackButton", &kNextKey, @"forward.fill");
    playGlyph(host);
}

%hook _TtC20NowPlaying_ModesImpl28PlaybackControlsElementsUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    stylePlaybackControls(host);
}
%end

// Spotify DJ draws its playback controls in a head unit of its own. Style that unit too: the glyphs
// fall back to PlayButtonView and to the same previous/next identifiers, so the DJ player gets the
// redesigned controls instead of Spotify's disc while the DJ button and every DJ-only control remain.
%hook _TtC19Endless_DJMusicImpl25DJMHeadUnitViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    stylePlaybackControls(host);
}
%end

@interface SGRPlayerControlsWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGRPlayerControlsWatcher

- (void)playerStateDidChange:(SPTPlayerState *)state {
    // The first state can land after the controls laid out, which left the disc for want of one.
    if (!sg_playGlyph) [sg_controlsHost setNeedsLayout];
    refreshPlayGlyph(YES);
    // Spotify raises its spinner a moment after a state says loading, and drops it a moment after.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSpinnerCheck * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ refreshPlayGlyph(YES); });
}

@end

static SGRPlayerControlsWatcher *sg_controlsWatcher;

#pragma mark - times

static UILabel *monospaced(UIView *host, NSString *identifier, const void *findKey) {
    UILabel *label = (UILabel *)SGRFindByIdentifier(host, identifier, findKey);
    if (![label isKindOfClass:UILabel.class]) {
        logMissing(identifier);
        return nil;
    }
    SGRMonospacedDigits(label);
    return label;
}

// The action the play button's own UIButton sends (objc-methods.txt: -[PlayButtonView uiButtonTapped]).
// Only the player's button turns the glyph: the sticky header and every page with a play button of
// its own use the same class.
%hook _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView
- (void)layoutSubviews {
    %orig;
    if ((UIView *)self == sg_playView && sg_playGlyph) refreshPlayGlyph(NO);
}

- (void)uiButtonTapped {
    SPTPlayerState *beforeState = SGPlayerState();
    BOOL hadState = beforeState != nil;
    BOOL before = beforeState ? beforeState.isPaused : [sg_playGlyph.symbol isEqualToString:@"play.fill"];
    %orig;
    if ((UIView *)self != sg_playView) return;
    playTapped(before, hadState);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign player: play glyph turned at the tap"); });
}
%end

// The older head unit's play button is itself the UIButton, so PlayButtonView's layout hook does not
// see it. Keep its glyph centered and its state current when it lays out.
%hook SPTNowPlayingButton
- (void)layoutSubviews {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
- (void)applyIcon {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
%end

%hook SPTNowPlayingPlayButton
- (void)layoutSubviews {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
- (void)applyIcon {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
%end

%hook SPTNowPlayingPlayButtonV2
- (void)layoutSubviews {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
- (void)applyIcon {
    %orig;
    keepLegacyGlyph((UIView *)self);
}
%end

// The DJ head unit can use the older SPTNowPlayingHeadUnitView. Its play and skip buttons are found by
// class above; style them only inside a DJ controller, never another screen that reuses the old head.
static BOOL inDJHost(UIView *view) {
    for (UIView *v = view; v; v = v.superview) {
        if ([NSStringFromClass(v.class) containsString:@"DJM"]) return YES;
    }
    return NO;
}

%hook SPTNowPlayingHeadUnitView
- (void)layoutSubviews {
    %orig;
    UIView *head = (UIView *)self;
    if (inDJHost(head)) stylePlaybackControls(head);
}
%end

#pragma mark - tap to seek

// Spotify's slider only drags. A tap in the band around it seeks: anywhere across the duration unit's height,
// up to kSeekReach past either end of the bar, moving at most kSeekSlop and lifting within kSeekLongest. A tap
// on the thumb is the thumb's, and a tap on a time is Spotify's, which turns the remaining time into the length.
static const CGFloat kSeekReach = 12, kSeekSlop = 10, kThumbSlop = 6;
static const NSTimeInterval kSeekLongest = 0.5;
// The tap is played to the slider as a short drag, so Spotify's unit seeks the way it does at the end of one.
// Meanwhile the slider says it is still tracking, until the player's position is this near the place tapped or
// for this long at most, so the unit does not put the thumb back to the old place first. A drag that did not
// seek by kSeekCheck is seeked directly.
static const NSInteger kSeekNear = 1500;
static const NSTimeInterval kSeekHold = 2, kSeekCheck = 1;

static char kSliderKey, kSeekTapKey, kTakeTimeKey, kRemainingTimeKey;
static __weak UISlider *sg_seekSlider;
static NSInteger sg_seekTarget;
static CFTimeInterval sg_seekHeldUntil;

static CGFloat thumbCentre(UISlider *slider, float value) {
    CGRect bounds = slider.bounds;
    return CGRectGetMidX([slider thumbRectForBounds:bounds trackRect:[slider trackRectForBounds:bounds] value:value]);
}

// Where along the song a point on the slider is, over the thumb's travel rather than the slider's width, so
// either end of the bar is the song's start or end exactly.
CGFloat SGRSeekShareAt(UISlider *slider, CGPoint point) {
    CGFloat start = thumbCentre(slider, slider.minimumValue), end = thumbCentre(slider, slider.maximumValue);
    if (end - start < 1) return NAN;
    return MIN(1, MAX(0, (point.x - start) / (end - start)));
}

// Whether a tap at `point` in the duration unit's view seeks.
BOOL SGRSeekTapLands(UIView *unit, UISlider *slider, CGPoint point) {
    if (!slider.window || !slider.enabled || ![slider isDescendantOfView:unit] || !CGRectContainsPoint(unit.bounds, point)) return NO;
    CGRect bar = [unit convertRect:slider.bounds fromView:slider];
    if (point.x < CGRectGetMinX(bar) - kSeekReach || point.x > CGRectGetMaxX(bar) + kSeekReach) return NO;
    CGRect bounds = slider.bounds;
    CGRect thumb = [slider thumbRectForBounds:bounds trackRect:[slider trackRectForBounds:bounds] value:slider.value];
    if (CGRectContainsPoint(CGRectInset([unit convertRect:thumb fromView:slider], -kThumbSlop, -kThumbSlop), point)) return NO;
    for (UIView *time in @[SGRFindByIdentifier(unit, @"now-playing-time-take-label", &kTakeTimeKey) ?: NSNull.null,
                           SGRFindByIdentifier(unit, @"now-playing-time-remaning-label", &kRemainingTimeKey) ?: NSNull.null]) {
        if ([time isKindOfClass:UIView.class] && !time.hidden && CGRectContainsPoint([unit convertRect:time.bounds fromView:time], point)) return NO;
    }
    return YES;
}

static BOOL seekHeld(void) {
    if (!sg_seekHeldUntil) return NO;
    NSInteger at = SGKaraokePositionMs();
    if (CACurrentMediaTime() < sg_seekHeldUntil && (at < 0 || labs(at - sg_seekTarget) >= kSeekNear)) return YES;
    sg_seekHeldUntil = 0;
    return NO;
}

// Whether Spotify listens to the slider's control events, which is how a played drag reaches it.
static BOOL listensToSlider(UISlider *slider) {
    __block BOOL listens = NO;
    [slider enumerateEventHandlers:^(UIAction *action, id target, SEL selector, UIControlEvents events, BOOL *stop) {
        if (events & (UIControlEventTouchUpInside | UIControlEventValueChanged)) listens = *stop = YES;
    }];
    return listens;
}

static void seekTo(UISlider *slider, CGFloat share) {
    SPTPlayerState *state = SGPlayerState();
    if (!state || state.duration <= 0 || isnan(share)) return;
    NSInteger ms = (NSInteger)(share * state.duration * 1000);
    SGPlayFeedback(SGFeedbackSkip);
    BOOL played = listensToSlider(slider);
    static NSUInteger logged;
    if (logged++ < 3) SGLog(@"redesign player: a tap seeks to %.3f of the song, %@", share, played ? @"played to the slider as a drag" : @"directly (nothing listens to the slider)");
    if (!played) {
        SGKaraokeSeek(ms);
        return;
    }
    [slider setValue:slider.minimumValue + share * (slider.maximumValue - slider.minimumValue) animated:NO];
    sg_seekSlider = slider;
    sg_seekTarget = ms;
    sg_seekHeldUntil = CACurrentMediaTime() + kSeekHold;
    [slider sendActionsForControlEvents:UIControlEventTouchDown];
    [slider sendActionsForControlEvents:UIControlEventValueChanged];
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kSeekCheck * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSInteger at = SGKaraokePositionMs();
        if (sg_seekTarget != ms || at < 0 || labs(at - ms) < kSeekNear) return;
        SGLog(@"redesign player: the played drag did not seek (at %ld ms, not %ld), seeking directly", (long)at, (long)ms);
        sg_seekHeldUntil = 0;
        SGKaraokeSeek(ms);
    });
}

// A recognizer of its own rather than a tap: UIKit lets a slider keep a single tap from a tap recognizer
// over it, and the band reaches past the slider.
@interface SGRSeekTap : UIGestureRecognizer
@property (nonatomic, weak) UISlider *slider;
@end

@implementation SGRSeekTap {
    CGPoint _start;
    CFTimeInterval _began;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UIView *unit = self.view;
    UITouch *touch = touches.anyObject;
    CGPoint point = [touch locationInView:unit];
    if (touches.count > 1 || [event touchesForGestureRecognizer:self].count > 1 || !SGRSeekTapLands(unit, self.slider, point)) {
        self.state = UIGestureRecognizerStateFailed;
        return;
    }
    _start = point;
    _began = CACurrentMediaTime();
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    CGPoint point = [touches.anyObject locationInView:self.view];
    if (hypot(point.x - _start.x, point.y - _start.y) > kSeekSlop) self.state = UIGestureRecognizerStateFailed;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    BOOL tap = CACurrentMediaTime() - _began <= kSeekLongest;
    self.state = tap ? UIGestureRecognizerStateEnded : UIGestureRecognizerStateFailed;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    self.state = UIGestureRecognizerStateFailed;
}

- (void)sgr_seek {
    UISlider *slider = self.slider;
    if (slider) seekTo(slider, SGRSeekShareAt(slider, [self.view convertPoint:_start toView:slider]));
}
@end

static void watchSlider(UIView *host) {
    UISlider *slider = (UISlider *)SGRFindByIdentifier(host, @"SPTNowPlayingSliderV2", &kSliderKey);
    // DJ's duration unit uses the same ProgressBar.Slider class under a different element tree; find
    // that class when the normal identifier is absent.
    if (![slider isKindOfClass:UISlider.class]) {
        Class sliderClass = NSClassFromString(@"_TtCO17NowPlaying_ECMKit11ProgressBar6Slider");
        __block UISlider *found = nil;
        SGForEachView(host, ^(UIView *view) {
            if (!found && [view isKindOfClass:sliderClass]) found = (UISlider *)view;
        });
        slider = found;
    }
    if (![slider isKindOfClass:UISlider.class]) return;
    SGRSeekTap *tap = objc_getAssociatedObject(host, &kSeekTapKey);
    if (!tap) {
        tap = [[SGRSeekTap alloc] initWithTarget:nil action:nil];
        [tap addTarget:tap action:@selector(sgr_seek)];
        [host addGestureRecognizer:tap];
        objc_setAssociatedObject(host, &kSeekTapKey, tap, OBJC_ASSOCIATION_ASSIGN);
        SGLog(@"redesign player: a tap around the progress bar seeks");
    }
    tap.slider = slider;
    // Music's look, asked from a pass outside the slider's own layout.
    slider.minimumTrackTintColor = UIColor.whiteColor;
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.24];
    slider.thumbTintColor = UIColor.clearColor;
}

// Music's scrubber: the volume row's numbers again — a 7pt capsule at rest, 18pt while held, white fill
// over a dimmed capsule, and the thumb white while held, gone at rest. The tints are set from the watch
// pass, the window attach and the tracking calls only: setting a slider tint inside its own layout lays
// it out again and again, and the app hangs.
static const CGFloat kSeekTrackRest = 7, kSeekTrackHeld = 18;

%hook _TtCO17NowPlaying_ECMKit11ProgressBar6Slider
- (BOOL)isTracking {
    return ((UISlider *)self == sg_seekSlider && seekHeld()) || %orig;
}
- (CGRect)trackRectForBounds:(CGRect)bounds {
    CGRect track = %orig;
    UISlider *slider = (UISlider *)self;
    CGFloat height = slider.isTracking ? kSeekTrackHeld : kSeekTrackRest, midY = CGRectGetMidY(track);
    return CGRectMake(track.origin.x, midY - height / 2, track.size.width, height);
}
- (void)didMoveToWindow {
    %orig;
    UISlider *slider = (UISlider *)self;
    slider.minimumTrackTintColor = UIColor.whiteColor;
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.24];
    slider.thumbTintColor = slider.isTracking ? UIColor.whiteColor : UIColor.clearColor;
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    BOOL began = %orig;
    if (began) {
        UISlider *slider = (UISlider *)self;
        slider.minimumTrackTintColor = UIColor.whiteColor;
        slider.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.24];
        slider.thumbTintColor = UIColor.whiteColor;
        [slider setNeedsLayout];
    }
    return began;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    %orig;
    UISlider *slider = (UISlider *)self;
    slider.thumbTintColor = UIColor.clearColor;
    [slider setNeedsLayout];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {
    %orig;
    UISlider *slider = (UISlider *)self;
    slider.thumbTintColor = UIColor.clearColor;
    [slider setNeedsLayout];
}
%end

static void styleDuration(UIView *host) {
    watchSlider(host);
    UILabel *taken = monospaced(host, @"now-playing-time-take-label-internal", &kTakeKey);
    monospaced(host, @"now-playing-time-remaning-label-internal", &kRemainingKey);
    // Whether Spotify's font has digits of one width shows in the descriptor's feature settings.
    if (!taken) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign player: monospaced times in %@ %.0fpt, features %@", taken.font.fontName, taken.font.pointSize, taken.font.fontDescriptor.fontAttributes[UIFontDescriptorFeatureSettingsAttribute]); });
}

%hook _TtC20NowPlaying_ModesImpl19DurationElementUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    styleDuration(host);
}
%end

%hook _TtC19Endless_DJMusicImpl23DJMDurationElementsUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    styleDuration(host);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    sg_controlsWatcher = [SGRPlayerControlsWatcher new];
    SGAddPlayerStateObserver(sg_controlsWatcher);
    SGRequireClasses(@[
        @"_TtC20NowPlaying_ModesImpl28PlaybackControlsElementsUnit",
        @"_TtC20NowPlaying_ModesImpl19DurationElementUnit",
        @"_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController",
        @"_TtC19Endless_DJMusicImpl23DJMDurationElementsUnit",
        @"_TtC28EncoreConsumerMobile_BaseKit14PlayButtonView",
        @"SPTNowPlayingHeadUnitView",
        @"SPTNowPlayingButton",
        @"SPTNowPlayingPlayButton",
        @"SPTNowPlayingPlayButtonV2",
        @"SPTNowPlayingNextTrackButton",
        @"SPTNowPlayingPreviousTrackButton",
        @"SPTEncoreIconView",
        @"_TtCO17NowPlaying_ECMKit11ProgressBar6Slider",
    ]);
}
