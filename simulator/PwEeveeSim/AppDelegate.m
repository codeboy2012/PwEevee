// The window and the list of harnesses. Each row opens a real page of the tweak, built from the same sources the
// tweak ships, so what is looked at here is what the phone draws — with Spotify's own classes absent, the pages
// fall back to the values they were written against.
#import "AppDelegate.h"
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "App/ModSettings.h"
#import "Shared/Compatibility/Mods.h"

// The harness's own page, in SourcesDemo.m.
UIViewController *SGSimulatorSourcesPage(void);

@interface SGPwSimListController : UITableViewController
@end

@implementation SGPwSimListController {
    NSArray<NSArray<NSString *> *> *_rows;
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"PwEevee harness";
    _rows = @[
        @[@"Audio effects", @"The effects, presets, AutoEq headphones and the curve editors"],
        @[@"Sources", @"A page factory, brought in whole: order the sources, and the order is kept"],
        @[@"PwEevee settings", @"The page injected into Spotify's own settings, whole: every section and row"],
        @[@"EeveeSpotify settings", @"The integrated EeveeSpotify page: every switch, and the bundled version it reads"],
    ];
    return self;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"This app is the tweak's own sources in a plain UIKit shell. Spotify is not here, so nothing hooks "
            "anything: the pages draw with the defaults their code was written for.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    NSArray<NSString *> *row = _rows[(NSUInteger)indexPath.row];
    cell.textLabel.text = row[0];
    cell.detailTextLabel.text = row[1];
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UIViewController *page = nil;
    if (indexPath.row == 0) page = SGDSPSettingsPage();
    if (indexPath.row == 1) page = SGSimulatorSourcesPage();
    if (indexPath.row == 2) page = SGModSettingsPage();
    if (indexPath.row == 3) page = SGEeveeSettingsPage();
    if (!page) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Not in this harness yet"
                                                                       message:@"Add the page's sources to the project and a row here."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self.navigationController pushViewController:page animated:YES];
}
@end

@implementation SGPwSimAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    SGPwSimListController *list = [[SGPwSimListController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:list];
    navigation.navigationBar.prefersLargeTitles = YES;
    self.window.rootViewController = navigation;
    [self.window makeKeyAndVisible];
    // `-page audio` opens a page straight away, so a screenshot can be taken without a finger: the harness is
    // meant to be driven from a script as much as from Xcode.
    if ([NSProcessInfo.processInfo.arguments containsObject:@"-page"]) {
        NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
        NSString *page = arguments[[arguments indexOfObject:@"-page"] + 1];
        if ([page isEqualToString:@"audio"]) [navigation pushViewController:SGDSPSettingsPage() animated:NO];
        if ([page isEqualToString:@"sources"]) [navigation pushViewController:SGSimulatorSourcesPage() animated:NO];
        if ([page isEqualToString:@"settings"]) [navigation pushViewController:SGModSettingsPage() animated:NO];
        if ([page isEqualToString:@"eevee"]) [navigation pushViewController:SGEeveeSettingsPage() animated:NO];
    }
    SGLog(@"simulator: harness up");
    return YES;
}
@end
