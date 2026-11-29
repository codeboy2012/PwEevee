// The simulator harness's entry point: an ordinary UIKit app, so the tweak's own pages and views can be opened,
// poked at and changed without Spotify, a phone or a signature.
#import <UIKit/UIKit.h>
#import "AppDelegate.h"

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(SGPwSimAppDelegate.class));
    }
}
