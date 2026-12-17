#import "Shared/Audio/SGAudioPipeline.h"
#import "Shared/Audio/SGAudioSourceQueue.h"
#import "Core/SGLog.h"
#import "Core/SGRebind.h"
#import <pthread.h>
#import <stdatomic.h>
#import <unistd.h>

static _Atomic(const SGAudioProcessor *) processors[SGAudioStageCount];
static _Atomic(SGAudioPullProcessor) pullProcessor;
static SGAudioSourceProcessor sourceProcessor; // protected by gate
static void *sourceContext;
static _Atomic(void *) attachedSourceContext;
static _Atomic(AudioUnit) sourceUnit, outputUnit;
static atomic_uint sourceBus, maximumFrames = 1024;
static Float64 sourceTime; // sole render consumer
static UInt32 sourceChannels;
static bool sourceInterleaved;
static atomic_uint sourceFailures, sourceSilences;
static UInt32 silentFrames; // render thread only: frames the source has been silent in the current run
static struct { AudioUnit unit; AURenderCallbackStruct callback; } sourceCallbacks[8]; // protected by gate
static OSStatus (*originalSet)(AudioUnit, AudioUnitPropertyID, AudioUnitScope, AudioUnitElement, const void *, UInt32);
static OSStatus (*originalStart)(AudioUnit);
static OSStatus (*originalDispose)(AudioComponentInstance);
static atomic_bool available;

enum { rendering = 1, changing = 2 };
static atomic_uint gate;
static pthread_mutex_t controlLock = PTHREAD_MUTEX_INITIALIZER;
static _Thread_local unsigned controlDepth;
static _Thread_local bool pulling;
static _Thread_local bool inRender;
static void beginChange(void) {
    if (controlDepth++) return;
    pthread_mutex_lock(&controlLock);
    atomic_fetch_or(&gate, changing);
    while (atomic_load(&gate) & rendering) usleep(250);
}
static void endChange(void) {
    if (--controlDepth) return;
    atomic_store(&gate, 0);
    pthread_mutex_unlock(&controlLock);
}
static bool enterRender(void) {
    unsigned expected = 0;
    if (!atomic_compare_exchange_strong(&gate, &expected, rendering)) return false;
    inRender = true;
    return true;
}
static void leaveRender(void) { inRender = false; atomic_fetch_and(&gate, ~rendering); }
static void replaceSourceProcessor(SGAudioSourceProcessor processor, void *context) {
    sourceProcessor = processor; sourceContext = context;
    atomic_store(&attachedSourceContext, processor ? context : NULL);
}
bool SGAudioPipelineSourceProcessorAttached(void *context) {
    return context && context == atomic_load(&attachedSourceContext);
}

bool SGAudioPipelineAvailable(void) { return atomic_load(&available); }
bool SGAudioPipelineTapped(void) { return atomic_load(&sourceUnit) != NULL; }
UInt32 SGAudioPipelineMaximumFrames(void) { return atomic_load(&maximumFrames); }
void SGAudioPipelineSetPullProcessor(SGAudioPullProcessor processor) { atomic_store(&pullProcessor, processor); }
// Sing's engine is 44.1 kHz, but the graph can run at 48 kHz (many iPhones and most Bluetooth/AirPlay
// routes). Let the source processor attach at either rate; the Sing processor resamples around its
// fixed-rate model instead of making the player unusable.
static bool sourceRateSupported(Float64 rate) { return rate == 44100 || rate == 48000; }

bool SGAudioPipelineSetSourceProcessor(SGAudioSourceProcessor processor, void *context) {
    if (inRender) return false;
    beginChange();
    if (processor) {
        AudioUnit source = atomic_load(&sourceUnit);
        AudioStreamBasicDescription format = {0};
        UInt32 size = sizeof format;
        bool supported = source && AudioUnitGetProperty(source, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output,
            atomic_load(&sourceBus), &format, &size) == noErr && sourceRateSupported(format.mSampleRate) && format.mChannelsPerFrame == 2
            && format.mBitsPerChannel == 32 && (format.mFormatFlags & kAudioFormatFlagIsFloat)
            && format.mBytesPerFrame == sizeof(float) * ((format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) ? 1 : 2);
        if (!supported) { endChange(); return false; }
    }
    replaceSourceProcessor(processor, context);
    endChange();
    return true;
}
bool SGAudioPipelineClearSourceProcessor(void *context) {
    if (inRender) return false;
    beginChange();
    bool matches = sourceContext == context;
    if (matches) replaceSourceProcessor(NULL, NULL);
    endChange();
    return matches;
}
bool SGAudioPipelineSourceFormat(AudioStreamBasicDescription *format) {
    if (inRender || !format) return false;
    beginChange();
    AudioUnit source = atomic_load(&sourceUnit);
    UInt32 size = sizeof *format;
    bool valid = source && AudioUnitGetProperty(source, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output,
        atomic_load(&sourceBus), format, &size) == noErr;
    endChange();
    return valid;
}

