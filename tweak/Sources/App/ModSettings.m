#import "App/ModSettings.h"
#import "Core/SGCore.h"
#import "Core/SGLanguage.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Settings/SGModPage.h"
#import "Native/Home/Home.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Shared/Player/PlayerSettings.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Lyrics/Sing.h"
#import "Shared/Sing/SGSingModel.h"
#import "Shared/Flags/Flags.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/AudioEffects/AudioEffectsPresets.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/Downloads/Downloads.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/StatsFM/StatsFMPage.h"
#import "Shared/Navigation/Links.h"
#import "App/About/About.h"
#import "Pages.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/Compatibility/Mods.h"
#import "Diagnostics/FlexGate.h"


static const CGFloat kRowHeight = 56;
static char kRowKey, kInsetKey;

static SGModRow *pageRow(NSString *title, NSString *symbol, UIViewController *(^page)(void)) {
    return SGWithSymbol(SGPageRow(title, page), symbol);
}

// Wrapped is a Spotify story, not a PwEevee page: try the in-process route first, then the native
// variant Spotify 9.2.4 also ships, and only hand it to the system when neither dispatcher accepted it.
// If the system refuses too, say what to paste into Spotify's search instead of leaving the row silent.
static void openWrappedWithSystem(NSURL *primary, NSURL *native) {
    [UIApplication.sharedApplication openURL:primary options:@{} completionHandler:^(BOOL opened) {
        if (opened) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIApplication.sharedApplication openURL:native options:@{} completionHandler:^(BOOL nativeOpened) {
                if (nativeOpened) return;
                dispatch_async(dispatch_get_main_queue(), ^{
                    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could not open Wrapped"
                        message:@"Open Spotify's search and enter spotify:datastories:wrapped. If Wrapped is live for your account, the story opens directly."
                        preferredStyle:UIAlertControllerStyleAlert];
                    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                    [SGTopController() presentViewController:alert animated:YES completion:nil];
                });
            }];
        });
    }];
}

@interface SGPwEeveeSettingsPage : SGModPage
- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections;
@end

@implementation SGPwEeveeSettingsPage

- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections {
    return [super initWithTitle:@"PwEevee" intro:nil sections:sections footer:@"Contributors: @codeboy2012, @skopevoj, @BartolomeoRusso9, @fatalpsd"];
}

@end

