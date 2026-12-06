// The PwEevee settings page as Spotify is given it, and the entry points its Logos hooks call. The page, its row and
// those bodies are in ModSettings.m, which is plain ObjC: the simulator harness compiles the same file, so what is
// looked at there is the page a phone shows, not a copy of it.
#import <UIKit/UIKit.h>

// The page itself: what the settings row opens.
UIViewController *SGModSettingsPage(void);

// Called from ModSettingsHooks.x, after the original method.
void SGSettingsListDidLayout(UIViewController *list);
void SGSettingsListWillAppear(UIViewController *list);
void SGLabelDidSetText(UILabel *label, NSString *text);
void SGDrawerListDidLayout(UIViewController *page);
void SGCollectionDidLayout(UICollectionView *list);
// The %ctor's work: the sidebar badge observer, the class check and the one-off starts.
void SGModSettingsHookSetup(void);