static BOOL remoteIO(AudioUnit unit) {
    AudioComponentDescription desc = {0};
    return unit && AudioComponentGetDescription(AudioComponentInstanceGetComponent(unit), &desc) == noErr &&
        desc.componentType == kAudioUnitType_Output && desc.componentSubType == kAudioUnitSubType_RemoteIO;
}

SGAudioSourcePrefix SGAudioPipelineSourcePrefix(UInt32 maximumFrames, bool continuous) {
    const SGAudioSourcePrefix empty = {0, UINT32_MAX};
    if (!pulling || !sourceProcessor) return empty;
    AudioUnit source = atomic_load(&sourceUnit);
    for (unsigned i = 0; i < 8; i++)
        if (sourceCallbacks[i].unit == source) return SGAudioSourceQueuePrefix(sourceCallbacks[i].callback, maximumFrames, continuous);
    return empty;
}
UInt32 SGAudioPipelineSourceAheadFrames(UInt32 maximumFrames) {
    return SGAudioPipelineSourcePrefix(maximumFrames, false).frames;
}
bool SGAudioPipelineSourceCanReadAhead(void) {
    if (inRender) return false;
    beginChange();
    AudioUnit source = atomic_load(&sourceUnit);
    bool supported = false;
    for (unsigned i = 0; i < 8; i++)
        if (sourceCallbacks[i].unit == source && source) {
            supported = SGAudioSourceQueueSupported(sourceCallbacks[i].callback);
            if (!supported) SGAudioSourceQueueProbe(sourceCallbacks[i].callback);
        }
    endChange();
    return supported;
}

