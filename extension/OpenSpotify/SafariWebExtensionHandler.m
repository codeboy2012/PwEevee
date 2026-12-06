#import <Foundation/Foundation.h>
#import <SafariServices/SafariServices.h>

#ifndef PWEEVEE_VERSION
#define PWEEVEE_VERSION "0.0.0"
#endif
__attribute__((used)) static const char SGSafariBuildVersion[] = PWEEVEE_VERSION;

// All routing stays in the web extension. No native messaging or network access is needed.
@interface PwEeveeSafariWebExtensionHandler : NSObject <NSExtensionRequestHandling>
@end
@implementation PwEeveeSafariWebExtensionHandler
- (void)beginRequestWithExtensionContext:(NSExtensionContext *)context {
    [context completeRequestReturningItems:@[] completionHandler:nil];
}
@end
