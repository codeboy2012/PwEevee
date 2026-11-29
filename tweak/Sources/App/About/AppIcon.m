#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"

// The icons, with the title and the group each belongs to, come from SGAppIconCatalog.json, which
// scripts/app-icons.sh writes from icons/<Group>/*.icon beside the pictures. A build from before the
// catalog, or without it, still lists whatever the Info.plist names.
// The groups the catalog declares, in the order the picker lists them, icons or not.
static NSArray<NSString *> *gCategories;

static NSArray<NSDictionary<NSString *, NSString *> *> *catalogEntries(void) {
    static NSArray<NSDictionary<NSString *, NSString *> *> *entries;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *path = [NSBundle.mainBundle pathForResource:@"SGAppIconCatalog" ofType:@"json"];
        NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSMutableArray<NSDictionary<NSString *, NSString *> *> *list = [NSMutableArray array];
        id icons = [json isKindOfClass:NSDictionary.class] ? json[@"icons"] : nil;
        for (id item in [icons isKindOfClass:NSArray.class] ? icons : @[]) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSString *file = item[@"file"];
            if (![file isKindOfClass:NSString.class] || !file.length) continue;
            [list addObject:@{
                @"file": file,
                @"title": [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : file,
                @"category": [item[@"category"] isKindOfClass:NSString.class] ? item[@"category"] : @"Icons",
            }];
        }
        if (!list.count) {
            for (NSString *file in @[@"Spotify", @"Glass", @"Green", @"White", @"Pink", @"Blue", @"Purple", @"Orange", @"Lime"])
                [list addObject:@{@"file": file, @"title": file, @"category": @"Icons"}];
        }
        NSMutableArray<NSString *> *groups = [NSMutableArray array];
        id declared = [json isKindOfClass:NSDictionary.class] ? json[@"categories"] : nil;
        for (id name in [declared isKindOfClass:NSArray.class] ? declared : @[])
            if ([name isKindOfClass:NSString.class] && [name length]) [groups addObject:name];
        gCategories = groups;
        entries = list;
    });
    return entries;
}

// The icon the person drew, which is a file-backed alternate rather than one compiled into the
// catalog (CustomIcon.m writes its pictures into the app and asks iOS for it).
static NSString *const kCustomFile = @"Custom";

static NSString *alternateName(NSString *file) {
    if ([file isEqualToString:@"Spotify"]) return nil;
    if ([file isEqualToString:kCustomFile]) return @"SGAppIconCustom";
    return [@"SGAppIcon" stringByAppendingString:file];
}

// The icon a fresh copy wears before anybody picks one: Winter, so a new install looks seasonal instead of
// wearing Spotify's own picture until Mod > App icon is opened. Applying it is a one-time thing — the first
// choice made in the list, or by this, settles it — and a build that does not carry the icon does nothing.
static NSString *const kDefaultIconFile = @"PwEevee-WINTER";

void SGDefaultIconOnce(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    if ([store boolForKey:SGKeyIconChosen]) return;
    // The tweak loads while Spotify is still coming up, and iOS animates the change on the Home Screen, so
    // this waits for the first moments of a running app.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIApplication *app = UIApplication.sharedApplication;
        NSString *name = alternateName(kDefaultIconFile);
        NSDictionary *alternates = NSBundle.mainBundle.infoDictionary[@"CFBundleIcons"][@"CFBundleAlternateIcons"];
        if (!app || app.alternateIconName || !name || !alternates[name]) return;   // an icon is already on
        if ([NSUserDefaults.standardUserDefaults boolForKey:SGKeyIconChosen]) return;
        // Marked before the change: the completion handler arrives a turn later, and a second call in
        // between must not ask iOS for the same icon twice.
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGKeyIconChosen];
        [app setAlternateIconName:name completionHandler:^(NSError *error) {
            SGLog(@"app icon: default %@ -> %@", name, error ?: @"set");
            if (error) [NSUserDefaults.standardUserDefaults setBool:NO forKey:SGKeyIconChosen];
        }];
    });
}

// The icons this build has: one built without Xcode 26 has none but Spotify's.
static NSArray<NSDictionary<NSString *, NSString *> *> *availableEntries(void) {
    NSDictionary *alternates = NSBundle.mainBundle.infoDictionary[@"CFBundleIcons"][@"CFBundleAlternateIcons"];
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *entries = [NSMutableArray array];
    for (NSDictionary<NSString *, NSString *> *entry in catalogEntries())
        if (!alternateName(entry[@"file"]) || alternates[alternateName(entry[@"file"])]) [entries addObject:entry];
    return entries;
}

