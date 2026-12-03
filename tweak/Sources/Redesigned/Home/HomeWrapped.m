#import <math.h>
#import <QuartzCore/QuartzCore.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Navigation/Wrapped.h"
#import "HomeWrapped.h"

NSString *const SGRKeyWrappedBannerDismissed = @"spotifyglass.redesign.home.wrappedBannerDismissed";

static const CGFloat kWrappedBannerHeight = 96;
static const CGFloat kWrappedBannerGap = 12;
static const CGFloat kWrappedBannerBelow = 16;
static const CGFloat kWrappedBannerRadius = 20;
// The header's title and avatar are gone after this much scrolling; the banner follows them.
static const CGFloat kWrappedFadeDistance = 48;

#pragma mark - the card

@interface SGRWrappedBanner : UIControl
@property (nonatomic, copy) void (^onTap)(void);
@end

@implementation SGRWrappedBanner {
    CAGradientLayer *_gradient;
    UIView *_plate;
    UIImageView *_glyph;
    UILabel *_title;
    UILabel *_subtitle;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = @"Spotify Wrapped. Your year in music. Tap to open it. Wrapped always stays in PwEevee settings.";
    self.clipsToBounds = YES;
    self.layer.cornerRadius = kWrappedBannerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1;
    self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;

    _gradient = [CAGradientLayer layer];
    _gradient.colors = @[(id)[UIColor colorWithRed:0.018 green:0.145 blue:0.080 alpha:1].CGColor,
                         (id)[UIColor colorWithRed:0.035 green:0.390 blue:0.205 alpha:1].CGColor];
    _gradient.locations = @[@0, @1];
    _gradient.startPoint = CGPointMake(0.05, 0);
    _gradient.endPoint = CGPointMake(0.95, 1);
    [self.layer insertSublayer:_gradient atIndex:0];

    _plate = [UIView new];
    _plate.userInteractionEnabled = NO;
    _plate.backgroundColor = [UIColor colorWithWhite:1 alpha:0.15];
    _plate.layer.cornerRadius = 22;
    _plate.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_plate];

    _glyph = [UIImageView new];
    _glyph.userInteractionEnabled = NO;
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = UIColor.whiteColor;
    _glyph.image = [UIImage systemImageNamed:@"sparkles" withConfiguration:
                    [UIImageSymbolConfiguration configurationWithPointSize:21 weight:UIImageSymbolWeightSemibold]];
    [_plate addSubview:_glyph];

    _title = [UILabel new];
    _title.text = @"Spotify Wrapped";
    _title.textColor = UIColor.whiteColor;
    _title.font = SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryLarge);
    _title.adjustsFontSizeToFitWidth = YES;
    _title.minimumScaleFactor = 0.8;
    _title.userInteractionEnabled = NO;
    [self addSubview:_title];

    _subtitle = [UILabel new];
    _subtitle.text = @"Your year in music. You can always find Wrapped in PwEevee settings.";
    _subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.82];
    _subtitle.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryLarge);
    _subtitle.numberOfLines = 2;
    _subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
    _subtitle.userInteractionEnabled = NO;
    [self addSubview:_subtitle];

    _chevron = [UIImageView new];
    _chevron.userInteractionEnabled = NO;
    _chevron.contentMode = UIViewContentModeCenter;
    _chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.62];
    _chevron.image = [UIImage systemImageNamed:@"chevron.right" withConfiguration:
                       [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
    [self addSubview:_chevron];

    for (UIView *part in @[_plate, _title, _subtitle, _chevron]) part.accessibilityElementsHidden = YES;
    [self addTarget:self action:@selector(activate) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _gradient.frame = self.bounds;
    CGFloat pad = 16, side = 44, gap = 12, chevron = 10;
    CGFloat middle = round((self.bounds.size.height - side) / 2);
    _plate.frame = CGRectMake(pad, middle, side, side);
    _glyph.frame = _plate.bounds;
    CGFloat textLeft = pad + side + gap;
    CGFloat textWidth = MAX(0, self.bounds.size.width - textLeft - pad - chevron - gap);
    CGFloat titleHeight = ceil(_title.font.lineHeight);
    _title.frame = CGRectMake(textLeft, 21, textWidth, titleHeight);
    CGFloat subtitleTop = CGRectGetMaxY(_title.frame) + 1;
    _subtitle.frame = CGRectMake(textLeft, subtitleTop, textWidth, MAX(0, self.bounds.size.height - subtitleTop - 15));
    _chevron.frame = CGRectMake(self.bounds.size.width - pad - chevron, round((self.bounds.size.height - 20) / 2), chevron, 20);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.82 : 1;
    self.transform = highlighted ? CGAffineTransformMakeScale(0.99, 0.99) : CGAffineTransformIdentity;
}

- (void)activate {
    if (self.enabled && self.onTap) self.onTap();
}

@end

#pragma mark - where it sits

static __weak UIViewController *sg_controller;
static __weak UIView *sg_page;
static __weak UIView *sg_header;
static __weak UIScrollView *sg_list;
static __weak UIScrollView *sg_preferredList;
static __weak SGRWrappedBanner *sg_banner;
static BOOL sg_baseSet, sg_retryScheduled, sg_settingInset;
static UIEdgeInsets sg_baseInset;
static CGFloat sg_baseTop, sg_progress;
static NSUInteger sg_retries, sg_generation;

static CGFloat bannerSpace(void) {
    return kWrappedBannerHeight + kWrappedBannerGap + kWrappedBannerBelow;
}

// The page's own list is the outer collection view; the shelves are collections inside it.
static UIScrollView *mainList(UIView *root) {
    __block UIScrollView *found = nil;
    SGForEachView(root, ^(UIView *view) {
        if (![view isKindOfClass:UICollectionView.class] || view.bounds.size.height < 300) return;
        for (UIView *parent = view.superview; parent && parent != root; parent = parent.superview) {
            if ([parent isKindOfClass:UICollectionView.class]) return;
        }
        if (!found || view.bounds.size.height > found.bounds.size.height) found = (UIScrollView *)view;
    });
    return found;
}

// Changing the top inset at the top of the page must move the content with it, or the first cell
// stays where it was and the banner covers it. Anywhere else in the page the content keeps still.
static void setTopInset(UIScrollView *list, CGFloat top) {
    CGFloat old = list.contentInset.top;
    if (sg_settingInset || fabs(old - top) < 0.5) return;
    sg_settingInset = YES;
    // UIScrollView rests at -adjustedContentInset.top, not -contentInset.top. A safe area adds
    // to the adjusted inset, so adding only the content inset would leave the page short of rest.
    CGFloat oldAdjusted = list.adjustedContentInset.top;
    CGFloat safe = MAX(0, oldAdjusted - old);
    BOOL atTop = list.contentOffset.y <= -oldAdjusted + 1;
    UIEdgeInsets inset = list.contentInset;
    inset.top = top;
    list.contentInset = inset;
    if (atTop) list.contentOffset = CGPointMake(list.contentOffset.x, -(top + safe));
    sg_settingInset = NO;
}

static void restoreInset(void) {
    UIScrollView *list = sg_list;
    if (!list || !sg_baseSet) return;
    // Spotify can replace the inset between attachment and dismissal; anything larger than the
    // page's own inset is the banner's space and must go.
    if (list.contentInset.top > sg_baseTop + 0.5) setTopInset(list, sg_baseTop);
}

static void applyInset(void) {
    UIScrollView *list = sg_list;
    if (!list || !sg_baseSet) return;
    setTopInset(list, sg_baseTop + bannerSpace());
}

static void forget(void) {
    if (sg_banner) {
        [sg_banner removeFromSuperview];
        restoreInset();
    }
    sg_banner = nil;
    sg_controller = nil;
    sg_generation++;
    sg_page = nil;
    sg_header = nil;
    sg_list = nil;
    sg_baseSet = NO;
    sg_baseTop = 0;
    sg_progress = 0;
}

static void dismiss(SGRWrappedBanner *banner) {
    if (!banner || !banner.enabled) return;
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGRKeyWrappedBannerDismissed];
    banner.enabled = NO;
    banner.userInteractionEnabled = NO;
    sg_banner = nil;
    SGRAnimate(SGRMotionExit, ^{
        banner.alpha = 0;
        banner.transform = CGAffineTransformMakeScale(0.97, 0.97);
    }, ^(BOOL finished) {
        [banner removeFromSuperview];
        restoreInset();
        SGRunSpotifyWrapped();
    });
}

static void retryAttach(UIViewController *page, UIView *header) {
    if (sg_retryScheduled || sg_retries >= 3 || !page) return;
    sg_retryScheduled = YES;
    sg_retries++;
    NSUInteger generation = sg_generation;
    __weak UIViewController *weakPage = page;
    __weak UIView *weakHeader = header;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        sg_retryScheduled = NO;
        if (generation != sg_generation) return;
        UIViewController *livePage = weakPage;
        UIView *liveHeader = weakHeader;
        if (livePage && liveHeader) SGRHomeWrappedBannerAttach(livePage, liveHeader);
    });
}

