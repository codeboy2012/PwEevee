// SGDSPEffects.h says what this is: the gain each side of the output takes, so a pair of headphones that plays
// louder on one side can be evened out, and the car or the speaker is not touched (AudioEffects' switch).
//
// Equal-gain, not equal-power: at the middle both sides are untouched, which is what the effect off has to sound
// like, and a lean takes the far side down rather than lifting the near one, so nothing clips that did not before.
#import "SGDSPEffects.h"
#import <stdlib.h>

struct SGDSPBalance {
    float left, right;
};

SGDSPBalance *SGDSPBalanceCreate(void) {
    SGDSPBalance *balance = calloc(1, sizeof *balance);
    if (balance) {
        balance->left = 1;
        balance->right = 1;
    }
    return balance;
}

// pan: -1 hard left, 0 the middle, 1 hard right.
void SGDSPBalanceSet(SGDSPBalance *balance, double pan) {
    if (!balance) return;
    if (pan < -1) pan = -1;
    if (pan > 1) pan = 1;
    balance->left = (float)(pan > 0 ? 1 - pan : 1);
    balance->right = (float)(pan < 0 ? 1 + pan : 1);
}

void SGDSPBalanceRun(void *state, float *left, float *right, uint32_t frames) {
    SGDSPBalance *balance = state;
    for (uint32_t i = 0; i < frames; i++) {
        left[i] *= balance->left;
        right[i] *= balance->right;
    }
}
