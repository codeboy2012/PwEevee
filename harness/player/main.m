// A mock of Spotify's full screen player under its own class names and accessibility identifiers, built
// from trees/clean/player/01.txt, so Redesigned/Player's lyrics state can be laid out, animated and
// looked at on the Mac. Tapping the lyrics glyph in the footer works exactly as it does on the phone;
// the harness also toggles it once by itself so a screenshot catches each state.
//
// HARNESS_SCENARIO (simctl launch passes it as SIMCTL_CHILD_HARNESS_SCENARIO) picks what it does:
//     lyrics   (default) the lyrics opened at 2 s, closed at 6, opened again at 10
//     look     one track playing, a second one from another album at 8 s, nothing opened
//     scroll   the list moved up and down in code; the log says whether it stayed at its top
//     artwork  issue #58: tracks change while the covers on screen and the picture server lag behind,
//              checked by colour at the end of each step; the log says PASS or FAIL
// HARNESS_VOLUME=0 leaves out the volume row the phone has (trees/clean/player/01.txt has none).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Shared/Lyrics/Lyrics.h"
#import "Redesigned/Player/Player.h"
#import "Redesigned/Kit/SGRGlyph.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Redesigned/Kit/SGRBridges.h"
#import "Redesigned/Kit/SGRField.h"

void SGRHarnessPlayFrom(NSInteger ms);
void SGRHarnessSetTrack(NSString *uri, NSString *imageURI, BOOL paused);

static UIView *findClass(UIView *root, Class cls) {
    if ([root isKindOfClass:cls]) return root;
    for (UIView *sub in root.subviews) {
        UIView *found = findClass(sub, cls);
        if (found) return found;
    }
    return nil;
}

static UIView *sg_layers;
static UIView *sg_mockCell;
static NSString *scenario(void) {
    const char *value = getenv("HARNESS_SCENARIO");
    return value ? @(value) : @"lyrics";
}

#pragma mark - the picture server

// i.scdn.co as the harness wants it: each picture by the last 24 digits of its id, served after a delay
// of its own, or failed as if the phone were offline.
@interface SGRHarnessPicture : NSObject
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) NSTimeInterval delay;
@property (nonatomic) BOOL fails;
@end
@implementation SGRHarnessPicture
@end

static NSMutableDictionary<NSString *, SGRHarnessPicture *> *sg_pictures;
static NSUInteger sg_served;

static void serve(NSString *imageURI, UIImage *image, NSTimeInterval delay, BOOL fails) {
    if (!sg_pictures) sg_pictures = [NSMutableDictionary dictionary];
    SGRHarnessPicture *picture = [SGRHarnessPicture new];
    picture.image = image;
    picture.delay = delay;
    picture.fails = fails;
    sg_pictures[[imageURI substringFromIndex:imageURI.length - 24]] = picture;
}

@interface SGRHarnessPictureServer : NSURLProtocol
@end

@implementation SGRHarnessPictureServer {
    BOOL _stopped;
}

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    return [request.URL.host isEqualToString:@"i.scdn.co"];
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return request;
}

- (void)startLoading {
    NSString *name = self.request.URL.lastPathComponent;
    SGRHarnessPicture *picture = name.length >= 24 ? sg_pictures[[name substringFromIndex:name.length - 24]] : nil;
    NSThread *thread = NSThread.currentThread;
    NSLog(@"[harness] picture server: %@ asked for, %@", name, picture ? (picture.fails ? @"will fail" : [NSString stringWithFormat:@"answers in %.1f s", picture.delay]) : @"unknown");
    NSData *data = picture.fails ? nil : UIImagePNGRepresentation(picture.image);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(picture.delay * NSEC_PER_SEC)), dispatch_get_global_queue(0, 0), ^{
        [self performSelector:@selector(answer:) onThread:thread withObject:data waitUntilDone:NO];
    });
}

- (void)answer:(NSData *)data {
    if (_stopped) return;
    if (!data) {
        [self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil]];
        return;
    }
    sg_served++;
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"
                                                            headerFields:@{@"Content-Type": @"image/png"}];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:data];
    [self.client URLProtocolDidFinishLoading:self];
}

- (void)stopLoading {
    _stopped = YES;
}

@end

// Every session the mod makes is handed the server first.
@implementation NSURLSessionConfiguration (SGRHarness)
+ (NSURLSessionConfiguration *)sgr_harnessDefault {
    NSURLSessionConfiguration *configuration = [self sgr_harnessDefault];
    configuration.protocolClasses = [@[SGRHarnessPictureServer.class] arrayByAddingObjectsFromArray:configuration.protocolClasses ?: @[]];
    return configuration;
}
@end

#pragma mark - pictures

static UIImage *solid(UIColor *color) {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(300, 300) format:format] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [color setFill];
        UIRectFill(CGRectMake(0, 0, 300, 300));
    }];
}