OSStatus SGAudioPipelinePull(UInt32 frames, AudioBufferList *data, const AudioTimeStamp *outputTime) {
    if (!pulling) return kAudioUnitErr_NoConnection;
    if (sourceProcessor) return sourceProcessor(sourceContext, frames, data, outputTime);
    return SGAudioPipelinePullOriginal(frames, data, outputTime);
}
OSStatus SGAudioPipelinePullOriginal(UInt32 frames, AudioBufferList *data, const AudioTimeStamp *outputTime) {
    return SGAudioPipelinePullOriginalAvailable(frames, data, outputTime, NULL);
}
UInt32 SGAudioPipelineSourceFailures(void) { return atomic_load(&sourceFailures); }
UInt32 SGAudioPipelineSourceSilences(void) { return atomic_load(&sourceSilences); }
// One line when a silent stretch of the source ends, so a long dry gap is visible in the log (issue #25).
static void endSilentRun(Float64 frame) {
    if (!silentFrames) return;
    static atomic_uint runs;
    if (atomic_fetch_add(&runs, 1) < 8)
        SGLog(@"audio pipeline: source silent for %u frames before frame %llu", silentFrames, (unsigned long long)frame);
    silentFrames = 0;
}
OSStatus SGAudioPipelinePullOriginalAvailable(UInt32 frames, AudioBufferList *data, const AudioTimeStamp *outputTime,
                                             UInt32 *sounding) {
    AudioUnit source = atomic_load(&sourceUnit);
    if (!pulling || !source || !data) return kAudioUnitErr_NoConnection;
    if (!frames) return noErr;
    if (sounding) *sounding = 0;
    UInt32 channels = sourceChannels;
    if (!channels || frames > UINT32_MAX / (channels * sizeof(float))) return kAudio_ParamError;
    BOOL callerInterleaved;
    UInt32 callerChannels;
    if (data->mNumberBuffers == 1) {
        callerChannels = data->mBuffers[0].mNumberChannels;
        // A mono source is ambiguous in a one-buffer list; keep its layout rather than rejecting it.
        callerInterleaved = callerChannels > 1 || sourceInterleaved;
    } else {
        callerChannels = data->mNumberBuffers;
        callerInterleaved = NO;
    }
    if (callerChannels != channels) return kAudio_ParamError;
    if (callerInterleaved) {
        if (data->mNumberBuffers != 1 || data->mBuffers[0].mNumberChannels != channels || !data->mBuffers[0].mData ||
            data->mBuffers[0].mDataByteSize < frames * channels * sizeof(float)) return kAudio_ParamError;
    } else for (UInt32 b = 0; b < data->mNumberBuffers; b++)
        if (!data->mBuffers[b].mData || data->mBuffers[b].mNumberChannels != 1 ||
            data->mBuffers[b].mDataByteSize < frames * sizeof(float)) return kAudio_ParamError;
    if (sounding) for (UInt32 b = 0; b < data->mNumberBuffers; b++)
        memset(data->mBuffers[b].mData, 0, frames * (callerInterleaved ? channels : 1) * sizeof(float));
    UInt32 chunk = atomic_load_explicit(&maximumFrames, memory_order_relaxed);
    BOOL direct = sourceInterleaved == callerInterleaved;
    float scratch[2 * 1024];
    for (UInt32 done = 0; done < frames;) {
        // A layout change is converted through a small render-thread scratch buffer.
        UInt32 count = direct ? MIN(chunk, frames - done) : MIN(MIN(chunk, 1024), frames - done);
        struct { AudioBufferList list; AudioBuffer more; } part;
        if (direct) {
            part.list.mNumberBuffers = data->mNumberBuffers;
            for (UInt32 b = 0; b < data->mNumberBuffers; b++)
                part.list.mBuffers[b] = (AudioBuffer){callerInterleaved ? channels : 1,
                    count * (callerInterleaved ? channels : 1) * sizeof(float),
                    (float *)data->mBuffers[b].mData + done * (callerInterleaved ? channels : 1)};
        } else if (sourceInterleaved) {
            part.list.mNumberBuffers = 1;
            part.list.mBuffers[0] = (AudioBuffer){channels, count * channels * sizeof(float), scratch};
        } else {
            part.list.mNumberBuffers = channels;
            for (UInt32 c = 0; c < channels; c++)
                part.list.mBuffers[c] = (AudioBuffer){1, count * sizeof(float), scratch + c * 1024};
        }
        AudioTimeStamp time = outputTime ? *outputTime : (AudioTimeStamp){0};
        time.mSampleTime = sourceTime;
        time.mFlags |= kAudioTimeStampSampleTimeValid;
        AudioUnitRenderActionFlags flags = 0;
        OSStatus status = AudioUnitRender(source, &flags, &time, atomic_load(&sourceBus), count, &part.list);
        sourceTime += count;
        if (status != noErr) {
            // A source that refuses this slice must not fail the output callback (issue #25): play silence for
            // the rest of the slice and let the next slice pull again.
            if (atomic_fetch_add(&sourceFailures, 1) < 8)
                SGLog(@"audio pipeline: source render failed (%d) at frame %llu, %u frames, playing silence", (int)status,
                      (unsigned long long)sourceTime, count);
            endSilentRun(sourceTime);
            for (UInt32 b = 0; b < data->mNumberBuffers; b++)
                memset((float *)data->mBuffers[b].mData + done * (callerInterleaved ? channels : 1),
                       0, (frames - done) * (callerInterleaved ? channels : 1) * sizeof(float));
            if (sounding) *sounding = done;
            return noErr;
        }
        if (flags & kAudioUnitRenderAction_OutputIsSilence) {
            if (atomic_fetch_add(&sourceSilences, 1) < 8)
                SGLog(@"audio pipeline: source returned silence at frame %llu, %u frames",
                      (unsigned long long)sourceTime, count);
            silentFrames += count;
            for (UInt32 b = 0; b < data->mNumberBuffers; b++)
                memset((float *)data->mBuffers[b].mData + done * (callerInterleaved ? channels : 1),
                       0, count * (callerInterleaved ? channels : 1) * sizeof(float));
            if (sounding) { *sounding = done; return noErr; }
        } else {
            endSilentRun(sourceTime);
            if (!direct) for (UInt32 n = 0; n < count; n++) for (UInt32 c = 0; c < channels; c++) {
                if (callerInterleaved) ((float *)data->mBuffers[0].mData)[(done + n) * channels + c] = scratch[c * 1024 + n];
                else ((float *)data->mBuffers[c].mData)[done + n] = scratch[n * channels + c];
            }
        }
        done += count;
    }
    if (sounding) *sounding = frames;
    return noErr;
}

