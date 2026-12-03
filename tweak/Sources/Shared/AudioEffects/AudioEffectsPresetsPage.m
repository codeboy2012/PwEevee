// The Presets and Headphones pages the Audio effects page's first card opens. Both stay open after a pick,
// so one preset or one headphone after another can be heard before going back.
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "AudioEffectsPage.h"
#import "AudioEffectsPresets.h"

static void showAlert(UIViewController *owner, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [owner presentViewController:alert animated:YES completion:nil];
}

static void tick(UITableViewCell *cell, BOOL on) {
    if (on) {
        UIImageView *tick = SGSymbolView(@"checkmark", 13, UIImageSymbolWeightSemibold, 16);
        tick.tintColor = SGAccentMark();
        cell.accessoryView = tick;
    }
    cell.accessibilityTraits = on ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

#pragma mark - presets

// A pick replaces every effect's settings, so the first pick each time the page opens saves them first,
// as one of the user's presets under this name, kept at the top of theirs: a tap on it puts them back.
static NSString *const kBeforePresets = @"Before presets";

// The user's presets, the settings from before the last round of picks first.
static NSArray<NSString *> *userPresetNames(void) {
    NSMutableArray<NSString *> *names = [SGDSPUserPresetNames() mutableCopy];
    if ([names containsObject:kBeforePresets]) {
        [names removeObject:kBeforePresets];
        [names insertObject:kBeforePresets atIndex:0];
    }
    return names;
}

// The built-in presets under their groups, then the user's, then Surprise me and Save. The last pick is ticked
// until something else is.
@interface SGDSPPresetList : SGPage
@end

@implementation SGDSPPresetList {
    NSArray<NSString *> *_groups;   // the built-in presets' group names, in the order the page shows them
    NSArray<NSString *> *_mine;
    NSIndexPath *_picked;
    UIView *_footer;
    BOOL _kept;   // the settings from before this page's first pick are saved
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Presets";
    _groups = SGDSPBuiltInPresetGroups();
    return self;
}

// One section per group of built-in presets, then the user's, then the two actions.
- (NSInteger)yoursSection { return (NSInteger)_groups.count; }
- (NSInteger)actionsSection { return (NSInteger)_groups.count + 1; }

- (void)viewDidLoad {
    [super viewDidLoad];
    _footer = SGNote(@"Picking a preset turns Audio effects on and replaces the other effects' settings. A built-in "
                      "preset leaves the Graphic EQ, your headphones' correction, as it is; your own presets keep every "
                      "effect, the Graphic EQ too. What you had before the first pick is kept under Yours as Before presets. "
                      "Surprise me picks one of the built-in presets at random. Swipe left on one of yours to delete it.");
    self.tableView.tableFooterView = _footer;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    SGFitNote(self.tableView, _footer, 16, 24);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _mine = userPresetNames();
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return [self actionsSection] + 1;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section < [self yoursSection]) return (NSInteger)SGDSPBuiltInPresetIndexes(_groups[(NSUInteger)section]).count;
    if (section == [self yoursSection]) return MAX((NSInteger)_mine.count, 1);
    return 2;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section > [self yoursSection]) return nil;
    return SGSectionHeader(table, section == [self yoursSection] ? @"Yours" : _groups[(NSUInteger)section]);
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section > [self yoursSection] ? SGSectionGap : UITableViewAutomaticDimension;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return nil;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return CGFLOAT_MIN;
}