static UIViewController *miscSettingsPage(void) {
    SGModRow *hideSigning = SGHideRow(@"Hide the lock screen alert", @"Hide the notice that this build cannot be opened from the lock screen", SGKeyHideSigningWarning);
    SGModRow *language = SGChoiceRow(@"Language", @"The language of these pages; System follows the phone",
                                     SGKeyLanguage, SGLanguageChoices(), 0);
    language.chosen = ^(NSInteger index) {
        [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    };
    return [[SGModPage alloc] initWithTitle:@"Misc" intro:SGRestartNote
                                   sections:@[SGSection(nil, @[SGWithSymbol(hideSigning, @"lock.slash"),
                                                               SGWithSymbol(language, @"globe")])] footer:nil];
}

UIViewController *SGModSettingsPage(void) {
    // Opening the page is the only thing that asks; the cache keeps it to once every six hours.
    SGCheckForUpdate();
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];

    // What needs saying before anything else: an update, and a signature Spotify will not open.
    NSMutableArray<SGModRow *> *notices = [NSMutableArray array];
    SGModRow *update = SGActionRow(@"PwEevee update available", @"Tap for what's new and how to install", ^{
        SGShowRelease(SGUpdateNewestRelease());
    });
    update.symbol = @"arrow.down.circle.fill";
    update.color = SGGreen();
    update.visible = ^BOOL { return SGUpdateVersion() != nil; };
    update.refreshOn = SGUpdateCheckedNotification;
    [notices addObject:update];
    if (SGSigningDaysLeft() <= 2) {
        SGModRow *expiry = SGSigningExpiryRow();
        if (expiry) [notices addObject:expiry];
    }
    SGModRow *signing = SGSigningWarningRow();
    if (signing) {
        signing.visible = ^BOOL { return !SGFlag(SGKeyHideSigningWarning, NO); };
        [notices addObject:signing];
    }
    if (notices.count) [sections addObject:SGSection(nil, notices)];

    // The sound: the effects, AutoMix, downloads and the Live Activity that shows either.
    SGModRow *audioEffects = pageRow(@"Audio effects", @"slider.vertical.3", ^UIViewController *{ return SGDSPSettingsPage(); });
    audioEffects.value = ^NSString *{ return SGDSPSummary(); };
    SGModRow *autoMix = pageRow(@"AutoMix", @"waveform.path", ^UIViewController *{ return SGAutoMixSettingsPage(); });
    autoMix.value = ^NSString *{ return SGFlag(SGKeyAutoMix, NO) ? SGAutoMixStatus() : @"Off"; };
    autoMix.refreshOn = SGAutoMixStatusDidChangeNotification;
    SGModRow *downloads = pageRow(@"Downloads", @"arrow.down.circle", ^UIViewController *{ return SGDownloadsSettingsPage(); });
    downloads.value = ^NSString *{ return SGDownloadsRowSummary(); };
    downloads.refreshOn = SGDownloadsDidChangeNotification;
    SGModRow *presets = pageRow(@"Audio presets", @"square.stack.3d.down.right", ^UIViewController *{ return SGDSPPresetsPage(); });
    presets.value = ^NSString *{ return [NSString stringWithFormat:@"%lu built-in", (unsigned long)SGDSPBuiltInPresetNames().count]; };
    NSMutableArray<SGModRow *> *playback = [NSMutableArray arrayWithObjects:audioEffects, presets, autoMix, downloads, nil];
    if (@available(iOS 17.0, *)) {
        SGModRow *liveActivity = pageRow(@"Live Activity", @"platter.filled.top.iphone", ^UIViewController *{ return SGLiveActivitySettingsPage(); });
        liveActivity.value = ^NSString *{ return SGLiveActivitySummary(); };
        [playback addObject:liveActivity];
    }
    [sections addObject:SGSection(@"Playback", playback)];

    // The look: whichever of the two the app is running, with the pages that only one of them has.
    NSMutableArray<SGModRow *> *interface = [NSMutableArray arrayWithArray:@[
        pageRow(@"Appearance", @"paintpalette", ^UIViewController *{ return SGAppearanceSettingsPage(); }),
        pageRow(@"Navbar", @"dock.rectangle", ^UIViewController *{ return SGNavbarPage(); }),
        pageRow(@"Player", @"play.circle", ^UIViewController *{ return SGPlayerSettingsPage(); }),
        pageRow(@"Lyrics", @"quote.bubble", ^UIViewController *{ return SGLyricsSettingsPage(); }),
        pageRow(@"Lock Screen", @"lock.iphone", ^UIViewController *{ return SGLockScreenSettingsPage(); }),
    ]];
    if (SGRedesignedUIStored()) {
        [interface addObject:pageRow(@"Albums", @"square.stack", ^UIViewController *{ return SGRAlbumSettingsPage(); })];
        [interface addObject:pageRow(@"Artists", @"person.2", ^UIViewController *{ return SGRArtistSettingsPage(); })];
    } else {
        [interface addObject:pageRow(@"Home & Library", @"house", ^UIViewController *{ return SGHomeSettingsPage(); })];
    }
    // Sing's microphone is the redesigned player's, so Karaoke follows that look.
    if (SGRedesignedUIStored()) {
        SGModRow *karaoke = pageRow(@"Karaoke", @"music.mic", ^UIViewController *{ return SGRKaraokeSettingsPage(); });
        karaoke.value = ^NSString *{ return SGRKaraokeSummary(); };
        karaoke.refreshOn = SGSingModelDidChangeNotification;
        [interface addObject:karaoke];
    }
    [sections addObject:SGSection(@"Interface", interface)];

    // Wrapped has no settings row of its own, so offer its story URI here.
    SGModRow *wrapped = SGActionRow(@"Wrapped", @"Opens Spotify's Wrapped story", ^{
        NSURL *uri = [NSURL URLWithString:@"spotify:datastories:wrapped"];
        NSURL *native = [NSURL URLWithString:@"spotify:datastories:wrapped:native"];
        if (SGOpenSpotifyURIInApp(uri)) return;
        if (SGOpenSpotifyURIInApp(native)) return;
        openWrappedWithSystem(uri, native);
    });
    wrapped.symbol = @"sparkles";
    SGModRow *statsFM = pageRow(@"stats.fm", @"chart.line.uptrend.xyaxis", ^UIViewController *{ return SGStatsFMSettingsPage(); });
    statsFM.value = ^NSString *{ return SGStatsFMUsername() ?: @"Not connected"; };
    statsFM.refreshOn = SGStatsFMAccountDidChangeNotification;
    [sections addObject:SGSection(@"Extras", @[
        pageRow(@"AirPods gestures", @"airpods.pro", ^UIViewController *{ return SGHeadGesturesSettingsPage(); }),
        pageRow(@"Listening stats", @"chart.bar", ^UIViewController *{ return SGListeningStatsPage(); }),
        statsFM,
        wrapped,
        pageRow(@"Vibrations", @"iphone.radiowaves.left.and.right", ^UIViewController *{ return SGVibrationsSettingsPage(); }),
        pageRow(@"Misc", @"ellipsis.circle", ^UIViewController *{ return miscSettingsPage(); }),
    ])];

    // Chroma 1.2.0-beta.3's free features, brought over one at a time; the page says plainly what is not there.
    SGModRow *chroma = pageRow(@"Experimental", @"flask", ^UIViewController *{ return SGExperimentalPage(); });
    chroma.value = ^NSString *{ return @"Chroma ports"; };
    [sections addObject:SGSection(@"Experimental", @[chroma])];

    // FLEX is in the build but held shut: this is the one switch that lets the inspector and the probes run.
    SGModRow *developerTools = SGOptionRow(@"Developer tools",
        @"FLEX inspector, network log and phone driver · off in this build until turned on", SGKeyDeveloperTools);
    developerTools.symbol = @"wrench.and.screwdriver";
    developerTools.visible = ^BOOL { return SGFlexPresent(); };
    developerTools.changed = ^(BOOL on) {
        SGFlexApplyGate();
        if (on) SGFlexOpen();
    };
    SGModRow *otherMods = pageRow(@"Other mods", @"square.on.square", ^UIViewController *{ return SGOtherModsPage(); });
    otherMods.value = ^NSString *{ return SGEeveeSpotifyPresent() ? @"EeveeSpotify" : @"None"; };
    [sections addObject:SGSection(@"Advanced", @[
        pageRow(@"Premium, ads & privacy", @"crown", ^UIViewController *{ return SGAdsSettingsPage(); }),
        pageRow(@"Labs", @"testtube.2", ^UIViewController *{ return SGLabsPage(); }),
        developerTools,
        pageRow(@"All flags", @"flag", ^UIViewController *{ return SGAllFlagsPage(); }),
        otherMods,
    ])];

    // The update feed: which channel's releases are offered, and the team's alerts.
    SGModRow *channel = SGChoiceRow(@"Update channel", @"Only this channel's releases are offered",
                                     SGUpdateChannelKey, SGUpdateChannelChoices(), SGUpdateDefaultChannelIndex());
    channel.symbol = @"arrow.triangle.2.circlepath";
    channel.chosen = ^(NSInteger index) {
        (void)index;
        SGCheckForUpdate();
        [NSNotificationCenter.defaultCenter postNotificationName:SGModPageRedrawNotification object:nil];
    };
    SGModRow *alerts = SGSwitchRow(@"Alerts", @"Important notices from the PwEevee team", SGUpdateAlertsKey);
    alerts.symbol = @"bell";
    SGModRow *feedError = SGStatActionRow(@"Update feed", @"Tap to check GitHub again", ^NSString *{
        return SGUpdateFeedErrorText() ?: @"";
    }, ^{
        SGCheckForUpdate();
    });
    feedError.symbol = @"exclamationmark.triangle.fill";
    feedError.color = SGRed();
    feedError.visible = ^BOOL { return SGUpdateFeedErrorText().length > 0; };
    feedError.refreshOn = SGUpdateCheckedNotification;
    [sections addObject:SGSection(@"Updates", @[channel, alerts, feedError])];

    SGModRow *mod = pageRow(@"Mod", @"info.circle", ^UIViewController *{ return SGAboutPage(); });
    mod.value = ^NSString *{ return @(SG_VERSION); };
    // The check runs when this page opens; the row follows it, so a new release shows up without a restart.
    SGModRow *checkUpdates = SGActionRow(@"Check for updates", @"Asks GitHub now", ^{ SGCheckForUpdate(); });
    checkUpdates.symbol = @"arrow.clockwise";
    SGModRow *allReleases = SGLinkRow(@"All releases", @"Every build, on GitHub", SGReleasesURL);
    allReleases.symbol = @"list.bullet";
    [sections addObject:SGSection(@"About", @[mod, SGLatestReleaseRow(), checkUpdates, allReleases])];
    [sections addObject:SGReportSection()];
    return [[SGPwEeveeSettingsPage alloc] initWithSections:sections];
}

