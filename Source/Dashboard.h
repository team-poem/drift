#import "Traffic.h"
static NSColor *inkRGB(unsigned rgb) {
    return [NSColor colorWithSRGBRed:(rgb >> 16) / 255.
                               green:(rgb >> 8 & 255) / 255.
                                blue:(rgb & 255) / 255.
                               alpha:1];
}
static void tile(NSRect rect, double radius, NSColor *color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius] fill];
}
static void caption(NSString *s, double x, double y, double size, double weight, NSColor *c,
                    BOOL trailing) {
    NSDictionary *atts = @{
        NSFontAttributeName : [NSFont monospacedDigitSystemFontOfSize:size weight:weight],
        NSForegroundColorAttributeName : c
    };
    [s drawAtPoint:NSMakePoint(trailing ? x - [s sizeWithAttributes:atts].width : x, y)
        withAttributes:atts];
}
static void plot(double *series, int n, NSRect r, double ceiling, NSColor *color) {
    if (n == 0)
        return;
    NSBezierPath *path = [NSBezierPath bezierPath];
    double left = n == 1 ? NSMaxX(r) : NSMinX(r);
    for (int i = 0; i < n; i++) {
        NSPoint q = NSMakePoint(left + i * r.size.width / MAX(1, n - 1),
                                NSMaxY(r) - r.size.height * fmin(1, series[i] / ceiling));
        if (!i)
            [path moveToPoint:q];
        else
            [path lineToPoint:q];
    }
    NSPoint lastPoint = path.currentPoint;
    NSBezierPath *area = [path copy];
    [area lineToPoint:NSMakePoint(NSMaxX(r), NSMaxY(r))];
    [area lineToPoint:NSMakePoint(left, NSMaxY(r))];
    [area closePath];
    [[color colorWithAlphaComponent:.12] setFill];
    [area fill];
    [color setStroke];
    path.lineWidth = 1.7;
    path.lineJoinStyle = NSLineJoinStyleRound;
    [path stroke];
    tile(NSMakeRect(lastPoint.x - 2.5, lastPoint.y - 2.5, 5, 5), 2.5, color);
}
@interface Dashboard : NSView {
  @public
    Trend *cpu;
    Traffic *net;
    NSImage *whaleIcon;
    NSString *species, *battery, *space;
    double used, total;
    BOOL resting;
    NSPoint cursor;
    NSTrackingArea *tracking;
}
@end
@implementation Dashboard
- (BOOL)isFlipped {
    return YES;
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (tracking)
        [self removeTrackingArea:tracking];
    tracking =
        [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                     options:NSTrackingInVisibleRect | NSTrackingActiveAlways |
                                             NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited
                                       owner:self
                                    userInfo:nil];
    [self addTrackingArea:tracking];
}
- (void)mouseMoved:(NSEvent *)e {
    cursor = [self convertPoint:e.locationInWindow fromView:nil];
    self.needsDisplay = YES;
}
- (void)mouseExited:(NSEvent *)e {
    cursor = NSZeroPoint;
    self.needsDisplay = YES;
}
- (int)hoverIndex:(NSRect)box count:(int)n {
    if (n < 2 || !NSPointInRect(cursor, box))
        return -1;
    return round((cursor.x - NSMinX(box)) * (n - 1) / box.size.width);
}
- (void)highlight:(NSRect)r index:(int)i count:(int)n value:(double)v color:(NSColor *)c {
    double x = NSMinX(r) + i * r.size.width / (n - 1);
    tile(NSMakeRect(x - .5, NSMinY(r), 1, r.size.height), 0, [c colorWithAlphaComponent:.6]);
    tile(NSMakeRect(x - 3.5, NSMaxY(r) - r.size.height * v - 3.5, 7, 7), 3.5, c);
}
- (void)drawRect:(NSRect)dirty {
    BOOL dark = [[self.effectiveAppearance
        bestMatchFromAppearancesWithNames:@[ NSAppearanceNameDarkAqua, NSAppearanceNameAqua ]]
        isEqual:NSAppearanceNameDarkAqua];
    NSColor *bg = inkRGB(dark ? 0x111d2b : 0xeef3f7), *card = inkRGB(dark ? 0x1d2c3e : 0xffffff),
            *text = inkRGB(dark ? 0xf5f9ff : 0x162d43), *sub = inkRGB(dark ? 0xacbfd2 : 0x52687e),
            *line = inkRGB(dark ? 0x334356 : 0xe4ebf0);
    NSColor *teal = inkRGB(dark ? 0x56e3cf : 0x008578), *blue = inkRGB(dark ? 0x79bdff : 0x246cce),
            *purple = inkRGB(dark ? 0xc8a4ff : 0x8553ce);
    [bg setFill];
    NSRectFill(self.bounds);
    NSGradient *g = [[NSGradient alloc] initWithStartingColor:inkRGB(0x10304e)
                                                  endingColor:inkRGB(0x257989)];
    [g drawInRect:NSMakeRect(0, 0, 360, 86) angle:8];
    for (int k = 0; k < 2; k++) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint:NSMakePoint(0, 86)];
        for (int x = 0; x <= 360; x += 3)
            [p lineToPoint:NSMakePoint(x, 65 + 9 * k + 8 * sin(x * .021 + k * 2))];
        [p lineToPoint:NSMakePoint(360, 86)];
        [p closePath];
        [[inkRGB(k ? 0x062a47 : 0x69eee2) colorWithAlphaComponent:.24] setFill];
        [p fill];
    }
    for (int j = 0; j < 7; j++) {
        double x = 172 + (j * 47) % 163, y = 10 + (j * 29) % 47, r = 2 + j % 4;
        [[[NSColor whiteColor] colorWithAlphaComponent:.36] setStroke];
        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x, y, r, r)] stroke];
    }
    caption(@"Drift", 19, 12, 22, NSFontWeightBold, NSColor.whiteColor, NO);
    caption([NSString stringWithFormat:@"%@  ·  %@", species,
                                       resting ? @"Menu bar only" : @"On screen"],
            20, 44, 12, NSFontWeightMedium, inkRGB(0xc2f5f2), NO);
    NSGraphicsContext.currentContext.imageInterpolation = NSImageInterpolationNone;
    [whaleIcon drawInRect:NSMakeRect(211, -2, 139, 75)
                 fromRect:NSZeroRect
                operation:NSCompositingOperationSourceOver
                 fraction:1
           respectFlipped:YES
                    hints:nil];
    tile(NSMakeRect(12, 76, 336, 170), 14, card);
    caption(@"CPU", 26, 90, 13, NSFontWeightSemibold, text, NO);
    double sum = 0, peak = 0;
    for (int i = 0; i < cpu->n; i++) {
        sum += cpu->samples[i];
        peak = fmax(peak, cpu->samples[i]);
    }
    if (cpu->n)
        caption([NSString
                    stringWithFormat:@"Avg %.0f%%   Peak %.0f%%", sum * 100 / cpu->n, peak * 100],
                71, 92, 11, NSFontWeightRegular, sub, NO);
    caption(cpu->n ? [NSString stringWithFormat:@"%.0f%%", 100 * cpu->samples[cpu->n - 1]] : @"–",
            334, 84, 21, NSFontWeightBold, text, YES);
    for (int i = 0; i < 3; i++)
        tile(NSMakeRect(26, 120 + 20 * i, 308, 1), 0, line);
    plot(cpu->samples, cpu->n, NSMakeRect(26, 119, 307, 41), 1, teal);
    caption([NSString stringWithFormat:@"%d samples", cpu->n], 26, 164, 10, NSFontWeightRegular, sub,
            NO);
    int idx = [self hoverIndex:NSMakeRect(26, 113, 307, 51) count:cpu->n];
    if (idx >= 0) {
        [self highlight:NSMakeRect(26, 119, 307, 41)
                  index:idx
                  count:cpu->n
                  value:cpu->samples[idx]
                  color:teal];
        caption([NSString stringWithFormat:@"%.0f s ago   %.0f%%", now() - cpu->stamps[idx],
                                           100 * cpu->samples[idx]],
                334, 164, 11, NSFontWeightSemibold, teal, YES);
    } else
        caption(@"Now", 334, 164, 10, NSFontWeightRegular, sub, YES);
    caption(@"Memory", 26, 188, 13, NSFontWeightSemibold, text, NO);
    caption(total ? [NSString stringWithFormat:@"~%.1f / %.0f GiB", used, total] : @"–", 334, 188,
            13, NSFontWeightMedium, text, YES);
    tile(NSMakeRect(26, 214, 308, 8), 4, line);
    if (total)
        tile(NSMakeRect(26, 214, 308 * fmin(1, used / total), 8), 4, blue);
    tile(NSMakeRect(12, 255, 336, 119), 14, card);
    caption(@"Network", 26, 266, 13, NSFontWeightSemibold, text, NO);
    int ni = [self hoverIndex:NSMakeRect(26, 327, 136, 41) count:net->n];
    if (ni < 0)
        ni = [self hoverIndex:NSMakeRect(196, 327, 136, 41) count:net->n];
    NSString *history =
        ni >= 0 ? [NSString stringWithFormat:@"%.0f s ago", now() - net->stamps[ni]] : nil;
    caption(history
                ?: net->failed   ? @"Unavailable"
               : net->count == 0 ? @"Offline"
               : !net->ready     ? @"Measuring"
                                 : @"Transfer rate",
            334, 267, 11, NSFontWeightRegular, sub, YES);
    double ceiling = 1024;
    for (int i = 0; i < net->n; i++)
        ceiling = fmax(ceiling, fmax(net->down[i], net->up[i]));
    tile(NSMakeRect(180, 294, 1, 66), 0, line);
    for (int j = 0; j < 2; j++) {
        double x = j ? 196 : 26;
        double *values = j ? net->up : net->down;
        NSColor *tint = j ? purple : blue;
        caption(j ? @"↑  Upload" : @"↓  Download", x, 291, 11, NSFontWeightSemibold, tint, NO);
        caption(net->ready ? rateText(values[ni >= 0 ? ni : net->n - 1]) : @"–", x, 307, 17,
                NSFontWeightSemibold, text, NO);
        tile(NSMakeRect(x, 361, 137, 1), 0, line);
        plot(values, net->n, NSMakeRect(x, 336, 136, 24), ceiling, tint);
        if (ni >= 0)
            [self highlight:NSMakeRect(x, 336, 136, 24)
                      index:ni
                      count:net->n
                      value:values[ni] / ceiling
                      color:tint];
    }
    caption(space ?: @"Disk  –", 20, 385, 12, NSFontWeightMedium, sub, NO);
    caption(battery ?: @"", 340, 385, 12, NSFontWeightMedium, sub, YES);
    tile(NSMakeRect(14, 459, 332, 1), 0, line);
}
@end
