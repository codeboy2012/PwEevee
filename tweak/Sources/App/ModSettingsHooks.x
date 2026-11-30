// The Logos half of the settings page: four hooks and the constructor. Everything they run is in ModSettings.m, so
// the page and its row are one file that both the tweak and the simulator harness compile.
#import "App/ModSettings.h"
#import "App/About/About.h"

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGSettingsListDidLayout((UIViewController *)self);
}
%end

%hook UILabel
- (void)setText:(NSString *)text {
    %orig;
    SGLabelDidSetText(self, text);
}
%end

%hook _TtC23SideDrawer_ListPageImpl18ListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGDrawerListDidLayout((UIViewController *)self);
}
%end

%hook UICollectionView
- (void)layoutSubviews {
    %orig;
    SGCollectionDidLayout(self);
}
%end

%ctor {
    %init;
    // The same guard for builds without the downloads probe: EeveeSpotify 7.5.0's bootstrap
    // rewrite hangs Spotify 9.1.90's launch, and every other Eevee feature works without it.
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"eeveeHasPatchedBootstrap"];
    SGModSettingsHookSetup();
    SGStartUpdateChecks();
}
