#include "../Source/usage_math.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    uint32_t p[] = {10,20,30,40}, c[] = {20,30,100,50};
    assert(cpu_percent(p,c) == 30.0);
    assert(isnan(cpu_percent(p,p)));
    uint32_t w[] = {UINT32_MAX-9,0,UINT32_MAX-9,0}, x[] = {10,0,10,0};
    assert(cpu_percent(w,x) == 50.0);
    assert(cpu_percent(p,(uint32_t[]){10,20,40,40}) == 0.0);
    assert(cpu_percent(p,(uint32_t[]){20,20,30,40}) == 100.0);
    assert(memory_used_bytes(100,20,20,10,4096,1000000)==110*4096);
    assert(memory_used_bytes(100,20,20,10,16384,10000000)==110*16384);
    assert(memory_used_bytes(10,20,5,5,4096,1000000)==10*4096);
    assert(isnan(memory_used_bytes(1,0,1,1,0,1000)));
    assert(memory_used_bytes(1000,0,100,100,4096,1000)==1000);
    puts("CPU and RAM usage math tests passed");
    return 0;
}
