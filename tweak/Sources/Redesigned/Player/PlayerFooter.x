// Player redesign: the footer as the Music app's row of three glyphs, lyrics, devices and queue, spread
// evenly across the player, and no share button.
//
// Spotify's footer is Connect with the device's name at the leading edge, share, and the queue at the
// trailing edge. Connect and the queue stay Spotify's controls (the device sheet, the remote device
// tint, the Jam avatars) and are only moved, by a translation of the arranged view that holds each: a
// transform survives the stack view laying them out again, and moving the holder keeps its touches
// inside its own bounds. The device name goes transparent, since the glyph alone sits in the middle, and
// Connect's holder takes touches only in a square over the glyph (coverConnect).
// Spotify has no lyrics control down here, so that one is the Kit's glyph button, and it turns the
// lyrics in the player on and off (PlayerLyrics.x): filled while they are up, dimmed and dead for a
// track that has none.
//
// The row sits lower than Spotify puts it, just over the home indicator the way the Music app's does
// (issue #54): the footer unit's view is translated down, the controls follow it part of the way, and a
// band of the redesign's hands the touches below the bottom stack's bounds back to the row.
//
// Tree (trees/clean/player/01.txt:295-320): FooterElementsUnit's view 402x44 > UIStackView 382x44 >
// ElementView > ConnectButtonOutputSwitcherViewHolder id=Components.ConnectButtonOutputSwitcher 153x36
// (a 19x19 UIImageView glyph and a MarqueeLabel with the device name), a spacer, a hidden media trimmer,
// ElementView > EncoreButton id=ShareButtonNowPlayingView 44x44, ElementView > Queue control
// id=QueueButtonNowPlaying 47x32.
#import <substrate.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Compatibility/Mods.h"
#import "Player.h"

static const CGFloat kLyricsGlyphSize = 20;
// Filled and at full strength while the lyrics are up, the way the Music app marks the control that is on.
static NSString *const kLyricsSymbol = @"quote.bubble", *const kLyricsSymbolOpen = @"quote.bubble.fill";
// Where the three glyphs sit, as parts of the footer's width.
static const CGFloat kLeading = 0.2, kMiddle = 0.5, kTrailing = 0.8;
static const CGFloat kGlyphMaxWidth = 30;

// Issue #54: Spotify ends its bottom stack 61pt above the screen's bottom (01.txt:127, 576.67 + 236 of
// 874), so the row's middle sat 83pt up, well clear of the home indicator, and the controls crowded it.
// The Music app keeps that row just over the home indicator: its middle this far above the safe area's
// bottom, and never less than kRowMinBottom above the screen's on a phone without a home indicator.
static const CGFloat kRowAboveSafeArea = 20, kRowMinBottom = 34;
// The controls follow a share of the row's move when nothing stands between them, so the gaps above
// and below them even out instead of all the room opening under them.
static const CGFloat kControlsShare = 0.3;
// The volume row's sides, the player's own margin.
static const CGFloat kVolumeMargin = 24;
// And the controls go up this much over it, so the gaps above and below the volume row match.
static const CGFloat kVolumeLift = 10;

static char kConnectKey, kShareKey, kTrimmerKey, kSharedByKey, kQueueKey, kLyricsGlyphKey, kReachKey;
static __weak SGRGlyphButton *sg_lyricsGlyph;
static __weak SGRGlyphButton *sg_deviceGlyph;
static __weak UIView *sg_deviceHost;
static __weak UIView *sg_footerHost;
static BOOL sg_playerIsVisible;
static BOOL sg_deviceRefreshQueued;

static void refreshFooter(void) {
    UIView *host = sg_footerHost;
    if (!sg_playerIsVisible || !host.window) return;
    [host.superview setNeedsLayout];
    [host setNeedsLayout];
    [host.superview layoutIfNeeded];
    [host layoutIfNeeded];
    UIView *connect = SGRFindByIdentifier(host, @"Components.ConnectButtonOutputSwitcher", &kConnectKey);
    [connect setNeedsLayout];
    [connect layoutIfNeeded];
}

@interface SGRFooterStateWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGRFooterStateWatcher
{
    NSUInteger _refreshGeneration;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSUInteger generation = ++_refreshGeneration;
    for (NSNumber *delay in @[@0, @0.2, @0.7]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (generation == self->_refreshGeneration) refreshFooter();
        });
    }
}
@end

static SGRFooterStateWatcher *sg_footerStateWatcher;

static BOOL sg_idleTimerOwned;
static BOOL sg_idleTimerWasDisabled;

static void updatePlayerIdleTimer(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (sg_playerIsVisible) {
        if (!sg_idleTimerOwned) {
            sg_idleTimerWasDisabled = application.idleTimerDisabled;
            sg_idleTimerOwned = YES;
        }
        application.idleTimerDisabled = !SGEnabled(SGRKeyPlayerAllowAutoLock);
    } else if (sg_idleTimerOwned) {
        application.idleTimerDisabled = sg_idleTimerWasDisabled;
        sg_idleTimerOwned = NO;
    }
}

// The view the footer's stack view arranges around `view`.
static UIView *arrangedAround(UIView *view, UIView *host) {
    for (UIView *v = view; v && v != host; v = v.superview) {
        if ([v.superview isKindOfClass:UIStackView.class]) return v;
    }
    return nil;
}

// Where `point` of `view` is in the host with the arranged view's own transform left out.
static CGFloat untransformedX(UIView *arranged, UIView *view, CGPoint point, UIView *host) {
    CGPoint local = [view convertPoint:point toView:arranged];
    CGPoint inRow = CGPointMake(arranged.center.x + local.x - CGRectGetMidX(arranged.bounds), arranged.center.y);
    return [arranged.superview convertPoint:inRow toView:host].x;
}

