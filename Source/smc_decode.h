#ifndef POWERPEEK_SMC_DECODE_H
#define POWERPEEK_SMC_DECODE_H
#include <stdint.h>
#include <stddef.h>
#include <math.h>
#include <string.h>

static inline uint32_t smc_key(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16) |
           ((uint32_t)(uint8_t)s[2] << 8) | (uint8_t)s[3];
}

static inline int smc_hex(unsigned ch) {
    if (ch >= '0' && ch <= '9') return (int)ch - '0';
    if (ch >= 'a' && ch <= 'f') return (int)ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F') return (int)ch - 'A' + 10;
    return -1;
}

// SMC float values are little endian; 16-bit fixed point values are big endian.
static inline double smc_decode(uint32_t type, const uint8_t *bytes, size_t size) {
    if (type == smc_key("flt ") && size == 4) {
        const uint32_t raw = (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) |
            ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
        float value;
        memcpy(&value, &raw, sizeof(value));
        return isfinite(value) ? value : NAN;
    }
    unsigned prefix = type >> 16;
    if (size == 2 && (prefix == 0x7370 || prefix == 0x6670)) {
        int integer = smc_hex((type >> 8) & 0xff);
        int fraction = smc_hex(type & 0xff);
        int is_signed = prefix == 0x7370;
        if (integer < 0 || fraction < 0 || integer + fraction != (is_signed ? 15 : 16))
            return NAN;
        unsigned raw = ((unsigned)bytes[0] << 8) | bytes[1];
        int value = (is_signed && raw >= 0x8000) ? (int)raw - 65536 : (int)raw;
        return ldexp((double)value, -fraction);
    }
    return NAN;
}
#endif
