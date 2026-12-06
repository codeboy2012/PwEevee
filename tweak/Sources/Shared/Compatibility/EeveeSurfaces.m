// The last EeveeSpotify surfaces PwEevee used to open in EeveeSpotify's own Settings tab.
//
// Tab Bar: EeveeSpotify records the tab names it built in eeveeKnownTabs. The order editor writes the same
// `order` and `hidden` arrays its own editor writes, preserving entries this build does not know (custom tabs
// and tabs added by a later EeveeSpotify). The custom list keeps unknown fields on an entry it edits.
//
// Full Reset: the same destructive result as EeveeSpotify's row: keychain entries, the app's defaults,
// sandbox directories and App Group containers are emptied, then Spotify restarts signed out.
#import <Security/Security.h>
#import "EeveeSurfaces.h"
#import "Mods.h"
#import "Core/SGCore.h"
#import "Core/SGLog.h"
#import "Settings/SGModPage.h"
#import "Settings/SGOrderPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffectsPresets.h"

#pragma mark - EeveeSpotify's defaults

static NSUserDefaults *SurfaceStore(void) {
    return NSUserDefaults.standardUserDefaults;
}

static id SurfaceJSON(NSString *key) {
    id stored = [SurfaceStore() objectForKey:key];
    if (!stored) return nil;
    if ([stored isKindOfClass:NSDictionary.class] || [stored isKindOfClass:NSArray.class]) return stored;
    NSData *data = [stored isKindOfClass:NSData.class] ? stored
                 : [stored isKindOfClass:NSString.class] ? [stored dataUsingEncoding:NSUTF8StringEncoding] : nil;
    if (!data) return nil;
    return [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL];
}

static NSMutableDictionary *SurfaceGroup(NSString *key, NSDictionary *defaults) {
    NSMutableDictionary *dictionary = defaults ? [defaults mutableCopy] : [NSMutableDictionary dictionary];
    id read = SurfaceJSON(key);
    if ([read isKindOfClass:NSDictionary.class]) [dictionary addEntriesFromDictionary:read];
    return dictionary;
}

static BOOL SurfaceWriteGroup(NSString *key, id object) {
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:&error];
    if (!data) {
        SGLog(@"eevee surfaces: cannot encode %@: %@", key, error.localizedDescription);
        return NO;
    }
    [SurfaceStore() setObject:data forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:SGEeveeSettingsChangedNotification object:nil];
    if ([key isEqualToString:@"eeveeTabBarOptions"]) {
        [NSNotificationCenter.defaultCenter postNotificationName:@"EeveeTabBarOptionsChanged" object:nil];
    }
    return YES;
}

static NSArray<NSString *> *SurfaceStrings(id value) {
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    if ([value isKindOfClass:NSArray.class]) {
        for (id item in value) if ([item isKindOfClass:NSString.class] && [item length]) [strings addObject:item];
    }
    return strings;
}

static NSDictionary *SurfaceTabBarDefaults(void) {
    return @{@"order": @[], @"hidden": @[], @"hideLabels": @NO};
}

// The tab names EeveeSpotify captured when it built its tab bar. They are what its own editor puts in
// `order` and `hidden`; no guessed fixed list is written when Spotify has not captured any.
static NSArray<NSString *> *SurfaceKnownTabs(void) {
    return SurfaceStrings([SurfaceStore() objectForKey:@"eeveeKnownTabs"]);
}

