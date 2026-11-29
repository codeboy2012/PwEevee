// The language the mod's own settings pages are drawn in. The phone's language is the default; Language, in Misc,
// can pin them to English, Japanese or Turkish instead.
#import <Foundation/Foundation.h>

extern NSString *const SGKeyLanguage;   // SGInt: 0 system, 1 English, 2 Japanese, 3 Turkish
NSString *SGLanguageCode(void);         // "en", "ja", or whatever two letters the phone is set to
// This English string in the current language, or the English itself when its table has no entry.
NSString *SGLocalized(NSString *english);
// The Language row's labels, in the order SGKeyLanguage stores them.
NSArray<NSString *> *SGLanguageChoices(void);
