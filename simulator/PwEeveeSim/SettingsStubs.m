// The pages the PwEevee settings page opens, and the few values it reads, for the pages this target does not
// compile. ModSettings.m itself is the real one — the same file Spotify runs — so the list below is the phone's
// list, section for section; a row whose page is not here yet opens a page that says so rather than doing nothing.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "App/About/About.h"
#import "App/Pages.h"
#import "Shared/Compatibility/Mods.h"
#import "Diagnostics/FlexGate.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/Downloads/Downloads.h"
#import "Shared/Flags/Flags.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/Player/PlayerSettings.h"
#import "Shared/Sing/SGSingModel.h"
#import "Native/Home/Home.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Lyrics/Sing.h"
#import "Shared/StatsFM/StatsFMPage.h"

static UIViewController *notInHarness(NSString *title) {
    return [[SGModPage alloc] initWithTitle:title
                                      intro:@"This page is not in the harness yet. Add its sources to make-xcodeproj.py "
                                            "and it draws here exactly as it does on the phone."
                                   sections:@[]
                                     footer:nil];
}

#pragma mark - the pages

UIViewController *SGAboutPage(void) { return notInHarness(@"Mod"); }
UIViewController *SGAdsSettingsPage(void) { return notInHarness(@"Premium, ads & privacy"); }
UIViewController *SGAllFlagsPage(void) { return notInHarness(@"All flags"); }
UIViewController *SGAppearanceSettingsPage(void) { return notInHarness(@"Appearance"); }
UIViewController *SGAutoMixSettingsPage(void) { return notInHarness(@"AutoMix"); }
UIViewController *SGDownloadsSettingsPage(void) { return notInHarness(@"Downloads"); }
UIViewController *SGHeadGesturesSettingsPage(void) { return notInHarness(@"AirPods gestures"); }
UIViewController *SGHomeSettingsPage(void) { return notInHarness(@"Home & Library"); }
UIViewController *SGLabsPage(void) { return notInHarness(@"Labs"); }
UIViewController *SGListeningStatsPage(void) { return notInHarness(@"Listening stats"); }
UIViewController *SGLiveActivitySettingsPage(void) { return notInHarness(@"Live Activity"); }
UIViewController *SGLockScreenSettingsPage(void) { return notInHarness(@"Lock Screen"); }
UIViewController *SGLyricsSettingsPage(void) { return notInHarness(@"Lyrics"); }
UIViewController *SGNavbarPage(void) { return notInHarness(@"Navbar"); }
UIViewController *SGPlayerSettingsPage(void) { return notInHarness(@"Player"); }
UIViewController *SGRAlbumSettingsPage(void) { return notInHarness(@"Albums"); }
UIViewController *SGRArtistSettingsPage(void) { return notInHarness(@"Artists"); }
UIViewController *SGRKaraokeSettingsPage(void) { return notInHarness(@"Karaoke"); }
UIViewController *SGVibrationsSettingsPage(void) { return notInHarness(@"Vibrations"); }

#pragma mark - what the rows read

// The rows' second lines, as the phone words them when nothing is running.
NSString *SGAutoMixStatus(void) { return @"Off"; }
NSString *SGDownloadsRowSummary(void) { return @"Off"; }
NSString *const SGKeyLanguage = @"simulator.language";
NSString *SGLocalized(NSString *english) { return english; }
NSArray<NSString *> *SGLanguageChoices(void) { return @[@"System", @"English", @"Japanese", @"Turkish"]; }
void SGShowRelease(SGUpdateRelease *release) {}
UIViewController *SGStatsFMSettingsPage(void) { return notInHarness(@"stats.fm"); }
NSNotificationName const SGStatsFMAccountDidChangeNotification = @"simulator.statsFmAccount";
NSString *SGStatsFMUsername(void) { return nil; }
NSString *SGLiveActivitySummary(void) { return @"Off"; }
NSString *SGRKaraokeSummary(void) { return @"Off"; }
NSString *SGUpdateVersion(void) { return nil; }
SGUpdateRelease *SGUpdateNewestRelease(void) { return nil; }
NSString *const SGUpdateChannelKey = @"simulator.updateChannel";
NSString *const SGUpdateAlertsKey = @"simulator.updateAlerts";
NSArray<NSString *> *SGUpdateChannelChoices(void) { return @[@"Stable", @"Beta"]; }
NSInteger SGUpdateDefaultChannelIndex(void) { return 1; }
NSString *SGUpdateFeedErrorText(void) { return nil; }
BOOL SGUpdateIsChecking(void) { return NO; }
NSString *SGUpdateLastCheckText(void) { return @"Not checked yet"; }
void SGStartUpdateChecks(void) {}

// No Spotify dispatcher in the harness; the Wrapped row falls back to the system opener.
BOOL SGOpenSpotifyURI(NSURL *uri) { return NO; }
BOOL SGOpenSpotifyURIInApp(NSURL *uri) { return NO; }

// Nothing here can be in another app's process, and FLEX is not in this build.
BOOL SGEeveeSpotifyPresent(void) { return YES; }
// No Appearance setting in the harness; SGRTokens then uses its amber accent.
UIColor *SGRAccentColor(void) { return nil; }
BOOL SGEeveeSpotifyInBuild(void) { return YES; }
BOOL SGFlexPresent(void) { return NO; }
void SGFlexApplyGate(void) {}
void SGFlexOpen(void) {}

// The one-off starts the tweak runs at launch: nothing to start in a harness.
void SGCheckForUpdate(void) {}
void SGCheckSigningOnce(void) {}
void SGCheckSigningExpiryOnce(void) {}
void SGDefaultIconOnce(void) {}

// No profile, so no expiry and no warning: the same answer the phone gives a TrollStore or Xcode install.
NSInteger SGSigningDaysLeft(void) { return NSIntegerMax; }
SGModRow *SGSigningWarningRow(void) { return nil; }
SGModRow *SGSigningExpiryRow(void) { return nil; }

SGModRow *SGLatestReleaseRow(void) {
    SGModRow *row = SGLinkRow(@"Latest release", @"Every build, on GitHub", SGReleasesURL);
    row.symbol = @"tag";
    return row;
}

SGModSection *SGReportSection(void) {
    return SGSection(@"Report", @[SGLinkRow(@"Report a problem", @"A new issue, on GitHub", SGIssuesURL)]);
}

#pragma mark - what the rows listen to

NSString *const SGReleasesURL = @"https://github.com/PwEevee/PwEevee/releases";
NSString *const SGIssuesURL = @"https://github.com/codeboy2012/PwEevee/issues/new?template=0-bug_report_mobile.md";
NSString *const SGUpdateCheckedNotification = @"simulator.updateChecked";
NSNotificationName const SGSidebarBadgeTextDidChangeNotification = @"simulator.sidebarBadgeText";
NSNotificationName const SGAutoMixStatusDidChangeNotification = @"simulator.autoMixStatus";
NSNotificationName const SGDownloadsDidChangeNotification = @"simulator.downloads";
NSNotificationName const SGSingModelDidChangeNotification = @"simulator.singModel";
