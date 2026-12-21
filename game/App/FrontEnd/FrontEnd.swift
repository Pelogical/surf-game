// The front end's brain in the app: the navigator, saved picks, the Free Surf session ledger and the reward queue,
// wired to the game through `GameHost` and to the meta game through `GameDataPort`. The scene draws whatever this says.
import Foundation
import UIKit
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
    /// The first five minutes: lessons, what is revealed, local first-session metrics. Saved beside the prefs.
    /// Saved when anything but the clock changes (the clock ticks every frame), and when the app goes to the background.
    private(set) var onboarding: Onboarding {
        didSet {
            var a = onboarding.state, b = oldValue.state
            a.clock = 0; b.clock = 0
            if a != b { onboarding.save(store) }
        }
    }

    /// The app is leaving the foreground: keep the onboarding clock too.
    func persist() { onboarding.save(store) }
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
    /// A one-time tip in the water (first barrel coming, first time covered).
    var onCoach: ((String) -> Void)?

    /// Seconds the score card floats before the next wave starts by itself.
    static let scoreCardSeconds = 2.0
    /// Seconds between waves in an arcade run (the run's clock does not run here).
    static let arcadeGapSeconds = 0.7

    // MARK: the arcade run (owner 2026-12-20: "a classic indie arcade surfing app experience")

    /// Free Surf plays 60-second arcade runs (the side-on ride; `-arcade NO` keeps the plain loop). Set by the view
    /// controller.
    var arcadeOn = false
    let arcadeConfig = ArcadeConfig.bundled()
    /// Best, stars, goals done and boards opened, saved beside the prefs.
    private(set) var arcadeProfile: ArcadeProfile
    /// The finished run's card, while it is up (the ride holds still underneath).
    private(set) var arcadeResult: ArcadeResult?
    private var arcadeRunId = 0
    private var arcadeSeed: UInt64 = 0
    /// The results card is up / the gap between two waves of a run (WaterHUD draws them).
    var onArcadeResult: ((ArcadeResult) -> Void)?
    var onArcadeGap: ((WaveReport) -> Void)?
    /// In an arcade run now.
    var inArcadeRun: Bool {
        guard arcadeOn, case .surfing(.freeSurf) = nav.screen else { return false }
        return true
    }

    init(port: GameDataPort, store: KeyValueStore, settings: Settings) {
        self.port = port
        self.store = store
        self.settings = settings
        prefs = FrontEndPrefs.load(store)
        arcadeProfile = ArcadeProfile.load(store)
        let cfg = OnboardingConfig.load(Bundle.main.url(forResource: "onboarding", withExtension: "json").flatMap { try? Data(contentsOf: $0) })
        onboarding = Onboarding.load(store, config: cfg, existingRides: port.player.rides)
        onboarding.handle(.launched)
        if port.breakInfo(prefs.breakId)?.surfable != true, let b = port.activeBreak { prefs.breakId = b.id }
        if let l = port.savedLook { prefs.appearance = l }
    }

    // MARK: navigation

    func go(_ s: Screen) {
        if s != nav.screen, s != .title { onboarding.handle(.navigated) }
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
        newArcadeRun()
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

    func pause() { onboarding.handle(.navigated); apply(nav.pause()); onChange?() }
    func resume() { apply(nav.resume()); onChange?() }

    /// Pause > My Surfer / Settings / Shop: the session waits underneath.
    func leavePaused(to s: Screen) {
        nav.leavePaused(to: s)
        remember(s)
        onChange?()
    }

    /// What the scope shows (product scope 2026-12-11).
    var scope: ProductScope { port.scope }

    /// The break's records as they were before the last session ended, for the session summary's NEW BEST marks.
    private(set) var bestsBefore: PersonalBests?

    /// The play break's records now (menu line).
    var personalBests: PersonalBests? { prefs.personalBests[prefs.breakId] }

    func endSession() {
        // The player chose to leave the water: the beach is theirs from now, tips or not.
        onboarding.reveal(.menu)
        bestsBefore = nil
        if case .surfing(.freeSurf) = nav.screen, prefs.takeoff != .practice { bestsBefore = prefs.recordSession(ledger, at: prefs.breakId) }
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

    /// A brand-new player: the title goes straight to the first wave (brief 3.2), the menu comes after.
    var isFirstTime: Bool { onboarding.firstTime }

    /// Title: tap anywhere. With arcade runs, TAP TO SURF goes straight into a run; the menu is behind the pause
    /// button and the results card.
    func titleTapped() {
        onboarding.handle(.titleTapped)
        if arcadeOn { surf(.freeSurf); return }
        // Until the beach has been opened, the title carries on with the first session (a relaunch mid-tips too).
        if isFirstTime || (onboarding.active && !onboarding.isRevealed(.menu)) { surf(.freeSurf) } else { go(.menu) }
    }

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
        case .start(let mode): startWave(mode)
        case .pause: host?.pause()
        case .resume: host?.resume()
        case .end: host?.end()
        }
    }

    /// The saved picks, as a session config.
    func config(for mode: PlayChoice) -> SessionConfig {
        // An arcade run rides only what the stars have opened (the starter otherwise).
        var cls = port.rideClass
        if arcadeOn, case .freeSurf = mode { cls = arcadeRideClass }
        let design = port.boards(ofClass: cls).first { $0.equipped }?.id
        let sessionMode: SessionMode
        let breakId: String
        switch mode {
        case .freeSurf:
            breakId = prefs.breakId
            switch prefs.takeoff {
            case .arcade: sessionMode = .arcade
            case .practice: sessionMode = .practice
            }
        case .career(let b):
            breakId = port.careerSetup(stopId: b)?.venueId ?? b
            sessionMode = .career(breakId: b)
        }
        var c = SessionConfig(breakId: breakId, boardClass: cls, boardDesignId: design, stance: settings.stance.rawValue,
                              waveDirection: settings.wave.rawValue, mode: sessionMode,
                              timeOfDay: prefs.conditions.time.rawValue, wind: prefs.conditions.wind.rawValue)
        // A Career stop surfs in its own conditions (Newport Tour: each event its own time, wind and waves).
        if case .career(let b) = mode, let s = port.careerSetup(stopId: b) {
            if let t = s.timeOfDay { c.timeOfDay = t }
            if let w = s.wind { c.wind = w }
            c.waveCondition = s.waveCondition
            c.waveMm = s.waveMm
        }
        // First five minutes: curated first waves, a stronger assist on the very first, and that first drop plays whole.
        if case .freeSurf = mode {
            c.curatedWave = onboarding.curatedWave
            c.assistQ10 = onboarding.assistQ10
            c.takeoffSkippable = onboarding.takeoffSkippable
            c.momentumBar = onboarding.showsMomentumBar
            c.scoreHUD = !onboarding.active || onboarding.isRevealed(.waveScore)
            if arcadeOn { c.arcade = arcadeProfile.setup(runId: arcadeRunId, seed: arcadeSeed) }
        }
        return c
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
        // The card shows what was open before this wave (a system opened by this wave is introduced after it),
        // except the streak, which is shown the moment it first rises.
        cardReveals = Set(Reveal.allCases.filter { onboarding.isRevealed($0) })
        onboarding.handle(.rideEnded(RideOutcome(clean: !outcome.isWipeout, scoreMilli: s.scoreMilli, tricks: s.tricks,
                                                 streak: payout?.streak ?? 1, levelsGained: payout?.levelsGained ?? 0)))
        if let p = payout {
            if p.levelsGained > 0 {
                feed.post(.toast, "LEVEL \(p.newLevel)", detail: "+\(p.levelsGained) SKILL POINT\(p.levelsGained == 1 ? "" : "S")")
            }
            if p.perfectTen { feed.post(.celebration, "PERFECT 10", detail: "A WAVE THE JUDGES CAN'T FAULT") }
        }
        let extra = port.waveRewards
        if !extra.isEmpty { onboarding.handle(.reward) }
        for line in extra { feed.post(.card, line) }
        // An arcade run goes straight on to the next wave (a short gap, no score card); once its time is up the
        // results card is showing and nothing follows.
        if inArcadeRun {
            if arcadeResult == nil { onArcadeGap?(report) }
            return
        }
        onWave?(report, s)
    }

    /// What the last score card may show (first five minutes).
    private(set) var cardReveals: Set<Reveal> = Set(Reveal.allCases)
    func cardShows(_ r: Reveal) -> Bool {
        // XP and coins paused (product scope): the card never shows a payout line.
        if r == .payout && !scope.showsProgression { return false }
        return cardReveals.contains(r) || (r == .streak && onboarding.isRevealed(.streak))
    }

    /// The score card has floated long enough: the next wave, unless the player paused or left.
    func nextWave() {
        guard case .surfing(let mode) = nav.screen, nav.sheet == nil, arcadeResult == nil else { return }
        if let h = port.heat, h.over || h.wavesLeft == 0 { return endSession() }
        startWave(mode)
    }

    /// A fresh run id and seed: the next wave starts a new run.
    private func newArcadeRun() {
        arcadeResult = nil
        arcadeRunId += 1
        arcadeSeed = UInt64(truncatingIfNeeded: Int(now().timeIntervalSince1970 * 1000)) &+ UInt64(arcadeRunId)
    }

    /// The ride says the run's time is up: save it and show the results card.
    func arcadeOver(_ run: ArcadeRun) {
        guard inArcadeRun, arcadeResult == nil else { return }
        let r = arcadeProfile.record(run)
        arcadeProfile.save(store)
        arcadeResult = r
        onArcadeResult?(r)
        onChange?()
    }

    /// AGAIN on the results card: the next run, one tap, still in landscape.
    func arcadeAgain() {
        guard case .surfing(let mode) = nav.screen, arcadeResult != nil else { return }
        newArcadeRun()
        ledger = SessionLedger()
        onChange?()
        startWave(mode)
    }

    // MARK: arcade boards (stars open board classes; data/arcade.json unlocks)

    /// One board class on the results card's row: open (ridable now) or still locked behind `stars`.
    struct ArcadeBoardChoice: Equatable {
        let id: String
        let label: String
        let stars: Int
        let open: Bool
        let selected: Bool
    }

    /// The classes an arcade run may ride, in unlock order: the starter and those the stars opened, that the player
    /// also has a board for. Only gates what the arcade offers; the meta game's own boards are untouched.
    var arcadeOpenClasses: [String] {
        let have = Set(port.boardClasses.filter(\.unlocked).map(\.id))
        return arcadeProfile.rideable(arcadeConfig).filter { have.contains($0) || $0 == ArcadeProfile.starter }
    }

    /// The class the next arcade run rides: the saved ride class when the arcade has opened it, else the starter.
    var arcadeRideClass: String {
        arcadeProfile.rideClass(port.rideClass, config: arcadeConfig, allowed: Set(arcadeOpenClasses))
    }

    /// Every class the arcade unlocks, for the results card's row.
    var arcadeBoardChoices: [ArcadeBoardChoice] {
        let open = Set(arcadeOpenClasses), ride = arcadeRideClass
        return arcadeConfig.unlocks.compactMap { u in
            guard let c = port.boardClasses.first(where: { $0.id == u.board }) else { return nil }
            return ArcadeBoardChoice(id: u.board, label: c.label, stars: u.stars, open: open.contains(u.board), selected: u.board == ride)
        }
    }

    /// The results card's board row (or Pause in a run): ride `id` from the next run on, if the arcade has opened it.
    func arcadePickBoard(_ id: String) {
        guard arcadeOpenClasses.contains(id) else { return }
        port.setRideClass(id)
        onChange?()
    }

    #if DEBUG
    /// UI tests: `-arcadeStars N` starts with N stars and the boards they open, as if earned. Never lowers a save.
    func presetArcadeStars(_ n: Int) {
        guard n > arcadeProfile.totalStars else { return }
        arcadeProfile.totalStars = n
        for b in arcadeConfig.unlockedBoards(stars: n) where !arcadeProfile.boards.contains(b) { arcadeProfile.boards.append(b) }
        arcadeProfile.save(store)
    }
    #endif

    /// MENU on the results card: out of the water, to the beach menu.
    func arcadeMenu() {
        guard arcadeResult != nil else { return }
        arcadeResult = nil
        endSession()
        if case .sessionEnd = nav.screen { nav.open(.menu) }
        onChange?()
    }

    private func startWave(_ mode: PlayChoice) {
        let c = config(for: mode)
        onboarding.handle(.rideStarted)
        sinceRideStart = 0
        host?.start(c)
    }

    // MARK: the first five minutes

    /// Seconds since the wave's takeoff began. The ride reports the hand-off (RideEvent.controlGiven); if it never
    /// does, control is assumed after `assumedTakeoffS` (or at the first touch).
    private var sinceRideStart = 0.0
    static let assumedTakeoffS = 6.0
    /// Where the thumb swing being measured started (view x), for the MOVE lesson.
    private var swingAnchor: CGFloat?
    private var swingLast: Bool?

    /// Every frame (FrontEndScene.update): active time, the lesson clock and notes to show.
    func tick(_ dt: Double) {
        onboarding.advance(dt)
        // A lesson learned pays its one-time XP (the tips alone reach level 2). Shown once coins and XP are revealed.
        let xp = onboarding.takeXP()
        if xp > 0 {
            let lines = port.grantXP(xp)
            if onboarding.isRevealed(.payout) && scope.systems.xp { feed.post(.toast, "+\(xp) XP", detail: "") }
            for l in lines { feed.post(.toast, l, detail: "") }
            onChange?()
        }
        if nav.screen.inWater && nav.sheet == nil && onboarding.riding {
            sinceRideStart += dt
            if sinceRideStart >= Self.assumedTakeoffS { onboarding.handle(.controlGiven) }
        }
    }

    /// The thumb on the wave (GameViewController forwards the touches the game gets). Left climbs, right drops
    /// (ThumbInput); a swing is `swingPt` of travel one way from where the last one ended.
    func thumb(_ phase: UITouch.Phase, x: CGFloat) {
        guard nav.screen.inWater, nav.sheet == nil else { return }
        switch phase {
        case .began:
            onboarding.handle(.thumbDown)
            swingAnchor = x
        case .moved:
            guard let a = swingAnchor else { swingAnchor = x; return }
            let d = x - a
            if abs(d) >= CGFloat(onboarding.config.swingPt) {
                let up = d < 0
                if swingLast != up { onboarding.handle(.thumbSwing(up: up)) }
                swingLast = up
                swingAnchor = x
            }
        default:
            swingAnchor = nil
        }
    }

    /// Live ride events (the hand-off, a scored move, pumping, an air, a barrel), for lessons and metrics.
    func rideEvent(_ e: RideEvent) {
        switch e {
        case .controlGiven: onboarding.handle(.controlGiven)
        case .maneuver(let name, let tier): onboarding.handle(.maneuver(name, tier: tier))
        case .pumpOn: onboarding.handle(.pumpOn)
        case .airLanded: onboarding.handle(.airLanded)
        case .barrel:
            onboarding.handle(.barrel)
            if let t = hint(.barrel) { onCoach?(t) }
        case .barrelAhead:
            if let t = hint(.barrelAhead) { onCoach?(t) }
        }
    }

    /// Success and newly-opened lines waiting to be shown.
    func takeOnboardingNotes() -> [OnboardingNote] {
        let notes = onboarding.takeNotes()
        guard scope.isFreeSurfOnly else { return notes }
        // Free surf (product scope): no note points at Career or the Shop, which are paused.
        return notes.map { n in
            guard n.kind == .reveal, n.detail.contains("CAREER") || n.detail.contains("SHOP") else { return n }
            return OnboardingNote(kind: n.kind, title: n.title, detail: "PAUSE ANY TIME FOR YOUR QUIVER, YOUR SURFER AND SETTINGS")
        }
    }

    /// Pause > SKIP TIPS.
    func skipTips() {
        onboarding.skip()
        onChange?()
    }

    /// Settings > SHOW HINTS AGAIN: the lessons again, nothing closed.
    func replayTips() {
        onboarding.replayLessons()
        prefs.resetHints()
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
        let arcade = arcadeOn ? "arcade=on;arcadeResult=\(arcadeResult == nil ? 0 : 1);arcadeBest=\(arcadeProfile.best);arcadeStars=\(arcadeProfile.totalStars);arcadeRide=\(arcadeRideClass);arcadeBoards=\(arcadeOpenClasses.joined(separator: ","));" : "arcade=off;"
        return "screen=\(name(nav.screen));sheet=\(sheet);" + arcade + "waves=\(ledger.count);coins=\(p.coins);level=\(p.level);tokens=\(p.tokens);xp=\(p.xp);streak=\(port.streakLabel ?? "none");packs=\(port.packStack.count);scope=\(scope.id);" + onboarding.debugString
    }

    /// UI tests and QA (`-returningPlayer YES`): a player who has had the first session.
    func markReturningPlayer() {
        onboarding.graduateAsVeteran()
        var p = prefs; _ = p.firstTime(.ride); prefs = p
    }

    /// Shows a hint the first time only. Returns its text, or nil.
    func hint(_ h: Hint) -> String? {
        var p = prefs
        guard p.firstTime(h) else { return nil }
        prefs = p
        if diagonalThumb, h == .barrelAhead { return Self.diagonalBarrelAhead(mirrored: mirroredWave) }
        return h.text
    }

    /// The side-on ride reads the thumb on the diagonal (GameScene.diagonalThumb): its brake is a pull down and to the
    /// left on a left, and down and to the right on a right (rights mirror the scene and the thumb).
    var diagonalThumb = false
    /// The wave on screen is a right (set with each ride event).
    var mirroredWave = false
    static func diagonalBarrelAhead(mirrored: Bool) -> String {
        "A BARREL IS COMING. PULL YOUR THUMB DOWN AND \(mirrored ? "RIGHT" : "LEFT") TO SLOW AND LET THE LIP COVER YOU"
    }
}
