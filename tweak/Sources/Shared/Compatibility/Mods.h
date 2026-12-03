// The other mods that can share Spotify with PwEevee: their settings, and the ones PwEevee takes over.
//
// EeveeSpotify (com.eevee.spotify, a MobileSubstrate tweak) reads UserDefaults.standard, so its switches can
// be read and written from here without its code.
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

// Settings › Other mods: a page per mod.
UIViewController *SGOtherModsPage(void);

// PwEevee is the main mod: the settings PwEevee also has are switched off in the other mod on every
// launch and its page keeps them greyed out, unless duplicate mods are allowed. Runs at launch, after the
// settings are loaded.
void SGOtherModsYieldOnce(void);

// Whether the person allowed the other mod to keep settings PwEevee also has. Off by default: the
// switches for those are forced off and locked. Turning it on takes a second confirmation, and bug
// reports filed with it on are closed as invalid.
BOOL SGOtherModsDuplicatesAllowed(void);

// Posted on the main thread when a switch here changes another mod's settings.
extern NSNotificationName const SGOtherModsChangedNotification;
