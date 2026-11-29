// icon-file <in.png> <out.png> <size>
//
// The picture of an icon has the icon's own rounded shape and its shadow drawn inside a transparent
// margin, which is right for the list in Mod > App icon and wrong for the file iOS draws on the Home
// Screen: it would show as a small icon with dark corners. This crops the margin away (the bounds of
// what is actually painted) and scales what is left to a square <size> px icon file.
//
// Exit codes: 0 done, 1 failed, 2 usage.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 4) { fprintf(stderr, "usage: icon-file <in.png> <out.png> <size>\n"); return 2; }
        NSString *inPath = @(argv[1]), *outPath = @(argv[2]);
        size_t side = (size_t)atoll(argv[3]);
        if (!side) return 2;

        CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:inPath], NULL);
        CGImageRef image = source ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;
        if (source) CFRelease(source);
        if (!image) { fprintf(stderr, "icon-file: cannot read %s\n", argv[1]); return 1; }

        size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
        size_t stride = width * 4;
        uint8_t *pixels = calloc(height, stride);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGContextRef read = CGBitmapContextCreate(pixels, width, height, 8, stride, space,
                                                  kCGImageAlphaPremultipliedLast);
        CGContextDrawImage(read, CGRectMake(0, 0, width, height), image);
        CGContextRelease(read);
        CGColorSpaceRelease(space);

        // What is painted, in the image's own top-left pixel coordinates (the bitmap context is
        // bottom-left, so the row is flipped back).
        size_t left = width, top = height, right = 0, bottom = 0;
        for (size_t y = 0; y < height; y++) {
            for (size_t x = 0; x < width; x++) {
                if (pixels[y * stride + x * 4 + 3] < 200) continue;
                size_t row = height - 1 - y;
                if (x < left) left = x;
                if (x > right) right = x;
                if (row < top) top = row;
                if (row > bottom) bottom = row;
            }
        }
        free(pixels);
        if (left >= width || right <= left || bottom <= top) {
            left = 0; top = 0; right = width - 1; bottom = height - 1;
        }

        CGImageRef part = CGImageCreateWithImageInRect(image, CGRectMake((CGFloat)left, (CGFloat)top,
                                                                         (CGFloat)(right - left + 1),
                                                                         (CGFloat)(bottom - top + 1)));
        CGImageRelease(image);
        if (!part) { fprintf(stderr, "icon-file: cannot crop %s\n", argv[1]); return 1; }

        CGColorSpaceRef outSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef write = CGBitmapContextCreate(NULL, side, side, 8, side * 4, outSpace,
                                                   kCGImageAlphaPremultipliedLast);
        CGContextSetInterpolationQuality(write, kCGInterpolationHigh);
        CGContextDrawImage(write, CGRectMake(0, 0, side, side), part);
        CGImageRelease(part);
        CGImageRef icon = write ? CGBitmapContextCreateImage(write) : NULL;
        if (write) CGContextRelease(write);
        CGColorSpaceRelease(outSpace);
        if (!icon) return 1;

        CGImageDestinationRef destination = CGImageDestinationCreateWithURL(
            (__bridge CFURLRef)[NSURL fileURLWithPath:outPath], CFSTR("public.png"), 1, NULL);
        if (!destination) { CGImageRelease(icon); return 1; }
        CGImageDestinationAddImage(destination, icon, NULL);
        bool written = CGImageDestinationFinalize(destination);
        CFRelease(destination);
        CGImageRelease(icon);
        return written ? 0 : 1;
    }
}
