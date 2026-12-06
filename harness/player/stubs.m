// What the player harness does not compile: the Kit's hooks (SGRAccent.x, SGRRepaint.x), the rest of
// the player's hooks, the lyrics store and the haptics. Everything here answers the way the phone would
// for one track with lyrics, so the redesign's own code is what is being looked at. The player itself
// is a mock the harness drives: SGRHarnessSetTrack reports a track change to every observer.
#import <UIKit/UIKit.h>
#import "Shared/Lyrics/Lyrics.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Player/PlayerState.h"
#import "Redesigned/Lyrics/LyricsLook.h"

#pragma mark - SGRAccent.x, SGRRepaint.x

UIColor *SGRAccentColor(void) { return nil; }
NSString *SGEeveeLocalizedString(NSString *key) {
    const char *value = getenv("HARNESS_EEVEE_LOCALIZED");
    return value ? @(value) : nil;
}
__weak UIView *sgr_nowPlayingRoot = nil;
__weak UIView *sgr_nowPlayingCard = nil;
__weak UIView *sgr_lyricsPageRoot = nil;
__weak UIView *sgr_playlistRoot = nil;

#pragma mark - Shared/Player/PlayerEvents.x

NSString *const SGPlayerTransitionNotification = @"spotifyglass.playerTransition";
NSString *const SGPlayerTransitionEndedNotification = @"spotifyglass.playerTransitionEnded";
CFTimeInterval SGPlayerTransitionEnds(void) { return 0; }

#pragma mark - Shared/Player/PlayerState.x

NSString *SGURIString(id uri) {
    if ([uri isKindOfClass:NSString.class]) return uri;
    if ([uri isKindOfClass:NSURL.class]) return ((NSURL *)uri).absoluteString;
    return nil;
}

// A player that plays what the harness tells it to, reporting on the main thread the way
// Shared/Player/PlayerState.x moves Spotify's reports onto it.
@implementation SPTPlayerTrack
@end
@implementation SPTPlayerOptions
@end
@implementation SPTPlayerState
@end

static NSHashTable *sg_observers;
static SPTPlayerState *sg_state;

void SGAddPlayerStateObserver(id observer) {
    if (!sg_observers) sg_observers = [NSHashTable weakObjectsHashTable];
    [sg_observers addObject:observer];
}
SPTPlayerState *SGPlayerState(void) { return sg_state; }

// `imageURI` is the xlarge picture as Spotify's metadata has it, spotify:image:<40 hex digits>, or nil for
// a track whose metadata names none.
void SGRHarnessSetTrack(NSString *uri, NSString *imageURI, BOOL paused) {
    SPTPlayerTrack *track = [SPTPlayerTrack new];
    [track setValue:uri forKey:@"URI"];
    NSMutableDictionary *metadata = [@{@"title": uri} mutableCopy];
    if (imageURI) {
        // The four sizes share the picture's last 24 digits (out/karaoke-diag.log:174-177 on the phone).
        NSString *hash = [imageURI substringFromIndex:imageURI.length - 24];
        metadata[@"image_xlarge_url"] = imageURI;
        metadata[@"image_large_url"] = imageURI;
        metadata[@"image_url"] = [@"spotify:image:ab67616d00001e02" stringByAppendingString:hash];
        metadata[@"image_small_url"] = [@"spotify:image:ab67616d00004851" stringByAppendingString:hash];
    }
    [track setValue:metadata forKey:@"metadata"];
    SPTPlayerState *state = [SPTPlayerState new];
    [state setValue:track forKey:@"track"];
    [state setValue:@(paused) forKey:@"isPaused"];
    [state setValue:@(!paused) forKey:@"isPlaying"];
    sg_state = state;
    for (id<SGPlayerStateObserver> observer in sg_observers.allObjects) [observer playerStateDidChange:state];
}

#pragma mark - Redesigned/Player/PlayerControls.x

