// The person's own app icon: pick a picture, crop and turn it over the home screen's grid, and the
// tweak writes the result into the app's own SGAppIconCustom files and asks iOS for that icon.
//
// iOS only draws an icon the app was built with, so scripts/app-icons.sh ships SGAppIconCustom as a
// file-backed alternate (CFBundleIconFiles, not a compiled asset): its pictures are plain PNGs in the
// app's bundle, and this page rewrites them because the bundle is the app's own.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"
#import <PhotosUI/PhotosUI.h>

static NSString *const kZoomKey = @"spotifyglass.appicon.custom.zoom";
static NSString *const kRotationKey = @"spotifyglass.appicon.custom.rotation";
static NSString *const kOffsetXKey = @"spotifyglass.appicon.custom.offsetX";
static NSString *const kOffsetYKey = @"spotifyglass.appicon.custom.offsetY";
// iOS keeps the picture it drew for an alternate icon name, so rewriting the files under the same name
// shows the old one again. The build ships two identical custom alternates and each save moves to the
// other one, which is what makes the new picture appear.
static NSArray<NSString *> *alternateNames(void) {
    return @[@"SGAppIconCustom", @"SGAppIconCustom2"];
}

static NSString *nextAlternateName(void) {
    NSString *current = UIApplication.sharedApplication.alternateIconName;
    for (NSString *name in alternateNames()) if (![name isEqualToString:current]) return name;
    return alternateNames().firstObject;
}

static NSString *documentPath(NSString *name) {
    NSString *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject.path;
    return docs ? [docs stringByAppendingPathComponent:name] : nil;
}

NSString *SGCustomIconPreviewPath(void) {
    return documentPath(@"SGAppIconCustom-preview.png");
}

static NSString *sourcePath(void) {
    return documentPath(@"SGAppIconCustom-source.png");
}

// The same geometry the editor shows, drawn at whatever size is asked for: the picture covers the
// square, is scaled, turned about the middle, and moved by the offset the person dragged it by.
static UIImage *SGRenderIcon(UIImage *art, CGFloat zoom, CGFloat rotation, CGPoint offset, CGSize stage, CGFloat side) {
    if (!art || side <= 0) return nil;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.opaque = YES;
    format.scale = 1;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef c = context.CGContext;
        CGContextSetFillColorWithColor(c, UIColor.blackColor.CGColor);
        CGContextFillRect(c, CGRectMake(0, 0, side, side));
        CGSize image = art.size;
        if (image.width < 1 || image.height < 1) return;
        CGFloat cover = MAX(side / image.width, side / image.height) * zoom;
        CGFloat dx = stage.width > 0 ? offset.x * side / stage.width : 0;
        CGFloat dy = stage.height > 0 ? offset.y * side / stage.height : 0;
        CGContextTranslateCTM(c, side / 2 + dx, side / 2 + dy);
        CGContextRotateCTM(c, rotation);
        [art drawInRect:CGRectMake(-image.width * cover / 2, -image.height * cover / 2,
                                   image.width * cover, image.height * cover)];
    }];
}

// The home screen's grid, drawn over the picture so a crop can be lined up with the icons around it.
@interface SGGridOverlay : UIView
@end

@implementation SGGridOverlay

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.userInteractionEnabled = NO;
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGSize size = self.bounds.size;
    if (size.width < 1) return;
    const NSInteger columns = 4, rows = 6;
    CGFloat gap = size.width * 0.06;
    CGFloat cell = (size.width - gap * (columns + 1)) / columns;
    CGFloat rowGap = (size.height - cell * rows) / (rows + 1);
    if (cell <= 0 || rowGap <= 0) return;
    UIBezierPath *slots = [UIBezierPath bezierPath];
    for (NSInteger row = 0; row < rows; row++) {
        for (NSInteger column = 0; column < columns; column++) {
            CGRect slot = CGRectMake(gap + column * (cell + gap), rowGap + row * (cell + rowGap), cell, cell);
            [slots appendPath:[UIBezierPath bezierPathWithRoundedRect:slot cornerRadius:cell * 0.225]];
        }
    }
    [[UIColor.whiteColor colorWithAlphaComponent:0.28] setStroke];
    slots.lineWidth = 1;
    [slots stroke];
    [[[UIColor blackColor] colorWithAlphaComponent:0.22] setStroke];
    UIBezierPath *lines = [UIBezierPath bezierPath];
    for (NSInteger column = 1; column < columns; column++) {
        CGFloat x = gap + column * (cell + gap) - gap / 2;
        [lines moveToPoint:CGPointMake(x, 0)];
        [lines addLineToPoint:CGPointMake(x, size.height)];
    }
    lines.lineWidth = 0.5;
    [lines stroke];
}