#pragma mark - row in the settings list

@interface SGModSettingsRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGModSettingsRow {
    UIImageView *_icon;
    UILabel *_title;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _icon = SGSymbolView(@"slider.horizontal.3", 20, UIImageSymbolWeightRegular, 24);
    _title = [UILabel new];
    _title.text = SGLocalized(@"PwEevee settings");
    _title.textColor = UIColor.whiteColor;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_icon, _title, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.font = SGTitleFont();
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, lead = self.drawer ? 4 : 0;
    _icon.frame = CGRectMake(12 + lead, (height - 24) / 2, 24, 24);
    _title.frame = CGRectMake(48 + lead, 0, width - 96, height);
    _chevron.frame = CGRectMake(width - 24, (height - 12) / 2, 12, 12);
    _chevron.hidden = self.drawer;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

static UINavigationController *navigationIn(UIViewController *page) {
    if ([page isKindOfClass:UINavigationController.class]) return (UINavigationController *)page;
    for (UIViewController *child in page.childViewControllers) {
        UINavigationController *found = navigationIn(child);
        if (found) return found;
    }
    return nil;
}

- (void)open {
    UIViewController *owner = nil;
    for (UIResponder *r = self; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UIViewController *presenting = self.drawer ? owner.presentingViewController : nil;
    if (presenting) {
        [presenting dismissViewControllerAnimated:YES completion:^{
            SGShowPage(navigationIn(presenting).topViewController ?: presenting, SGModSettingsPage());
        }];
        return;
    }
    SGShowPage(owner, SGModSettingsPage());
}

@end

// The tab bar's controller holds no stack itself; the selected tab's sits among its parent's children.
void SGOpenModSettings(UIView *source) {
    UIViewController *owner = nil;
    for (UIResponder *r = source; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UINavigationController *nav = nil;
    for (UIViewController *page = owner; page && !nav; page = page.parentViewController) nav = navigationIn(page);
    SGShowPage(nav.topViewController ?: SGTopController(), SGModSettingsPage());
}

static void placeRow(UICollectionView *list, SGModSettingsRow *row) {
    SGAdoptFonts(list, row);
    CGFloat bottom = list.contentSize.height;
    row.hidden = !row.drawer && bottom <= 0;
    row.frame = CGRectMake(0, row.drawer ? -kRowHeight : bottom, list.bounds.size.width, kRowHeight);

    UIEdgeInsets inset = list.contentInset;
    NSValue *applied = objc_getAssociatedObject(list, &kInsetKey);
    if (applied && UIEdgeInsetsEqualToEdgeInsets(inset, applied.UIEdgeInsetsValue)) return;
    if (row.drawer) inset.top += kRowHeight;
    else inset.bottom += kRowHeight;
    objc_setAssociatedObject(list, &kInsetKey, [NSValue valueWithUIEdgeInsets:inset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    list.contentInset = inset;
}

static SGModSettingsRow *ensureDrawerRow(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    if (!row) {
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        row.drawer = YES;
        objc_setAssociatedObject(list, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (row.superview != list) [list addSubview:row];
    return row;
}

static UIViewController *settingsListIn(UIViewController *page, Class kind) {
    if ([page isKindOfClass:kind]) return page;
    for (UIViewController *child in page.childViewControllers) {
        UIViewController *found = settingsListIn(child, kind);
        if (found) return found;
    }
    return nil;
}

static BOOL isSettingsRoot(UIViewController *list) {
    for (UIViewController *page in list.navigationController.viewControllers) {
        UIViewController *found = settingsListIn(page, list.class);
        if (found) return found == list;
    }
    return YES;
}


#pragma mark - the hooks' bodies

static UIColor *planBadgeColor(void) {
    if (!SGRedesignedUI()) return SGGreen();
    NSInteger rgb = SGInt(@"spotifyglass.redesign.accent", 0x37F200);
    if (rgb < 0 || rgb > 0xFFFFFF) return SGGreen();
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1];
}

static __weak UIView *sg_drawerRoot;
static char kPlanBadgeLabelKey;

static NSString *sidebarBadgeText(void) {
    NSString *text = [NSUserDefaults.standardUserDefaults stringForKey:SGKeySidebarBadgeText];
    return text.length ? text : @"PwEevee";
}

static BOOL isSidebarBadgeText(NSString *text) {
    return [text isEqualToString:@"Spotify Free"] || [text isEqualToString:@"Taurine"]
        || [text isEqualToString:@"PwEevee"] || [text isEqualToString:sidebarBadgeText()];
}

static BOOL isDrawerBadgeLabel(UILabel *label) {
    for (UIView *view = label; view; view = view.superview) {
        if (view == sg_drawerRoot ||
            [NSStringFromClass(view.class) containsString:@"SideDrawerListCollectionView"]) return YES;
    }
    return NO;
}

static BOOL isPlanBadgeLabel(UILabel *label) {
    return objc_getAssociatedObject(label, &kPlanBadgeLabelKey) != nil || isSidebarBadgeText(label.text);
}

static void stylePlanBadgeLabel(UILabel *label) {
    UIColor *color = planBadgeColor();
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [color getRed:&red green:&green blue:&blue alpha:&alpha];
    NSString *text = sidebarBadgeText();
    if (![label.text isEqualToString:text]) label.text = text;
    label.textColor = (0.2126 * red + 0.7152 * green + 0.0722 * blue) > 0.55 ? UIColor.blackColor : UIColor.whiteColor;
    label.backgroundColor = color;
    label.layer.backgroundColor = color.CGColor;
    label.layer.cornerRadius = MIN(8, CGRectGetHeight(label.bounds) / 2);
    label.clipsToBounds = YES;
    objc_setAssociatedObject(label, &kPlanBadgeLabelKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    CGRect labelBounds = label.bounds;
    for (UIView *badge = label.superview; badge && badge != sg_drawerRoot; badge = badge.superview) {
        CGRect labelFrame = [label convertRect:labelBounds toView:badge];
        if (badge.bounds.size.width > CGRectGetWidth(labelFrame) + 80 ||
            badge.bounds.size.height > CGRectGetHeight(labelFrame) + 32) break;
        badge.backgroundColor = color;
        badge.layer.backgroundColor = color.CGColor;
        badge.layer.cornerRadius = MIN(8, CGRectGetHeight(badge.bounds) / 2);
        badge.layer.masksToBounds = YES;
    }
}

static void updatePlanBadge(UIView *root) {
    SGForEachView(root, ^(UIView *view) {
        if (![view isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)view;
        if (!isPlanBadgeLabel(label)) return;
        stylePlanBadgeLabel(label);
    });
}


// The hooks below live in ModSettingsHooks.x, which is Logos; their bodies are here so this file is the whole page
// and row as they run, and can be compiled on its own.

// A settings list lays out after its controller: the root list gets the PwEevee row, the deeper ones have theirs
// taken away.
void SGSettingsListDidLayout(UIViewController *list) {
    BOOL root = isSettingsRoot(list);
    for (UIView *sub in list.view.subviews) {
        if (![sub isKindOfClass:UICollectionView.class]) continue;
        SGModSettingsRow *row = objc_getAssociatedObject(sub, &kRowKey);
        if (!root) {
            [row removeFromSuperview];
            objc_setAssociatedObject(sub, &kRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (row) continue;
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(sub, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sub addSubview:row];
    }
}

// Spotify writes the plan into a label and rebuilds it; the badge text follows whatever is stored.
void SGLabelDidSetText(UILabel *label, NSString *text) {
    if (![text isEqualToString:@"Spotify Free"] && ![text isEqualToString:@"Taurine"] &&
        ![text isEqualToString:@"PwEevee"]) return;
    if (!isDrawerBadgeLabel(label)) return;
    stylePlanBadgeLabel(label);
}

// Keep the drawer's plan badge and the PwEevee settings row current as Spotify rebuilds its view.
void SGDrawerListDidLayout(UIViewController *page) {
    sg_drawerRoot = page.view;
    updatePlanBadge(sg_drawerRoot);
    SGForEachView(sg_drawerRoot, ^(UIView *view) {
        if (![view isKindOfClass:UICollectionView.class] ||
            ![NSStringFromClass(view.class) containsString:@"SideDrawerListCollectionView"]) return;
        ensureDrawerRow((UICollectionView *)view);
    });
}

// The lists lay out after their controllers and again whenever their content changes.
void SGCollectionDidLayout(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    BOOL drawerList = [NSStringFromClass(list.class) containsString:@"SideDrawerListCollectionView"];
    if (drawerList) updatePlanBadge(list);
    if (!row && drawerList)
        row = ensureDrawerRow(list);
    if (row && row.superview != list) [list addSubview:row];
    if (row) placeRow(list, row);
}

void SGModSettingsHookSetup(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:SGSidebarBadgeTextDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        if (sg_drawerRoot) updatePlanBadge(sg_drawerRoot);
    }];
    SGRequireClasses(@[@"_TtC21Settings_PlatformImpl26SettingsListViewController", @"_TtC23SideDrawer_ListPageImpl18ListViewController"]);
    SGRegisterPages();
    SGCheckSigningOnce();
    SGCheckSigningExpiryOnce();
    SGDefaultIconOnce();
    SGFlexApplyGate();
    SGOtherModsYieldOnce();
}
