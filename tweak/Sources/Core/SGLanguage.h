// The language the mod's own settings pages are drawn in. The phone's language is the default; Language, in Misc,
// can pin them to English or Japanese instead.
#import <Foundation/Foundation.h>

extern NSString *const SGKeyLanguage;   // SGInt: 0 system, 1 English, 2 Japanese
NSString *SGLanguageCode(void);         // "en", "ja", or whatever two letters the phone is set to
// The Japanese string for this English one, or the English itself when the table has no entry for it.
NSString *SGLocalized(NSString *english);
// The Language row's labels, in the order SGKeyLanguage stores them.
NSArray<NSString *> *SGLanguageChoices(void);
