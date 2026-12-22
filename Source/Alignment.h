#import "Passage.h"

// A transform is local to a single crossing. Its reference is the left
// display for a horizontal trip, or the upper display for a vertical trip.
typedef struct {
    int side;
    double edge, center, offset, ratio;
    bool vertical;
} Alignment;
static NSPoint mapPoint(Alignment a, NSPoint p, BOOL toScreen) {
    double normal = a.vertical ? p.y : p.x;
    double along = a.vertical ? p.x : p.y;
    double scale = toScreen ? a.ratio : 1 / a.ratio;
    normal = a.edge + (normal - a.edge) * scale;
    along = a.center + (along - a.center) * scale + (toScreen ? a.offset : -a.offset * scale);
    return a.vertical ? NSMakePoint(along, normal) : NSMakePoint(normal, along);
}
static NSRect mapBox(Alignment a, NSRect r, BOOL toScreen) {
    NSPoint origin = mapPoint(a, r.origin, toScreen);
    double factor = toScreen ? a.ratio : 1 / a.ratio;
    return NSMakeRect(origin.x, origin.y, r.size.width * factor, r.size.height * factor);
}
