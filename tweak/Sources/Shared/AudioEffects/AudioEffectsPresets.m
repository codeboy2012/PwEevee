// The presets: built-in ones over a reset, and the user's own as a copy of every dsp key. Everything goes back
// in through AudioEffects.h's setters, so it is clamped and applied the way the page's own changes are.
#import "AudioEffects.h"
#import "AudioEffectsApply.h"
#import "AudioEffectsPresets.h"

static NSString *const kPrefix = @"spotifyglass.dsp.";

static NSUserDefaults *store(void) {
    return NSUserDefaults.standardUserDefaults;
}

// A value back through its setter: a switch (the key naming its own effect), a number, the gains as a
// list, or text. Anything else is left out, a preset from a later build naming a key this one lacks too.
static void setValue(NSString *key, id value) {
    if (![key hasPrefix:kPrefix]) return;
    if ([value isKindOfClass:NSArray.class]) SGDSPSetGains(key, value);
    else if ([value isKindOfClass:NSString.class]) SGDSPSetString(key, value);
    else if (![value isKindOfClass:NSNumber.class]) return;
    else if ([SGDSPEffectOf(key) isEqualToString:key]) SGDSPSetSwitch(key, [value boolValue]);
    else SGDSPSetNumber(key, [value doubleValue]);
}

// A pick is meant to be heard: the master switch, off until asked for, comes on with it.
static void turnOn(void) {
    if (!SGDSPSwitch(SGKeyDSP)) SGDSPSetSwitch(SGKeyDSP, YES);
}

static NSDictionary<NSString *, id> *currentValues(void) {
    NSDictionary<NSString *, id> *all = store().dictionaryRepresentation;
    NSMutableDictionary<NSString *, id> *values = [NSMutableDictionary dictionary];
    for (NSString *key in all) {
        if ([key hasPrefix:kPrefix]) values[key] = all[key];
    }
    return values;
}

#pragma mark - built in

// Each built-in preset is a name, the group its row sits under, one line about it, and the settings it turns
// on. A preset sets a few effects over a reset and leaves the Graphic EQ, the headphones' correction, as it is.
static NSArray<NSNumber *> *equalizer(NSString *preset) {
    return SGDSPEqualizerPreset((NSInteger)[SGDSPEqualizerPresetNames() indexOfObject:preset]);
}