// The built-in preset a row stands for.
- (NSInteger)builtInIndexAt:(NSIndexPath *)path {
    NSArray<NSNumber *> *indexes = SGDSPBuiltInPresetIndexes(_groups[(NSUInteger)path.section]);
    return indexes[(NSUInteger)path.row].integerValue;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"preset");
    if (path.section == [self actionsSection]) {
        if (path.row == 0) SGFillCell(cell, @"Surprise me", @"A built-in preset, picked at random", nil, @"dice");
        else SGFillCell(cell, @"Save current settings…", @"Every effect as it is now, under a name", nil, @"square.and.arrow.down");
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    if (path.section == [self yoursSection] && !_mine.count) {
        SGFillCell(cell, @"None saved yet", nil, SGGrey(), nil);
        cell.accessibilityTraits = UIAccessibilityTraitNone;
        return cell;
    }
    BOOL builtIn = path.section < [self yoursSection];
    NSString *name = builtIn ? SGDSPBuiltInPresetNames()[(NSUInteger)[self builtInIndexAt:path]] : _mine[(NSUInteger)path.row];
    NSString *detail = builtIn ? SGDSPBuiltInPresetDetail([self builtInIndexAt:path]) : nil;
    SGFillCell(cell, name, detail, nil, nil);
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    tick(cell, [path isEqual:_picked]);
    return cell;
}

- (BOOL)tableView:(UITableView *)table shouldHighlightRowAtIndexPath:(NSIndexPath *)path {
    return path.section != [self yoursSection] || _mine.count;
}

// Loading Before presets itself is the way back, so it is never written over by its own pick.
- (void)rememberBeforePresets:(NSString *)name {
    if (_kept || [name isEqualToString:kBeforePresets]) return;
    SGDSPSaveUserPreset(kBeforePresets);
    _kept = YES;
    _mine = userPresetNames();
}

- (void)reloadPresets {
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, (NSUInteger)[self yoursSection] + 1)]
                 withRowAnimation:UITableViewRowAnimationNone];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == [self actionsSection]) {
        if (path.row == 0) [self surprise];
        else [self askForName];
        return;
    }
    if (path.section == [self yoursSection] && !_mine.count) return;
    BOOL builtIn = path.section < [self yoursSection];
    NSString *name = builtIn ? nil : _mine[(NSUInteger)path.row];
    [self rememberBeforePresets:name];
    if (builtIn) SGDSPLoadBuiltInPreset([self builtInIndexAt:path]);
    else if (!SGDSPLoadUserPreset(name)) return;
    _picked = builtIn ? path : [NSIndexPath indexPathForRow:(NSInteger)[_mine indexOfObject:name] inSection:[self yoursSection]];
    [self reloadPresets];
}

// One of the built-in presets at random, ticked and scrolled to so the pick is visible.
- (void)surprise {
    NSInteger index = SGDSPRandomBuiltInPreset();
    if (index < 0) return;
    [self rememberBeforePresets:nil];
    SGDSPLoadBuiltInPreset(index);
    for (NSUInteger section = 0; section < _groups.count; section++) {
        NSUInteger row = [SGDSPBuiltInPresetIndexes(_groups[section]) indexOfObject:@(index)];
        if (row == NSNotFound) continue;
        _picked = [NSIndexPath indexPathForRow:(NSInteger)row inSection:(NSInteger)section];
        [self reloadPresets];
        [self.tableView scrollToRowAtIndexPath:_picked atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
        return;
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section != [self yoursSection] || !_mine.count) return nil;
    NSString *name = _mine[(NSUInteger)path.row];
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete"
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            SGDSPDeleteUserPreset(name);
            self->_mine = userPresetNames();
            NSIndexPath *picked = self->_picked;
            NSInteger yours = [self yoursSection];
            if (picked.section == yours && picked.row == path.row) self->_picked = nil;
            else if (picked.section == yours && picked.row > path.row) self->_picked = [NSIndexPath indexPathForRow:picked.row - 1 inSection:yours];
            // The rows under it close up; the last one gives way to the placeholder instead.
            if (self->_mine.count) [self.tableView deleteRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationAutomatic];
            else [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:(NSUInteger)yours] withRowAnimation:UITableViewRowAnimationFade];
            done(YES);
        }];
    delete.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

