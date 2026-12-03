#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import "Shared/Compatibility/Mods.h"

void SGLogMessage(NSString *message) { (void)message; }

static void require(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"EeveeSpotify_LastBannerVersion"];
        require(!SGEeveeSpotifyPresent(), @"No EeveeSpotify at first request");
        require(!SGEeveeSpotifyInjected(), @"No EeveeSpotify image at first request");

        NSString *dylib = [[@(argv[0]) stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"EeveeSpotify.dylib"];
        void *handle = dlopen(dylib.UTF8String, RTLD_NOW);
        require(handle != NULL, @"The fake EeveeSpotify image loads");
        require(SGEeveeSpotifyInjected(), @"A late EeveeSpotify image is noticed");
        require(SGEeveeSpotifyPresent(), @"Present follows the late image");
        puts("PASS: EeveeSpotify presence notices an image loaded after the first request");
    }
    return 0;
}