static NSArray<NSDictionary<NSString *, id> *> *builtInTable(void) {
    static NSArray<NSDictionary<NSString *, id> *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<NSDictionary<NSString *, id> *> *list = [NSMutableArray array];
        void (^add)(NSString *, NSString *, NSString *, NSDictionary<NSString *, id> *) =
            ^(NSString *name, NSString *group, NSString *detail, NSDictionary<NSString *, id> *values) {
            [list addObject:@{@"name": name, @"group": group, @"detail": detail, @"values": values}];
        };

        // Bass: the low end, from a lift to a wall of it.
        add(@"Bass boost", @"Bass", @"+8 dB of low end",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @8});
        add(@"Sub bass", @"Bass", @"25–60 Hz lifted, the rest left alone",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @12, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@8, @7, @5, @2, @0, @0, @0, @0, @0, @0, @0, @0, @0, @0, @0],
              SGKeyDSPLimiterThreshold: @-3, SGKeyDSPPostGain: @1});
        add(@"Club punch", @"Bass", @"Kick and bass up, peaks held",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @10, SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.2, @0.3, @0.4, @0.5, @0.4, @0.3, @0.2],
              SGKeyDSPPostGain: @2, SGKeyDSPLimiterThreshold: @-3});
        add(@"Hip-hop lows", @"Bass", @"Warm 40–100 Hz weight",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @9, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@6, @6, @5, @3, @1, @0, @0, @0, @0, @0, @0, @0, @-1, @-1, @-1]});
        add(@"Tight bass", @"Bass", @"Cuts the mud, keeps the thump",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @5, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@-4, @-3, @-2, @0, @2, @1, @0, @0, @0, @0, @0, @0, @0, @0, @0]});
        add(@"Dub weight", @"Bass", @"Heavy sub with room around it",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @13, SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @3, SGKeyDSPReverbAmount: @25, SGKeyDSPLimiterThreshold: @-4});

        // Vocals: speech and singing, up front.
        add(@"Vocal clarity", @"Vocals", @"Voices forward, a light compander",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Vocal"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0, @0.2, @0.3, @0.3, @0.3, @0.2, @0]});
        add(@"Podcast voice", @"Vocals", @"Speech levelled for phone speakers",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Podcast"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.3, @0.4, @0.5, @0.5, @0.4, @0.3, @0.2],
              SGKeyDSPPostGain: @2, SGKeyDSPLimiterThreshold: @-3});
        add(@"Audiobook", @"Vocals", @"Quiet narrators brought up",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.6, @0.7, @0.8, @0.8, @0.7, @0.6, @0.4],
              SGKeyDSPCompanderTime: @0.3, SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Podcast"),
              SGKeyDSPPostGain: @3, SGKeyDSPLimiterThreshold: @-4});
        add(@"Karaoke lift", @"Vocals", @"The lead up, the stage narrower",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Vocal"),
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @40, SGKeyDSPPostGain: @1});
        add(@"Choir air", @"Vocals", @"Voices with a chamber behind them",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Acoustic"), SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @4, SGKeyDSPReverbAmount: @30});
        add(@"Whisper detail", @"Vocals", @"Finds the quiet consonants",
            @{SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@0, @0, @0, @0, @0, @1, @2, @3, @3, @2, @2, @1, @0, @0, @0],
              SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0, @0.1, @0.2, @0.2, @0.2, @0.1, @0],
              SGKeyDSPPostGain: @2});

        // Warmth: valves, tape and records.
        add(@"Warm analog", @"Warmth", @"Tube warmth, a warm equalizer",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @6, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm")});
        add(@"Tube glow", @"Warmth", @"Saturated, rounded top",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @9, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm")});
        add(@"Tape warmth", @"Warmth", @"Soft highs, gentle saturation",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @5, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@1, @1, @1, @0, @0, @0, @0, @0, @0, @0, @-1, @-1, @-2, @-2, @-3]});
        add(@"Vinyl warmth", @"Warmth", @"Rounded and a little narrow",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @7, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm"), SGKeyDSPStereoWide: @YES,
              SGKeyDSPStereoWideLevel: @55});
        add(@"Late-night radio", @"Warmth", @"Small speaker warmth",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @4, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.2, @0.3, @0.4, @0.4, @0.3, @0.2, @0.1]});

        // Space: rooms, halls and everything past them.
        add(@"Concert hall", @"Space", @"A large hall, a wider stage",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @7, SGKeyDSPReverbAmount: @40,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @65});
        add(@"Cathedral", @"Space", @"A long, deep tail",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @8, SGKeyDSPReverbAmount: @55});
        add(@"Small club", @"Space", @"A tight room with weight",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @2, SGKeyDSPReverbAmount: @30,
              SGKeyDSPBass: @YES, SGKeyDSPBassGain: @4});
        add(@"Stadium", @"Space", @"Big and wide, drawn back",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @7, SGKeyDSPReverbAmount: @45,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @80});
        add(@"Ambient wash", @"Space", @"Everything drifting",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @8, SGKeyDSPReverbAmount: @70,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @70});
        add(@"Live room", @"Space", @"A band in a room",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @4, SGKeyDSPReverbAmount: @20,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @60});
        add(@"Cinema", @"Space", @"Wide, deep and loud",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @7, SGKeyDSPReverbAmount: @35,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @85, SGKeyDSPBass: @YES,
              SGKeyDSPBassGain: @6, SGKeyDSPLimiterThreshold: @-2});
        add(@"Dry and close", @"Space", @"No tail, right in front",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.1, @0.2, @0.3, @0.3, @0.2, @0.1, @0],
              SGKeyDSPPostGain: @1});

        // Loudness: what the volume does to the mix.
        add(@"Late night", @"Loudness", @"Quiet and loud evened out, less bass",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.6, @0.7, @0.8, @0.8, @0.8, @0.7, @0.6],
              SGKeyDSPCompanderTime: @0.3, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@-6, @-5, @-4, @-2, @-1, @0, @0, @0, @0, @0, @0, @0, @-1, @-2, @-2],
              SGKeyDSPPostGain: @3, SGKeyDSPLimiterThreshold: @-3});
        add(@"Loud and clear", @"Loudness", @"Louder, held just under clipping",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.4, @0.5, @0.6, @0.6, @0.5, @0.4, @0.3],
              SGKeyDSPPostGain: @4, SGKeyDSPLimiterThreshold: @-1});
        add(@"Quiet room", @"Loudness", @"Everything up, nothing jumping out",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.7, @0.8, @0.9, @0.9, @0.8, @0.7, @0.5],
              SGKeyDSPCompanderTime: @0.35, SGKeyDSPPostGain: @5, SGKeyDSPLimiterThreshold: @-6});
        add(@"Dynamic preserve", @"Loudness", @"Only the peaks tamed",
            @{SGKeyDSPLimiterThreshold: @-1});
        add(@"Max loudness", @"Loudness", @"As loud as it goes without clipping",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.6, @0.7, @0.8, @0.8, @0.7, @0.6, @0.4],
              SGKeyDSPPostGain: @8, SGKeyDSPLimiterThreshold: @-1, SGKeyDSPLimiterRelease: @50});

        // Headphones: the stage, for ears rather than speakers.
        add(@"Headphone comfort", @"Headphones", @"Crossfeed and a softer top",
            @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @2, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@0, @0, @0, @0, @0, @0, @0, @0, @0, @0, @-1, @-2, @-2, @-3, @-3]});
        add(@"Crossfeed light", @"Headphones", @"A little of each ear in the other",
            @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @2});
        add(@"Crossfeed strong", @"Headphones", @"Speaker-like on headphones",
            @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @0, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm")});
        add(@"Wide stereo", @"Headphones", @"Stereo widening",
            @{SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @75});
        add(@"Narrow focus", @"Headphones", @"The centre brought forward",
            @{SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @20, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Vocal")});
        add(@"IEM smoothing", @"Headphones", @"Tames bright in-ears",
            @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @1, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@0, @0, @0, @0, @0, @0, @0, @0, @-1, @-1, @-2, @-2, @-3, @-3, @-3]});
        add(@"Open-back air", @"Headphones", @"Room around open headphones",
            @{SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @70, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Bright"), SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @0, SGKeyDSPReverbAmount: @12});
        add(@"Bedside quiet", @"Headphones", @"Soft and even at low volume",
            @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @2, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.5, @0.6, @0.7, @0.7, @0.6, @0.5, @0.3], SGKeyDSPPostGain: @-3});

        // Lo-fi: deliberately worse, on purpose.
        add(@"Lo-fi tape", @"Lo-fi", @"Dull, saturated and narrow",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @12, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@2, @2, @1, @0, @0, @0, @0, @0, @0, @-1, @-2, @-4, @-6, @-8, @-9],
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @45});
        add(@"Old radio", @"Lo-fi", @"Band-limited and boxed in",
            @{SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@-12, @-12, @-8, @-2, @3, @4, @3, @1, @0, @-2, @-6, @-10, @-12, @-12, @-12],
              SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @10, SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.3, @0.4, @0.5, @0.5, @0.4, @0.3, @0.2]});
        add(@"Telephone", @"Lo-fi", @"300 Hz to 3.4 kHz, the way a call sounds",
            @{SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@-12, @-12, @-12, @-6, @2, @4, @4, @2, @1, @0, @-2, @-6, @-12, @-12, @-12],
              SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.4, @0.5, @0.6, @0.6, @0.5, @0.4, @0.2]});
        add(@"Cassette", @"Lo-fi", @"Warm and a little narrow",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @8, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Warm"), SGKeyDSPStereoWide: @YES,
              SGKeyDSPStereoWideLevel: @40});
        add(@"8-bit", @"Lo-fi", @"Bright and crunchy",
            @{SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @14, SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: equalizer(@"Bright"), SGKeyDSPStereoWide: @YES,
              SGKeyDSPStereoWideLevel: @35});

        // Fun: a mood rather than a correction.
        add(@"Night drive", @"Fun", @"Bass, space and a wide road",
            @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @7, SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @3,
              SGKeyDSPReverbAmount: @15, SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @70});
        add(@"Spacey", @"Fun", @"Almost all tail",
            @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @8, SGKeyDSPReverbAmount: @80,
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @90, SGKeyDSPTube: @YES,
              SGKeyDSPTubeDrive: @3});
        add(@"Underwater", @"Fun", @"Muffled and drifting",
            @{SGKeyDSPEqualizer: @YES,
              SGKeyDSPEqualizerGains: @[@-12, @-10, @-8, @-6, @-4, @-2, @-1, @0, @-1, @-3, @-6, @-9, @-12, @-12, @-12],
              SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @8, SGKeyDSPReverbAmount: @50});
        add(@"Stadium anthem", @"Fun", @"Big, loud and wide",
            @{SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @90, SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.3, @0.4, @0.5, @0.5, @0.4, @0.3, @0.2], SGKeyDSPPostGain: @3,
              SGKeyDSPLimiterThreshold: @-2});
        add(@"Acoustic room", @"Fun", @"Wood and air",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Acoustic"), SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @6, SGKeyDSPReverbAmount: @25});
        add(@"Jazz club", @"Fun", @"Warm, close, a little room",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Warm"), SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @2, SGKeyDSPReverbAmount: @20, SGKeyDSPTube: @YES, SGKeyDSPTubeDrive: @3});
        add(@"Classical hall", @"Fun", @"An orchestra in a hall",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Classical"), SGKeyDSPReverb: @YES,
              SGKeyDSPReverbPreset: @7, SGKeyDSPReverbAmount: @30, SGKeyDSPStereoWide: @YES,
              SGKeyDSPStereoWideLevel: @65});
        add(@"Rock stage", @"Fun", @"Guitars up, drums level",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Rock"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.2, @0.3, @0.4, @0.4, @0.3, @0.2, @0.1],
              SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @70});
        add(@"Electronic club", @"Fun", @"Sub, punch and wide synths",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Electronic"), SGKeyDSPBass: @YES,
              SGKeyDSPBassGain: @8, SGKeyDSPStereoWide: @YES, SGKeyDSPStereoWideLevel: @80,
              SGKeyDSPLimiterThreshold: @-2});
        add(@"Podcast booth", @"Fun", @"Tight and dry",
            @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Podcast"), SGKeyDSPCompander: @YES,
              SGKeyDSPCompanderGains: @[@0.4, @0.5, @0.6, @0.6, @0.5, @0.4, @0.3], SGKeyDSPLimiterThreshold: @-4});
        add(@"Sleep", @"Fun", @"Very quiet and soft",
            @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @[@0.5, @0.6, @0.7, @0.7, @0.6, @0.5, @0.3],
              SGKeyDSPPostGain: @-6, SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: equalizer(@"Warm"),
              SGKeyDSPLimiterThreshold: @-10});

        table = list;
    });
    return table;
}

