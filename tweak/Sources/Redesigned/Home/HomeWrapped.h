#import <UIKit/UIKit.h>

// The Wrapped banner belongs to the redesigned Home. It is added under the Home header, the feed is
// inset past it, and it fades as the page scrolls. Tapping it stores the dismissal for good and opens
// the shared Wrapped story route.
extern NSString *const SGRKeyWrappedBannerDismissed;

// Called on every Home layout with the header whose lower edge the banner sits under. Does nothing
// once the banner has been dismissed.
void SGRHomeWrappedBannerAttach(UIViewController *page, UIView *header);

// The same attachment from the Home list's own layout pass, for a list that gets its size after the
// page first laid itself out. The page is found through the list's responder chain.
void SGRHomeWrappedBannerAttachFromList(UIScrollView *list, UIView *header);

// 0 at the top of Home, 1 after the header has scrolled away. The banner follows the title out.
void SGRHomeWrappedBannerProgress(CGFloat progress);

// YES once the banner has been tapped away, across launches.
BOOL SGRHomeWrappedBannerDismissed(void);
