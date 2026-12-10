// Founder feedback (internal builds only): Jack shakes the phone after a ride (or presses and holds with two fingers on
// a menu), types what went wrong, and shares one zip from the share sheet: the ride's report (SurfCore PlaytestReport:
// whole WaveRecord, every FreeOptions field, one input per rules tick, every rules event, ten samples a second of speed,
// momentum, position and camera, the wipeout, build and commit), a screenshot of the moment he reported, and a picture
// of the ride's last frame. tools/founder-report turns the zip into a regression fixture and a capture tape.
//
// Nothing is sent anywhere by the app: no network, no analytics, no third-party service. Reports stay in
// Documents/playtest-reports until Jack shares one himself, and the whole feature is off in App Store builds.
import UIKit
import SurfCore

enum FounderTools {
    /// On in Debug and in TestFlight builds (their receipt is the sandbox receipt); off in App Store builds.
    /// Launch argument `-founderTools NO` (or YES) overrides it, for tests.
    static let enabled: Bool = {
        if UserDefaults.standard.object(forKey: "founderTools") != nil { return UserDefaults.standard.bool(forKey: "founderTools") }
        #if DEBUG
        return true
        #else
        return isTestFlight
        #endif
    }()

    /// A TestFlight (or development) install: Apple names its receipt "sandboxReceipt". The App Store's is "receipt".
    static var isTestFlight: Bool { Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" }

    static var configuration: String {
        #if DEBUG
        return "Debug"
        #else
        return isTestFlight ? "Release (TestFlight)" : "Release"
        #endif
    }

    /// build-info.json, written into the app bundle at build time (project.yml postCompileScripts).
    static let buildInfo: [String: String] = {
        guard let url = Bundle.main.url(forResource: "build-info", withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o.compactMapValues { $0 as? String }.filter { !$0.value.isEmpty }
    }()
    static var buildCommit: String { buildInfo["commit"] ?? "unknown" }

    static func build(switches: [String: String]) -> PlaytestReport.Build {
        let info = Bundle.main.infoDictionary ?? [:]
        var sys = utsname()
        uname(&sys)
        let machine = withUnsafeBytes(of: &sys.machine) { raw in String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self) }
        var switches = switches
        if let ref = buildInfo["ref"] { switches["build.ref"] = ref }
        if let run = buildInfo["run"] { switches["build.run"] = run }
        return PlaytestReport.Build(version: info["CFBundleShortVersionString"] as? String ?? "?",
                                    build: info["CFBundleVersion"] as? String ?? "?", commit: buildCommit,
                                    configuration: configuration, device: machine,
                                    os: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)", switches: switches)
    }

    /// Launch arguments (the A/B switches and QA hooks are all launch arguments or defaults) as text.
    static func launchSwitches() -> [String: String] {
        var out: [String: String] = [:]
        for (k, v) in UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain) { out[k] = "\(v)" }
        return out
    }
}

/// Records the ride on screen for a founder report. GameScene calls it next to the capture recorder; it does nothing
/// when FounderTools is off.
final class FounderReporter {
    let enabled: Bool
    private var recorder: PlaytestRecorder?
    private weak var lastSim: FreeSim?
    /// The finished ride, kept until the next one starts (what a report taken on the results screen describes).
    private(set) var lastRide: PlaytestReport?
    /// The ride's last frame (PNG), taken when it ended.
    private(set) var lastRidePicture: Data?
    /// Asked once per ride end for a picture of the screen (set by the view controller).
    var takePicture: (() -> Data?)?
    /// The session mode ("arcade", "career", "practice" ...) and anything else the scene knows about the ride.
    var mode = "free"

    init(enabled: Bool = FounderTools.enabled) { self.enabled = enabled }

    func rideStarted(session: GameSession, settings: Settings, boardClass: String, boardDesign: String?, waveSource: String,
                     extraSwitches: [String: String] = [:]) {
        guard enabled else { return }
        let sim = session.sim
        let now = Date()
        let iso = ISO8601DateFormatter()
        let stamp = iso.string(from: now).replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
        let id = "\(stamp)-\(String(Int.random(in: 0x1000..<0x10000), radix: 16))"
        let ride = PlaytestReport.Ride(wave: sim.wave, waveSource: waveSource, options: .init(session.options),
                                       stance: settings.stance.rawValue, direction: settings.wave.rawValue, side: settings.side,
                                       boardClass: boardClass, boardDesign: boardDesign, mode: mode,
                                       settings: ["practice": "\(settings.practice)", "spot": settings.spot.rawValue])
        let dataDir = Bundle.main.resourceURL ?? URL(fileURLWithPath: "/")
        var switches = FounderTools.launchSwitches()
        for (k, v) in extraSwitches { switches[k] = v }
        let report = PlaytestReport(id: id, createdAt: iso.string(from: now), build: FounderTools.build(switches: switches),
                                    rules: PlaytestReport.rules(for: sim, dataDir: dataDir), ride: ride)
        recorder = PlaytestRecorder(report: report)
        lastSim = sim
    }

    func observe(_ input: FreeInput, _ events: [FreeEvent], sim: FreeSim) {
        guard let r = recorder, sim === lastSim else { return }
        r.observe(input, events, sim: sim)
    }

    func camera(_ c: PlaytestReport.CameraSample) { recorder?.camera(c) }

    /// The ride ended (wipeout text as shown, if any). Keeps the report and a picture of the last frame.
    func rideEnded(sim: FreeSim, wipeout: String?) {
        guard let r = recorder, sim === lastSim else { return }
        recorder = nil
        lastRide = r.close(sim: sim, wipeout: wipeout)
        lastRidePicture = nil
        // Outside the scene's update: the picture renders the scene once more.
        DispatchQueue.main.async { [weak self] in self?.lastRidePicture = self?.takePicture?() }
    }

    /// What a report taken now describes: the ride under way (up to this tick), or the last finished one.
    func current() -> (report: PlaytestReport, ridePicture: Data?)? {
        if let r = recorder, let sim = lastSim { return (r.close(sim: sim, wipeout: nil), nil) }
        return lastRide.map { ($0, lastRidePicture) }
    }
}
