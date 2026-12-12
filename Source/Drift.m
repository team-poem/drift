#import "Whale.h"
#import <ServiceManagement/ServiceManagement.h>
#import <Cocoa/Cocoa.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/ps/IOPowerSources.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>

static double now(void) { return CACurrentMediaTime(); }
static double smooth(double x) {
    x = fmin(1, fmax(0, x));
    return x * x * (3 - 2 * x);
}
#import "Alignment.h"
#import "Passage.h"
static NSUserDefaults *prefs(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL charging(void) {
    CFTypeRef info = IOPSCopyPowerSourcesInfo();
    if (!info)
        return NO;
    NSArray *sources = CFBridgingRelease(IOPSCopyPowerSourcesList(info));
    BOOL yes = NO;
    for (id source in sources) {
        NSDictionary *d = (__bridge NSDictionary *)IOPSGetPowerSourceDescription(
            info, (__bridge CFTypeRef)source);
        if ([d[@kIOPSIsChargingKey] boolValue])
            yes = YES;
    }
    CFRelease(info);
    return yes;
}
@interface Ocean : NSView {
  @public
    Pixel pixels[W * H];
}
- (void)paint;
@end
@implementation Ocean
- (void)paint {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    // Core Animation can retain the previous frame until the transaction commits.
    CFDataRef data = CFDataCreate(NULL, (const UInt8 *)pixels, sizeof pixels);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CFRelease(data);
    CGImageRef img = CGImageCreate(W, H, 8, 32, W * 4, space,
                                   kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst,
                                   provider, NULL, false, kCGRenderingIntentDefault);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.contents = (__bridge id)img;
    [CATransaction commit];
    CGImageRelease(img);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
}
@end
@interface Trend : NSView {
  @public
    double samples[60], stamps[60];
    int n;
}
@end
@implementation Trend
- (void)drawRect:(NSRect)rect {
    [[NSColor.secondaryLabelColor colorWithAlphaComponent:.22] setFill];
    NSRectFill(NSMakeRect(12, 7, 240, 1));
    NSRectFill(NSMakeRect(12, 29, 240, 1));
    double sum = 0, peak = 0;
    for (int i = 0; i < n; i++) {
        double f = samples[i];
        sum += f;
        peak = fmax(f, peak);
        [(f > .8 ? NSColor.systemOrangeColor : NSColor.systemTealColor) setFill];
        [[NSBezierPath
            bezierPathWithRoundedRect:NSMakeRect(12 + (60 - n + i) * 4, 7, 3, fmax(1, 44 * f))
                              xRadius:1
                              yRadius:1] fill];
    }
    NSString *caption = n ? [NSString stringWithFormat:@"%d samples   Avg %.0f%%   Peak %.0f%%", n,
                                                       sum * 100 / n, peak * 100]
                          : @"Waiting for the first CPU reading";
    [caption drawAtPoint:NSMakePoint(12, 55)
          withAttributes:@{
              NSFontAttributeName : [NSFont monospacedDigitSystemFontOfSize:11
                                                                     weight:NSFontWeightRegular],
              NSForegroundColorAttributeName : NSColor.secondaryLabelColor
          }];
}
@end
#import "Dashboard.h"
#import "Gesture.h"
static NSPanel *newPanel(void) {
    NSPanel *panel = [[NSPanel alloc]
        initWithContentRect:NSMakeRect(0, 0, W, H)
                  styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                    backing:NSBackingStoreBuffered
                      defer:YES];
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = NO;
    panel.ignoresMouseEvents = YES;
    panel.hidesOnDeactivate = NO;
    panel.level = NSFloatingWindowLevel;
    panel.animationBehavior = NSWindowAnimationBehaviorNone;
    panel.sharingType = NSWindowSharingNone;
    panel.collectionBehavior =
        NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenNone |
        NSWindowCollectionBehaviorIgnoresCycle | NSWindowCollectionBehaviorTransient;
    WhaleSurface *root = [[WhaleSurface alloc] initWithFrame:panel.contentView.bounds];
    panel.becomesKeyOnlyIfNeeded = YES;
    root.layer = [CALayer layer];
    root.wantsLayer = YES;
    root.layer.masksToBounds = YES;
    CALayer *sprite = [CALayer layer];
    sprite.magnificationFilter = kCAFilterNearest;
    sprite.minificationFilter = kCAFilterNearest;
    [root.layer addSublayer:sprite];
    CALayer *mistLayer = [CALayer layer];
    mistLayer.magnificationFilter = kCAFilterNearest;
    [root.layer addSublayer:mistLayer];
    panel.contentView = root;
    return panel;
}

@interface Drift : NSObject <NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate,
                             NSPopoverDelegate, WhaleControl> {
    NSPanel *panel, *windows[32];
    NSArray *layout;
    Display displays[32], physical[32];
    Alignment alignment;
    BOOL aligning, hasAlignment;
    double range, guideY, previewStart;
    NSTimer *previewTimer;
    NSButton *replay;
    NSWindow *alignWindow;
    NSPanel *guides[2];
    NSSlider *sizeSlider, *heightSlider;
    NSTextField *heightLabel, *sizeLabel;
    int screenIndex, priorScreen, next, countScreens, visits[32], serial;
    double depth, travel, length, pitch;
    NSPoint path[4], gateDelta, impactPoint;
    double pathU, roamAngle;
    int gateStage, localLegs, destination;
    BOOL impactSet, highCadence;
    NSRect sprayRect;
    id sprayImage;
    Passage pass;
    BOOL entering;
    Gesture touch;
#ifdef DRIFT_TEST
    BOOL mockOption;
#endif
    BOOL direct, holding, dragging, doubleTap, quick;
    NSInteger queued;
    NSPoint positionNow, pressed, grabbed, returnFrom;
    double playStart, clickDue, hoverUntil, loveUntil, returnStart, returnDuration, look, turnSign,
        jumpHeight;

    Ocean *ocean;
    NSStatusItem *status;
    NSTimer *timer, *meter;
    NSImage *marks[12];
    NSWindow *settings;
    NSButton *loginToggle, *loginSettings;
    NSTextField *loginNote;
    NSString *meterText;
    NSMenuItem *summary;
    double load, barPhase, barLast, nextCPU, attenuation, rate;
    BOOL primed, react, showNumber, animate, dim;
    NSInteger skin, companions, lane, kind, game;
    NSPoint lastCatch;
    int score;
    double resultUntil;
    double chaseX, chaseY, deadline, finished, heartUntil;
    Trend *trend;
    Traffic traffic;
    NSMenu *quickMenu, *helpMenu;
    NSMenuItem *scoreItem;
    NSPopover *popover;
    Dashboard *dashboard;
    NSButton *moreButton, *timerButton, *visibilityButton, *chaseButton;
    double refreshHardware;
    NSMenuItem *clockItem;

    NSRect sea;
    double start, last, x, phase, speed, base, scale, target, diving, readAt, focus, breath, rest;
    BOOL watchKeys;
    double opacity, keyAt;
    BOOL right, paused, sleeping, locked, school, awake, first, swimming;
    natural_t prev[CPU_STATE_MAX];
}
@end
@implementation Drift
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [prefs() registerDefaults:@{
        @"size" : @100,
        @"alpha" : @88,
        @"interval" : @0,
        @"mode" : ([prefs() objectForKey:@"focus"] && ![prefs() boolForKey:@"focus"] ? @0 : @1),
        @"number" : @YES,
        @"animate" : @YES,
        @"pace" : @100,
        @"focus" : @YES,
        @"direct" : @YES,
        @"react" : @YES
    }];
    trend = [[Trend alloc] initWithFrame:NSMakeRect(0, 0, 264, 74)];
    status = [NSStatusBar.systemStatusBar statusItemWithLength:76];
    status.button.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium];
    status.button.imagePosition = NSImageLeft;
    status.button.toolTip = @"Drift · Click for system stats or right-click for the full menu";
    for (int i = 0; i < 12; i++) {
        double dy = 2.6 * sin(i * M_PI / 6);
        marks[i] = [NSImage imageWithSize:NSMakeSize(24, 18)
                                  flipped:YES
                           drawingHandler:^BOOL(NSRect r) {
                             NSBezierPath *p = [NSBezierPath bezierPath];
                             [p moveToPoint:NSMakePoint(1, 10)];
                             [p curveToPoint:NSMakePoint(14, 8)
                                 controlPoint1:NSMakePoint(1, 4)
                                 controlPoint2:NSMakePoint(9, 4)];
                             [p curveToPoint:NSMakePoint(18, 6 + dy)
                                 controlPoint1:NSMakePoint(16, 9)
                                 controlPoint2:NSMakePoint(18, 8 + dy)];
                             [p curveToPoint:NSMakePoint(15, 3 + dy)
                                 controlPoint1:NSMakePoint(15, 6 + dy)
                                 controlPoint2:NSMakePoint(15, 4 + dy)];
                             [p lineToPoint:NSMakePoint(19, 4 + dy)];
                             [p lineToPoint:NSMakePoint(23, 3 + dy)];
                             [p curveToPoint:NSMakePoint(20, 7 + dy)
                                 controlPoint1:NSMakePoint(23, 5 + dy)
                                 controlPoint2:NSMakePoint(22, 7 + dy)];
                             [p curveToPoint:NSMakePoint(1, 10)
                                 controlPoint1:NSMakePoint(16, 18)
                                 controlPoint2:NSMakePoint(1, 16)];
                             [p appendBezierPathWithOvalInRect:NSMakeRect(4, 8, 2, 2)];
                             p.windingRule = NSWindingRuleEvenOdd;
                             [p fill];
                             return YES;
                           }];
        NSRect bounds = NSMakeRect(0, 0, 48, 36);
        CGImageRef bitmap = [marks[i] CGImageForProposedRect:&bounds context:nil hints:nil];
        if (bitmap)
            marks[i] = [[NSImage alloc] initWithCGImage:bitmap size:NSMakeSize(24, 18)];
        marks[i].template = YES;
    }
    [self configure];
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    quickMenu = menu;
    status.button.target = self;
    status.button.action = @selector(openDashboard:);
    [status.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    [self menuNeedsUpdate:menu];
    ocean = [[Ocean alloc] initWithFrame:NSMakeRect(0, 0, W, H)];
    ocean.layer = [CALayer layer];
    ocean.wantsLayer = YES;
    ocean.layer.magnificationFilter = kCAFilterNearest;
    ocean.layer.minificationFilter = kCAFilterNearest;
    priorScreen = -1;
    NSNotificationCenter *ws = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSString *key in @[
             NSWorkspaceActiveSpaceDidChangeNotification, NSWorkspaceScreensDidSleepNotification,
             NSWorkspaceScreensDidWakeNotification, NSWorkspaceWillSleepNotification,
             NSWorkspaceDidWakeNotification, NSWorkspaceSessionDidResignActiveNotification,
             NSWorkspaceSessionDidBecomeActiveNotification,
             NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification
         ])
        [ws addObserver:self selector:@selector(change:) name:key object:nil];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(change:)
               name:NSApplicationDidChangeScreenParametersNotification
             object:nil];
    for (NSString *key in @[ @"com.apple.screenIsLocked", @"com.apple.screenIsUnlocked" ])
        [NSDistributedNotificationCenter.defaultCenter addObserver:self
                                                          selector:@selector(change:)
                                                              name:key
                                                            object:nil];
    first = YES;
    right = arc4random_uniform(2);
    paused = [prefs() boolForKey:@"paused"];
    [self monitor];
    [self restart:.25];
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--align"]) {
        [self alignDisplays:nil];
        if (aligning && [NSProcessInfo.processInfo.arguments containsObject:@"--raise-preview"]) {
            heightSlider.doubleValue = alignment.offset + 18;
            [self refreshGuides:nil];
        }
    }
