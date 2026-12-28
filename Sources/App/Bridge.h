#import <Foundation/Foundation.h>
#include <stdbool.h>

bool camera_torch_supported(void);
bool camera_torch_linked(void);
bool camera_torch_requires_reboot(void);
bool camera_torch_activate(double coefficient,
                           NSString * _Nullable * _Nullable error);
