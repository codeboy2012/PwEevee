#include "SGSingAudio.h"
#include "Shared/Audio/SGAudioPipeline.h"
#include "Core/SGLog.h"
#include <stdlib.h>
#include <stdatomic.h>
#include <string.h>
#include <math.h>

// Clock markers waiting for the render side: a track boundary the source crossed, one per song.
enum { kMarkers = 4, kSourceFifoFrames = 8192, kOutputFifoFrames = 8192, kSourcePullFrames = 1024 };
static _Atomic uint64_t epoch = 1, clockEpoch, clockTrack, clockBits, clockSequence;
static atomic_bool loggedMissingSource, loggedUnsupportedFormat, loggedMixerReadAhead, loggedAttachRace;
static uint64_t bitsOf(double value) { uint64_t bits; memcpy(&bits, &value, sizeof bits); return bits; }
static double valueOf(uint64_t bits) { double value; memcpy(&value, &bits, sizeof value); return value; }
struct SGSingAudio {
    uint64_t epoch, track, origin;
    double position;
    _Atomic uint64_t latencyBits;
    _Atomic uint64_t expectedTrack, prefetchedTrack, prefetchedFrame;
    uint64_t lastBoundary;
    bool verifiedReadAhead;
    // Main produces clock markers, render consumes them when their PCM becomes audible.
    struct { uint64_t track, frame; } markers[kMarkers];
    atomic_uint markerHead, markerTail;
    SGSingStream *stream;
    const AudioTimeStamp *time; // borrowed only within the current render call
    bool interleaved;
    // The model, timeline and clock stay at 44.1 kHz. A 48 kHz route (the default on many iPhones
    // and most Bluetooth/AirPlay outputs) is converted on both sides instead of being rejected.
    double sourceStep, outputStep; // source frames per 44.1 frame, and the reverse
    bool resampled;
    // Source pull FIFO, planar floats, resampled to 44.1 for the model.
    float sourceFifo[2][kSourceFifoFrames];
    uint32_t sourceFrames;
    double sourcePosition;
    float pullPlanar[2][kSourcePullFrames];
    float pullInterleaved[2 * kSourcePullFrames];
    // 44.1 output FIFO, interleaved, resampled to the route's rate.
    float outputFifo[2 * kOutputFifoFrames];
    uint32_t outputFrames;
    double outputPosition;
    float planar[2][SGSingStreamMaximumRenderFrames];
    float sourceInterleaved[2 * SGSingStreamMaximumRenderFrames];
    float mixed[2 * SGSingStreamMaximumRenderFrames];
    float converted[2 * SGSingStreamMaximumRenderFrames];
};

static float tapAt(const float *samples, uint32_t count, int64_t index) {
    if (index < 0) index = 0;
    if (index >= count) index = count ? count - 1 : 0;
    return count ? samples[index] : 0;
}

// Catmull-Rom through the four samples around `position`; enough for the 44.1 <-> 48 conversion and
// cheap enough for the render callback. Downsampling is only 48 -> 44.1, so the missing low-pass is
// well above the audible band of the separation model.
static float cubicAt(const float *samples, uint32_t count, double position) {
    uint32_t index = (uint32_t)position;
    float t = (float)(position - index);
    float p0 = tapAt(samples, count, (int64_t)index - 1);
    float p1 = tapAt(samples, count, index);
    float p2 = tapAt(samples, count, (int64_t)index + 1);
    float p3 = tapAt(samples, count, (int64_t)index + 2);
    return p1 + 0.5f * t * (p2 - p0 + t * (2 * p0 - 5 * p1 + 4 * p2 - p3 + t * (3 * (p1 - p2) + p3 - p0)));
}

static float cubicInterleaved(const float *samples, uint32_t count, double position, unsigned channel) {
    uint32_t index = (uint32_t)position;
    float t = (float)(position - index);
    uint32_t a = index ? index - 1 : 0;
    uint32_t b = index;
    uint32_t c = index + 1 < count ? index + 1 : (count ? count - 1 : 0);
    uint32_t d = index + 2 < count ? index + 2 : c;
    float p0 = count ? samples[a * 2 + channel] : 0;
    float p1 = count ? samples[b * 2 + channel] : 0;
    float p2 = count ? samples[c * 2 + channel] : 0;
    float p3 = count ? samples[d * 2 + channel] : 0;
    return p1 + 0.5f * t * (p2 - p0 + t * (2 * p0 - 5 * p1 + 4 * p2 - p3 + t * (3 * (p1 - p2) + p3 - p0)));
}

