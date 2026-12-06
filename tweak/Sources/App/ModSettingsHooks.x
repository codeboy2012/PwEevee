// The Logos half of the settings page: four hooks and the constructor. Everything they run is in ModSettings.m, so
// the page and its row are one file that both the tweak and the simulator harness compile.
#import "App/ModSettings.h"
#import "App/About/About.h"
#import "Shared/Compatibility/Mods.h"

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SGSettingsListWillAppear((UIViewController *)self);
}

- (void)viewDidLayoutSubviews {
    %orig;
    SGSettingsListDidLayout((UIViewController *)self);
}
%end

// EeveeSpotify also has fallback hooks for these two controllers. If Spotify 9.2.4 reaches Settings
// through one of them, its gear would otherwise come back on viewWillAppear.
%hook SettingsViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SGSettingsListWillAppear((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    SGEeveeRemoveSettingsEntry((UIViewController *)self);
}
%end

%hook RootSettingsViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SGSettingsListWillAppear((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    SGEeveeRemoveSettingsEntry((UIViewController *)self);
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
    SGModSettingsHookSetup();
    SGStartUpdateChecks();
}