// The colour a picture is, by the pixel in its middle, named the way the checks name them.
static NSString *colorName(UIImage *image) {
    if (!image.CGImage) return @"none";
    uint8_t px[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(px, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGFloat w = CGImageGetWidth(image.CGImage), h = CGImageGetHeight(image.CGImage);
    CGContextDrawImage(context, CGRectMake(-w / 2, -h / 2, w, h), image.CGImage);
    CGContextRelease(context);
    int r = px[0] > 128, g = px[1] > 128, b = px[2] > 128;
    NSArray *names = @[@"black", @"blue", @"green", @"cyan", @"red", @"magenta", @"yellow", @"white"];
    return names[r << 2 | g << 1 | b];
}

#pragma mark - Spotify's classes, by name

@interface _TtC19NowPlaying_ViewImpl24NowPlayingViewController : UIViewController @end
@implementation _TtC19NowPlaying_ViewImpl24NowPlayingViewController @end

@interface _TtC20NowPlaying_ModesImpl23InformationElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl23InformationElementsUnit @end

@interface _TtC20NowPlaying_ModesImpl19DurationElementUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl19DurationElementUnit @end

@interface _TtC20NowPlaying_ModesImpl20FloatingElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl20FloatingElementsUnit @end

@interface _TtC20NowPlaying_ModesImpl28PlaybackControlsElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl28PlaybackControlsElementsUnit @end

// Spotify's play button: the unit's tree is PlayButtonView > UIButton > the disc, and the redesign
// puts its glyph in the button over the disc. The real class is needed so the source's own hook and
// the glyph's lookup by accessibility identifier are the ones under test.
@interface _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView : UIView @end
@implementation _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView
- (void)layoutSubviews { [super layoutSubviews]; }
- (void)uiButtonTapped {}
@end

static UIView *sg_mockPlay;
static UIView *sg_mockConnect;
static UIView *sg_mockSave;
static UIView *sg_mockConnectGlyph;
static UIButton *sg_mockEeveePill;
static BOOL sg_checkedEeveePill;
static UIButton *sg_mockConnectAction;
static UILabel *sg_mockConnectLabel;
static NSUInteger sg_wrapperTaps, sg_primaryTaps;
static UIView *mockPlayButton(UIView *parent, CGRect frame) {
    _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView *play =
        [[_TtC28EncoreConsumerMobile_BaseKit14PlayButtonView alloc] initWithFrame:frame];
    play.accessibilityIdentifier = @"SPTNowPlayingPlayButton";
    UIButton *button = [[UIButton alloc] initWithFrame:play.bounds];
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UIImageView *disc = [[UIImageView alloc] initWithFrame:button.bounds];
    disc.backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
    disc.layer.cornerRadius = MIN(button.bounds.size.width, button.bounds.size.height) / 2;
    [button addSubview:disc];
    [play addSubview:button];
    [parent addSubview:play];
    sg_mockPlay = play;
    return play;
}

@interface _TtC20NowPlaying_ModesImpl18FooterElementsUnit : UIViewController @end
@implementation _TtC20NowPlaying_ModesImpl18FooterElementsUnit @end

@interface _TtC21NowPlaying_ScrollImpl23NPVScrollViewController : UIViewController <UIScrollViewDelegate> @end

// Spotify DJ's units are a separate set of UIKit controllers. They are made here only when the dj
// scenario runs; the redesign must style their head, footer, information and duration like the normal
// player without taking the DJ button away.
@interface _TtC19Endless_DJMusicImpl25DJMHeadUnitViewController : UIViewController @end
@implementation _TtC19Endless_DJMusicImpl25DJMHeadUnitViewController @end
@interface _TtC19Endless_DJMusicImpl27DJMFooterUnitViewController : UIViewController @end
@implementation _TtC19Endless_DJMusicImpl27DJMFooterUnitViewController @end
@interface _TtC19Endless_DJMusicImpl32DJMInformationUnitViewController : UIViewController @end
@implementation _TtC19Endless_DJMusicImpl32DJMInformationUnitViewController @end
@interface _TtC19Endless_DJMusicImpl23DJMDurationElementsUnit : UIViewController @end
@implementation _TtC19Endless_DJMusicImpl23DJMDurationElementsUnit @end
@interface _TtC19Endless_DJMusicImpl19DJMContentLayerCell : UICollectionViewCell @end
@implementation _TtC19Endless_DJMusicImpl19DJMContentLayerCell @end
@interface AIDJButton : UIView @end
@implementation AIDJButton @end

// The DJ controllers have no viewDidLayoutSubviews. Drive the lifecycle the tweak actually hooks:
// the head appears, then its view lays out; the footer is moved into its parent after its view exists.
static void driveDJHead(UIViewController *unit) {
    [unit loadViewIfNeeded];
    [unit viewWillAppear:NO];
    [unit.view setNeedsLayout];
    [unit.view layoutIfNeeded];
}

static void driveDJFooter(UIViewController *unit) {
    [unit didMoveToParentViewController:nil];
    [unit.view setNeedsLayout];
    [unit.view layoutIfNeeded];
}

// The older player head that the DJ head can use. Its buttons are UIButton subclasses and carry their
// icon themselves, unlike PlayButtonView > UIButton > disc.
@interface SPTNowPlayingButton : UIButton
@property (nonatomic, weak) UIView *legacyIcon;
- (void)applyIcon;
@end
@implementation SPTNowPlayingButton
- (void)applyIcon { self.legacyIcon.alpha = 1; }
@end
@interface SPTNowPlayingPreviousTrackButton : SPTNowPlayingButton @end
@implementation SPTNowPlayingPreviousTrackButton @end
@interface SPTNowPlayingNextTrackButton : SPTNowPlayingButton @end
@implementation SPTNowPlayingNextTrackButton @end
@interface SPTNowPlayingPlayButton : SPTNowPlayingButton @end
@implementation SPTNowPlayingPlayButton @end
@interface SPTNowPlayingPlayButtonV2 : SPTNowPlayingPlayButton @end
@implementation SPTNowPlayingPlayButtonV2 @end
@interface SPTNowPlayingHeadUnitView : UIView @end
@implementation SPTNowPlayingHeadUnitView @end
@implementation _TtC21NowPlaying_ScrollImpl23NPVScrollViewController
- (void)scrollViewDidScroll:(UIScrollView *)list {}
@end

@interface _TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView : UICollectionView @end
@implementation _TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView @end

// The pager as some Spotify builds have it: a plain scroll view under the same kind of name, not a
// collection view. HARNESS_PLAIN_PAGER builds the player with this one.
@interface _TtC35NowPlaying_ContentLayerPlatformImpl29AccessibleCollectionViewPlain : UIScrollView @end
@implementation _TtC35NowPlaying_ContentLayerPlatformImpl29AccessibleCollectionViewPlain @end

@interface _TtC28NowPlaying_ContentLayersImpl16CoverArtCellImpl : UICollectionViewCell @end
@implementation _TtC28NowPlaying_ContentLayersImpl16CoverArtCellImpl @end

@interface _TtC21NowPlaying_ScrollImpl27NPVBackgroundViewController : UIViewController @end
@implementation _TtC21NowPlaying_ScrollImpl27NPVBackgroundViewController @end

@interface _TtC18NowPlaying_BarImpl27NowPlayingBarViewController : UIViewController @end
@implementation _TtC18NowPlaying_BarImpl27NowPlayingBarViewController @end

@interface _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView : UIView
- (void)handleTap;
@end
@implementation _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView
- (void)handleTap {}
@end

@interface _TtC22Lyrics_NPVContainerKit19LyricsContainerView : UIView @end
@implementation _TtC22Lyrics_NPVContainerKit19LyricsContainerView @end

@interface MockEncoreButton : UIControl @end
@implementation MockEncoreButton @end

// Some Spotify skip buttons draw their icon rather than holding a UIImageView. The redesign must hide
// that too, not only Encore/UIImageView art (issue #14).
@interface StockSkipView : UIView @end
@implementation StockSkipView
- (void)drawRect:(CGRect)rect { [UIColor.redColor setFill]; UIRectFill(rect); }
@end

@interface StockSkipArtView : UIView @end
@implementation StockSkipArtView
- (void)drawRect:(CGRect)rect {
    [UIColor.whiteColor setFill];
    UIRectFill(CGRectMake(8, 8, 8, 32));
    UIRectFill(CGRectMake(16, 12, 24, 24));
}
@end

static NSUInteger sg_connectTaps, sg_connectSiblingTaps;
@interface MockConnectControl : UIControl @end
@implementation MockConnectControl
- (void)sgr_tapped { sg_connectTaps++; }
@end

#pragma mark - building the tree

static UIView *box(UIView *parent, Class cls, CGRect frame, NSString *identifier) {
    UIView *view = [[cls alloc] initWithFrame:frame];
    view.accessibilityIdentifier = identifier;
    [parent addSubview:view];
    return view;
}

static UILabel *marquee(UIView *parent, CGRect frame, NSString *text, CGFloat size, UIColor *color, NSString *identifier) {
    UIView *clip = box(parent, UIView.class, frame, identifier);
    clip.clipsToBounds = YES;
    UILabel *inner = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 900, frame.size.height)];
    inner.text = text;
    inner.font = [UIFont systemFontOfSize:size weight:UIFontWeightBold];
    inner.textColor = color;
    [inner sizeToFit];
    [clip addSubview:inner];
    return inner;
}

static UIView *glyphButton(UIView *parent, CGRect frame, NSString *symbol, NSString *identifier) {
    UIView *button = box(parent, MockEncoreButton.class, frame, identifier);
    UIImageView *glyph = [[UIImageView alloc] initWithFrame:CGRectInset(button.bounds, 10, 10)];
    glyph.image = [UIImage systemImageNamed:symbol];
    glyph.contentMode = UIViewContentModeScaleAspectFit;
    glyph.tintColor = UIColor.whiteColor;
    [button addSubview:glyph];
    return button;
}

static UIImage *artwork(void) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(354, 354)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat components[] = {0.11, 0.06, 0.35, 1, 0.83, 0.15, 0.62, 1};
        CGGradientRef gradient = CGGradientCreateWithColorComponents(space, components, NULL, 2);
        CGContextDrawLinearGradient(ctx.CGContext, gradient, CGPointZero, CGPointMake(354, 354), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        [[UIColor colorWithWhite:1 alpha:0.9] set];
        [@"LOOSE\nCANON" drawAtPoint:CGPointMake(28, 28) withAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:44 weight:UIFontWeightHeavy],
            NSForegroundColorAttributeName: [UIColor colorWithRed:1 green:0.92 blue:0.2 alpha:1],
        }];
    }];
}

// A second album, busier: a warm sky over teal water with a sun in it, for the track change.
static UIImage *secondArtwork(void) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(354, 354)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat sky[] = {0.98, 0.55, 0.20, 1, 0.85, 0.22, 0.30, 1};
        CGGradientRef gradient = CGGradientCreateWithColorComponents(space, sky, NULL, 2);
        CGContextDrawLinearGradient(c, gradient, CGPointZero, CGPointMake(0, 200), 0);
        CGGradientRelease(gradient);
        CGFloat sea[] = {0.05, 0.45, 0.50, 1, 0.02, 0.12, 0.22, 1};
        gradient = CGGradientCreateWithColorComponents(space, sea, NULL, 2);
        CGContextSaveGState(c);
        CGContextClipToRect(c, CGRectMake(0, 200, 354, 154));
        CGContextDrawLinearGradient(c, gradient, CGPointMake(0, 200), CGPointMake(0, 354), 0);
        CGContextRestoreGState(c);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        [[UIColor colorWithRed:1 green:0.9 blue:0.55 alpha:1] setFill];
        CGContextFillEllipseInRect(c, CGRectMake(210, 110, 90, 90));
        [@"LOW\nTIDE" drawAtPoint:CGPointMake(26, 230) withAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:40 weight:UIFontWeightHeavy],
            NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.9],
        }];
    }];
}

// A song with words timed inside each line, the shape SGRKaraokeView draws.
static void loadLyrics(void) {
    NSArray<NSString *> *texts = @[
        @"Who got the 808 under the 809",
        @"Making everybody jump?",
        @"Easy, I'm motivated",
        @"I got the feeling this is overrated",
        @"Give me the respect or give me nothing",
        @"Running up the hill with a heavy load",
        @"Tell them that the kid never folded",
        @"Every single verse was a promise kept",
        @"Nobody was there when it started",
        @"Now everybody wanna say they knew",
    ];
    NSMutableArray<SGKaraokeLine *> *lines = [NSMutableArray array];
    NSInteger at = 0;
    for (NSString *text in texts) {
        NSArray<NSString *> *words = [text componentsSeparatedByString:@" "];
        NSMutableArray<SGKaraokeWord *> *built = [NSMutableArray array];
        NSInteger cursor = at;
        for (NSString *word in words) {
            SGKaraokeWord *w = [SGKaraokeWord new];
            w.text = word;
            w.start = cursor;
            cursor += 260 + word.length * 40;
            w.end = cursor;
            [built addObject:w];
        }
        SGKaraokeLine *line = [SGKaraokeLine new];
        line.words = built;
        line.start = at;
        line.end = cursor;
        [lines addObject:line];
        at = cursor + 400;
    }
    SGKaraokeKeepLines(@"harness", lines);
}

