/* SPDX-License-Identifier: GPL-3.0-only
 * Camera Control -> native flashlight, for one boot.
 *
 * SpringBoard posts SBCaptureHardwareButtonPressNotification once per physical
 * press, from -[SBCaptureHardwareButton
 * _handleButtonDownAtTimestamp:isAccessibilityEvent:], after it has counted
 * the click. -[SBFlashlightActivityManager
 * flashlightActivityElementRequestsTogglingFlashlight:] ignores its argument
 * and calls the native toggle.
 *
 * With "Double Click" selected in iOS Settings the first click may be half of
 * a double click, so the toggle has to wait for iOS's 0.4 s click window. One
 * NSTimer owns the toggle and every press moves its fire date:
 *
 *   clicks required  clicks remaining  meaning              fire date
 *   1                any               Single Click         now
 *   2                1                 first click          now + 0.45 s
 *   2                other             second click, or a    never
 *                                      camera app has it
 *
 * The chain consists of Foundation objects only:
 *   read   [expression expressionValueWithObject:button context:nil]
 *   fetch  [read getReturnValue:slot]
 *   store  [set setArgument:slot atIndex:2]
 *   set    [timer setFireDate:<slot>]
 *   press  [@[read, fetch, store, set] makeObjectsPerformSelector:invoke]
 * and "press" observes the notification. No injected code, no patched text,
 * no file. The link lives until SpringBoard restarts.
 *
 * Checked statically in both 27.2.1 images: iPhone18,2/24B156 and
 * iPhone19,4/24B91034. SpringBoard's own objects, ivars and the toggle are
 * looked up again by name before anything is registered.
 *
 * tests/FlashlightChainProbe.m compiles this very file against local calls.
 */

// Every remote call costs about a quarter of a second while SpringBoard's main
// thread is parked. setjmp writes a whole 0xc0-byte jmp_buf, so every staging
// area is that large and only its first 80 bytes are ours.
enum {
    RCDuoTorchText = 0x80,
    RCDuoTorchArgs = 0x280,
    RCDuoTorchSlot = 0x3c8,
    // Give up with nothing registered long before a watchdog would act.
    RCDuoTorchBudgetSeconds = 25,
};

static BOOL RCDuoFlashlightFail(NSError **error, NSString *message) {
    if (error && !*error) *error = RCError(184, message);
    return NO;
}

// Selectors and Foundation classes live in the shared cache, which every
// process maps at the same translated address: no remote lookup is needed.
static BOOL RCDuoTorchCached(RCDuoWakeState *state, const void *local,
                              uint64_t *target, NSString *label,
                              NSError **error) {
    size_t length = 0;
    const uint64_t base =
        (uint64_t)(uintptr_t)_dyld_get_shared_cache_range(&length);
    const uint64_t address = (uint64_t)(uintptr_t)local;
    if (!base || address < base || address - base >= length) {
        return RCDuoFlashlightFail(error, [NSString stringWithFormat:
            @"%@ is not in the shared cache", label]);
    }
    return RCDuoTranslateSharedCacheAddress(state->call.signer, address, NO,
                                            target, error, label);
}

static BOOL RCDuoTorchSend(RCDuoWakeState *state, uint64_t receiver,
                            const char *name, const uint64_t *values,
                            NSUInteger count, uint64_t *result,
                            NSError **error) {
    uint64_t args[6] = {receiver};
    if (count > 4 ||
        !RCDuoTorchCached(state, sel_registerName(name), &args[1],
                           @(name), error)) return NO;
    for (NSUInteger index = 0; index < count; ++index)
        args[2 + index] = values[index];
    return RCDuoWakeCall(state, state->objcMsgSend, args, 2 + count, NULL, 0,
                         result, @(name), error);
}

static BOOL RCDuoTorchObject(RCDuoWakeState *state, uint64_t receiver,
                              const char *name, const uint64_t *values,
                              NSUInteger count, uint64_t *result,
                              NSError **error) {
    *result = 0;
    if (!RCDuoTorchSend(state, receiver, name, values, count, result, error))
        return NO;
    // Small method signatures and strings are tagged pointers (bit 63).
    return RCDuoWakePointer(*result) || *result >> 63 || RCDuoFlashlightFail(error,
        [NSString stringWithFormat:@"SpringBoard returned no object for %s",
            name]);
}