static CGFloat moveTo(UIView *arranged, UIView *view, CGPoint point, UIView *host, CGFloat x) {
    if (!arranged) return -1;
    CGFloat from = untransformedX(arranged, view, point, host);
    CGAffineTransform transform = CGAffineTransformMakeTranslation(round(x - from), 0);
    if (!CGAffineTransformEqualToTransform(arranged.transform, transform)) arranged.transform = transform;
    return from;
}

#pragma mark - lyrics

void SGRPlayerLyricsChanged(void) {
    SGRPlayerMotionLyricsChanged();
    SGRPlayerVisualiserUpdate();
    SGRGlyphButton *glyph = sg_lyricsGlyph;
    if (!glyph) return;
    BOOL enabled = SGRPlayerLyricsAvailable() || SGRPlayerLyricsOpen(), open = SGRPlayerLyricsOpen();
    BOOL wasOpen = [glyph.glyph.symbol isEqualToString:kLyricsSymbolOpen];
    if (glyph.enabled == enabled && wasOpen == open) return;
    // Lyrics turn up once the player has fetched them, well after the footer laid out: a fade, not a pop.
    // While the player opens or closes the glyph and the lyrics come and go together, so nothing animates.
    BOOL animated = glyph.window && !SGRPlayerIsTransitioning();
    [glyph.glyph setSymbol:open ? kLyricsSymbolOpen : kLyricsSymbol animated:animated];
    void (^mark)(void) = ^{
        glyph.enabled = enabled;
        glyph.glyph.tintColor = open ? SGRPrimary() : SGRSecondary();
    };
    if (animated) SGRAnimate(SGRMotionFade, mark, nil);
    else mark();
}

static SGRGlyphButton *lyricsGlyphIn(UIView *host) {
    SGRGlyphButton *glyph = objc_getAssociatedObject(host, &kLyricsGlyphKey);
    if (!glyph) {
        glyph = [SGRGlyphButton buttonWithSymbol:kLyricsSymbol pointSize:kLyricsGlyphSize title:@"Lyrics"];
        glyph.glyph.tintColor = SGRSecondary();
        glyph.onTap = ^{ SGRPlayerToggleLyrics(); };
        objc_setAssociatedObject(host, &kLyricsGlyphKey, glyph, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glyph.superview != host) [host addSubview:glyph];
    sg_lyricsGlyph = glyph;
    return glyph;
}

#pragma mark - the device picker beside the save button (issue #17)

static void vanishConnectChrome(UIView *view);

// The save control is the one circular glyph at the trailing edge of the title row. Spotify's id is
// AddButtonNowPlaying on 9.2.4, but the same control also exposes an Add/Save/Like label; the label
// lookup keeps a renamed id from putting the device control back over the Eevee pill.
static BOOL saveControl(UIView *view) {
    if (![view isKindOfClass:UIControl.class] || view.hidden || view.alpha < 0.05) return NO;
    if (view.bounds.size.width <= 0 || view.bounds.size.width > 64 || view.bounds.size.height > 64) return NO;
    NSString *identifier = view.accessibilityIdentifier.lowercaseString ?: @"";
    NSString *label = view.accessibilityLabel.lowercaseString ?: @"";
    if ([identifier containsString:@"connect"] || [identifier containsString:@"queue"] ||
        [identifier containsString:@"share"] || [identifier containsString:@"lyrics"]) return NO;
    if ([identifier containsString:@"addbutton"] || [identifier containsString:@"addtobutton"] ||
        [identifier containsString:@"add_to"] || [identifier containsString:@"save"] ||
        [identifier containsString:@"like"]) return YES;
    return [label containsString:@"add"] || [label containsString:@"save"] || [label containsString:@"like"];
}

static UIWindow *playerWindow(void) {
    UIWindow *window = sg_footerHost.window;
    if (window) return window;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:UIWindowScene.class])
            for (UIWindow *candidate in ((UIWindowScene *)scene).windows)
                if (candidate.isKeyWindow) return candidate;
    return nil;
}

// The title row is in the upper half of the player. A save button in a queue sheet, a list below
// the player, or an underlying screen is not the one the device glyph belongs beside.
static BOOL playerSaveView(UIView *view, UIView *host) {
    if (!saveControl(view) || !host.window || view.window != host.window) return NO;
    CGRect frame = [view convertRect:view.bounds toView:host.window];
    return frame.size.width > 0 && CGRectGetMidY(frame) < host.window.bounds.size.height * 0.55;
}

// The player's own container, not the whole window: a save button on the home screen behind a
// podcast player must never become this player's device anchor.
static UIView *playerRoot(UIView *host) {
    UIView *root = host;
    while (root.superview && root.superview != host.window) root = root.superview;
    return root;
}

static UIView *saveControlIn(UIView *host) {
    __block UIView *known = nil;
    UIView *root = playerRoot(host);
    for (NSString *identifier in @[@"AddButtonNowPlaying", @"Components.UI.AddToButton"]) {
        known = SGRFindByIdentifier(host, identifier, NULL);
        if (known && playerSaveView(known, host)) return known;
        known = nil;
        if (!root) continue;
        SGForEachView(root, ^(UIView *view) {
            if (!known && [view.accessibilityIdentifier isEqualToString:identifier] && playerSaveView(view, host)) known = view;
        });
        if (known) return known;
    }
    __block UIView *best = nil;
    __block CGFloat trailing = -CGFLOAT_MAX;
    SGForEachView(host, ^(UIView *view) {
        if (!saveControl(view)) return;
        CGRect frame = [view convertRect:view.bounds toView:host];
        // The save sits in the title row, above the times; a control below that is something else.
        if (frame.origin.y > host.bounds.size.height * 0.75) return;
        if (CGRectGetMaxX(frame) > trailing) { trailing = CGRectGetMaxX(frame); best = view; }
    });
    return best;
}