NSArray<NSString *> *SGDSPBuiltInPresetNames(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *preset in builtInTable()) [names addObject:preset[@"name"]];
    return names;
}

NSString *SGDSPBuiltInPresetDetail(NSInteger index) {
    NSArray<NSDictionary<NSString *, id> *> *table = builtInTable();
    return index >= 0 && index < (NSInteger)table.count ? table[(NSUInteger)index][@"detail"] : nil;
}

NSArray<NSString *> *SGDSPBuiltInPresetGroups(void) {
    NSMutableArray<NSString *> *groups = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *preset in builtInTable())
        if (![groups containsObject:preset[@"group"]]) [groups addObject:preset[@"group"]];
    return groups;
}

NSArray<NSNumber *> *SGDSPBuiltInPresetIndexes(NSString *group) {
    NSMutableArray<NSNumber *> *indexes = [NSMutableArray array];
    [builtInTable() enumerateObjectsUsingBlock:^(NSDictionary<NSString *, id> *preset, NSUInteger index, BOOL *stop) {
        if ([preset[@"group"] isEqualToString:group]) [indexes addObject:@(index)];
    }];
    return indexes;
}

NSInteger SGDSPRandomBuiltInPreset(void) {
    NSUInteger count = builtInTable().count;
    return count ? (NSInteger)arc4random_uniform((uint32_t)count) : -1;
}

