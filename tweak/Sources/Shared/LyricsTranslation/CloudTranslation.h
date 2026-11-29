// Translating a song's lyrics, three ways: on the iPhone (the default: Apple's Translate, or Apple
// Intelligence), through a public web translator that needs no key, or through a cloud model on the
// user's own key. The key lives in the Keychain, never in the settings, so a settings export never
// carries it; only the lyrics' text and the language go out, and only when the user asks for them.
#import <UIKit/UIKit.h>

@class SGKaraokeLine, SGModRow, SGModSection;

// 0 on device, 1 public translator, 2 cloud model.
#define SGKeyLyricsTranslator @"spotifyglass.lyrics.translator"
// Which cloud model: the index into SGCloudProviderNames().
#define SGKeyLyricsCloudProvider @"spotifyglass.lyrics.cloud.provider"

NSInteger SGTranslatorChoice(void);          // 0, 1 or 2
NSString *SGTranslatorChoiceName(void);
NSArray<NSString *> *SGCloudProviderNames(void);
NSInteger SGCloudProviderIndex(void);
NSString *SGCloudProviderName(void);
// A model on a server the user runs (Ollama, a custom endpoint) needs no key.
BOOL SGCloudProviderNeedsKey(void);
BOOL SGCloudHasKey(void);
// The model asked for: the user's own, else the provider's default.
NSString *SGCloudModel(void);
// The server asked for, else "" for the provider's own.
NSString *SGCloudServer(void);

// One translation per line, in order ("" for a line with no words), or nil and a message to show. Main queue.
void SGLyricsTranslateWithCloud(NSString *trackID, NSArray<SGKaraokeLine *> *lines, NSString *languageTag,
                                void (^done)(NSArray<NSString *> *translations, NSString *error));
void SGLyricsTranslateWithPublic(NSString *trackID, NSArray<SGKaraokeLine *> *lines, NSString *languageTag,
                                 void (^done)(NSArray<NSString *> *translations, NSString *error));

// The Lyrics page's rows, and the section they make.
SGModRow *SGTranslatorRow(void);
SGModRow *SGCloudProviderRow(void);
SGModRow *SGCloudKeyRow(void);
SGModRow *SGCloudModelRow(void);
SGModRow *SGCloudServerRow(void);
SGModSection *SGLyricsTranslationSection(void);
