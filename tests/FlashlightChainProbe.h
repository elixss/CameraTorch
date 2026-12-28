// SPDX-License-Identifier: GPL-3.0-only
#import <Foundation/Foundation.h>

/// Builds the real flashlight chain with local calls and checks its timing.
BOOL RunFlashlightChainProbe(void (^record)(NSString *line));
