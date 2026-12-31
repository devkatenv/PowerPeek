#include "sensors.h"
#include "smc_decode.h"
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>

typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint32_t limit[4];
    struct { uint32_t size, type; uint8_t attr; } info;
    uint8_t result, status, command;
    uint32_t index;
    unsigned char bytes[32];
} Packet;

_Static_assert(sizeof(Packet) == 80, "Unexpected AppleSMC request ABI");
_Static_assert(offsetof(Packet, bytes) == 48, "Unexpected AppleSMC data offset");

static io_connect_t port;
static uint32_t keys[3][512];
static unsigned counts[3];
static int ready;

void sensorReset(void) {
    if (port) IOServiceClose(port);
    port = 0;
    ready = 0;
    memset(counts, 0, sizeof(counts));
}

static int connectSMC(void) {
    if (port) return 1;
    io_service_t service = IOServiceGetMatchingService(0, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &port);
    IOObjectRelease(service);
    if (result != KERN_SUCCESS) port = 0;
    return port != 0;
}

static int readsmc(Packet in, Packet *out) {
    size_t len = sizeof(*out);
    memset(out, 0, sizeof(*out));
    return IOConnectCallStructMethod(port, 2, &in, sizeof(in), out, &len) == KERN_SUCCESS &&
           len == sizeof(*out) && !out->result;
}

static double smc_value(uint32_t key) {
    Packet in = {.key = key, .command = 9}, out;
    if (!connectSMC() || !readsmc(in, &out) || !out.info.size || out.info.size > 32)
        return NAN;
    in.command = 5;
    in.info = out.info;
    if (!readsmc(in, &out)) return NAN;
    return smc_decode(in.info.type, out.bytes, in.info.size);
}

static double celsius(uint32_t key) {
    double value = smc_value(key);
    return isfinite(value) && value > 0 && value < 130 ? value : NAN;
}

static void addKey(int group, const char *name) {
    uint32_t key = smc_key(name);
    for (unsigned i = 0; i < counts[group]; i++) if (keys[group][i] == key) return;
    if (counts[group] < 512 && isfinite(celsius(key))) keys[group][counts[group]++] = key;
}

#if defined(__aarch64__) || defined(__arm64__)
static void scanFamily(int group, char family, unsigned banks) {
    const char *suffix = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
    char key[5] = {'T', family, '0', '0', 0};
    for (unsigned bank = 0; bank < banks; bank++) {
        key[2] = '0' + bank;
        for (unsigned j = 0; suffix[j]; j++) {
            key[3] = suffix[j];
            addKey(group, key);
        }
    }
}
#endif

static void findSensors(void) {
    memset(counts, 0, sizeof(counts));
#if defined(__x86_64__)
    // Common Intel CPU die/core/package/proximity and GPU die/proximity sensors.
    const char *cpu[] = {"TC0D","TC0E","TC0F","TC0P","TC0H","TC0J","TC1D","TC1C",
        "TC2C","TC3C","TC4C","TC5C","TC6C","TC7C","TC8C","TCXC","TCGc","TCAD",
        "TC0C","TC1P","TC2P","TC3P","TC4P","TC5P","TC6P","TC7P","TC8P","TCPU"};
    const char *gpu[] = {"TG0D","TG0P","TG0H","TG0T","TG1D","TG1P","TG1H","TG1T",
        "TG2D","TG2P","TGDD","TGDP","TCGC"};
    for (unsigned i = 0; i < sizeof(cpu)/sizeof(cpu[0]); i++) addKey(0, cpu[i]);
    for (unsigned i = 0; i < sizeof(gpu)/sizeof(gpu[0]); i++) addKey(1, gpu[i]);
#else
    // Apple Silicon families retained from 2.1 and expanded for newer chips.
    scanFamily(0, 'p', 4);
    scanFamily(0, 'e', 2);
    scanFamily(1, 'g', 3);
    addKey(0, "TCMb");
#endif
    const char *battery[] = {"TB0T","TB1T","TB2T","TB3T","TB4T"};
    for (unsigned i = 0; i < sizeof(battery)/sizeof(battery[0]); i++) addKey(2, battery[i]);
    ready = 1;
}

double sensorPeak(int group) {
    if (group < 0 || group > 2 || !connectSMC()) return NAN;
    if (!ready) findSensors();
    double peak = NAN;
    for (unsigned i = 0; i < counts[group]; i++) peak = fmax(peak, celsius(keys[group][i]));
    return peak;
}

double powerSensor(int group) {
    if (group < 0 || group > 1) return NAN;
    // PDTR is DC adapter input, not the charger's rated power or wall consumption.
    // PSTR is internal system load. Not every Mac implements both.
    double value = smc_value(smc_key(group == 0 ? "PDTR" : "PSTR"));
    return isfinite(value) && value >= 0 && value <= 300 ? value : NAN;
}
