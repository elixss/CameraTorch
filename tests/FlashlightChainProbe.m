// SPDX-License-Identifier: GPL-3.0-only
// Host run (Mac Catalyst, for UIApplication): tests/run-chain-probe.sh
#import "FlashlightChainProbe.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <string.h>
#import <time.h>

extern const void *_dyld_get_shared_cache_range(size_t *length);
typedef void (^krw_log_block_t)(NSString *);
typedef struct { int unused; } RCDuoPACSigner;
typedef struct { int unused; } RCDuoExceptionMessage;
typedef struct {
    struct { RCDuoPACSigner *signer; uint64_t memcmpFunction; } call;
    uint64_t scratch, setjmpFn, objcGetClass, objectGetClass, selRegisterName;
    uint64_t classResponds, classGetIvar, ivarGetOffset, ivarGetType;
    uint64_t objectGetIvar, classGetSize, strcmpFn, strncmpFn, objcMsgSend;
} RCDuoWakeState;
#define RCLog(logger, ...) logger([NSString stringWithFormat:__VA_ARGS__])

#ifdef FLASHLIGHT_CHAIN_MAIN
static const uint64_t kDuoUserVAMask = 0x7fffffffffffULL; // macOS is larger
#else
static const uint64_t kDuoUserVAMask = 0x7fffffffffULL; // as in duo_milestone.m
#endif
static NSUInteger gCalls, gFailAt;
static NSString *gLastCall;
static id gApplication;

