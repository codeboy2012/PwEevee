#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"
#import "App/Onboarding/Onboarding.h"

static SGModRow *withSymbol(SGModRow *row, NSString *symbol) {
    row.symbol = symbol;
    return row;
}

// Build details, contributors, settings backup, and the Maintenance page with the mode switch and resets.
UIViewController *SGAboutPage(void) {
    NSString *spotify = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
    NSMutableArray<SGModSection *> *sections = [NSMutableArray arrayWithObject:SGSection(nil, @[
        SGStatRow(@"Version", ^NSString *{ return @(SG_VERSION); }),
        SGStatRow(@"Spotify", ^NSString *{ return spotify; }),
    ])];
    SGModRow *expiry = SGSigningExpiryRow();
    if (expiry) [sections addObject:SGSection(nil, @[expiry])];
    SGModRow *appIcon = SGAppIconRow();
    if (appIcon) [sections addObject:SGSection(nil, @[withSymbol(appIcon, @"app")])];
    [sections addObjectsFromArray:@[
        SGSection(nil, @[
            withSymbol(SGPageRow(@"Contributors", ^UIViewController *{ return SGContributorsPage(); }), @"person.2"),
            withSymbol(SGPageRow(@"Device logs", ^UIViewController *{ return SGDeviceLogsPage(); }), @"list.bullet.rectangle"),
            withSymbol(SGActionRow(@"Welcome tour", nil, ^{ SGShowOnboarding(); }), @"map"),
        ]),
        SGSection(nil, @[
            withSymbol(SGActionRow(@"Export settings", nil, ^{ SGExportSettings(); }), @"square.and.arrow.up"),
            withSymbol(SGActionRow(@"Import settings", nil, ^{ SGImportSettings(); }), @"square.and.arrow.down"),
        ]),
        SGSection(nil, @[
            withSymbol(SGPageRow(@"Maintenance", ^UIViewController *{ return SGMaintenancePage(); }), @"wrench.and.screwdriver"),
        ]),
    ]];
    return [[SGModPage alloc] initWithTitle:@"Mod" intro:nil sections:sections footer:nil];
}
