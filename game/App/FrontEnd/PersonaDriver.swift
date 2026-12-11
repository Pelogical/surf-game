// Fresh-profile test mode (first five minutes, brief 3.10). DEBUG only: `-persona NAME` plays the first session by
// itself, the way one kind of new player would, with ordinary touches through the same path as a real thumb (the
// game's touch handlers and the front end's lesson tracking). Used by the capture pipeline to film a whole fresh-player
// session (`SCREENS="journey:newPlayer"` in game/ci/capture.sh) and by FirstSessionUITests.
//
//   newPlayer   does what the lesson line says, a beat after it appears; wanders gently otherwise
//   ignores     never touches the wave (the tips must not stall the game, and the waves must still end)
//   small       tiny, timid thumb movements (under the swing threshold)
//   oversteer   big fast swings all the time
//   arcade      knows games, not surfing: flicks and big swings from the first second
//   surfer      knows surfing, rarely plays games: slow, long, deliberate lines; waits before touching
//   wipeout     dives to the bottom on the first wave (wipes out), then plays like newPlayer
//   skipper     opens Pause on the first wave and skips the tips
//
// `-personaRides N` (default 6) waves, then Pause > End Session > Menu. The metrics are written to
// Documents/captures/journey-NAME.json (local file, no network).
#if DEBUG
import UIKit
import SurfFrontEnd

final class PersonaDriver {
    let name: String
    private unowned let fe: FrontEnd
    private let rides: Int
    /// The thumb, as the view controller takes real touches: phase, (touch id, view point).
    var onThumb: ((UITouch.Phase, (id: ObjectIdentifier, point: CGPoint)) -> Void)?
    /// Size of the view, and whether nothing covers the game (the studio intro).
    var viewSize: () -> CGSize = { UIScreen.main.bounds.size }
    var ready: () -> Bool = { true }

    private let token = NSObject()
    private var id: ObjectIdentifier { ObjectIdentifier(token) }
    private var t = 0.0, onScreen = 0.0
    private var lastScreen = ""
    /// The gesture being played: keyframes of (seconds, x offset, y offset) from the thumb's home.
    private var gesture: [(Double, CGFloat, CGFloat)] = []
    private var gestureT = 0.0
    private var down = false
    private var nextGestureAt = 0.0
    private var promptSeen: (Lesson, Double)?
    private var finished = false
    private var skipped = false

    static let names = ["newPlayer", "ignores", "small", "oversteer", "arcade", "surfer", "wipeout", "skipper"]

    init?(name: String, frontEnd: FrontEnd, rides: Int) {
        guard Self.names.contains(name) else { return nil }
        self.name = name
        fe = frontEnd
        self.rides = rides > 0 ? rides : 6
    }

    private var home: CGPoint { let s = viewSize(); return CGPoint(x: s.width * 0.5, y: s.height * 0.68) }

    func step(_ dt: Double) {
        t += dt
        guard ready() else { return }
        let screen = fe.stateString.split(separator: ";").first.map(String.init) ?? ""
        if screen != lastScreen { lastScreen = screen; onScreen = 0 } else { onScreen += dt }
        switch fe.nav.screen {
        case .title:
            if onScreen > 1.5 { fe.titleTapped() }
        case .surfing:
            surf(dt)
        case .sessionEnd:
            if onScreen > 3 { fe.go(.menu) }
        case .menu:
            if !finished && onScreen > 3 && fe.onboarding.state.rides >= rides { finish() }
        default:
            break
        }
    }

    private func surf(_ dt: Double) {
        let ob = fe.onboarding
        if ob.state.rides >= rides {
            release()
            if fe.nav.sheet == nil { fe.pause() } else if onScreen > 0.5 { fe.endSession() }
            return
        }
        // Hands off until the takeoff has handed the wave over (a touch in the cutscene would skip it).
        guard fe.nav.sheet == nil, ob.riding, ob.rideClock > 0 else { return release() }
        if name == "surfer" && ob.rideClock < 2 { return }
        if name == "skipper" && !skipped && ob.rideClock > 1.5 {
            skipped = true
            release()
            fe.pause()
            fe.skipTips()
            fe.resume()
            return
        }
        playGesture(dt)
        guard gesture.isEmpty, t >= nextGestureAt else { return }
        pickGesture(ob)
    }

