#import "SGPalette.h"

UIColor *SGPaletteInk(void) {
    return [UIColor colorWithRed:0x08/255.0 green:0x09/255.0 blue:0x0D/255.0 alpha:1];
}

UIColor *SGPaletteCream(void) {
    return [UIColor colorWithRed:0xF8/255.0 green:0xF2/255.0 blue:0xE7/255.0 alpha:1];
}

UIColor *SGPaletteWarmAmber(void) {
    return [UIColor colorWithRed:1 green:0.72 blue:0.45 alpha:1];
}

UIColor *SGPaletteWarmLavender(void) {
    return [UIColor colorWithRed:0.73 green:0.63 blue:1 alpha:1];
}

UIColor *SGPaletteWarmBorder(void) {
    return [SGPaletteWarmAmber() colorWithAlphaComponent:UIAccessibilityDarkerSystemColorsEnabled() ? 0.46 : 0.26];
}
