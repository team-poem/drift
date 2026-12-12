- (NSPoint)pointer {
    NSPoint m = NSEvent.mouseLocation;
    if (alignment.side >= 0 && NSPointInRect(m, physical[alignment.side].frame))
        return mapPoint(alignment, m, NO);
    return m;
}
- (NSString *)pairKey {
    NSMutableString *key = [NSMutableString stringWithString:@"alignment-v1"];
    for (int j = 0; j < 2; j++) {
        int i = j ? alignment.side : 1 - alignment.side;
        NSScreen *s = layout[i];
        CGDirectDisplayID display = [s.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        CFUUIDRef uuid = CGDisplayCreateUUIDFromDisplayID(display);
        NSString *name = uuid ? CFBridgingRelease(CFUUIDCreateString(NULL, uuid)) : s.localizedName;
        if (uuid)
            CFRelease(uuid);
        [key appendFormat:@"-%@-%.0fx%.0f-%.0f", name, s.frame.size.width, s.frame.size.height,
                          NSMinY(s.frame) - NSMinY(physical[0].frame)];
    }
    return key;
}
- (void)applyAlignment:(double)offset percent:(double)percent {
    int i = alignment.side;
    if (i < 0)
        return;
    hasAlignment = YES;
    alignment.offset = limit(round(offset), -range, range);
    alignment.ratio = limit(round(percent), 50, 170) / 100.;
    displays[i] = (Display){mapBox(alignment, physical[i].frame, NO),
                            mapBox(alignment, physical[i].safe, NO)};
    Passage seam;
    if (linkScreens(displays[0], displays[1], &seam)) {
        double clearance = fmax(65, 36 * base + 10);
        guideY = round(limit(alignment.center, seam.lo + clearance, seam.hi - clearance));
    }
}
- (void)loadAlignment {
    alignment = (Alignment){.side = -1, .ratio = 1};
    Passage edge;
    if (!sideBySide(physical, countScreens, &edge))
        return;
    alignment.side = edge.dir > 0 ? 1 : 0;
    alignment.edge = edge.edge;
    // Anchor size changes at the actual crossing, independent of the right-hand offset.
    double inset = fmin(92 * MAX(1, base), .5 * (edge.hi - edge.lo));
    alignment.center = round(lane == 2   ? edge.hi - inset
                             : lane == 1 ? (edge.lo + edge.hi) * .5
                                         : edge.lo + inset);
    range = floor(fmin(300, (edge.hi - edge.lo) * .5 - 105));
    NSDictionary *d = [prefs() dictionaryForKey:[self pairKey]];
    double oldCenter = d[@"anchor"] ? [d[@"anchor"] doubleValue] : round((edge.lo + edge.hi) * .5);
    double percent = d ? [d[@"percent"] doubleValue] : 100;
    [self applyAlignment:[d[@"offset"] doubleValue] +
                         (alignment.center - oldCenter) * (percent / 100. - 1)
                 percent:percent];
    hasAlignment = d != nil;
}
- (void)refreshGuides:(id)sender {
    [previewTimer invalidate];
    previewTimer = nil;
    replay.title = @"Preview";
    [self applyAlignment:heightSlider.doubleValue percent:sizeSlider.doubleValue];
    heightSlider.doubleValue = alignment.offset;
    sizeSlider.doubleValue = round(alignment.ratio * 100);
    heightLabel.stringValue = [NSString stringWithFormat:@"%+.0f pt", alignment.offset];
    sizeLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", alignment.ratio * 100];
    pitch = 0;
    // The same rendering path as regular swimming, frozen at the boundary.
    whale(ocean->pixels, -.65, 0, -1, (int)skin, 0, (int)kind);
    [ocean paint];
    [self present:NSMakeRect(alignment.edge - W, guideY - H, 2 * W, 2 * H) alpha:1];
    for (int i = 0; i < 2; i++) {
        NSPanel *guide = guides[i];
        if (!guide) {
            guide = newPanel();
            guides[i] = guide;
            guide.contentView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 190, 180)];
            guide.contentView.wantsLayer = YES;
            for (int k = 0; k < 3; k++) {
                CALayer *bar = [CALayer layer];
                bar.cornerRadius = 1;
                bar.backgroundColor =
                    (k == 1 ? NSColor.systemYellowColor : NSColor.cyanColor).CGColor;
                bar.shadowColor = NSColor.blackColor.CGColor;
                bar.shadowOpacity = 1;
                bar.shadowRadius = 2;
                bar.shadowOffset = CGSizeZero;
                [guide.contentView.layer addSublayer:bar];
            }
        }
        BOOL rightSide = i == alignment.side;
        double mid =
            rightSide ? mapPoint(alignment, NSMakePoint(alignment.edge, guideY), YES).y : guideY;
        double gap = 32 * (rightSide ? alignment.ratio : 1);
        [guide
            setFrame:NSMakeRect(alignment.edge + (rightSide ? 0 : -210), round(mid) - 60, 210, 120)
             display:NO];
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (int k = 0; k < 3; k++) {
            CALayer *bar = guide.contentView.layer.sublayers[k];
            bar.frame = NSMakeRect(0, 59 + round((k - 1) * gap), 210, 2);
        }
        [CATransaction commit];
        if (!guide.visible)
            [guide orderFrontRegardless];
    }
}
- (void)nudge:(NSButton *)b {
    if (b.tag == 0) {
        heightSlider.doubleValue = 0;
        sizeSlider.doubleValue = 100;
    } else if (labs(b.tag) == 1)
        heightSlider.doubleValue += b.tag;
    else
        sizeSlider.doubleValue += b.tag / 2;
    [self refreshGuides:nil];
}
- (void)saveAlignment:(id)sender {
    [prefs() setObject:@{
        @"anchor" : @(alignment.center),
        @"offset" : @(alignment.offset),
        @"percent" : @(round(alignment.ratio * 100))
    }
                forKey:[self pairKey]];
    [alignWindow close];
}
- (void)windowWillClose:(NSNotification *)note {
    if (note.object != alignWindow)
        return;
    for (int i = 0; i < 2; i++) {
        [guides[i] orderOut:nil];
        guides[i] = nil;
    }
    [previewTimer invalidate];
    previewTimer = nil;
    aligning = NO;
    first = YES;
    game = 0;
    [self restart:.25];
}
- (void)alignDisplays:(id)sender {
    if (aligning) {
        [alignWindow makeKeyAndOrderFront:nil];
        return;
    }
    [self layoutDisplays];
    if (alignment.side < 0 || [self blocked]) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Check your display layout";
        alert.informativeText = @"Extend your desktop across two side-by-side displays with "
                                @"at least 240 points of vertical overlap. Exit full screen first.";
        [alert runModal];
        return;
    }
    aligning = YES;
    [self restart:0];
    alignWindow =
        [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 460, 300)
                                    styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    alignWindow.title = @"Drift  ·  Align Displays";
    alignWindow.delegate = self;
    alignWindow.releasedWhenClosed = NO;
    NSView *root = alignWindow.contentView;
    NSTextField * (^label)(NSString *, int, int, int) =
        ^NSTextField *(NSString *text, int xx, int y, int w) {
          NSTextField *l = [NSTextField labelWithString:text];
          l.frame = NSMakeRect(xx, y, w, 20);
          [root addSubview:l];
          return l;
        };
    NSTextField *title = label(
        [NSString stringWithFormat:@"Right display  ·  %@", [layout[alignment.side] localizedName]],
        22, 262, 415);
    title.font = [NSFont boldSystemFontOfSize:15];
    label(@"If the whale sits lower on the right, press ↑. If higher, press ↓.", 22, 228, 420);
    label(@"Line up the yellow guides, then preview both directions.", 22, 206, 420);
    NSButton * (^btn)(NSString *, int, int, int, SEL, int) =
        ^NSButton *(NSString *t, int xx, int y, int w, SEL sel, int tag) {
          NSButton *b = [NSButton buttonWithTitle:t target:self action:sel];
          b.tag = tag;
          b.frame = NSMakeRect(xx, y, w, 30);
          [root addSubview:b];
          return b;
        };
    for (int i = 0; i < 2; i++) {
        int y = 161 - 46 * i;
        label(i ? @"Size" : @"Height", 22, y, 48);
        btn(i ? @"−" : @"↓", 65, y - 5, 40, @selector(nudge:), i ? -2 : -1);
        NSSlider *slider = [NSSlider sliderWithValue:i ? 100 * alignment.ratio : alignment.offset
                                            minValue:i ? 50 : -range
                                            maxValue:i ? 170 : range
                                              target:self
                                              action:@selector(refreshGuides:)];
        slider.frame = NSMakeRect(113, y, 195, 22);
        slider.continuous = YES;
        [root addSubview:slider];
        btn(i ? @"+" : @"↑", 314, y - 5, 40, @selector(nudge:), i ? 2 : 1);
        NSTextField *value = label(@"", 364, y, 80);
        value.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightMedium];
        if (i) {
            sizeLabel = value;
            sizeSlider = slider;
        } else {
            heightLabel = value;
            heightSlider = slider;
        }
    }
    label(@"Drift saves this layout without changing your Mac’s display settings.", 22, 70, 420)
        .font = [NSFont systemFontOfSize:11];
    btn(@"Reset", 16, 17, 90, @selector(nudge:), 0);
    replay = btn(@"Preview", 110, 17, 145, @selector(playPreview:), 0);
    NSButton *cancel = btn(@"Cancel", 270, 17, 80, @selector(performClose:), 0);
    cancel.target = alignWindow;
    cancel.keyEquivalent = @"\e";
    btn(@"Save", 354, 17, 90, @selector(saveAlignment:), 0).keyEquivalent = @"\r";
    NSRect area = physical[1 - alignment.side].safe;
    [alignWindow setFrameOrigin:NSMakePoint(round(NSMidX(area) - 230), round(NSMidY(area) - 155))];
    [self refreshGuides:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [alignWindow makeKeyAndOrderFront:nil];
}

