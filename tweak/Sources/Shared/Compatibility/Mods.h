// EeveeSpotify is the one mod inside PwEevee. Its switches live in PwEevee's settings, written straight to
// the defaults it reads; there is no second mod page and no duplicate setting mode.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Whether EeveeSpotify's code is loaded in this process. Asked again while no image is found, since an
// IPA builder can load it after the mod.
BOOL SGEeveeSpotifyInjected(void);

// EeveeSpotify's own reading of an environment switch: only 1, true, yes or y (any case) is on.
BOOL SGEeveeEnvFlag(NSString *name);

// Whether EeveeSpotify's code is loaded from this app or is present in the app bundle. Unlike
// SGEeveeSpotifyPresent, stale defaults and an uninstalled tweak's files elsewhere do not count.
BOOL SGEeveeSpotifyInBuild(void);

// Whether the mod is in this Spotify process: its loaded code, its defaults or its installed bundle.
BOOL SGEeveeSpotifyPresent(void);

// EeveeSpotify's Settings tab, mirrored in PwEevee: Listening, Looks and Advanced pages write its own
// UserDefaults keys, including its Codable groups; the original page stays available for resets and the
// runtime flag browser.
UIViewController *SGEeveeSettingsPage(void);

// The full searchable flag list, writing EeveeSpotify's own flag override dictionary.

// The version of the EeveeSpotify payload this build carries, for copy that names it.
NSString *SGEeveeSpotifyVersion(void);

// A string from the EeveeSpotify bundle this build ships, in the app's current language. Nil when the
// bundle or key is absent.
NSString *SGEeveeLocalizedString(NSString *key);

// PwEevee owns the AMOLED setting, so EeveeSpotify's copy is kept off on every launch. The playlist
// download and the privacy switches are EeveeSpotify's own and are left as the person sets them.
void SGEeveeYieldOnce(void);

// Posted after PwEevee changes an EeveeSpotify setting, so a visible page can redraw its rows.
extern NSNotificationName const SGEeveeSettingsChangedNotification;

// EeveeSpotify injects its own Settings row and gear button into Spotify's Settings page. PwEevee owns
// its switches now, so those entry points are removed after each layout; PwEevee's row and every other
// navigation item are left alone.
void SGEeveeRemoveSettingsEntry(UIViewController *page);
void SGEeveeRemoveSettingsRow(UIView *root);
