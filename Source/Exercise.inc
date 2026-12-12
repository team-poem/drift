- (void)exercise {
    [self menuNeedsUpdate:quickMenu];
    for (NSMenuItem *i in quickMenu.itemArray)
        fprintf(stderr, "%s  ", i.title.UTF8String);
    assert(trend->n > 0);
    assert([NSWorkspace.sharedWorkspace
        URLForApplicationWithBundleIdentifier:@"com.apple.ActivityMonitor"]);
    assert(countScreens > 0);
    if (alignment.side >= 0) {
        [self alignDisplays:nil];
        assert(aligning && guides[0].visible && guides[1].visible);
        assert(!swimming && windows[0].visible && windows[1].visible);
        for (NSView *v in alignWindow.contentView.subviews)
            if ([v isKindOfClass:NSTextField.class]) {
                NSTextField *t = (id)v;
                if (t.fittingSize.width > t.frame.size.width + 1)
                    fprintf(stderr, "Long label %s %.0f\n", t.stringValue.UTF8String,
                            t.fittingSize.width);
            }
        int r = alignment.side;
        double baseline[2];
        for (int t = 0; t < 2; t++) {
            heightSlider.doubleValue = t ? 0 : -18;
            sizeSlider.doubleValue = 100;
            [self refreshGuides:nil];
            [self playPreview:nil];
            for (int dir = 0; dir < 2; dir++) {
                previewStart = now() - 2 - 4 * dir;
                [self drawPreview:nil];
                for (int k = 0; k < 2; k++) {
                    NSPanel *w = windows[k];
                    double y =
                        NSMinY(w.frame) + w.contentView.layer.sublayers.firstObject.position.y;
                    if (!t && !dir)
                        baseline[k] = y;
                    assert(fabs(y - baseline[k] - (t && k == r ? 18 : 0)) < .51);
                    fprintf(stderr, "\npreview %d dir %d screen %d y %.1f", t, dir, k, y);
                }
            }
            [self refreshGuides:nil];
        }
        heightSlider.doubleValue = 24;
        sizeSlider.doubleValue = 82;
        [self refreshGuides:nil];
        assert(alignment.offset == 24 && alignment.ratio == .82);
        int side = alignment.side;
        assert(NSMidY(guides[side].frame) - NSMidY(guides[1 - side].frame) == 24);
        CALayer *sprite = windows[side].contentView.layer.sublayers.firstObject;
        assert(fabs(sprite.bounds.size.width - 2 * W * .82) < .1);
        [self saveAlignment:nil];
        assert(!aligning);
        [self layoutDisplays];
        assert(alignment.offset == 24 && alignment.ratio == .82);
        [self alignDisplays:nil];
        heightSlider.doubleValue = -20;
        [self refreshGuides:nil];
        [alignWindow close];
        [self layoutDisplays];
        assert(alignment.offset == 24);
        fprintf(stderr, "\nCalibration saved and reloaded, cancel OK\n");
        [prefs() removeObjectForKey:[self pairKey]];
        [self layoutDisplays];
        assert(alignment.ratio == 1);
        [timer invalidate];
        [self begin:nil];
    }

    if (alignment.side >= 0)
        [self applyAlignment:24 percent:82];
    for (int i = 0; i < countScreens; i++) {
        for (int j = 0; j < countScreens; j++) {
            Passage p;
            if (!linkScreens(displays[i], displays[j], &p))
                continue;
            screenIndex = i;
            sea = displays[i].safe;
            priorScreen = -1;
            [self chooseNext];
            if (next != j)
                continue;
            entering = NO;
            game = 0;
            start = now() - 2;
            last = now();
            travel = fabs((p.vertical ? laneY(displays[i], lane, depth) : NSMidX(sea)) - p.edge);
            [self frame:nil];
            assert(windows[i].visible && windows[j].visible);
            for (int k = 0; k < 2; k++) {
                NSPanel *w = windows[k == 0 ? i : j];
                assert(w.ignoresMouseEvents && !w.keyWindow);
                CALayer *l = w.contentView.layer.sublayers.firstObject;
                assert(l.contents && w.contentView.layer.masksToBounds);
                fprintf(stderr, "\n%d -> %d: %.1fx frame %s sprite %s", i, j, w.backingScaleFactor,
                        NSStringFromRect(w.frame).UTF8String, NSStringFromRect(l.frame).UTF8String);
            }
            if (alignment.side >= 0) {
                NSPoint centers[2];
                for (int k = 0; k < 2; k++) {
                    CALayer *body = windows[k].contentView.layer.sublayers.firstObject;
                    centers[k] = NSMakePoint(NSMinX(windows[k].frame) + body.position.x,
                                             NSMinY(windows[k].frame) + body.position.y);
                    if (k == alignment.side)
                        centers[k] = mapPoint(alignment, centers[k], NO);
                }
                assert(hypot(centers[0].x - centers[1].x, centers[0].y - centers[1].y) < 1);
            }
            chaseX = sea.size.width * .5;
            chaseY = 80;
            NSPoint m = NSMakePoint(NSMidX(displays[j].safe), NSMidY(displays[j].safe));
            score = 0;
            heartUntil = 0;
            for (int z = 0; z < 390; z++)
                [self follow:m age:z * .05 dt:.05];
            assert(screenIndex == j && score > 0);
        }
    }
    [self options:nil];
    int rows = 0;
    for (NSView *v in settings.contentView.subviews)
        if ([v isKindOfClass:NSPopUpButton.class]) {
            NSPopUpButton *p = (id)v;
            rows++;
            assert(p.selectedItem);
            if ([p.identifier isEqual:@"species"]) {
                assert(p.numberOfItems == 4);
                for (NSMenuItem *i in p.itemArray)
                    assert(i.image);
            }
        }
    assert(rows == 9);
    assert(loginToggle.action == @selector(changeLogin:));
    [self showLoginStatus:SMAppServiceStatusEnabled];
    assert(loginToggle.state == NSControlStateValueOn && loginSettings.hidden);
    [self showLoginStatus:SMAppServiceStatusRequiresApproval];
    assert(loginToggle.state == NSControlStateValueMixed && !loginSettings.hidden);
    [self showLoginStatus:SMAppServiceStatusNotRegistered];
    assert(loginToggle.state == NSControlStateValueOff && loginSettings.hidden);
    [self refreshLogin:nil];
    fprintf(stderr, "login UI states passed, service=%ld\n",
            (long)SMAppService.mainAppService.status);
    [settings close];
    NSMenuItem *item = [NSMenuItem new];
    item.tag = 25;
    [self startClock:item];
    [self sampleCPU];
    assert(deadline > 0);
    fprintf(stderr, "\nTimer %s\n", status.button.title.UTF8String);
    deadline = NSDate.date.timeIntervalSince1970 - 1;
    [self sampleCPU];
    assert(!deadline && finished > now());
    // Exercise the same view callbacks and recognizer used by the overlay.
    direct = YES;
    [self clearTouch];
    double t = now();
    NSPoint m = positionNow;
    for (int j = 0; j < 22; j++)
        [self gestures:m time:t + j * .05 delta:.05];
    assert(hoverUntil > t + 1 && look > .2);
    for (int j = 0; j < 40; j++)
        [self gestures:NSMakePoint(m.x + 32 * scale * sin(j * .25), m.y)
                  time:t + 1.1 + j * .035
                 delta:.035];
    assert(loveUntil > t + 2.4);
    [self clearTouch];
    for (int j = 0; j <= 36 && !game; j++)
        [self gestures:NSMakePoint(m.x + 72 * scale * cos(j * .18), m.y + 72 * scale * sin(j * .18))
                  time:t + j * .035
                 delta:.035];
    assert(game == 4 && turnSign == 1);
    game = 0;
    [self clearTouch];
    mockOption = YES;
    [self gestures:m time:t delta:.05];
    assert(!panel.ignoresMouseEvents && [panel.contentView isKindOfClass:WhaleSurface.class]);
    for (int j = 0; j < 2; j++) {
        NSEvent *e =
            [NSEvent mouseEventWithType:j ? NSEventTypeLeftMouseUp : NSEventTypeLeftMouseDown
                               location:NSMakePoint(NSMidX(panel.contentView.bounds),
                                                    NSMidY(panel.contentView.bounds))
                          modifierFlags:NSEventModifierFlagOption
                              timestamp:now()
                           windowNumber:panel.windowNumber
                                context:nil
                            eventNumber:100 + j
                             clickCount:1
                               pressure:j ? 0 : 1];
        [panel sendEvent:e];
        assert(holding == !j);
    }
    assert(clickDue > 0 && !panel.keyWindow);
    clickDue = 0;
    mockOption = NO;
    [self gestures:m time:t delta:.05];
    assert(panel.ignoresMouseEvents);
    [self handleTouch:NSEventTypeLeftMouseDown point:m option:NO time:t];
    assert(!holding);
    for (int n = 1; n <= 2; n++) {
        for (int j = 0; j < n; j++) {
            [self handleTouch:NSEventTypeLeftMouseDown point:m option:YES time:t + .05 * j];
            [self handleTouch:NSEventTypeLeftMouseUp point:m option:YES time:t + .05 * j + .02];
        }
        if (n == 1) {
            assert(clickDue && !game);
            [self gestures:m time:t + 2 delta:.03];
        }
        assert(game == n);
        game = 0;
    }
    NSPoint drop = NSMakePoint(NSMidX(sea), NSMidY(sea));
    [self handleTouch:NSEventTypeLeftMouseDown point:m option:YES time:t];
    [self handleTouch:NSEventTypeLeftMouseDragged point:drop option:YES time:t + .1];
    assert(dragging);
    [self handleTouch:NSEventTypeLeftMouseUp point:drop option:NO time:now()];
    [self frame:nil];
    assert(hypot(positionNow.x - drop.x, positionNow.y - drop.y) < 1 && !holding && !clickDue);
    fprintf(stderr, "\nhover, stroke, circle, option gate, single, double and drop OK\n");
    returnStart = now() - 10;
    [self frame:nil];
    for (int i = 1; i <= 4; i++) {
        item.tag = i;
        NSPoint before = positionNow;
        double oldStart = start;
        [self play:item];
        assert(game == i && swimming && start == oldStart && panel.visible);
        double maxDelta = 0;
        BOOL waterSeen = NO;
        for (int j = 0; j < 660 && game; j++) {
            playStart = now() - j / 30.;
            last = now() - 1. / 30;
            [self frame:nil];
            double delta = hypot(positionNow.x - before.x, positionNow.y - before.y);
            maxDelta = fmax(maxDelta, delta);
            waterSeen |= sprayImage != nil;
            assert(panel.visible && swimming && start == oldStart && delta < 32);
            before = positionNow;
        }
        assert(!game);
        if (i == 2 || i == 4)
            assert(waterSeen);
        if (i == 3)
            assert(score > 2);
        [self frame:nil];
        assert(hypot(positionNow.x - before.x, positionNow.y - before.y) < 10);
        fprintf(stderr, "action %d max step %.1f, window stayed visible\n", i, maxDelta);
    }
    [self menuNeedsUpdate:quickMenu];
    [self menuNeedsUpdate:quickMenu];
    lane = 3;
    speed = 90;
    [self roamFrom:positionNow];
    NSPoint prevPoint = positionNow;
    unsigned visited = 0;
    double low = 1e9, high = -1e9;
    for (int j = 0; j < 30000; j++) {
        NSPoint p = [self roam:.025];
        BOOL inside = NO;
        for (int k = 0; k < countScreens; k++)
            if (NSPointInRect(p, displays[k].frame)) {
                inside = YES;
                visited |= (1u << k);
            }
        assert(inside && hypot(p.x - prevPoint.x, p.y - prevPoint.y) < 3.0);
        low = fmin(low, p.y);
        high = fmax(high, p.y);
        prevPoint = p;
    }
    fprintf(stderr, "free swim 30000 samples, display mask %u, vertical range %.0f pt\n", visited,
            high - low);
    if (countScreens == 2 && alignment.side >= 0)
        assert(visited == 3);
    [NSApp terminate:nil];
}