static void applyProgress(void) {
    SGRWrappedBanner *banner = sg_banner;
    if (!banner) return;
    CGFloat alpha = MAX(0, MIN(1, 1 - sg_progress));
    banner.alpha = alpha;
    banner.hidden = alpha <= 0.01;
    banner.userInteractionEnabled = alpha > 0.9;
    banner.accessibilityElementsHidden = alpha < 0.1;
}

BOOL SGRHomeWrappedBannerDismissed(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:SGRKeyWrappedBannerDismissed];
}

void SGRHomeWrappedBannerAttach(UIViewController *page, UIView *header) {
    if (!SGRedesignedUI()) return;
    if (SGRHomeWrappedBannerDismissed()) {
        if (sg_banner) {
            [sg_banner removeFromSuperview];
            sg_banner = nil;
            restoreInset();
        }
        return;
    }
    UIView *root = page.viewIfLoaded;
    if (!root) return;
    if (sg_controller != page) {
        forget();
        sg_controller = page;
        sg_retries = 0;
    }
    sg_page = root;
    if (!header || header.bounds.size.height < 1) {
        retryAttach(page, header);
        return;
    }
    sg_header = header;

    UIScrollView *list = sg_preferredList;
    if (!list || ![list isDescendantOfView:root]) list = mainList(root);
    if (!list) {
        retryAttach(page, header);
        return;
    }
    if (sg_list != list) {
        if (sg_list) restoreInset();
        sg_list = list;
        sg_baseSet = NO;
    }
    sg_retries = 0;
    CGRect headerFrame = [header convertRect:header.bounds toView:root];
    if (!sg_baseSet) {
        sg_baseInset = list.contentInset;
        sg_baseSet = YES;
    }
    // A full-screen list under the header already reserves the header's height; one placed below
    // the header does not. The two layouts need different starting insets. Recompute this on every
    // pass so a header-height change does not leave a permanent gap.
    sg_baseTop = sg_baseInset.top;
    CGRect listFrame = [list convertRect:list.bounds toView:root];
    if (CGRectGetMinY(listFrame) < CGRectGetMaxY(headerFrame) - 1) {
        sg_baseTop = MAX(sg_baseTop, CGRectGetMaxY(headerFrame));
    }

    if (!sg_banner) {
        SGRWrappedBanner *banner = [[SGRWrappedBanner alloc] initWithFrame:CGRectZero];
        __weak SGRWrappedBanner *weakBanner = banner;
        banner.onTap = ^{ dismiss(weakBanner); };
        sg_banner = banner;
        [root addSubview:banner];
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"redesign home: Wrapped banner under the header"); });
    }

    SGRWrappedBanner *banner = sg_banner;
    CGFloat width = MAX(0, root.bounds.size.width - 2 * SGRSideMargin);
    if (width < 1) {
        retryAttach(page, header);
        return;
    }
    banner.frame = CGRectMake(SGRSideMargin, CGRectGetMaxY(headerFrame) + kWrappedBannerGap, width, kWrappedBannerHeight);
    applyInset();
    // A page can come back already scrolled; do not put the banner over its content.
    sg_progress = MAX(0, MIN(1, (list.contentOffset.y + list.adjustedContentInset.top) / kWrappedFadeDistance));
    applyProgress();
}

void SGRHomeWrappedBannerAttachFromList(UIScrollView *list, UIView *header) {
    if (!list) return;
    UIViewController *page = nil;
    for (UIResponder *responder = list; responder && !page; responder = responder.nextResponder) {
        if ([responder isKindOfClass:UIViewController.class]) page = (UIViewController *)responder;
    }
    if (!page) page = sg_controller;
    if (!page) return;
    sg_preferredList = list;
    SGRHomeWrappedBannerAttach(page, header);
    sg_preferredList = nil;
}

void SGRHomeWrappedBannerProgress(CGFloat progress) {
    sg_progress = MAX(0, MIN(1, progress));
    applyProgress();
}