void SGRPlayerPlaceDeviceGlyph(UIViewController *unit) {
    UIView *host = unit.viewIfLoaded;
    if (!host) return;
    UIView *save = saveControlIn(host);
    SGRGlyphButton *glyph = sg_deviceGlyph;
    if (!save || save.hidden || save.alpha < 0.05) {
        glyph.hidden = YES;
        if (sg_deviceGlyph == glyph && sg_deviceGlyph) {
            sg_deviceGlyph = nil;
            sg_deviceHost = nil;
            [sg_footerHost setNeedsLayout];
        }
        return;
    }
    if (!glyph) {
        glyph = [SGRGlyphButton buttonWithSymbol:@"airplayaudio" pointSize:19 title:@"Devices"];
        glyph.glyph.tintColor = SGRPrimary();
        glyph.onTap = ^{
            UIView *connect = SGRFindByIdentifier(playerWindow(), @"Components.ConnectButtonOutputSwitcher", NULL);
            if (connect) SGRActivate(connect);
        };
    }
    // Anchor to the save's own superview, not the information unit: some Spotify builds put the save
    // in a sibling unit, and a glyph inside the title row's clipper would disappear. This still places
    // it immediately left of the save, in the same row.
    UIView *anchor = save.superview ?: host;
    if ([anchor isKindOfClass:UIControl.class] && anchor.superview) anchor = anchor.superview;
    if (glyph.superview != anchor) [anchor addSubview:glyph];
    // Put it in the free space left of the save. If that is the title's edge, the right side is the
    // only place it fits, but on a phone the left is empty and keeps the glyph clear of the screen edge.
    CGRect saveFrame = [save convertRect:save.bounds toView:anchor];
    CGFloat side = 40, gap = 6;
    CGFloat x = CGRectGetMinX(saveFrame) - gap - side;
    if (x < 4) x = CGRectGetMaxX(saveFrame) + gap;
    CGRect frame = CGRectMake(round(x), round(CGRectGetMidY(saveFrame) - side / 2), side, side);
    if (!CGRectEqualToRect(glyph.frame, frame)) glyph.frame = frame;
    glyph.hidden = NO;
    [anchor bringSubviewToFront:glyph];
    BOOL changed = sg_deviceGlyph != glyph || sg_deviceHost != anchor;
    sg_deviceGlyph = glyph;
    sg_deviceHost = anchor;
    if (changed && !sg_deviceRefreshQueued) {
        sg_deviceRefreshQueued = YES;
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_deviceRefreshQueued = NO;
            refreshFooter();
        });
    }
}

// Put the footer's Connect control away while the device glyph is in the title row. The control stays
// intact and fires through SGRActivate even when its arranged view has alpha 0.
static BOOL deviceGlyphVisible(void) {
    SGRGlyphButton *glyph = sg_deviceGlyph;
    UIWindow *window = glyph.window;
    if (!glyph || glyph.hidden || glyph.alpha < 0.01 || !window) return NO;
    CGPoint center = [glyph convertPoint:CGPointMake(CGRectGetMidX(glyph.bounds), CGRectGetMidY(glyph.bounds)) toView:window];
    UIView *hit = [window hitTest:center withEvent:nil];
    // A covered normal-player glyph (for example while DJ is on top) is not the view at that point.
    return hit == glyph || [hit isDescendantOfView:glyph];
}

static __weak UIView *sg_connectVanishItem, *sg_connectVanishControl;

static void hideFooterConnect(UIView *host, UIView *pill) {
    UIView *connect = SGRFindByIdentifier(host, @"Components.ConnectButtonOutputSwitcher", &kConnectKey);
    if (!connect) return;
    UIView *item = arrangedAround(connect, host);
    BOOL shared = item && pill && ([pill isDescendantOfView:item] || [item isDescendantOfView:pill]);
    if (item && !shared) {
        sg_connectVanishItem = item;
        sg_connectVanishControl = nil;
        SGRPlayerVanish(item);
    } else {
        // A row item shared with Eevee's lyrics pill cannot be hidden without taking the pill too.
        // Hide only Connect's own subtree, but keep every image and label intact so restoring it
        // cannot leave a blank control behind on a podcast or another mode without a save button.
        sg_connectVanishItem = nil;
        sg_connectVanishControl = connect;
        connect.alpha = 0;
        connect.accessibilityElementsHidden = YES;
    }
}

// A podcast or another mode without a save control leaves the title-row glyph hidden; put the footer's
// Connect holder back rather than leaving a hole where it was.
static void restoreFooterConnect(UIView *host) {
    UIView *item = sg_connectVanishItem;
    UIView *control = sg_connectVanishControl;
    // A normal-player item is not the DJ footer's. Only touch a view in this host.
    if (item && item != host && ![item isDescendantOfView:host]) item = nil;
    if (control && control != host && ![control isDescendantOfView:host]) control = nil;
    UIView *connect = SGRFindByIdentifier(host, @"Components.ConnectButtonOutputSwitcher", &kConnectKey);
    if (!item) item = arrangedAround(connect, host);
    if (control) {
        control.alpha = 1;
        control.accessibilityElementsHidden = NO;
    } else if (connect) {
        // Restore both the control and its row item. They can be the same view on some trees.
        connect.alpha = 1;
        connect.accessibilityElementsHidden = NO;
    }
    if (item) {
        item.alpha = 1;
        item.userInteractionEnabled = YES;
        item.accessibilityElementsHidden = NO;
    }
    sg_connectVanishItem = nil;
    sg_connectVanishControl = nil;
}

#pragma mark - the row

