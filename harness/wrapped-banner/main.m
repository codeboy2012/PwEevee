#import <UIKit/UIKit.h>
#import <os/log.h>
#import "Core/SGCore.h"
#import "Redesigned/Home/HomeWrapped.h"

static NSUInteger g_wrappedRoutes;

// The harness has no accent picker, but it does compile the real Wrapped launcher and records the route
// it asks for. A successful in-process route is enough to stop the system fallback.
UIColor *SGRAccentColor(void) { return nil; }
BOOL SGOpenSpotifyURIInApp(NSURL *uri) {
    g_wrappedRoutes++;
    return YES;
}

@interface SGAdjustedList : UICollectionView
@property (nonatomic) CGFloat extraTop;
@end

@implementation SGAdjustedList
- (UIEdgeInsets)adjustedContentInset {
    UIEdgeInsets inset = [super adjustedContentInset];
    inset.top += self.extraTop;
    return inset;
}
@end

static UIView *bannerIn(UIView *root) {
    for (UIView *view in root.subviews) {
        if ([NSStringFromClass(view.class) isEqualToString:@"SGRWrappedBanner"]) return view;
    }
    return nil;
}

@interface WrappedBannerTest : UIResponder <UIApplicationDelegate, UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation WrappedBannerTest

- (UISceneConfiguration *)application:(UIApplication *)app
    configurationForConnectingSceneSession:(UISceneSession *)session
    options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:nil sessionRole:session.role];
    configuration.delegateClass = self.class;
    return configuration;
}

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *page = [UIViewController new];
    page.view.frame = CGRectMake(0, 0, 402, 874);
    page.view.backgroundColor = UIColor.blackColor;

    UICollectionView *list = [[UICollectionView alloc] initWithFrame:page.view.bounds
                                                 collectionViewLayout:[UICollectionViewFlowLayout new]];
    list.backgroundColor = UIColor.blackColor;
    list.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    list.contentInset = UIEdgeInsetsMake(112, 0, 0, 0);
    list.contentOffset = CGPointMake(0, -112);
    [page.view addSubview:list];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 62, 402, 50)];
    [page.view addSubview:header];

    self.window.rootViewController = page;
    [self.window makeKeyAndVisible];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyWrappedBannerDismissed];
        SGRHomeWrappedBannerAttach(page, header);

        UIView *banner = bannerIn(page.view);
        NSCAssert(banner != nil, @"The banner must be added under the header");
        NSCAssert(banner.frame.origin.y == 124, @"The banner must sit 12pt under the header");
        NSCAssert(banner.frame.size.height == 96, @"The banner must keep its 96pt height");
        NSCAssert(banner.frame.size.width == 370, @"The banner must keep the page's 16pt margins");
        NSCAssert(fabs(list.contentInset.top - 236) < 0.5, @"The feed must begin below the banner");
        NSCAssert(fabs(list.contentOffset.y + 236) < 0.5, @"The top of the feed must move down with its inset");

        // Spotify can rewrite the inset after attachment; the list's own layout repairs it.
        list.contentInset = UIEdgeInsetsMake(0, 0, 0, 0);
        SGRHomeWrappedBannerAttachFromList(list, header);
        NSCAssert(fabs(list.contentInset.top - 236) < 0.5, @"A later list layout must restore the banner's space");

        SGRHomeWrappedBannerProgress(1);
        NSCAssert(banner.alpha < 0.01 && banner.hidden, @"Scrolling away must fade the banner");
        SGRHomeWrappedBannerProgress(0);
        NSCAssert(banner.alpha > 0.99 && !banner.hidden, @"Returning to the top must show the banner");
        NSCAssert(banner.userInteractionEnabled, @"The banner is tappable only at the top");

        [((UIControl *)banner) sendActionsForControlEvents:UIControlEventTouchUpInside];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            NSCAssert(SGRHomeWrappedBannerDismissed(), @"A tap must dismiss the banner for good");
            NSCAssert(g_wrappedRoutes == 1, @"A tap must ask the shared Wrapped launcher for one route");
            NSCAssert(banner.superview == nil, @"The dismissed banner must leave the page");
            NSCAssert(fabs(list.contentInset.top - 112) < 0.5, @"The feed must reclaim the banner's space");
            NSCAssert(fabs(list.contentOffset.y + 112) < 0.5, @"The top of the feed must move back up with its inset");
            SGRHomeWrappedBannerAttach(page, header);
            NSCAssert(bannerIn(page.view) == nil, @"A dismissed banner must not come back");

            // A first pass with no usable list must be retried once Home has one.
            [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyWrappedBannerDismissed];
            UIViewController *slow = [UIViewController new];
            slow.view.frame = CGRectMake(0, 0, 402, 874);
            UICollectionView *slowList = [[UICollectionView alloc] initWithFrame:CGRectMake(0, 0, 402, 100)
                                                              collectionViewLayout:[UICollectionViewFlowLayout new]];
            slowList.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
            [slow.view addSubview:slowList];
            UIView *slowHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 62, 402, 50)];
            [slow.view addSubview:slowHeader];
            SGRHomeWrappedBannerAttach(slow, slowHeader);
            NSCAssert(bannerIn(slow.view) == nil, @"A zero-height list must wait for its real size");
            slowList.frame = slow.view.bounds;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                NSCAssert(bannerIn(slow.view) != nil, @"The banner must attach on a later pass");

                // A safe area makes adjustedContentInset taller than contentInset. At rest the list
                // must sit at -adjusted, and the banner must still be fully shown.
                UIViewController *safe = [UIViewController new];
                safe.view.frame = CGRectMake(0, 0, 402, 874);
                SGAdjustedList *safeList = [[SGAdjustedList alloc] initWithFrame:safe.view.bounds
                                                              collectionViewLayout:[UICollectionViewFlowLayout new]];
                safeList.extraTop = 20;
                safeList.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
                safeList.contentInset = UIEdgeInsetsMake(112, 0, 0, 0);
                safeList.contentOffset = CGPointMake(0, -132);
                [safe.view addSubview:safeList];
                UIView *safeHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 62, 402, 50)];
                [safe.view addSubview:safeHeader];
                SGRHomeWrappedBannerAttach(safe, safeHeader);
                NSCAssert(fabs(safeList.contentInset.top - 236) < 0.5, @"The safe-area list must reserve the banner's space");
                NSCAssert(fabs(safeList.contentOffset.y + 256) < 0.5, @"The safe-area list must rest at -adjustedContentInset");
                UIView *safeBanner = bannerIn(safe.view);
                NSCAssert(safeBanner != nil && safeBanner.alpha > 0.99, @"A safe-area inset must not fade the banner at rest");

                os_log(OS_LOG_DEFAULT, "[wrapped-banner-test] PASS: frame, inset, scroll fade, tap dismissal, launch once, attach retry, safe-area rest");
                exit(0);
            });
        });
    });
}

@end

__attribute__((constructor(101))) static void setRedesign(void) {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGKeyRedesign];
}

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(WrappedBannerTest.class)); }
}
