// The front end's brain in the app: the navigator, saved picks, the Free Surf session ledger and the reward queue,
// wired to the game through `GameHost` and to the meta game through `GameDataPort`. The scene draws whatever this says.
import Foundation
import SurfFrontEnd

/// UserDefaults as the prefs store.
final class DefaultsStore: KeyValueStore {
    private let d: UserDefaults
    init(_ d: UserDefaults = .standard) { self.d = d }
    func data(for key: String) -> Data? { d.data(forKey: key) }
    func set(_ data: Data?, for key: String) { d.set(data, forKey: key) }
}

final class FrontEnd {
    let port: GameDataPort
    private let store: KeyValueStore
    weak var host: GameHost?
    var prefs: FrontEndPrefs { didSet { if prefs != oldValue { prefs.save(store) } } }
    private(set) var nav = Navigator()
    private(set) var ledger = SessionLedger()
    var feed = RewardFeed()
    /// Stance and wave direction live in the game's own settings.
    var settings: Settings { didSet { settings.save() } }
    var now: () -> Date = { Date() }

    /// The scene redraws when this fires.
    var onChange: (() -> Void)?
    /// A wave finished: the scene shows the score card.
    var onWave: ((WaveReport, RideSummary) -> Void)?

    /// Seconds the score card floats before the next wave starts by itself.
    static let scoreCardSeconds = 2.0

    init(port: GameDataPort, store: KeyValueStore, settings: Settings) {
        self.port = port
        self.store = store
        self.settings = settings
        prefs = FrontEndPrefs.load(store)
        if port.breakInfo(prefs.breakId)?.surfable != true, let b = port.activeBreak { prefs.breakId = b.id }
        if let l = port.savedLook { prefs.appearance = l }
    }

    // MARK: navigation

    func go(_ s: Screen) {
        nav.open(s)
        remember(s)
        // A pack the app closed in the middle of opening shows again, same cards, the first time the menu appears.
        if s == .menu, !checkedPendingReveal {
            checkedPendingReveal = true
            if port.resumeReveal()?.isEmpty == false { nav.present(.packOpening(packId: Self.resumePackId, fromStack: true)) }
        }
        onChange?()
    }
    static let resumePackId = "__resume__"
    private var checkedPendingReveal = false

    /// A tab or chip within the page: no Back step.
    func switchTo(_ s: Screen) {
        nav.replace(s)
        remember(s)
        onChange?()
    }

    private func remember(_ s: Screen) {
        switch s {
        case .mySurfer(let t): prefs.surferTab = t
        case .shop(let sec): prefs.shopSection = sec; prefs.seenDrop = WeeklyClock.dropId(now())
        default: break
        }
    }

    func present(_ s: Sheet) { nav.present(s); onChange?() }
    func dismissSheet() { nav.dismissSheet(); onChange?() }

    func back() { apply(nav.back()); onChange?() }

    /// The SURF button.
    func returnToWater() { apply(nav.returnToWater()); onChange?() }

    func surf(_ mode: PlayChoice) {
        ledger = SessionLedger()
        lastHeat = nil
        switch mode {
        case .freeSurf:
            port.beginSession(breakId: prefs.breakId, practice: prefs.takeoff == .practice)
        case .career(let b):
            // The stop's contest when that is what is next; otherwise its challenges, in a normal session.
            var contest = false
            if case .contest(let id, _) = port.career.next, id == b { contest = port.beginHeat(breakId: b) }
            if !contest { port.beginSession(breakId: b, practice: false) }
        }
        apply(nav.surf(mode))
        onChange?()
    }

    func pause() { apply(nav.pause()); onChange?() }
    func resume() { apply(nav.resume()); onChange?() }

    /// Pause > My Surfer / Settings / Shop: the session waits underneath.
    func leavePaused(to s: Screen) {
        nav.leavePaused(to: s)
        remember(s)
        onChange?()
    }

    func endSession() {
        if port.heat != nil {
            lastHeat = port.finishHeat()
            if let h = lastHeat {
                for line in h.rewards { feed.post(.card, line, detail: h.breakName.uppercased()) }
            }
        } else {
            port.finishSession()
        }
        apply(nav.endSession())
        // A Career session with no contest has no results page.
        if case .sessionEnd(.career) = nav.screen, lastHeat == nil { nav.open(.menu) }
        onChange?()
    }

    /// A brand-new player (no rides, controls lesson not seen): the title goes straight to the first wave.
    var isFirstTime: Bool { port.player.rides == 0 && prefs.showHints && !prefs.hasSeen(.ride) }

    /// The last finished heat, for its results page.
    private(set) var lastHeat: HeatResult?

    /// Runs a Career heat's clock while in the water and not paused. Ends the heat at the horn, once the card is gone.
    func tickHeat(_ dt: Double, cardShowing: Bool) {
        guard nav.screen.inWater, nav.sheet == nil, port.heat != nil else { return }
        for line in port.advanceHeat(seconds: dt) { feed.post(.toast, line, detail: "") }
        if port.heat?.over == true, !cardShowing { endSession() }
    }

    func surfAgain() {
        guard case .sessionEnd(let mode) = nav.screen else { return surf(.freeSurf) }
        surf(mode)
    }

    private func apply(_ c: WaterCommand) {
        switch c {
        case .none: break
        case .start(let mode): host?.start(config(for: mode))
        case .pause: host?.pause()
        case .resume: host?.resume()
        case .end: host?.end()
        }
    }