static BOOL smallIconView(UIView *view) {
    CGSize size = view.bounds.size;
    if (size.width <= 0 || size.height <= 0 || size.width > kGlyphMaxWidth || size.height > kGlyphMaxWidth) return NO;
    if (view.hidden || view.alpha < 0.01) return NO;
    if ([view isKindOfClass:UILabel.class]) return NO;
    NSString *name = NSStringFromClass(view.class);
    if ([view isKindOfClass:UIImageView.class] || [name containsString:@"Icon"]
        || [name containsString:@"ImageView"] || [name containsString:@"Glyph"]) return YES;
    // SwiftUI and newer Element icons can be a bare layer-backed leaf rather than an Encore icon.
    return view.subviews.count == 0 && view.layer.contents != nil;
}

// EeveeSpotify's custom lyrics view adds a wide pill with a lyric label to the footer. PwEevee also
// puts Connect in the middle of that row, so the two used to draw over each other (issue #15).
// Match only Eevee's own markers and the exact title from its bundle. A stock Spotify lyrics button
// can be wide and called "Lyrics"; treating that as this pill would move the footer controls for no
// reason.
static BOOL textIsEeveeLyrics(NSString *text) {
    if (!text.length) return NO;
    static NSString *localized;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ localized = SGEeveeLocalizedString(@"glass_lyrics_view"); });
    if (localized.length && [text caseInsensitiveCompare:localized] == NSOrderedSame) return YES;
    // Older EeveeSpotify bundles and the English fallback title.
    return [text caseInsensitiveCompare:@"Custom lyrics view"] == NSOrderedSame;
}

// The pill itself. The caller uses its arranged row item for positioning, but keeps only this view's
// subtree out of Connect's isolation pass, so a shared row item cannot preserve Connect's label too.
// The redesign's own lyrics glyph is only 44pt wide and is not mistaken for the pill.
static UIView *footerEeveeLyricsPill(UIView *host) {
    __block UIView *match = nil;
    SGForEachView(host, ^(UIView *view) {
        if (match || view.hidden || view.alpha < 0.01 || view.bounds.size.width < 60) return;
        NSString *text = nil;
        if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
        else if ([view isKindOfClass:UIButton.class]) {
            UIButton *button = (UIButton *)view;
            text = [button titleForState:UIControlStateNormal] ?: [button titleForState:UIControlStateSelected] ?: [button titleForState:UIControlStateHighlighted];
        }
        if (!text.length) text = view.accessibilityLabel;
        NSString *identifier = view.accessibilityIdentifier ?: @"";
        NSString *name = NSStringFromClass(view.class);
        // Some EeveeSpotify builds put the custom lyrics view in a Karaoke class/identifier rather
        // than one named Eevee. A stock Spotify lyrics button does not use either marker.
        if ([identifier containsString:@"Eevee"] || [name containsString:@"Eevee"]
            || [identifier containsString:@"Karaoke"] || [name containsString:@"Karaoke"]
            || textIsEeveeLyrics(text)) match = view;
    });
    return match;
}

static UIView *connectGlyphIn(UIView *holder) {
    __block UIView *glyph = nil, *leaf = nil;
    __block CGFloat glyphArea = 0;
    SGForEachView(holder, ^(UIView *view) {
        if (!smallIconView(view)) return;
        CGFloat area = view.bounds.size.width * view.bounds.size.height;
        // A chevron or dot can be smaller than the device glyph; keep the largest small icon.
        if (!glyph || area > glyphArea) {
            glyph = view;
            glyphArea = area;
        }
        if (!leaf && view.subviews.count == 0) leaf = view;
    });
    return glyph ?: leaf;
}

// Connect is a wide button with the device name beside its glyph. Hiding the labels is not enough on every
// Spotify build: the name can be a view of another class, or be made again after the footer laid out, and
// the glyph then sits in the middle of a visible pill. Keep the glyph's own ancestor path, put away
// everything else in the control, and clip the control to the 44pt slot the other footer glyphs use. This
// does not touch the control's action or its hit square.
// Unlike SGRPlayerVanish, this leaves interaction alone: alpha 0 is already outside UIKit's hit test,
// and a Connect whose tap target is a sibling of the glyph must not be disabled by hiding its chrome.
static void vanishConnectChrome(UIView *view) {
    if (!view) return;
    view.accessibilityElementsHidden = YES;
    // A control or a gesture-bearing view can be the real Connect tap target. Keep it hittable;
    // clear what it draws and hide its children instead of turning its alpha off.
    if ([view isKindOfClass:UIControl.class] || view.gestureRecognizers.count > 0) {
        view.backgroundColor = UIColor.clearColor;
        view.layer.backgroundColor = UIColor.clearColor.CGColor;
        if ([view isKindOfClass:UIButton.class]) {
            UIButton *button = (UIButton *)view;
            [button setBackgroundImage:nil forState:UIControlStateNormal];
            [button setImage:nil forState:UIControlStateNormal];
        }
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)view;
            label.text = nil;
            label.attributedText = nil;
        }
        for (UIView *sub in [view.subviews copy]) vanishConnectChrome(sub);
        return;
    }
    view.alpha = 0;
}

static BOOL isolatePath(UIView *view, UIView *keep, UIView *preserve) {
    if (view == keep) return YES;
    // A Pill or label that does not belong to Connect may sit in the same arranged item. Keep its
    // whole subtree, or hiding Connect's chrome would take the other control with it (issue #15).
    if (preserve && (view == preserve || [view isDescendantOfView:preserve])) return YES;
    BOOL carries = NO;
    for (UIView *sub in [view.subviews copy]) {
        if (isolatePath(sub, keep, preserve)) carries = YES;
        else vanishConnectChrome(sub);
    }
    if (carries) {
        // The pill is a background on one of the glyph's ancestors, not a sibling label.
        view.backgroundColor = UIColor.clearColor;
        view.layer.backgroundColor = UIColor.clearColor.CGColor;
    }
    return carries;
}

