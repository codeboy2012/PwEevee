// The EeveeSpotify surfaces PwEevee used to hand back to EeveeSpotify's own Settings tab:
// the tab bar order/hidden editor, its custom URI list and Full Reset.
// Each reads and writes EeveeSpotify's own keys, so no EeveeSpotify page has to open.
#import <UIKit/UIKit.h>

UIViewController *SGEeveeTabBarOrderPage(void);
UIViewController *SGEeveeCustomTabsPage(void);

UIViewController *SGEeveeFullResetPage(void);
