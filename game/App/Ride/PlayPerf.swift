import UIKit
import MetricKit
import os
import SurfRide

/// Performance of real play on the device (performance lab, owner brief 2026-12-10 section 7). Always on, in every
/// build: a few arithmetic operations per frame (SurfRide PerfRecorder), a memory and thermal sample every 2 s, and
/// signposts so an Instruments trace lines up with game moments. Nothing leaves the phone: the report is saved in
/// Documents/perf and copied from the Graphics Lab ("Play report"), and MetricKit's daily payloads are saved beside it.
///
/// The numbers are only phone numbers when they come from a phone. Simulator and CI runs produce the same report and
/// must be labelled as such (the device line says which).
final class PlayPerf: NSObject, MXMetricManagerSubscriber {
    static let shared = PlayPerf()

    private(set) var rec = PerfRecorder()
    private let signposter = OSSignposter(subsystem: "com.pelogical.surfexe", category: "frame")
    private var nextSampleS = 0.0
    private var sawFirstFrame = false
    private var coldLaunchS: Double?
    private var lastPhase = ""

    private override init() {
        super.init()
        rec.mark("launch")
        MXMetricManager.shared.add(self)
        NotificationCenter.default.addObserver(self, selector: #selector(save), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    /// Called once at startup so the launch mark and MetricKit subscription happen early.
    static func start() { _ = shared }

    // MARK: per frame

    /// One SpriteKit frame: seconds since the previous one, and the main-thread game work in it.
    func frame(interval: Double, work: Double, phase: String) {
        if !sawFirstFrame {
            sawFirstFrame = true
            coldLaunchS = Self.secondsSinceProcessStart()
            rec.mark("first_frame")
        }
        if phase != lastPhase { signposter.emitEvent("phase", "\(phase, privacy: .public)"); lastPhase = phase }
        rec.frame(intervalMs: interval * 1000, workMs: work * 1000, phase: phase)
        if interval > 1.0 / 30 { signposter.emitEvent("hitch", "\(interval * 1000, format: .fixed(precision: 1)) ms in \(phase, privacy: .public)") }
        if rec.elapsed >= nextSampleS {
            nextSampleS = rec.elapsed + 2
            rec.memory(mb: Self.footprintMB())
            rec.thermal(state: ProcessInfo.processInfo.thermalState.rawValue)
        }
    }

    /// Render cost of this frame (CPU render + upload, or Metal build + encode), measured around the ride draw.
    func render(seconds: Double) { rec.render(ms: seconds * 1000) }

    /// A named game moment (ride_start, barrel_in, results...): labels the hitches that follow and the load spans.
    func mark(_ name: String) {
        rec.mark(name)
        signposter.emitEvent("mark", "\(name, privacy: .public)")
    }

    func setRenderer(_ name: String) { if rec.renderer != name { rec.setRenderer(name); mark("renderer \(name)") } }

    /// Signpost interval for a block of work (visible in Instruments' Points of Interest / os_signpost tracks).
    func interval<T>(_ name: StaticString, _ body: () -> T) -> T {
        let id = signposter.makeSignpostID()
        let state = signposter.beginInterval(name, id: id)
        defer { signposter.endInterval(name, state) }
        return body()
    }

    // MARK: report

    func reportText() -> String {
        var extra: [String] = []
        if let c = coldLaunchS { extra.append(String(format: "load: process start -> first game frame %.2f s", c)) }
        extra.append("app size: \(Self.bundleMB()) MB installed bundle")
        let mk = Self.metricKitFiles()
        extra.append(mk.isEmpty ? "MetricKit: no daily payload yet (iOS delivers about once a day)"
                                : "MetricKit: \(mk.count) payload file(s) saved, newest \(mk.last!.lastPathComponent)")
        if let latest = mk.last, let s = Self.metricKitSummary(latest) { extra.append(s) }
        return rec.report(device: Self.deviceLine(), extra: extra)
    }

    @objc func save() {
        guard let dir = Self.perfDir() else { return }
        var j = rec.json(device: Self.deviceLine())
        if let c = coldLaunchS { j["processStartToFirstFrameS"] = c }
        j["bundleMB"] = Self.bundleMB()
        if let d = try? JSONSerialization.data(withJSONObject: j, options: [.prettyPrinted, .sortedKeys]) {
            try? d.write(to: dir.appendingPathComponent("play-latest.json"))
        }
        try? reportText().write(to: dir.appendingPathComponent("play-latest.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: MetricKit (free, on-device; payloads arrive about once a day)

    func didReceive(_ payloads: [MXMetricPayload]) {
        guard let dir = Self.perfDir() else { return }
        for p in payloads {
            let name = "metrickit-\(Int(p.timeStampEnd.timeIntervalSince1970)).json"
            try? p.jsonRepresentation().write(to: dir.appendingPathComponent(name))
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard let dir = Self.perfDir() else { return }
        for p in payloads {
            let name = "diagnostic-\(Int(p.timeStampEnd.timeIntervalSince1970)).json"
            try? p.jsonRepresentation().write(to: dir.appendingPathComponent(name))
        }
    }

    // MARK: helpers

    static func deviceLine() -> String {
        var u = utsname(); uname(&u)
        let model = withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
        #if targetEnvironment(simulator)
        let kind = "SIMULATOR (not a phone number)"
        #else
        let kind = "device"
        #endif
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(model) \(kind) iOS \(UIDevice.current.systemVersion) build \(build) screen \(UIScreen.main.maximumFramesPerSecond) Hz lowPower \(ProcessInfo.processInfo.isLowPowerModeEnabled)"
    }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    /// Wall-clock seconds since the kernel started this process (covers dyld and app init, which a timer in the app
    /// cannot see).
    static func secondsSinceProcessStart() -> Double? {
        var kinfo = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &kinfo, &size, nil, 0) == 0 else { return nil }
        let t = kinfo.kp_proc.p_un.__p_starttime
        let start = Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000
        return Date().timeIntervalSince1970 - start
    }

    static func bundleMB() -> Int {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: Bundle.main.bundleURL, includingPropertiesForKeys: [.fileSizeKey]) else { return -1 }
        var total = 0
        for case let u as URL in e { total += (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return total / 1_048_576
    }

    static func perfDir() -> URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let d = docs.appendingPathComponent("perf", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func metricKitFiles() -> [URL] {
        guard let d = perfDir(), let all = try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil) else { return [] }
        return all.filter { $0.lastPathComponent.hasPrefix("metrickit-") }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// A few headline numbers from a saved MetricKit payload (keys as Apple's JSON names them; missing ones skipped).
    static func metricKitSummary(_ url: URL) -> String? {
        guard let d = try? Data(contentsOf: url), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        var parts: [String] = []
        if let m = j["memoryMetrics"] as? [String: Any], let peak = m["peakMemoryUsage"] { parts.append("peak memory \(peak)") }
        if let c = j["cpuMetrics"] as? [String: Any], let t = c["cumulativeCPUTime"] { parts.append("CPU time \(t)") }
        if let g = j["gpuMetrics"] as? [String: Any], let t = g["cumulativeGPUTime"] { parts.append("GPU time \(t)") }
        if let a = j["animationMetrics"] as? [String: Any], let r = a["scrollHitchTimeRatio"] { parts.append("hitch ratio \(r)") }
        return parts.isEmpty ? nil : "MetricKit newest: " + parts.joined(separator: ", ")
    }
}
