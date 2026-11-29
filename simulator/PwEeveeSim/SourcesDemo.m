// The second page in the harness, and the pattern for bringing one in: Settings/SGSourcesPage.m is a plain page
// factory with no Spotify and no Logos in it, so it drops into this target with nothing stubbed. A page that does
// reach for the app's own state takes its stand-ins in stubs.m instead — either way the page itself is untouched.
#import <UIKit/UIKit.h>
#import "Settings/SGSourcesPage.h"

UIViewController *SGSimulatorSourcesPage(void) {
    NSArray<SGSource *> *all = @[
        [SGSource sourceWithKey:@"lyrics" name:@"Lyrics" detail:@"Synced words from LRCLIB"],
        [SGSource sourceWithKey:@"artwork" name:@"Animated artwork" detail:@"Cover video from Apple Music"],
        [SGSource sourceWithKey:@"local" name:@"Local files" detail:@"Read from the app's own folder"],
        [SGSource sourceWithKey:@"auto" name:@"Auto" detail:@"Picks the first source that answers"],
    ];
    // There is no Spotify here, so the order lives in the harness's own defaults: drag a row, reopen the page, the
    // order is still there, which is what the page's callbacks are for.
    return SGSourcesPageMake(@"Sources", @"What the tweak asks, in the order it asks them.", all,
                             ^NSArray<NSString *> * {
        NSArray<NSString *> *kept = [NSUserDefaults.standardUserDefaults arrayForKey:@"sim.sources"];
        return kept ?: @[@"lyrics", @"artwork", @"local", @"auto"];
    }, ^(NSArray<NSString *> *keys) {
        [NSUserDefaults.standardUserDefaults setObject:keys forKey:@"sim.sources"];
    });
}
