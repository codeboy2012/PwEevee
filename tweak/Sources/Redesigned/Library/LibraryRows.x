#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Library.h"

static const CGFloat kTextGap = 12;

static char kThumbKey, kCoverKey, kLineKey, kRowBackKey;

// Spotify gives a cover a square corner and an artist's picture a circle. Only the square becomes the Kit's.
static void roundCorners(UIView *artwork, CGFloat radius) {
    if (!artwork) return;
    CGFloat side = MIN(artwork.bounds.size.width, artwork.bounds.size.height);
    CALayer *layer = artwork.layer;
    if (side < 1 || layer.cornerRadius >= side / 2 - 0.5) return;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    if (!layer.masksToBounds) layer.masksToBounds = YES;
}

static void hairline(UIView *cell, UIView *thumb) {
    CALayer *line = objc_getAssociatedObject(cell, &kLineKey);
    CGSize size = cell.bounds.size;
    CGRect artwork = thumb ? SGFrameIn(thumb, cell) : CGRectZero;
    BOOL wanted = thumb && size.width > 300 && size.height <= 120 && artwork.size.width > 1;
    if (!wanted) {
        if (line && !line.hidden) line.hidden = YES;
        return;
    }
    if (!line) {
        line = [CALayer layer];
        line.backgroundColor = SGRHairline().CGColor;
        objc_setAssociatedObject(cell, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (line.superlayer != cell.layer) [cell.layer addSublayer:line];

    CGFloat thickness = 1.0 / MAX(1, cell.window.screen.scale ?: UIScreen.mainScreen.scale);
    CGFloat leading = CGRectGetMaxX(artwork) + kTextGap;
    CGRect frame = CGRectMake(leading, size.height - thickness, MAX(0, size.width - leading), thickness);
    if (line.hidden || !CGRectEqualToRect(line.frame, frame)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        line.hidden = NO;
        line.frame = frame;
        [CATransaction commit];
    }
}

static void rowBacking(UIView *cell, BOOL wanted) {
    UIView *back = objc_getAssociatedObject(cell, &kRowBackKey);
    if (!wanted) {
        back.hidden = YES;
        return;
    }
    if (!back) {
        back = [UIView new];
        back.userInteractionEnabled = NO;
        back.accessibilityElementsHidden = YES;
        back.backgroundColor = SGRElevated(SGRNeutralField());
        back.layer.cornerCurve = kCACornerCurveContinuous;
        back.layer.cornerRadius = SGRRadiusRowCard;
        back.layer.borderWidth = 1.0 / MAX(1, (cell.window.screen.scale ?: UIScreen.mainScreen.scale));
        back.layer.borderColor = SGRHairline().CGColor;
        objc_setAssociatedObject(cell, &kRowBackKey, back, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (back.superview != cell) [cell insertSubview:back atIndex:0];
    back.hidden = NO;
    CGRect frame = CGRectInset(cell.bounds, SGRGrid, 3);
    if (!CGRectEqualToRect(back.frame, frame)) back.frame = frame;
    cell.backgroundColor = UIColor.clearColor;
}

static void style(UIView *cell) {
    UIView *thumb = SGRFindByIdentifier(cell, @"Artwork.Row.Library", &kThumbKey);
    UIView *cover = SGRFindByIdentifier(cell, @"Components.UI.CardLibrary.Artwork", &kCoverKey);
    if (thumb) roundCorners(thumb, SGRRadiusThumb);
    else roundCorners(cover, SGRRadiusCover);
    rowBacking(cell, thumb != nil || cover != nil);
    hairline(cell, nil);

    // The first cell that held an artwork, so the line says what was found rather than what had not loaded yet.
    static BOOL logged;
    if (!logged && thumb && thumb.bounds.size.width > 1) {
        logged = YES;
        SGLog(@"redesign library: rows styled, first cell %@, thumbnail %@ at r=%.1f",
              NSStringFromCGSize(cell.bounds.size), NSStringFromCGSize(thumb.bounds.size), thumb.layer.cornerRadius);
    }
}

%hook _TtC21YourLibrary_CommonKit47YourLibrarySwipeableCollectionViewCellContainer
- (void)layoutSubviews {
    %orig;
    style((UIView *)self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC21YourLibrary_CommonKit47YourLibrarySwipeableCollectionViewCellContainer"]);
}
