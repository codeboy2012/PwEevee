// Player redesign: the lyrics in the background — the line being sung drawn behind the player's cover, with the
// next line under it so what is coming is legible too, and the words lighting up one at a time as they are sung
// where the lyrics carry word timing (and a light sweeping the whole line where they carry only line timing).
//
// It is the same way the Visualizer background draws (PlayerVisualiser.m): the render server does the work and
// the app hands it layers and a few animations. The line is a label whose own layer is masked by a gradient,
// and the gradient's locations are animated, so the highlight travels through the glyphs rather than repainting
// anything per frame; the line coming in rises a few points as it fades up. No Metal shader is involved — the
// shader-shaped work in this tree is layer-based (PlayerVisualiser.m's hills, SGRSpectrum's bands, SGDSPLiveprog's
// audio effects), and this belongs to that family.
//
// Where the words come from: the same timed lyrics the karaoke view reads (Shared/Lyrics/Lyrics.h), so the line
// changes with the singing and follows the page's own delay. A track with no timed lyrics keeps the backdrop
// empty rather than guessing. Nothing is drawn while the lyrics screen is open (it shows the words itself), and
// the view follows a timer while it is in a window, ten looks a second since a word can be half of one, and none
// at all once it has left the window.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Player.h"

// How long the highlight takes to cross the line, and how long a new line takes to arrive.
static const CFTimeInterval kShine = 7.0, kLineIn = 0.55;
// The share of the field's height the block of words is centred on, so it sits behind the cover rather than
// under the controls.
static const CGFloat kCentre = 0.46;

// The index of the word being sung at `ms`, or -1 before the line's first word: what the timer looks at each
// tick, an array scan and nothing else.
static NSInteger wordAt(SGKaraokeLine *line, NSInteger ms) {
    NSInteger current = -1;
    NSArray<SGKaraokeWord *> *words = line.words;
    for (NSUInteger i = 0; i < words.count; i++) {
        if (words[i].start > ms) break;
        current = (NSInteger)i;
    }
    return current;
}

// The line as attributes for the word at `current`: the words already sung at most of their brightness, the one
// being sung at all of it, the rest dim, so the line lights up with the singing. Built only when the line or that
// word changes, not on every tick. The font never changes between ranges: a bolder current word would change the
// glyphs' widths and the line would shift as it is sung.
static NSAttributedString *wordedLine(SGKaraokeLine *line, NSInteger current, UIFont *font) {
    NSArray<SGKaraokeWord *> *words = line.words;
    NSMutableAttributedString *built = [NSMutableAttributedString new];
    for (NSUInteger i = 0; i < words.count; i++) {
        SGKaraokeWord *word = words[i];
        if (built.length && !word.joined) {
            [built appendAttributedString:[[NSAttributedString alloc] initWithString:@" " attributes:@{
                NSFontAttributeName: font, NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.3]}]];
        }
        CGFloat alpha = current < 0 ? 0.34 : (i < (NSUInteger)current ? 0.72 : (i == (NSUInteger)current ? 1.0 : 0.24));
        [built appendAttributedString:[[NSAttributedString alloc] initWithString:word.text ?: @"" attributes:@{
            NSFontAttributeName: font, NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:alpha]}]];
    }
    return built;
}

@interface SGRLyricsBackdropView : UIView
- (void)refresh;
@end

