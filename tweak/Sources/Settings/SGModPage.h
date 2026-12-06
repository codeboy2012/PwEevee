// A page of sections of rows, the shape of every feature's settings page.
#import "SGPage.h"

@interface SGModRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *key;
@property (nonatomic) BOOL defaultOn;
@property (nonatomic) BOOL flag;
@property (nonatomic) BOOL forceOff;
@property (nonatomic, copy) UIViewController *(^page)(void);
@property (nonatomic, copy) NSString *(^value)(void);
@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy) NSString *warning;
@property (nonatomic, copy) void (^changed)(BOOL on);   // after the switch is stored; the page reloads
@property (nonatomic, strong) UIColor *color;   // title, subtitle and symbol, for a warning row
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, strong) UIImage *image;
// An ⓘ button beside the row's switch, whose tap reads this out under the row's title.
@property (nonatomic, copy) NSString *info;
@property (nonatomic, copy) BOOL (^visible)(void);
// A destructive action offered by swiping the row left; the row itself keeps its usual tap.
@property (nonatomic, copy) void (^destructiveAction)(void);
// A row that is visible but cannot be used until this says yes, such as Submit while it is sending.
@property (nonatomic, copy) BOOL (^enabled)(void);
// A choice row's: a line under each name in its list, in the same order, and what runs once one is stored.
@property (nonatomic, copy) NSArray<NSString *> *choiceNotes;
@property (nonatomic, copy) NSString *choiceFooter;   // under a choice row's list
@property (nonatomic, copy) void (^chosen)(NSInteger index);
@property (nonatomic) double minimum, maximum, step;
@property (nonatomic, copy) double (^number)(void);
@property (nonatomic, copy) void (^setNumber)(double value);
@property (nonatomic, copy) NSString *(^format)(double value);
@property (nonatomic, copy) double (^progress)(void);
@property (nonatomic, copy) NSNotificationName refreshOn;
// A request is running for this row: its accessory becomes an activity spinner, and its value is redrawn
// while the page is visible. Used by the update checker to show that it is really asking GitHub.
@property (nonatomic, copy) BOOL (^busy)(void);
// The key of a switch this row waits on: until it is on, the row is dimmed and cannot be used.
@property (nonatomic, copy) NSString *waitsOn;
// PwEevee owns what this row sets (another mod's copy of it, or one of its groups): shown dimmed, not usable.
@property (nonatomic) BOOL locked;
@end

@interface SGModSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSArray<SGModRow *> *rows;
@property (nonatomic, copy) NSString *footer;
@end

@interface SGModPage : SGPage
- (instancetype)initWithTitle:(NSString *)title intro:(NSString *)intro sections:(NSArray<SGModSection *> *)sections footer:(NSString *)footer;
// A page-specific card above the intro. The root settings page uses it for the 3.6 identity header; nil
// leaves the old header alone. The page sizes and places it with the rest of its header.
@property (nonatomic, strong) UIView *heroView;
// Whether the top of the page stays quiet about Regular Spotify Mode being on. The Maintenance page turns
// it off there, so it does not need telling; every other settings page shows the notice.
@property (nonatomic) BOOL hidesModeNote;
// Re-reads every row's visible block so rows that come and go on their own appear or leave now.
- (void)refreshVisibility;
// Replaces every section and row, for a page whose list is built from storage that actions can change.
- (void)replaceSections:(NSArray<SGModSection *> *)sections;
@end

// The intro of every page whose switches the hooks read at launch.
extern NSString *const SGRestartNote;

// Posted after an alert has decided a switch's value, so the page draws its rows again.
extern NSNotificationName const SGModPageRedrawNotification;

SGModRow *SGSwitchRow(NSString *title, NSString *subtitle, NSString *key);   // on until switched off
SGModRow *SGHideRow(NSString *title, NSString *subtitle, NSString *key);     // off until switched on
// A switch for something the mod adds rather than takes away: off until it is asked for.
SGModRow *SGOptionRow(NSString *title, NSString *subtitle, NSString *key);
// A switch whose work is not finished: turning it on says so first, and offers the repo.
SGModRow *SGUnstableRow(NSString *title, NSString *subtitle, NSString *key, NSString *warning);
SGModRow *SGFlagRow(NSString *title, NSString *key);   // forces one of Spotify's flags on
SGModRow *SGKillRow(NSString *title, NSString *key);   // forces a flag Spotify ships on off
SGModRow *SGStatRow(NSString *title, NSString *(^value)(void));
SGModRow *SGActionRow(NSString *title, NSString *subtitle, void (^action)(void));
// Red, with a warning symbol: something is wrong and tapping the row says what to do about it.
SGModRow *SGWarningRow(NSString *title, NSString *subtitle, void (^action)(void));
SGModRow *SGPageRow(NSString *title, UIViewController *(^page)(void));
SGModRow *SGChoiceRow(NSString *title, NSString *subtitle, NSString *key, NSArray<NSString *> *choices, NSInteger fallback);
// A title and a value that opens a menu of choices; nothing is stored here, `chosen` does that.
SGModRow *SGMenuRow(NSString *title, NSArray<NSString *> *choices, NSString *(^value)(void), void (^chosen)(NSInteger index));
SGModRow *SGSliderRow(NSString *title, NSString *subtitle, double minimum, double maximum, double step,
                      double (^get)(void), void (^set)(double value), NSString *(^format)(double value));
SGModRow *SGLinkRow(NSString *title, NSString *subtitle, NSString *url);
SGModRow *SGStatActionRow(NSString *title, NSString *subtitle, NSString *(^value)(void), void (^action)(void));
SGModSection *SGSection(NSString *title, NSArray<SGModRow *> *rows);
SGModSection *SGNotedSection(NSString *title, NSArray<SGModRow *> *rows, NSString *footer);
// Gives a row its leading symbol, drawn on a tile unless the row has a colour of its own.
SGModRow *SGWithSymbol(SGModRow *row, NSString *symbol);