// A group with no icons yet keeps its section and gets one row that says what it is for, so the six
// groups are all there without a header drawn over nothing.
static NSString *noteOf(NSString *category) {
    if ([category isEqualToString:@"Community"])
        return @"Icons people publish in the repo appear here; none in this build yet.";
    return @"Nothing here yet.";
}

// The groups in catalog order, each with the icons it holds; the person's own icon comes last.
static NSArray<NSDictionary *> *groupedEntries(void) {
    NSMutableArray<NSDictionary *> *groups = [NSMutableArray array];
    NSMutableArray<NSString *> *order = [NSMutableArray arrayWithArray:gCategories ?: @[]];
    NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *byCategory = [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, NSString *> *entry in availableEntries()) {
        NSString *category = entry[@"category"];
        if (!byCategory[category]) {
            byCategory[category] = [NSMutableArray array];
            if (![order containsObject:category]) [order addObject:category];
        }
        [byCategory[category] addObject:entry];
    }
    for (NSString *category in order) {
        NSArray<NSDictionary *> *icons = byCategory[category];
        if (icons.count) {
            [groups addObject:@{@"title": category, @"icons": icons}];
        } else {
            NSDictionary *note = @{@"file": @"Note", @"title": noteOf(category), @"note": @"1"};
            [groups addObject:@{@"title": category, @"icons": @[note]}];
        }
    }
    if (NSBundle.mainBundle.infoDictionary[@"CFBundleIcons"][@"CFBundleAlternateIcons"][@"SGAppIconCustom"]) {
        [groups addObject:@{@"title": @"Yours", @"icons": [@[@{@"file": kCustomFile, @"title": @"Custom icon"}] mutableCopy]}];
    }
    return groups;
}

// The custom icon has two alternate names (the app moves between them so iOS draws the new picture).
static BOOL isCustomName(NSString *name) {
    return [name hasPrefix:@"SGAppIconCustom"];
}

// A signed sideload keeps Spotify's folder read-only, so the editor could only fail there; a build made
// with --custom-icon has the picture baked into the shipped SGAppIconCustom files, and the row applies
// that instead of opening an editor that cannot save.
static BOOL bundleIsWritable(void) {
    return [NSFileManager.defaultManager isWritableFileAtPath:NSBundle.mainBundle.bundlePath];
}

static NSString *unusedCustomName(void) {
    return [UIApplication.sharedApplication.alternateIconName isEqualToString:@"SGAppIconCustom"]
        ? @"SGAppIconCustom2" : @"SGAppIconCustom";
}

static NSString *currentFile(void) {
    NSString *name = UIApplication.sharedApplication.alternateIconName;
    for (NSDictionary<NSString *, NSString *> *entry in catalogEntries())
        if ((!name && !alternateName(entry[@"file"])) || [alternateName(entry[@"file"]) isEqualToString:name]) return entry[@"file"];
    if (isCustomName(name)) return kCustomFile;
    return catalogEntries().firstObject[@"file"];
}

static NSString *titleOf(NSString *file) {
    if ([file isEqualToString:kCustomFile]) return @"Custom icon";
    for (NSDictionary<NSString *, NSString *> *entry in catalogEntries())
        if ([entry[@"file"] isEqualToString:file]) return entry[@"title"];
    return file;
}

// iOS gives an app icon its own continuous-corner shape, and the pictures here are rounded the same way
// so an icon reads as one rather than as a square. Rows draw it at 44 pt, the preview card much larger.
static UIImage *iconShaped(UIImage *image, CGFloat side) {
    if (!image) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.2237] addClip];
        [image drawInRect:CGRectMake(0, 0, side, side)];
    }];
}

// The icon's picture: app-icons.sh ships a 180 px one of each, the Custom one is whatever the person
// last made. An icon with a dark panel has a second picture for the dark app appearance, so a row looks
// the way its Home Screen tile will; both lose their corners here. The appearance is the page's own, so
// a row is drawn for the style the list is in rather than for whatever style is current as it is built.
static UIImage *preview(NSString *file, UITraitCollection *appearance, CGFloat side) {
    UIImage *image = nil;
    if ([file isEqualToString:kCustomFile]) {
        NSString *custom = SGCustomIconPreviewPath();
        image = custom ? [UIImage imageWithContentsOfFile:custom] : nil;
        if (!image)
            image = [UIImage imageWithContentsOfFile:[NSBundle.mainBundle.bundlePath
                                                      stringByAppendingPathComponent:@"SGAppIconCustom@3x.png"]];
    } else {
        NSString *name = file;
        if (appearance.userInterfaceStyle == UIUserInterfaceStyleDark &&
            [NSBundle.mainBundle pathForResource:[file stringByAppendingString:@"-dark"] ofType:@"png"
                                     inDirectory:@"SGAppIconPreviews"])
            name = [file stringByAppendingString:@"-dark"];
        NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"png" inDirectory:@"SGAppIconPreviews"];
        image = path ? [UIImage imageWithContentsOfFile:path] : nil;
    }
    return iconShaped(image, side);
}