#pragma mark - the harness

@interface SGRHarnessDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation SGRHarnessDelegate {
    NSArray<UIViewController *> *_units;
    UIImageView *_cover, *_barCover;
    UIViewController *_bar;
    UIScrollView *_covers;
    UIScrollView *_list;
    NSUInteger _failures, _checks;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    loadLyrics();
    SGRHarnessPlayFrom(2400);
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = [UIColor colorWithRed:0.09 green:0.07 blue:0.17 alpha:1];
    self.window.rootViewController = root;

    CGFloat W = root.view.bounds.size.width, H = root.view.bounds.size.height;
    // The player's own numbers are the tree's 402x874; the simulator's screen is whatever it is, so the
    // rows are placed as shares of it, the way Spotify's layout puts them.
    CGFloat headerTop = 62, headerHeight = 48;
    CGFloat bandTop = headerTop + headerHeight;
    const char *volumeEnv = getenv("HARNESS_VOLUME");
    BOOL hasVolume = !(volumeEnv && volumeEnv[0] == '0');
    CGFloat bottomHeight = 236 + (hasVolume ? 44 : 0);   // the tree's rows plus a volume row, as the phone has it
    CGFloat bottomTop = H - bottomHeight - 61.33;
    CGFloat bandHeight = bottomTop - bandTop;
    CGFloat coverSide = MIN(354, W - 48);

    // NPVScrollViewController: the list the player is the header of.
    UIView *page = box(root.view, UIView.class, root.view.bounds, nil);
    UIScrollView *list = [[UIScrollView alloc] initWithFrame:page.bounds];
    list.accessibilityIdentifier = @"scrolling_npv_collection_view_accessibility_identifier";
    list.contentSize = CGSizeMake(W, H + 326);       // the player and a card's worth of cards under it
    [page addSubview:list];
    UIViewController *scrollUnit = [_TtC21NowPlaying_ScrollImpl23NPVScrollViewController new];
    scrollUnit.view = page;
    list.delegate = (id<UIScrollViewDelegate>)scrollUnit;
    _list = list;

    // NPVBackgroundViewController's plane, the field's home (trees/clean/player/01.txt:449), under the player.
    UIView *plane = box(list, UIView.class, CGRectMake(0, 0, W, H), nil);
    plane.backgroundColor = [UIColor colorWithRed:0.3 green:0.1 blue:0.3 alpha:1];
    UIViewController *background = [_TtC21NowPlaying_ScrollImpl27NPVBackgroundViewController new];
    background.view = plane;

    UIView *host = box(list, UIView.class, CGRectMake(0, 0, W, H), @"SPTNowPlayingView");

    // the content layers: the sideways list of covers
    UIView *layers = box(host, UIView.class, host.bounds, nil);
    sg_layers = layers;
    UICollectionViewFlowLayout *flow = [UICollectionViewFlowLayout new];
    UIScrollView *covers = getenv("HARNESS_PLAIN_PAGER")
        ? (UIScrollView *)[_TtC35NowPlaying_ContentLayerPlatformImpl29AccessibleCollectionViewPlain new]
        : (UIScrollView *)[[_TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView alloc]
                                initWithFrame:layers.bounds collectionViewLayout:flow];
    covers.accessibilityIdentifier = @"nowplaying-contentlayer-collectionview";
    covers.backgroundColor = UIColor.clearColor;
    [layers addSubview:covers];
    UIView *cell = box(covers, _TtC28NowPlaying_ContentLayersImpl16CoverArtCellImpl.class, covers.bounds, @"nowplaying-contentlayer-cell-0");
    sg_mockCell = cell;
    UIView *band = box(cell, UIView.class, CGRectMake(0, bandTop, W, bandHeight), nil);
    UIView *inner = box(band, UIView.class, CGRectMake(24, 8, W - 48, bandHeight - 16), nil);
    UIView *tilt = box(inner, _TtC35CreativeWorkCommons_CoverArtTiltKit16CoverArtTiltView.class,
                       CGRectMake(0, round((inner.bounds.size.height - coverSide) / 2), coverSide, coverSide), nil);
    tilt.accessibilityLabel = @"Inspect cover art";
    // The Encore.ImageView holding the picture (01.txt:40), which PlayerField.x reads the cover from.
    UIView *coverElement = box(tilt, UIView.class, tilt.bounds, @"Encore.ImageView");
    UIImage *picture = artwork();
    UIImageView *cover = [[UIImageView alloc] initWithFrame:coverElement.bounds];
    cover.image = picture;
    _cover = cover;
    cover.contentMode = UIViewContentModeScaleAspectFill;
    [coverElement addSubview:cover];
    box(inner, _TtC22Lyrics_NPVContainerKit19LyricsContainerView.class, CGRectMake(0, inner.bounds.size.height, coverSide, 0), nil);

    // the header row
    UIView *header = box(host, UIStackView.class, CGRectMake(0, headerTop, W, headerHeight), nil);
    glyphButton(header, CGRectMake(12, 0, 48, 48), @"chevron.down", @"now-playing-minimize-button");
    glyphButton(header, CGRectMake(W - 60, 0, 48, 48), @"ellipsis", @"Context menu");

    // the bottom stack: information, duration, controls, volume, footer
    UIView *bottom = box(host, UIStackView.class, CGRectMake(0, bottomTop, W, bottomHeight), @"npv.bottomStackView");

    UIView *floatingView = box(bottom, UIView.class, CGRectMake(0, -32, W, 32), nil);
    UIView *chip = box(floatingView, UIView.class, CGRectMake(24, 0, 148, 32), nil);
    chip.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    chip.layer.cornerRadius = 16;
    UILabel *chipLabel = [[UILabel alloc] initWithFrame:chip.bounds];
    chipLabel.text = @"  \u25B6  Switch to video";
    chipLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    chipLabel.textColor = UIColor.whiteColor;
    [chip addSubview:chipLabel];

    UIView *infoView = box(bottom, UIView.class, CGRectMake(0, 0, W, 64), nil);
    UIView *infoRow = box(infoView, UIStackView.class, CGRectMake(12, 8, W - 24, 48), nil);
    UIView *infoInner = box(infoRow, UIStackView.class, infoRow.bounds, nil);
    box(infoInner, UIView.class, CGRectMake(0, 24, 0, 0), nil);          // Spotify's own mini cover, unused
    box(infoInner, UIView.class, CGRectMake(0, 24, 12, 0), nil);         // the spacer after it
    CGFloat titleWidth = infoInner.bounds.size.width - 12 - 60;
    UIView *titleElement = box(infoInner, UIView.class, CGRectMake(12, 2.33, titleWidth, 43.33), nil);
    UIView *titleContainer = box(titleElement, UIView.class, titleElement.bounds, nil);
    marquee(titleContainer, CGRectMake(0, 0, titleWidth, 25.33), @"We Are The People - southstar Remix (Extended)", 21,
            UIColor.whiteColor, @"now-playing-title-label");
    marquee(titleContainer, CGRectMake(0, 25.33, titleWidth, 18), @"Canon", 13,
            [UIColor colorWithWhite:1 alpha:0.7], @"now-playing-subtitle-label");
    sg_mockSave = glyphButton(infoInner, CGRectMake(infoInner.bounds.size.width - 48, 0, 48, 48), @"star", @"Components.UI.AddToButton");

