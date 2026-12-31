import AppKit
import IOKit

func watts(_ n: Double?) -> String {
    guard let n = n, n.isFinite else { return "—" }
    return String(format: "%.1f W", abs(n))
}
func percentText(_ n: Double) -> String {
    guard n.isFinite, (0...100).contains(n) else { return "—" }
    return String(format: "%.1f%%", n)
}
func gib(_ bytes: Double) -> String {
    String(format: "%.1f GiB", bytes / 1_073_741_824)
}
func ramLabel(_ used: Double) -> String {
    let total = Double(ProcessInfo.processInfo.physicalMemory)
    guard used.isFinite, used >= 0, total > 0, used <= total else { return "—" }
    return percentText(100 * used / total) + "  (" + gib(used) + " / " + gib(total) + ")"
}
func batteryFill(_ level: Int?) -> CGFloat {
    CGFloat(min(100, max(0, level ?? 0))) / 100
}
// A custom, continuously filled template glyph: same percentage drives the
// fill and adjacent numerical label. It follows light/dark menu bar tint.
func batteryImage(_ level: Int?) -> NSImage {
    let image = NSImage(size: NSSize(width: 25, height: 16), flipped: false) { rect in
        NSColor.black.setStroke()
        NSColor.black.setFill()
        let shell = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 2.5, width: 21, height: 11),
                                 xRadius: 2.6, yRadius: 2.6)
        shell.lineWidth = 1.3
        shell.stroke()
        NSBezierPath(roundedRect: NSRect(x: 22.9, y: 6, width: 1.7, height: 4),
                     xRadius: 0.8, yRadius: 0.8).fill()
        let width = 17.6 * batteryFill(level)
        if width > 0 {
            NSBezierPath(roundedRect: NSRect(x: 2.4, y: 4.1, width: width, height: 7.8),
                         xRadius: min(1.4, width / 2), yRadius: 1.4).fill()
        }
        if level == nil {
            NSBezierPath(rect: NSRect(x: 9.5, y: 7.2, width: 4, height: 1.6)).fill()
        }
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = level.map { "Battery charge \($0) percent" } ?? "Battery charge unavailable"
    return image
}
func validPower(_ n: Double?) -> Double? {
    guard let n = n, n.isFinite, (0...300).contains(n) else { return nil }
    return n
}
func batteryPercent(_ current: Double?, _ maximum: Double?) -> Int? {
    guard let current = current, let maximum = maximum,
          current.isFinite, maximum.isFinite, maximum > 0, current >= 0 else { return nil }
    return Int(min(100, current / maximum * 100).rounded())
}
enum PowerOrigin: String {
    case measured = "Hardware telemetry"
    case estimated = "Estimated from available power readings"
}
struct Reading {
    let adapter: Double?
    let battery: Double?
    let connected: Bool
    let level: Int?
    var cycles: Int? = nil
    var capacity: Double? = nil
    var adapterMethod: String = "Hardware telemetry"
    var loadMethod: String = "Hardware telemetry"
    var load: Double? = nil
    var batteryTemp: Double? = nil
    var adapterOrigin: PowerOrigin = .measured
    var loadOrigin: PowerOrigin = .measured
    var cycleLabel: String {
        guard let cycles = cycles, cycles >= 0 else { return "Battery cycles     —" }
        return "Battery cycles     " + String(cycles)
    }
    var percentLabel: String {
        guard let level = level else { return "—" }
        return String(level) + "%"
    }
    var mixed: Bool { connected && (battery ?? 0) < 0 && (adapter ?? 0) > 0 }
    var source: String {
        if mixed { return "Adapter + battery" }
        if !connected || ((battery ?? 0) < 0 && adapter == 0) { return "Battery" }
        guard let battery = battery else { return "Adapter connected" }
        if battery < 0 { return "Battery draining · plugged in" }
        return battery > 0 ? "Adapter · charging" : "Adapter · battery idle"
    }
    var title: String {
        if !connected { return "Bat " + watts(battery) }
        let approximate = adapter != nil && adapterOrigin == .estimated ? "~" : ""
        let prefix = mixed ? "Both " : ((battery ?? 0) > 0 ? "AC+ " : "AC ")
        return prefix + approximate + watts(adapter)
    }
    var capacityLabel: String {
        connected ? watts(capacity) : "Disconnected"
    }
    var utilizationLabel: String {
        guard connected, let capacity = capacity, capacity > 0, let adapter = adapter else { return "—" }
        // Values above 100% are unusual but should not be hidden by clamping.
        return (adapterOrigin == .estimated ? "~" : "") + String(format: "%.1f%%", adapter / capacity * 100)
    }
    var flow: String {
        guard let battery = battery else { return "Unavailable" }
        return (battery > 0 ? "Charging" : battery < 0 ? "Discharging" : "Idle") + "   " + watts(battery)
    }
    var adapterLabel: String {
        if !connected { return "Disconnected" }
        return (adapter != nil && adapterOrigin == .estimated ? "~" : "") + watts(adapter)
    }
    var loadLabel: String {
        (load != nil && loadOrigin == .estimated ? "~" : "") + watts(load)
    }
    // Do not treat charger capacity/negotiated wattage as live adapter draw.
    static func resolvePower(connected: Bool, battery: Double?, adapter: Double?, load: Double?)
        -> (adapter: Double?, load: Double?, adapterOrigin: PowerOrigin, loadOrigin: PowerOrigin) {
        var a = connected ? validPower(adapter) : 0
        var l = validPower(load)
        var ao = PowerOrigin.measured
        var lo = PowerOrigin.measured
        if let b = battery {
            if connected && a == nil, let measuredLoad = l, let estimate = validPower(measuredLoad + b) {
                a = estimate
                ao = .estimated
            } else if l == nil, let actualAdapter = a, let estimate = validPower(actualAdapter - b) {
                l = estimate
                lo = .estimated
            }
        }
        return (a, l, ao, lo)
    }
    static func sample() -> Reading? {
        let service = IOServiceGetMatchingService(0, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var data: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &data, kCFAllocatorDefault, 0) == 0,
              let d = data?.takeRetainedValue() as? [String: Any],
              let ac = d["ExternalConnected"] as? Bool else { return nil }
        let current = (d["CurrentCapacity"] as? NSNumber)?.doubleValue
        let maximum = (d["MaxCapacity"] as? NSNumber)?.doubleValue
        var battery: Double? = nil
        if let mv = d["Voltage"] as? NSNumber,
           let ma = (d["InstantAmperage"] ?? d["Amperage"]) as? NSNumber {
            let power = Double(ma.int32Value) * mv.doubleValue / 1e6
            if power.isFinite && mv.doubleValue > 0 && abs(power) <= 300 { battery = power }
        }
        let p = d["PowerTelemetryData"] as? [String: Any]
        let telemetryInput = validPower((p?["SystemPowerIn"] as? NSNumber).map { $0.doubleValue / 1000 })
        let telemetryLoad = validPower((p?["SystemLoad"] as? NSNumber).map { $0.doubleValue / 1000 })
        // Both paths are read-only. Prefer native telemetry but probe the
        // other source when the primary key is unavailable.
        func select(_ primary: Double?, _ primaryName: String,
                    _ fallback: () -> Double?, _ fallbackName: String) -> (Double?, String) {
            if let primary = primary { return (primary, primaryName) }
            if let other = fallback() { return (other, fallbackName) }
            return (nil, "Unavailable")
        }
        #if arch(arm64)
        let input = ac ? select(telemetryInput, "IORegistry SystemPowerIn", { validPower(powerSensor(0)) }, "SMC PDTR") : (0.0 as Double?, "Disconnected")
        let load = select(telemetryLoad, "IORegistry SystemLoad", { validPower(powerSensor(1)) }, "SMC PSTR")
        #else
        let input = ac ? select(validPower(powerSensor(0)), "SMC PDTR", { telemetryInput }, "IORegistry SystemPowerIn") : (0.0 as Double?, "Disconnected")
        let load = select(validPower(powerSensor(1)), "SMC PSTR", { telemetryLoad }, "IORegistry SystemLoad")
        #endif
        let power = resolvePower(connected: ac, battery: battery, adapter: input.0, load: load.0)
        let osLevel = osBatteryPercent()
        let level = osLevel.isFinite && (0...100).contains(osLevel)
            ? Int(osLevel.rounded()) : batteryPercent(current, maximum)
        let reportedCapacity = ac ? adapterCapacity() : Double.nan
        let registryCapacity = (d["AdapterDetails"] as? [String: Any])?["Watts"] as? NSNumber
        let capacity = ac ? (validPower(reportedCapacity).flatMap { $0 > 0 ? $0 : nil } ?? validPower(registryCapacity?.doubleValue).flatMap { $0 > 0 ? $0 : nil }) : nil
        let cycles = (d["CycleCount"] as? NSNumber)?.intValue
        return Reading(adapter: power.adapter, battery: battery, connected: ac,
                       level: level, cycles: cycles, capacity: capacity,
                       adapterMethod: power.adapterOrigin == .estimated ? "Estimated: measured system load + signed battery power" : input.1,
                       loadMethod: power.loadOrigin == .estimated ? "Estimated: adapter input − signed battery power" : load.1,
                       load: power.load,
                       batteryTemp: (d["Temperature"] as? NSNumber).map { $0.doubleValue / 100 }
                           .flatMap { (1...80).contains($0) ? $0 : nil },
                       adapterOrigin: power.adapterOrigin, loadOrigin: power.loadOrigin)
    }
}
func temp(_ x: Double?) -> String {
    guard let x = x, x.isFinite else { return "Unavailable" }
    return String(format: "%.1f °C", x)
}
func thermal() -> String {
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: return "Normal"
    case .fair: return "Fair"
    case .serious: return "Serious"
    case .critical: return "Critical"
    @unknown default: return "Unknown"
    }
}
struct Stats {
    var seconds=0.0, energy=0.0
    var minW=Double.infinity,maxW=0.0
    mutating func add(_ load:Double,_ dt:Double){
        guard load.isFinite && load >= 0 && dt>0 && dt<=50 else{return}
        energy += load*dt/3600
        seconds += dt
        minW = min(minW,load); maxW = max(maxW,load)
    }
    var average:Double? {seconds>0 ? energy*3600/seconds : nil}
    var summary:String {seconds>0 ? watts(average) + "  ·  " + (seconds<60 ? "\(Int(seconds)) s" : "\(Int(seconds/60)) min") : "—"}
}
func selfTest() {
    for (a, b, c, t) in [(5.0, 0.0, true, "AC 5.0 W"), (0, -8, false, "Bat 8.0 W"),
                         (10, -2, true, "Both 10.0 W"), (25, 17, true, "AC+ 25.0 W")] {
        precondition(Reading(adapter: a, battery: b, connected: c, level: 80).title == t)
    }
    for (count, expected) in [(nil as Int?, "—"), (-1, "—"), (0, "0"), (3, "3"), (1234, "1234")] {
        precondition(Reading(adapter: nil, battery: 0, connected: false, level: 80, cycles: count).cycleLabel == "Battery cycles     " + expected)
    }
    precondition(batteryPercent(80, 100) == 80)
    precondition(batteryPercent(4000, 5000) == 80)
    precondition(batteryPercent(100, 0) == nil)
    precondition(batteryPercent(nil, 100) == nil)
    precondition(batteryPercent(100.1, 100) == 100)
    let disconnected = Reading.resolvePower(connected: false, battery: -8, adapter: nil, load: nil)
    precondition(disconnected.adapter == 0 && disconnected.load == 8 && disconnected.loadOrigin == .estimated)
    let plugged = Reading.resolvePower(connected: true, battery: 3, adapter: nil, load: 10)
    precondition(plugged.adapter == 13 && plugged.adapterOrigin == .estimated)
    let missing = Reading.resolvePower(connected: true, battery: nil, adapter: nil, load: nil)
    precondition(missing.adapter == nil && missing.load == nil)
    let known = Reading.resolvePower(connected: true, battery: -3, adapter: 10, load: 15)
    precondition(known.adapter == 10 && known.load == 15 && known.loadOrigin == .measured)
    let impossible = Reading.resolvePower(connected: true, battery: -10, adapter: nil, load: 3)
    precondition(impossible.adapter == nil)
    precondition(batteryFill(0) == 0 && batteryFill(100) == 1 && batteryFill(50) == 0.5)
    precondition(batteryFill(-1) == 0 && batteryFill(101) == 1 && batteryFill(nil) == 0)
    precondition(Reading(adapter: 20, battery: 0, connected: true, level: 75, capacity: 40).utilizationLabel == "50.0%")
    precondition(Reading(adapter: nil, battery: 0, connected: true, level: 75, capacity: 40).utilizationLabel == "—")
    var test = Stats()
    test.add(10, 2); test.add(5, 30); test.add(90, 300)
    precondition(abs(test.average! - 170/32.0) < 0.001 && test.maxW == 10 && test.minW == 5)
    print("PowerPeekv4 logic self-tests passed.")
}
if CommandLine.arguments.contains("--self-test") || CommandLine.arguments.contains("--check") {
    selfTest()
    if CommandLine.arguments.contains("--check") {
        #if arch(arm64)
        print("Architecture: arm64 (Apple Silicon)")
        #else
        print("Architecture: x86_64 (Intel)")
        #endif
        print("macOS:", ProcessInfo.processInfo.operatingSystemVersionString)
        if let r = Reading.sample() {
            print(r.title, r.source, r.flow, r.percentLabel, r.loadLabel, thermal(), r.cycleLabel)
            print("Adapter input:", r.adapterLabel, "|", r.adapterMethod)
            print("Adapter capacity:", r.capacityLabel, "| Utilization:", r.utilizationLabel)
            print("Mac load:", r.loadLabel, "|", r.loadMethod)
            print("CPU:", temp(sensorPeak(0)))
            print("GPU:", temp(sensorPeak(1)))
            print("Battery:", temp(r.batteryTemp ?? sensorPeak(2)))
        } else {
            print("Battery telemetry unavailable on this computer.")
        }
        _ = cpuUsage()
        Thread.sleep(forTimeInterval: 1.0)
        print("CPU usage:", percentText(cpuUsage()))
        print("RAM usage:", ramLabel(ramUsageBytes()))
        sensorReset()
        usageReset()
    }
    exit(0)
}
final class Monitor:NSObject {
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let menu=NSMenu()
    let rows=(0..<22).map{_ in NSMenuItem()}
    var timer:Timer?
    var off=false
    var onStats=Stats(),offStats=Stats(),inputStats=Stats()
    var lastInput:(time:Double,power:Double,origin:PowerOrigin,method:String)?
    var inputEstimated = false
    var iconLevel: Int?
    var cpuPercent = Double.nan, memoryBytes = Double.nan
    var last:(time:Double,load:Double,origin:PowerOrigin)?
    var onEstimated = false, offEstimated = false
    var cpu=Double.nan,gpu=Double.nan,pack=Double.nan
    var peak=Double.nan
    var lastTemp = -100.0
    let toggle=NSMenuItem(title:"Show CPU in Menu Bar",action:#selector(toggleTemp),keyEquivalent:"")
    override init(){
        super.init()
        for (title,range) in [("PowerPeekv4   /   Live power",0...6),("CPU & memory",7...9),("Temperature",10...12),("Session   /   Mac power",13...17),("Session   /   Adapter input",18...21)] {
            if range.lowerBound>0 {menu.addItem(.separator())}
            // Disabled heading works on Monterey/Ventura and newer macOS.
            let heading = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            heading.isEnabled = false
            menu.addItem(heading)
            for i in range {menu.addItem(rows[i])}
        }
        menu.addItem(.separator())
        toggle.target=self
        toggle.state=UserDefaults.standard.bool(forKey:"hideCPU") ? .off : .on
        menu.addItem(toggle)
        menu.addItem(withTitle:"Reset Session",action:#selector(reset),keyEquivalent:"").target=self
        menu.addItem(withTitle:"Quit PowerPeekv4",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.menu=menu
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        item.button?.imagePosition = .imageLeading
        let center=NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(dark),name:NSWorkspace.screensDidSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(light),name:NSWorkspace.screensDidWakeNotification,object:nil)
        for n in [NSWorkspace.willSleepNotification,NSWorkspace.didWakeNotification] {
            center.addObserver(self,selector:#selector(gap),name:n,object:nil)
        }
        schedule()
    }
    @objc func gap(){last=nil;lastInput=nil;lastTemp = -100; sensorReset();usageReset();cpuPercent = .nan}
    @objc func dark(){off=true;schedule()}
    @objc func light(){off=false;schedule()}
    @objc func toggleTemp(){
        toggle.state = toggle.state == .on ? .off : .on
        UserDefaults.standard.set(toggle.state == .off,forKey:"hideCPU")
        refresh()
    }
    @objc func reset(){onStats=Stats();offStats=Stats();onEstimated=false;offEstimated=false;last=nil;lastInput=nil;inputStats=Stats();inputEstimated=false;peak = .nan;lastTemp = -100;usageReset();cpuPercent = .nan;refresh()}
    func schedule(){
        timer?.invalidate()
        last=nil;lastInput=nil;lastTemp = -100;usageReset();cpuPercent = .nan
        refresh()
        let t=Timer(timeInterval:off ? 30:2,repeats:true){[weak self] _ in self?.refresh()}
        t.tolerance=off ? 3:0.2
        RunLoop.main.add(t,forMode:.common)
        timer=t
    }
    func refresh(){
        guard let button=item.button else{return}
        let now=ProcessInfo.processInfo.systemUptime
        let sampledCPU = cpuUsage()
        cpuPercent = sampledCPU
        memoryBytes = ramUsageBytes()
        guard let r=Reading.sample() else {
            button.title=" —  Power —"; iconLevel=nil; button.image=batteryImage(nil); button.toolTip="Power data unavailable"
            rows.forEach{$0.toolTip=nil; $0.title="—"}
            rows[7].title = "CPU usage     " + percentText(cpuPercent)
            rows[8].title = "RAM usage     " + ramLabel(memoryBytes)
            last=nil;lastInput=nil;return
        }
        if r.connected, let input = r.adapter {
            if let previous=lastInput, previous.origin == r.adapterOrigin, previous.method == r.adapterMethod {
                let dt = now-previous.time
                inputStats.add((previous.power+input)/2,dt)
                if dt > 0 && dt <= 50 { inputEstimated = inputEstimated || r.adapterOrigin == .estimated }
            }
            lastInput=(now,input,r.adapterOrigin,r.adapterMethod)
        } else { lastInput=nil }
        if now-lastTemp>=5 {
            cpu=sensorPeak(0);gpu=sensorPeak(1);pack=r.batteryTemp ?? sensorPeak(2)
            peak=fmax(peak,cpu);lastTemp=now
        }
        if let load=r.load {
            if let prev=last, prev.origin == r.loadOrigin {
                let dt=now-prev.time, mean=(load+prev.load)/2
                if off { offStats.add(mean,dt); offEstimated = offEstimated || r.loadOrigin == .estimated }
                else { onStats.add(mean,dt); onEstimated = onEstimated || r.loadOrigin == .estimated }
            }
            last=(now,load,r.loadOrigin)
        } else {last=nil}
        let state=thermal()
        let warning=["Critical","Serious"].contains(state) ? "  ⚠︎" : ""
        let suffix=toggle.state == .on && cpu.isFinite ? String(format:"  %.0f°",cpu) : ""
        button.title=" " + r.percentLabel + "  " + r.title + suffix + warning
        if button.image == nil || iconLevel != r.level {
            button.image=batteryImage(r.level)
            iconLevel=r.level
        }
        let total=onStats.seconds+offStats.seconds
        let span=total>0 ? watts(min(onStats.minW,offStats.minW))+" – "+watts(max(onStats.maxW,offStats.maxW)) : "—"
        let estimatedPrefix = (onEstimated || offEstimated) && total > 0 ? "~" : ""
        let energyLabel = total > 0
            ? estimatedPrefix + String(format: "%.3f Wh", onStats.energy + offStats.energy)
            : "—"
        let onAverage = (onEstimated && onStats.seconds > 0 ? "~" : "") + onStats.summary
        let offAverage = (offEstimated && offStats.seconds > 0 ? "~" : "") + offStats.summary
        var values: [String] = []
        values.append(r.source + "   ·   " + r.percentLabel)
        values.append("Adapter input     " + r.adapterLabel)
        values.append("Adapter capacity     " + r.capacityLabel)
        values.append("Adapter utilization     " + r.utilizationLabel)
        values.append("Battery     " + r.flow)
        values.append(r.cycleLabel)
        values.append("Mac load     " + r.loadLabel)
        values.append("CPU usage     " + percentText(cpuPercent))
        values.append("RAM usage     " + ramLabel(memoryBytes))
        values.append("CPU high     " + temp(cpu))
        values.append("GPU high     " + temp(gpu))
        values.append("Battery     " + temp(pack))
        values.append("Thermal pressure     " + state)
        values.append("Display on avg     " + onAverage)
        values.append("Display off avg     " + offAverage)
        values.append("Load range     " + estimatedPrefix + span)
        values.append("Mac energy     " + energyLabel)
        values.append("CPU peak     " + temp(peak))
        let inputPrefix = inputEstimated && inputStats.seconds > 0 ? "~" : ""
        values.append("Input average     " + inputPrefix + inputStats.summary)
        values.append("Input range     " + (inputStats.seconds > 0 ? inputPrefix + watts(inputStats.minW) + " – " + watts(inputStats.maxW) : "—"))
        values.append("Input energy     " + (inputStats.seconds > 0 ? inputPrefix + String(format: "%.3f Wh",inputStats.energy) : "—"))
        values.append("Input source     " + r.adapterMethod)
        for (row,label) in zip(rows,values){row.title=label}
        rows[5].toolTip=r.cycles.map{"Battery cycle count: "+String($0)}
        rows[1].toolTip = r.adapter == nil ? "Live DC adapter input unavailable. Capacity is not a live reading." : r.adapterMethod
        rows[2].toolTip = "Reported adapter capacity, not real-time draw."
        rows[3].toolTip = "Live input divided by reported capacity; ~ denotes an estimate."
        rows[6].toolTip = r.load == nil ? "System load unavailable on this hardware." : r.loadMethod
        rows[7].toolTip="Aggregate CPU utilization across all logical cores, normalized to 0–100%."
        rows[8].toolTip="Physical memory used: app + wired + compressed, excluding reclaimable caches."
        rows[9].toolTip="Hottest available CPU sensor now"
        rows[10].toolTip="Hottest available GPU sensor now"
        rows[20].toolTip="Sampled DC energy entering the Mac while connected; gaps excluded."
        button.toolTip=[values[0],values[1],values[2],values[4],values[7],values[8],values[9]].joined(separator:"\n")
    }
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let monitor=Monitor()
app.run()
