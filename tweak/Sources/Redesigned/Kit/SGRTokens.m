#import <CoreText/SFNTLayoutTypes.h>
#import <math.h>
#import "Core/SGCore.h"
#import "SGRTokens.h"
#import "Core/SGPalette.h"
#import "SGRAccent.h"

const CGFloat SGRSideMargin = 20;
const CGFloat SGRGrid = 8;
const CGFloat SGRRadiusArtwork = 20;
const CGFloat SGRRadiusCard = 24;
const CGFloat SGRRadiusCover = 12;
const CGFloat SGRRadiusThumb = 9;
const CGFloat SGRRadiusRowCard = 18;
const CGFloat SGRGlassCircleSize = 46;
const CGFloat SGRActionHeight = 52;
const CGFloat SGRActionSpacing = 12;
const CGFloat SGRGlassSpacing = 20;
const NSTimeInterval SGRCrossfade = 0.35;

// A layout spring settles in about this long without overshooting; a press gives a little back.
static const NSTimeInterval kLayoutDuration = 0.45, kPressDuration = 0.32;
static const CGFloat kPressDamping = 0.62;
// A tap bringing something back answers a touch slower and with a little bounce; something leaving goes quickly.
static const NSTimeInterval kRespondDuration = 0.4, kExitDuration = 0.26;
static const CGFloat kRespondDamping = 0.78, kExitDamping = 1;

UIColor *SGRPrimary(void) {
    return SGPaletteCream();
}

UIColor *SGRSecondary(void) {
    return [UIColor colorWithRed:0xF8/255.0 green:0xF2/255.0 blue:0xE7/255.0 alpha:SGRIncreaseContrast() ? 0.84 : 0.68];
}

UIColor *SGRTertiary(void) {
    return [UIColor colorWithRed:0xF8/255.0 green:0xF2/255.0 blue:0xE7/255.0 alpha:SGRIncreaseContrast() ? 0.64 : 0.44];
}

// Read per call: the accent is stored as it is picked, and the colour row reads it the same way.
UIColor *SGRAccent(void) {
    return SGRAccentColor() ?: [UIColor colorWithRed:0xFF / 255.0 green:0xB2 / 255.0 blue:0x5C / 255.0 alpha:1];
}

NSInteger SGRAccentRGB(void) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![SGRAccent() getRed:&r green:&g blue:&b alpha:&a]) return -1;
    return ((NSInteger)lround(r * 255) << 16) | ((NSInteger)lround(g * 255) << 8) | (NSInteger)lround(b * 255);
}

NSString *const SGRPlainCheckIdentifier = @"sg.plaincheck";

UIColor *SGRNeutralField(void) {
    return SGPaletteInk();
}

UIColor *SGRSolidGlassFill(void) {
    return [UIColor colorWithRed:1 green:0.94 blue:0.86 alpha:0.16];
}

UIColor *SGRHairline(void) {
    return [UIColor colorWithRed:1 green:0.94 blue:0.86 alpha:SGRIncreaseContrast() ? 0.24 : 0.13];
}

UIColor *SGRWarmAmber(void) {
    return SGPaletteWarmAmber();
}

UIColor *SGRWarmLavender(void) {
    return SGPaletteWarmLavender();
}

UIColor *SGRWarmBorder(void) {
    return SGPaletteWarmBorder();
}

void SGRWarmWashSetColors(CAGradientLayer *wash, CGFloat amberAlpha, CGFloat lavenderAlpha) {
    if (!wash) return;
    wash.colors = @[(__bridge id)[SGRWarmAmber() colorWithAlphaComponent:amberAlpha].CGColor,
                    (__bridge id)[SGRWarmLavender() colorWithAlphaComponent:lavenderAlpha].CGColor];
}

CAGradientLayer *SGRWarmWashLayer(void) {
    CAGradientLayer *wash = [CAGradientLayer layer];
    wash.startPoint = CGPointMake(0, 0);
    wash.endPoint = CGPointMake(1, 1);
    wash.cornerCurve = kCACornerCurveContinuous;
    wash.masksToBounds = YES;
    SGRWarmWashSetColors(wash, 0.18, 0.14);
    return wash;
}