    UIView *durationView = box(bottom, UIView.class, CGRectMake(0, 64, W, 40), nil);
    UIView *track = box(durationView, UIView.class, CGRectMake(24, 8, W - 48, 6), nil);
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.3];
    track.layer.cornerRadius = 3;
    UIView *played = box(track, UIView.class, CGRectMake(0, 0, (W - 48) * 0.22, 6), nil);
    played.backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
    played.layer.cornerRadius = 3;

    UIView *controls = box(bottom, UIView.class, CGRectMake(0, 104, W, 88), nil);
    glyphButton(controls, CGRectMake(W / 2 - 130, 20, 48, 48), @"backward.fill", nil);
    mockPlayButton(controls, CGRectMake(W / 2 - 24, 14, 48, 60));
    glyphButton(controls, CGRectMake(W / 2 + 82, 20, 48, 48), @"forward.fill", nil);

    if (hasVolume) {
        UIView *volume = box(bottom, UIView.class, CGRectMake(0, 192, W, 44), nil);
        UIView *volumeTrack = box(volume, UIView.class, CGRectMake(44, 19, W - 88, 6), nil);
        volumeTrack.backgroundColor = [UIColor colorWithWhite:1 alpha:0.3];
        volumeTrack.layer.cornerRadius = 3;
    }

    UIView *footerView = box(bottom, UIView.class, CGRectMake(0, hasVolume ? 236 : 192, W, 44), nil);
    UIView *footerRow = box(footerView, UIStackView.class, CGRectMake(12, 0, W - 24, 44), nil);
    MockConnectControl *connect = (MockConnectControl *)box(footerRow, MockConnectControl.class, CGRectMake(0, 4, 153.67, 36), nil);
    [connect addTarget:connect action:@selector(sgr_tapped) forControlEvents:UIControlEventTouchUpInside];
    connect.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    connect.layer.cornerRadius = 18;
    UIView *connectHolder = box(connect, UIView.class, connect.bounds, @"Components.ConnectButtonOutputSwitcher");
    UIImageView *connectGlyph = [[UIImageView alloc] initWithFrame:CGRectMake(0, 8, 19, 19)];
    connectGlyph.image = [UIImage systemImageNamed:@"airpods.pro"];
    connectGlyph.tintColor = UIColor.whiteColor;
    [connectHolder addSubview:connectGlyph];
    // A real Connect build can keep the tap target beside the glyph; it must stay hittable after the
    // label and pill around the glyph are isolated.
    UIButton *connectAction = [UIButton buttonWithType:UIButtonTypeCustom];
    connectAction.frame = connectGlyph.frame;
    [connectAction addTarget:self action:@selector(connectActionTapped) forControlEvents:UIControlEventTouchUpInside];
    [connectHolder addSubview:connectAction];
    // Issue #15's Connect pill: the device name is a label in the same wide control as the glyph. It must
    // be gone after the footer lays out, even when Spotify recreates it later.
    UILabel *connectLabel = [[UILabel alloc] initWithFrame:CGRectMake(27, 8, 120, 20)];
    connectLabel.text = @"カスタムプレビュー";
    connectLabel.font = [UIFont systemFontOfSize:13];
    connectLabel.textColor = UIColor.whiteColor;
    connectLabel.accessibilityIdentifier = @"ConnectDeviceName";
    [connectHolder addSubview:connectLabel];
    sg_mockConnect = connect;
    sg_mockConnectGlyph = connectGlyph;
    sg_mockConnectAction = connectAction;
    sg_mockConnectLabel = connectLabel;
    glyphButton(footerRow, CGRectMake(279, 0, 44, 44), @"square.and.arrow.up", @"ShareButtonNowPlayingView");
    glyphButton(footerRow, CGRectMake(323, 6, 47, 32), @"list.bullet", @"QueueButtonNowPlaying");
    // EeveeSpotify's custom lyrics view: a wide, labeled pill in the middle of the footer. It used to
    // sit under Connect's centered glyph (issue #15); the redesign must move around it and keep its
    // label, not hide it with Connect's device name.
    sg_mockEeveePill = [UIButton buttonWithType:UIButtonTypeCustom];
    sg_mockEeveePill.frame = CGRectMake(round((W - 127) / 2), 4, 127, 36);
    sg_mockEeveePill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    sg_mockEeveePill.layer.cornerRadius = 18;
    const char *eeveeTitle = getenv("HARNESS_EEVEE_TITLE");
    [sg_mockEeveePill setTitle:eeveeTitle ? @(eeveeTitle) : @"Custom lyrics view" forState:UIControlStateNormal];
    [sg_mockEeveePill setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    sg_mockEeveePill.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    sg_mockEeveePill.accessibilityIdentifier = @"EeveeCustomLyricsView";
    if (getenv("HARNESS_EEVEE_SHARED")) [footerRow addSubview:sg_mockEeveePill];
    else [footerView addSubview:sg_mockEeveePill];

    // The now playing bar, off screen: the Kit reads its 40pt cover (SPTNowPlayingBar > Encore.ImageView >
    // UIImageView, trees/clean/artist/01.txt).
    UIView *barView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 64)];
    UIView *barCard = box(barView, UIView.class, CGRectMake(8, 8, W - 16, 48), @"SPTNowPlayingBar");
    UIView *barHolder = box(barCard, UIView.class, CGRectMake(8, 4, 40, 40), @"Encore.ImageView");
    UIImageView *barCover = [[UIImageView alloc] initWithFrame:barHolder.bounds];
    barCover.image = picture;
    [barHolder addSubview:barCover];
    _barCover = barCover;
    _bar = [_TtC18NowPlaying_BarImpl27NowPlayingBarViewController new];
    _bar.view = barView;

    [self.window makeKeyAndVisible];

    UIViewController *info = [_TtC20NowPlaying_ModesImpl23InformationElementsUnit new];
    info.view = infoView;
    UIViewController *duration = [_TtC20NowPlaying_ModesImpl19DurationElementUnit new];
    duration.view = durationView;
    UIViewController *floating = [_TtC20NowPlaying_ModesImpl20FloatingElementsUnit new];
    floating.view = floatingView;
    UIViewController *footer = [_TtC20NowPlaying_ModesImpl18FooterElementsUnit new];
    footer.view = footerView;
    UIViewController *playback = [_TtC20NowPlaying_ModesImpl28PlaybackControlsElementsUnit new];
    playback.view = controls;
    UIViewController *player = [_TtC19NowPlaying_ViewImpl24NowPlayingViewController new];
    player.view = host;
    _units = @[info, duration, floating, playback, footer, scrollUnit, background, player];
    _covers = covers;
    [self start];
    [self layOut];
    // Spotify lays its units out again as a track's elements arrive, which is what the redesign's
    // transforms and narrowed labels have to survive.
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [self layOut]; }];

    NSLog(@"[harness] lyrics available: %d", SGRPlayerLyricsAvailable());
    // With the lines up, the row that rose into them must still be Spotify's to touch, and the lines
    // themselves must take the tap that seeks.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIView *star = nil;
        for (UIView *v in infoInner.subviews) if ([v.accessibilityIdentifier isEqualToString:@"Components.UI.AddToButton"]) star = v;
        CGPoint onStar = [self.window convertPoint:CGPointMake(CGRectGetMidX(star.bounds), CGRectGetMidY(star.bounds)) fromView:star];
        CGPoint onTitle = [self.window convertPoint:CGPointMake(40, 12) fromView:titleElement];
        CGPoint onLines = CGPointMake(W / 2, H * 0.45);
        NSLog(@"[harness] hit on the star: %@", NSStringFromClass([self.window hitTest:onStar withEvent:nil].class));
        NSLog(@"[harness] hit on the title: %@", NSStringFromClass([self.window hitTest:onTitle withEvent:nil].class));
        NSLog(@"[harness] hit on the lines: %@", NSStringFromClass([self.window hitTest:onLines withEvent:nil].class));
    });
    if ([scenario() isEqualToString:@"artwork"]) [self runArtworkChecks];
    else if ([scenario() isEqualToString:@"dj"]) [self runDJChecks];
    else if ([scenario() isEqualToString:@"djduplicate"]) [self runDJDuplicateChecks];
    else if ([scenario() isEqualToString:@"look"]) [self runLook];
    else if ([scenario() isEqualToString:@"scroll"]) [self runScrollChecks];
    else if ([scenario() isEqualToString:@"auto"]) {
        after(2, ^{ SGRPlayerToggleLyrics(); });
    }
    else if ([scenario() isEqualToString:@"lyricscroll"]) {
        after(2, ^{ SGRPlayerToggleLyrics(); });
        after(8, ^{
            SGRKaraokeView *page = (SGRKaraokeView *)findClass(self.window, SGRKaraokeView.class);
            for (UIView *sub in page.subviews) {
                if (![sub isKindOfClass:UIScrollView.class]) continue;
                UIScrollView *scroll = (UIScrollView *)sub;
                [scroll setContentOffset:CGPointMake(0, scroll.contentOffset.y + 240) animated:NO];
                NSLog(@"[harness] lyrics scrolled to %.0f, lines still visible", scroll.contentOffset.y);
                break;
            }
        });
    }
    else if ([scenario() isEqualToString:@"close"]) {
        after(2, ^{ SGRPlayerToggleLyrics(); });
        after(4, ^{ SGRPlayerToggleLyrics(); });
    }
    else if ([scenario() isEqualToString:@"latecover"]) {
        after(1, ^{ [self->_covers removeFromSuperview]; });
        after(2, ^{ SGRPlayerToggleLyrics(); });
        // The stock pager comes back after the lyrics opened: the persistent flag must hide the new
        // cover too, not only the cells that existed at the click.
        after(3, ^{
            [sg_layers addSubview:self->_covers];
            [self->_covers setNeedsLayout];
            [self->_covers layoutIfNeeded];
        });
        // Spotify can lay a cover cell out again after the lyrics open; the cell hook must hide it
        // again even when the pager and cell were made after the open.
        after(4, ^{
            self->_covers.alpha = 1;
            sg_mockCell.alpha = 1;
            [sg_mockCell layoutSubviews];
        });
    }
    else if ([scenario() isEqualToString:@"tap"]) {
        after(1, ^{ SGRHarnessSetTrack(@"spotify:track:harnessA", nil, NO); });
        after(2, ^{ [self layOut]; });
        // The button's own action, before the player core reports the new state: the glyph turns at
        // the touch and the state settles it afterwards.
        after(2.2, ^{ [(id)sg_mockPlay performSelector:@selector(uiButtonTapped)]; });
        after(2.5, ^{ SGRHarnessSetTrack(@"spotify:track:harnessA", nil, YES); });
        after(3.1, ^{ [(id)sg_mockPlay performSelector:@selector(uiButtonTapped)]; });
        after(3.4, ^{ SGRHarnessSetTrack(@"spotify:track:harnessA", nil, NO); });
    }
    else if ([scenario() isEqualToString:@"buttons"]) {
        after(1, ^{ SGRHarnessSetTrack(@"spotify:track:harnessA", nil, NO); });
        after(2, ^{ [self layOut]; });
        // A state after Spotify has rebuilt its button: the old glyph went with it, so the state
        // update must make a new one rather than leave the new button's disc showing.
        after(3, ^{
            UIView *parent = sg_mockPlay.superview;
            CGRect frame = sg_mockPlay.frame;
            [sg_mockPlay removeFromSuperview];
            mockPlayButton(parent, frame);
        });
        after(4, ^{ SGRHarnessSetTrack(@"spotify:track:harnessA", nil, YES); });
        after(5, ^{ [self layOut]; });
    }
    // Opened, closed and opened again, so a screenshot can be taken of each state and of the move itself.
    else for (NSNumber *at in @[@2, @6, @10]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(at.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSLog(@"[harness] %@ the lyrics", SGRPlayerLyricsOpen() ? @"closing" : @"opening");
            SGRPlayerToggleLyrics();
        });
    }
    return YES;
}