static UIView *sg_footerKeepLabels;
static void hideConnectLabels(UIView *root, UIView *keep) {
    SGForEachView(root, ^(UIView *view) {
        if (sg_footerKeepLabels && [view isDescendantOfView:sg_footerKeepLabels]) return;
        if (keep && [view isDescendantOfView:keep]) return;
        BOOL label = [view isKindOfClass:UILabel.class] || [NSStringFromClass(view.class) containsString:@"MarqueeLabel"];
        if (!label) return;
        // A label that owns a gesture can be the real tap target; clear its text without disabling it.
        if (view.gestureRecognizers.count > 0) vanishConnectChrome(view);
        else SGRPlayerVanish(view);
    });
}

static void isolateConnectGlyph(UIView *connect, UIView *glyph, UIView *host, UIView *keepPill) {
    if (!connect || !glyph || ![glyph isDescendantOfView:connect]) return;
    // Spotify has put the name inside Connect on the clean tree, but some builds keep the glyph in
    // Connect and the name in the row item around it. Hide labels in Connect's own row item, and treat
    // that row item as the thing to isolate when it is only Connect.
    UIView *arranged = arrangedAround(connect, host);
    UIView *container = arranged ?: connect;
    // Hide labels only in Connect's own row item. Hiding every label in the footer also hid EeveeSpotify's
    // custom lyrics pill, which is a separate item in the same row (issue #15).
    hideConnectLabels(container, keepPill);
    if (container != connect) hideConnectLabels(connect, keepPill);
    isolatePath(container, glyph, keepPill);
    if (container != connect) isolatePath(connect, glyph, keepPill);

    // A pill can be a background on a parent rather than inside Connect. Clear it, and clip the
    // item that moved to the glyph's 44pt slot so a leftover material view cannot show. If Eevee's
    // pill shares that item, mask only Connect; clipping the shared item would erase the pill.
    for (UIView *view = container; view && view != host; view = view.superview) {
        if (keepPill && ([view isDescendantOfView:keepPill] || [keepPill isDescendantOfView:view])) continue;
        view.backgroundColor = UIColor.clearColor;
        view.layer.backgroundColor = UIColor.clearColor.CGColor;
    }
    CGPoint center = [glyph convertPoint:CGPointMake(CGRectGetMidX(glyph.bounds), CGRectGetMidY(glyph.bounds)) toView:container];
    CGRect slot = CGRectMake(center.x - 22, center.y - 22, 44, 44);
    UIView *maskTarget = container;
    if (keepPill && [keepPill isDescendantOfView:container])
        maskTarget = [keepPill isDescendantOfView:connect] ? nil : connect;
    if (maskTarget != container) container.layer.mask = nil;
    if (!maskTarget) connect.layer.mask = nil;
    if (maskTarget) {
        CAShapeLayer *mask = [maskTarget.layer.mask isKindOfClass:CAShapeLayer.class] ? (CAShapeLayer *)maskTarget.layer.mask : nil;
        if (!mask) {
            mask = [CAShapeLayer layer];
            maskTarget.layer.mask = mask;
        }
        CGRect targetSlot = [container convertRect:slot toView:maskTarget];
        if (!CGRectEqualToRect(mask.frame, maskTarget.bounds)) mask.frame = maskTarget.bounds;
        UIBezierPath *path = [UIBezierPath bezierPathWithRect:targetSlot];
        if (mask.path != path.CGPath) mask.path = path.CGPath;
    }

    // A build can put the name or the pill in a sibling of Connect's row item. Hide any other
    // arranged item that reaches into the glyph's slot; the row's queue, lyrics and DJ button do not.
    UIView *row = arranged.superview;
    CGRect onScreen = [container convertRect:slot toView:host];
    for (UIView *sibling in [row.subviews copy]) {
        if (sibling == arranged || sibling == keepPill) continue;
        if (keepPill && ([sibling isDescendantOfView:keepPill] || [keepPill isDescendantOfView:sibling])) continue;
        CGRect frame = [sibling convertRect:sibling.bounds toView:host];
        if (CGRectIntersectsRect(frame, onScreen)) vanishConnectChrome(sibling);
    }
}

// Connect is Spotify's control as wide as the device's name, with the glyph near its leading edge. With the
// name hidden and the glyph in the middle, its touches would reach far past the glyph, over the queue, and
// hardly before it. So the row's view that holds it takes touches only in a square over the glyph, the size
// of the row's other two; Spotify's own views inside still handle them. The square is kept on that view, and
// its class answers from it, as it does for every other view of the class.
static char kConnectHitKey;
static BOOL (*sg_origPointInside)(UIView *, SEL, CGPoint, UIEvent *);

static BOOL connectPointInside(UIView *self, SEL _cmd, CGPoint point, UIEvent *event) {
    NSValue *square = objc_getAssociatedObject(self, &kConnectHitKey);
    if (square) return CGRectContainsPoint(square.CGRectValue, point);
    return sg_origPointInside(self, _cmd, point, event);
}

