#import "AutoMix.h"
#import "Core/SGPrefs.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Shared/AdBlock/Protobuf.h"
#include <math.h>

NSNotificationName const SGAutoMixStatusDidChangeNotification = @"spotifyglass.automix.statusChanged";

BOOL SGAutoMixSupportedVersion(NSString *version) {
    return [version isEqualToString:@"9.1.90"] || [version isEqualToString:@"9.1.94"] || [version isEqualToString:@"9.2.4"];
}

BOOL SGAutoMixEnabled(void) {
    return SGFlag(SGKeyAutoMix, NO);
}

BOOL SGAutoMixUsesBeatMatching(void) {
    return SGInt(SGKeyAutoMixStyle, 0) == 0;
}

NSInteger SGAutoMixBlendSeconds(void) {
    return MAX(1, MIN(12, SGInt(SGKeyAutoMixLength, 5)));
}

BOOL SGAutoMixContextAllowed(NSString *uri) {
    if (![uri isKindOfClass:NSString.class]) return NO;
    if ([uri hasPrefix:@"context://"]) uri = [uri substringFromIndex:10];
    NSArray<NSString *> *parts = [uri componentsSeparatedByString:@":"];
    if (parts.count < 3 || ![parts[0] isEqualToString:@"spotify"]) return NO;
    NSString *kind = parts[1];
    if ([kind isEqualToString:@"collection"] || [kind isEqualToString:@"user"]) {
        if ([parts.lastObject isEqualToString:@"tracks"])
            return SGFlag(SGKeyAutoMixLikedSongs, YES);
        if ([parts containsObject:@"playlist"]) return SGFlag(SGKeyAutoMixPlaylists, YES);
        return NO;
    }
    if ([kind isEqualToString:@"playlist"]) return SGFlag(SGKeyAutoMixPlaylists, YES);
    if ([kind isEqualToString:@"album"]) return SGFlag(SGKeyAutoMixAlbums, YES);
    if ([kind isEqualToString:@"station"] || [kind isEqualToString:@"radio"] || [kind isEqualToString:@"artist"])
        return SGFlag(SGKeyAutoMixRadio, YES);
    return NO;
}

BOOL SGAutoMixTrackAllowed(NSString *uri, NSString *provider) {
    if (![uri isKindOfClass:NSString.class] || ![uri hasPrefix:@"spotify:track:"]) return NO;
    if ([provider isEqualToString:@"queue"] && !SGFlag(SGKeyAutoMixQueue, YES)) return NO;
    if (([provider isEqualToString:@"autoplay"] || [provider isEqualToString:@"autoplay-resolver"])
        && !SGFlag(SGKeyAutoMixAutoplay, YES)) return NO;
    return YES;
}

BOOL SGAutoMixHasTransition(NSDictionary *metadata) {
    if (![metadata isKindOfClass:NSDictionary.class]) return NO;
    id uri = metadata[@"automix.transition_uri"];
    if ([uri isKindOfClass:NSString.class] && [uri length]) return YES;
    for (NSString *key in @[@"audio.fade_out_duration", @"audio.fade_overlap"]) {
        id value = metadata[key];
        double number = 0;
        if ([value isKindOfClass:NSNumber.class]) number = [value doubleValue];
        else if ([value isKindOfClass:NSString.class]) {
            NSScanner *scanner = [NSScanner scannerWithString:value];
            if (![scanner scanDouble:&number] || !scanner.isAtEnd) continue;
        } else continue;
        if (isfinite(number) && number > 0) return YES;
    }
    return NO;
}

NSDictionary *SGAutoMixContextMetadata(NSString *uri, NSDictionary *metadata) {
    if (!SGAutoMixEnabled() || !SGAutoMixUsesBeatMatching() || !SGAutoMixContextAllowed(uri)) return nil;
    if (metadata && ![metadata isKindOfClass:NSDictionary.class]) return nil;
    if (metadata[@"automix.mode"] != nil) return nil;
    NSMutableDictionary *patched = metadata ? [metadata mutableCopy] : [NSMutableDictionary dictionary];
    patched[@"automix.mode"] = @"regular";
    patched[@"automix.ignore_setting"] = @"true";
    patched[@"automix.queue"] = SGFlag(SGKeyAutoMixQueue, YES) ? @"true" : @"false";
    patched[@"automix.autoplay"] = SGFlag(SGKeyAutoMixAutoplay, YES) ? @"true" : @"false";
    return patched;
}

static NSDictionary<NSString *, NSNumber *> *playbackFlags(void) {
    static NSDictionary<NSString *, NSNumber *> *flags;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        flags = @{
            @"core-automix.automix_enabled": @YES,
            @"core-playback-setup.crossfade_enabled": @YES,
            @"ios-feature-settings.automix_enabled": @YES,
            @"ios-feature-settings.crossfade_enabled": @YES,
            @"ios-feature-settings.use_playback_settings_crossfade": @NO,
            @"playback-settings.use_playback_settings_crossfade": @NO,
        };
    });
    return flags;
}

id SGAutoMixForcedFlagValue(NSString *key) {
    if (!SGAutoMixEnabled()) return nil;
    return playbackFlags()[key];
}

// The product-state values Spotify's Smart blend (Mixing tools) checks besides the remote-config flags.
// Current iOS reads them from the account attributes through SPTCoreProductState; when AutoMix is on and
// Spoof Premium is on these getters answer Premium even if the attribute rewrite missed a key.
NSDictionary<NSString *, NSString *> *SGAutoMixProductStateValues(void) {
    static NSDictionary<NSString *, NSString *> *values;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        values = @{
            @"mixing-tools": @"EDIT",
            @"supports_playlist_mixing": @"1",
            @"supports_crossfade": @"1",
            @"supports_gapless": @"1",
            @"enable-crossfade-product-state": @"1",
            @"enable-gapless-product-state": @"1",
        };
    });
    if (!SGAutoMixEnabled() || !SGFlag(SGKeyFakePremium, YES)) return nil;
    return values;
}