static void compactSource(SGSingAudio *a) {
    uint32_t drop = (uint32_t)floor(a->sourcePosition);
    if (!drop || drop >= a->sourceFrames) return;
    uint32_t keep = a->sourceFrames - drop;
    for (unsigned c = 0; c < 2; c++)
        memmove(a->sourceFifo[c], a->sourceFifo[c] + drop, (size_t)keep * sizeof(float));
    a->sourceFrames = keep;
    a->sourcePosition -= drop;
}

// Spotify's source and output use the same rate (SGAudioPipeline keeps the graph that way), so a 48 kHz
// route needs the source pulled at 48 and handed to the timeline at 44.1.
static int32_t pullAt44(void *context, uint32_t frames, float *stereo, uint32_t *sounding) {
    SGSingAudio *a = context;
    if (!a->resampled) {
        struct { AudioBufferList list; AudioBuffer more; } data;
        data.list.mNumberBuffers = a->interleaved ? 1 : 2;
        if (a->interleaved) data.list.mBuffers[0] = (AudioBuffer){2, frames * 2 * sizeof(float), a->sourceInterleaved};
        else for (unsigned c = 0; c < 2; c++)
            data.list.mBuffers[c] = (AudioBuffer){1, frames * sizeof(float), a->planar[c]};
        OSStatus error = SGAudioPipelinePullOriginalAvailable(frames, &data.list, a->time, sounding);
        if (!error) for (uint32_t n = 0; n < frames; n++)
            for (unsigned c = 0; c < 2; c++)
                stereo[n * 2 + c] = a->interleaved ? a->sourceInterleaved[n * 2 + c] : a->planar[c][n];
        return error;
    }
    compactSource(a);
    double needed = a->sourcePosition + (frames ? (frames - 1) * a->sourceStep : 0) + 2;
    while (a->sourceFrames + 2 < needed) {
        uint32_t want = (uint32_t)ceil(needed - a->sourceFrames) + 1;
        if (want > kSourcePullFrames) want = kSourcePullFrames;
        struct { AudioBufferList list; AudioBuffer more; } data;
        data.list.mNumberBuffers = a->interleaved ? 1 : 2;
        if (a->interleaved) data.list.mBuffers[0] = (AudioBuffer){2, want * 2 * sizeof(float), a->pullInterleaved};
        else for (unsigned c = 0; c < 2; c++)
            data.list.mBuffers[c] = (AudioBuffer){1, want * sizeof(float), a->pullPlanar[c]};
        UInt32 got = 0;
        OSStatus error = SGAudioPipelinePullOriginalAvailable(want, &data.list, a->time, &got);
        if (error) return error;
        if (!got) break;
        if (a->sourceFrames + got > kSourceFifoFrames) got = kSourceFifoFrames - a->sourceFrames;
        for (uint32_t n = 0; n < got; n++)
            for (unsigned c = 0; c < 2; c++)
                a->sourceFifo[c][a->sourceFrames + n] = a->interleaved
                    ? a->pullInterleaved[n * 2 + c] : a->pullPlanar[c][n];
        a->sourceFrames += got;
        if (got < want) break;
    }
    uint32_t produced = 0;
    while (produced < frames) {
        uint32_t index = (uint32_t)a->sourcePosition;
        if (index + 1 >= a->sourceFrames) break;
        for (unsigned c = 0; c < 2; c++)
            stereo[produced * 2 + c] = cubicAt(a->sourceFifo[c], a->sourceFrames, a->sourcePosition);
        a->sourcePosition += a->sourceStep;
        produced++;
    }
    if (sounding) *sounding = produced;
    return noErr;
}