- (void)askForName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Save preset"
        message:@"A preset of the same name is replaced." preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Name";
        field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        field.keyboardAppearance = UIKeyboardAppearanceDark;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) return;
        SGDSPSaveUserPreset(name);
        self->_mine = userPresetNames();
        self->_picked = [NSIndexPath indexPathForRow:(NSInteger)[self->_mine indexOfObject:name] inSection:[self yoursSection]];
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, (NSUInteger)[self yoursSection] + 1)]
                     withRowAnimation:UITableViewRowAnimationFade];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

UIViewController *SGDSPPresetsPage(void) {
    return [SGDSPPresetList new];
}

#pragma mark - headphones

// AutoEq's headphones under a search field, the one in use ticked, with None above them. A tap downloads its
// GraphicEQ and turns the Graphic EQ on with it; None turns it off again. Pulling down fetches the list again.
// Above the field, Use for <the output playing now> remembers the pick for that output (AutoEq.m), and the
// outputs remembered so far are listed with their corrections, a swipe removing one. The field sits right over
// the list it searches, and while it is in use only the list stays under it, the way Settings' search does.
@interface SGDSPHeadphoneList : SGPage <UISearchBarDelegate>
@end

static const CGFloat kSearchTop = 8;   // the field's gap from the card over it

typedef NS_ENUM(NSInteger, SGDSPHeadphoneSection) {
    SGDSPHeadphoneOutput,       // Use for <output>, while an output is known and no search is on
    SGDSPHeadphoneRemembered,   // the remembered outputs, while there are any and no search is on
    SGDSPHeadphoneSearch,       // no rows: the search field is its header
    SGDSPHeadphoneNone,         // while no search is on
    SGDSPHeadphoneMessage,      // loading, or why the list did not come
    SGDSPHeadphoneAll,
    SGDSPHeadphoneSections,
};

@implementation SGDSPHeadphoneList {
    NSArray<SGAutoEqHeadphone *> *_all, *_shown;
    NSString *_message;          // loading, or why the list did not come
    BOOL _failed;
    NSString *_applying;         // the path being downloaded
    NSUInteger _applyGeneration; // which download the callbacks belong to
    NSUInteger _loadGeneration;  // which list request the completions belong to
    NSString *_pendingLoadFailure; // a list failure that arrived before the page was on screen
    NSArray<NSDictionary<NSString *, NSString *> *> *_remembered;
    UISearchBar *_search;
    UIView *_searchHeader, *_header, *_footer;
    BOOL _searching;             // the field in use, so only the list shows under it
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Headphones";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *table = self.tableView;
    table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _search = [UISearchBar new];
    _search.placeholder = @"Search headphones";
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _search.keyboardAppearance = UIKeyboardAppearanceDark;
    _search.delegate = self;
    // The table insets the header to the cards' width; the bar reaches past them by the room it keeps
    // around its field, so the field lines up with the cards.
    _searchHeader = [UIView new];
    _search.translatesAutoresizingMaskIntoConstraints = NO;
    [_searchHeader addSubview:_search];
    [NSLayoutConstraint activateConstraints:@[
        [_search.leadingAnchor constraintEqualToAnchor:_searchHeader.leadingAnchor constant:-8],
        [_search.trailingAnchor constraintEqualToAnchor:_searchHeader.trailingAnchor constant:8],
        [_search.topAnchor constraintEqualToAnchor:_searchHeader.topAnchor constant:kSearchTop],
        [_search.heightAnchor constraintEqualToConstant:44],
    ]];
    _header = SGNote(@"Corrections that make your headphones sound neutral, measured by AutoEq. Picking one turns Audio effects and the Graphic EQ on with it.");
    table.tableHeaderView = _header;
    _footer = SGNote(@"From AutoEq by Jaakko Pasanen, MIT License. Pull down to fetch the list again.");
    table.tableFooterView = _footer;
    self.refreshControl = [UIRefreshControl new];
    [self.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    _remembered = SGAutoEqRememberedOutputs();
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(outputsChanged) name:SGAutoEqOutputsChangedNotification object:nil];
    [self load:NO];
}

