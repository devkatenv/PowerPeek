#ifndef POWERPEEK_USAGE_MATH_H
#define POWERPEEK_USAGE_MATH_H
#include <stdint.h>
#include <math.h>

// XNU CPU tick counters are uint32_t. Subtraction handles a normal wrap.
static inline double cpu_percent(const uint32_t previous[4], const uint32_t current[4]) {
    // Ordering: user, system, idle, nice (see CPU_STATE_*).
    uint64_t busy = (uint64_t)(uint32_t)(current[0] - previous[0]) +
                    (uint32_t)(current[1] - previous[1]) +
                    (uint32_t)(current[3] - previous[3]);
    uint64_t idle = (uint32_t)(current[2] - previous[2]);
    uint64_t total = busy + idle;
    return total ? (double)busy * 100.0 / (double)total : NAN;
}

// Activity Monitor-style physical RAM usage: app, wired and compressed pages.
// Reclaimable file/purgeable cache and swap are not counted as used RAM.
static inline double memory_used_bytes(uint64_t internal, uint64_t purgeable,
                                       uint64_t wired, uint64_t compressed,
                                       uint64_t page_size, uint64_t physical) {
    if (!page_size || !physical) return NAN;
    double apps = internal >= purgeable ? (double)(internal - purgeable) : 0;
    double used = (apps + (double)wired + (double)compressed) * (double)page_size;
    return fmin(used, (double)physical);
}
#endif