@end

@interface SGCustomIconEditor : UIViewController <PHPickerViewControllerDelegate, UIGestureRecognizerDelegate>
@end

@implementation SGCustomIconEditor {
    UIScrollView *_scroll;
    UIView *_holder;
    UIView *_stage;
    UIImageView *_artView;
    SGGridOverlay *_grid;
    UISlider *_scaleSlider;
    UISlider *_rotationSlider;
    UILabel *_scaleValue;
    UILabel *_rotationValue;
    UIButton *_useButton;
    NSLayoutConstraint *_stageSize;
    UIImage *_art;
    CGFloat _zoom;
    CGFloat _rotation;
    CGPoint _offset;
    CGPoint _startOffset;
    CGFloat _startZoom;
    CGFloat _startRotation;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.title = @"Custom icon";
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    _zoom = MAX(1, [store doubleForKey:kZoomKey]);
    _rotation = [store doubleForKey:kRotationKey];
    _offset = CGPointMake([store doubleForKey:kOffsetXKey], [store doubleForKey:kOffsetYKey]);
    NSString *path = sourcePath();
    _art = path ? [UIImage imageWithContentsOfFile:path] : nil;
    return self;
}

#pragma mark - layout

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();

    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_scroll];

    UIStackView *content = [[UIStackView alloc] init];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 16;
    content.alignment = UIStackViewAlignmentFill;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:content];

    _holder = [UIView new];
    _stage = [UIView new];
    _stage.backgroundColor = UIColor.blackColor;
    _stage.clipsToBounds = YES;
    _stage.layer.cornerCurve = kCACornerCurveContinuous;
    _stage.layer.masksToBounds = YES;
    _stage.translatesAutoresizingMaskIntoConstraints = NO;
    [_holder addSubview:_stage];
    [content addArrangedSubview:_holder];

    _artView = [UIImageView new];
    _artView.contentMode = UIViewContentModeScaleAspectFill;
    _artView.userInteractionEnabled = NO;
    _artView.image = _art;
    [_stage addSubview:_artView];

    _grid = [SGGridOverlay new];
    [_stage addSubview:_grid];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)];
    UIRotationGestureRecognizer *twist = [[UIRotationGestureRecognizer alloc] initWithTarget:self action:@selector(handleRotate:)];
    for (UIGestureRecognizer *gesture in @[pan, pinch, twist]) {
        gesture.delegate = self;
        [_stage addGestureRecognizer:gesture];
    }

    UILabel *hint = [UILabel new];
    hint.numberOfLines = 0;
    hint.font = SGSubtitleFont();
    hint.textColor = SGGrey();
    hint.text = @"Pick a picture, then drag it to move it, pinch to zoom and twist to turn it. The grid is the "
                 "home screen's, so the icon lines up with the ones around it. Nothing leaves the app.";
    [content addArrangedSubview:hint];

    UIButtonConfiguration *chooseConfiguration = [UIButtonConfiguration grayButtonConfiguration];
    chooseConfiguration.title = @"Choose a picture";
    chooseConfiguration.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    UIButton *choose = [UIButton buttonWithConfiguration:chooseConfiguration primaryAction:nil];
    [choose addTarget:self action:@selector(choosePicture) forControlEvents:UIControlEventTouchUpInside];
    [content addArrangedSubview:choose];

    _scaleSlider = [UISlider new];
    _scaleSlider.minimumValue = 1;
    _scaleSlider.maximumValue = 4;
    _scaleSlider.value = _zoom;
    [_scaleSlider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
    _scaleValue = [UILabel new];
    _scaleValue.font = SGSubtitleFont();
    _scaleValue.textColor = SGGrey();
    _scaleValue.textAlignment = NSTextAlignmentRight;
    [content addArrangedSubview:[self rowWithTitle:@"Zoom" control:_scaleSlider value:_scaleValue]];

    _rotationSlider = [UISlider new];
    _rotationSlider.minimumValue = -180;
    _rotationSlider.maximumValue = 180;
    _rotationSlider.value = _rotation * 180 / M_PI;
    [_rotationSlider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
    _rotationValue = [UILabel new];
    _rotationValue.font = SGSubtitleFont();
    _rotationValue.textColor = SGGrey();
    _rotationValue.textAlignment = NSTextAlignmentRight;
    [content addArrangedSubview:[self rowWithTitle:@"Turn" control:_rotationSlider value:_rotationValue]];

    UISwitch *gridSwitch = [UISwitch new];
    gridSwitch.on = YES;
    gridSwitch.onTintColor = SGGreen();
    [gridSwitch addTarget:self action:@selector(gridChanged:) forControlEvents:UIControlEventValueChanged];
    UILabel *gridLabel = [UILabel new];
    gridLabel.text = @"Show the home screen grid";
    gridLabel.font = SGSubtitleFont();
    [content addArrangedSubview:[self rowWithTitle:gridLabel control:gridSwitch value:nil]];

    UIButtonConfiguration *useConfiguration = [UIButtonConfiguration filledButtonConfiguration];
    useConfiguration.title = @"Use this icon";
    useConfiguration.baseBackgroundColor = SGGreen();
    useConfiguration.baseForegroundColor = SGOnAccent();
    useConfiguration.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    _useButton = [UIButton buttonWithConfiguration:useConfiguration primaryAction:nil];
    [_useButton addTarget:self action:@selector(useIcon) forControlEvents:UIControlEventTouchUpInside];
    [content addArrangedSubview:_useButton];

    _stageSize = [_stage.widthAnchor constraintEqualToConstant:260];
    _stageSize.active = YES;
    [NSLayoutConstraint activateConstraints:@[
        [_scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [content.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:16],
        [content.leadingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.leadingAnchor constant:20],
        [content.trailingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.trailingAnchor constant:-20],
        [content.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-24],

        [_stage.heightAnchor constraintEqualToAnchor:_stage.widthAnchor],
        [_stage.centerXAnchor constraintEqualToAnchor:_holder.centerXAnchor],
        [_stage.topAnchor constraintEqualToAnchor:_holder.topAnchor],
        [_stage.bottomAnchor constraintEqualToAnchor:_holder.bottomAnchor],
        [_holder.heightAnchor constraintGreaterThanOrEqualToConstant:1],
    ]];
}

- (UIView *)rowWithTitle:(id)title control:(UIView *)control value:(UILabel *)value {
    UIView *titleView = [title isKindOfClass:UIView.class] ? (UIView *)title : [self labelWithText:(NSString *)title];
    UIView *row = [UIView new];
    control.translatesAutoresizingMaskIntoConstraints = NO;
    titleView.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:titleView];
    [row addSubview:control];
    NSMutableArray *constraints = [NSMutableArray arrayWithArray:@[
        [titleView.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [titleView.centerYAnchor constraintEqualToAnchor:control.centerYAnchor],
        [control.leadingAnchor constraintGreaterThanOrEqualToAnchor:titleView.trailingAnchor constant:12],
        [control.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [control.topAnchor constraintEqualToAnchor:row.topAnchor constant:6],
        [control.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-6],
    ]];
    if ([control isKindOfClass:UISlider.class])
        [constraints addObject:[control.widthAnchor constraintEqualToAnchor:row.widthAnchor multiplier:0.62]];
    if (value) {
        value.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:value];
        [constraints addObjectsFromArray:@[
            [value.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
            [value.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [value.widthAnchor constraintEqualToConstant:56],
        ]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    return row;
}

- (UILabel *)labelWithText:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SGSubtitleFont();
    label.textColor = self.view.tintColor ?: UIColor.labelColor;
    return label;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat side = MIN(width - 72, 300);
    if (side > 0 && fabs(_stageSize.constant - side) > 0.5) {
        _stageSize.constant = side;
        _stage.layer.cornerRadius = side * 0.225;
        _artView.frame = _stage.bounds;
        _grid.frame = _stage.bounds;
        [self applyTransform];
    }
}

#pragma mark - the picture

- (void)applyTransform {
    CGFloat side = _stage.bounds.size.width;
    if (side <= 0) return;
    CGFloat limit = fabs(cos(_rotation)) + fabs(sin(_rotation));
    _zoom = MAX(_zoom, limit);
    CGFloat scaled = side * _zoom;
    CGFloat slack = MAX(0, (scaled - side) / 2);
    _offset.x = MIN(MAX(_offset.x, -slack), slack);
    _offset.y = MIN(MAX(_offset.y, -slack), slack);
    _artView.transform = CGAffineTransformIdentity;
    _artView.frame = _stage.bounds;
    _artView.transform = CGAffineTransformRotate(CGAffineTransformMakeScale(_zoom, _zoom), _rotation);
    _artView.center = CGPointMake(side / 2 + _offset.x, side / 2 + _offset.y);
    _scaleSlider.value = _zoom;
    _scaleValue.text = [NSString stringWithFormat:@"%.1f×", _zoom];
    _rotationSlider.value = _rotation * 180 / M_PI;
    _rotationValue.text = [NSString stringWithFormat:@"%.0f°", _rotation * 180 / M_PI];
    _useButton.enabled = _art != nil;
    _stage.layer.cornerRadius = side * 0.225;
    _artView.layer.cornerRadius = 0;
}

- (void)sliderChanged {
    _zoom = _scaleSlider.value;
    _rotation = _rotationSlider.value * M_PI / 180;
    [self applyTransform];
}

- (void)gridChanged:(UISwitch *)sender {
    _grid.alpha = sender.on ? 1 : 0;
}

- (void)choosePicture {
    PHPickerConfiguration *configuration = [PHPickerConfiguration new];
    configuration.filter = PHPickerFilter.imagesFilter;
    configuration.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *result = results.firstObject;
    if (!result) return;
    __weak typeof(self) weakSelf = self;
    [result.itemProvider loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self) return;
            if (![object isKindOfClass:UIImage.class]) {
                SGLog(@"custom icon: the picture could not be read (%@)", error ?: @"no image");
                return;
            }
            self->_art = (UIImage *)object;
            self->_zoom = 1;
            self->_rotation = 0;
            self->_offset = CGPointZero;
            self->_artView.image = self->_art;
            [self applyTransform];
        });
    }];
}

#pragma mark - the files iOS reads

- (BOOL)writeIconFiles:(UIImage *)art error:(NSString **)message {
    NSString *bundle = NSBundle.mainBundle.bundlePath;
    NSString *source = sourcePath();
    NSData *original = UIImagePNGRepresentation(art);
    if (source && original) [original writeToFile:source atomically:YES];
    NSArray<NSNumber *> *sides = @[@1024, @180, @120];
    NSArray<NSString *> *suffixes = @[@"", @"@3x", @"@2x"];
    for (NSString *name in alternateNames()) {
        for (NSUInteger i = 0; i < sides.count; i++) {
            UIImage *icon = SGRenderIcon(art, _zoom, _rotation, _offset, _stage.bounds.size, sides[i].doubleValue);
            NSString *path = [bundle stringByAppendingPathComponent:
                              [[name stringByAppendingString:suffixes[i]] stringByAppendingPathExtension:@"png"]];
            NSData *png = icon ? UIImagePNGRepresentation(icon) : nil;
            NSError *error = nil;
            if (!png || ![png writeToFile:path options:NSDataWritingAtomic error:&error]) {
                SGLog(@"custom icon: %@ could not be written (%@)", path.lastPathComponent, error);
                // iOS only draws an icon the app was built with, so the picture has to replace the
                // files inside Spotify's own folder. A signed sideload keeps that folder read-only,
                // and then no app can write it: say so rather than repeat the system's wording.
                if (message) *message = (error.code == NSFileWriteNoPermissionError)
                    ? @"Spotify's folder is read-only with this install, so the icon cannot be replaced. "
                       "Custom icons need an install that leaves the app's folder writable, such as TrollStore."
                    : [NSString stringWithFormat:@"Spotify's folder refused the picture (%@).",
                       error.localizedDescription ?: @"unknown error"];
                return NO;
            }
        }
    }
    UIImage *preview = SGRenderIcon(art, _zoom, _rotation, _offset, _stage.bounds.size, 180);
    NSData *previewData = preview ? UIImagePNGRepresentation(preview) : nil;
    NSString *previewPath = SGCustomIconPreviewPath();
    if (previewData && previewPath) [previewData writeToFile:previewPath atomically:YES];
    return YES;
}

- (void)useIcon {
    if (!_art) return;
    NSString *message = nil;
    if (![self writeIconFiles:_art error:&message]) {
        [self say:@"The icon was not saved" message:message ?: @"The app could not write its own pictures."];
        return;
    }
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    [store setDouble:_zoom forKey:kZoomKey];
    [store setDouble:_rotation forKey:kRotationKey];
    [store setDouble:_offset.x forKey:kOffsetXKey];
    [store setDouble:_offset.y forKey:kOffsetYKey];
    __weak typeof(self) weakSelf = self;
    NSString *alternate = nextAlternateName();
    [UIApplication.sharedApplication setAlternateIconName:alternate completionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SGLog(@"custom icon: applied as %@ -> %@", alternate, error ?: @"set");
            if (!error) return;
            [weakSelf say:@"The icon did not change" message:error.localizedDescription];
        });
    }];
}

- (void)say:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - gestures

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)one shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:_stage];
    if (gesture.state == UIGestureRecognizerStateBegan) _startOffset = _offset;
    _offset = CGPointMake(_startOffset.x + translation.x, _startOffset.y + translation.y);
    [self applyTransform];
}

- (void)handlePinch:(UIPinchGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) _startZoom = _zoom;
    _zoom = _startZoom * gesture.scale;
    [self applyTransform];
}

- (void)handleRotate:(UIRotationGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) _startRotation = _rotation;
    _rotation = _startRotation + gesture.rotation;
    [self applyTransform];
}

@end

// One entry point for the page, so AppIcon.m does not need to know how it is built.
UIViewController *SGCustomIconPage(void) {
    return [SGCustomIconEditor new];
}
