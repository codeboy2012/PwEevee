#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Mods.h"

#pragma mark - what is in the app

// Only loaded code counts, never a resource file's name: an IPA can keep EeveeSpotify's icons after its
// dylib is gone. EeveeSpotify ships as EeveeSpotify.dylib, but an IPA builder can rename it or wrap it as
// EeveeSpotify.framework, so its Swift settings page, which every fork keeps under the module
// EeveeSpotify, counts as well. It may load after the mod, so a NO is asked again once more images load.
BOOL SGEeveeSpotifyInjected(void) {
    static BOOL found;
    static uint32_t looked;
    uint32_t images = _dyld_image_count();
    if (found) return YES;
    // A NO is only good until another image loads: EeveeSpotify can register after our first request.
    if (images == looked) return NO;
    looked = images;
    if (objc_getClass("_TtC12EeveeSpotify27EeveeSettingsViewController") != Nil) found = YES;
    for (uint32_t i = 0; i < images && !found; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        NSString *path = @(name);
        NSString *file = path.lastPathComponent;
        if ([file hasPrefix:@"EeveeSpotify"]
            && ([file.pathExtension isEqualToString:@"dylib"] || [path containsString:@".framework/"])) found = YES;
    }
    if (found) SGLog(@"other mods: EeveeSpotify is injected");
    return found;
}

// Ownership is about code, not a setting left behind by a removed tweak. A bundled dylib and its
// bundle are both beside Spotify's executable; the injected image covers an external installation.
BOOL SGEeveeSpotifyInBuild(void) {
    static BOOL inBuild, checkedFiles;
    if (inBuild) return YES;
    if (SGEeveeSpotifyInjected()) return (inBuild = YES);
    if (checkedFiles) return NO;
    checkedFiles = YES;
    NSString *app = NSBundle.mainBundle.bundlePath;
    NSFileManager *files = NSFileManager.defaultManager;
    inBuild = app && ([files fileExistsAtPath:[app stringByAppendingPathComponent:@"EeveeSpotify.bundle"]]
                   || [files fileExistsAtPath:[app stringByAppendingPathComponent:@"Frameworks/EeveeSpotify.dylib"]]);
    if (inBuild) SGLog(@"other mods: EeveeSpotify is in this app build");
    return inBuild;
}

BOOL SGEeveeSpotifyPresent(void) {
    // A NO from the first request is not final: EeveeSpotify can load after it, and deciding too
    // early used to leave PwEevee buffering a bootstrap Eevee also buffered. Loaded code is asked
    // again each time; the disk/defaults checks are done once, since an external copy's bundle is
    // already on disk when its dylib is still waiting to register.
    static BOOL present, checkedFiles;
    if (present) return YES;
    if (SGEeveeSpotifyInBuild()) {
        present = YES;
    } else {
        NSArray *bundled = NSBundle.mainBundle.infoDictionary[@"PwEeveeBundledMods"];
        if ([bundled isKindOfClass:NSArray.class] && [bundled containsObject:@"EeveeSpotify"]) present = YES;
    }
    if (!present && !checkedFiles) {
        checkedFiles = YES;
        NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
        NSString *app = NSBundle.mainBundle.bundlePath;
        NSFileManager *files = NSFileManager.defaultManager;
        // The IPA pipeline puts both beside Spotify's executable. PwEeveeBundledMods is the fast
        // path, but these files still identify the copy if an older injection plist lost that key.
        present = [store objectForKey:@"EeveeSpotify_LastBannerVersion"] != nil
               || (app && [files fileExistsAtPath:[app stringByAppendingPathComponent:@"EeveeSpotify.bundle"]])
               || (app && [files fileExistsAtPath:[app stringByAppendingPathComponent:@"Frameworks/EeveeSpotify.dylib"]])
               || [files fileExistsAtPath:@"/Library/Application Support/EeveeSpotify.bundle"]
               || [files fileExistsAtPath:@"/var/jb/Library/Application Support/EeveeSpotify.bundle"];
    }
    if (present) SGLog(@"other mods: EeveeSpotify is in the app");
    return present;
}