    /// What this persona does next, given what is on screen.
    private func pickGesture(_ ob: Onboarding) {
        let firstWave = ob.state.rides == 0
        var persona = name
        if persona == "wipeout" && !firstWave { persona = "newPlayer" }
        if persona == "skipper" { persona = "newPlayer" }
        switch persona {
        case "ignores":
            nextGestureAt = t + 1000
        case "small":
            start([(0.6, -9, 0), (1.2, 9, 0), (1.8, 0, 0)], pause: 1.0)
        case "oversteer":
            start([(0.25, -140, 0), (0.55, 140, 0), (0.8, -140, 0), (1.05, 140, 0), (1.2, 0, 0)], pause: 0.2)
        case "arcade":
            // Swings and flicks, no patience: a climb, a hard right flick, an up flick.
            start([(0.35, -70, 0), (0.45, 10, 0), (0.6, 0, 0)], pause: 0.1)
            gesture.append((0.95, 0, -60)); gesture.append((1.0, 0, -70))
        case "surfer":
            start([(1.4, -90, 0), (2.8, 90, 0), (3.6, 0, 0)], pause: 1.2)
        case "wipeout":
            // Straight down the face and hold there.
            start([(0.3, 160, 0), (25, 160, 0)], pause: 0)
        default:   // newPlayer: does what the line says, a beat after it appears
            if let p = ob.prompt {
                if promptSeen?.0 != p.lesson { promptSeen = (p.lesson, t) }
                guard t - (promptSeen?.1 ?? t) > 0.8 else { return }
                switch p.lesson {
                case .move: start([(0.9, -70, 0), (2.0, 70, 0), (2.8, 0, 0)], pause: 0.6)
                case .turn: start([(0.8, -80, 0), (1.0, -80, 0), (1.08, 70, 0), (1.3, 70, 0)], pause: 1.5)   // a flick is 130 pt in 0.1 s
                case .energy: start([(0.25, -30, 0), (0.5, 30, 0), (0.75, -30, 0), (1.0, 30, 0), (1.25, -30, 0), (1.5, 30, 0),
                                     (1.75, -30, 0), (2.0, 30, 0), (2.25, 0, 0)], pause: 0.8)   // past minPumpSwing (about 22 pt)
                case .express: start([(0.8, -90, 0), (0.95, -90, 0), (1.0, -90, -70), (1.05, -90, -80)], pause: 2.0)
                }
            } else {
                // Gentle wandering: a slow climb and drop now and then.
                start([(1.2, -45, 0), (2.4, 45, 0), (3.0, 0, 0)], pause: 2.0)
            }
        }
    }

    private func start(_ keys: [(Double, CGFloat, CGFloat)], pause: Double) {
        gesture = keys
        gestureT = 0
        nextGestureAt = t + (keys.last?.0 ?? 0) + pause
    }

    private func playGesture(_ dt: Double) {
        guard !gesture.isEmpty else { return }
        gestureT += dt
        var prev: (Double, CGFloat, CGFloat) = (0, 0, 0)
        var at = CGPoint(x: home.x, y: home.y)
        for k in gesture {
            if gestureT <= k.0 {
                let f = CGFloat((gestureT - prev.0) / max(0.001, k.0 - prev.0))
                at = CGPoint(x: home.x + prev.1 + (k.1 - prev.1) * f, y: home.y + prev.2 + (k.2 - prev.2) * f)
                break
            }
            prev = k
            at = CGPoint(x: home.x + k.1, y: home.y + k.2)
        }
        if !down { down = true; onThumb?(.began, (id, home)) }
        onThumb?(.moved, (id, at))
        if gestureT > (gesture.last?.0 ?? 0) {
            onThumb?(.ended, (id, at))
            down = false
            gesture = []
        }
    }

    private func release() {
        if down { onThumb?(.ended, (id, home)); down = false }
        gesture = []
        nextGestureAt = t
    }

    /// Writes what the session measured, for the capture log and the PR.
    private func finish() {
        finished = true
        let m = fe.onboarding.state.metrics
        let out: [String: Any] = ["persona": name, "metrics": m.compact, "state": fe.stateString.components(separatedBy: ";hits=").first ?? ""]
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let dir = docs.appendingPathComponent("captures")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]) {
            try? d.write(to: dir.appendingPathComponent("journey-\(name).json"))
        }
        NSLog("[persona] %@ done: %@", name, m.compact)
    }
}
#endif
