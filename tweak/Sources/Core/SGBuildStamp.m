#import "SGBuildStamp.h"

#ifndef SG_VERSION
#define SG_VERSION "0.0.0"
#endif
#ifndef SG_CODENAME
#define SG_CODENAME "Unknown"
#endif

const char SGPwEeveeBuildStamp[] = "PwEevee " SG_VERSION " (" SG_CODENAME ")";

NSString *SGSpotifyVersion(void) {
    return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
}

NSString *SGBuildVersion(void) {
    return @SG_VERSION;
}

NSString *SGBuildCodename(void) {
    return [@SG_CODENAME stringByReplacingOccurrencesOfString:@"_" withString:@" "];
}
