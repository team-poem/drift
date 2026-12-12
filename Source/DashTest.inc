- (void)testDash {
    [self openDashboard:nil];
    [self performSelector:@selector(captureDash) withObject:nil afterDelay:.25];
}
- (void)captureDash {
    assert(popover.shown);
    fprintf(stderr, "Traffic count %d, n=%d, down=%s, up=%s\n", traffic.count, traffic.n,
            rateText(traffic.down[MAX(0, traffic.n - 1)]).UTF8String,
            rateText(traffic.up[MAX(0, traffic.n - 1)]).UTF8String);
    for (NSButton *b in dashboard.subviews)
        fprintf(stderr, "%s fit %.1f width %.1f\n", b.title.UTF8String, b.fittingSize.width,
                b.frame.size.width);
    for (int i = 0; i < 2; i++) {
        dashboard.appearance =
            [NSAppearance appearanceNamed:i ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        [dashboard display];
        NSBitmapImageRep *rep = [dashboard bitmapImageRepForCachingDisplayInRect:dashboard.bounds];
        [dashboard cacheDisplayInRect:dashboard.bounds toBitmapImageRep:rep];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
            writeToFile:[NSString stringWithFormat:@"dashboard%d.png", i]
             atomically:YES];
    }
    [popover close];
    [self performSelector:@selector(testReopen) withObject:nil afterDelay:.2];
}
- (void)testReopen {
    fprintf(stderr, "after close shown=%d, allocated=%d\n", popover.shown, dashboard != nil);
    assert(!popover.shown);
    [self openDashboard:nil];
    [self performSelector:@selector(testAction) withObject:nil afterDelay:.2];
}
- (void)testAction {
    assert(popover.shown && dashboard);
    dashboard->cursor = NSMakePoint(119, 345);
    [dashboard display];
    assert([dashboard hoverIndex:NSMakeRect(26, 327, 136, 41) count:traffic.n] >= 0);
    [chaseButton performClick:nil];
    assert(game == 3);
    fprintf(stderr, "reopen + hover + quick play passed\n");
    [NSApp terminate:nil];
}
