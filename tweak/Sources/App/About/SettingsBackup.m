// A backup of the settings page: every preference this mod owns written out as one JSON file, and the same file
// read back. It is the whole `spotifyglass.` namespace, so the user's own audio presets come with it, as do the
// icons picked, the fonts imported and the switches of every page — there is no list here to fall out of date.
//
// Chroma 1.2.0-beta.3's free settings backup is the model (its notes say it brings the downloaded audio presets
// along); nothing of its code is used. Import never removes a key it did not read: the file's keys are written
// over the current ones, and anything the file does not mention stays as it was.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"
#import "Shared/AudioEffects/AudioEffectsPresets.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Only the mod's own keys: Spotify's preferences share the same defaults and are not ours to write.
static NSString *const kPrefix = @"spotifyglass.";

static NSDictionary<NSString *, id> *exportedSettings(void) {
    NSMutableDictionary *exported = [NSMutableDictionary dictionary];
    NSDictionary *all = [NSUserDefaults.standardUserDefaults dictionaryRepresentation];
    for (NSString *key in all) {
        if ([key hasPrefix:kPrefix]) exported[key] = all[key];
    }
    return exported;
}

static NSString *exportName(void) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"yyyy-MM-dd-HHmm";
    return [NSString stringWithFormat:@"PwEevee-settings-%@.json", [formatter stringFromDate:NSDate.date]];
}

static void shareSettings(void) {
    NSDictionary *settings = exportedSettings();
    NSError *error = nil;
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{@"PwEevee settings": @1, @"keys": settings}
                                                   options:NSJSONWritingPrettyPrinted error:&error];
    if (!json) {
        SGLog(@"backup: cannot write the settings out: %@", error.localizedDescription);
        return;
    }
    NSURL *file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:exportName()]];
    if (![json writeToURL:file atomically:YES]) {
        SGLog(@"backup: cannot write %@", file.lastPathComponent);
        return;
    }
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
    UIViewController *top = SGTopController();
    share.popoverPresentationController.sourceView = top.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
    [top presentViewController:share animated:YES completion:nil];
    SGLog(@"backup: %lu preference(s) written to %@", (unsigned long)settings.count, file.lastPathComponent);
}

// Reads the file and puts every key in it back, then offers the restart that makes the build read them.
static void applySettings(NSURL *file) {
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfURL:file options:0 error:&error];
    id read = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&error] : nil;
    NSDictionary *keys = [read isKindOfClass:NSDictionary.class] ? read[@"keys"] : nil;
    if (![keys isKindOfClass:NSDictionary.class]) {
        SGLog(@"backup: %@ is not a settings file: %@", file.lastPathComponent, error.localizedDescription);
        UIAlertController *bad = [UIAlertController alertControllerWithTitle:@"Not a settings file"
                                                                    message:@"Pick a file this page exported."
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [bad addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:bad animated:YES completion:nil];
        return;
    }
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSUInteger written = 0;
    for (NSString *key in keys) {
        if (![key isKindOfClass:NSString.class] || ![key hasPrefix:kPrefix]) continue;
        id value = keys[key];
        if ([value isKindOfClass:NSNull.class]) [store removeObjectForKey:key];
        else [store setObject:value forKey:key];
        written++;
    }
    [store synchronize];
    SGLog(@"backup: %lu preference(s) read from %@", (unsigned long)written, file.lastPathComponent);
    UIAlertController *done = [UIAlertController alertControllerWithTitle:@"Settings restored"
                                                                  message:[NSString stringWithFormat:@"%lu preference(s) written. Restart Spotify to have every page read them.",
                                                                           (unsigned long)written]
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [done addAction:[UIAlertAction actionWithTitle:@"Restart Spotify" style:UIAlertActionStyleDestructive
                                          handler:^(UIAlertAction *action) { SGRestartSpotify(); }]];
    [done addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:done animated:YES completion:nil];
}

@interface SGSettingsBackupPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^picked)(NSURL *file);
@end

@implementation SGSettingsBackupPicker
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    void (^picked)(NSURL *) = self.picked;
    self.picked = nil;
    if (picked && urls.firstObject) picked(urls.firstObject);
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)picker {
    self.picked = nil;
}
@end

static SGSettingsBackupPicker *sg_picker;   // alive while its picker is up

static void importSettings(void) {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    sg_picker = [SGSettingsBackupPicker new];
    sg_picker.picked = ^(NSURL *file) { applySettings(file); };
    picker.delegate = sg_picker;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

UIViewController *SGSettingsBackupPage(void) {
    SGModRow *exportRow = SGActionRow(@"Export settings",
        @"Every PwEevee preference as one JSON file — your audio presets included — to AirDrop or save in Files",
        ^{ shareSettings(); });
    exportRow.symbol = @"square.and.arrow.up";
    SGModRow *importRow = SGActionRow(@"Import settings",
        @"Reads a file this page exported and puts every key in it back; keys it does not mention are left alone",
        ^{ importSettings(); });
    importRow.symbol = @"square.and.arrow.down";
    SGModRow *count = SGStatRow(@"Preferences in this build", ^NSString *{
        return [NSString stringWithFormat:@"%lu", (unsigned long)exportedSettings().count];
    });
    SGModRow *presets = SGStatRow(@"Your audio presets", ^NSString *{
        id saved = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyDSPUserPresets];
        return [saved isKindOfClass:NSDictionary.class] ? [NSString stringWithFormat:@"%lu", (unsigned long)[saved count]] : @"0";
    });

    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Settings backup"
        intro:@"A backup is one file with every setting this build stores: pages, switches, sliders, audio presets, "
              @"fonts, the icon picked and this build's own caches of choices. It is not a backup of Spotify's "
              @"account, playlists, downloads or of the files Local files added."
        sections:@[
            SGNotedSection(@"Back up", @[exportRow, importRow],
                @"Export writes the file; Import reads it back over what is stored now. Both work offline, and the "
                @"file is plain JSON, so it can be read or edited by hand."),
            SGNotedSection(@"What it holds", @[count, presets],
                @"Ported from Chroma 1.2.0-beta.3's free settings backup, which also carries the saved audio "
                @"presets; Chroma's Plus-only parts are not here."),
        ]
        footer:nil];
    page.hidesModeNote = YES;
    return page;
}
