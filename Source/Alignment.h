#import "Passage.h"
// Use left-display points as the common coordinate system. Only the right
// display needs an affine transform; user settings never move macOS windows
// belonging to other applications.
typedef struct {
    int side;
    double edge, center, offset, ratio;
} Alignment;
static NSPoint mapPoint(Alignment a, NSPoint p, BOOL toScreen) {
    if (toScreen)
        return NSMakePoint(a.edge + (p.x - a.edge) * a.ratio,
                           a.center + a.offset + (p.y - a.center) * a.ratio);
    return NSMakePoint(a.edge + (p.x - a.edge) / a.ratio,
                       a.center + (p.y - a.center - a.offset) / a.ratio);
}
static NSRect mapBox(Alignment a, NSRect r, BOOL toScreen) {
    NSPoint origin = mapPoint(a, r.origin, toScreen);
    double factor = toScreen ? a.ratio : 1 / a.ratio;
    return NSMakeRect(origin.x, origin.y, r.size.width * factor, r.size.height * factor);
}
static BOOL sideBySide(Display *screens, int count, Passage *link) {
    return count == 2 && linkScreens(screens[0], screens[1], link) && !link->vertical &&
           link->hi - link->lo >= 240;
}