    /// The saved picks, as a session config.
    func config(for mode: PlayChoice) -> SessionConfig {
        let cls = port.rideClass
        let design = port.boards(ofClass: cls).first { $0.equipped }?.id
        let sessionMode: SessionMode
        let breakId: String
        switch mode {
        case .freeSurf:
            breakId = prefs.breakId
            switch prefs.takeoff {
            case .arcade: sessionMode = .arcade
            case .fullSession: sessionMode = .fullSession
            case .practice: sessionMode = .practice
            }
        case .career(let b):
            breakId = b
            sessionMode = .career(breakId: b)
        }
        return SessionConfig(breakId: breakId, boardClass: cls, boardDesignId: design, stance: settings.stance.rawValue,
                             waveDirection: settings.wave.rawValue, mode: sessionMode,
                             timeOfDay: prefs.conditions.time.rawValue, wind: prefs.conditions.wind.rawValue)
    }

    // MARK: the water

    /// The ride reported a finished wave: add it to the session, queue its rewards, and show the score card.
    func rideFinished(_ s: RideSummary, payout: RidePayout?) {
        guard nav.screen.inWater else { return }
        let outcome: WaveReport.Outcome
        switch s.outcome {
        case .kickedOut: outcome = .kickedOut
        case .wipeout: outcome = .wipedOut
        case .caughtInside: outcome = .caughtInside
        case .closeout: outcome = .closedOut
        }
        let report = WaveReport(scoreMilli: s.scoreMilli, xp: payout?.xp ?? 0, coins: payout?.coins ?? 0,
                                streak: payout?.streak ?? 1, multiplierPermille: payout?.multiplierPermille ?? 1000,
                                outcome: outcome, tricks: s.tricks, levelsGained: payout?.levelsGained ?? 0)
        ledger.record(report)
        if let p = payout {
            if p.levelsGained > 0 {
                feed.post(.toast, "LEVEL \(p.newLevel)", detail: "+\(p.levelsGained) SKILL POINT\(p.levelsGained == 1 ? "" : "S")")
            }
            if p.perfectTen { feed.post(.celebration, "PERFECT 10", detail: "A WAVE THE JUDGES CAN'T FAULT") }
        }
        for line in port.waveRewards { feed.post(.card, line) }
        onWave?(report, s)
    }

    /// The score card has floated long enough: the next wave, unless the player paused or left.
    func nextWave() {
        guard case .surfing(let mode) = nav.screen, nav.sheet == nil else { return }
        if let h = port.heat, h.over || h.wavesLeft == 0 { return endSession() }
        host?.start(config(for: mode))
    }

    // MARK: picks

    func setBreak(_ id: String) {
        guard port.breakInfo(id)?.surfable == true else { return }
        prefs.breakId = id
        onChange?()
    }

    func setTakeoff(_ m: TakeoffMode) { prefs.takeoff = m; onChange?() }
    func setTime(_ t: TimeOfDay) { prefs.conditions.time = t; onChange?() }
    func setWind(_ w: WindCondition) { prefs.conditions.wind = w; onChange?() }

    func setRideClass(_ cls: String) {
        port.setRideClass(cls)
        onChange?()
    }

    /// UI tests and screenshots: `-frontEndScreen <name>` opens a screen straight away.
    func openForTesting(_ name: String) {
        switch name {
        case "menu": nav.open(.menu)
        case "character", "quiver", "style", "skills":
            nav.open(.menu)
            nav.open(.mySurfer(["character": .character, "quiver": .quiver, "style": .style, "skills": .attributes][name]!))
        case "shop": nav.open(.menu); nav.open(.shop(.weekly))
        case "career": nav.open(.menu); nav.open(.career)
        case "settings": nav.open(.menu); nav.open(.settings)
        case "profile": nav.open(.menu); nav.open(.profile)
        case "breaks": nav.open(.menu); nav.present(.breakPicker)
        case "preview":
            nav.open(.menu); nav.open(.shop(.weekly))
            if let first = port.shopItems(now: now()).first { nav.present(.preview(itemId: first.id)) }
        case "compare": nav.open(.menu); nav.open(.mySurfer(.quiver)); nav.present(.compareClasses)
        case "freeSurf": nav.open(.menu); surf(.freeSurf); return   // the lineup and takeoff, for capture stills
        default: break
        }
        onChange?()
    }

    /// For UI tests: which screen and sheet are up.
    var stateString: String {
        func name(_ s: Screen) -> String {
            switch s {
            case .title: return "title"
            case .menu: return "menu"
            case .mySurfer(let t): return "mySurfer." + t.rawValue
            case .shop(let x): return "shop." + x.rawValue
            case .career: return "career"
            case .profile: return "profile"
            case .settings: return "settings"
            case .surfing(.freeSurf): return "surfing.freeSurf"
            case .surfing(.career): return "surfing.career"
            case .sessionEnd: return "sessionEnd"
            }
        }
        let sheet: String
        switch nav.sheet {
        case nil: sheet = "none"
        case .pause?: sheet = "pause"
        case .breakPicker?: sheet = "breakPicker"
        case .preview?: sheet = "preview"
        case .odds?: sheet = "odds"
        case .packOpening?: sheet = "packOpening"
        case .boardCard?: sheet = "boardCard"
        case .compareClasses?: sheet = "compareClasses"
        }
        let p = port.player
        return "screen=\(name(nav.screen));sheet=\(sheet);waves=\(ledger.count);coins=\(p.coins);level=\(p.level);tokens=\(p.tokens);xp=\(p.xp);streak=\(port.streakLabel ?? "none");packs=\(port.packStack.count)"
    }

    /// Shows a hint the first time only. Returns its text, or nil.
    func hint(_ h: Hint) -> String? {
        var p = prefs
        guard p.firstTime(h) else { return nil }
        prefs = p
        return h.text
    }
}
