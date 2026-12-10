import Foundation

/// Performance recorder for real play (no UIKit, so it is tested on Linux). The app feeds it one line per displayed
/// frame; it keeps fixed-size histograms and a capped hitch list, so recording never allocates per frame after warm-up
/// and costs well under a microsecond. It reports milliseconds, p95/p99 and the worst frames, never "FPS".
///
/// Phases split the numbers by what was on screen (riding, takeoff, menus...), because a menu frame and a riding frame
/// have different budgets. Marks ("ride_start", "first_barrel", "results"...) are attached to the hitches that follow
/// them, so a hitch report says what the game was doing.
public struct PerfRecorder {
    /// Histogram of milliseconds: 0.25 ms bins up to 50 ms, then one overflow bin. Exact max kept separately.
    public struct Histogram: Codable, Equatable {
        public static let binMs = 0.25, bins = 200
        public private(set) var counts = [Int](repeating: 0, count: Histogram.bins + 1)
        public private(set) var n = 0
        public private(set) var sum = 0.0
        public private(set) var maxMs = 0.0

        public init() {}

        public mutating func add(_ ms: Double) {
            guard ms.isFinite, ms >= 0 else { return }
            let i = min(Histogram.bins, Int(ms / Histogram.binMs))
            counts[i] += 1; n += 1; sum += ms; maxMs = max(maxMs, ms)
        }

        public var mean: Double { n == 0 ? 0 : sum / Double(n) }

        /// Upper edge of the bin holding the p-th sample (conservative: never under-reports). Overflow returns the max.
        public func quantile(_ p: Double) -> Double {
            guard n > 0 else { return 0 }
            let target = max(1, Int((Double(n) * p).rounded(.up)))
            var seen = 0
            for (i, c) in counts.enumerated() {
                seen += c
                if seen >= target { return i == Histogram.bins ? maxMs : min(maxMs, Double(i + 1) * Histogram.binMs) }
            }
            return maxMs
        }

        /// Share of samples strictly over `ms` (bin-resolution).
        public func shareOver(_ ms: Double) -> Double {
            guard n > 0 else { return 0 }
            let from = min(Histogram.bins, Int(ms / Histogram.binMs) + 1)
            return Double(counts[from...].reduce(0, +)) / Double(n)
        }

        public mutating func merge(_ o: Histogram) {
            for i in counts.indices { counts[i] += o.counts[i] }
            n += o.n; sum += o.sum; maxMs = max(maxMs, o.maxMs)
        }
    }

    public struct Hitch: Codable, Equatable {
        public var atS: Double        // seconds since the recorder started
        public var intervalMs: Double // display interval of the late frame
        public var workMs: Double     // main-thread game work in that frame
        public var renderMs: Double   // render cost in that frame (CPU render + upload, or Metal build + encode)
        public var phase: String
        public var lastMark: String   // most recent mark, and how long before the hitch
        public var sinceMarkS: Double
    }

    public struct PhaseStats: Codable, Equatable {
        public var interval = Histogram()
        public var work = Histogram()
        public var render = Histogram()
        public var seconds = 0.0
        public init() {}
    }

    /// A frame counts as a hitch when its display interval is over this (two 60 Hz frames).
    public var hitchMs = 1000.0 / 60 * 2
    public static let maxHitches = 64

    public private(set) var phases: [String: PhaseStats] = [:]
    public private(set) var hitches: [Hitch] = []
    public private(set) var droppedHitches = 0
    public private(set) var marks: [(name: String, atS: Double)] = []
    public private(set) var memoryMB: [(atS: Double, mb: Double)] = []
    public private(set) var thermal: [(atS: Double, state: Int)] = []
    public private(set) var renderer = "CPU 130x282"
    public private(set) var elapsed = 0.0
    private var lastMark = ("start", 0.0)
    private var pendingRender = 0.0

    public init() {}

    public mutating func setRenderer(_ name: String) { renderer = name }

    /// One named moment (ride start, first barrel, results...). Kept in order; also the label for later hitches.
    public mutating func mark(_ name: String) {
        lastMark = (name, elapsed)
        if marks.count < 512 { marks.append((name, elapsed)) }
    }

    /// Render cost of the frame being built; attached to the next `frame` call.
    public mutating func render(ms: Double) { pendingRender += ms }

    /// One displayed frame. `intervalMs` = time since the previous frame; `workMs` = main-thread game work.
    /// The first frame after a pause (interval over 1 s: backgrounded, a modal) is not a hitch and is not counted.
    public mutating func frame(intervalMs: Double, workMs: Double, phase: String) {
        let r = pendingRender; pendingRender = 0
        guard intervalMs > 0, intervalMs < 1000 else { if intervalMs >= 1000 { mark("resume") }; return }
        elapsed += intervalMs / 1000
        var p = phases[phase] ?? PhaseStats()
        p.interval.add(intervalMs); p.work.add(workMs); if r > 0 { p.render.add(r) }
        p.seconds += intervalMs / 1000
        phases[phase] = p
        if intervalMs > hitchMs {
            let h = Hitch(atS: elapsed, intervalMs: intervalMs, workMs: workMs, renderMs: r, phase: phase,
                          lastMark: lastMark.0, sinceMarkS: elapsed - lastMark.1)
            if hitches.count < PerfRecorder.maxHitches { hitches.append(h) } else { droppedHitches += 1 }
        }
    }

    public mutating func memory(mb: Double) { if memoryMB.count < 4096 { memoryMB.append((elapsed, mb)) } }

    public mutating func thermal(state: Int) {
        if thermal.last?.state != state { thermal.append((elapsed, state)) }
    }