static OSStatus feed(void *context, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                     UInt32 bus, UInt32 frames, AudioBufferList *data) {
    bool entered = enterRender();
    if (!entered || (AudioUnit)context != atomic_load(&outputUnit) || !SGAudioPipelineTapped()) {
        if (entered) leaveRender();
        if (data) for (UInt32 b = 0; b < data->mNumberBuffers; b++)
            if (data->mBuffers[b].mData) memset(data->mBuffers[b].mData, 0, data->mBuffers[b].mDataByteSize);
        if (flags) *flags |= kAudioUnitRenderAction_OutputIsSilence;
        return noErr;
    }
    SGAudioPullProcessor processor = atomic_load(&pullProcessor);
    OSStatus status = noErr;
    pulling = true;
    if (!processor || !processor(frames, data, &status)) status = SGAudioPipelinePull(frames, data, time);
    pulling = false;
    if (status != noErr) {
        // A failed render plays silence for this slice instead of failing Spotify's output callback, which
        // would stop the sound for seconds and pause the player (issue #25). The next slice tries again.
        if (data) for (UInt32 b = 0; b < data->mNumberBuffers; b++)
            if (data->mBuffers[b].mData) memset(data->mBuffers[b].mData, 0, data->mBuffers[b].mDataByteSize);
        if (flags) *flags |= kAudioUnitRenderAction_OutputIsSilence;
        static atomic_uint logged;
        if (atomic_fetch_add(&logged, 1) < 8)
            SGLog(@"audio pipeline: output slice played silence after error %d, %u frames", (int)status, frames);
        status = noErr;
    }
    leaveRender();
    return status;
}

static OSStatus rendered(void *context, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time,
                         UInt32 bus, UInt32 frames, AudioBufferList *data) {
    if ((AudioUnit)context != atomic_load(&outputUnit) || !flags || !data || !frames || bus != 0 ||
        !(*flags & kAudioUnitRenderAction_PostRender) || (*flags & kAudioUnitRenderAction_PostRenderError) || !enterRender()) return noErr;
    if ((AudioUnit)context == atomic_load(&outputUnit)) for (unsigned i = 0; i < SGAudioStageCount; i++) {
        const SGAudioProcessor *processor = atomic_load_explicit(&processors[i], memory_order_acquire);
        if (processor && processor->output) processor->output(context, flags, time, bus, frames, data);
    }
    leaveRender();
    return noErr;
}

static void prepare(AudioUnit unit) {
    for (unsigned i = 0; i < SGAudioStageCount; i++) {
        const SGAudioProcessor *processor = atomic_load(&processors[i]);
        if (processor && processor->prepare) processor->prepare(unit);
    }
}
static void refreshSource(AudioUnit unit) {
    AudioUnit source = atomic_load(&sourceUnit);
    if (!source) return;
    UInt32 bus = atomic_load(&sourceBus), size = sizeof(AudioStreamBasicDescription);
    AudioStreamBasicDescription input = {0}, output = {0};
    OSStatus a = AudioUnitGetProperty(source, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, bus, &input, &size);
    size = sizeof output;
    OSStatus b = AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &output, &size);
    BOOL interleaved = input.mFormatID == kAudioFormatLinearPCM && !(input.mFormatFlags & kAudioFormatFlagIsNonInterleaved);
    UInt32 lanes = interleaved ? input.mChannelsPerFrame : 1;
    BOOL supported = a == noErr && b == noErr && input.mFormatID == kAudioFormatLinearPCM &&
        input.mFormatID == output.mFormatID && input.mSampleRate > 0 && input.mSampleRate == output.mSampleRate &&
        input.mFormatFlags == output.mFormatFlags && input.mBitsPerChannel == 32 && output.mBitsPerChannel == 32 &&
        (input.mFormatFlags & kAudioFormatFlagIsFloat) &&
        input.mChannelsPerFrame >= 1 && input.mChannelsPerFrame <= 2 && input.mChannelsPerFrame == output.mChannelsPerFrame &&
        input.mBytesPerFrame == sizeof(float) * lanes && output.mBytesPerFrame == sizeof(float) * lanes;
    if (!supported) {
        replaceSourceProcessor(NULL, NULL);
        atomic_store(&sourceUnit, NULL);
        AURenderCallbackStruct none = {0};
        AudioUnitConnection original = {source, bus, 0};
        originalSet(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &none, sizeof none);
        originalSet(unit, kAudioUnitProperty_MakeConnection, kAudioUnitScope_Input, 0, &original, sizeof original);
        return;
    }
    sourceChannels = input.mChannelsPerFrame;
    sourceInterleaved = interleaved;
    if (!sourceRateSupported(input.mSampleRate) || input.mChannelsPerFrame != 2) replaceSourceProcessor(NULL, NULL);
    UInt32 limit = 1024;
    size = sizeof limit;
    if (AudioUnitGetProperty(source, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &limit, &size) != noErr || !limit)
        limit = 1024;
    atomic_store(&maximumFrames, limit);
}
static void formatChanged(void *context, AudioUnit unit, AudioUnitPropertyID property, AudioUnitScope scope, AudioUnitElement element) {
    if (inRender) return; // refresh again before the next output start; never wait on our own callback
    beginChange();
    if (unit == atomic_load(&outputUnit) && property == kAudioUnitProperty_StreamFormat && element == 0) {
        replaceSourceProcessor(NULL, NULL); // old generation cannot cross a route/format change
        refreshSource(unit);
        prepare(unit);
    }
    endChange();
}
static OSStatus start(AudioUnit unit) {
    if (inRender) return kAudioUnitErr_CannotDoInCurrentContext;
    beginChange();
    if (remoteIO(unit)) {
        // A new RemoteIO can be driven by Spotify's own callback without MakeConnection.
        if (unit != atomic_load(&outputUnit)) {
            replaceSourceProcessor(NULL, NULL);
            atomic_store(&sourceUnit, NULL);
            sourceTime = 0;
        }
        atomic_store(&outputUnit, unit);
        refreshSource(unit);
        AudioUnitRemoveRenderNotify(unit, rendered, unit);
        AudioUnitRemovePropertyListenerWithUserData(unit, kAudioUnitProperty_StreamFormat, formatChanged, NULL);
        AudioUnitAddPropertyListener(unit, kAudioUnitProperty_StreamFormat, formatChanged, NULL);
        prepare(unit);
        OSStatus status = AudioUnitAddRenderNotify(unit, rendered, unit);
        if (status != noErr) SGLog(@"audio pipeline: cannot attach output processor (%d)", (int)status);
    }
    OSStatus status = originalStart(unit);
    endChange();
    return status;
}

