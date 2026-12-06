#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

extern const CGFloat SGRSideMargin;      // 20, the page's side margin
extern const CGFloat SGRGrid;            // 8, every gap is a multiple of it
extern const CGFloat SGRRadiusArtwork;   // 20, the player's cover
extern const CGFloat SGRRadiusCard;      // 24, a content card
extern const CGFloat SGRRadiusCover;     // 12, a release cover in a list
extern const CGFloat SGRRadiusThumb;     // 9, a row's thumbnail up to 64pt
extern const CGFloat SGRRadiusRowCard;  // 18, a Library row's card backing
extern const CGFloat SGRGlassCircleSize; // 46, a round glass behind a top bar button
extern const CGFloat SGRActionHeight;    // 52, a button of the action row under a hero
extern const CGFloat SGRActionSpacing;   // 12, between the buttons of an action row
extern const CGFloat SGRGlassSpacing;    // 20, how near two glass shapes merge in one container
extern const NSTimeInterval SGRCrossfade;   // 0.35, a new image or field colour fading in

UIColor *SGRPrimary(void);      // cream #F8F2E7
UIColor *SGRSecondary(void);    // cream 68%, 84% with Increase Contrast
UIColor *SGRTertiary(void);     // cream 44%, 64% with Increase Contrast
UIColor *SGRAccent(void);       // the accent colour of Appearance, else Spotify's green
NSInteger SGRAccentRGB(void);   // that colour as 0xRRGGBB, for following the cover (PlayerCoverAccent.x)
// The view SGRPlainCheck.x marks the stand-in checkmark with, for the player to tint it too.
extern NSString *const SGRPlainCheckIdentifier;
UIColor *SGRNeutralField(void); // #08090D, the ink field before a colour arrives; SGRAmoled.x turns it black
// Where glass cannot be (Reduce Transparency), the shape it would have had: warm cream 16% over the field.
UIColor *SGRSolidGlassFill(void);
// A content surface on the field (a card), a step lighter than the field it sits on.
UIColor *SGRElevated(UIColor *field);
UIColor *SGRHairline(void);
// The 3.6 warm system: amber for emphasis, lavender for calm, and the fine border both share.
UIColor *SGRWarmAmber(void);
UIColor *SGRWarmLavender(void);
UIColor *SGRWarmBorder(void);
// One warm wash for glass, cards and docked controls: amber to lavender, with the alpha chosen by the caller.
CAGradientLayer *SGRWarmWashLayer(void);
void SGRWarmWashSetColors(CAGradientLayer *wash, CGFloat amberAlpha, CGFloat lavenderAlpha);

UIFont *SGRFont(UIFontTextStyle style, UIFontWeight weight, UIContentSizeCategory largest);
// The same font with digits of one width, so a time or a count does not twitch as it changes.
UIFont *SGRMonospacedDigitsFont(UIFont *font);

BOOL SGRReduceMotion(void);
BOOL SGRReduceTransparency(void);
BOOL SGRIncreaseContrast(void);

typedef NS_ENUM(NSInteger, SGRMotion) {
    SGRMotionLayout,   // a spring with no overshoot, for anything moving or resizing
    SGRMotionPress,    // a spring with a little bounce, for press feedback
    SGRMotionFade,     // an ease in and out over SGRCrossfade, kept under Reduce Motion
    SGRMotionRespond,  // a spring with a touch of bounce, for a tap bringing something back
    SGRMotionExit,     // a quick ease out, for something leaving the screen
};
void SGRAnimate(SGRMotion motion, void (^animations)(void), void (^completion)(BOOL finished));
// A layout spring: runs `animations`, then lays `host` out within it. Under Reduce Motion both are instant.
void SGRAnimateLayout(UIView *host, void (^animations)(void), void (^completion)(BOOL finished));