// The first load can finish before the page is in a window: keep that alert for when it is, rather than
// losing the explanation and leaving only the row.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_pendingLoadFailure) {
        NSString *message = _pendingLoadFailure;
        _pendingLoadFailure = nil;
        [self showLoadFailure:message];
    }
}

// A list that did not come is not a spinner to leave running: the page says so in a row and, when there
// is no saved list to fall back to, here too. Try again is the row's own tap without the trip to the top.
- (void)showLoadFailure:(NSString *)message {
    if (!self.view.window || self.presentedViewController) {
        _pendingLoadFailure = [message copy];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Couldn't load headphones"
                                                                   message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Try again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self load:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// Another output connected, or a pick changed what one remembers.
- (void)outputsChanged {
    _remembered = SGAutoEqRememberedOutputs();
    // A pending engine check must not undo a pick that a route or remembered-output change has replaced.
    // The notification raised while an apply is finishing still belongs to that apply.
    if (!_applying) _applyGeneration++;
    [self reload:UITableViewRowAnimationNone];
}

// Every section but the field's: reloading the header the field is in would take the keyboard away mid-word.
- (void)reload:(UITableViewRowAnimation)animation {
    NSMutableIndexSet *sections = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, SGDSPHeadphoneSections)];
    [sections removeIndex:SGDSPHeadphoneSearch];
    [self.tableView reloadSections:sections withRowAnimation:animation];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    SGFitNote(self.tableView, _header, 4, 8);
    SGFitNote(self.tableView, _footer, 16, 24);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)refresh {
    [self load:YES];
}

- (void)load:(BOOL)refresh {
    NSUInteger generation = ++_loadGeneration;
    if (!_all) _message = @"Loading AutoEq's list…";
    _failed = NO;
    // From viewDidLoad the table has not asked for its rows yet, and will.
    if (self.tableView.window) [self reload:UITableViewRowAnimationNone];
    SGAutoEqLoadIndex(refresh, ^(NSArray<SGAutoEqHeadphone *> *headphones, NSString *error) {
        // An older request can finish after a newer one; it must not put its list or error over it, nor
        // stop the newer request's pull-to-refresh spinner.
        if (generation != self->_loadGeneration) return;
        [self.refreshControl endRefreshing];
        if (headphones) self->_all = headphones;
        self->_failed = error != nil;
        self->_message = error ? [NSString stringWithFormat:@"%@. Tap to try again.", error] : nil;
        [self filter];
        // A saved list still makes a failed refresh worth keeping, with the error over it. With none,
        // the page would otherwise be a search field and None, which reads as a silent failure.
        if (error && (refresh || !self->_all.count)) {
            [self showLoadFailure:error];
        }
    });
}

- (void)filter {
    _shown = SGAutoEqSearch(_all ?: @[], _search.text);
    BOOL searching = _search.isFirstResponder || _search.text.length > 0;
    BOOL changed = searching != _searching;
    _searching = searching;
    // No fade: one over thousands of rows leaves the cards half drawn while the field moves up.
    [self reload:UITableViewRowAnimationNone];
    // What went from over the field could have taken it off the screen.
    if (changed && searching) {
        [self.tableView scrollRectToVisible:[self.tableView rectForHeaderInSection:SGDSPHeadphoneSearch] animated:YES];
    }
}

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {
    [self filter];
}

- (void)searchBarTextDidBeginEditing:(UISearchBar *)bar {
    [self filter];
}

