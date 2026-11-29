#import <UIKit/UIKit.h>
#import "AudioEffects.h"

UIViewController *SGDSPSettingsPage(void);
// The presets (a few effects over a reset, or everything of your own saved as one) and AutoEq's
// headphones. Both are rows under the effects' switch; Manual mode brings the cards out beside them.
UIViewController *SGDSPPresetsPage(void);
UIViewController *SGDSPHeadphonesPage(void);
// What the Mod Settings row reads out: Off, On, or how many effects are on.
NSString *SGDSPSummary(void);

// The pages the effects' rows push (AudioEffectsLibraryPage.m).
UIViewController *SGDSPLibraryPage(SGDSPFileKind kind);
UIViewController *SGDSPGraphicEqPage(void);
// The choice of a file effect's library, "None" when there is none.
NSString *SGDSPChosenFile(SGDSPFileKind kind);
