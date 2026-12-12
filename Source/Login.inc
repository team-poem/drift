- (void)openLoginSettings:(id)sender {
    [SMAppService openSystemSettingsLoginItems];
}
- (void)showLoginStatus:(SMAppServiceStatus)state {
    BOOL pending = state == SMAppServiceStatusRequiresApproval;
    loginToggle.allowsMixedState = pending;
    loginToggle.state = pending ? NSControlStateValueMixed :
        state == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    loginSettings.hidden = !pending && state != SMAppServiceStatusNotFound;
    loginNote.stringValue = pending ? @"Allow Drift in System Settings to open it at login." :
        state == SMAppServiceStatusEnabled ? @"Drift will appear in the menu bar next time you log in." :
        state == SMAppServiceStatusNotFound ? @"If this doesn’t work, add Drift in Login Items." :
        @"Open Drift when you log in to this Mac.";
}
- (void)refreshLogin:(NSNotification *)notification {
    [self showLoginStatus:SMAppService.mainAppService.status];
}
- (void)changeLogin:(id)sender {
    SMAppService *service = SMAppService.mainAppService;
    BOOL enable = loginToggle.state == NSControlStateValueOn;
    NSError *error = nil;
    BOOL ok = enable ? [service registerAndReturnError:&error]
                     : [service unregisterAndReturnError:&error];
    [self refreshLogin:nil];
    SMAppServiceStatus state = service.status;
    BOOL mismatch = enable ? state != SMAppServiceStatusEnabled : state == SMAppServiceStatusEnabled;
    if ((!ok || mismatch) && state != SMAppServiceStatusRequiresApproval) {
        NSAlert *alert = [NSAlert new];
        alert.messageText = @"Couldn’t change the login setting";
        alert.informativeText = [NSString stringWithFormat:@"%@\n\n%@",
           error.localizedDescription ?: @"macOS didn’t confirm the change.",
           enable ? @"Click + in Login Items and choose Drift.app." :
                    @"Select Drift in Login Items and click −."];
        [alert addButtonWithTitle:@"OK"];
        [alert addButtonWithTitle:@"Open Login Items"];
        [alert beginSheetModalForWindow:settings completionHandler:^(NSModalResponse result) {
            if (result == NSAlertSecondButtonReturn) [SMAppService openSystemSettingsLoginItems];
        }];
    }
}
- (void)addLoginControls:(NSView *)root {
    loginToggle = [NSButton checkboxWithTitle:@"Open Drift at login" target:self action:@selector(changeLogin:)];
    loginToggle.frame = NSMakeRect(28,82,272,23);
    [root addSubview:loginToggle];
    loginSettings = [NSButton buttonWithTitle:@"Open Login Items" target:self action:@selector(openLoginSettings:)];
    loginSettings.frame = NSMakeRect(316,78,146,30);
    [root addSubview:loginSettings];
    loginNote = [NSTextField labelWithString:@""];
    loginNote.font = [NSFont systemFontOfSize:12];
    loginNote.textColor = NSColor.secondaryLabelColor;
    loginNote.frame = NSMakeRect(48,55,415,21);
    [root addSubview:loginNote];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshLogin:)
        name:NSWindowDidBecomeKeyNotification object:settings];
}
