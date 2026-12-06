#import <dlfcn.h>
#import "Core/SGCore.h"
#import "Downloads.h"
#import "DownloadsBridge.h"

NSNotificationName const SGDownloadsDidChangeNotification = @"spotifyglass.downloads.changed";

Class<SGDownloadsCompanion> SGDownloadsCompanion(void) {
    Class found = NSClassFromString(@"SAPPwEeveeBridge");
    if (found && [found respondsToSelector:@selector(interfaceVersion)]
        && [(Class<SGDownloadsCompanion>)found interfaceVersion] >= 1) return (Class<SGDownloadsCompanion>)found;
    return nil;
}

BOOL SGDownloadsAvailable(void) { return SGDownloadsCompanion() != nil; }

BOOL SGDownloadsReloadEngine(void) {
    if (SGDownloadsCompanion()) return YES;
    // The normal load command is the first route. The explicit path is the repair: a re-signing tool or a
    // host that copied an old Frameworks folder can leave the dylib beside the app without a load command.
    NSString *frameworks = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks/SpotifyAudioProbe.dylib"];
    const char *paths[] = {frameworks.fileSystemRepresentation, "@rpath/SpotifyAudioProbe.dylib", NULL};
    for (int i = 0; paths[i]; i++) {
        void *handle = dlopen(paths[i], RTLD_NOW | RTLD_GLOBAL);
        if (handle && SGDownloadsCompanion()) {
            SGLog(@"downloads: engine loaded on demand from %s", paths[i]);
            return YES;
        }
        if (!handle) SGLog(@"downloads: engine load failed for %s: %s", paths[i], dlerror());
    }
    return NO;
}

NSString *SGDownloadsEngineVersion(void) {
    Class companion = SGDownloadsCompanion();
    if (companion && [companion respondsToSelector:@selector(engineVersion)])
        return [(Class<SGDownloadsCompanion>)companion engineVersion];
    return nil;
}

BOOL SGDownloadsActive(void) { return [SGDownloadsCompanion() downloadActive]; }

NSString *SGDownloadsSummary(void) {
    Class<SGDownloadsCompanion> companion = SGDownloadsCompanion();
    if (!companion) {
        NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        if (version.length && ![version isEqual:@"9.1.90"] && ![version isEqual:@"9.2.4"])
            return [NSString stringWithFormat:@"Downloads unavailable on Spotify %@", version];
        return @"Downloads engine isn't loaded";
    }
    return [companion downloadSummary] ?: @"No download started";
}

NSString *SGDownloadsUnavailableReason(void) {
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if ([version isEqual:@"9.1.90"] || [version isEqual:@"9.2.4"])
        return [NSString stringWithFormat:@"This copy is Spotify %@, but the Downloads engine is missing or could not load. Install a PwEevee IPA built with Downloads from the verified decrypted release. A tweak-only build or a build made with --no-downloads does not include the engine.", version];
    return [NSString stringWithFormat:@"This copy is Spotify %@. Downloads is currently verified only for the exact Spotify 9.1.90 and 9.2.4 builds, so other versions do not include it. Install a PwEevee IPA built with Downloads from one of those verified decrypted releases.", version.length ? version : @"(version unavailable)"];
}

NSString *SGDownloadsRowSummary(void) {
    if (!SGDownloadsAvailable()) return @"Unavailable";
    return SGDownloadsActive() ? @"Downloading" : @"Ready";
}