static SGAudioSourcePrefix availableAt44(SGSingAudio *a, UInt32 maximum44, bool continuous) {
    if (!a->resampled) return SGAudioPipelineSourcePrefix(maximum44, continuous);
    UInt32 maximumSource = (UInt32)ceil(maximum44 * a->sourceStep) + 2;
    SGAudioSourcePrefix prefix = SGAudioPipelineSourcePrefix(maximumSource, continuous);
    if (prefix.frames != UINT32_MAX) prefix.frames = (UInt32)floor(prefix.frames / a->sourceStep);
    if (prefix.boundary != UINT32_MAX) prefix.boundary = (UInt32)floor(prefix.boundary / a->sourceStep);
    return prefix;
}

// Render the 44.1 kHz timeline in chunks the stream accepts. `pcm` is interleaved stereo.
static OSStatus render44(SGSingAudio *a, UInt32 frames, float *pcm) {
    for (UInt32 done = 0; done < frames;) {
        UInt32 count = MIN(frames - done, SGSingStreamMaximumRenderFrames);
        uint64_t captured = SGSingStreamCaptured(a->stream);
        uint64_t expected = atomic_load(&a->expectedTrack), prefetched = atomic_load(&a->prefetchedTrack);
        bool continuous = expected && (!prefetched || captured <= atomic_load(&a->prefetchedFrame));
        SGAudioSourcePrefix prefix = a->verifiedReadAhead
            ? availableAt44(a, count * 2 + SGSingReserveFrames, continuous)
            : (SGAudioSourcePrefix){SGSingStreamReadUntilSilence, UINT32_MAX};
        if (prefix.boundary != UINT32_MAX && captured + prefix.boundary != a->lastBoundary && !prefetched) {
            a->lastBoundary = captured + prefix.boundary;
            atomic_store(&a->prefetchedFrame, a->lastBoundary);
            atomic_store(&a->prefetchedTrack, expected);
        }
        OSStatus error = SGSingStreamRender(a->stream, count, pcm + done * 2, pullAt44, a, prefix.frames);
        if (error) return error;
        done += count;
    }
    return noErr;
}

static OSStatus processResampled(SGSingAudio *a, UInt32 frames, AudioBufferList *data, bool outputInterleaved) {
    double needed = a->outputPosition + (frames ? (frames - 1) * a->outputStep : 0) + 2;
    if (needed > kOutputFifoFrames - 2) return kAudio_ParamError;
    while (a->outputFrames < needed) {
        UInt32 want = (UInt32)ceil(needed - a->outputFrames);
        if (want > SGSingStreamMaximumRenderFrames) want = SGSingStreamMaximumRenderFrames;
        OSStatus error = render44(a, want, a->converted);
        if (error) return error;
        memcpy(a->outputFifo + a->outputFrames * 2, a->converted, (size_t)want * 2 * sizeof(float));
        a->outputFrames += want;
    }
    for (UInt32 n = 0; n < frames; n++) {
        for (unsigned c = 0; c < 2; c++) {
            float sample = cubicInterleaved(a->outputFifo, a->outputFrames, a->outputPosition, c);
            if (outputInterleaved) ((float *)data->mBuffers[0].mData)[n * 2 + c] = sample;
            else ((float *)data->mBuffers[c].mData)[n] = sample;
        }
        a->outputPosition += a->outputStep;
    }
    UInt32 drop = (UInt32)floor(a->outputPosition);
    if (drop && drop < a->outputFrames) {
        UInt32 keep = a->outputFrames - drop;
        memmove(a->outputFifo, a->outputFifo + drop * 2, (size_t)keep * 2 * sizeof(float));
        a->outputFrames = keep;
        a->outputPosition -= drop;
    }
    return noErr;
}

