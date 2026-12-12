- (void)setCadence:(BOOL)fast {
    highCadence = game == 2 || game == 4;
    BOOL low = NSProcessInfo.processInfo.lowPowerModeEnabled ||
               NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    double interval = 1. / ((game == 2 || game == 4) ? (low ? 30 : 60)
                            : fast                   ? (low ? 18 : 30)
                                                     : (low ? 10 : 18));
    if (timer.valid && timer.timeInterval == interval)
        return;
    [timer invalidate];
    timer = [NSTimer timerWithTimeInterval:interval
                                    target:self
                                  selector:@selector(frame:)
                                  userInfo:nil
                                   repeats:YES];
    timer.tolerance = .003;
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
}
- (void)clearTouch {
    touch = (Gesture){0};
    holding = dragging = NO;
    clickDue = hoverUntil = loveUntil = returnStart = 0;
    look = 0;
    queued = 0;
    for (int i = 0; i < countScreens; i++)
        windows[i].ignoresMouseEvents = YES;
}
- (void)resumeAt:(NSPoint)point time:(double)t {
    screenIndex = [self screenAt:point];
    sea = displays[screenIndex].safe;
    priorScreen = -1;
    if (lane == 3) {
        [self roamFrom:point];
        returnStart = 0;
        hoverUntil = t + .65;
        focus = diving = 0;
        return;
    }
    if (countScreens > 1)
        [self chooseNext];
    else
        next = -1;
    x = right ? point.x - NSMinX(sea) : NSMaxX(sea) - point.x;
    entering = next >= 0;
    if (next >= 0 && !pass.vertical && x > sea.size.width * .5) {
        travel = fmin(length * .95, x - sea.size.width * .5);
        entering = NO;
    }
    // Ease out of a drop or a chase without changing the first displayed point.
    returnFrom = point;
    returnStart = t;
    returnDuration =
        limit(.9 + fabs(point.y - laneY(displays[screenIndex], lane, depth)) / 240., 1.2, 5.5);
    focus = 0;
    diving = 0;
}
- (void)trigger:(NSInteger)action {
    if (game == 3) {
        [self resumeAt:positionNow time:now()];
        game = 0;
        if (action == 3)
            return;
    }
    if (game) {
        if (action != game)
            queued = action;
        return;
    }
    game = action;
    playStart = now();
    focus = 0;
    diving = 0;
    resultUntil = 0;
    touch = (Gesture){0};
    hoverUntil = 0;
    if (action == 3) {
        screenIndex = [self screenAt:positionNow];
        sea = displays[screenIndex].safe;
        chaseX = positionNow.x - NSMinX(sea);
        chaseY = positionNow.y - NSMinY(sea);
        score = 0;
        heartUntil = 0;
        returnStart = 0;
    }
    if (action == 2 || action == 4) {
        impactSet = NO;
        if (action == 4 && !turnSign)
            turnSign = 1;
        NSRect area = displays[[self screenAt:positionNow]].safe;
        double up = NSMaxY(area) - positionNow.y - 56 * scale,
               down = positionNow.y - NSMinY(area) - 56 * scale;
        jumpHeight = up >= 85 ? fmin((action == 4 ? 164 : 109) * base, up)
                              : -fmin((action == 4 ? 142 : 96) * base, fmax(0, down));
    }
}
- (void)whaleEvent:(NSEvent *)event {
    if (!swimming || aligning)
        return;
    [self handleTouch:event.type
                point:[self pointer]
               option:(event.modifierFlags & NSEventModifierFlagOption) != 0
                 time:now()];
}
- (void)handleTouch:(NSEventType)type point:(NSPoint)m option:(BOOL)option time:(double)t {
    if (type == NSEventTypeLeftMouseDown) {
        if (!option || game || !direct)
            return;
        holding = YES;
        dragging = NO;
        pressed = m;
        grabbed = positionNow;
        doubleTap = clickDue > t;
        clickDue = 0;
    } else if (holding) {
        if (hypot(m.x - pressed.x, m.y - pressed.y) > 4)
            dragging = YES;
        if (type == NSEventTypeLeftMouseUp) {
            holding = NO;
            if (dragging) {
                dragging = NO;
                NSPoint end = NSMakePoint(grabbed.x + m.x - pressed.x, grabbed.y + m.y - pressed.y);
                NSRect area = displays[[self screenAt:m]].safe;
                end.x = limit(end.x, NSMinX(area) + W * scale * .5, NSMaxX(area) - W * scale * .5);
                end.y = limit(end.y, NSMinY(area) + H * scale * .5, NSMaxY(area) - H * scale * .5);
                [self resumeAt:end time:t];
                if (lane != 3)
                    returnStart = t + 1.1;
                hoverUntil = t + 1.4;
            } else if (doubleTap)
                [self trigger:2];
            else
                clickDue = t + NSEvent.doubleClickInterval;
        }
    }
}
- (double)gestures:(NSPoint)m time:(double)t delta:(double)dt {
    BOOL option = (NSEvent.modifierFlags & NSEventModifierFlagOption) != 0;
#ifdef DRIFT_TEST
    option = mockOption;
#endif
    if (holding && !(NSEvent.pressedMouseButtons & 1))
        [self handleTouch:NSEventTypeLeftMouseUp point:m option:option time:t];
    if (clickDue && t >= clickDue) {
        clickDue = 0;
        [self trigger:1];
    }
    double dx = (m.x - positionNow.x) / scale, dy = (m.y - positionNow.y) / scale;
    BOOL onBody = fabs(dx) < 52 && fabs(dy) < 22;
    BOOL armed = direct && option && onBody && !game;
    for (int i = 0; i < countScreens; i++) {
        BOOL ignore = !(armed || holding);
        if (windows[i] && windows[i].ignoresMouseEvents != ignore)
            windows[i].ignoresMouseEvents = ignore;
    }
    if (direct && !holding && !game && !clickDue && !(NSEvent.pressedMouseButtons & 1)) {
        int action = observe(&touch, dx, dy, t, dt);
        if (touch.hover >= .98)
            hoverUntil = t + .45;
        if (action == Pat) {
            loveUntil = t + 1.35;
            hoverUntil = t + .7;
        }
        if (action == Spin) {
            turnSign = touch.spinDirection;
            [self trigger:4];
        }
    } else
        touch = (Gesture){0};
    BOOL engaged = armed || holding || clickDue || hoverUntil > t || loveUntil > t;
    look += ((engaged && !game ? 1 : 0) - look) * fmin(1, dt * 8);
    if (engaged || game) {
        focus = 0;
        diving = 0;
    }
    BOOL fast = game || holding || loveUntil > t || returnStart || fabs(touch.angleSum) > 1;
    if (fast != quick || (game == 2 || game == 4) != highCadence) {
        quick = fast;
        [self setCadence:fast];
    }
    if (holding || armed || clickDue || hoverUntil > t)
        return 0;
    if (touch.hover > 0)
        return .02;
    if (fabs(touch.angleSum) > 1)
        return .15;
    return 1;
}