- (void)searchBarTextDidEndEditing:(UISearchBar *)bar {
    [self filter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar {
    [bar resignFirstResponder];
}

// Whether a headphone's correction is what the Graphic EQ plays, rather than nothing or the user's own curve.
static BOOL headphoneInUse(void) {
    return SGDSPSwitch(SGKeyDSPGraphicEq) && SGDSPGraphicEqPath().length;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return SGDSPHeadphoneSections;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case SGDSPHeadphoneMessage: return _message ? 1 : 0;
        case SGDSPHeadphoneOutput: return SGAutoEqOutputUID() && !_searching ? 1 : 0;
        case SGDSPHeadphoneRemembered: return _searching ? 0 : (NSInteger)_remembered.count;
        case SGDSPHeadphoneSearch: return 0;
        case SGDSPHeadphoneNone: return _searching ? 0 : 1;
        default: return _all && !_shown.count && _search.text.length ? 1 : (NSInteger)_shown.count;
    }
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section == SGDSPHeadphoneSearch) return _searchHeader;
    return section == SGDSPHeadphoneRemembered && [self tableView:table numberOfRowsInSection:section] ? SGSectionHeader(table, @"Remembered outputs") : nil;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    if (section == SGDSPHeadphoneSearch) return kSearchTop + 44 + 4;
    if ([self tableView:table numberOfRowsInSection:section] == 0) return CGFLOAT_MIN;
    return section == SGDSPHeadphoneRemembered ? UITableViewAutomaticDimension : SGSectionGap;
}

- (NSString *)outputFooter {
    NSString *name = SGAutoEqOutputName();
    return [NSString stringWithFormat:@"With this on, the correction you pick is kept for %@. It comes back each time audio plays through "
            "%@, and goes off on outputs with none remembered.", name, name];
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return section == SGDSPHeadphoneOutput && [self tableView:table numberOfRowsInSection:section] ? SGSectionFooter(table, [self outputFooter]) : nil;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return section == SGDSPHeadphoneOutput && [self tableView:table numberOfRowsInSection:section] ? SGSectionFooterHeight(table, [self outputFooter]) : CGFLOAT_MIN;
}

