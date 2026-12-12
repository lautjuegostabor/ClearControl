#include "GWNotify.h"
uint32_t GWNotifySDKProbe(const char *name) {
    int32_t token = -1;
    uint64_t state = 0;
    uint32_t status = GWNotifyRegister(name, &token);
    if (status != 0) return status;
    status = GWNotifySetState(token, 42);
    if (status == 0) status = GWNotifyGetState(token, &state);
    uint32_t cancelStatus = GWNotifyCancel(token);
    return status != 0 ? status : cancelStatus;
}