static NSString *const kHarnessLyricsBlurByTrackKey = @"spotifyglass.redesign.player.lyricsBlurByTrack";

BOOL SGRPlayerMotionLyricsBlurEnabled(void) {
    NSString *track = SGURIString(SGPlayerState().track.URI);
    NSNumber *enabled = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kHarnessLyricsBlurByTrackKey][track];
    return !enabled || enabled.boolValue;
}

void SGRPlayerLyricsBlurControlRefresh(void);

void SGRPlayerMotionSetLyricsBlurEnabled(BOOL enabled) {
    NSString *track = SGURIString(SGPlayerState().track.URI);
    if (!track.length) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *preferences = [[defaults dictionaryForKey:kHarnessLyricsBlurByTrackKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (enabled) [preferences removeObjectForKey:track];
    else preferences[track] = @NO;
    [defaults setObject:preferences forKey:kHarnessLyricsBlurByTrackKey];
    SGRPlayerLyricsBlurControlRefresh();
}

void SGRPlayerLyricsBlurControlRefresh(void) {}

#pragma mark - Shared/Haptics

void SGPlayFeedback(NSInteger feedback) {}
void SGPrepareFeedback(NSInteger feedback) {}

#pragma mark - Shared/LyricsSources

NSString *SGLyricsCreditFor(NSString *trackID) { return @"the harness"; }

#pragma mark - Shared/Lyrics/KaraokeSource.x

static NSArray<SGKaraokeLine *> *sg_lines;
static NSString *sg_track = @"harness";
static NSInteger sg_position;
static CFTimeInterval sg_started;

NSString *SGKaraokePlayingTrack(void) { return sg_track; }
NSArray<SGKaraokeLine *> *SGKaraokeLinesForTrack(NSString *trackID) { return sg_lines; }
void SGKaraokeKeepLines(NSString *trackID, NSArray<SGKaraokeLine *> *lines) { sg_lines = lines; }
void SGKaraokeRequestLyrics(NSString *trackID) {}
id SGKaraokePlayer(void) { return nil; }
SPTPlayerTrack *SGKaraokeTrackFor(NSString *trackID) { return nil; }
void SGKaraokeRememberTrack(SPTPlayerTrack *track) {}

// The song runs on from the moment the harness started it, so the sweep is alive in a screenshot.
NSInteger SGKaraokePositionMs(void) {
    if (!sg_started) return sg_position;
    return sg_position + (NSInteger)((CACurrentMediaTime() - sg_started) * 1000);
}
void SGKaraokeSeek(NSInteger ms) {
    sg_position = ms;
    sg_started = CACurrentMediaTime();
}
void SGRHarnessPlayFrom(NSInteger ms) { SGKaraokeSeek(ms); }

#pragma mark - the rest of the player, in no-ops

#import <objc/runtime.h>

void MSHookMessageEx(Class cls, SEL sel, IMP replacement, IMP *result) { if (result) *result = NULL; }

NSString *const SGKaraokeLinesDidChangeNotification = @"spotifyglass.karaokeLinesDidChange";
NSString *const SGLocalFileEditsDidChangeNotification = @"spotifyglass.localFileEditsDidChange";
NSString *const SGLyricsLookDidChangeNotification = @"spotifyglass.lyricsLookDidChange";
NSString *const SGRLyricsLookDidChangeNotification = @"spotifyglass.redesign.lyricsLookDidChange";

SGRLyricsLook SGRLyricsLookNow(void) { return (SGRLyricsLook){30, 24, 1, 1, 1}; }
SGRLyricsAnimation SGRLyricsAnimationNow(void) { return (SGRLyricsAnimation){NO, 2.5, 0, 0, 0, NO, 22, 0.97, 700, 0.7, 0.86, 0.04, 0.35}; }
UIFont *SGRLyricsFont(CGFloat size, UIFontWeight weight) { return [UIFont systemFontOfSize:size weight:weight]; }
NSString *const SGLyricsRomanisedDidChangeNotification = @"spotifyglass.lyricsRomanisedDidChange";
NSString *const SGLyricsTranslationsDidChangeNotification = @"spotifyglass.lyricsTranslationsDidChange";
NSString *const SGLyricsMeaningMarkersDidChangeNotification = @"spotifyglass.lyricsMeaningMarkersDidChange";

BOOL SGKaraokeLooking(NSString *trackID) { return NO; }
BOOL SGLyricsLooksJapanese(NSArray *lines) { return NO; }
NSString *SGLyricsRomanised(NSString *text, BOOL japanese) { return nil; }
NSString *SGLyricsTranslationTarget(void) { return @"en"; }
NSString *SGLyricsSongName(NSString *trackID) { return nil; }
void SGLyricsSyncSavedTranslation(NSString *track, NSString *language, NSArray *lines) {}
void SGLyricsSaveTranslation(NSString *track, NSString *language, NSArray *lines) {}
NSString *SGTrackArtworkCoverPath(NSDictionary *edit) { return nil; }
NSDictionary *SGTrackEditFor(NSString *uri, NSString *albumURI) { return nil; }
NSInteger SGTranslatorChoice(void) { return 1; }
NSString *SGCloudProviderName(void) { return @"the cloud"; }
BOOL SGCloudProviderNeedsKey(void) { return NO; }
BOOL SGCloudHasKey(void) { return NO; }
void SGLyricsTranslateWithCloud(NSString *track, NSArray *lines, NSString *language, void (^progress)(NSArray *, NSString *), void (^done)(NSArray *, NSString *)) {}
void SGLyricsTranslateWithPublic(NSString *track, NSArray *lines, NSString *language, void (^done)(NSArray *, NSString *)) {}
BOOL SGLyricsMeaningMarkersShown(void) { return NO; }
void SGLyricsMeaningsFor(NSString *track, NSArray *lines, void (^done)(NSDictionary *)) {}
void SGRShowMeanings(NSString *line, NSArray *meanings) {}
double SGPlayerSpeed(void) { return 1; }
BOOL SGPlayerSpeedAllowed(void) { return NO; }
void SGSetPlayerSpeed(double speed) {}
BOOL SGRPlayerFollowsCover(void) { return NO; }
void SGRPlayerSetCoverAccent(UIColor *cover) {}
void SGRPlayerPaintCover(UIView *stack) {}
BOOL SGRPlayerPlaceVolume(UIView *stack, UIView *controls, UIView *row, CGFloat margin) { return NO; }
BOOL SGRPlayerVolumeOn(void) { return NO; }
void SGRPlayerShowLandscape(BOOL show) {}
void SGRPlayerMotionLyricsChanged(void) {}
void SGRPlayerMotionFieldLaidOut(void) {}
void SGRPlayerMotionCoverLaidOut(void) {}
BOOL SGRPlayerMotionShowing(void) { return NO; }
void SGRPlayerVisualiserUpdate(void) {}
BOOL SGRPlayerVisualiserShowing(void) { return NO; }
void SGRPlayerLyricsBackdropUpdate(void) {}
UIViewController *SGTopController(void) { return UIApplication.sharedApplication.keyWindow.rootViewController; }

@interface SGOnDeviceTranslation : NSObject
@end

@implementation SGOnDeviceTranslation
+ (BOOL)translationAvailable { return NO; }
+ (BOOL)appleIntelligenceAvailable:(NSString *)languageTag { return NO; }
+ (void)translate:(NSArray<NSString *> *)lines to:(NSString *)languageTag done:(void (^)(NSArray<NSString *> *, NSString *))done {}
+ (void)translateWithAppleIntelligence:(NSArray<NSString *> *)lines to:(NSString *)languageTag song:(NSString *)song progress:(void (^)(NSArray<NSString *> *))progress done:(void (^)(NSArray<NSString *> *, NSString *))done {}
@end