static OSStatus setPropertyWhileStopped(AudioUnit unit, AudioUnitPropertyID property, AudioUnitScope scope, AudioUnitElement element,
                            const void *data, UInt32 size) {
    if (unit == atomic_load(&outputUnit) && property == kAudioUnitProperty_SetRenderCallback &&
        scope == kAudioUnitScope_Input && element == 0) {
        replaceSourceProcessor(NULL, NULL);
        atomic_store(&sourceUnit, NULL);
    }
    if (unit == atomic_load(&sourceUnit) && property == kAudioUnitProperty_MaximumFramesPerSlice && data && size >= sizeof(UInt32)) {
        UInt32 count = *(const UInt32 *)data;
        if (count) atomic_store(&maximumFrames, count);
    }
    if (property != kAudioUnitProperty_MakeConnection || scope != kAudioUnitScope_Input || element != 0 ||
        !data || size < sizeof(AudioUnitConnection) || !remoteIO(unit))
        return originalSet(unit, property, scope, element, data, size);
    replaceSourceProcessor(NULL, NULL);
    const AudioUnitConnection *connection = data;
    if (!connection->sourceAudioUnit) {
        if (unit == atomic_load(&outputUnit)) atomic_store(&sourceUnit, NULL);
        AURenderCallbackStruct none = {0};
        originalSet(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &none, sizeof none);
        return originalSet(unit, property, scope, element, data, size);
    }
    // Unsupported formats keep Spotify's original connection. Output-domain pitch still works.
    AudioStreamBasicDescription format = {0};
    UInt32 formatSize = sizeof format;
    OSStatus read = AudioUnitGetProperty(connection->sourceAudioUnit, kAudioUnitProperty_StreamFormat,
        kAudioUnitScope_Output, connection->sourceOutputNumber, &format, &formatSize);
    UInt32 lanes = (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) ? 1 : format.mChannelsPerFrame;
    if (!originalDispose || read != noErr || format.mFormatID != kAudioFormatLinearPCM || format.mSampleRate <= 0 ||
        !(format.mFormatFlags & kAudioFormatFlagIsFloat) ||
        format.mBitsPerChannel != 32 || format.mBytesPerFrame != sizeof(float) * lanes || format.mChannelsPerFrame < 1 || format.mChannelsPerFrame > 2) {
        atomic_store(&sourceUnit, NULL);
        AURenderCallbackStruct none = {0};
        originalSet(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &none, sizeof none);
        return originalSet(unit, property, scope, element, data, size);
    }
    sourceTime = 0;
    sourceChannels = format.mChannelsPerFrame;
    sourceInterleaved = !(format.mFormatFlags & kAudioFormatFlagIsNonInterleaved);
    UInt32 limit = 1024, limitSize = sizeof limit;
    if (AudioUnitGetProperty(connection->sourceAudioUnit, kAudioUnitProperty_MaximumFramesPerSlice,
            kAudioUnitScope_Global, 0, &limit, &limitSize) != noErr || !limit) limit = 1024;
    atomic_store(&maximumFrames, limit);
    atomic_store(&sourceBus, connection->sourceOutputNumber);
    atomic_store(&outputUnit, unit);
    atomic_store(&sourceUnit, connection->sourceAudioUnit);
    AURenderCallbackStruct callback = {feed, unit};
    OSStatus status = originalSet(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &callback, sizeof callback);
    if (status == noErr) return noErr;
    atomic_store(&sourceUnit, NULL);
    AURenderCallbackStruct none = {0};
    originalSet(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &none, sizeof none);
    return originalSet(unit, property, scope, element, data, size);
}

