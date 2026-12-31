#include "../Source/smc_decode.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(smc_key("PSTR") == 0x50535452);
    assert(smc_decode(smc_key("sp78"), (uint8_t[]){0x31, 0x80}, 2) == 49.5);
    assert(smc_decode(smc_key("sp78"), (uint8_t[]){0xff, 0x80}, 2) == -0.5);
    assert(smc_decode(smc_key("sp96"), (uint8_t[]){0x0f, 0x20}, 2) == 60.5);
    assert(smc_decode(smc_key("fpe2"), (uint8_t[]){0x00, 0x2a}, 2) == 10.5);
    assert(smc_decode(smc_key("flt "), (uint8_t[]){0, 0, 0x48, 0x42}, 4) == 50);
    assert(isnan(smc_decode(smc_key("flt "), (uint8_t[]){0,0,0x80,0x7f}, 4)));
    assert(isnan(smc_decode(smc_key("spas"), (uint8_t[]){1,2}, 2)));
    assert(isnan(smc_decode(smc_key("sp78"), (uint8_t[]){1}, 1)));
    puts("SMC decode tests passed");
    return 0;
}