UIColor *SGRElevated(UIColor *field) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![field getRed:&r green:&g blue:&b alpha:&a]) return [UIColor colorWithWhite:1 alpha:0.08];
    // 10% towards white keeps a card on a black field clear of the greys SGRAmoled.x turns black.
    CGFloat lift = 0.10;
    return [UIColor colorWithRed:r + (1 - r) * lift green:g + (1 - g) * lift blue:b + (1 - b) * lift alpha:1];
}

UIFont *SGRFont(UIFontTextStyle style, UIFontWeight weight, UIContentSizeCategory largest) {
    UIContentSizeCategory current = UIApplication.sharedApplication.preferredContentSizeCategory;
    if (largest && UIContentSizeCategoryCompareToCategory(current, largest) == NSOrderedDescending) current = largest;
    UITraitCollection *traits = [UITraitCollection traitCollectionWithPreferredContentSizeCategory:current];
    CGFloat size = [UIFont preferredFontForTextStyle:style compatibleWithTraitCollection:traits].pointSize;
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *descriptor = base.fontDescriptor;
    UIFontDescriptor *rounded = [descriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return rounded ? [UIFont fontWithDescriptor:rounded size:size] : base;
}

UIFont *SGRMonospacedDigitsFont(UIFont *font) {
    if (!font) return nil;
    NSArray *features = @[@{UIFontFeatureTypeIdentifierKey: @(kNumberSpacingType), UIFontFeatureSelectorIdentifierKey: @(kMonospacedNumbersSelector)}];
    UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorByAddingAttributes:@{UIFontDescriptorFeatureSettingsAttribute: features}];
    return [UIFont fontWithDescriptor:descriptor size:font.pointSize];
}

BOOL SGRReduceMotion(void) {
    return UIAccessibilityIsReduceMotionEnabled();
}

BOOL SGRReduceTransparency(void) {
    return UIAccessibilityIsReduceTransparencyEnabled();
}

BOOL SGRIncreaseContrast(void) {
    return UIAccessibilityDarkerSystemColorsEnabled();
}

void SGRAnimate(SGRMotion motion, void (^animations)(void), void (^completion)(BOOL finished)) {
    if (!animations) return;
    if (motion != SGRMotionFade && SGRReduceMotion()) {
        [UIView performWithoutAnimation:animations];
        if (completion) completion(YES);
        return;
    }
    UIViewAnimationOptions options = UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState;
    switch (motion) {
        case SGRMotionLayout:
            [UIView animateWithDuration:kLayoutDuration delay:0 usingSpringWithDamping:1 initialSpringVelocity:0 options:options animations:animations completion:completion];
            break;
        case SGRMotionPress:
            [UIView animateWithDuration:kPressDuration delay:0 usingSpringWithDamping:kPressDamping initialSpringVelocity:0 options:options animations:animations completion:completion];
            break;
        case SGRMotionFade:
            [UIView animateWithDuration:SGRCrossfade delay:0 options:options | UIViewAnimationOptionCurveEaseInOut animations:animations completion:completion];
            break;
        case SGRMotionRespond:
            [UIView animateWithDuration:kRespondDuration delay:0 usingSpringWithDamping:kRespondDamping initialSpringVelocity:0 options:options animations:animations completion:completion];
            break;
        case SGRMotionExit:
            [UIView animateWithDuration:kExitDuration delay:0 usingSpringWithDamping:kExitDamping initialSpringVelocity:0 options:options animations:animations completion:completion];
            break;
    }
}

void SGRAnimateLayout(UIView *host, void (^animations)(void), void (^completion)(BOOL finished)) {
    void (^move)(void) = ^{
        if (animations) animations();
        [host layoutIfNeeded];
    };
    if (SGRReduceMotion()) {
        [UIView performWithoutAnimation:move];
        if (completion) completion(YES);
        return;
    }
    UIViewAnimationOptions options = UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
        | UIViewAnimationOptionLayoutSubviews;
    [UIView animateWithDuration:kLayoutDuration delay:0 usingSpringWithDamping:1 initialSpringVelocity:0 options:options animations:move completion:completion];
}