static OSStatus process(void *context, UInt32 frames, AudioBufferList *data, const AudioTimeStamp *time) {
    SGSingAudio *a = context;
    bool outputInterleaved = data && data->mNumberBuffers == 1 && data->mBuffers[0].mNumberChannels == 2;
    if (!data || (outputInterleaved ? data->mBuffers[0].mDataByteSize < frames * 2 * sizeof(float)
                                    : data->mNumberBuffers != 2) || frames > UINT32_MAX / sizeof(float))
        return kAudio_ParamError;
    if (!outputInterleaved) for (unsigned c = 0; c < 2; c++)
        if (!data->mBuffers[c].mData || data->mBuffers[c].mNumberChannels != 1 || data->mBuffers[c].mDataByteSize < frames * sizeof(float))
            return kAudio_ParamError;
    if (outputInterleaved && !data->mBuffers[0].mData) return kAudio_ParamError;
    if (a->epoch != atomic_load(&epoch)) {
        return SGAudioPipelinePullOriginal(frames, data, time);
    }
    a->time = time;
    if (a->resampled) {
        OSStatus error = processResampled(a, frames, data, outputInterleaved);
        if (error) return error;
    } else {
        OSStatus error = render44(a, frames, a->mixed);
        if (error) return error;
        if (outputInterleaved) {
            for (uint32_t n = 0; n < frames; n++)
                for (unsigned c = 0; c < 2; c++) ((float *)data->mBuffers[0].mData)[n * 2 + c] = a->mixed[n * 2 + c];
        } else {
            for (uint32_t n = 0; n < frames; n++)
                for (unsigned c = 0; c < 2; c++) ((float *)data->mBuffers[c].mData)[n] = a->mixed[n * 2 + c];
        }
    }
    if (a->epoch != atomic_load(&epoch)) {
        if (outputInterleaved) memset(data->mBuffers[0].mData, 0, frames * 2 * sizeof(float));
        else for (unsigned c = 0; c < 2; c++) memset(data->mBuffers[c].mData, 0, frames * sizeof(float));
    } else if (a->track) {
        unsigned tail = atomic_load_explicit(&a->markerTail, memory_order_relaxed);
        unsigned head = atomic_load_explicit(&a->markerHead, memory_order_acquire);
        uint64_t presented = SGSingStreamPresented(a->stream);
        for (unsigned n = 0; tail != head && n < kMarkers; n++) {
            if (presented < a->markers[tail % kMarkers].frame) break;
            a->track = a->markers[tail % kMarkers].track;
            a->origin = a->markers[tail % kMarkers].frame;
            a->position = 0;
            atomic_store_explicit(&a->markerTail, ++tail, memory_order_release);
        }
        double position = a->position + (SGSingStreamPresented(a->stream) - a->origin) / (double)SGSingSampleRate;
        position = fmax(a->position, position - valueOf(atomic_load(&a->latencyBits)));
        atomic_fetch_add(&clockSequence, 1);
        atomic_store(&clockBits, bitsOf(position));
        atomic_store(&clockTrack, a->track);
        atomic_store(&clockEpoch, a->epoch);
        atomic_fetch_add(&clockSequence, 1);
    }
    return noErr;
}
SGSingAudio *SGSingAudioCreate(SGAudioStamp origin, uint32_t window, uint32_t hop, float level) {
    SGSingAudio *a = calloc(1, sizeof *a);
    if (!a) return NULL;
    a->epoch = atomic_fetch_add(&epoch, 1) + 1; a->origin = origin.sourceFrame;
    a->lastBoundary = UINT64_MAX;
    a->stream = SGSingStreamCreate(origin, window, hop, level);
    if (!a->stream) { free(a); return NULL; }
    return a;
}
SGSingStream *SGSingAudioStream(SGSingAudio *a) { return a ? a->stream : NULL; }
bool SGSingAudioAttach(SGSingAudio *a) {
    AudioStreamBasicDescription format = {0};
    if (!a || a->epoch != atomic_load(&epoch)) return false;
    if (!SGAudioPipelineSourceFormat(&format)) {
        if (!atomic_exchange(&loggedMissingSource, true)) SGLog(@"Sing: Spotify's source audio unit is not connected yet");
        return false;
    }
    bool interleaved = !(format.mFormatFlags & kAudioFormatFlagIsNonInterleaved);
    if (!SGSingSourceFormatSupported(format)) {
        if (!atomic_exchange(&loggedUnsupportedFormat, true))
            SGLog(@"Sing: source format is %.0f Hz, %u channel(s), %u-bit, flags 0x%x",
                  format.mSampleRate, (unsigned)format.mChannelsPerFrame, (unsigned)format.mBitsPerChannel,
                  (unsigned)format.mFormatFlags);
        return false;
    }
    a->interleaved = interleaved;
    a->sourceStep = format.mSampleRate / (double)SGSingSampleRate;
    a->outputStep = (double)SGSingSampleRate / format.mSampleRate;
    a->resampled = format.mSampleRate != SGSingSampleRate;
    // A route change reattaches this audio object at a new rate; old FIFO samples and their fractional
    // positions belong to the old graph and must not cross it.
    a->sourceFrames = 0; a->sourcePosition = 0;
    a->outputFrames = 0; a->outputPosition = 0;
    a->verifiedReadAhead = SGAudioPipelineSourceCanReadAhead();
    if (!a->verifiedReadAhead && !atomic_exchange(&loggedMixerReadAhead, true))
        SGLog(@"Sing: using mixer silence to bound read-ahead on this Spotify audio source");
    if (!SGAudioPipelineSetSourceProcessor(process, a)) {
        if (!atomic_exchange(&loggedAttachRace, true)) SGLog(@"Sing: the source graph changed while attaching");
        return false;
    }
    if (a->resampled) SGLog(@"Sing: resampling %.0f Hz route around the 44.1 kHz engine", format.mSampleRate);
    return true;
}
void SGSingAudioDetach(SGSingAudio *a) {
    if (a && SGAudioPipelineClearSourceProcessor(a)) {
        uint64_t expected = a->epoch;
        atomic_compare_exchange_strong(&clockEpoch, &expected, 0);
    }
}
void SGSingAudioDestroy(SGSingAudio *a) {
    if (!a) return;
    SGSingStreamDestroy(a->stream); free(a);
}