NSString *SGAutoMixProductStateValue(NSString *key) {
    if (![key isKindOfClass:NSString.class]) return nil;
    return SGAutoMixProductStateValues()[key];
}

static BOOL isAssignedValue(NSData *payload) {
    NSArray<SGPBField *> *value = payload.length ? SGPBParse(payload) : nil;
    NSData *identifierPayload = SGPBFirst(value, 1).payload;
    NSArray<SGPBField *> *identifier = identifierPayload.length ? SGPBParse(identifierPayload) : nil;
    return SGPBText(SGPBFirst(identifier, 1)) != nil && SGPBText(SGPBFirst(identifier, 2)) != nil;
}

static BOOL hasAssignedValues(NSArray<SGPBField *> *fields) {
    for (SGPBField *field in fields) {
        if (field.number == 3 && field.wire == 2 && isAssignedValue(field.payload)) return YES;
    }
    return NO;
}

// ResolveConfiguration (assignedValues at field 3) can be bare, inside a ResolveResponse (field 1) or
// inside a UcsResponse (field 1, then field 1). A configuration whose assignedValues list is empty still
// has its assignment id (string, field 1) or fetch time (varint, field 2) and nothing else.
static BOOL looksLikeConfiguration(NSData *data, NSInteger depth) {
    NSArray<SGPBField *> *fields = SGPBParse(data);
    if (!fields.count) return NO;
    if (hasAssignedValues(fields)) return YES;
    if (depth < 3) {
        for (SGPBField *field in fields) {
            if (field.number == 1 && field.wire == 2 && looksLikeConfiguration(field.payload, depth + 1)) return YES;
        }
    }
    for (SGPBField *field in fields) {
        if (field.number == 1 && field.wire == 2 && SGPBText(field).length) continue;
        if (field.number == 2 && field.wire == 0) continue;
        return NO;
    }
    return YES;
}

static NSData *patchConfigurationLevel(NSData *configuration, NSDictionary<NSString *, NSNumber *> *required) {
    NSMutableArray<SGPBField *> *fields = SGPBParse(configuration);
    if (!fields) return configuration;
    NSMutableSet *found = [NSMutableSet set];
    for (SGPBField *field in fields) {
        if (field.number != 3 || field.wire != 2) continue;
        NSMutableArray<SGPBField *> *value = SGPBParse(field.payload);
        NSArray<SGPBField *> *identifier = SGPBParse(SGPBFirst(value, 1).payload);
        NSString *component = SGPBText(SGPBFirst(identifier, 1));
        NSString *property = SGPBText(SGPBFirst(identifier, 2));
        if (!component || !property) continue;
        NSString *key = [NSString stringWithFormat:@"%@.%@", component, property];
        NSNumber *forced = required[key];
        if (!forced) continue;
        [found addObject:key];
        NSIndexSet *oldValue = [value indexesOfObjectsPassingTest:^BOOL(SGPBField *entry, NSUInteger idx, BOOL *stop) {
            return entry.number >= 3 && entry.number <= 5;
        }];
        [value removeObjectsAtIndexes:oldValue];
        [value addObject:SGPBBytes(3, SGPBSerialize(@[SGPBVarint(1, forced.boolValue)]))];
        field.payload = SGPBSerialize(value);
    }
    for (NSString *key in [required.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if ([found containsObject:key]) continue;
        NSRange separator = [key rangeOfString:@"."];
        NSString *component = [key substringToIndex:separator.location];
        NSString *property = [key substringFromIndex:separator.location + 1];
        NSData *identifier = SGPBSerialize(@[SGPBString(1, component), SGPBString(2, property)]);
        [fields addObject:SGPBBytes(3, SGPBSerialize(@[SGPBBytes(1, identifier),
            SGPBBytes(3, SGPBSerialize(@[SGPBVarint(1, required[key].boolValue)]))]))];
    }
    return SGPBSerialize(fields);
}

static NSData *patchConfiguration(NSData *configuration, NSDictionary<NSString *, NSNumber *> *required, NSInteger depth) {
    NSArray<SGPBField *> *fields = SGPBParse(configuration);
    if (!fields) return configuration;
    if (!hasAssignedValues(fields) && depth < 3) {
        BOOL sawCandidate = NO;
        for (NSUInteger index = 0; index < fields.count; index++) {
            SGPBField *field = fields[index];
            if (field.number != 1 || field.wire != 2 || !looksLikeConfiguration(field.payload, 0)) continue;
            sawCandidate = YES;
            NSData *nested = patchConfiguration(field.payload, required, depth + 1);
            if (nested == field.payload || [nested isEqualToData:field.payload]) continue;
            NSMutableArray<SGPBField *> *out = fields.mutableCopy;
            SGPBField *replacement = [field copy];
            replacement.payload = nested;
            out[index] = replacement;
            return SGPBSerialize(out);
        }
        // A wrapper is never a configuration itself: when its nested configuration was found and already
        // has every forced flag, leave the wrapper alone instead of adding fields to it.
        if (sawCandidate) return configuration;
    }
    return patchConfigurationLevel(configuration, required);
}

NSData *SGAutoMixConfiguration(NSData *configuration) {
    if (!SGAutoMixEnabled() || ![configuration isKindOfClass:NSData.class] || !configuration.length) return configuration;
    return patchConfiguration(configuration, playbackFlags(), 0);
}
