// QuietLaunch: a tiny library injected into a test app (DYLD_INSERT_LIBRARIES) so it can never take your focus.
//
// It swaps the AppKit calls an app uses to put itself in front for quiet ones:
//   - NSApplication activate / activateIgnoringOtherApps: / NSRunningApplication activateWithOptions: → do nothing
//   - setActivationPolicy:Regular → Accessory (no Dock icon)
//   - NSWindow makeKeyAndOrderFront: / makeKeyWindow / makeMainWindow → just order the window in, never key
//   - every window: ignores the mouse, and is nearly transparent (alpha 0.01, so it still renders for screenshots)
// Set QUIET_LAUNCH_VISIBLE=1 to keep windows opaque (still no focus).
//
// Only works on apps that allow DYLD variables: unsigned or ad-hoc builds (Electron from node_modules), or apps with the
// allow-dyld-environment-variables entitlement (official Godot 4 builds have it). Use it through ../quiet-launch.sh.
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static BOOL visible(void) { const char *v = getenv("QUIET_LAUNCH_VISIBLE"); return v && v[0] == '1'; }

static void swap(Class c, SEL sel, IMP imp) {
    Method m = class_getInstanceMethod(c, sel);
    if (m) method_setImplementation(m, imp);
}

static void quietWindow(NSWindow *w) {
    if (![w isKindOfClass:[NSWindow class]]) return;
    w.ignoresMouseEvents = YES;
    if (!visible()) w.alphaValue = 0.01;
}

static IMP origOrderFront, origSetPolicy, origMakeKeyAndOrderFront;

static void q_noop(id self, SEL _cmd) {}
static void q_noopB(id self, SEL _cmd, BOOL b) {}
static BOOL q_noopOpts(id self, SEL _cmd, NSUInteger o) { return YES; }
static BOOL q_setPolicy(id self, SEL _cmd, NSInteger p) {
    if (p == NSApplicationActivationPolicyRegular) p = NSApplicationActivationPolicyAccessory;
    return ((BOOL (*)(id, SEL, NSInteger))origSetPolicy)(self, _cmd, p);
}
static void q_makeKeyAndOrderFront(NSWindow *self, SEL _cmd, id sender) {
    quietWindow(self);
    ((void (*)(id, SEL, id))origOrderFront)(self, @selector(orderFront:), sender);
}
static void q_orderFront(NSWindow *self, SEL _cmd, id sender) {
    quietWindow(self);
    ((void (*)(id, SEL, id))origOrderFront)(self, _cmd, sender);
}
static BOOL q_no(id self, SEL _cmd) { return NO; }
static IMP origOrderFrontRegardless;
static void q_orderFrontRegardless(NSWindow *self, SEL _cmd) {
    quietWindow(self);
    ((void (*)(id, SEL))origOrderFrontRegardless)(self, _cmd);
}

__attribute__((constructor)) static void quietLaunchInit(void) {
    Class app = [NSApplication class];
    swap(app, @selector(activateIgnoringOtherApps:), (IMP)q_noopB);
    swap(app, @selector(activate), (IMP)q_noop);
    swap(app, @selector(unhide:), (IMP)q_noopB);
    origSetPolicy = method_getImplementation(class_getInstanceMethod(app, @selector(setActivationPolicy:)));
    swap(app, @selector(setActivationPolicy:), (IMP)q_setPolicy);
    swap([NSRunningApplication class], @selector(activateWithOptions:), (IMP)q_noopOpts);

    Class win = [NSWindow class];
    origOrderFront = method_getImplementation(class_getInstanceMethod(win, @selector(orderFront:)));
    origMakeKeyAndOrderFront = method_getImplementation(class_getInstanceMethod(win, @selector(makeKeyAndOrderFront:)));
    swap(win, @selector(makeKeyAndOrderFront:), (IMP)q_makeKeyAndOrderFront);
    swap(win, @selector(orderFront:), (IMP)q_orderFront);
    origOrderFrontRegardless = method_getImplementation(class_getInstanceMethod(win, @selector(orderFrontRegardless)));
    swap(win, @selector(orderFrontRegardless), (IMP)q_orderFrontRegardless);
    swap(win, @selector(makeKeyWindow), (IMP)q_noop);
    swap(win, @selector(makeMainWindow), (IMP)q_noop);
    swap(win, @selector(canBecomeKeyWindow), (IMP)q_no);
    swap(win, @selector(canBecomeMainWindow), (IMP)q_no);
}