- (void)connectActionTapped { sg_connectSiblingTaps++; }
- (void)wrapperActionTapped { sg_wrapperTaps++; }
- (void)primaryActionTapped { sg_primaryTaps++; }

- (void)checkEeveePill {
    if (sg_checkedEeveePill || !sg_mockEeveePill || !sg_mockConnectGlyph) return;
    sg_checkedEeveePill = YES;
    CGRect glyph = [sg_mockConnectGlyph convertRect:sg_mockConnectGlyph.bounds toView:self.window];
    CGRect pill = [sg_mockEeveePill convertRect:sg_mockEeveePill.bounds toView:self.window];
    BOOL labelKept = sg_mockEeveePill.titleLabel.alpha > 0.01 && !sg_mockEeveePill.titleLabel.hidden;
    BOOL clear = !CGRectIntersectsRect(CGRectInset(glyph, -3, -3), pill);
    NSLog(@"[harness] Eevee lyrics pill label kept: %@, Connect clear of it: %@ -- %@",
          labelKept ? @"yes" : @"NO", clear ? @"yes" : @"NO", labelKept && clear ? @"PASS" : @"FAIL");
}

- (void)checkRecreatedConnectLabel {
    UIView *holder = sg_mockConnect.subviews.firstObject;
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(27, 8, 120, 20)];
    label.text = @"カスタムプレビュー";
    [holder addSubview:label];
    sg_mockConnectLabel = label;
    for (UIViewController *unit in _units) {
        if ([NSStringFromClass(unit.class) containsString:@"FooterElementsUnit"]) [unit viewDidLayoutSubviews];
    }
    NSLog(@"[harness] recreated Connect name hidden: %@ -- %@", label.alpha < 0.01 ? @"yes" : @"NO",
          label.alpha < 0.01 ? @"PASS" : @"FAIL");
}

- (void)layOut {
    for (UIViewController *unit in _units) [unit viewDidLayoutSubviews];
    static BOOL checked;
    if (checked || !sg_mockConnectLabel) return;

    // Issue #4: with a real save button in the title row, the device glyph must sit beside it and
    // the footer Connect must move out of the way. This is the path the normal player harness has;
    // the footer-only checks below cover the older layout where the save control is absent.
    __block UIView *device = nil;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:self.window];
    while (queue.count && !device) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if ([v isKindOfClass:NSClassFromString(@"SGRGlyphButton")] && [v.accessibilityLabel isEqualToString:@"Devices"]) device = v;
        [queue addObjectsFromArray:v.subviews];
    }
    if (device && sg_mockSave) {
        // The footer refresh is queued on the main queue; let the next layout pass observe it.
        if (sg_mockConnect.alpha > 0.01) return;
        checked = YES;
        CGRect glyphFrame = [device convertRect:device.bounds toView:self.window];
        CGRect saveFrame = [sg_mockSave convertRect:sg_mockSave.bounds toView:self.window];
        BOOL besideSave = CGRectGetMaxX(glyphFrame) <= CGRectGetMinX(saveFrame) + 1
            && fabs(CGRectGetMidY(glyphFrame) - CGRectGetMidY(saveFrame)) < 8;
        BOOL footerHidden = sg_mockConnect.alpha < 0.01;
        NSUInteger before = sg_connectTaps + sg_connectSiblingTaps;
        [(UIControl *)device sendActionsForControlEvents:UIControlEventTouchUpInside];
        BOOL opensDevices = sg_connectTaps + sg_connectSiblingTaps > before;
        sg_mockSave.hidden = YES;
        for (UIViewController *unit in _units) {
            NSString *name = NSStringFromClass(unit.class);
            if ([name containsString:@"InformationElementsUnit"] || [name containsString:@"FooterElementsUnit"])
                [unit viewDidLayoutSubviews];
        }
        BOOL footerRestored = sg_mockConnect.alpha > 0.01;
        NSLog(@"[harness] device glyph beside save: %@, footer Connect hidden: %@, opens devices: %@, restored without save: %@ -- %@",
              besideSave ? @"yes" : @"NO", footerHidden ? @"yes" : @"NO", opensDevices ? @"yes" : @"NO",
              footerRestored ? @"yes" : @"NO",
              besideSave && footerHidden && opensDevices && footerRestored ? @"PASS" : @"FAIL");
        return;
    }

    checked = YES;
    BOOL labelHidden = sg_mockConnectLabel.alpha < 0.01;
    BOOL masked = [sg_mockConnect.layer.mask isKindOfClass:CAShapeLayer.class];
    [(UIControl *)sg_mockConnect sendActionsForControlEvents:UIControlEventTouchUpInside];
    BOOL tappable = sg_connectTaps > 0;
    // A real touch at the glyph's center, not just a target send: the moved, masked control has to
    // remain the view the window's hit test finds.
    CGPoint center = [sg_mockConnectGlyph convertPoint:CGPointMake(CGRectGetMidX(sg_mockConnectGlyph.bounds), CGRectGetMidY(sg_mockConnectGlyph.bounds)) toView:self.window];
    UIView *hit = [self.window hitTest:center withEvent:nil];
    BOOL hitConnect = hit == sg_mockConnect || [hit isDescendantOfView:sg_mockConnect];
    BOOL hitAction = hit == sg_mockConnectAction || [hit isDescendantOfView:sg_mockConnectAction];
    if ([hit isKindOfClass:UIControl.class]) [((UIControl *)hit) sendActionsForControlEvents:UIControlEventTouchUpInside];
    BOOL actionHit = sg_connectSiblingTaps > 0;
    [self checkEeveePill];
    NSLog(@"[harness] Connect name hidden: %@, holder clipped to its glyph: %@, action still fires: %@, hit reaches Connect: %@ (%@), sibling action hit: %@ -- %@",
          labelHidden ? @"yes" : @"NO", masked ? @"yes" : @"NO", tappable ? @"yes" : @"NO",
          hitConnect ? @"yes" : @"NO", NSStringFromClass(hit.class), hitAction ? @"yes" : @"NO",
          labelHidden && masked && tappable && hitConnect && actionHit ? @"PASS" : @"FAIL");
}

#pragma mark - tracks

static NSString *imageURI(NSString *digits) {
    // 16 digits of size, then the picture's own 24 (padded here from a short name).
    NSString *hash = [[digits stringByPaddingToLength:24 withString:@"0" startingAtIndex:0] substringToIndex:24];
    return [@"spotify:image:ab67616d0000b273" stringByAppendingString:hash];
}