static BOOL RCDuoTorchClass(RCDuoWakeState *state, const char *name,
                             uint64_t *result, NSError **error) {
    return RCDuoTorchCached(state, (__bridge const void *)objc_getClass(name),
                             result, @(name), error);
}

static BOOL RCDuoTorchStage(RCDuoWakeState *state, uint64_t offset,
                             const void *bytes, size_t length,
                             NSError **error) {
    uint64_t spill[10] = {0}, args[1] = {state->scratch + offset};
    if (length > sizeof spill) return RCDuoFlashlightFail(error,
        @"too much data staged at once");
    memcpy(spill, bytes, length);
    return RCDuoWakeCall(state, state->setjmpFn, args, 1, spill, 10, NULL,
                         @"flashlight staging", error);
}

// Each argument (B, I, q, @, :, ^v) is read from the low bytes of the staged
// word at the given remote address.
static BOOL RCDuoTorchInvocation(RCDuoWakeState *state, uint64_t receiver,
                                  const char *name, const uint64_t *addresses,
                                  NSUInteger count, BOOL retain,
                                  uint64_t *result, NSError **error) {
    uint64_t selector = 0, signature = 0, invocationClass = 0;
    if (!RCDuoTorchCached(state, sel_registerName(name), &selector,
                           @(name), error) ||
        !RCDuoTorchObject(state, receiver, "methodSignatureForSelector:",
                           &selector, 1, &signature, error) ||
        !RCDuoTorchClass(state, "NSInvocation", &invocationClass, error) ||
        !RCDuoTorchObject(state, invocationClass,
                           "invocationWithMethodSignature:", &signature, 1,
                           result, error) ||
        !RCDuoTorchSend(state, *result, "setTarget:", &receiver, 1, NULL,
                         error) ||
        !RCDuoTorchSend(state, *result, "setSelector:", &selector, 1, NULL,
                         error)) return NO;
    for (NSUInteger index = 0; index < count; ++index) {
        if (!addresses[index]) continue;
        uint64_t argument[2] = {addresses[index], 2 + index};
        if (!RCDuoTorchSend(state, *result, "setArgument:atIndex:",
                             argument, 2, NULL, error)) return NO;
    }
    return !retain || RCDuoTorchSend(state, *result, "retainArguments",
                                      NULL, 0, NULL, error);
}

// Reads an object ivar by its remote name and returns the object's class too.
static BOOL RCDuoTorchIvarObject(RCDuoWakeState *state, uint64_t owner,
                                 uint64_t name, uint64_t *object,
                                 uint64_t *objectClass, NSError **error) {
    uint64_t ownerClass = 0, ivar = 0;
    return RCDuoWakeCall(state, state->objectGetClass, &owner, 1, NULL, 0,
                         &ownerClass, @"owner class", error) &&
        RCDuoWakeCall(state, state->classGetIvar,
                      (uint64_t[]){ownerClass, name}, 2, NULL, 0, &ivar,
                      @"object ivar", error) && ivar &&
        RCDuoWakeCall(state, state->objectGetIvar, (uint64_t[]){owner, ivar},
                      2, NULL, 0, object, @"ivar object", error) &&
        RCDuoWakePointer(*object) &&
        RCDuoWakeCall(state, state->objectGetClass, object, 1, NULL, 0,
                      objectClass, @"ivar object class", error) &&
        RCDuoWakePointer(*objectClass);
}

// Strings may be longer than one spill. Ascending order keeps earlier parts,
// because each spill only overwrites what follows it.
static BOOL RCDuoTorchString(RCDuoWakeState *state, const char *text,
                             uint64_t *result, NSError **error) {
    const size_t length = strlen(text) + 1;
    uint64_t stringClass = 0;
    if (RCDuoTorchText + length + 0xc0 > RCDuoTorchSlot)
        return RCDuoFlashlightFail(error, @"flashlight text is too long");
    for (size_t offset = 0; offset < length; offset += 80) {
        if (!RCDuoTorchStage(state, RCDuoTorchText + offset, text + offset,
                             MIN(length - offset, (size_t)80), error))
            return NO;
    }
    return RCDuoTorchClass(state, "NSString", &stringClass, error) &&
        RCDuoTorchObject(state, stringClass, "stringWithUTF8String:",
                         (uint64_t[]){state->scratch + RCDuoTorchText}, 1,
                         result, error);
}

