// About: the update.json feed on GitHub, the channel each person follows, and the team's alerts.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

extern NSString *const SGUpdateCheckedNotification;   // on the main thread, after a feed check ends either way

// update.json's stable, nightly, alpha and rc versions are picked by the channel in Mod Settings.
extern NSString *const SGUpdateChannelKey;   // SGInt: 0 stable, 1 beta (alpha, nightly, rc and stable)
extern NSString *const SGUpdateAlertsKey;    // switch: on until switched off

@interface SGUpdateRelease : NSObject
@property (nonatomic, copy) NSString *version;   // without a tag's v
@property (nonatomic, copy) NSString *tag;       // the GitHub tag, with its v
@property (nonatomic, copy) NSString *page;      // the release page, from the feed
@property (nonatomic, copy) NSString *download;  // the IPA asset, nil when the release carries none
@property (nonatomic, copy) NSString *notes;     // the short "what's new"
@property (nonatomic, copy) NSArray<NSDictionary *> *install;   // {title, url}: SideStore, LiveContainer, ...
@end

SGUpdateRelease *SGUpdateNewestRelease(void);   // the newest release the selected channel carries, nil before a feed lands
NSString *SGUpdateVersion(void);                // nil unless that release is newer than this build
NSString *SGUpdateFeedErrorText(void);          // nil after a successful check; shown only in Mod Settings
NSArray<NSString *> *SGUpdateChannelChoices(void);
NSInteger SGUpdateDefaultChannelIndex(void);    // the channel this build belongs to
void SGCheckForUpdate(void);
void SGStartUpdateChecks(void);                 // launch: fetch after the UI is up, for the alerts popup
BOOL SGUpdateIsChecking(void);                  // YES while the GitHub feed request is in flight
NSString *SGUpdateLastCheckText(void);          // "Asking GitHub…", a relative last-check time, or the error
void SGShowRelease(SGUpdateRelease *release);   // notes + download/install buttons; the release page when nil
UIViewController *SGContributorsPage(void); // Contributors.m: everyone GitHub lists for the repository

extern NSString *const SGSigningHelpURL;
NSString *SGSigningAppIdentifier(void);      // App ID without the team prefix, nil if unreadable
BOOL SGSigningOpensFromLockScreen(void);     // YES when unreadable, so a build that works stays quiet
SGModRow *SGSigningWarningRow(void);          // nil while the signature is sound
void SGCheckSigningOnce(void);
// The sideloading profile's ExpirationDate: nil when the app carries none (TrollStore, Xcode install).
NSDate *SGSigningExpiryDate(void);
NSInteger SGSigningDaysLeft(void);            // NSIntegerMax without a profile, 0 once it has run out
NSString *SGSigningExpiryText(void);          // "3 Dec 2026 at 14:32 · 6 days left"
SGModRow *SGSigningExpiryRow(void);           // the date, or a warning while two days or fewer are left
void SGCheckSigningExpiryOnce(void);          // launch: says so once a day inside those two
void SGShowSigningFixIfPending(void);   // the sheet the tour held back, if any
// The Misc switch (App/ModSettings.x) hides both the settings banner and the once-per-signature alert.
#define SGKeyHideSigningWarning @"spotifyglass.hide.signingWarning"
// AppIcon.m: set once an icon has been chosen, so the build's own default is applied only to a copy nobody
// has picked an icon on yet.
#define SGKeyIconChosen @"spotifyglass.appIcon.chosen"

void SGExportSettings(void);
void SGImportSettings(void);

// AppIcon.m: the row that opens the list of app icons, nil in a build without them (scripts/app-icons.sh).
SGModRow *SGAppIconRow(void);
// AppIcon.m: the icon a fresh copy wears before anybody picks one — Winter — applied once, at launch.
void SGDefaultIconOnce(void);
// CustomIcon.m: the editor for the person's own icon, and the picture it last made (shown in the list).
UIViewController *SGCustomIconPage(void);
NSString *SGCustomIconPreviewPath(void);

// Where the running build sits against the newest release, and where to say what is wrong with it.
extern NSString *const SGReleasesURL;   // every release, on GitHub
extern NSString *const SGIssuesURL;     // a new issue
NSString *SGSupportEmail(void);         // the address the build's problems go to, and the only one used
BOOL SGIsPrereleaseBuild(void);         // alpha, beta, nightly or dev in this build's version
void SGOpenIssueEmail(void);            // a mail draft carrying this build's details
SGModRow *SGLatestReleaseRow(void);     // "Latest release", live: it refreshes when a check ends
// GitHub and email, with what to know about *.dpdns.org filtering before writing.
SGModSection *SGReportSection(void);

UIViewController *SGAboutPage(void);   // the Mod page
UIViewController *SGMaintenancePage(void);
UIViewController *SGSettingsBackupPage(void);   // Maintenance.m: the mode switch and the resets
UIViewController *SGDeviceLogsPage(void);
