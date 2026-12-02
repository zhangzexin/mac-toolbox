#import <AppKit/AppKit.h>
#import <dispatch/dispatch.h>
#import <signal.h>
#import <unistd.h>
#import <stdio.h>

static NSString *const MTCommand = @"local.zexin.MacToolbox.WindowBridge.Command";
static NSString *const MTReply = @"local.zexin.MacToolbox.WindowBridge.Reply";
static NSString *const MTReady = @"local.zexin.MacToolbox.WindowBridge.Ready";
static dispatch_source_t MTParentWatch;

@interface MTWindowBridge : NSObject
@property(nonatomic) BOOL pinned;
@property(nonatomic, copy) NSString *pid;
@property(nonatomic, strong) NSMutableArray *observers;
- (void)apply;
- (void)command:(NSNotification *)note;
@end

@implementation MTWindowBridge
- (void)apply {
    for (NSWindow *window in NSApp.windows) {
        if (!(window.styleMask & NSWindowStyleMaskTitled) || (window.styleMask & NSWindowStyleMaskFullScreen) || [window isKindOfClass:NSPanel.class]) continue;
        NSInteger level = self.pinned ? NSFloatingWindowLevel : NSNormalWindowLevel;
        if (window.level != level) window.level = level;
        if (self.pinned) window.hidesOnDeactivate = NO;
    }
}
- (void)command:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    NSString *token = info[@"token"];
    if (![token isKindOfClass:NSString.class]) return;
    if ([info[@"enabled"] isKindOfClass:NSNumber.class]) self.pinned = [info[@"enabled"] boolValue];
    [self apply];
    [[NSDistributedNotificationCenter defaultCenter] postNotificationName:MTReply object:self.pid userInfo:@{@"token":token, @"enabled":@(self.pinned)} deliverImmediately:YES];
}
@end
static MTWindowBridge *MTBridge;

__attribute__((constructor)) static void MTInitialize(void) {
    @autoreleasepool {
        const char *parentValue = getenv("MAC_TOOLBOX_RECORDER_PARENT");
        pid_t recorderParent = parentValue ? (pid_t)strtol(parentValue, NULL, 10) : 0;
        BOOL pinned = getenv("MAC_TOOLBOX_PIN_ON_TOP") && strcmp(getenv("MAC_TOOLBOX_PIN_ON_TOP"), "1") == 0;
        // Do not inject this bridge into scrcpy's adb or other child processes.
        const char *path = getenv("MAC_TOOLBOX_BRIDGE_PATH");
        const char *inserted = getenv("DYLD_INSERT_LIBRARIES");
        if (path && inserted) {
            NSMutableArray *libraries = [[[NSString stringWithUTF8String:inserted] componentsSeparatedByString:@":"] mutableCopy];
            [libraries removeObject:[NSString stringWithUTF8String:path]];
            if (libraries.count) setenv("DYLD_INSERT_LIBRARIES", [[libraries componentsJoinedByString:@":"] UTF8String], 1);
            else unsetenv("DYLD_INSERT_LIBRARIES");
        }
        unsetenv("MAC_TOOLBOX_BRIDGE_PATH");
        unsetenv("MAC_TOOLBOX_PIN_ON_TOP");
        unsetenv("MAC_TOOLBOX_RECORDER_PARENT");
        if (recorderParent > 1) {
            setvbuf(stdout, NULL, _IOLBF, 0);
            setvbuf(stderr, NULL, _IOLBF, 0);
            MTParentWatch = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)recorderParent, DISPATCH_PROC_EXIT, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
            if (!MTParentWatch) { kill(getpid(), SIGINT); return; }
            dispatch_source_set_event_handler(MTParentWatch, ^{ kill(getpid(), SIGINT); });
            dispatch_resume(MTParentWatch);
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            MTBridge = [MTWindowBridge new];
            MTBridge.pinned = pinned;
            MTBridge.pid = [NSString stringWithFormat:@"%d", getpid()];
            MTBridge.observers = [NSMutableArray new];
            [[NSDistributedNotificationCenter defaultCenter] addObserver:MTBridge selector:@selector(command:) name:MTCommand object:MTBridge.pid suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
            for (NSNotificationName name in @[NSWindowDidUpdateNotification, NSWindowDidBecomeKeyNotification, NSWindowDidExitFullScreenNotification]) {
                id observer = [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [MTBridge apply]; }];
                [MTBridge.observers addObject:observer];
            }
            [MTBridge apply];
            [[NSDistributedNotificationCenter defaultCenter] postNotificationName:MTReady object:MTBridge.pid userInfo:nil deliverImmediately:YES];
        });
    }
}
