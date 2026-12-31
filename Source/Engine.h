#import <Cocoa/Cocoa.h>
#include "../Desktop/git_activity.hpp"
#import "AgentActivity.h"
#import "Glance.h"
int driftConfigureClaudeStatus(const char *config, const char *executable, int enabled);
#import "AgentStore.h"
#import "MarketArt.h"
#import "Reef.h"
#import "Whale.h"
#import "Steering.h"
#import "Ambient.h"
#import "LivingOcean.h"
#import "Course.h"
#import "Stroke.h"
#import "WorkArea.h"
#import "Encounters.h"
#import "School.h"
#import "FeedingStroke.h"
#import "Companion.h"
static double smooth(double t) {
    t = fmin(1, fmax(0, t));
    return t*t*(3-2*t);
}
#import "Alignment.h"
#import "Traffic.h"
#import "Gesture.h"
static double downloadAt(const Traffic *r, int i) { return r->down[i]; }
static double uploadAt(const Traffic *r, int i) { return r->up[i]; }
static double timeAt(const Traffic *r, int i) { return r->stamps[i]; }
