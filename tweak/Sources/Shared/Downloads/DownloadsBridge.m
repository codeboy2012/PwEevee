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
