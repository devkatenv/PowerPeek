#ifndef POWERPEEK_SENSORS_H
#define POWERPEEK_SENSORS_H
// Read-only SMC calls. Missing/invalid readings are NAN, never fabricated zero.
double sensorPeak(int group);
double powerSensor(int group);
void sensorReset(void);
// Lightweight kernel counters; first CPU sample has no interval and returns NAN.
double cpuUsage(void);
double ramUsageBytes(void);
void usageReset(void);
double osBatteryPercent(void);
double adapterCapacity(void);
#endif