static NSString *previewNote(void) {
    return @"The icon this build will wear: iOS draws the real asset, not a mock-up. It changes on the "
            "Home screen when you pick it, without restarting Spotify.";
}

// The card at the top of the page: the icon the app is wearing, big enough to see what it is, with its
// name under it. It is redrawn whenever one is picked, so it is what the Home Screen shows already.
@interface SGAppIconPreviewCell : UITableViewCell
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *name;
@end

@implementation SGAppIconPreviewCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundColor = SGCardBackground();
    _art = [UIImageView new];
    _art.contentMode = UIViewContentModeScaleAspectFit;
    _art.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_art];
    _name = [UILabel new];
    _name.font = SGTitleFont();
    _name.textColor = UIColor.whiteColor;
    _name.textAlignment = NSTextAlignmentCenter;
    _name.numberOfLines = 2;
    _name.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_name];
    [NSLayoutConstraint activateConstraints:@[
        [_art.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
        [_art.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:22],
        [_art.widthAnchor constraintEqualToConstant:110],
        [_art.heightAnchor constraintEqualToConstant:110],
        [_name.topAnchor constraintEqualToAnchor:_art.bottomAnchor constant:12],
        [_name.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:16],
        [_name.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16],
        [_name.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-22],
    ]];
    return self;
}

@end

@interface SGAppIconPage : SGPage <UISearchBarDelegate>
@end

@implementation SGAppIconPage {
    NSArray<NSDictionary *> *_all;     // every group, as the catalog has them
    NSArray<NSDictionary *> *_groups;  // the ones on screen: the search cuts them down
    UIView *_footer, *_header;
    UISearchBar *_search;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"App icon";
    _all = groupedEntries();
    _groups = _all;
    _search = [UISearchBar new];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = [NSString stringWithFormat:@"Search %lu icons", (unsigned long)[self iconCount]];
    _search.delegate = self;
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 52)];
    _header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:_search];
    _footer = SGNote(@"Official is Spotify's own, then the icons PwEevee, Chroma and EeveeSpotify made, the "
                      "ones people published (Community), and the seasonal ones. Custom icon is your own picture, "
                      "cropped and turned in the editor. A new copy wears Winter until you pick another. iOS "
                      "confirms each change in an alert of its own. The name under the icon is set when the app is "
                      "signed: rename it in Feather, Sideloadly or whatever signs it.");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.tableHeaderView = _header;
    self.tableView.tableFooterView = _footer;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    // iOS 17 and up want the change registered rather than read off the override.
    if (@available(iOS 17.0, *))
        [self registerForTraitChanges:@[UITraitUserInterfaceStyle.class]
                          withHandler:^(id<UITraitEnvironment> page, UITraitCollection *previous) {
            [[(SGAppIconPage *)page tableView] reloadData];
        }];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];   // coming back from the editor, its picture may be new
}

// Each row has a picture per app appearance, so a switch of style redraws them.
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous.userInterfaceStyle != self.traitCollection.userInterfaceStyle) [self.tableView reloadData];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    _search.frame = CGRectMake(8, 4, self.tableView.bounds.size.width - 16, 44);
    SGFitNote(self.tableView, _footer, 16, 24);
}

// The number the field's placeholder counts: every icon the build has, the empty groups' notes aside.
- (NSUInteger)iconCount {
    NSUInteger count = 0;
    for (NSDictionary *group in _all)
        for (NSDictionary *entry in group[@"icons"])
            if (!entry[@"note"]) count++;
    return count;
}