static void coverConnect(UIView *arranged, UIView *glyph) {
    if (!arranged || !glyph) return;
    static Class hooked;
    if (!hooked) {
        hooked = arranged.class;
        MSHookMessageEx(hooked, @selector(pointInside:withEvent:), (IMP)connectPointInside, (IMP *)&sg_origPointInside);
    }
    if (arranged.class != hooked) return;
    CGRect drawn = [glyph convertRect:glyph.bounds toView:arranged];
    CGRect square = CGRectMake(CGRectGetMidX(drawn) - 22, CGRectGetMidY(drawn) - 22, 44, 44);
    objc_setAssociatedObject(arranged, &kConnectHitKey, [NSValue valueWithCGRect:square], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - lower down

// Moved down, the row is drawn partly below the bottom stack it is arranged in, and UIKit does not look
// into a view for a touch outside its bounds. This band over the part that hangs out hands such a touch
// to the row itself, and lets every other one through.
@interface SGRFooterReach : UIView
@property (nonatomic, weak) UIView *row;
@end

@implementation SGRFooterReach
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *row = self.row;
    if (!row.window || row.alpha < 0.01 || row.hidden) return nil;
    UIView *hit = [row hitTest:[row convertPoint:point fromView:self] withEvent:event];
    return hit == row ? nil : hit;
}
@end

static UIViewController *unitOf(UIView *view) {
    UIResponder *next = view.nextResponder;
    return [next isKindOfClass:UIViewController.class] && ((UIViewController *)next).viewIfLoaded == view ? (UIViewController *)next : nil;
}

// The arranged view drawn right above `row` in its stack, by where the stack put them.
static UIView *rowAbove(UIView *row) {
    UIView *best = nil;
    CGFloat top = row.center.y - row.bounds.size.height / 2, bestBottom = -CGFLOAT_MAX;
    for (UIView *sibling in row.superview.subviews) {
        if (sibling == row || sibling.hidden || sibling.alpha < 0.01 || sibling.bounds.size.height < 1) continue;
        CGFloat bottom = sibling.center.y + sibling.bounds.size.height / 2;
        if (bottom <= top + 1 && bottom > bestBottom) {
            best = sibling;
            bestBottom = bottom;
        }
    }
    return best;
}

static void lowerRow(UIView *row) {
    UIView *stack = row.superview, *player = stack.superview;
    UIWindow *window = row.window;
    if (![stack isKindOfClass:UIStackView.class] || !player || !window) return;
    // Where the stack put the row, the row's own transform left out, and where it belongs.
    CGFloat middle = [stack convertPoint:row.center toView:player].y;
    CGFloat height = player.bounds.size.height;
    CGFloat target = height - MAX(window.safeAreaInsets.bottom + kRowAboveSafeArea, kRowMinBottom);
    CGFloat move = MAX(0, round(target - middle));
    CGAffineTransform down = CGAffineTransformMakeTranslation(0, move);
    if (!CGAffineTransformEqualToTransform(row.transform, down)) row.transform = down;

    // Only the controls, and only straight above: a volume row between them keeps its place and theirs.
    UIView *above = rowAbove(row);
    BOOL controls = [NSStringFromClass(unitOf(above).class) containsString:@"PlaybackControlsElementsUnit"];
    // With the volume row, the controls stay where Spotify put them and the row takes the room the footer leaves.
    // The volume row is placed against the controls where they would stand for it; one that does not show leaves them
    // following the footer as they do without it.
    BOOL volume = SGRPlayerVolumeOn() && controls;
    CGFloat share = volume ? 0 : kControlsShare, lift = volume ? kVolumeLift : 0;
    CGAffineTransform follow = CGAffineTransformMakeTranslation(0, controls ? round(move * share) - lift : 0);
    if (above && controls && !CGAffineTransformEqualToTransform(above.transform, follow)) above.transform = follow;
    SGRPlayerPaintCover(stack);
    if (volume && !SGRPlayerPlaceVolume(stack, above, row, kVolumeMargin)) {
        share = kControlsShare;
        follow = CGAffineTransformMakeTranslation(0, round(move * share));
        if (!CGAffineTransformEqualToTransform(above.transform, follow)) above.transform = follow;
    } else if (!volume) {
        SGRPlayerPlaceVolume(stack, nil, row, kVolumeMargin);
    }

    SGRFooterReach *reach = objc_getAssociatedObject(row, &kReachKey);
    if (!reach) {
        reach = [SGRFooterReach new];
        reach.row = row;
        objc_setAssociatedObject(row, &kReachKey, reach, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (reach.superview != player) [player addSubview:reach];
    CGRect stackFrame = [stack convertRect:stack.bounds toView:player];
    CGRect drawn = [row convertRect:row.bounds toView:player];
    CGFloat from = CGRectGetMaxY(stackFrame);
    CGRect band = CGRectMake(CGRectGetMinX(drawn), from, drawn.size.width, MAX(0, CGRectGetMaxY(drawn) - from));
    if (!CGRectEqualToRect(reach.frame, band)) reach.frame = band;

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"redesign player: footer row from %.0f to %.0f of %.0f (safe area %.0f), controls %@ %.0f, volume %@", middle, middle + move, height,
              window.safeAreaInsets.bottom, controls ? @"follow" : @"stay", controls ? round(move * share) : 0, SGRPlayerVolumeOn() ? @"on" : @"off");
    });
}