void SGSingAudioInvalidate(void) { atomic_fetch_add(&epoch, 1); }
void SGSingAudioSetClock(SGSingAudio *a, double position, uint64_t track) {
    a->position = fmax(0, position); a->track = track;
}
void SGSingAudioExpectTrack(SGSingAudio *a, uint64_t track) {
    atomic_store(&a->expectedTrack, track);
}
bool SGSingAudioContinueTrack(SGSingAudio *a, uint64_t track) {
    if (!a || !track || a->epoch != atomic_load(&epoch) || track != atomic_load(&a->prefetchedTrack)) return false;
    uint64_t frame = atomic_load(&a->prefetchedFrame);
    if (SGSingStreamCaptured(a->stream) <= frame) return false;
    unsigned head = atomic_load_explicit(&a->markerHead, memory_order_relaxed);
    unsigned tail = atomic_load_explicit(&a->markerTail, memory_order_acquire);
    if (head - tail == kMarkers) return false;
    a->markers[head % kMarkers].track = track;
    a->markers[head % kMarkers].frame = frame;
    atomic_store_explicit(&a->markerHead, head + 1, memory_order_release);
    atomic_store(&a->expectedTrack, 0);
    atomic_store(&a->prefetchedTrack, 0);
    return true;
}
bool SGSingAudioAwaitingTrack(SGSingAudio *a, uint64_t track) {
    if (!a || a->epoch != atomic_load(&epoch)) return false;
    unsigned head = atomic_load_explicit(&a->markerHead, memory_order_acquire);
    unsigned tail = atomic_load_explicit(&a->markerTail, memory_order_acquire);
    // Main only reads the newest marker it owns; the render endpoint never writes its slot.
    return head != tail && a->markers[(head - 1) % kMarkers].track == track;
}
void SGSingAudioSetLatency(SGSingAudio *a, double seconds) {
    atomic_store(&a->latencyBits, bitsOf(isfinite(seconds) ? fmax(0, seconds) : 0));
}
bool SGSingAudioClock(uint64_t track, double *position) {
    uint64_t sequence = atomic_load(&clockSequence);
    if (sequence & 1) return false;
    uint64_t ticket = atomic_load(&clockEpoch);
    if (!ticket || ticket != atomic_load(&epoch) || track != atomic_load(&clockTrack)) return false;
    double value = valueOf(atomic_load(&clockBits));
    if (sequence != atomic_load(&clockSequence) || ticket != atomic_load(&clockEpoch) || ticket != atomic_load(&epoch)) return false;
    *position = value;
    return true;
}
