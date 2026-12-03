#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Links.h"
#import "Wrapped.h"

// The two routes Spotify has shipped for the story. The in-process dispatcher is tried first because
// it keeps Spotify on the story instead of round-tripping through the system.
static NSURL *wrappedRoute(void) {
    return [NSURL URLWithString:@"spotify:datastories:wrapped"];
}

static NSURL *nativeWrappedRoute(void) {
    return [NSURL URLWithString:@"spotify:datastories:wrapped:native"];
}

static UIViewController *topController(void) {
    UIViewController *top = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden) continue;
            if (!top || window.isKeyWindow) top = window.rootViewController;
        }
    }
    while (top.presentedViewController) top = top.presentedViewController;
    return top;
}

static void sayHowToFindIt(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ sayHowToFindIt(); });
        return;
    }
    UIViewController *top = topController();
    if (!top || top.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could not open Wrapped"
        message:@"Open Spotify's search and enter spotify:datastories:wrapped. If Wrapped is live for your account, the story opens directly."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [top presentViewController:alert animated:YES completion:nil];
}

static void openWithSystem(NSURL *primary, NSURL *native) {
    [UIApplication.sharedApplication openURL:primary options:@{} completionHandler:^(BOOL opened) {
        if (opened) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [UIApplication.sharedApplication openURL:native options:@{} completionHandler:^(BOOL nativeOpened) {
                if (!nativeOpened) sayHowToFindIt();
            }];
        });
    }];
}

void SGRunSpotifyWrapped(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGRunSpotifyWrapped(); });
        return;
    }
    NSURL *primary = wrappedRoute(), *native = nativeWrappedRoute();
    if (SGOpenSpotifyURIInApp(primary)) return;
    if (SGOpenSpotifyURIInApp(native)) return;
    openWithSystem(primary, native);
}