    /// Seconds between the first `from` mark and the first `to` mark after it, if both happened.
    public func span(from: String, to: String) -> Double? {
        guard let a = marks.firstIndex(where: { $0.name == from }),
              let b = marks[a...].first(where: { $0.name == to }) else { return nil }
        return b.atS - marks[a].atS
    }

    /// Memory growth in MB per 10 minutes over the session, least squares; nil with fewer than 10 samples or 2 min.
    public func memoryGrowthPer10Min() -> Double? {
        guard memoryMB.count >= 10, let f = memoryMB.first, let l = memoryMB.last, l.atS - f.atS >= 120 else { return nil }
        let n = Double(memoryMB.count)
        let mx = memoryMB.reduce(0) { $0 + $1.atS } / n, my = memoryMB.reduce(0) { $0 + $1.mb } / n
        var num = 0.0, den = 0.0
        for s in memoryMB { num += (s.atS - mx) * (s.mb - my); den += (s.atS - mx) * (s.atS - mx) }
        return den == 0 ? nil : num / den * 600
    }

    // MARK: report

    /// Plain-text report, one phase per row, then hitches. Device numbers only when produced on a device.
    public func report(device: String, extra: [String] = []) -> String {
        func f(_ x: Double) -> String { String(format: "%.2f", x) }
        func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s + " " : s + String(repeating: " ", count: n - s.count) }
        var lines = ["SURF.EXE play report — \(device)",
                     "renderer \(renderer), \(String(format: "%.0f", elapsed)) s recorded, hitch = frame over \(String(format: "%.1f", hitchMs)) ms",
                     "phase      secs   frame mean/p95/p99/max      >25ms    >33ms  work mean/p99   render mean/p99"]
        for (name, p) in phases.sorted(by: { $0.value.seconds > $1.value.seconds }) {
            let iv = p.interval
            lines.append(pad(name, 10) + pad(String(format: "%.0f", p.seconds), 7)
                         + pad("\(f(iv.mean))/\(f(iv.quantile(0.95)))/\(f(iv.quantile(0.99)))/\(f(iv.maxMs))", 28)
                         + pad(String(format: "%.1f%%", iv.shareOver(1000.0 / 60 * 1.5) * 100), 9)
                         + pad(String(format: "%.1f%%", iv.shareOver(1000.0 / 30 * 1.0) * 100), 7)
                         + pad("\(f(p.work.mean))/\(f(p.work.quantile(0.99)))", 16)
                         + (p.render.n > 0 ? "\(f(p.render.mean))/\(f(p.render.quantile(0.99)))" : "-"))
        }
        if let a = span(from: "launch", to: "title") { lines.append("load: launch -> title \(f(a)) s") }
        if let a = span(from: "ride_request", to: "ride_start") { lines.append("load: ride request -> riding \(f(a)) s") }
        if let first = memoryMB.first, let peak = memoryMB.map(\.mb).max() {
            var m = "memory: start \(String(format: "%.0f", first.mb)) MB, peak \(String(format: "%.0f", peak)) MB"
            if let g = memoryGrowthPer10Min() { m += ", trend \(String(format: "%+.1f", g)) MB per 10 min" }
            lines.append(m)
        }
        if !thermal.isEmpty {
            lines.append("thermal (0 nominal .. 3 critical): " + thermal.map { "\($0.state)@\(String(format: "%.0f", $0.atS))s" }.joined(separator: " "))
        }
        let worst = hitches.sorted { $0.intervalMs > $1.intervalMs }.prefix(12)
        if !worst.isEmpty {
            lines.append("worst hitches (\(hitches.count + droppedHitches) total): ms  work  render  phase  after")
            for h in worst {
                lines.append("  \(f(h.intervalMs))  \(f(h.workMs))  \(f(h.renderMs))  \(h.phase)  \(h.lastMark)+\(String(format: "%.1f", h.sinceMarkS))s @\(String(format: "%.0f", h.atS))s")
            }
        }
        return (lines + extra).joined(separator: "\n")
    }

    /// Machine-readable form for the budgets check and for saving to Documents.
    public func json(device: String) -> [String: Any] {
        var ph: [String: Any] = [:]
        for (k, p) in phases {
            func h(_ x: Histogram) -> [String: Double] {
                ["n": Double(x.n), "mean": x.mean, "p50": x.quantile(0.5), "p95": x.quantile(0.95), "p99": x.quantile(0.99), "max": x.maxMs]
            }
            ph[k] = ["seconds": p.seconds, "frame": h(p.interval), "work": h(p.work), "render": h(p.render),
                     "over25": p.interval.shareOver(25), "over33": p.interval.shareOver(1000.0 / 30)]
        }
        var out: [String: Any] = ["device": device, "renderer": renderer, "seconds": elapsed, "phases": ph,
                                  "hitches": hitches.map { ["atS": $0.atS, "ms": $0.intervalMs, "workMs": $0.workMs, "renderMs": $0.renderMs,
                                                            "phase": $0.phase, "after": $0.lastMark, "sinceMarkS": $0.sinceMarkS] },
                                  "hitchesDropped": droppedHitches,
                                  "thermal": thermal.map { ["atS": $0.atS, "state": $0.state] },
                                  "marks": marks.map { ["name": $0.name, "atS": $0.atS] }]
        if let peak = memoryMB.map(\.mb).max() { out["memoryPeakMB"] = peak }
        if let g = memoryGrowthPer10Min() { out["memoryGrowthMBPer10Min"] = g }
        if let a = span(from: "launch", to: "title") { out["launchToTitleS"] = a }
        if let a = span(from: "ride_request", to: "ride_start") { out["rideRequestToRidingS"] = a }
        return out
    }
}