static OSStatus setProperty(AudioUnit unit, AudioUnitPropertyID property, AudioUnitScope scope, AudioUnitElement element,
                            const void *data, UInt32 size) {
    if (inRender) return kAudioUnitErr_CannotDoInCurrentContext;
    beginChange();
    OSStatus status = setPropertyWhileStopped(unit, property, scope, element, data, size);
    if (!status && property == kAudioUnitProperty_SetRenderCallback && scope == kAudioUnitScope_Input &&
        element == 0 && data && size >= sizeof(AURenderCallbackStruct)) {
        AURenderCallbackStruct callback = *(const AURenderCallbackStruct *)data;
        bool supported = SGAudioSourceQueueSupported(callback);
        bool probeRequired = SGAudioSourceQueueProbeRequired(callback);
        if (unit == atomic_load(&sourceUnit)) replaceSourceProcessor(NULL, NULL);
        unsigned slot = 8;
        for (unsigned i = 0; i < 8; i++) if (sourceCallbacks[i].unit == unit) { slot = i; break; }
        if ((supported || probeRequired) && slot == 8)
            for (unsigned i = 0; i < 8; i++) if (!sourceCallbacks[i].unit) { slot = i; break; }
        if (slot != 8) {
            sourceCallbacks[slot].callback = callback;
            sourceCallbacks[slot].unit = supported || probeRequired ? unit : NULL;
        }
    }
    endChange();
    return status;
}

static OSStatus dispose(AudioComponentInstance unit) {
    if (inRender) return kAudioUnitErr_CannotDoInCurrentContext;
    beginChange();
    for (unsigned i = 0; i < 8; i++) if (sourceCallbacks[i].unit == unit) memset(&sourceCallbacks[i], 0, sizeof sourceCallbacks[i]);
    if (unit == atomic_load(&outputUnit)) {
        replaceSourceProcessor(NULL, NULL);
        AudioUnitRemoveRenderNotify(unit, rendered, unit);
        AudioUnitRemovePropertyListenerWithUserData(unit, kAudioUnitProperty_StreamFormat, formatChanged, NULL);
        atomic_store(&outputUnit, NULL);
        atomic_store(&sourceUnit, NULL);
    } else if (unit == atomic_load(&sourceUnit)) {
        replaceSourceProcessor(NULL, NULL);
        atomic_store(&sourceUnit, NULL);
    }
    OSStatus status = originalDispose(unit);
    endChange();
    return status;
}

static void install(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGAudioSourceQueueInitialize();
        if (!SGRebindImport("AudioOutputUnitStart", start, (void **)&originalStart) || !originalStart) {
            originalStart = NULL;
            SGLog(@"audio pipeline: Spotify output import unavailable");
            return;
        }
        atomic_store(&available, true);
        if (!SGRebindImport("AudioComponentInstanceDispose", dispose, (void **)&originalDispose)) originalDispose = NULL;
        if (!SGRebindImport("AudioUnitSetProperty", setProperty, (void **)&originalSet) || !originalSet) {
            originalSet = NULL;
            SGLog(@"audio pipeline: mixer import unavailable; output processing only");
        }
    });
}
bool SGAudioPipelineRegister(SGAudioStage stage, const SGAudioProcessor *processor) {
    if (stage >= SGAudioStageCount || stage < 0 || !processor) return false;
    atomic_store(&processors[stage], processor);
    install();
    return SGAudioPipelineAvailable();
}