// A remembered output's correction, by name.
static NSString *correctionName(NSString *path) {
    return path.length ? SGAutoEqNameOf(path) : @"None";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"headphone");
    cell.accessoryView = nil;
    if (path.section == SGDSPHeadphoneOutput) {
        NSString *uid = SGAutoEqOutputUID();
        BOOL remembered = SGAutoEqOutputRemembered(uid);
        NSString *current = correctionName(headphoneInUse() ? SGDSPGraphicEqPath() : nil);
        SGFillCell(cell, [NSString stringWithFormat:@"Use for %@", SGAutoEqOutputName()],
                   remembered ? [NSString stringWithFormat:@"%@ while it plays", current] : [NSString stringWithFormat:@"Remember %@ for this output", current], nil, nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = [UISwitch new];
        toggle.onTintColor = SGGreen();
        toggle.on = remembered;
        [toggle addTarget:self action:@selector(useToggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.accessibilityTraits = UIAccessibilityTraitNone;
        return cell;
    }
    if (path.section == SGDSPHeadphoneRemembered) {
        NSDictionary<NSString *, NSString *> *output = _remembered[(NSUInteger)path.row];
        BOOL now = [output[@"uid"] isEqualToString:SGAutoEqOutputUID()];
        SGFillCell(cell, output[@"name"], now ? [NSString stringWithFormat:@"%@ · playing now", correctionName(output[@"path"])] : correctionName(output[@"path"]), nil, nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessibilityTraits = UIAccessibilityTraitNone;
        cell.accessibilityHint = @"Swipe left to remove";
        return cell;
    }
    cell.accessibilityHint = nil;
    if (path.section == SGDSPHeadphoneMessage) {
        SGFillCell(cell, _message, nil, _failed ? SGRed() : SGGrey(), _failed ? @"exclamationmark.triangle.fill" : nil);
        cell.selectionStyle = _failed ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
        return cell;
    }
    cell.accessibilityValue = nil;
    if (path.section == SGDSPHeadphoneNone) {
        SGFillCell(cell, @"None", nil, nil, nil);
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        tick(cell, !headphoneInUse());
        return cell;
    }
    if (!_shown.count) {
        SGFillCell(cell, @"No headphones match", nil, SGGrey(), nil);
        cell.accessibilityTraits = UIAccessibilityTraitNone;
        return cell;
    }
    SGAutoEqHeadphone *headphone = _shown[(NSUInteger)path.row];
    SGFillCell(cell, headphone.name, headphone.source, nil, nil);
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if ([headphone.path isEqualToString:_applying]) {
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        spinner.color = SGGrey();
        spinner.accessibilityLabel = @"Applying";
        [spinner startAnimating];
        cell.accessoryView = spinner;
        // The cell is what VoiceOver reads, not the spinner in it.
        cell.accessibilityValue = @"Applying";
        return cell;
    }
    tick(cell, headphoneInUse() && [headphone.path isEqualToString:SGDSPGraphicEqPath()]);
    return cell;
}

- (BOOL)tableView:(UITableView *)table shouldHighlightRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == SGDSPHeadphoneMessage) return _failed;
    if (path.section == SGDSPHeadphoneOutput || path.section == SGDSPHeadphoneRemembered) return NO;
    return (path.section == SGDSPHeadphoneNone || _shown.count > 0) && !_applying;
}

- (void)useToggled:(UISwitch *)toggle {
    SGAutoEqRememberOutput(toggle.on);
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section != SGDSPHeadphoneRemembered) return nil;
    NSString *uid = _remembered[(NSUInteger)path.row][@"uid"];
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Remove"
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            SGAutoEqForgetOutput(uid);
            done(YES);
        }];
    remove.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == SGDSPHeadphoneMessage) {
        if (_failed) [self load:YES];
        return;
    }
    if (_applying || path.section == SGDSPHeadphoneOutput || path.section == SGDSPHeadphoneRemembered) return;
    if (path.section == SGDSPHeadphoneNone) {
        // Only a headphone's correction is taken off: a curve of the user's own, with no headphone, stays.
        // A pending engine check from the pick just made must not put that pick back.
        _applyGeneration++;
        SGAutoEqTakeOff();
        [self reload:UITableViewRowAnimationNone];
        return;
    }
    if (!_shown.count) return;
    SGAutoEqHeadphone *headphone = _shown[(NSUInteger)path.row];
    NSUInteger generation = ++_applyGeneration;
    NSUInteger beforeRevision = SGDSPErrorRevision(SGKeyDSPGraphicEq);
    _applying = headphone.path;
    [self reload:UITableViewRowAnimationNone];
    SGAutoEqApply(headphone, ^(NSString *error) {
        // A second pick can start before the first download ends; its callbacks must not clear the
        // spinner or claim the error of the newer one.
        if (generation != self->_applyGeneration) return;
        self->_applying = nil;
        [self reload:UITableViewRowAnimationNone];
        if (error) {
            showAlert(self, [NSString stringWithFormat:@"Could not apply %@", headphone.name], error);
            return;
        }
        // The engine applies on its queue a moment after the keys are set. A curve it refuses would
        // otherwise leave a tick on the row and no explanation until the Audio effects page is opened.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation != self->_applyGeneration) return;
            NSString *now = SGDSPError(SGKeyDSPGraphicEq);
            // The revision catches a refusal whose wording is identical to the error already on screen.
            if (!now.length || SGDSPErrorRevision(SGKeyDSPGraphicEq) == beforeRevision) return;
            // The keys were set before the engine could know it would refuse them. Put the previous
            // curve, switches and remembered pick back, so reopening this page does not tick a
            // correction that never played.
            SGAutoEqUndoApply();
            [self reload:UITableViewRowAnimationNone];
            showAlert(self, [NSString stringWithFormat:@"Could not apply %@", headphone.name], now);
        });
    });
}

@end

UIViewController *SGDSPHeadphonesPage(void) {
    return [SGDSPHeadphoneList new];
}

NSString *SGDSPHeadphoneSummary(void) {
    NSString *path = SGDSPGraphicEqPath();
    return path.length && SGDSPSwitch(SGKeyDSPGraphicEq) ? SGAutoEqNameOf(path) : @"None";
}