static BOOL RCDuoApplyCameraFlashlight(
    RCDuoPACSigner *signer, uint64_t targetThread, uint64_t originalOptions,
    mach_port_t exceptionPort, RCDuoExceptionMessage *pending,
    BOOL *pendingActive, krw_log_block_t logger, NSError **error) {
    const uint64_t started = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    RCDuoWakeState state = {0};
    if (!RCDuoWakePrepare(signer, targetThread, originalOptions,
                          exceptionPort, pending, pendingActive, &state,
                          logger, error)) return NO;
#define RC_TORCH_MS() \
    ((clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) - started) / NSEC_PER_MSEC)
#define RC_TORCH_IN_TIME(step) \
    (RCLog(logger, @"RC CAMERA_FLASHLIGHT step=%s elapsed_ms=%llu", step, \
           RC_TORCH_MS()), \
     RC_TORCH_MS() < RCDuoTorchBudgetSeconds * 1000 || \
        RCDuoFlashlightFail(error, \
            @"linking the flashlight took too long; nothing was registered"))

    // Two bundles of C strings, one spill each. The build is admitted exactly
    // and these layouts were checked statically; the lookups below only guard
    // what would crash. The expression reads both counters through KVC, which
    // throws when a key is missing.
    static const struct { char manager[28], button[23]; } objects = {
        "_flashlightActivityManager", "_captureHardwareButton",
    };
    static const struct { char remaining[35], required[25]; } counters = {
        "_remainingClicksDownToActivateApp", "_clickCountToActivateApp",
    };
    _Static_assert(sizeof objects <= 80 && sizeof counters <= 80, "spill size");
    const uint64_t text = state.scratch + RCDuoTorchText;
#define RC_TORCH_TEXT(bundle, field) \
    (text + (uint64_t)((const char *)(bundle).field - (const char *)&(bundle)))

    uint64_t applicationClass = 0, application = 0, coordinator = 0;
    uint64_t manager = 0, managerClass = 0, button = 0, buttonClass = 0;
    uint64_t toggle = 0, responds = 0;
    if (!RCDuoTorchClass(&state, "UIApplication", &applicationClass, error) ||
        !RCDuoTorchObject(&state, applicationClass, "sharedApplication", NULL,
                          0, &application, error) ||
        !RCDuoTorchObject(&state, application, "appIntentsCoordinator", NULL,
                          0, &coordinator, error)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard has no app-intents coordinator yet; unlock once and retry after a restart");
    }
    if (!RCDuoTorchStage(&state, RCDuoTorchText, &objects, sizeof objects,
                         error) ||
        !RCDuoTorchIvarObject(&state, coordinator,
                              RC_TORCH_TEXT(objects, manager), &manager,
                              &managerClass, error) ||
        !RCDuoTorchIvarObject(&state, application,
                              RC_TORCH_TEXT(objects, button), &button,
                              &buttonClass, error) ||
        !RCDuoTorchCached(&state, sel_registerName(
            "flashlightActivityElementRequestsTogglingFlashlight:"), &toggle,
            @"flashlight toggle", error) ||
        !RCDuoWakeCall(&state, state.classResponds,
                       (uint64_t[]){managerClass, toggle}, 2, NULL, 0,
                       &responds, @"flashlight toggle", error) ||
        !(responds & 1u)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight manager has an unexpected layout");
    }
    uint64_t remaining = 0, required = 0;
    if (!RCDuoTorchStage(&state, RCDuoTorchText, &counters, sizeof counters,
                         error) ||
        !RCDuoWakeCall(&state, state.classGetIvar,
                       (uint64_t[]){buttonClass,
                                    RC_TORCH_TEXT(counters, remaining)}, 2,
                       NULL, 0, &remaining, @"remaining clicks", error) ||
        !RCDuoWakeCall(&state, state.classGetIvar,
                       (uint64_t[]){buttonClass,
                                    RC_TORCH_TEXT(counters, required)}, 2,
                       NULL, 0, &required, @"required clicks", error) ||
        !remaining || !required) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard counts Camera Control clicks differently");
    }
    if (!RC_TORCH_IN_TIME("layout")) return NO;

    uint64_t name = 0, format[2] = {0}, expressionClass = 0, expression = 0;
    uint64_t timerClass = 0, invoke = 0, arrayClass = 0;
    if (!RCDuoTorchString(&state, "SBCaptureHardwareButtonPressNotification",
                          &name, error) ||
        !RCDuoTorchString(&state,
            "CAST(CAST(now(),'NSNumber')+TERNARY(clickCountToActivateApp==1,0,"
            "TERNARY(remainingClicksDownToActivateApp==1,0.45,1000000000)),"
            "'NSDate')", &format[0], error) ||
        !RCDuoTorchClass(&state, "NSExpression", &expressionClass, error) ||
        !RCDuoTorchObject(&state, expressionClass,
                          "expressionWithFormat:argumentArray:", format, 2,
                          &expression, error) ||
        !RCDuoTorchClass(&state, "NSTimer", &timerClass, error) ||
        !RCDuoTorchClass(&state, "NSArray", &arrayClass, error) ||
        !RCDuoTorchCached(&state, sel_registerName("invoke"), &invoke,
                          @"invoke", error)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight objects could not be created");
    }

    // All argument words of all invocations, one spill.
    const uint64_t slot = state.scratch + RCDuoTorchSlot;
    const uint64_t words = state.scratch + RCDuoTorchArgs;
    const struct {
        uint64_t one, two, manager, toggle, button, slot, invoke;
        double never;
    } values = {1, 2, manager, toggle, button, slot, invoke, 1e9};
    _Static_assert(sizeof values <= 80, "spill size");