static NSArray<NSDictionary *> *SurfaceCustomTabs(void) {
    id value = SurfaceJSON(@"eeveeTabBarOptions");
    id list = [value isKindOfClass:NSDictionary.class] ? value[@"custom"] : nil;
    if (![list isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *tabs = [NSMutableArray array];
    for (id item in list) if ([item isKindOfClass:NSDictionary.class]) [tabs addObject:item];
    return tabs;
}

static NSString *SurfaceCustomKey(NSDictionary *tab) {
    NSString *uri = [tab[@"uri"] isKindOfClass:NSString.class] ? tab[@"uri"] : @"";
    return uri.length ? [@"uri:" stringByAppendingString:uri] : @"";
}

static NSArray<NSString *> *SurfaceAllTabs(void) {
    NSMutableArray<NSString *> *all = [SurfaceKnownTabs() mutableCopy];
    for (NSDictionary *tab in SurfaceCustomTabs()) {
        NSString *key = SurfaceCustomKey(tab);
        if (key.length && ![all containsObject:key]) [all addObject:key];
    }
    return all;
}

static NSArray<NSDictionary *> *SurfaceCustomPresets(void) {
    return @[
        @{@"title": @"Liked Songs", @"uri": @"spotify:collection:tracks", @"sfSymbol": @"heart.fill"},
        @{@"title": @"Downloads", @"uri": @"spotify:collection:downloads", @"sfSymbol": @"arrow.down.circle.fill"},
        @{@"title": @"Podcasts", @"uri": @"spotify:collection:podcasts", @"sfSymbol": @"mic.fill"},
        @{@"title": @"Queue", @"uri": @"spotify:now-playing:queue", @"sfSymbol": @"list.bullet"},
    ];
}

static NSString *SurfaceNormalizedTabURI(NSString *text) {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSURLComponents *parts = [NSURLComponents componentsWithString:trimmed];
    NSString *scheme = parts.scheme.lowercaseString;
    if ([scheme isEqualToString:@"spotify"] && trimmed.length > 8) return trimmed;
    if (!([scheme hasPrefix:@"http"] && [parts.host.lowercaseString isEqualToString:@"open.spotify.com"])) return nil;
    NSMutableArray<NSString *> *path = [[[parts.path componentsSeparatedByString:@"/"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] mutableCopy];
    if ([path.firstObject hasPrefix:@"intl-"]) [path removeObjectAtIndex:0];
    if (path.count < 2) return nil;
    return [@"spotify:" stringByAppendingString:[path componentsJoinedByString:@":"]];
}

static NSString *SurfaceTabName(NSString *key) {
    if ([key hasPrefix:@"uri:"]) {
        NSString *uri = [key substringFromIndex:4];
        for (NSDictionary *preset in SurfaceCustomPresets()) if ([preset[@"uri"] isEqualToString:uri]) return preset[@"title"];
        for (NSDictionary *tab in SurfaceCustomTabs()) {
            if ([tab[@"uri"] isEqualToString:uri]) return [tab[@"title"] isKindOfClass:NSString.class] ? tab[@"title"] : uri;
        }
        return uri;
    }
    NSString *lower = key.lowercaseString;
    NSDictionary<NSString *, NSString *> *names = @{
        @"home": @"Home", @"search": @"Search", @"library": @"Your Library",
        @"liked": @"Liked Songs", @"liked_songs": @"Liked Songs", @"downloads": @"Downloads",
        @"podcasts": @"Podcasts", @"queue": @"Queue", @"create": @"Create",
        @"browse": @"Browse", @"radio": @"Radio", @"artists": @"Artists", @"albums": @"Albums",
    };
    return names[lower] ?: key;
}

#pragma mark - tab bar order

static UIViewController *SurfaceNoTabsPage(void) {
    SGModRow *missing = SGStatRow(@"No tabs captured yet", ^NSString *{
        return @"Open Spotify's tab bar once, then come back";
    });
    missing.symbol = @"rectangle.stack";
    SGModRow *again = SGActionRow(@"Check again", @"Read the tab names EeveeSpotify captured", ^{
        UIViewController *page = SGEeveeTabBarOrderPage();
        SGShowPage(SGTopController(), page);
    });
    again.symbol = @"arrow.clockwise";
    return [[SGModPage alloc] initWithTitle:@"Tab Bar"
        intro:@"EeveeSpotify has not recorded its tab names yet. Its tab bar records them the first time it opens; "
              "once it has, this page can reorder and hide every tab without EeveeSpotify's own editor."
        sections:@[SGSection(nil, @[missing, again])] footer:nil];
}

UIViewController *SGEeveeTabBarOrderPage(void) {
    NSArray<NSString *> *allTabs = SurfaceAllTabs();
    if (!allTabs.count) return SurfaceNoTabsPage();

    NSMutableArray<SGOrderItem *> *items = [NSMutableArray array];
    for (NSString *key in allTabs) {
        [items addObject:SGOrderItemMake(key, SurfaceTabName(key), [key hasPrefix:@"uri:"] ? @"Custom tab" : @"EeveeSpotify tab")];
    }

    return SGOrderPage(@"Order & hidden tabs", items, ^NSArray<NSString *> *(void) {
        NSDictionary *options = [SurfaceJSON(@"eeveeTabBarOptions") isKindOfClass:NSDictionary.class]
            ? SurfaceJSON(@"eeveeTabBarOptions") : SurfaceTabBarDefaults();
        NSArray<NSString *> *order = SurfaceStrings(options[@"order"]);
        NSArray<NSString *> *hidden = SurfaceStrings(options[@"hidden"]);
        NSMutableArray<NSString *> *visible = [NSMutableArray array];
        for (NSString *key in allTabs) if (![hidden containsObject:key]) [visible addObject:key];
        // EeveeSpotify's arrange keeps its stored order, then anything it has not seen yet in tab order.
        NSMutableArray<NSString *> *ranked = [NSMutableArray array];
        for (NSString *key in order) if ([visible containsObject:key]) [ranked addObject:key];
        for (NSString *key in visible) if (![ranked containsObject:key]) [ranked addObject:key];
        return ranked.count ? ranked : allTabs;
    }, ^(NSArray<NSString *> *visible) {
        NSDictionary *read = [SurfaceJSON(@"eeveeTabBarOptions") isKindOfClass:NSDictionary.class]
            ? SurfaceJSON(@"eeveeTabBarOptions") : nil;
        NSMutableDictionary *options = SurfaceGroup(@"eeveeTabBarOptions", SurfaceTabBarDefaults());
        NSMutableArray<NSString *> *all = [SurfaceAllTabs() mutableCopy];

        // EeveeSpotify's editor stores the visible tabs followed by the hidden ones, including custom
        // tabs keyed as uri:<uri>. Unknown entries from a newer build stay at the end.
        NSMutableArray<NSString *> *order = [visible mutableCopy];
        NSMutableArray<NSString *> *hidden = [NSMutableArray array];
        for (NSString *key in all) if (![visible containsObject:key]) [hidden addObject:key];
        for (NSString *key in SurfaceStrings(read[@"order"])) {
            if (![all containsObject:key] && ![order containsObject:key] && ![hidden containsObject:key]) [order addObject:key];
        }
        for (NSString *key in SurfaceStrings(read[@"hidden"])) {
            if (![all containsObject:key] && ![order containsObject:key] && ![hidden containsObject:key]) [hidden addObject:key];
        }
        [order addObjectsFromArray:hidden];

        NSString *launch = [options[@"launchTab"] isKindOfClass:NSString.class] ? options[@"launchTab"] : nil;
        if (launch.length && ![visible containsObject:launch]) [options removeObjectForKey:@"launchTab"];
        options[@"order"] = order;
        options[@"hidden"] = hidden;
        SurfaceWriteGroup(@"eeveeTabBarOptions", options);
    }, @"Drag a tab to reorder it. Tap a tab to move it below the line and hide it; tap it there to bring it back. "
       "Custom tabs are listed too, keyed the way EeveeSpotify stores them. EeveeSpotify reads this order when it "
       "builds the tab bar, so restart Spotify if it does not change at once.");
}

#pragma mark - custom tabs

static BOOL SurfaceValidTabURI(NSString *uri) {
    return SurfaceNormalizedTabURI(uri) != nil;
}

static void SurfaceTell(UIViewController *owner, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [owner presentViewController:alert animated:YES completion:nil];
}

@interface SGEeveeCustomTabsController : SGPage
@end

@implementation SGEeveeCustomTabsController {
    UIView *_footer;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Custom tabs";
    return self;
}

- (NSArray<NSDictionary *> *)items {
    return SurfaceCustomTabs();
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _footer = SGNote(@"A custom tab opens a Spotify URI or an open.spotify.com link beside EeveeSpotify's own tabs. "
                      "Swipe left on one to remove it.");
    self.tableView.tableFooterView = _footer;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    SGFitNote(self.tableView, _footer, 16, 24);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return MAX((NSInteger)self.items.count, 1);
    return 1 + (NSInteger)SurfaceCustomPresets().count;
}

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Tabs" : @"Add";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"custom-tab");
    cell.accessoryView = nil;
    if (path.section == 1) {
        if (path.row == 0) {
            SGFillCell(cell, @"Add custom tab", @"A Spotify URI or an open.spotify.com link", nil, @"plus");
        } else {
            NSDictionary *preset = SurfaceCustomPresets()[(NSUInteger)path.row - 1];
            BOOL exists = [self.items containsObject:preset];
            for (NSDictionary *item in self.items) if ([item[@"uri"] isEqual:preset[@"uri"]]) exists = YES;
            SGFillCell(cell, preset[@"title"], exists ? @"Already added" : preset[@"uri"], exists ? SGGrey() : nil, preset[@"sfSymbol"]);
            cell.selectionStyle = exists ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleDefault;
            cell.accessibilityTraits = exists ? UIAccessibilityTraitNone : UIAccessibilityTraitButton;
            return cell;
        }
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    NSArray<NSDictionary *> *items = self.items;
    if (!items.count) {
        SGFillCell(cell, @"No custom tabs", @"Add one below", SGGrey(), nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessibilityTraits = UIAccessibilityTraitNone;
        return cell;
    }
    NSDictionary *item = items[(NSUInteger)path.row];
    NSString *title = [item[@"title"] isKindOfClass:NSString.class] && [item[@"title"] length]
        ? item[@"title"] : [item[@"uri"] isKindOfClass:NSString.class] ? item[@"uri"] : @"Custom tab";
    NSString *uri = [item[@"uri"] isKindOfClass:NSString.class] ? item[@"uri"]
                  : [item[@"url"] isKindOfClass:NSString.class] ? item[@"url"] : @"";
    NSString *symbol = [item[@"sfSymbol"] isKindOfClass:NSString.class] ? item[@"sfSymbol"] : @"star.fill";
    SGFillCell(cell, title, uri, nil, symbol);
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessibilityHint = @"Edit this custom tab";
    return cell;
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.section == 0 && self.items.count > 0;
}

- (void)tableView:(UITableView *)table commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete || path.section != 0) return;
    NSMutableArray<NSDictionary *> *items = [self.items mutableCopy];
    if ((NSUInteger)path.row >= items.count) return;
    NSString *key = SurfaceCustomKey(items[(NSUInteger)path.row]);
    [items removeObjectAtIndex:(NSUInteger)path.row];
    NSMutableDictionary *options = SurfaceGroup(@"eeveeTabBarOptions", SurfaceTabBarDefaults());
    options[@"custom"] = items;
    NSMutableArray *order = [SurfaceStrings(options[@"order"]) mutableCopy];
    NSMutableArray *hidden = [SurfaceStrings(options[@"hidden"]) mutableCopy];
    [order removeObject:key];
    [hidden removeObject:key];
    options[@"order"] = order;
    options[@"hidden"] = hidden;
    if ([options[@"launchTab"] isEqual:key]) [options removeObjectForKey:@"launchTab"];
    SurfaceWriteGroup(@"eeveeTabBarOptions", options);
    [table reloadData];
}

- (void)showEditorForIndex:(NSInteger)index {
    NSArray<NSDictionary *> *items = self.items;
    NSDictionary *item = index >= 0 && (NSUInteger)index < items.count ? items[(NSUInteger)index] : nil;
    NSString *title = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : @"";
    NSString *uri = [item[@"uri"] isKindOfClass:NSString.class] ? item[@"uri"]
                  : [item[@"url"] isKindOfClass:NSString.class] ? item[@"url"] : @"";
    NSString *symbol = [item[@"sfSymbol"] isKindOfClass:NSString.class] ? item[@"sfSymbol"] : @"star.fill";

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:index >= 0 ? @"Edit custom tab" : @"Add custom tab"
                                                                   message:@"Give it a name, a Spotify URI and an SF Symbol, for example spotify:playlist:37i9dQZF1DXcBWIGoYBM5M and star.fill."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = title;
        field.placeholder = @"Name";
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = uri;
        field.placeholder = @"spotify:… or https://open.spotify.com/…";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = symbol;
        field.placeholder = @"star.fill";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *newTitle = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *newURI = [alert.textFields[1].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *newSymbol = [alert.textFields.lastObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!newTitle.length) {
            SurfaceTell(weakSelf, @"The tab needs a name", @"Enter the name that should appear in the tab bar.");
            return;
        }
        if (!SurfaceValidTabURI(newURI)) {
            SurfaceTell(weakSelf, @"That is not a Spotify link", @"Use a spotify: URI or an https://open.spotify.com/ link.");
            return;
        }
        if (!newSymbol.length || ![UIImage systemImageNamed:newSymbol]) {
            SurfaceTell(weakSelf, @"Unknown SF Symbol", @"Use a symbol name that exists, for example star.fill.");
            return;
        }
        [weakSelf saveTitle:newTitle URI:SurfaceNormalizedTabURI(newURI) symbol:newSymbol atIndex:index];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)saveTitle:(NSString *)title URI:(NSString *)uri symbol:(NSString *)symbol atIndex:(NSInteger)index {
    NSString *normalized = SurfaceNormalizedTabURI(uri);
    if (!normalized) return;
    uri = normalized;
    NSMutableArray<NSDictionary *> *items = [self.items mutableCopy];
    NSMutableDictionary *entry = index >= 0 && (NSUInteger)index < items.count
        ? [items[(NSUInteger)index] mutableCopy] : [NSMutableDictionary dictionary];
    NSString *oldKey = index >= 0 && (NSUInteger)index < items.count ? SurfaceCustomKey(items[(NSUInteger)index]) : nil;
    entry[@"title"] = title;
    entry[@"uri"] = uri;
    entry[@"sfSymbol"] = symbol;
    if (index >= 0 && (NSUInteger)index < items.count) items[(NSUInteger)index] = entry;
    else [items addObject:entry];
    NSMutableDictionary *options = SurfaceGroup(@"eeveeTabBarOptions", SurfaceTabBarDefaults());
    options[@"custom"] = items;
    NSString *key = SurfaceCustomKey(entry);
    NSMutableArray *order = [SurfaceStrings(options[@"order"]) mutableCopy];
    NSMutableArray *hidden = [SurfaceStrings(options[@"hidden"]) mutableCopy];
    NSUInteger at = oldKey.length ? [order indexOfObject:oldKey] : NSNotFound;
    if (at != NSNotFound) [order replaceObjectAtIndex:at withObject:key];
    else if (![order containsObject:key]) [order addObject:key];
    NSUInteger hiddenAt = oldKey.length ? [hidden indexOfObject:oldKey] : NSNotFound;
    if (hiddenAt != NSNotFound) [hidden replaceObjectAtIndex:hiddenAt withObject:key];
    options[@"order"] = order;
    options[@"hidden"] = hidden;
    if (oldKey.length && [options[@"launchTab"] isEqual:oldKey]) options[@"launchTab"] = key;
    SurfaceWriteGroup(@"eeveeTabBarOptions", options);
    [self.tableView reloadData];
}

- (void)addPreset:(NSDictionary *)preset {
    for (NSDictionary *item in self.items) if ([item[@"uri"] isEqual:preset[@"uri"]]) return;
    NSMutableArray<NSDictionary *> *items = [self.items mutableCopy];
    [items addObject:preset];
    NSMutableDictionary *options = SurfaceGroup(@"eeveeTabBarOptions", SurfaceTabBarDefaults());
    options[@"custom"] = items;
    NSMutableArray *order = [SurfaceStrings(options[@"order"]) mutableCopy];
    NSString *key = SurfaceCustomKey(preset);
    if (![order containsObject:key]) [order addObject:key];
    options[@"order"] = order;
    SurfaceWriteGroup(@"eeveeTabBarOptions", options);
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == 1) {
        if (path.row == 0) [self showEditorForIndex:-1];
        else [self addPreset:SurfaceCustomPresets()[(NSUInteger)path.row - 1]];
    } else if (self.items.count) {
        [self showEditorForIndex:path.row];
    }
}

@end

UIViewController *SGEeveeCustomTabsPage(void) {
    return [SGEeveeCustomTabsController new];
}

#pragma mark - Full Reset

static BOOL SurfaceLooksLikeSpotifyKeychainItem(NSDictionary *attributes) {
    NSArray *fields = @[(__bridge id)kSecAttrService, (__bridge id)kSecAttrAccount,
                        (__bridge id)kSecAttrLabel, (__bridge id)kSecAttrAccessGroup,
                        (__bridge id)kSecAttrDescription];
    for (id field in fields) {
        id value = attributes[field];
        NSString *text = [value isKindOfClass:NSString.class] ? value
                       : [value isKindOfClass:NSData.class] ? [[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding] : nil;
        if ([text.lowercaseString containsString:@"spotify"]) return YES;
    }
    return NO;
}

static NSUInteger SurfaceDeleteSpotifyKeychainItems(void) {
    NSUInteger removed = 0;
    NSArray<id> *classes = @[(__bridge id)kSecClassGenericPassword, (__bridge id)kSecClassInternetPassword,
                             (__bridge id)kSecClassCertificate, (__bridge id)kSecClassKey, (__bridge id)kSecClassIdentity];
    for (id itemClass in classes) {
        NSDictionary *query = @{
            (__bridge id)kSecClass: itemClass,
            (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitAll,
            (__bridge id)kSecAttrSynchronizable: (__bridge id)kSecAttrSynchronizableAny,
            (__bridge id)kSecReturnAttributes: @YES,
        };
        CFTypeRef result = NULL;
        if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) != errSecSuccess || !result) continue;
        NSArray<NSDictionary *> *items = CFBridgingRelease(result);
        if (![items isKindOfClass:NSArray.class]) continue;
        for (NSDictionary *attributes in items) {
            if (![attributes isKindOfClass:NSDictionary.class] || !SurfaceLooksLikeSpotifyKeychainItem(attributes)) continue;
            NSMutableDictionary *deletion = [@{
                (__bridge id)kSecClass: itemClass,
                (__bridge id)kSecAttrSynchronizable: (__bridge id)kSecAttrSynchronizableAny,
            } mutableCopy];
            for (id field in @[(__bridge id)kSecAttrService, (__bridge id)kSecAttrAccount, (__bridge id)kSecAttrAccessGroup]) {
                if (attributes[field]) deletion[field] = attributes[field];
            }
            if (SecItemDelete((__bridge CFDictionaryRef)deletion) == errSecSuccess) removed++;
        }
    }
    return removed;
}

static void SurfaceRemoveItem(NSString *path, NSUInteger *count) {
    NSFileManager *files = NSFileManager.defaultManager;
    if ([files removeItemAtPath:path error:NULL]) {
        (*count)++;
        return;
    }
    BOOL directory = NO;
    if (![files fileExistsAtPath:path isDirectory:&directory] || !directory) return;
    for (NSString *name in [files contentsOfDirectoryAtPath:path error:NULL] ?: @[]) {
        SurfaceRemoveItem([path stringByAppendingPathComponent:name], count);
    }
    if ([files removeItemAtPath:path error:NULL]) (*count)++;
}

static NSUInteger SurfaceEmptyDirectory(NSString *path) {
    NSUInteger removed = 0;
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:NULL] ?: @[]) {
        SurfaceRemoveItem([path stringByAppendingPathComponent:name], &removed);
    }
    return removed;
}

