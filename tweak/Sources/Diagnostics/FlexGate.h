// FLEX ships in every build scripts/pipeline.sh makes, and is off until Settings › Advanced › Developer tools
// says otherwise: no inspector, no network log, no phone driver, no probes until it is asked for.
#import <Foundation/Foundation.h>

#define SGKeyDeveloperTools @"spotifyglass.developerTools"

BOOL SGFlexPresent(void);   // the FLEX dylib is in this build
BOOL SGFlexEnabled(void);   // present and switched on; what every probe asks
void SGFlexApplyGate(void); // block or release FLEX to match the switch; safe to call any time
void SGFlexOpen(void);      // bring the inspector up, when the switch is on