#define RC_TORCH_WORD(field) \
    (words + (uint64_t)((const char *)&values.field - (const char *)&values))
    // Argument words left out stay zero in a new invocation.
    // The interval is a floating-point argument, which a remote call cannot
    // pass; an invocation can. The array only turns the slot into a result.
    uint64_t make = 0, holder = 0, timer = 0;
    if (!RCDuoTorchStage(&state, RCDuoTorchArgs, &values, sizeof values,
                         error) ||
        !RCDuoTorchInvocation(&state, timerClass,
            "timerWithTimeInterval:target:selector:userInfo:repeats:",
            (uint64_t[]){RC_TORCH_WORD(never), RC_TORCH_WORD(manager),
                         RC_TORCH_WORD(toggle), 0,
                         RC_TORCH_WORD(one)}, 5, YES, &make, error) ||
        !RCDuoTorchSend(&state, make, "invoke", NULL, 0, NULL, error) ||
        !RCDuoTorchSend(&state, make, "getReturnValue:", &slot, 1, NULL,
                        error) ||
        !RCDuoTorchObject(&state, arrayClass, "arrayWithObjects:count:",
                          (uint64_t[]){slot, 1}, 2, &holder, error) ||
        !RCDuoTorchObject(&state, holder, "firstObject", NULL, 0, &timer,
                          error)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight timer could not be created");
    }

    uint64_t read = 0, fetch = 0, store = 0, set = 0;
    if (!RCDuoTorchInvocation(&state, expression,
                              "expressionValueWithObject:context:",
                              (uint64_t[]){RC_TORCH_WORD(button)}, 1, YES,
                              &read, error) ||
        // fetch and store need no retainArguments: their targets are kept by
        // the steps array and their arguments are plain words.
        !RCDuoTorchInvocation(&state, read, "getReturnValue:",
                              (uint64_t[]){RC_TORCH_WORD(slot)}, 1, NO,
                              &fetch, error) ||
        !RCDuoTorchInvocation(&state, timer, "setFireDate:", NULL, 0,
                              YES, &set, error) ||
        !RCDuoTorchInvocation(&state, set, "setArgument:atIndex:",
                              (uint64_t[]){RC_TORCH_WORD(slot),
                                           RC_TORCH_WORD(two)}, 2, NO, &store,
                              error)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight chain could not be created");
    }
    if (!RC_TORCH_IN_TIME("chain")) return NO;

    // Side-effect-free rehearsal: the expression must yield a date.
    uint64_t date = 0, dateClass = 0, isDate = 0;
    if (!RCDuoTorchObject(&state, expression,
                          "expressionValueWithObject:context:",
                          (uint64_t[]){button, 0}, 2, &date, error) ||
        !RCDuoTorchClass(&state, "NSDate", &dateClass, error) ||
        !RCDuoTorchSend(&state, date, "isKindOfClass:", &dateClass, 1,
                        &isDate, error) ||
        !(isDate & 1u)) return RCDuoFlashlightFail(error,
            @"SpringBoard click timing rehearsal did not match");

    const uint64_t order[4] = {read, fetch, store, set};
    uint64_t steps = 0, press = 0, centerClass = 0, center = 0, previous = 0;
    uint64_t runLoopClass = 0, runLoop = 0, commonModes = 0;
    uint64_t associatedGet = (uint64_t)(uintptr_t)dlsym(RTLD_DEFAULT,
        "objc_getAssociatedObject");
    uint64_t associatedSet = (uint64_t)(uintptr_t)dlsym(RTLD_DEFAULT,
        "objc_setAssociatedObject");
    if (!associatedGet || !associatedSet ||
        !RCDuoTorchStage(&state, RCDuoTorchText, order, sizeof order, error) ||
        !RCDuoTorchObject(&state, arrayClass, "arrayWithObjects:count:",
                          (uint64_t[]){state.scratch + RCDuoTorchText, 4}, 2,
                          &steps, error) ||
        !RCDuoTorchInvocation(&state, steps, "makeObjectsPerformSelector:",
                              (uint64_t[]){RC_TORCH_WORD(invoke)}, 1, YES,
                              &press, error) ||
        !RCDuoTorchClass(&state, "NSNotificationCenter", &centerClass,
                         error) ||
        !RCDuoTorchObject(&state, centerClass, "defaultCenter", NULL, 0,
                          &center, error) ||
        !RCDuoTorchClass(&state, "NSRunLoop", &runLoopClass, error) ||
        !RCDuoTorchObject(&state, runLoopClass, "mainRunLoop", NULL, 0,
                          &runLoop, error) ||
        !RCDuoTorchCached(&state, (__bridge const void *)NSRunLoopCommonModes,
                          &commonModes, @"common run loop modes", error)) {
        return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight sequence could not be created");
    }

    // The toggle's selector is only a stable, unique association key.
    uint64_t associated[4] = {
        manager, toggle, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC,
    };
    if (!RCDuoWakeCall(&state, associatedGet, associated, 2, NULL, 0,
                       &previous, @"flashlight existing link", error)) return NO;
    if (previous) return RCDuoFlashlightFail(error,
        @"The flashlight is already linked; restart before linking again");
    if (!RC_TORCH_IN_TIME("ready")) return NO;

    // The center does not retain its observer; SBAppIntentsCoordinator keeps
    // the manager, which owns the chain, as long as SpringBoard runs. The
    // timer does nothing until a press moves it. Registration comes last.
    if (!RCDuoWakeCall(&state, associatedSet, associated, 4, NULL, 0, NULL,
                       @"flashlight retain link", error) ||
        !RCDuoTorchSend(&state, runLoop, "addTimer:forMode:",
                        (uint64_t[]){timer, commonModes}, 2, NULL, error) ||
        // Samae links the manager itself to the same press, without a delay.
        // Two links toggle twice per press, so an earlier one is dropped.
        !RCDuoTorchSend(&state, center, "removeObserver:name:object:",
                        (uint64_t[]){manager, name, 0}, 3, NULL, error) ||
        !RCDuoTorchSend(&state, center, "addObserver:selector:name:object:",
                        (uint64_t[]){press, invoke, name, 0}, 4, NULL,
                        error)) return RCDuoFlashlightFail(error,
            @"SpringBoard flashlight observer was not registered");
    RCLog(logger,
          @"RC CAMERA_FLASHLIGHT PASS manager=0x%016llx press=0x%016llx elapsed_ms=%llu observer=1",
          manager, press, RC_TORCH_MS());
    return YES;
#undef RC_TORCH_WORD
#undef RC_TORCH_TEXT
#undef RC_TORCH_IN_TIME
#undef RC_TORCH_MS
}