#ifdef DRIFT_TEST
    [self performSelector:@selector(exercise) withObject:nil afterDelay:2.2];
#endif
#ifdef DASH_TEST
    [self performSelector:@selector(testDash) withObject:nil afterDelay:4.3];
#endif
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--measure"]) {
        [NSTimer scheduledTimerWithTimeInterval:2
                                         target:self
                                       selector:@selector(measure:)
                                       userInfo:nil
                                        repeats:YES];
    }
}
#ifdef DASH_TEST
#include "DashTest.inc"
#endif
#ifdef DRIFT_TEST
#include "Exercise.inc"
#endif
- (void)measure:(NSTimer *)sender {
    static int sample = 0;
    static double previous = 0, stamp = 0;
    task_vm_info_data_t vm = {0};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count);
    double t = now(), cpu = (double)clock() / CLOCKS_PER_SEC;
    fprintf(stderr,
            "%.2f MiB footprint, %.2f%% CPU, visible=%d, timer=%g, clickThrough=%d, key=%d, "
            "size=%.0fx%.0f, system=%s\n",
            vm.phys_footprint / 1048576., sample ? 100 * (cpu - previous) / (t - stamp) : NAN,
            panel.visible, timer.timeInterval, panel.ignoresMouseEvents, panel.keyWindow,
            panel.frame.size.width, panel.frame.size.height, status.button.title.UTF8String);
    previous = cpu;
    stamp = t;
    if (++sample == 5) {
        paused = YES;
        [self restart:0];
    }
    if (sample == 9)
        [NSApp terminate:nil];
}
- (void)change:(NSNotification *)n {
    NSString *k = n.name;
    if (aligning)
        [alignWindow close];
    if ([k isEqual:NSWorkspaceWillSleepNotification] ||
        [k isEqual:NSWorkspaceScreensDidSleepNotification])
        sleeping = YES;
    if ([k isEqual:NSWorkspaceDidWakeNotification] ||
        [k isEqual:NSWorkspaceScreensDidWakeNotification]) {
        sleeping = NO;
        awake = YES;
    }
    if ([k isEqual:@"com.apple.screenIsLocked"] ||
        [k isEqual:NSWorkspaceSessionDidResignActiveNotification])
        locked = YES;
    if ([k isEqual:@"com.apple.screenIsUnlocked"] ||
        [k isEqual:NSWorkspaceSessionDidBecomeActiveNotification])
        locked = NO;
    [self monitor];
    game = 0;
    first = YES;
    [self restart:1.3];
}
- (void)restart:(double)delay {
    sprayImage = nil;
    [self clearTouch];
    [timer invalidate];
    timer = nil;
    for (int i = 0; i < countScreens; i++)
        if (windows[i].visible)
            [windows[i] orderOut:nil];
    swimming = NO;
    if (aligning || paused || sleeping || locked)
        return;
    timer = [NSTimer scheduledTimerWithTimeInterval:delay
                                             target:self
                                           selector:@selector(begin:)
                                           userInfo:nil
                                            repeats:NO];
    timer.tolerance = fmin(delay * .1, 4);
}
- (BOOL)blocked {
    return (NSApp.currentSystemPresentationOptions & NSApplicationPresentationFullScreen) != 0 ||
           CGDisplayIsInMirrorSet(CGMainDisplayID());
}
- (void)layoutDisplays {
    NSArray<NSScreen *> *screens = NSScreen.screens;
    if (![screens isEqualToArray:layout] || screenIndex >= screens.count) {
        screenIndex = 0;
        priorScreen = -1;
        serial = 0;
        memset(visits, 0, sizeof visits);
    }
    layout = screens;
    countScreens = MIN(32, screens.count);
    for (int i = 0; i < countScreens; i++) {
        NSScreen *s = screens[i];
        physical[i] = displays[i] = (Display){s.frame, s.visibleFrame};
    }
    [self loadAlignment];
    if (screenIndex >= countScreens)
        screenIndex = 0;
}
- (int)screenAt:(NSPoint)point {
    for (int i = 0; i < countScreens; i++)
        if (NSPointInRect(point, displays[i].frame))
            return i;
    return screenIndex;
}
#include "Roam.inc"
- (void)chooseNext {
    visits[screenIndex] = ++serial;
    int best = -1;
    Passage link = {0};
    for (int i = 0; i < countScreens; i++) {
        Passage p;
        if (i == screenIndex || i == priorScreen ||
            !linkScreens(displays[screenIndex], displays[i], &p))
            continue;
        if (best < 0 || visits[i] < visits[best]) {
            best = i;
            link = p;
        }
    }
    next = best;
    pass = link;
    if (best >= 0 && alignment.side >= 0 && hasAlignment) {
        pass.calibrated = YES;
        pass.crossingY = guideY;
    }
    travel = 0;
    if (best >= 0) {
        Display a = displays[screenIndex], b = displays[best];
        length = pass.vertical ? fabs(laneY(a, lane, depth) - laneY(b, lane, depth))
                               : fabs(NSMidX(a.safe) - NSMidX(b.safe));
        right = pass.vertical ? NSMidX(b.safe) >= NSMidX(a.safe) : pass.dir > 0;
    } else {
        length = sea.size.width;
        x = length * .5;
    }
}
- (NSPoint)swim:(double)dt bob:(double)bob {
    if (next < 0)
        return NSMakePoint(right ? NSMinX(sea) + x : NSMaxX(sea) - x,
                           laneY(displays[screenIndex], lane, depth) + bob);
    Display a = displays[screenIndex], b = displays[next];
    double u = travel / length;
    NSPoint here = crossing(a, b, pass, u, lane, depth, base, bob);
    NSPoint ahead = crossing(a, b, pass, u + 1. / length, lane, depth, base, bob);
    pitch = pitchForStep(here, ahead, pass);
    travel += speed * dt / fmax(1, hypot(here.x - ahead.x, here.y - ahead.y));
    if (travel >= length) {
        priorScreen = screenIndex;
        screenIndex = next;
        sea = displays[screenIndex].safe;
        [self chooseNext];
    }
    return here;
}
- (void)present:(NSRect)box alpha:(double)alpha {
    // Clip one shared image into a small window per intersected display, even with separate Spaces.

    NSRect imageBox = box;
    if (game == 4 || game == 2)
        box = NSInsetRect(box, -ceil(imageBox.size.width * .08), -ceil(imageBox.size.height * .59));
    else if (fabs(pitch) > .001)
        box =
            NSInsetRect(box, -ceil(imageBox.size.width * .075), -ceil(imageBox.size.height * .57));
    if (sprayImage)
        box = NSUnionRect(box, sprayRect);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < countScreens; i++) {
        NSRect r = displays[i].frame;
        if (!NSIntersectsRect(r, box))
            continue;
        if (!windows[i]) {
            windows[i] = newPanel();
            ((WhaleSurface *)windows[i].contentView).handler = self;
        }
        NSPanel *w = windows[i];

        NSRect body = imageBox;
        NSRect frame = box;
        if (i == alignment.side) {
            body = mapBox(alignment, imageBox, YES);
            frame = NSIntegralRect(mapBox(alignment, box, YES));
        }
        r = physical[i].frame;
        frame.origin.x = limit(frame.origin.x, NSMinX(r), NSMaxX(r) - frame.size.width);
        frame.origin.y = limit(frame.origin.y, NSMinY(r), NSMaxY(r) - frame.size.height);
        if (!NSEqualSizes(frame.size, w.frame.size))
            [w setFrame:frame display:NO];
        else if (!NSEqualPoints(frame.origin, w.frame.origin))
            [w setFrameOrigin:frame.origin];
        CALayer *sprite = w.contentView.layer.sublayers.firstObject;
        sprite.bounds = NSMakeRect(0, 0, body.size.width, body.size.height);
        sprite.position = NSMakePoint(NSMidX(body) - NSMinX(frame), NSMidY(body) - NSMinY(frame));
        sprite.affineTransform =
            CGAffineTransformMakeRotation(w.contentView.layer.geometryFlipped ? -pitch : pitch);
        sprite.contents = ocean.layer.contents;
        CALayer *water = w.contentView.layer.sublayers[1];
        water.contents = sprayImage;
        if (sprayImage) {
            NSRect r2 = i == alignment.side ? mapBox(alignment, sprayRect, YES) : sprayRect;
            water.frame = NSOffsetRect(r2, -NSMinX(frame), -NSMinY(frame));
        }
        if (fabs(w.alphaValue - alpha) > .001)
            w.alphaValue = alpha;
        if (!w.visible)
            [w orderFrontRegardless];
        panel = w;
    }
    for (int i = 0; i < countScreens; i++)
        if (windows[i].visible && !NSIntersectsRect(displays[i].frame, box))
            [windows[i] orderOut:nil];
    [CATransaction commit];
}

