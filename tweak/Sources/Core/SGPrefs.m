#import "SGPrefs.h"

BOOL SGFlag(NSString *key, BOOL fallback) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id value = [store objectForKey:key];
    if (value) return [value boolValue];
    return fallback && ![store boolForKey:SGKeyStock];
}

BOOL SGEnabled(NSString *key) {
    return SGFlag(key, YES);
}

BOOL SGHidden(NSString *key) {
    return SGFlag(key, NO);
}

void SGSetEnabled(NSString *key, BOOL on) {
    [NSUserDefaults.standardUserDefaults setBool:on forKey:key];
}

NSInteger SGInt(NSString *key, NSInteger fallback) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return value ? [value integerValue] : fallback;
}

void SGSetInt(NSString *key, NSInteger value) {
    [NSUserDefaults.standardUserDefaults setInteger:value forKey:key];
}

NSString *const SGFlagOverridePrefix = @"spotifyglass.flag.";

id SGFlagOverride(NSString *key) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id value = [store objectForKey:[SGFlagOverridePrefix stringByAppendingString:key]];
    if (value) return value;
    // EeveeSpotify's own flag browser uses eeveeFlagOverrides. Read it here too, so an override written by
    // either side is the one the other sees after the two settings surfaces were merged.
    NSDictionary *eevee = [store dictionaryForKey:@"eeveeFlagOverrides"];
    return [eevee isKindOfClass:NSDictionary.class] ? eevee[key] : nil;
}

void SGSetFlagOverride(NSString *key, id value) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSString *own = [SGFlagOverridePrefix stringByAppendingString:key];
    if (value) [store setObject:value forKey:own];
    else [store removeObjectForKey:own];
    // Keep EeveeSpotify's dictionary in step as well: its hooks force the same Spotify flag for its own paths.
    NSMutableDictionary *eevee = [[store dictionaryForKey:@"eeveeFlagOverrides"] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (value) eevee[key] = value;
    else [eevee removeObjectForKey:key];
    if (eevee.count) [store setObject:eevee forKey:@"eeveeFlagOverrides"];
    else [store removeObjectForKey:@"eeveeFlagOverrides"];
}

void SGMigrateKey(NSString *from, NSString *to) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id value = [store objectForKey:from];
    if (!value || [store objectForKey:to]) return;
    [store setObject:value forKey:to];
    [store removeObjectForKey:from];
}

void SGRestartSpotify(void) {
    [NSUserDefaults.standardUserDefaults synchronize];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ exit(0); });
}