// A word in the field keeps the icons whose name, group or bundle carries it, so "winter" finds the
// seasonal ones and "chroma" a whole group. An empty field shows every group, the empty ones included.
- (void)refreshGroups {
    NSString *query = _search.text.lowercaseString;
    if (!query.length) {
        _groups = _all;
        [self.tableView reloadData];
        return;
    }
    NSArray<NSString *> *words = [query componentsSeparatedByString:@" "];
    NSMutableArray<NSDictionary *> *groups = [NSMutableArray array];
    for (NSDictionary *group in _all) {
        NSMutableArray<NSDictionary *> *hits = [NSMutableArray array];
        for (NSDictionary *entry in group[@"icons"]) {
            if (entry[@"note"]) continue;
            NSString *haystack = [NSString stringWithFormat:@"%@ %@ %@", entry[@"title"], entry[@"category"], entry[@"file"]].lowercaseString;
            BOOL match = YES;
            for (NSString *word in words) match = match && (!word.length || [haystack containsString:word]);
            if (match) [hits addObject:entry];
        }
        if (hits.count) [groups addObject:@{@"title": group[@"title"], @"icons": hits}];
    }
    _groups = groups;
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {
    [self refreshGroups];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

// The preview is a section of its own above the groups, so there is one even when a search matches nothing.
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 1 + (NSInteger)_groups.count;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section ? (NSInteger)[_groups[(NSUInteger)section - 1][@"icons"] count] : 1;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return SGSectionHeader(table, section ? _groups[(NSUInteger)section - 1][@"title"] : @"Preview · App icon");
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    // The header is drawn with a fixed frame, so it needs its own height: asking for the automatic one
    // gives the row above it no room and the group's name sits under the first icon.
    return SGSectionHeaderHeight + 10;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return section ? nil : SGSectionFooter(table, previewNote());
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return section ? CGFLOAT_MIN : SGSectionFooterHeight(table, previewNote());
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return UITableViewAutomaticDimension;
}

- (NSDictionary<NSString *, NSString *> *)entryAt:(NSIndexPath *)path {
    return _groups[(NSUInteger)path.section - 1][@"icons"][(NSUInteger)path.row];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (!path.section) return [self previewCellFor:table];
    UITableViewCell *cell = SGDequeueCell(table, @"appicon");
    NSDictionary<NSString *, NSString *> *entry = [self entryAt:path];
    NSString *file = entry[@"file"];
    SGFillCell(cell, entry[@"title"], nil, nil, nil);
    UIListContentConfiguration *content = [(UIListContentConfiguration *)cell.contentConfiguration copy];
    // The row that stands in for a group with no icons yet: a grey line of explanation, nothing to tap.
    if (entry[@"note"]) {
        content.textProperties.color = SGGrey();
        cell.contentConfiguration = content;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = nil;
        return cell;
    }
    content.image = preview(file, self.traitCollection, 44);
    content.imageProperties.maximumSize = CGSizeMake(44, 44);
    content.imageProperties.reservedLayoutSize = CGSizeMake(44, 44);
    content.imageToTextPadding = 14;
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryView = nil;
    if ([file isEqualToString:currentFile()]) {
        UIImageView *tick = SGSymbolView(@"checkmark", 13, UIImageSymbolWeightSemibold, 16);
        tick.tintColor = SGGreen();
        cell.accessoryView = tick;
    }
    return cell;
}

// The card: the icon the app is wearing now, drawn from the same picture the Home Screen's tile uses.
- (UITableViewCell *)previewCellFor:(UITableView *)table {
    SGAppIconPreviewCell *cell = (SGAppIconPreviewCell *)[table dequeueReusableCellWithIdentifier:@"icon-preview"];
    if (![cell isKindOfClass:SGAppIconPreviewCell.class])
        cell = [[SGAppIconPreviewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"icon-preview"];
    NSString *file = currentFile();
    cell.art.image = preview(file, self.traitCollection, 110);
    cell.name.text = titleOf(file);
    return cell;
}

- (void)applyIconNamed:(NSString *)name table:(UITableView *)table {
    // A choice has been made, so the build's own default icon is not applied on a later launch.
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGKeyIconChosen];
    __weak UITableView *weakTable = table;
    [UIApplication.sharedApplication setAlternateIconName:name completionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SGLog(@"app icon: %@ -> %@", name, error ?: @"set");
            [weakTable reloadData];
            if (!error) return;
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"The icon did not change"
                                                                          message:error.localizedDescription
                                                                   preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [SGTopController() presentViewController:alert animated:YES completion:nil];
        });
    }];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (!path.section) return;   // the preview card is not a choice
    NSString *file = [self entryAt:path][@"file"];
    if ([self entryAt:path][@"note"]) return;   // the explanation row of an empty group
    if ([file isEqualToString:kCustomFile]) {
        // Writable (TrollStore and the like): the editor rewrites the pictures and this is the page for it.
        if (bundleIsWritable()) {
            SGShowPage(self, SGCustomIconPage());
            return;
        }
        if ([file isEqualToString:currentFile()]) return;
        [self applyIconNamed:unusedCustomName() table:table];
        return;
    }
    if ([file isEqualToString:currentFile()]) return;
    [self applyIconNamed:alternateName(file) table:table];
}

@end

SGModRow *SGAppIconRow(void) {
    if (availableEntries().count < 2) return nil;
    if (@available(iOS 26.0, *)) {
        SGModRow *row = SGPageRow(@"App icon", ^UIViewController *{ return [SGAppIconPage new]; });
        row.value = ^NSString *{ return titleOf(currentFile()); };
        return row;
    }
    return SGStatRow(@"App icon", ^NSString *{ return @"Needs iOS 26"; });
}
