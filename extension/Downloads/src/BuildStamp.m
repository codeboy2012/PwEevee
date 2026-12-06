#import "BuildStamp.h"

#ifndef PWEEVEE_VERSION
#define PWEEVEE_VERSION "0.0.0"
#endif
#ifndef PWEEVEE_CODENAME
#define PWEEVEE_CODENAME "Unknown"
#endif

const char SAPwEeveeBuildStamp[] = "PwEevee Downloads " PWEEVEE_VERSION " (" PWEEVEE_CODENAME ")";
NSString *SAPBuildVersion(void) {
    NSString *codename = [@PWEEVEE_CODENAME stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    return [NSString stringWithFormat:@"%s · %@", PWEEVEE_VERSION, codename];
}