- (void)begin:(NSTimer *)sender {
    NSScreen *s = NSScreen.screens.firstObject;
    if (!s || [self blocked]) {
        [self restart:15];
        return;
    }
    [self configure];
    opacity = [prefs() integerForKey:@"alpha"] * .01;
    [self layoutDisplays];
    if (first) {
        screenIndex = [self screenAt:[self pointer]];
        // Show the complete approach on the first pass, regardless of which screen owns the menu.
        Passage edge;
        if (!game && countScreens == 2 && lane == 0 &&
            linkScreens(displays[0], displays[1], &edge) && !edge.vertical &&
            fabs(NSMinY(displays[0].safe) - NSMinY(displays[1].safe)) > 1)
            screenIndex = NSMinY(displays[0].safe) < NSMinY(displays[1].safe) ? 0 : 1;
        priorScreen = -1;
    }
    sea = displays[screenIndex].safe;
    right = !right;
    start = last = now();
    phase = 0;
    diving = focus = 0;
    keyAt = start;
    readAt = 0;
    base = [prefs() integerForKey:@"size"] * .01;
    target = scale = base;
    speed = [self desired];
    attenuation = 1;
    chaseX = sea.size.width * .5;
    chaseY = 100;
    heartUntil = 0;
    score = 0;
    x = game ? sea.size.width * .5 : first ? sea.size.width * .20 : -W * base * .55;
    breath = awake ? 1.8 : 5 + arc4random_uniform(18);
    rest = arc4random_uniform(100) * .01;
    depth = 47 * base + rest * 34;
    next = -1;
    entering = NO;
    if (countScreens > 1 && !game && lane != 3) {
        priorScreen = -1;
        [self chooseNext];
        if (next >= 0) {
            if (first) {
                double distance =
                    fabs(pass.edge -
                         (pass.vertical ? laneY(displays[screenIndex], lane, depth) : NSMidX(sea)));
                if (pass.vertical)
                    travel = fmax(0, distance - fmin(distance * .7, 190 * base));
                else {
                    double gap = fabs(laneY(displays[next], lane, depth) -
                                      laneY(displays[screenIndex], lane, depth));
                    double approach =
                        limit(1.65 * gap, 180 * base, 640 * base) + W * base * .59 + 10;
                    travel = fmax(0, distance - approach - fmax(145 * base, 2 * speed));
                }
            } else {
                entering = YES;
                x = -W * base * .55;
            }
        }
    }
    awake = first = NO;
    swimming = YES;
    positionNow = NSMakePoint(NSMidX(sea), laneY(displays[screenIndex], lane, depth));
    if (lane == 3) {
        positionNow = NSMakePoint(NSMinX(sea) + sea.size.width * (.25 + .5 * randomUnit()),
                                  NSMinY(sea) + sea.size.height * (.2 + .6 * randomUnit()));
        [self roamFrom:positionNow];
    }
    if (game) {
        NSInteger initial = game;
        game = 0;
        [self trigger:initial];
    }
    quick = game != 0;
    [self setCadence:quick];
    [self frame:timer];
}
- (double)desired {
    return rate * (react ? 12 + 92 * load : 23);
}
- (void)configure {
    NSUserDefaults *d = prefs();
    showNumber = [d boolForKey:@"number"];
    animate = [d boolForKey:@"animate"] &&
              !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    status.length = showNumber ? 74 : 28;
    direct = [d boolForKey:@"direct"];
    react = [d boolForKey:@"react"];
    rate = [d integerForKey:@"pace"] * .01;
    kind = [d integerForKey:@"species"];
    skin = [d integerForKey:@"skin"];
    companions = [d integerForKey:@"fish"];
    lane = [d integerForKey:@"lane"];
    watchKeys = [d boolForKey:@"focus"] && [d integerForKey:@"mode"] != 0;
    dim = [d integerForKey:@"mode"] == 1;
    base = [d integerForKey:@"size"] * .01;
    opacity = [d integerForKey:@"alpha"] * .01;
}
- (void)monitor {
    [meter invalidate];
    meter = nil;
    primed = NO;
    traffic = (Traffic){0};
    trend->n = 0;
    nextCPU = 0;
    barLast = now();
    if (sleeping || locked)
        return;
    [self configure];
    [self tick:nil];
    meter = [NSTimer timerWithTimeInterval:animate ? .333333 : 1
                                    target:self
                                  selector:@selector(tick:)
                                  userInfo:nil
                                   repeats:YES];
    meter.tolerance = animate ? .025 : .1;
    [NSRunLoop.mainRunLoop addTimer:meter forMode:NSRunLoopCommonModes];
}
- (void)tick:(NSTimer *)timerArg {
    double t = now();
    if (!swimming && t < nextCPU)
        return;
    if (t >= nextCPU) {
        nextCPU = t + .94;
        [self sampleCPU];
    }
    barPhase = fmod(barPhase + (t - barLast) * (1.2 + 4.2 * load), 2 * M_PI);
    barLast = t;
    NSImage *img = marks[animate ? (int)(barPhase * 6 / M_PI) % 12 : 0];
    if (status.button.image != img)
        status.button.image = img;
}
- (void)sampleCPU {
    sampleTraffic(&traffic, now());
    BOOL valid = NO;
    host_cpu_load_info_data_t cpu;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    mach_port_t host = mach_host_self();
    if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&cpu, &count) == KERN_SUCCESS) {
        double total = 0, idle = 0;
        for (int i = 0; i < CPU_STATE_MAX; i++) {
            natural_t diff = cpu.cpu_ticks[i] - prev[i];
            total += diff;
            if (i == CPU_STATE_IDLE)
                idle = diff;
            prev[i] = cpu.cpu_ticks[i];
        }
        if (primed && total) {
            load = fmin(1, fmax(0, 1 - idle / total));
            valid = YES;
            if (trend->n == 60) {
                memmove(trend->samples, trend->samples + 1, 59 * sizeof(double));
                memmove(trend->stamps, trend->stamps + 1, 59 * sizeof(double));
                trend->n--;
            }
            trend->stamps[trend->n] = now();
            trend->samples[trend->n++] = load;
            if (trend.window)
                trend.needsDisplay = YES;
        }
        primed = YES;
    }
    mach_port_deallocate(mach_task_self(), host);
    NSString *percent = valid ? [NSString stringWithFormat:@"%.0f%%", 100 * load] : @"–";
    NSString *label = [NSString stringWithFormat:@"CPU  %@  ·  %@", percent,
                                                 !valid       ? @"Measuring"
                                                 : load < .15 ? @"Idle"
                                                 : load < .4  ? @"Light"
                                                 : load < .7  ? @"Busy"
                                                              : @"Very busy"];
    NSString *title = showNumber ? [@" " stringByAppendingString:percent] : @"";
    [self clockLabel];
    if (deadline > 0) {
        title = [NSString
            stringWithFormat:@" %02d:%02d",
                             (int)ceil(deadline - NSDate.date.timeIntervalSince1970) / 60,
                             (int)ceil(deadline - NSDate.date.timeIntervalSince1970) % 60];
    } else if (finished > now())
        title = @" ✓";
    BOOL playing = game == 3 && swimming;
    if (playing)
        title = [NSString
            stringWithFormat:@" ♥%d  %02ds", score, (int)fmax(0, ceil(20 - now() + playStart))];
    else if (resultUntil > now() && !deadline)
        title = [NSString stringWithFormat:@" ♥ %d", score];
    CGFloat width = playing                                                   ? 100
                    : deadline                                                ? 80
                    : (showNumber || finished > now() || resultUntil > now()) ? 74
                                                                              : 28;
    if (status.length != width)
        status.length = width;
    if (![status.button.title isEqual:title])
        status.button.title = title;
    meterText = label;
    if (popover.shown) {
        [self updateStats];
        chaseButton.title = game == 3 ? @"Stop" : @"Hearts";
    }
    if (trend.window && summary && ![summary.title isEqual:label])
        summary.title = label;
}
- (void)sample {
    school = companions == 1 || (companions == 0 && charging());
    if (!react) {
        target = base;
        return;
    }
    mach_port_t host = mach_host_self();
    mach_msg_type_number_t count;
    vm_statistics64_data_t vm;
    count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &count) == KERN_SUCCESS) {
        double bytes = ((double)vm.active_count + vm.wire_count + vm.compressor_page_count) *
                       vm_kernel_page_size;
        target = base * (.92 + .24 * fmin(1, bytes / NSProcessInfo.processInfo.physicalMemory));
    }
    mach_port_deallocate(mach_task_self(), host);
}
// Find the first shared edge on the way to the pointer's display.
- (int)hopTo:(int)goal {
    int queue[32], parent[32], n = 1;
    for (int i = 0; i < countScreens; i++)
        parent[i] = -1;
    queue[0] = screenIndex;
    parent[screenIndex] = screenIndex;
    for (int j = 0; j < n; j++) {
        int a = queue[j];
        if (a == goal)
            break;
        for (int b = 0; b < countScreens; b++) {
            Passage p;
            if (parent[b] < 0 && linkScreens(displays[a], displays[b], &p)) {
                parent[b] = a;
                queue[n++] = b;
            }
        }
    }
    if (parent[goal] < 0)
        return screenIndex;
    while (parent[goal] != screenIndex)
        goal = parent[goal];
    return goal;
}
- (void)follow:(NSPoint)m age:(double)age dt:(double)dt {
    NSPoint position = NSMakePoint(NSMinX(sea) + chaseX, NSMinY(sea) + chaseY);
    int goal = [self screenAt:m];
    int hop = goal == screenIndex ? goal : [self hopTo:goal];
    Passage p;
    double mx = W * scale * .5, my = H * scale * .5;
    NSPoint targetPoint = m;
    if (goal != screenIndex && hop != screenIndex &&
        linkScreens(displays[screenIndex], displays[hop], &p)) {
        double distance = fabs((p.vertical ? position.y : position.x) - p.edge);
        double across = p.vertical ? position.x : position.y;
        double margin = p.vertical ? mx : my;
        double through = limit(across, p.lo + margin, p.hi - margin);
        double toward = p.edge + p.dir * 28;
        if (fabs(across - through) > 1 && distance > 1)
            toward = p.edge - p.dir * (p.vertical ? my : mx);
        targetPoint = p.vertical ? NSMakePoint(through, toward) : NSMakePoint(toward, through);
    } else {
        targetPoint.x = limit(m.x, NSMinX(sea) + mx - 36 * scale, NSMaxX(sea) - mx + 36 * scale);
        targetPoint.y = limit(m.y, NSMinY(sea) + my, NSMaxY(sea) - my);
    }
    if (fabs(targetPoint.x - position.x) > mx)
        right = targetPoint.x > position.x;
    if (goal == screenIndex)
        targetPoint.x = limit(targetPoint.x - (right ? 1 : -1) * 36 * scale, NSMinX(sea) + mx,
                              NSMaxX(sea) - mx);
    double dx = targetPoint.x - position.x, dy = targetPoint.y - position.y;
    double step = fmin(dt * 5, dt * 640 / fmax(1, hypot(dx, dy)));
    position.x += dx * step;
    position.y += dy * step;
    if (hop != screenIndex && NSPointInRect(position, displays[hop].frame)) {
        screenIndex = hop;
        sea = displays[hop].safe;
    }
    chaseX = position.x - NSMinX(sea);
    chaseY = position.y - NSMinY(sea);
    double dist = hypot(m.x - position.x - (right ? 1 : -1) * 36 * scale, m.y - position.y);
    if (dist < 32 * scale && age > heartUntil &&
        (!score || hypot(m.x - lastCatch.x, m.y - lastCatch.y) >= 80)) {
        lastCatch = m;
        score++;
        heartUntil = age + .72;
    }
}