static void SurfaceFullResetNow(void) {
    // EeveeSpotify runs its wipe on a background queue and exits as soon as it is done: the pages that owned
    // the settings are gone by then, and synchronizing defaults afterwards would write them back.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSUInteger keychain = SurfaceDeleteSpotifyKeychainItems();
    NSUInteger defaults = 0, files = 0, groups = 0;

    // EeveeSpotify removes every key in the standard domain, not just its own settings: the next launch must
    // read as a first launch. The persistent domain is removed after it, so nothing is written back on exit.
    NSUserDefaults *standard = SurfaceStore();
    for (NSString *key in standard.dictionaryRepresentation.allKeys) {
        [standard removeObjectForKey:key];
        defaults++;
    }
    [standard synchronize];
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
    if (bundle.length) [standard removePersistentDomainForName:bundle];

    NSFileManager *filesManager = NSFileManager.defaultManager;
    NSMutableArray<NSString *> *directories = [NSMutableArray array];
    for (NSURL *url in @[[filesManager URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject ?: [NSURL fileURLWithPath:@""],
                         [filesManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject ?: [NSURL fileURLWithPath:@""],
                         [filesManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject ?: [NSURL fileURLWithPath:@""],
                         [filesManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject ?: [NSURL fileURLWithPath:@""],
                         [NSURL fileURLWithPath:NSTemporaryDirectory()]]) {
        if (url.path.length) [directories addObject:url.path];
    }
    for (NSString *directory in directories) files += SurfaceEmptyDirectory(directory);

    // The groups EeveeSpotify's own Full Reset clears, including the shared and old Spotify containers.
    for (NSString *identifier in @[@"group.com.spotify.client", @"group.com.spotify.client.shared",
                                   @"group.com.spotify.client.ryuk", @"group.com.spotify.client.ryuk.shared",
                                   @"8W66MEA7DD.com.spotify.client"]) {
        NSURL *container = [filesManager containerURLForSecurityApplicationGroupIdentifier:identifier];
        if (!container.path.length) continue;
        groups++;
        files += SurfaceEmptyDirectory(container.path);
    }
    SGLog(@"[FULL_RESET] keychain=%lu defaults=%lu files=%lu groups=%lu",
          (unsigned long)keychain, (unsigned long)defaults, (unsigned long)files, (unsigned long)groups);
    dispatch_async(dispatch_get_main_queue(), ^{ exit(EXIT_SUCCESS); });
    });
}

UIViewController *SGEeveeFullResetPage(void) {
    SGModRow *reset = SGActionRow(@"Full Reset", @"Erase Spotify's keychain, settings, files and group data, then restart signed out", ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Full Reset?"
                                                                       message:@"This deletes Spotify's keychain entries (your login), all Spotify and EeveeSpotify settings, downloads, caches, documents and App Group widget data. Spotify restarts signed out. This cannot be undone."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Erase everything" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            SurfaceFullResetNow();
        }]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    reset.symbol = @"exclamationmark.triangle";
    reset.color = SGRed();
    return [[SGModPage alloc] initWithTitle:@"Full Reset"
        intro:@"EeveeSpotify's Full Reset is the one destructive row in its settings. It is here natively, behind a "
              "confirmation, and does the same work: Spotify's keychain entries, its default-domain keys, its "
              "sandbox directories and its five shared App Group containers are emptied, then Spotify restarts."
        sections:@[SGNotedSection(nil, @[reset], @"Use Maintenance › Clear Cache instead to clear caches without signing out; Full Reset is the only one here that removes your login.")]
        footer:nil];
}