static UIViewController *unitOf(UIView *view) {
    UIResponder *next = view.nextResponder;
    return [next isKindOfClass:UIViewController.class] ? (UIViewController *)next : nil;
}

static void after(NSTimeInterval seconds, dispatch_block_t block) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

// What Spotify's screens do when a track changes: the list of covers moves to the new cell and lays out,
// still showing whatever picture that cell had, and the bar's cover stays what it was, until the
// pictures load and are set on the image views -- which lays nothing out.
- (void)playTrack:(NSString *)uri image:(NSString *)image {
    NSLog(@"[harness] track %@ (picture %@)", uri, [image substringFromIndex:image.length - 24]);
    SGRHarnessSetTrack(uri, image, NO);
    [_covers setNeedsLayout];
    [_covers layoutIfNeeded];
}

- (void)showOnScreen:(UIImage *)picture {
    _cover.image = picture;
    _barCover.image = picture;
}

- (void)start {
    BOOL checks = [scenario() isEqualToString:@"artwork"];
    UIImage *first = checks ? solid(UIColor.redColor) : _cover.image;
    [self showOnScreen:first];
    serve(imageURI(@"aaaa"), first, 0.2, NO);
    [self playTrack:@"spotify:track:harnessA" image:imageURI(@"aaaa")];
    // The bar lays out once as the app comes up.
    [_bar viewDidLayoutSubviews];
}

- (void)check:(NSString *)step want:(NSString *)want {
    NSString *uri = nil;
    UIImage *artwork = SGRNowPlayingArtwork(&uri, NULL);
    UIImage *drawn = [SGRPlayerField() valueForKey:@"image"];
    NSString *kit = colorName(artwork), *field = colorName(drawn);
    BOOL ok = [kit isEqualToString:want] && [field isEqualToString:want];
    _checks++;
    if (!ok) _failures++;
    NSLog(@"[harness] check %@: want %@, the Kit has %@ (for %@), the field draws %@ -- %@", step, want, kit, uri, field, ok ? @"ok" : @"WRONG");
}

// Issue #58: after a switch to another album the field kept the last one's picture until the next track.
- (void)runArtworkChecks {
    UIImage *green = solid(UIColor.greenColor), *blue = solid(UIColor.blueColor), *yellow = solid(UIColor.yellowColor),
            *magenta = solid(UIColor.magentaColor);
    after(1.5, ^{ [self check:@"1 first track" want:@"red"]; });

    // Another album: the screens go on showing the last picture for 3.5 s, well past the Kit's last look
    // at them, and the picture server answers in 1 s.
    after(2, ^{
        serve(imageURI(@"bbbb"), green, 1.0, NO);
        [self playTrack:@"spotify:track:harnessB" image:imageURI(@"bbbb")];
    });
    after(5.5, ^{ [self showOnScreen:green]; });
    after(7, ^{ [self check:@"2 album switch, the screens late" want:@"green"]; });

    // Two tracks in quick succession, the first one's picture answering last.
    after(7.5, ^{
        serve(imageURI(@"cccc"), blue, 2.0, NO);
        [self playTrack:@"spotify:track:harnessC" image:imageURI(@"cccc")];
    });
    after(7.7, ^{ [self showOnScreen:blue]; });
    after(7.8, ^{
        serve(imageURI(@"dddd"), yellow, 0.3, NO);
        [self playTrack:@"spotify:track:harnessD" image:imageURI(@"dddd")];
    });
    after(8.1, ^{ [self showOnScreen:yellow]; });
    after(11, ^{ [self check:@"3 skip twice, the older answer last" want:@"yellow"]; });

    // Offline: the server fails, and the screens show the new picture 0.8 s after the change.
    after(11.5, ^{
        serve(imageURI(@"eeee"), magenta, 0.1, YES);
        [self playTrack:@"spotify:track:harnessE" image:imageURI(@"eeee")];
    });
    after(12.3, ^{ [self showOnScreen:magenta]; });
    after(14.5, ^{ [self check:@"4 offline, the screens only" want:@"magenta"]; });

    after(15, ^{
        NSLog(@"[harness] artwork checks: %lu of %lu right -- %@", (unsigned long)(self->_checks - self->_failures), (unsigned long)self->_checks,
              self->_failures ? @"FAIL" : @"PASS");
    });
}

// Up must be taken back to the top, down (the dismissal's pull) left where it went.
- (void)runScrollChecks {
    after(2, ^{
        UIScrollView *list = self->_list;
        CGFloat top = -list.adjustedContentInset.top;
        list.contentOffset = CGPointMake(0, top + 120);
        BOOL up = list.contentOffset.y == top;
        list.contentOffset = CGPointMake(0, top - 80);
        BOOL down = list.contentOffset.y == top - 80;
        [list setContentOffset:CGPointMake(0, top + 300) animated:NO];
        BOOL again = list.contentOffset.y == top;
        list.contentOffset = CGPointMake(0, top);
        NSLog(@"[harness] scroll checks: up %@, down %@, again %@ -- %@", up ? @"held" : @"moved", down ? @"kept" : @"lost",
              again ? @"held" : @"moved", up && down && again ? @"PASS" : @"FAIL");
    });
}

