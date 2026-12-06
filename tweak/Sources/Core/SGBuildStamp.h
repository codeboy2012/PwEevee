#import <Foundation/Foundation.h>

// The version and codename this build was compiled with. SG_VERSION and SG_CODENAME are passed by
// tweak/Makefile; the stamp string is kept in the dylib so an installed binary can be identified.
NSString *SGBuildVersion(void);
// The host app's version (9.2.4 in this package), read from its Info.plist rather than repeated in page copy.
NSString *SGSpotifyVersion(void);
NSString *SGBuildCodename(void);

extern const char SGPwEeveeBuildStamp[];
