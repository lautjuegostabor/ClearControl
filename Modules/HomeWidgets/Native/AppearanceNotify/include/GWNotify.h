#ifndef GW_NOTIFY_H
#define GW_NOTIFY_H
#include <stdint.h>
#include <notify.h>
static inline uint32_t GWNotifyRegister(const char *name, int32_t *token) {
    return notify_register_check(name, token);
}
static inline uint32_t GWNotifyCancel(int32_t token) { return notify_cancel(token); }
static inline uint32_t GWNotifyGetState(int32_t token, uint64_t *state) {
    return notify_get_state(token, state);
}
static inline uint32_t GWNotifySetState(int32_t token, uint64_t state) {
    return notify_set_state(token, state);
}
#endif
