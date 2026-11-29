#import <objc/runtime.h>
#import <objc/message.h>
#import "Core/SGCore.h"
#import "Diagnostics/FlexGate.h"

// FLEX opens itself from a gesture and from its own launch path, all of it ending in these four methods, so
// they are what is held shut while the switch is off. The original implementations go back when it is on.
#define kEntryPointCount 4
static const char *kEntryPoints[kEntryPointCount] = {
    "showExplorer",
    "showExplorerIfNeeded",
    "toggleExplorer",
    "showExplorerFromScene:",
};
static IMP kOriginals[kEntryPointCount];
static BOOL kBlocked;

BOOL SGFlexPresent(void) {
    return NSClassFromString(@"FLEXManager") != nil;
}

BOOL SGFlexEnabled(void) {
    return SGFlexPresent() && SGFlag(SGKeyDeveloperTools, NO);
}

// One signature for every entry point: the extra argument of showExplorerFromScene: lands in a register the
// body never reads, and nothing is returned that its caller looks at.
static void blockedShow(id self, SEL _cmd) {
    SGLog(@"flex: %@ blocked, developer tools are off", NSStringFromSelector(_cmd));
}

static id flexManager(void) {
    Class manager = NSClassFromString(@"FLEXManager");
    if (!manager) return nil;
    SEL shared = sel_registerName("sharedManager");
    return [manager respondsToSelector:shared] ? ((id (*)(id, SEL))objc_msgSend)(manager, shared) : nil;
}

void SGFlexApplyGate(void) {
    Class manager = NSClassFromString(@"FLEXManager");
    if (!manager) return;
    BOOL block = !SGFlexEnabled();
    if (block == kBlocked) return;
    for (size_t i = 0; i < kEntryPointCount; i++) {
        Method method = class_getInstanceMethod(manager, sel_registerName(kEntryPoints[i]));
        if (!method) continue;
        if (block) {
            if (kOriginals[i]) continue;
            kOriginals[i] = method_setImplementation(method, (IMP)blockedShow);
        } else if (kOriginals[i]) {
            method_setImplementation(method, kOriginals[i]);
            kOriginals[i] = NULL;
        }
    }
    kBlocked = block;
    id shared = flexManager();
    if (block && [shared respondsToSelector:sel_registerName("hideExplorer")]) {
        ((void (*)(id, SEL))objc_msgSend)(shared, sel_registerName("hideExplorer"));
    }
    SGLog(@"flex: developer tools %@", block ? @"off" : @"on");
}

void SGFlexOpen(void) {
    if (!SGFlexEnabled()) return;
    id shared = flexManager();
    if (![shared respondsToSelector:sel_registerName("showExplorer")]) return;
    ((void (*)(id, SEL))objc_msgSend)(shared, sel_registerName("showExplorer"));
}