@implementation SGRLyricsBackdropView {
    UILabel *_current, *_next;
    CAGradientLayer *_shine;
    NSString *_currentText, *_nextText, *_track;
    NSTimer *_timer;
    BOOL _worded;        // the line is drawn word by word, so its sweep is off
    NSInteger _wordedIndex;   // the word that string was built for, NSNotFound before any
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.backgroundColor = UIColor.clearColor;

    _next = [UILabel new];
    _next.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    _next.textColor = [UIColor colorWithWhite:1 alpha:0.34];
    _next.textAlignment = NSTextAlignmentCenter;
    _next.numberOfLines = 1;
    _next.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_next];

    _current = [UILabel new];
    _current.font = [UIFont systemFontOfSize:30 weight:UIFontWeightSemibold];
    _current.textColor = [UIColor colorWithWhite:1 alpha:0.52];
    _current.textAlignment = NSTextAlignmentCenter;
    _current.numberOfLines = 2;
    _current.lineBreakMode = NSLineBreakByTruncatingTail;
    _current.adjustsFontSizeToFitWidth = YES;
    _current.minimumScaleFactor = 0.6;
    [self addSubview:_current];

    // The light: a band of brighter white sweeping across the line, as a mask on the label's own layer, so it
    // reads as the words lighting up rather than as a rectangle over them.
    _shine = [CAGradientLayer layer];
    _shine.startPoint = CGPointMake(0, 0.5);
    _shine.endPoint = CGPointMake(1, 0.5);
    _shine.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.28].CGColor,
                      (id)[UIColor colorWithWhite:1 alpha:0.95].CGColor,
                      (id)[UIColor colorWithWhite:1 alpha:0.28].CGColor];
    _shine.locations = @[@(-0.6), @(-0.3), @(0)];
    _current.layer.mask = _shine;
    return self;
}

// The timer runs only while the view is in a window, in the common run-loop modes: a scroll or a gesture that
// tracks the finger would otherwise stall it, and a backdrop that has left the screen has nothing to read for.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [self refresh];
        [self startTimer];
    } else {
        [self stopTimer];
    }
}

- (void)startTimer {
    if (_timer) return;
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refresh];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)stopTimer {
    [_timer invalidate];
    _timer = nil;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width - 72, height = self.bounds.size.height;
    if (width <= 0 || height <= 0) return;
    CGFloat center = round(height * kCentre);
    CGSize size = [_current sizeThatFits:CGSizeMake(width, height)];
    _current.frame = CGRectMake(round((self.bounds.size.width - width) / 2), round(center - size.height), width, size.height);
    _next.frame = CGRectMake(round((self.bounds.size.width - width) / 2), CGRectGetMaxY(_current.frame) + 10, width,
                             MAX(22, [_next sizeThatFits:CGSizeMake(width, 40)].height));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shine.frame = _current.bounds;
    [CATransaction commit];
    [self startShine];
}

// The sweep, once per layer: added when the line's layer is first laid out, and left alone after that, since
// the gradient keeps its own animation while only the label's text changes under it.
- (void)startShine {
    if ([_shine animationForKey:@"shine"]) return;
    CABasicAnimation *sweep = [CABasicAnimation animationWithKeyPath:@"locations"];
    sweep.fromValue = @[@(-0.6), @(-0.3), @(0)];
    sweep.toValue = @[@(1.0), @(1.3), @(1.6)];
    sweep.duration = kShine;
    sweep.repeatCount = HUGE_VALF;
    sweep.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [_shine addAnimation:sweep forKey:@"shine"];
}

- (void)showLine:(NSString *)text {
    _current.text = text;
    // The words arrive rather than appear: up from a few points below, fading in over half a second.
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0;
    fade.toValue = @1;
    fade.duration = kLineIn;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_current.layer addAnimation:fade forKey:@"line-in"];
    CABasicAnimation *rise = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    rise.fromValue = @12;
    rise.toValue = @0;
    rise.duration = kLineIn;
    rise.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_current.layer addAnimation:rise forKey:@"line-rise"];
    [self setNeedsLayout];
}

- (void)fadeOut {
    _wordedIndex = NSNotFound;
    _current.text = nil;
    _next.text = nil;
    _currentText = _nextText = nil;
}

