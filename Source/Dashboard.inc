- (void)updateStats {
    mach_port_t host = mach_host_self();
    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &count) == KERN_SUCCESS) {
        dashboard->used = ((double)vm.active_count + vm.wire_count + vm.compressor_page_count) *
                          vm_kernel_page_size / 1073741824.;
        dashboard->total = NSProcessInfo.processInfo.physicalMemory / 1073741824.;
    }
    mach_port_deallocate(mach_task_self(), host);
    if (now() > refreshHardware) {
        refreshHardware = now() + 5;
        NSNumber *available = nil;
        [[NSURL fileURLWithPath:NSHomeDirectory()] getResourceValue:&available
                                                             forKey:NSURLVolumeAvailableCapacityKey
                                                              error:nil];
        dashboard->space = available ? [NSString stringWithFormat:@"%.1f GB free",
                                                                  available.doubleValue / 1e9]
                                     : nil;
        dashboard->battery = nil;
        CFTypeRef info = IOPSCopyPowerSourcesInfo();
        if (info) {
            NSArray *sources = CFBridgingRelease(IOPSCopyPowerSourcesList(info));
            for (id src in sources) {
                NSDictionary *d = (__bridge NSDictionary *)IOPSGetPowerSourceDescription(
                    info, (__bridge CFTypeRef)src);
                double cap = [d[@kIOPSMaxCapacityKey] doubleValue];
                if (cap > 0 && [d[@kIOPSTypeKey] isEqual:@kIOPSInternalBatteryType]) {
                    dashboard->battery = [NSString
                        stringWithFormat:@"%@  %.0f%%",
                                         [d[@kIOPSIsChargingKey] boolValue] ? @"Charging"
                                                                            : @"Battery",
                                         100 * [d[@kIOPSCurrentCapacityKey] doubleValue] / cap];
                    break;
                }
            }
            CFRelease(info);
        }
    }
    NSInteger left = MAX(0, (NSInteger)ceil(deadline - NSDate.date.timeIntervalSince1970));
    timerButton.title =
        left ? [NSString stringWithFormat:@"%02ld:%02ld", (long)left / 60, (long)left % 60]
             : @"Focus";
    dashboard.needsDisplay = YES;
}
- (void)buildDashboard {
    popover = [NSPopover new];
    popover.animates = NO;
    popover.delegate = self;
    popover.behavior = NSPopoverBehaviorTransient;
    dashboard = [[Dashboard alloc] initWithFrame:NSMakeRect(0, 0, 360, 507)];
    dashboard->cpu = trend;
    dashboard->net = &traffic;
    NSViewController *vc = [NSViewController new];
    vc.view = dashboard;
    popover.contentViewController = vc;
    NSButton * (^make)(NSString *, NSString *, int, int, int, int) =
        ^NSButton *(NSString *title, NSString *symbol, int tag, int left, int top, int width) {
          NSButton *b =
              [NSButton buttonWithTitle:title target:self action:@selector(dashboardAction:)];
          b.tag = tag;
          b.frame = NSMakeRect(left + 2, top, width - 4, 34);
          b.bezelStyle = NSBezelStyleRounded;
          b.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
          b.imagePosition = title.length ? NSImageLeft : NSImageOnly;
          b.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
          [dashboard addSubview:b];
          return b;
        };
    make(@"Feed", @"fish", 1, 10, 414, 78);
    make(@"Jump", @"water.waves", 2, 90, 414, 78);
    chaseButton = make(@"Hearts", @"heart", 3, 170, 414, 112);
    moreButton = make(@"", @"ellipsis", 4, 284, 414, 66);
    moreButton.accessibilityLabel = @"More";
    moreButton.toolTip = @"More actions, display alignment, and quit";
    timerButton = make(@"Focus", @"timer", 5, 10, 466, 87);
    timerButton.toolTip = @"Focus timer";
    visibilityButton = make(@"Hide", @"eye.slash", 6, 98, 466, 74);
    make(@"Settings", @"gearshape", 7, 173, 466, 90);
    make(@"Monitor", @"waveform.path.ecg", 8, 264, 466, 86).toolTip = @"Open Activity Monitor";
    [dashboard addToolTipRect:NSMakeRect(12, 255, 336, 37) owner:self userData:NULL];
}
- (NSString *)view:(NSView *)view
    stringForToolTip:(NSToolTipTag)tag
               point:(NSPoint)point
            userData:(void *)data {
    return @"Total traffic across active en interfaces. Both charts use the same scale.";
}
- (void)popoverDidClose:(NSNotification *)n {
    if (n.object != popover)
        return;
    dashboard = nil;
    popover = nil;
    timerButton = nil;
    chaseButton = nil;
    visibilityButton = nil;
    moreButton = nil;
}
- (void)openDashboard:(id)sender {
    if (popover.shown) {
        [popover close];
        return;
    }
    if (NSApp.currentEvent.type == NSEventTypeRightMouseUp ||
        (NSApp.currentEvent.modifierFlags & NSEventModifierFlagControl)) {
        [quickMenu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, 0) inView:status.button];
        return;
    }
    if (!popover)
        [self buildDashboard];
    dashboard->whaleIcon = [self thumbnail:skin species:kind];
    dashboard->species = @[ @"Humpback", @"Orca", @"Sperm whale", @"Beluga" ][kind];
    dashboard->resting = paused;
    visibilityButton.title = paused ? @"Show" : @"Hide";
    visibilityButton.image = [NSImage imageWithSystemSymbolName:paused ? @"eye" : @"eye.slash"
                                       accessibilityDescription:nil];
    chaseButton.title = game == 3 ? @"Stop" : @"Hearts";
    refreshHardware = 0;
    [self updateStats];
    [popover showRelativeToRect:status.button.bounds
                         ofView:status.button
                  preferredEdge:NSRectEdgeMinY];
}
- (void)dashboardAction:(NSButton *)button {
    if (button.tag == 4 || button.tag == 5) {
        [self menuNeedsUpdate:quickMenu];
        NSMenu *submenu = [NSMenu new];
        if (button.tag == 5) {
            for (NSMenuItem *choice in clockItem.submenu.itemArray)
                [submenu addItem:[choice copy]];
        } else {
            for (NSMenuItem *item in quickMenu.itemArray) {
                if (item.action == @selector(quit:))
                    [submenu addItem:NSMenuItem.separatorItem];
                if (item.action == @selector(quit:) || item.action == @selector(call:) ||
                    item.action == @selector(alignDisplays:) ||
                    (item.action == @selector(play:) && item.tag == 4) ||
                    item.action == @selector(toggleDirect:) || item.submenu == helpMenu ||
                    item == scoreItem)
                    [submenu addItem:[item copy]];
            }
        }
        [submenu popUpMenuPositioningItem:nil
                               atLocation:NSMakePoint(0, NSMaxY(button.bounds))
                                   inView:button];
        [popover close];
        return;
    }
    NSInteger action = button.tag;
    [popover close];
    switch (action) {
    case 1:
    case 2:
    case 3:
        [self play:(id)button];
        break;
    case 6:
        [self toggle:nil];
        break;
    case 7:
        [self options:nil];
        break;
    case 8:
        [self activity:nil];
        break;
    }
}