%hook _TtC20NowPlaying_ModesImpl18FooterElementsUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host) return;
    sg_footerHost = host;
    // The unit lays out before its row does, and the moves are measured from where the row put things.
    [SGRowIn(host) layoutIfNeeded];
    CGFloat width = host.bounds.size.width, middleY = CGRectGetMidY(host.bounds);
    BOOL rtl = host.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;

    UIView *share = SGRFindByIdentifier(host, @"ShareButtonNowPlayingView", &kShareKey);
    // The arranged view goes too: a view that takes touches swallows them even with nothing on it.
    SGRPlayerVanish(share);
    SGRPlayerVanish(arrangedAround(share, host));
    // Spotify's clip button, hidden in every clean tree, would turn up where the queue moves to.
    UIView *trimmer = SGRFindByIdentifier(host, @"nowplaying-npv-media-trimmer-navigation-button", &kTrimmerKey);
    SGRPlayerVanish(trimmer);
    SGRPlayerVanish(arrangedAround(trimmer, host));
    // "From <friend>" on a track a friend shared sits in the middle of the row, over Connect, which the
    // row moves there; the Music app has no such chip.
    UIView *sharedBy = SGRFindByIdentifier(host, @"Components.UI.SharedByChip", &kSharedByKey);
    SGRPlayerVanish(sharedBy);
    SGRPlayerVanish(arrangedAround(sharedBy, host));

    // With EeveeSpotify's wide custom lyrics pill in the middle, keep that pill where it is and spread
    // the redesign's three glyphs around it: lyrics left, Connect in the clear space before the pill,
    // queue far right.
    UIView *eeveePillView = footerEeveeLyricsPill(host);
    UIView *eeveePillItem = arrangedAround(eeveePillView, host) ?: eeveePillView;
    BOOL eeveePill = eeveePillView != nil;
    CGRect eeveePillFrame = eeveePillItem ? [eeveePillItem convertRect:eeveePillItem.bounds toView:host] : CGRectZero;
    // Move Connect to the clear space before the pill. The minimum keeps room for the lyrics glyph on
    // a narrow phone; the pill's own frame keeps longer translations clear of Connect.
    CGFloat lyricX = eeveePill ? (width < 360 ? 0.07 : 0.09) : kLeading;
    CGFloat minConnect = width < 360 ? 0.23 : 0.17;
    CGFloat connectX = eeveePill ? MIN(kMiddle, MAX(minConnect, (CGRectGetMinX(eeveePillFrame) - 30) / width)) : kMiddle;
    CGFloat queueX = eeveePill ? (width < 360 ? 0.90 : 0.92) : kTrailing;
    if (eeveePill) {
        CGFloat connectLeft = connectX * width - 22;
        if (lyricX * width + 22 > connectLeft - 8)
            lyricX = MAX(0.05, (connectLeft - 30) / width);
        CGFloat pillRight = CGRectGetMaxX(eeveePillFrame);
        if (queueX * width - 24 < pillRight + 8) queueX = MIN(0.95, (pillRight + 32) / width);
    }
    SGRGlyphButton *lyrics = lyricsGlyphIn(host);
    lyrics.bounds = CGRectMake(0, 0, 44, 44);
    lyrics.center = CGPointMake(round(width * (rtl ? 1 - lyricX : lyricX)), middleY);
    SGRPlayerLyricsChanged();

    BOOL deviceBySave = deviceGlyphVisible();
    UIView *connect = nil;
    UIView *glyph = nil;
    CGFloat connectFrom = -1;
    if (deviceBySave) {
        // The device picker is in the title row now. Leave Connect in the tree, hidden, so the glyph's
        // tap can still fire its own output-switcher action; the Eevee pill keeps the middle.
        hideFooterConnect(host, eeveePillView);
    } else {
        restoreFooterConnect(host);
        connect = SGRFindByIdentifier(host, @"Components.ConnectButtonOutputSwitcher", &kConnectKey);
        // The unit lays out before Connect has sized its glyph, the first time the player opens: Connect is laid
        // out first so the glyph is there to move to the middle. Should it still be missing, Connect stays where
        // Spotify put it, since centering the whole control would leave the glyph well off the middle, and the unit
        // looks again on the next turn of the run loop.
        [connect layoutIfNeeded];
        glyph = connectGlyphIn(connect);
        static NSUInteger lookedAgain;   // a Connect with no glyph at all is left alone after this many
        if (glyph) lookedAgain = 0;
        if (connect && !glyph && lookedAgain++ < 20) {
            __weak UIView *weakHost = host;
            dispatch_async(dispatch_get_main_queue(), ^{ [weakHost setNeedsLayout]; });
        }
        // The name is a MarqueeLabel on the phone's speaker and a plain Encore label on AirPods; Connect holds
        // nothing else that draws text.
        SGForEachView(connect, ^(UIView *view) {
            if ([view isKindOfClass:UILabel.class] || [NSStringFromClass(view.class) containsString:@"MarqueeLabel"]) SGRPlayerVanish(view);
        });
        connectFrom = glyph ? moveTo(arrangedAround(connect, host), glyph, CGPointMake(CGRectGetMidX(glyph.bounds), CGRectGetMidY(glyph.bounds)), host, round(width * (rtl ? 1 - connectX : connectX))) : -1;
    }

    UIView *queue = SGRFindByIdentifier(host, @"QueueButtonNowPlaying", &kQueueKey);
    CGFloat queueFrom = moveTo(arrangedAround(queue, host), queue, CGPointMake(CGRectGetMidX(queue.bounds), CGRectGetMidY(queue.bounds)), host, round(width * (rtl ? 1 - queueX : queueX)));

    lowerRow(host);
    if (!deviceBySave) {
        coverConnect(arrangedAround(connect, host), glyph);
        isolateConnectGlyph(connect, glyph, host, eeveePillView);
    }
    [host bringSubviewToFront:lyrics];

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"redesign player: footer lyrics at %.0f, connect %.0f (%@) to %.0f, queue %.0f to %.0f, Eevee pill %@ at %.0f..%.0f, share %@", lyrics.center.x,
              connectFrom, glyph ? @"glyph" : @"button", round(width * connectX), queueFrom, round(width * queueX), eeveePill ? @"yes" : @"no",
              CGRectGetMinX(eeveePillFrame), CGRectGetMaxX(eeveePillFrame), share ? @"gone" : @"not found");
    });
}
%end