// Issue #14: DJ mode used the stock controls and footer. Its head has a PlayButtonView without the
// normal accessibility identifier; its footer has Share, Connect and AIDJButton. The head's play glyph
// and the footer's lyrics must be there, Connect's name must be gone, Share must be gone, and the DJ
// button must still be visible.
- (void)runDJChecks {
    CGFloat W = self.window.bounds.size.width;
    UIView *head = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 120, W, 88), nil);
    UIView *previous = glyphButton(head, CGRectMake(W / 2 - 130, 20, 48, 48), @"backward.fill", @"SPTNowPlayingPreviousTrackButton");
    UIImageView *previousStockArt = previous.subviews.firstObject;
    StockSkipArtView *previousDrawnArt = [[StockSkipArtView alloc] initWithFrame:previous.bounds];
    [previous addSubview:previousDrawnArt];
    _TtC28EncoreConsumerMobile_BaseKit14PlayButtonView *play =
        [[_TtC28EncoreConsumerMobile_BaseKit14PlayButtonView alloc] initWithFrame:CGRectMake(W / 2 - 24, 14, 48, 60)];
    play.accessibilityIdentifier = nil;   // DJ does not label it the normal way
    UIButton *button = [[UIButton alloc] initWithFrame:play.bounds];
    UIImageView *disc = [[UIImageView alloc] initWithFrame:button.bounds];
    [button addSubview:disc];
    [play addSubview:button];
    [head addSubview:play];
    UIView *next = glyphButton(head, CGRectMake(W / 2 + 82, 20, 48, 48), @"forward.fill", @"SPTNowPlayingNextTrackButton");
    UIImageView *nextStockArt = next.subviews.firstObject;
    UIViewController *headUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    headUnit.view = head;
    driveDJHead(headUnit);

    UIView *footer = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 260, W, 44), nil);
    UIStackView *row = [[UIStackView alloc] initWithFrame:CGRectMake(12, 0, W - 24, 44)];
    row.axis = UILayoutConstraintAxisHorizontal;
    [footer addSubview:row];
    MockConnectControl *connect = (MockConnectControl *)box(row, MockConnectControl.class, CGRectMake(0, 4, 153.67, 36), nil);
    [connect addTarget:connect action:@selector(sgr_tapped) forControlEvents:UIControlEventTouchUpInside];
    connect.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    UIView *holder = box(connect, UIView.class, connect.bounds, @"Components.ConnectButtonOutputSwitcher");
    UIImageView *connectGlyph = [[UIImageView alloc] initWithFrame:CGRectMake(0, 8, 19, 19)];
    connectGlyph.image = [UIImage systemImageNamed:@"airpods.pro"];
    [holder addSubview:connectGlyph];
    UILabel *connectName = [[UILabel alloc] initWithFrame:CGRectMake(27, 8, 120, 20)];
    connectName.text = @"カスタムプレビュー";
    [holder addSubview:connectName];
    UIView *share = box(row, MockEncoreButton.class, CGRectMake(200, 0, 44, 44), @"ShareButtonNowPlayingView");
    AIDJButton *dj = (AIDJButton *)box(row, AIDJButton.class, CGRectMake(280, 6, 44, 32), nil);
    dj.accessibilityIdentifier = @"AIDJButton";
    UILabel *djLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 8, 28, 16)];
    djLabel.text = @"DJ";
    [dj addSubview:djLabel];
    UIViewController *footerUnit = [_TtC19Endless_DJMusicImpl27DJMFooterUnitViewController new];
    footerUnit.view = footer;
    driveDJFooter(footerUnit);

    // The other shape of the DJ head: Spotify's older head unit with SPTNowPlayingButton subclasses and
    // no PlayButtonView or normal identifiers. The class fallback must style these too.
    UIView *legacyHead = box(self.window.rootViewController.view, SPTNowPlayingHeadUnitView.class, CGRectMake(0, 340, W, 88), nil);
    SPTNowPlayingPreviousTrackButton *legacyPrevious = [[SPTNowPlayingPreviousTrackButton alloc] initWithFrame:CGRectMake(W / 2 - 130, 20, 48, 48)];
    SPTNowPlayingPlayButton *legacyPlay = [[SPTNowPlayingPlayButton alloc] initWithFrame:CGRectMake(W / 2 - 24, 14, 48, 60)];
    SPTNowPlayingNextTrackButton *legacyNext = [[SPTNowPlayingNextTrackButton alloc] initWithFrame:CGRectMake(W / 2 + 82, 20, 48, 48)];
    UIImageView *legacyPreviousArt = [[UIImageView alloc] initWithFrame:legacyPrevious.bounds];
    legacyPreviousArt.image = [UIImage systemImageNamed:@"backward.fill"];
    [legacyPrevious addSubview:legacyPreviousArt];
    UIImageView *legacyNextArt = [[UIImageView alloc] initWithFrame:legacyNext.bounds];
    legacyNextArt.image = [UIImage systemImageNamed:@"forward.fill"];
    [legacyNext addSubview:legacyNextArt];
    UIImageView *legacyIcon = [[UIImageView alloc] initWithFrame:legacyPlay.bounds];
    legacyIcon.image = [UIImage systemImageNamed:@"play.circle.fill"];
    [legacyPlay addSubview:legacyIcon];
    legacyPlay.legacyIcon = legacyIcon;
    [legacyHead addSubview:legacyPrevious];
    [legacyHead addSubview:legacyPlay];
    [legacyHead addSubview:legacyNext];
    UIViewController *legacyUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    legacyUnit.view = legacyHead;
    driveDJHead(legacyUnit);
    BOOL legacyPlayStyled = findClass(legacyPlay, SGRGlyphView.class) != nil;
    BOOL legacyPreviousStyled = findClass(legacyPrevious, SGRGlyphView.class) != nil;
    BOOL legacyNextStyled = findClass(legacyNext, SGRGlyphView.class) != nil;
    BOOL oldSkipArtHidden = previousStockArt.alpha < 0.01 && nextStockArt.alpha < 0.01
                            && previousDrawnArt.alpha < 0.01 && legacyPreviousArt.alpha < 0.01 && legacyNextArt.alpha < 0.01;
    BOOL legacyIconHidden = legacyIcon.alpha < 0.01;
    [legacyPlay applyIcon];
    BOOL legacyIconRehidden = legacyIcon.alpha < 0.01;

    BOOL playStyled = findClass(play, SGRGlyphView.class) != nil;
    BOOL nameHidden = connectName.alpha < 0.01;
    BOOL connectMasked = [connect.layer.mask isKindOfClass:CAShapeLayer.class];
    BOOL shareHidden = share.alpha < 0.01;
    BOOL djVisible = dj.alpha > 0.01 && !dj.hidden;
    BOOL djLabelKept = djLabel.alpha > 0.01 && !djLabel.hidden;
    BOOL lyricsAdded = findClass(footer, SGRGlyphButton.class) != nil;
    BOOL ok = playStyled && nameHidden && connectMasked && shareHidden && djVisible && djLabelKept && lyricsAdded
              && oldSkipArtHidden && legacyPlayStyled && legacyPreviousStyled && legacyNextStyled && legacyIconHidden && legacyIconRehidden;
    NSLog(@"[harness] DJ checks: play styled %@, Connect name hidden %@, Connect masked %@, Share hidden %@, DJ button visible/label kept %@/%@, lyrics added %@, old skip art hidden %@, legacy play/prev/next %@/%@/%@, legacy icon hidden/rehidden %@/%@ -- %@",
          playStyled ? @"yes" : @"NO", nameHidden ? @"yes" : @"NO", connectMasked ? @"yes" : @"NO",
          shareHidden ? @"yes" : @"NO",           djVisible ? @"yes" : @"NO", djLabelKept ? @"yes" : @"NO", lyricsAdded ? @"yes" : @"NO",
          oldSkipArtHidden ? @"yes" : @"NO", legacyPlayStyled ? @"yes" : @"NO", legacyPreviousStyled ? @"yes" : @"NO", legacyNextStyled ? @"yes" : @"NO",
          legacyIconHidden ? @"yes" : @"NO", legacyIconRehidden ? @"yes" : @"NO", ok ? @"PASS" : @"FAIL");
}