static NSError *RCError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"Probe" code:code
        userInfo:@{NSLocalizedDescriptionKey: message}];
}
static BOOL RCDuoWakePointer(uint64_t value) {
    uint64_t address = value & UINT64_C(0x00ffffffffffffff);
    return address > UINT64_C(0x100000000) &&
        address <= kDuoUserVAMask;
}
static BOOL RCDuoTranslateSharedCacheAddress(RCDuoPACSigner *signer,
    uint64_t address, BOOL image, uint64_t *target, NSError **error,
    NSString *label) {
    *target = address;
    return YES;
}
static BOOL RCDuoWakeCall(RCDuoWakeState *state, uint64_t function,
    const uint64_t *arguments, NSUInteger count, const uint64_t *saved,
    NSUInteger savedCount, uint64_t *result, NSString *label,
    NSError **error) {
    if (++gCalls == gFailAt) {
        if (error) *error = RCError(1, @"injected failure");
        return NO;
    }
    uint64_t a[8] = {0};
    memcpy(a, arguments, count * sizeof *a);
    if (function == state->setjmpFn) {
        // Like the real spill: ten data words, then the rest of a jmp_buf.
        memset((void *)a[0], 0xa5, 0xc0);
        memcpy((void *)a[0], saved, savedCount * sizeof *saved);
        return YES;
    }
    uint64_t value = ((uint64_t (*)(uint64_t, uint64_t, uint64_t, uint64_t,
        uint64_t, uint64_t, uint64_t, uint64_t))(uintptr_t)function)(
        a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
    gLastCall = [NSString stringWithFormat:@"%@ -> 0x%016llx", label, value];
    if (result) *result = value;
    return YES;
}
static BOOL RCDuoWakePrepare(RCDuoPACSigner *signer, uint64_t thread,
    uint64_t options, mach_port_t port, RCDuoExceptionMessage *pending,
    BOOL *active, RCDuoWakeState *state, krw_log_block_t logger,
    NSError **error) {
#define SYM(field, name) \
    state->field = (uint64_t)(uintptr_t)dlsym(RTLD_DEFAULT, name)
    SYM(setjmpFn, "setjmp"); SYM(objcGetClass, "objc_getClass");
    SYM(objectGetClass, "object_getClass"); SYM(classGetIvar, "class_getInstanceVariable");
    SYM(classResponds, "class_respondsToSelector"); SYM(selRegisterName, "sel_registerName"); SYM(strcmpFn, "strcmp"); SYM(objectGetIvar, "object_getIvar");
    SYM(objcMsgSend, "objc_msgSend"); SYM(call.memcmpFunction, "memcmp");
#undef SYM
    state->scratch = (uint64_t)(uintptr_t)malloc(0x400);
    memset((void *)state->scratch, 0x5a, 0x400);
    return YES;
}

// Same names, ivar types and selectors as SpringBoard's classes.
@interface SBFlashlightActivityManager : NSObject {
@public
    NSMutableArray<NSNumber *> *_times;
}
@end
@implementation SBFlashlightActivityManager
- (void)flashlightActivityElementRequestsTogglingFlashlight:(id)sender {
    [_times addObject:@(CFAbsoluteTimeGetCurrent())];
    if (!NSThread.isMainThread) [_times addObject:@(-1)];
}
@end
@interface SBCaptureHardwareButton : NSObject {
@public
    NSInteger _remainingClicksDownToActivateApp;
    NSInteger _clickCountToActivateApp;
}
@end
@implementation SBCaptureHardwareButton
@end
@interface ProbeCoordinator : NSObject {
@public
    SBFlashlightActivityManager *_flashlightActivityManager;
}
@end
@implementation ProbeCoordinator
@end
@interface ProbeApplication : NSObject {
@public
    ProbeCoordinator *_coordinator;
    SBCaptureHardwareButton *_captureHardwareButton;
}
@end
@implementation ProbeApplication
- (id)appIntentsCoordinator { return _coordinator; }
@end

#ifdef FLASHLIGHT_CHAIN_MAIN
// macOS's cache lacks SpringBoard's selectors. On the iPhone the range check
// stays real, which proves that every name used is in the shared cache.
#define _dyld_get_shared_cache_range(length) \
    (*(length) = SIZE_MAX / 2, (const void *)1)
#endif
#include "../Vendor/terminus/remote/camera_flashlight.inc"

static BOOL Build(ProbeApplication *application, krw_log_block_t record,
                  NSError **error) {
    // Replaced only while the code under test runs, so UIKit never sees it.
    Method shared = class_getClassMethod(objc_getClass("UIApplication"),
        sel_registerName("sharedApplication"));
    IMP original = method_setImplementation(shared,
        imp_implementationWithBlock(^id(id self) { return application; }));
    BOOL built = RCDuoApplyCameraFlashlight(NULL, 0, 0, 0, NULL, NULL, record,
                                            error);
    imp_removeBlock(method_setImplementation(shared, original));
    return built;
}
static ProbeApplication *NewApplication(void) {
    ProbeApplication *app = [ProbeApplication new];
    app->_coordinator = [ProbeCoordinator new];
    app->_coordinator->_flashlightActivityManager = [SBFlashlightActivityManager new];
    app->_coordinator->_flashlightActivityManager->_times = [NSMutableArray new];
    app->_captureHardwareButton = [SBCaptureHardwareButton new];
    return app;
}
static void Wait(double seconds) {
    [NSRunLoop.mainRunLoop runUntilDate:
        [NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static void Press(ProbeApplication *app, NSInteger required, NSInteger left) {
    app->_captureHardwareButton->_clickCountToActivateApp = required;
    app->_captureHardwareButton->_remainingClicksDownToActivateApp = left;
    @autoreleasepool {
        [NSNotificationCenter.defaultCenter postNotificationName:
            @"SBCaptureHardwareButtonPressNotification" object:nil];
    }
}

BOOL RunFlashlightChainProbe(void (^record)(NSString *line)) {
    BOOL passed = YES;
    ProbeApplication *app = NewApplication();
    NSMutableArray<NSNumber *> *times =
        app->_coordinator->_flashlightActivityManager->_times;
    NSUInteger total = 0;
    // Samae's direct link from earlier in the same boot must be replaced.
    [NSNotificationCenter.defaultCenter
        addObserver:app->_coordinator->_flashlightActivityManager
           selector:sel_registerName("flashlightActivityElementRequestsTogglingFlashlight:")
               name:@"SBCaptureHardwareButtonPressNotification" object:nil];
    @autoreleasepool {
        NSError *error = nil;
        gCalls = gFailAt = 0;
        BOOL built = Build(app, record, &error);
        total = gCalls;
        if (!built) {
            record([NSString stringWithFormat:@"FLASHLIGHT_CHAIN FAIL error=%@ last=%@",
                error.localizedDescription, gLastCall]);
            return NO;
        }
        passed &= times.count == 0 && !Build(app, record, &(NSError *){nil});
    }
    Wait(0.1);
    #define CHECK(name, condition) do { BOOL ok = (condition); passed &= ok; \
        record([NSString stringWithFormat:@"FLASHLIGHT_CHAIN %s ok=%d", name, ok]); \
        [times removeAllObjects]; } while (0)
    CHECK("nothing before a press", times.count == 0);

    // Delays are measured from the press to the toggle.
    double low = 1e9, high = 0;
    for (int i = 0; i < 6; ++i) {
        double start = CFAbsoluteTimeGetCurrent();
        Press(app, 2, 1);
        Wait(0.6);
        if (times.count != 1) { passed = NO; break; }
        double delay = times[0].doubleValue - start;
        low = MIN(low, delay); high = MAX(high, delay);
        [times removeAllObjects];
    }
    record([NSString stringWithFormat:@"FLASHLIGHT_CHAIN single delay %.3f-%.3f s", low, high]);
    CHECK("single click waits", low >= 0.44 && high < 0.55);

    for (int i = 0; i < 4; ++i) {
        Press(app, 2, 1); Wait(0.05 + 0.115 * i); Press(app, 2, 0); Wait(0.6);
    }
    CHECK("double click never toggles", times.count == 0);
    Press(app, 2, 1); Wait(0.6);
    CHECK("single click after a double click", times.count == 1);
    Press(app, 2, 2); Wait(0.6);
    CHECK("press handled by a camera app", times.count == 0);

    double start = CFAbsoluteTimeGetCurrent();
    Press(app, 1, 0); Wait(0.1);
    CHECK("Single Click setting is immediate",
          times.count == 1 && times[0].doubleValue - start < 0.05);
    for (int i = 0; i < 50; ++i) { Press(app, 1, 0); Wait(0.01); }
    CHECK("fifty quick presses", times.count == 50);

    id manager = app->_coordinator->_flashlightActivityManager;
    [NSNotificationCenter.defaultCenter removeObserver:objc_getAssociatedObject(
        manager, sel_registerName("flashlightActivityElementRequestsTogglingFlashlight:"))];

    // A failure at any single remote call must leave no observer behind.
    NSUInteger clean = 0;
    for (NSUInteger fail = 1; fail <= total; ++fail) @autoreleasepool {
        ProbeApplication *other = NewApplication();
        gCalls = 0; gFailAt = fail;
        NSError *error = nil;
        BOOL built = Build(other, ^(NSString *line) {}, &error);
        Press(other, 1, 0);
        Wait(0.002);
        clean += !built && error &&
            other->_coordinator->_flashlightActivityManager->_times.count == 0;
    }
    gFailAt = 0;
    passed &= clean == total;
    record([NSString stringWithFormat:@"FLASHLIGHT_CHAIN %@ failure_points=%lu/%lu",
        passed ? @"PASS" : @"FAIL", (unsigned long)clean, (unsigned long)total]);
    return passed;
}

#ifdef FLASHLIGHT_CHAIN_MAIN
int main(void) {
    @autoreleasepool {
        return RunFlashlightChainProbe(^(NSString *line) {
            printf("%s\n", line.UTF8String);
        }) ? 0 : 1;
    }
}
#endif