- (void)playPreview:(id)sender {
    if (previewTimer) {
        [self refreshGuides:nil];
        return;
    }
    for (int j = 0; j < 2; j++)
        [guides[j] orderOut:nil];
    previewStart = now();
    replay.title = @"Show guides";
    previewTimer = [NSTimer scheduledTimerWithTimeInterval:1. / 18
                                                    target:self
                                                  selector:@selector(drawPreview:)
                                                  userInfo:nil
                                                   repeats:YES];
    [self drawPreview:previewTimer];
}
- (void)drawPreview:(NSTimer *)sender {
    double elapsed = now() - previewStart;
    if (elapsed >= 8) {
        [self refreshGuides:nil];
        return;
    }
    int i = elapsed < 4 ? 1 - alignment.side : alignment.side;
    Display a = displays[i], b = displays[1 - i];
    Passage p;
    if (!linkScreens(a, b, &p)) {
        [self refreshGuides:nil];
        return;
    }
    p.calibrated = YES;
    p.crossingY = guideY;
    double distance = (fmod(elapsed, 4) - 2) * 85 * base;
    double len = NSMidX(b.safe) - NSMidX(a.safe);
    double u = (p.edge + p.dir * distance - NSMidX(a.safe)) / len;
    NSPoint pt = crossing(a, b, p, u, lane, 47 * base + 17, base, 0);
    pitch =
        pitchForStep(pt, crossing(a, b, p, u + 1 / fabs(len), lane, 47 * base + 17, base, 0), p);
    whale(ocean->pixels, elapsed * 2, 0, -1, (int)skin, 0, (int)kind);
    if (p.dir > 0)
        for (int j = 0; j < H; j++)
            for (int k = 0; k < W / 2; k++) {
                Pixel *r = ocean->pixels + j * W;
                Pixel tmp = r[k];
                r[k] = r[W - 1 - k];
                r[W - 1 - k] = tmp;
            }
    [ocean paint];
    [self present:NSMakeRect(round(pt.x) - W * base * .5, round(pt.y) - H * base * .5, W * base,
                             H * base)
            alpha:1];
}