// Issue #14's duplicate shape: a stock skip view drawing the bar-and-triangle and a real styled
// button for the same role. Both match the role, so the hook must style both, keep the usable control
// and hide the stock view rather than leaving two controls on top of each other.
- (void)runDJDuplicateChecks {
    CGFloat W = self.window.bounds.size.width;
    UIView *head = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 120, W, 88), nil);

    UIView *stockPrevious = box(head, StockSkipView.class, CGRectMake(W / 2 - 130, 20, 48, 48), @"SPTNowPlayingPreviousTrackButton");
    StockSkipArtView *stockPreviousArt = [[StockSkipArtView alloc] initWithFrame:stockPrevious.bounds];
    [stockPrevious addSubview:stockPreviousArt];
    UIView *styledPrevious = box(head, MockEncoreButton.class, stockPrevious.frame, @"SPTNowPlayingPreviousTrackButton");

    UIView *stockNext = box(head, StockSkipView.class, CGRectMake(W / 2 + 82, 20, 48, 48), @"SPTNowPlayingNextTrackButton");
    StockSkipArtView *stockNextArt = [[StockSkipArtView alloc] initWithFrame:stockNext.bounds];
    [stockNext addSubview:stockNextArt];
    UIView *styledNext = box(head, MockEncoreButton.class, stockNext.frame, @"SPTNowPlayingNextTrackButton");

    UIViewController *headUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    headUnit.view = head;
    driveDJHead(headUnit);
    driveDJHead(headUnit);   // the primary choice changes once both carry a glyph

    // A stock skip view can contain the styled button instead of sitting beside it. The path down to
    // the button must survive the parent's stock-art cleanup.
    UIView *nestedHead = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 220, W, 88), nil);
    UIView *nestedStock = box(nestedHead, StockSkipView.class, CGRectMake(W / 2 - 130, 20, 48, 48), @"SPTNowPlayingPreviousTrackButton");
    StockSkipArtView *nestedStockArt = [[StockSkipArtView alloc] initWithFrame:nestedStock.bounds];
    [nestedStock addSubview:nestedStockArt];
    UIView *nestedStyled = box(nestedStock, MockEncoreButton.class, nestedStock.bounds, @"SPTNowPlayingPreviousTrackButton");
    UIViewController *nestedUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    nestedUnit.view = nestedHead;
    driveDJHead(nestedUnit);
    driveDJHead(nestedUnit);

    // A hidden stock control must not beat a visible styled wrapper just because it is a control.
    UIView *hiddenHead = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 320, W, 88), nil);
    MockEncoreButton *hiddenControl = (MockEncoreButton *)box(hiddenHead, MockEncoreButton.class, CGRectMake(W / 2 - 130, 20, 48, 48), @"SPTNowPlayingNextTrackButton");
    hiddenControl.hidden = YES;
    UIView *visibleWrapper = box(hiddenHead, UIView.class, CGRectMake(W / 2 + 82, 20, 48, 48), @"SPTNowPlayingNextTrackButton");
    StockSkipArtView *visibleWrapperArt = [[StockSkipArtView alloc] initWithFrame:visibleWrapper.bounds];
    [visibleWrapper addSubview:visibleWrapperArt];
    UIViewController *hiddenUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    hiddenUnit.view = hiddenHead;
    driveDJHead(hiddenUnit);

    // The role marker can be on a wrapper and the tappable button inside it can be unlabelled. The
    // wrapper's own drawn art and layer must go, while the button and its new glyph stay.
    UIView *wrappedHead = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 420, W, 88), nil);
    UIView *wrappedStock = box(wrappedHead, StockSkipView.class, CGRectMake(W / 2 - 130, 20, 48, 48), @"SPTNowPlayingPreviousTrackButton");
    StockSkipArtView *wrappedArt = [[StockSkipArtView alloc] initWithFrame:wrappedStock.bounds];
    [wrappedStock addSubview:wrappedArt];
    CALayer *wrappedLayer = [CALayer layer];
    wrappedLayer.frame = wrappedStock.bounds;
    wrappedLayer.backgroundColor = UIColor.redColor.CGColor;
    [wrappedStock.layer addSublayer:wrappedLayer];
    UIView *wrappedButton = [[MockEncoreButton alloc] initWithFrame:wrappedStock.bounds];
    [wrappedStock addSubview:wrappedButton];
    UIViewController *wrappedUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    wrappedUnit.view = wrappedHead;
    driveDJHead(wrappedUnit);
    driveDJHead(wrappedUnit);

    // The role marker can sit on a UIControl wrapper around the actual button. The wrapper must not
    // win and have its only tappable child hidden.
    UIView *controlHead = box(self.window.rootViewController.view, UIView.class, CGRectMake(0, 520, W, 88), nil);
    UIView *controlWrapper = box(controlHead, MockEncoreButton.class, CGRectMake(W / 2 + 82, 20, 48, 48), @"SPTNowPlayingNextTrackButton");
    StockSkipArtView *controlWrapperArt = [[StockSkipArtView alloc] initWithFrame:controlWrapper.bounds];
    [controlWrapper addSubview:controlWrapperArt];
    UIView *controlWrapperButton = box(controlWrapper, MockEncoreButton.class, controlWrapper.bounds, nil);
    [(UIControl *)controlWrapper addTarget:self action:@selector(wrapperActionTapped) forControlEvents:UIControlEventTouchUpInside];
    [(UIControl *)controlWrapperButton addTarget:self action:@selector(primaryActionTapped) forControlEvents:UIControlEventTouchUpInside];
    UIViewController *controlUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    controlUnit.view = controlHead;
    driveDJHead(controlUnit);
    [(UIControl *)controlWrapper sendActionsForControlEvents:UIControlEventTouchUpInside];

    // The DJ head can lay out before it is attached. De-duplication must not wait for a window.
    UIView *offscreenHead = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 88)];
    UIView *offscreenStock = box(offscreenHead, StockSkipView.class, CGRectMake(W / 2 - 130, 20, 48, 48), @"SPTNowPlayingPreviousTrackButton");
    UIView *offscreenStyled = box(offscreenHead, MockEncoreButton.class, offscreenStock.frame, @"SPTNowPlayingPreviousTrackButton");
    UIViewController *offscreenUnit = [_TtC19Endless_DJMusicImpl25DJMHeadUnitViewController new];
    offscreenUnit.view = offscreenHead;
    driveDJHead(offscreenUnit);

    BOOL stockPreviousHidden = stockPrevious.alpha < 0.01;
    BOOL stockNextHidden = stockNext.alpha < 0.01;
    BOOL styledPreviousGlyph = findClass(styledPrevious, SGRGlyphView.class) != nil && styledPrevious.alpha > 0.01;
    BOOL styledNextGlyph = findClass(styledNext, SGRGlyphView.class) != nil && styledNext.alpha > 0.01;
    BOOL nestedStockHidden = nestedStockArt.alpha < 0.01;
    BOOL nestedStyledKept = findClass(nestedStyled, SGRGlyphView.class) != nil && nestedStyled.alpha > 0.01;
    BOOL hiddenControlGone = hiddenControl.alpha < 0.01;
    BOOL visibleWrapperStyled = findClass(visibleWrapper, SGRGlyphView.class) != nil && visibleWrapper.alpha > 0.01;
    BOOL visibleWrapperArtHidden = visibleWrapperArt.alpha < 0.01;
    BOOL wrappedStockHidden = wrappedArt.alpha < 0.01 && wrappedLayer.hidden;
    BOOL wrappedButtonStyled = findClass(wrappedButton, SGRGlyphView.class) != nil && wrappedButton.alpha > 0.01;
    BOOL controlWrapperHidden = controlWrapperArt.alpha < 0.01;
    BOOL controlWrapperButtonStyled = findClass(controlWrapperButton, SGRGlyphView.class) != nil && controlWrapperButton.alpha > 0.01;
    BOOL controlWrapperActionSuppressed = sg_wrapperTaps == 0 && sg_primaryTaps == 0;
    BOOL offscreenStockHidden = offscreenStock.alpha < 0.01;
    BOOL offscreenStyledGlyph = findClass(offscreenStyled, SGRGlyphView.class) != nil && offscreenStyled.alpha > 0.01;
    BOOL ok = stockPreviousHidden && stockNextHidden && styledPreviousGlyph && styledNextGlyph
              && nestedStockHidden && nestedStyledKept && hiddenControlGone && visibleWrapperStyled && visibleWrapperArtHidden
              && wrappedStockHidden && wrappedButtonStyled && controlWrapperHidden && controlWrapperButtonStyled
              && controlWrapperActionSuppressed && offscreenStockHidden && offscreenStyledGlyph;
    NSLog(@"[harness] DJ duplicate checks: stock prev/next hidden %@/%@, styled prev/next glyphs %@/%@, nested stock art hidden/styled kept %@/%@, hidden control gone %@, visible wrapper styled/art hidden %@/%@, wrapper stock art hidden/button styled %@/%@, control wrapper art hidden/button styled/action suppressed %@/%@/%@, offscreen stock hidden/styled glyph %@/%@ -- %@",
          stockPreviousHidden ? @"yes" : @"NO", stockNextHidden ? @"yes" : @"NO",
          styledPreviousGlyph ? @"yes" : @"NO", styledNextGlyph ? @"yes" : @"NO",
          nestedStockHidden ? @"yes" : @"NO", nestedStyledKept ? @"yes" : @"NO",
          hiddenControlGone ? @"yes" : @"NO", visibleWrapperStyled ? @"yes" : @"NO",
          visibleWrapperArtHidden ? @"yes" : @"NO", wrappedStockHidden ? @"yes" : @"NO", wrappedButtonStyled ? @"yes" : @"NO", controlWrapperHidden ? @"yes" : @"NO",
          controlWrapperButtonStyled ? @"yes" : @"NO", controlWrapperActionSuppressed ? @"yes" : @"NO", offscreenStockHidden ? @"yes" : @"NO", offscreenStyledGlyph ? @"yes" : @"NO",
          ok ? @"PASS" : @"FAIL");
}

// One track, then another album's at 8 s, its picture on the screens 0.4 s later.
- (void)runLook {
    UIImage *second = secondArtwork();
    // Issue #54: the footer row moved down past the bottom stack's bounds must still take its touches,
    // at the bottom edge of each glyph as well as the middle.
    after(4, ^{ [self checkRecreatedConnectLabel]; });
    after(3, ^{
        CGFloat bottom = 0;
        for (NSString *symbol in @[@"list.bullet", @"airpods.pro"]) {
            __block UIView *found = nil;
            NSMutableArray *queue = [NSMutableArray arrayWithObject:self.window];
            while (queue.count && !found) {
                UIView *v = queue.firstObject;
                [queue removeObjectAtIndex:0];
                if ([v isKindOfClass:UIImageView.class] && [((UIImageView *)v).image isEqual:[UIImage systemImageNamed:symbol]]) found = v;
                [queue addObjectsFromArray:v.subviews];
            }
            CGRect drawn = [found convertRect:found.bounds toView:self.window];
            bottom = CGRectGetMaxY(drawn);
            for (NSNumber *dy in @[@0, @8]) {
                CGPoint at = CGPointMake(CGRectGetMidX(drawn), CGRectGetMidY(drawn) + dy.doubleValue);
                UIView *hit = [self.window hitTest:at withEvent:nil];
                BOOL inRow = NO;
                for (UIView *v = hit; v; v = v.superview) inRow = inRow || [NSStringFromClass(unitOf(v).class) containsString:@"FooterElementsUnit"] || [v.accessibilityIdentifier isEqualToString:@"QueueButtonNowPlaying"];
                NSLog(@"[harness] touch on %@ at y %.0f (+%.0f): %@ -- %@", symbol, at.y, dy.doubleValue, NSStringFromClass(hit.class), inRow ? @"the footer's" : @"MISSED");
            }
        }
        NSLog(@"[harness] footer glyphs end at %.0f of %.0f", bottom, self.window.bounds.size.height);
    });
    after(8, ^{
        serve(imageURI(@"ffff"), second, 0.25, NO);
        [self playTrack:@"spotify:track:harnessF" image:imageURI(@"ffff")];
    });
    after(8.4, ^{ [self showOnScreen:second]; });
}

@end

// Before every %ctor, so the redesign's gate reads on, and every session gets the picture server.
__attribute__((constructor(101))) static void sgr_harnessDefaults(void) {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"spotifyglass.redesign"];
    Method original = class_getClassMethod(NSURLSessionConfiguration.class, @selector(defaultSessionConfiguration));
    Method harness = class_getClassMethod(NSURLSessionConfiguration.class, @selector(sgr_harnessDefault));
    method_exchangeImplementations(original, harness);
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(SGRHarnessDelegate.class));
    }
}
