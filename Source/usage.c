#include "sensors.h"
#include "usage_math.h"
#include <mach/mach.h>
#include <mach/host_info.h>
#include <mach/mach_host.h>
#include <mach/vm_statistics.h>
#include <sys/sysctl.h>
#include <string.h>

static uint32_t previous[4];
static int have_previous;

void usageReset(void) { have_previous = 0; }

// An aggregate across every logical core, normalized to 0–100%.
double cpuUsage(void) {
    host_cpu_load_info_data_t load = {0};
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    host_t host = mach_host_self();
    kern_return_t result = host_statistics(host, HOST_CPU_LOAD_INFO,
                                            (host_info_t)&load, &count);
    mach_port_deallocate(mach_task_self(), host);
    if (result != KERN_SUCCESS || count < HOST_CPU_LOAD_INFO_COUNT) {
        usageReset();
        return NAN;
    }
    uint32_t ticks[4] = {load.cpu_ticks[CPU_STATE_USER], load.cpu_ticks[CPU_STATE_SYSTEM],
                         load.cpu_ticks[CPU_STATE_IDLE], load.cpu_ticks[CPU_STATE_NICE]};
    double value = have_previous ? cpu_percent(previous, ticks) : NAN;
    memcpy(previous, ticks, sizeof(previous));
    have_previous = 1;
    return value;
}

double ramUsageBytes(void) {
    vm_statistics64_data_t vm = {0};
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    vm_size_t page_size = 0;
    uint64_t physical = 0;
    size_t bytes = sizeof(physical);
    host_t host = mach_host_self();
    kern_return_t stats_result = host_statistics64(host, HOST_VM_INFO64,
                                                   (host_info64_t)&vm, &count);
    kern_return_t size_result = host_page_size(host, &page_size);
    mach_port_deallocate(mach_task_self(), host);
    if (stats_result != KERN_SUCCESS || size_result != KERN_SUCCESS ||
        count < HOST_VM_INFO64_COUNT ||
        sysctlbyname("hw.memsize", &physical, &bytes, NULL, 0) != 0 ||
        bytes != sizeof(physical)) return NAN;
    return memory_used_bytes(vm.internal_page_count, vm.purgeable_count,
                             vm.wire_count, vm.compressor_page_count,
                             page_size, physical);
}

// Public Power Sources API supplies the OS-reported charge fraction and rated
// adapter capacity. Neither the adapter rating nor its negotiated current is
// used to calculate live input watts.
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>
#include <CoreFoundation/CoreFoundation.h>

static double dictionary_number(CFDictionaryRef dict, CFStringRef key) {
    if (!dict) return NAN;
    CFTypeRef value = CFDictionaryGetValue(dict, key);
    double result = NAN;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID())
        CFNumberGetValue((CFNumberRef)value, kCFNumberDoubleType, &result);
    return result;
}
double osBatteryPercent(void) {
    double percent = NAN;
    CFTypeRef info = IOPSCopyPowerSourcesInfo();
    if (!info) return NAN;
    CFArrayRef sources = IOPSCopyPowerSourcesList(info);
    if (sources) {
        for (CFIndex i = 0; i < CFArrayGetCount(sources); ++i) {
            CFDictionaryRef d = IOPSGetPowerSourceDescription(info, CFArrayGetValueAtIndex(sources,i));
            if (!d) continue;
            CFTypeRef type = CFDictionaryGetValue(d, CFSTR(kIOPSTypeKey));
            if (!type || !CFEqual(type, CFSTR(kIOPSInternalBatteryType))) continue;
            double now = dictionary_number(d, CFSTR(kIOPSCurrentCapacityKey));
            double max = dictionary_number(d, CFSTR(kIOPSMaxCapacityKey));
            if (isfinite(now) && isfinite(max) && now >= 0 && max > 0)
                percent = fmin(100, 100 * now / max);
            break;
        }
        CFRelease(sources);
    }
    CFRelease(info);
    return percent;
}
double adapterCapacity(void) {
    CFDictionaryRef d = IOPSCopyExternalPowerAdapterDetails();
    if (!d) return NAN;
    double watts = dictionary_number(d, CFSTR(kIOPSPowerAdapterWattsKey));
    CFRelease(d);
    return isfinite(watts) && watts > 0 && watts <= 300 ? watts : NAN;
}
