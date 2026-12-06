#import <Foundation/Foundation.h>
// The bridge logs through SGLog in the app; the harness has no log file to write, so it discards them.
#define SGLog(fmt, ...) do { (void)(fmt); } while (0)