void SGDSPLoadBuiltInPreset(NSInteger index) {
    NSArray<NSDictionary<NSString *, id> *> *table = builtInTable();
    if (index < 0 || index >= (NSInteger)table.count) return;
    NSDictionary<NSString *, id> *values = table[(NSUInteger)index][@"values"];
    NSMutableDictionary<NSString *, id> *kept = [NSMutableDictionary dictionary];
    NSDictionary<NSString *, id> *now = currentValues();
    for (NSString *key in now) {
        if ([SGDSPEffectOf(key) isEqualToString:SGKeyDSPGraphicEq]) kept[key] = now[key];
    }
    SGDSPResetAll();
    for (NSString *key in kept) setValue(key, kept[key]);
    for (NSString *key in values) setValue(key, values[key]);
    turnOn();
}

#pragma mark - the user's

static NSDictionary<NSString *, NSDictionary *> *userPresets(void) {
    id presets = [store() objectForKey:SGKeyDSPUserPresets];
    return [presets isKindOfClass:NSDictionary.class] ? presets : @{};
}

NSArray<NSString *> *SGDSPUserPresetNames(void) {
    return [userPresets().allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

void SGDSPSaveUserPreset(NSString *name) {
    if (!name.length) return;
    NSMutableDictionary *presets = [userPresets() mutableCopy];
    presets[name] = currentValues();
    [store() setObject:presets forKey:SGKeyDSPUserPresets];
}

BOOL SGDSPLoadUserPreset(NSString *name) {
    NSDictionary *values = userPresets()[name];
    if (![values isKindOfClass:NSDictionary.class]) return NO;
    SGDSPResetAll();
    for (NSString *key in values) setValue(key, values[key]);
    turnOn();
    return YES;
}

void SGDSPDeleteUserPreset(NSString *name) {
    NSMutableDictionary *presets = [userPresets() mutableCopy];
    [presets removeObjectForKey:name];
    [store() setObject:presets forKey:SGKeyDSPUserPresets];
}

#pragma mark - GraphicEQ text

// One line: AutoEq's files end in a newline, and a copy out of a web page often has more.
NSString *SGDSPGraphicEqLine(NSString *text) {
    NSArray<NSString *> *words = [text ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    words = [words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSString *line = [words componentsJoinedByString:@" "];
    return [line.lowercaseString hasPrefix:@"graphiceq:"] ? line : nil;
}