// Spotify DJ is a player mode with units of its own. Its footer has the DJ button and Spotify's Connect,
// Share, and shared-by views, but no queue. Give it the normal footer's leading lyrics and, while the
// device picker is not in the title row, a glyph-only Connect; hide Share and the shared-by chip, and
// leave the DJ button at the trailing edge.
//
// Its view controller does not implement viewDidLayoutSubviews (testing the class's real method list is
// what showed why the first DJ redesign never ran), so watch its view's layout instead and also lay it
// out again when it first joins the player.
static void styleDJFooter(UIViewController *unit) {
    UIView *host = unit.viewIfLoaded;
    if (!host) return;
    sg_footerHost = host;
    CGFloat width = host.bounds.size.width;
    if (width <= 0) return;
    BOOL rtl = host.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    __block UIView *dj = nil;
    SGForEachView(host, ^(UIView *view) {
        if (dj) return;
        NSString *name = NSStringFromClass(view.class), *identifier = view.accessibilityIdentifier.lowercaseString;
        if ([name containsString:@"AIDJButton"] || [identifier containsString:@"dj"]) dj = view;
    });
    UIView *share = SGRFindByIdentifier(host, @"ShareButtonNowPlayingView", &kShareKey);
    UIView *shareItem = arrangedAround(share, host);
    // Share and the DJ button can share a row item; never put away the item that still holds the DJ button.
    if (!dj || ![dj isDescendantOfView:shareItem]) SGRPlayerVanish(shareItem);
    SGRPlayerVanish(share);

    UIView *trimmer = SGRFindByIdentifier(host, @"nowplaying-npv-media-trimmer-navigation-button", &kTrimmerKey);
    SGRPlayerVanish(trimmer);
    SGRPlayerVanish(arrangedAround(trimmer, host));
    UIView *sharedBy = SGRFindByIdentifier(host, @"Components.UI.SharedByChip", &kSharedByKey);
    SGRPlayerVanish(sharedBy);
    SGRPlayerVanish(arrangedAround(sharedBy, host));
    UIView *eeveePillView = footerEeveeLyricsPill(host);
    UIView *eeveePillItem = arrangedAround(eeveePillView, host) ?: eeveePillView;
    BOOL eeveePill = eeveePillView != nil;
    CGRect eeveePillFrame = eeveePillItem ? [eeveePillItem convertRect:eeveePillItem.bounds toView:host] : CGRectZero;
    CGFloat lyricX = eeveePill ? (width < 360 ? 0.07 : 0.09) : kLeading;
    BOOL deviceBySave = deviceGlyphVisible();
    UIView *connect = SGRFindByIdentifier(host, @"Components.ConnectButtonOutputSwitcher", &kConnectKey);
    UIView *glyph = nil;
    if (deviceBySave) {
        hideFooterConnect(host, eeveePillView);
    } else {
        restoreFooterConnect(host);
        CGFloat minConnect = width < 360 ? 0.23 : 0.17;
        CGFloat connectX = eeveePill ? MIN(kMiddle, MAX(minConnect, (CGRectGetMinX(eeveePillFrame) - 30) / width)) : kMiddle;
        [connect layoutIfNeeded];
        glyph = connectGlyphIn(connect);
        if (glyph) {
            moveTo(arrangedAround(connect, host), glyph,
                   CGPointMake(CGRectGetMidX(glyph.bounds), CGRectGetMidY(glyph.bounds)), host, round(width * (rtl ? 1 - connectX : connectX)));
            coverConnect(arrangedAround(connect, host), glyph);
        }
    }

    SGRGlyphButton *lyrics = lyricsGlyphIn(host);
    lyrics.bounds = CGRectMake(0, 0, 44, 44);
    lyrics.center = CGPointMake(round(width * (rtl ? 1 - lyricX : lyricX)), CGRectGetMidY(host.bounds));
    if (dj) [host bringSubviewToFront:dj];
    // The DJ button can carry a text label; that is the one label in the footer Connect's isolation
    // must not hide.
    if (!deviceBySave) {
        sg_footerKeepLabels = dj;
        isolateConnectGlyph(connect, glyph, host, eeveePillView);
        sg_footerKeepLabels = nil;
    }
    [host bringSubviewToFront:lyrics];
    SGRPlayerLyricsChanged();

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"redesign player: DJ footer keeps %@, Share hidden, Connect %@, lyrics at %.0f of %.0f, Eevee pill %@",
              dj ? @"its DJ button" : @"the DJ button (not found by name)", deviceBySave ? @"by the save button" : glyph ? @"glyph" : @"not found",
              lyrics.center.x, width, eeveePill ? @"yes" : @"no");
    });
}

%hook _TtC19Endless_DJMusicImpl27DJMFooterUnitViewController
- (void)loadView {
    %orig;
    UIViewController *unit = (UIViewController *)self;
    UIView *host = unit.viewIfLoaded;
    if (!host) return;
    __weak UIViewController *weakUnit = unit;
    SGRObserveLayout(host, ^(UIView *view) {
        UIViewController *strongUnit = weakUnit;
        if (strongUnit && strongUnit.viewIfLoaded == view) styleDJFooter(strongUnit);
    });
    // Style the view the lifecycle already built, then once more after the first layout. The async
    // pass catches a footer whose row is filled in after loadView.
    styleDJFooter(unit);
    dispatch_async(dispatch_get_main_queue(), ^{ if (weakUnit) styleDJFooter(weakUnit); });
}

- (void)didMoveToParentViewController:(UIViewController *)parent {
    %orig;
    UIViewController *unit = (UIViewController *)self;
    styleDJFooter(unit);
    dispatch_async(dispatch_get_main_queue(), ^{ styleDJFooter(unit); });
}
%end

%hook _TtC21NowPlaying_ScrollImpl27NPVBackgroundViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    sg_playerIsVisible = YES;
    updatePlayerIdleTimer();
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    sg_playerIsVisible = YES;
    updatePlayerIdleTimer();
}

- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    sg_playerIsVisible = NO;
    updatePlayerIdleTimer();
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC20NowPlaying_ModesImpl18FooterElementsUnit",
                       @"_TtC19Endless_DJMusicImpl27DJMFooterUnitViewController",
                       @"_TtC21NowPlaying_ScrollImpl27NPVBackgroundViewController"]);
    sg_footerStateWatcher = [SGRFooterStateWatcher new];
    SGAddPlayerStateObserver(sg_footerStateWatcher);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSNotificationName name in @[UIApplicationDidBecomeActiveNotification, NSUserDefaultsDidChangeNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            updatePlayerIdleTimer();
            if (name == UIApplicationDidBecomeActiveNotification) {
                refreshFooter();
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ refreshFooter(); });
            }
        }];
    }
}