#include "Interaction.inc"
- (void)frame:(NSTimer *)sender {
    double time = now(), age = time - start, dt = fmin(.15, time - last);
    last = time;
    if (time >= readAt) {
        if ([self blocked] || (panel.visible && !panel.onActiveSpace)) {
            [self restart:10];
            return;
        }
        [self sample];
        readAt = time + 4;
    }
    if (watchKeys && time - keyAt >= .5) {
        double idle = CGEventSourceSecondsSinceLastEventType(
            kCGEventSourceStateCombinedSessionState, kCGEventKeyDown);
        focus = fmin(15, fmax(0, focus + (time - keyAt) * (idle < 2 ? 1 : -4)));
        keyAt = time;
    }
    speed += ([self desired] - speed) * fmin(1, dt * 3);
    NSPoint m = [self pointer];
    double motion = [self gestures:m time:time delta:dt];
    double elapsed = fmax(0, time - playStart);
    double step = dt * motion;
    if (!game && queued) {
        NSInteger pending = queued;
        queued = 0;
        [self trigger:pending];
        elapsed = 0;
    }
    double ramp = smooth(elapsed / .25);
    if (game == 1)
        step *= 1 - .78 * ramp * smooth((3. - elapsed) / .35);
    Breach pose = {0};
    BOOL leaping = game == 2 || game == 4;
    if (leaping) {
        pose = breachPose(elapsed, game == 4, game == 4 ? turnSign : 1);
        step *= 1 + pose.drive * (limit(67 * base / fmax(1, speed), .55, 3) - 1);
    }
    if (game == 3)
        step = 0;
    if (returnStart)
        step *= smooth((time - returnStart) / .8);
    if (lane != 3 && next < 0 && game)
        step *= smooth((sea.size.width - x - 45 * base) / (120 * base));
    if (lane != 3 && game != 3 && (next < 0 || entering)) {
        x += step * speed;
        if (entering && x >= sea.size.width * .5)
            entering = NO;
    }
    pitch = 0;
    phase += dt * (react ? 1.2 + 7.8 * load : 2) * sqrt(rate) * (1 - .62 * look);
    scale += (target - scale) * dt * .5;
    double bob = sin(age * .32) * 9 + sin(phase - .8) * 2;
    double cx = right ? NSMinX(sea) + x : NSMaxX(sea) - x;
    double cy = laneY(displays[screenIndex], lane, depth) + bob;
    if (lane == 3 && game != 3) {
        NSPoint pt = [self roam:step];
        cx = pt.x;
        cy = pt.y + bob * .46;
    } else if (game != 3 && next >= 0 && !entering) {
        NSPoint pt = [self swim:step bob:bob];
        cx = pt.x;
        cy = pt.y;
    }
    if (returnStart && game != 3) {
        double q = smooth((time - returnStart) / returnDuration);
        cx = returnFrom.x + (cx - returnFrom.x) * q;
        cy = returnFrom.y + (cy - returnFrom.y) * q;
        pitch *= q;
        if (q >= 1)
            returnStart = 0;
    }
#ifdef DRIFT_TEST
    if (game == 3)
        m = NSMakePoint(NSMidX(sea) + 120 * ((int)elapsed % 2), NSMinY(sea) + 140);
#endif
    if (game == 1) {
        double q = fmin(1, elapsed / 3.0);
        cy += 8 * scale * sin(q * M_PI * 3) * sin(q * M_PI);
        pitch += (right ? 1 : -1) * .14 * sin(q * M_PI * 2) * sin(q * M_PI);
        if (q >= 1)
            game = 0;
    } else if (leaping) {
        double lift = pose.lift * jumpHeight;
        NSRect area = displays[[self screenAt:NSMakePoint(cx, cy)]].safe;
        if (lift > 0)
            lift = fmin(lift, fmax(0, NSMaxY(area) - cy - 55 * scale));
        if (lift < 0)
            lift = fmax(lift, fmin(0, NSMinY(area) - cy + 25 * scale));
        double sign = jumpHeight >= 0 ? 1 : -1;
        if (pose.impact >= -.055 && !impactSet) {
            impactPoint = NSMakePoint(cx + (right ? 1 : -1) * 12 * scale, cy - 6 * scale);
            impactSet = YES;
        }
        cy += lift;
        pitch = pitch * (1 - pose.weight) + (right ? 1 : -1) * sign * pose.pitch;
        if (elapsed >= breachDuration(game == 4)) {
            game = 0;
            pose = (Breach){0};
        }
    } else if (game == 3) {
        [self follow:m age:elapsed dt:dt];
        cx = NSMinX(sea) + chaseX;
        cy = NSMinY(sea) + chaseY;
        if (elapsed >= 20) {
            resultUntil = time + 5;
            [prefs() setInteger:score forKey:@"lastScore"];
            if (score > [prefs() integerForKey:@"bestScore"])
                [prefs() setInteger:score forKey:@"bestScore"];
            game = 0;
            [self resumeAt:NSMakePoint(cx, cy) time:time];
        }
    }
    if (holding) {
        cx = grabbed.x + (dragging ? m.x - pressed.x : 0);
        cy = grabbed.y + (dragging ? m.y - pressed.y : 0);
        pitch = 0;
    }
    if (look > .001 && !game && !dragging)
        pitch += (right ? 1 : -1) * look * limit((m.y - cy) / 90, -.22, .22);
    positionNow = NSMakePoint(cx, cy);
    BOOL near = fabs(m.x - cx) < W * scale * .5 + 44 && fabs(m.y - cy) < H * scale * .5 + 26;
    double fade = (game || look > .05 || holding || touch.hover > 0 || fabs(touch.angleSum) > .5)
                      ? 1
                  : near ? .22
                         : (dim && focus > 7 ? .48 : 1);
    attenuation += (fade - attenuation) * fmin(1, dt * (near ? 8 : 4));
    if (!game && !diving && !dim && watchKeys && focus > 12)
        diving = time;
    double dive = diving ? smooth((time - diving) / .58) : 0;
    if (dive >= 1 ||
        (lane != 3 && !holding && !game && next < 0 && x > sea.size.width + W * scale * .52)) {
        double interval = [prefs() integerForKey:@"interval"];
        if (diving)
            interval = fmax(interval, 12);
        [self restart:.15 + interval];
        return;
    }
    double k = round(scale * W) / W;
    NSRect box =
        NSMakeRect(round(cx - W * k / 2), round(cy - H * k / 2 - dive * 42), W * k, round(H * k));
    double alpha = opacity * attenuation * smooth(age / .85) * (1 - dive);
    drawWhale(ocean->pixels, phase, school && pose.weight < .16,
              leaping ? -1 : (age - breath) / 1.45, skin, react && !leaping ? load : 0, (int)kind,
              pose);
    sprayImage = nil;
    if (leaping && game && impactSet && pose.impact < .80) {
        Pixel pixels[SW * SH];
        splash(pixels, pose.impact + .055, game == 4);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CFDataRef data = CFDataCreate(NULL, (const UInt8 *)pixels, sizeof pixels);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
        CGImageRef img = CGImageCreate(SW, SH, 8, 32, SW * 4, space,
                                       kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst,
                                       provider, NULL, false, kCGRenderingIntentDefault);
        sprayImage = CFBridgingRelease(img);
        CGDataProviderRelease(provider);
        CFRelease(data);
        CGColorSpaceRelease(space);
        sprayRect = NSIntegralRect(
            NSMakeRect(impactPoint.x - SW * k / 2, impactPoint.y - (SH - 70) * k, SW * k, SH * k));
    }
    if (game == 1)
        treat(ocean->pixels, (elapsed - .25) / .95);
    if (game == 3 && heartUntil > elapsed)
        heart(ocean->pixels, 18, 6 + 6 * (heartUntil - elapsed));
    if (loveUntil > time)
        heart(ocean->pixels, 27 + 3 * sin(time * 6), 6 + 6 * (loveUntil - time));
    if (look > .25 && !game) {
        int eye = kind == 2 ? 32 : 22;
        int ex = round(limit((m.x - cx) * (right ? -1 : 1) / (18 * scale) + 1, -1, 1));
        int ey = round(limit((cy - m.y) / (10 * scale), -1, 1));
        for (int j = -2; j <= 2; j++)
            for (int i = -2; i <= 2; i++)
                if (i * i + j * j <= 5)
                    dot(ocean->pixels, eye + i, 30 + j, 0xfff1c9);
        dot(ocean->pixels, eye + ex, 30 + ey, 0x122039);
        dot(ocean->pixels, eye + ex, 31 + ey, 0x122039);
    }
    if (right)
        for (int y = 0; y < H; y++)
            for (int i = 0; i < W / 2; i++) {
                Pixel *row = ocean->pixels + y * W;
                Pixel swap = row[i];
                row[i] = row[W - 1 - i];
                row[W - 1 - i] = swap;
            }
    [ocean paint];
    [self present:box alpha:alpha];
}
#include "Alignment.inc"
#include "Dashboard.inc"
- (void)menuNeedsUpdate:(NSMenu *)menu {
    for (NSMenuItem *old in menu.itemArray)
        if (old.view == trend)
            old.view = nil;
    [menu removeAllItems];
    NSMenuItem * (^add)(NSString *, SEL) = ^NSMenuItem *(NSString *title, SEL action) {
      NSMenuItem *item = [menu addItemWithTitle:title action:action keyEquivalent:@""];
      item.target = self;
      return item;
    };
    summary = add(meterText ?: @"Measuring CPU usage", NULL);
    [menu addItem:NSMenuItem.separatorItem];
    add(@"CPU history", NULL).view = trend;
    trend.needsDisplay = YES;
    if (traffic.ready)
        add([NSString stringWithFormat:@"↓ %@    ↑ %@", rateText(traffic.down[traffic.n - 1]),
                                       rateText(traffic.up[traffic.n - 1])],
            NULL);
    [self metrics:menu];
    add(@"Open Activity Monitor", @selector(activity:));
    clockItem = add(@"Focus timer", NULL);
    [self clockLabel];
    NSMenu *times = [NSMenu new];
    clockItem.submenu = times;
    for (NSNumber *mins in @[ @5, @15, @25, @50, @0 ]) {
        if (!mins.integerValue && !deadline)
            continue;
        NSMenuItem *m = [times
            addItemWithTitle:mins.integerValue ? [NSString stringWithFormat:@"Start %@ min", mins]
                                               : @"Cancel timer"
                      action:@selector(startClock:)
               keyEquivalent:@""];
        m.target = self;
        m.tag = mins.integerValue;
    }
    [menu addItem:NSMenuItem.separatorItem];
    NSMenu *help = [NSMenu new];
    helpMenu = help;
    scoreItem = nil;
    add(@"How to Play", NULL).submenu = help;
    for (NSString *hint in @[
             @"Hover for a second to make eye contact", @"Stroke the whale’s back to see hearts",
             @"Draw a circle around the whale to see it breach", @"⌥ Click to feed", @"⌥ Double-click to jump",
             @"⌥ Drag to move"
         ])
        [help addItemWithTitle:hint action:NULL keyEquivalent:@""];
    NSMenuItem *toggle = add(@"Play with Your Whale", @selector(toggleDirect:));
    toggle.state = direct;
    add(@"Feed", @selector(play:)).tag = 1;
    add(@"Jump", @selector(play:)).tag = 2;
    add(@"Breach", @selector(play:)).tag = 4;
    NSMenuItem *chase = add(game == 3 ? @"Stop" : @"Collect Hearts  ·  20 seconds", @selector(play:));
    chase.tag = 3;
    chase.toolTip =
        @"Let the whale catch your pointer to score. Move at least 80 points for the next heart.";
    if ([prefs() objectForKey:@"lastScore"])
        scoreItem = add([NSString stringWithFormat:@"Hearts   Last %ld   Best %ld",
                                                   (long)[prefs() integerForKey:@"lastScore"],
                                                   (long)[prefs() integerForKey:@"bestScore"]],
                        NULL);
    else
        add(@"Move your pointer and the whale will follow", NULL);
    [menu addItem:NSMenuItem.separatorItem];
    add(paused ? @"Show Whale on Desktop" : @"Show in Menu Bar Only", @selector(toggle:));
    add(@"Bring Whale Back", @selector(call:));
    add(@"Align Displays…", @selector(alignDisplays:));
    add(@"Whale Settings…", @selector(options:)).keyEquivalent = @",";
    [menu addItem:NSMenuItem.separatorItem];
    add(@"Quit Drift", @selector(quit:)).keyEquivalent = @"q";
}
- (void)toggleDirect:(id)sender {
    direct = !direct;
    [prefs() setBool:direct forKey:@"direct"];
    [self clearTouch];
}
- (void)play:(NSMenuItem *)item {
    if (aligning)
        [alignWindow close];
    if (item.tag == 4)
        turnSign = 1;
    clickDue = 0;
    if (swimming) {
        [self trigger:item.tag];
        return;
    }
    game = item.tag;
    if (paused) {
        paused = NO;
        [prefs() setBool:NO forKey:@"paused"];
    }
    first = YES;
    [self restart:.08];
}
- (void)activity:(id)sender {
    NSURL *url = [NSWorkspace.sharedWorkspace
        URLForApplicationWithBundleIdentifier:@"com.apple.ActivityMonitor"];
    if (url)
        [NSWorkspace.sharedWorkspace openURL:url];
}
- (void)startClock:(NSMenuItem *)item {
    finished = 0;
    deadline = item.tag ? NSDate.date.timeIntervalSince1970 + item.tag * 60 : 0;
    [self clockLabel];
}
- (void)clockLabel {
    if (!deadline) {
        if (!trend.window && finished == 0)
            return;
        NSString *label = finished > now() ? @"Focus session complete" : @"Focus timer";
        if (![clockItem.title isEqual:label])
            clockItem.title = label;
        return;
    }
    int seconds = ceil(deadline - NSDate.date.timeIntervalSince1970);
    if (seconds <= 0) {
        deadline = 0;
        clockItem.title = @"Focus session complete";
        [status.button setTitle:@"✓"];
        finished = now() + 12;
        if (swimming && !game)
            breath = now() - start;
        return;
    }
    clockItem.title =
        [NSString stringWithFormat:@"Focus   %02d:%02d left", seconds / 60, seconds % 60];
}
- (void)metrics:(NSMenu *)menu {
    mach_port_t host = mach_host_self();
    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &count) == KERN_SUCCESS) {
        double used = ((double)vm.active_count + vm.wire_count + vm.compressor_page_count) *
                      vm_kernel_page_size;
        [menu addItemWithTitle:[NSString stringWithFormat:@"Memory (est.)   %.1f / %.0f GiB",
                                                          used / 1073741824.,
                                                          NSProcessInfo.processInfo.physicalMemory /
                                                              1073741824.]
                        action:NULL
                 keyEquivalent:@""];
    }
    mach_port_deallocate(mach_task_self(), host);
    NSNumber *freeSpace = nil;
    [[NSURL fileURLWithPath:NSHomeDirectory()] getResourceValue:&freeSpace
                                                         forKey:NSURLVolumeAvailableCapacityKey
                                                          error:nil];
    if (freeSpace)
        [menu addItemWithTitle:[NSString stringWithFormat:@"Free space   %.1f GB",
                                                          freeSpace.doubleValue / 1e9]
                        action:NULL
                 keyEquivalent:@""];
    CFTypeRef info = IOPSCopyPowerSourcesInfo();
    if (info) {
        NSArray *sources = CFBridgingRelease(IOPSCopyPowerSourcesList(info));
        for (id src in sources) {
            NSDictionary *d = (__bridge NSDictionary *)IOPSGetPowerSourceDescription(
                info, (__bridge CFTypeRef)src);
            double max = [d[@kIOPSMaxCapacityKey] doubleValue];
            if (max > 0 && [d[@kIOPSTypeKey] isEqual:@kIOPSInternalBatteryType]) {
                [menu addItemWithTitle:[NSString stringWithFormat:@"Battery   %.0f%%   %@",
                                                                  100 *
                                                                      [d[@kIOPSCurrentCapacityKey]
                                                                          doubleValue] /
                                                                      max,
                                                                  [d[@kIOPSIsChargingKey] boolValue]
                                                                      ? @"Charging"
                                                                      : @""]
                                action:NULL
                         keyEquivalent:@""];
                break;
            }
        }
        CFRelease(info);
    }
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
    [self call:nil];
    return NO;
}
- (void)quit:(id)sender {
    [NSApp terminate:nil];
}
- (void)toggle:(id)sender {
    game = 0;
    if (aligning)
        [alignWindow close];
    paused = !paused;
    [prefs() setBool:paused forKey:@"paused"];
    first = YES;
    [self restart:.2];
}
- (void)call:(id)sender {
    paused = YES;
    awake = YES;
    [self toggle:nil];
}
- (NSImage *)thumbnail:(NSInteger)index species:(NSInteger)type {
    Pixel pixels[W * H];
    whale(pixels, -.85, 0, -1, (int)index, 0, (int)type);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CFDataRef data = CFDataCreate(NULL, (UInt8 *)pixels, sizeof pixels);
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    CGImageRef cg = CGImageCreate(W, H, 8, 32, W * 4, cs,
                                  kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst,
                                  provider, NULL, false, kCGRenderingIntentDefault);
    NSImage *im = [[NSImage alloc] initWithCGImage:cg size:NSMakeSize(W, H)];
    CGImageRelease(cg);
    CGDataProviderRelease(provider);
    CFRelease(data);
    CGColorSpaceRelease(cs);
    return im;
}
- (void)preview {
    NSImageView *v = (id)[settings.contentView viewWithTag:123];
    v.image = [self thumbnail:skin species:kind];
    v.alphaValue = opacity;
    v.frame = NSMakeRect(244 - 56 * base, 553 - 30 * base, 112 * base, 60 * base);
}
#include "Login.inc"
- (void)options:(id)sender {
    if (!settings) {
        settings = [[NSWindow alloc]
            initWithContentRect:NSMakeRect(0, 0, 488, 608)
                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                        backing:NSBackingStoreBuffered
                          defer:NO];
        settings.title = @"Drift  ·  Whale Settings";
        settings.releasedWhenClosed = NO;
        [settings center];
        NSView *root = settings.contentView;
        NSView *sky = [[NSView alloc] initWithFrame:NSMakeRect(22, 504, 444, 98)];
        sky.wantsLayer = YES;
        sky.layer.cornerRadius = 14;
        sky.layer.masksToBounds = YES;
        CAGradientLayer *water = [CAGradientLayer layer];
        water.frame = sky.bounds;
        water.colors = @[
            (id)[NSColor colorWithSRGBRed:.34 green:.67 blue:.75 alpha:1].CGColor,
            (id)[NSColor colorWithSRGBRed:.06 green:.18 blue:.33 alpha:1].CGColor
        ];
        [sky.layer addSublayer:water];
        [root addSubview:sky];
        NSImageView *hero = [NSImageView new];
        hero.tag = 123;
        hero.imageScaling = NSImageScaleProportionallyUpOrDown;
        [root addSubview:hero];
        NSArray *rows = @[
            @[
                @"Species", @"species", @[ @"Humpback", @"Orca", @"Sperm whale", @"Beluga" ],
                @[ @0, @1, @2, @3 ]
            ],
            @[
                @"Color", @"skin", @[ @"Deep blue", @"Jade", @"Lilac", @"Coral", @"Glacier" ],
                @[ @0, @1, @2, @3, @4 ]
            ],
            @[
                @"Size", @"size", @[ @"75%", @"100%", @"135%", @"160%" ], @[ @75, @100, @135, @160 ]
            ],
            @[
                @"Opacity", @"alpha", @[ @"55%", @"72%", @"88%", @"100%" ],
                @[ @55, @72, @88, @100 ]
            ],
            @[
                @"Little fish", @"fish", @[ @"While charging", @"Always", @"Never" ],
                @[ @0, @1, @2 ]
            ],
            @[
                @"Swim path", @"lane",
                @[ @"Bottom", @"Near the bottom", @"Top", @"Free swim" ],
                @[ @0, @1, @2, @3 ]
            ],
            @[
                @"Base speed", @"pace", @[ @"Slow  ×0.65", @"Normal  ×1", @"Fast  ×1.4" ],
                @[ @65, @100, @140 ]
            ],
            @[
                @"After crossing", @"interval",
                @[ @"Turn back", @"Rest for 10 seconds", @"Rest for a minute", @"Rest for 3 minutes", @"Rest for 10 minutes" ],
                @[ @0, @10, @65, @180, @600 ]
            ],
            @[
                @"While typing", @"mode", @[ @"Keep swimming", @"Fade", @"Dive" ],
                @[ @0, @1, @2 ]
            ]
        ];
        int y = 465;
        for (NSArray *r in rows) {
            NSTextField *label = [NSTextField labelWithString:r[0]];
            label.frame = NSMakeRect(29, y + 2, 160, 21);
            [root addSubview:label];
            NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(207, y, 255, 27)
                                                              pullsDown:NO];
            popup.identifier = r[1];
            popup.target = self;
            popup.action = @selector(selectOption:);
            [popup addItemsWithTitles:r[2]];
            for (int i = 0; i < popup.numberOfItems; i++) {
                NSMenuItem *item = [popup itemAtIndex:i];
                item.tag = [r[3][i] integerValue];
                if ([r[1] isEqual:@"skin"] || [r[1] isEqual:@"species"]) {
                    NSImage *im = [r[1] isEqual:@"skin"] ? [self thumbnail:i species:0]
                                                         : [self thumbnail:0 species:i];
                    im.size = NSMakeSize(38, 20);
                    item.image = im;
                }
            }
            [popup selectItemWithTag:[prefs() integerForKey:r[1]]];
            [root addSubview:popup];
            y -= 31;
        }
        NSBox *line = [NSBox new];
        line.boxType = NSBoxSeparator;
        line.frame = NSMakeRect(28, 203, 432, 1);
        [root addSubview:line];
        y = 169;
        for (NSArray *r in @[
                 @[ @"Show CPU usage in the menu bar", @"number" ],
                 @[ @"Animate the menu bar whale’s tail", @"animate" ],
                 @[ @"Adjust swim speed to CPU usage and size to memory use", @"react" ]
             ]) {
            NSButton *btn = [NSButton checkboxWithTitle:r[0]
                                                 target:self
                                                 action:@selector(selectOption:)];
            btn.identifier = r[1];
            btn.state = [prefs() boolForKey:r[1]];
            btn.frame = NSMakeRect(28, y, 440, 23);
            [root addSubview:btn];
            y -= 29;
        }
        [self addLoginControls:root];
        NSButton *done = [NSButton buttonWithTitle:@"Done"
                                            target:settings
                                            action:@selector(performClose:)];
        done.keyEquivalent = @"\r";
        done.frame = NSMakeRect(369, 13, 94, 32);
        [root addSubview:done];
    }
    [self refreshLogin:nil];
    [self preview];
    [NSApp activateIgnoringOtherApps:YES];
    [settings makeKeyAndOrderFront:nil];
}
- (void)selectOption:(NSButton *)control {
    NSString *key = control.identifier;
    NSInteger value = [control isKindOfClass:NSPopUpButton.class]
                          ? [(NSPopUpButton *)control selectedItem].tag
                          : control.state;
    [prefs() setInteger:value forKey:key];
    NSInteger previousLane = lane;
    if ([key isEqual:@"mode"])
        [prefs() setBool:value != 0 forKey:@"focus"];
    [self configure];
    depth = 47 * base + rest * 34;
    if (swimming && previousLane != lane && game != 3) {
        game = 0;
        queued = 0;
        sprayImage = nil;
        [self resumeAt:positionNow time:now()];
    }
    [self preview];
    if ([key isEqual:@"animate"] || [key isEqual:@"number"]) {
        [self monitor];
        return;
    }
    focus = 0;
    keyAt = now();
    diving = 0;
    if (swimming) {
        [self sample];
        if ([key isEqual:@"size"])
            scale = target;
    } else if (!paused) {
        first = YES;
        [self restart:.1];
    }
}
@end
int main(void) {
    @autoreleasepool {
        if ([NSProcessInfo.processInfo.arguments containsObject:@"--login-status"]) {
            printf("SMAppService status: %ld\n", (long)SMAppService.mainAppService.status);
            return 0;
        }
        NSApplication *app = NSApplication.sharedApplication;
        Drift *delegate = [Drift new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