- (void)refresh {
    BOOL open = SGRPlayerLyricsOpen();
    self.alpha = open ? 0 : 1;
    if (open) return;

    NSString *track = SGKaraokePlayingTrack();
    if (!track.length) { [self fadeOut]; return; }
    if (![track isEqualToString:_track]) {
        _track = [track copy];
        [self fadeOut];
    }
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(track);
    if (!lines.count) { [self fadeOut]; return; }

    NSInteger position = SGKaraokePositionMs();
    NSInteger ms = (position < 0 ? 0 : position) + SGKaraokeDelayMs();
    NSInteger index = SGKaraokeLeadLine(lines, ms);
    if (index < 0) index = 0;
    SGKaraokeLine *lead = lines[(NSUInteger)index];
    NSString *line = SGKaraokeLineText(lead);
    // A break between verses (a ♪, an empty line) keeps the last words up instead of replacing them with a mark.
    BOOL changedLine = line.length && ![line isEqualToString:_currentText];
    if (changedLine) {
        _currentText = [line copy];
        [self showLine:line];
    }
    // Words the source timed itself light one at a time as they are sung. A line timed only by its start and end
    // keeps the sweep across the whole line, and a line with no timing is just the words, still.
    BOOL hasWords = lead.timing == SGKaraokeTimingWords && lead.words.count > 1;
    if (hasWords) {
        NSInteger word = wordAt(lead, ms);
        // The tick only looks up the word; the string, with a range and a color for every word, is built when the
        // line changes or the word does — once or twice a second, not ten times.
        BOOL rebuild = !_worded || changedLine || _wordedIndex != word;
        _worded = YES;
        _wordedIndex = word;
        if (_current.layer.mask) _current.layer.mask = nil;
        if (rebuild) _current.attributedText = wordedLine(lead, word, _current.font);
    } else if (_worded) {
        _worded = NO;
        _wordedIndex = NSNotFound;
        _current.text = _currentText;
        _current.layer.mask = _shine;
        [self startShine];
    }
    NSString *next = index + 1 < (NSInteger)lines.count ? SGKaraokeLineText(lines[(NSUInteger)index + 1]) : nil;
    if (![next isEqualToString:_nextText]) {
        _nextText = [next copy];
        _next.text = next.length ? next : nil;
    }
}
@end

static SGRLyricsBackdropView *sg_lyricsView;

BOOL SGRPlayerLyricsBackdropOn(void) {
    return SGFlag(SGRKeyPlayerLyricsBackdrop, NO);
}

void SGRPlayerLyricsBackdropUpdate(void) {
    SGRArtworkField *field = SGRPlayerField();
    // Nothing over a Canvas clip that is still playing, the same as the Visualizer: the player takes the choice
    // up when it next starts, and two backgrounds' worth of movement at once is one too many.
    BOOL wanted = SGRPlayerLyricsBackdropOn() && field && !SGRPlayerMotionShowing();
    if (!wanted) {
        SGRLyricsBackdropView *old = sg_lyricsView;
        sg_lyricsView = nil;
        [old removeFromSuperview];
        return;
    }
    BOOL made = !sg_lyricsView;
    if (made) sg_lyricsView = [[SGRLyricsBackdropView alloc] initWithFrame:CGRectZero];
    if (sg_lyricsView.superview != field) [field addSubview:sg_lyricsView];
    else if (field.subviews.lastObject != sg_lyricsView) [field bringSubviewToFront:sg_lyricsView];
    CGRect frame = field.bounds;
    if (!CGRectEqualToRect(sg_lyricsView.frame, frame)) sg_lyricsView.frame = frame;
    [sg_lyricsView refresh];
    if (made) SGLog(@"redesign player: lyrics in the background on");
}

// Refreshed the moment the words or the app's state change; the periodic look lives in the view, so it exists
// only while the backdrop does.
__attribute__((constructor)) static void SGRLyricsBackdropWatch(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:SGKaraokeLinesDidChangeNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        [sg_lyricsView refresh];
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                    object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        [sg_lyricsView refresh];
    }];
}
