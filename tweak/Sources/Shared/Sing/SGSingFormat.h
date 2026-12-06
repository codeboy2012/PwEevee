#pragma once

#import <AudioToolbox/AudioToolbox.h>
#include <stdbool.h>

enum {
    SGSingSampleRate = 44100,                          // Spotify's decoded source, stereo float
    SGSingWindowFrames = 88200,                        // two seconds, one run of the model
    SGSingHopFrames = SGSingWindowFrames * 3 / 4,      // 66150: a window every 1.5 s, half a second overlapping
    SGSingReserveFrames = SGSingSampleRate * 120 / 1000,
    SGSingTimelineFrames = SGSingSampleRate * 8,       // eight seconds of original kept for the worker
};

// The separator, timeline, reverb and clock all use SGSingSampleRate; SGSingAudio converts a 48 kHz
// route to and from it. Accept either stereo layout, and never let a 48 kHz route reach the model as
// if it were 44.1 kHz.
static inline bool SGSingSourceFormatSupported(AudioStreamBasicDescription format) {
    bool interleaved = !(format.mFormatFlags & kAudioFormatFlagIsNonInterleaved);
    return (format.mSampleRate == SGSingSampleRate || format.mSampleRate == 48000) && format.mChannelsPerFrame == 2
        && format.mFormatID == kAudioFormatLinearPCM && format.mBitsPerChannel == 32
        && (format.mFormatFlags & kAudioFormatFlagIsFloat)
        && format.mBytesPerFrame == sizeof(float) * (interleaved ? 2 : 1);
}
