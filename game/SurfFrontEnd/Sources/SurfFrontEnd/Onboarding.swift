// The first five minutes (Operation One More Wave, WS03): what a brand-new player is taught, when, and which of the
// game's systems they have been shown yet. Pure state: the app feeds it what happened (a thumb swing, a turn, a
// finished wave) and draws what it says (a lesson line, a success line, which numbers the score card shows, which
// menu doors are open). Saved with the front end's prefs so a relaunch carries on where it left off.
//
// Teaching order (a hypothesis to test, brief 3.4): ride 1 MOVE, ride 2 TURN, ride 3 BUILD ENERGY, then EXPRESS.
// A lesson the player shows by themselves is never taught. A lesson ignored for `maxAttempts` rides stops nagging.
// Every number and line of copy lives in data/onboarding.json (OnboardingConfig), so tuning is a data change.
//
// Metrics are local only (brief 3.10: no analytics service, no personal data): seconds of active play from the first
// launch to each milestone, kept on the phone in the same save and readable by UI tests and the capture pipeline.
import Foundation

public enum Lesson: String, Codable, CaseIterable {
    case move, turn, energy, express
}

/// The game's systems, in the order a new player meets them.
public enum Reveal: String, Codable, CaseIterable {
    /// The 0-10 wave score on the card between waves.
    case waveScore
    /// XP and coins on the card.
    case payout
    /// The streak in the session line and on the card.
    case streak
    /// Leaving the water: the beach menu, and Pause's menu options.
    case menu
    /// Skill points and attributes (My Surfer).
    case attributes
    /// Board classes (Pause's chips, My Surfer > Quiver).
    case quiver
    case career
    case shop
}

/// What happened, as the app reports it.
public enum OnboardingSignal: Equatable {
    /// The app opened (a relaunch during onboarding counts).
    case launched
    case titleTapped
    /// A wave's takeoff began (the ride number is the profile's ride count + 1).
    case rideStarted
    /// The takeoff handed the wave to the player (no takeoff info: the ride start counts).
    case controlGiven
    /// The thumb touched the wave.
    case thumbDown
    /// The thumb travelled past the swing threshold, toward climbing (`up`) or dropping.
    case thumbSwing(up: Bool)
    /// A scored maneuver (judge id or trick name) and how big it was (0 small ... 3 huge).
    case maneuver(String, tier: Int)
    /// Rhythm pumping was recognised.
    case pumpOn
    case airLanded
    case barrel
    /// A wave finished.
    case rideEnded(RideOutcome)
    /// A level-up, token, pack or item reached the player.
    case reward
    /// The player opened a screen or the pause sheet during the first session.
    case navigated
    /// The player chose to skip the tips.
    case skipped
}

public struct RideOutcome: Equatable {
    public var clean: Bool
    public var scoreMilli: Int
    public var tricks: [String]
    public var streak: Int
    public var levelsGained: Int
    public init(clean: Bool, scoreMilli: Int, tricks: [String] = [], streak: Int = 1, levelsGained: Int = 0) {
        self.clean = clean; self.scoreMilli = scoreMilli; self.tricks = tricks; self.streak = streak; self.levelsGained = levelsGained
    }
}

// MARK: - Config (data/onboarding.json)

public struct OnboardingConfig: Codable, Equatable {
    public struct LessonSpec: Codable, Equatable {
        public var lesson: Lesson
        /// The earliest ride (1-based) it is taught on.
        public var fromRide: Int
        /// Seconds after the player has control before the line shows (it never shows if they already did it).
        public var delayS: Double
        /// Rides it is offered on before it stops nagging.
        public var maxAttempts: Int
        /// The line, and the thumb demo the prompt plays: "swing", "flick", "pump", "none".
        public var text: String
        public var demo: String
        /// Shown for a moment when the player does it.
        public var success: String
        /// Lines for EXPRESS, one per ride, in turn (empty for the others).
        public var variants: [String]?
        /// XP paid once, ever, the first time the player does it (QA economy pass 2026-12-10: the tips alone reach
        /// level 2, whatever they score). Never for veterans, skippers or replayed tips. nil = none.
        public var xp: Int?
        public init(lesson: Lesson, fromRide: Int, delayS: Double, maxAttempts: Int, text: String, demo: String, success: String,
                    variants: [String]? = nil, xp: Int? = nil) {
            self.lesson = lesson; self.fromRide = fromRide; self.delayS = delayS; self.maxAttempts = maxAttempts
            self.text = text; self.demo = demo; self.success = success; self.variants = variants; self.xp = xp
        }
    }

    public struct RevealRule: Codable, Equatable {
        public var reveal: Reveal
        /// Open once this many waves are done (nil: not by count).
        public var afterRides: Int?
        /// Open once this lesson is done or given up (nil: not by lesson).
        public var afterLesson: Lesson?
        /// Open the first time it happens in play (a streak step, a level): "streak", "level". Nil: not by event.
        public var onEvent: String?
        /// The line that introduces it, as a toast between waves.
        public var intro: String?
        public var introDetail: String?
        public init(reveal: Reveal, afterRides: Int? = nil, afterLesson: Lesson? = nil, onEvent: String? = nil, intro: String? = nil, introDetail: String? = nil) {
            self.reveal = reveal; self.afterRides = afterRides; self.afterLesson = afterLesson; self.onEvent = onEvent
            self.intro = intro; self.introDetail = introDetail
        }
    }

    public var version: Int
    public var lessons: [LessonSpec]
    public var reveals: [RevealRule]
    /// Thumb travel (points) that counts as a deliberate swing for MOVE.
    public var swingPt: Double
    /// Maneuvers that count as a TURN (prefixes of judge ids / trick names); bottom turns never count.
    public var turnPrefixes: [String]
    /// EXPRESS is shown by an air, a barrel, a maneuver of this tier or more, or a wave score of this much.
    public var expressTier: Int
    public var expressScoreMilli: Int
    /// The first wave's card: no score yet, one line about what they did.
    public var firstWaveHeadline: String
    public var firstWaveLine: String
    /// Curated waves for the first rides (wave-design thread ids, WaveDesign.curated(id)), and the assist the first
    /// ride gets (FreeOptions.assistQ10, 1024 = normal).
    public var curatedWaves: [String: String]
    public var firstRideAssistQ10: Int
    /// The first ride's takeoff plays whole (no tap-to-skip).
    public var firstRideUnskippable: Bool

    public static let standard = OnboardingConfig(
        version: 1,
        lessons: [
            LessonSpec(lesson: .move, fromRide: 1, delayS: 1.2, maxAttempts: 3, text: "SLIDE YOUR THUMB LEFT AND RIGHT TO CLIMB AND DROP",
                       demo: "swing", success: "THAT'S YOUR LINE", xp: 60),
            LessonSpec(lesson: .turn, fromRide: 2, delayS: 2.5, maxAttempts: 3, text: "A HARD SWIPE TURNS. LOW ON THE WAVE IT CARVES. HIGH, IT SNAPS",
                       demo: "flick", success: "FIRST TURN!", xp: 60),
            LessonSpec(lesson: .energy, fromRide: 3, delayS: 3.0, maxAttempts: 3, text: "STEADY SWEEPS, LEFT AND RIGHT, TO PUMP FOR SPEED",
                       demo: "pump", success: "PUMPING. ENERGY BUILDS", xp: 60),
            LessonSpec(lesson: .express, fromRide: 4, delayS: 4.0, maxAttempts: 4, text: "USE YOUR SPEED: HIT THE LIP HARD",
                       demo: "none", success: "NOW YOU'RE SURFING",
                       variants: ["USE YOUR SPEED: HIT THE LIP HARD", "FLICK UP OFF THE LIP FOR AN AIR", "STAY LOW UNDER A PITCHING LIP TO GET BARRELED",
                                  "CLEAN WAVES OF 5.0+ GROW YOUR STREAK"], xp: 60),
        ],
        reveals: [
            RevealRule(reveal: .waveScore, afterRides: 1),
            RevealRule(reveal: .payout, afterRides: 2),
            RevealRule(reveal: .streak, onEvent: "streak", intro: "STREAK X1.5", introDetail: "CLEAN WAVES OF 5.0+ GROW IT. A WIPEOUT RESETS IT"),
            RevealRule(reveal: .attributes, onEvent: "level", intro: "MY SURFER IS OPEN", introDetail: "SPEND SKILL POINTS ON TECHNIQUE, STOKE AND STYLE"),
            RevealRule(reveal: .menu, afterRides: 6, afterLesson: .energy, intro: "THE BEACH IS OPEN", introDetail: "PAUSE ANY TIME FOR CAREER, YOUR SURFER AND THE SHOP"),
            RevealRule(reveal: .quiver, afterRides: 6, afterLesson: .energy),
            RevealRule(reveal: .career, afterRides: 6, afterLesson: .energy),
            RevealRule(reveal: .shop, afterRides: 8),
        ],
        swingPt: 28,
        turnPrefixes: ["snap", "top_turn", "carve", "cutback", "roundhouse", "rebound", "gouge", "power", "turn", "reentry", "re-entry", "hack", "layback", "tail"],
        expressTier: 2,
        expressScoreMilli: 6_000,
        firstWaveHeadline: "YOUR FIRST WAVE",
        firstWaveLine: "%S SECONDS ON THE FACE",
        curatedWaves: ["1": "first_wave", "2": "second_wave_turns", "3": "third_wave_pump"],
        firstRideAssistQ10: 1536,
        firstRideUnskippable: true)

    public func spec(_ l: Lesson) -> LessonSpec? { lessons.first { $0.lesson == l } }

    /// Reads the bundled file; anything missing or broken falls back to the built-in standard.
    public static func load(_ data: Data?) -> OnboardingConfig {
        guard let d = data, let c = try? JSONDecoder().decode(OnboardingConfig.self, from: d) else { return .standard }
        return c
    }
}

// MARK: - Saved state

public struct FirstSessionMetrics: Codable, Equatable {
    /// Seconds of active app time since the first launch, at each milestone (nil: not yet).
    public var titleTap: Double?
    public var firstRide: Double?
    public var firstInput: Double?
    public var firstManeuver: Double?
    public var firstCleanWave: Double?
    public var firstReward: Double?
    public var tutorialDone: Double?
    public var rides = 0
    public var wipeouts = 0
    /// Waves started straight after a wipeout (the player kept going).
    public var retries = 0
    /// Screens and pauses opened before the tips were done.
    public var interruptions = 0
    public var relaunches = 0
    public var skipped = false
    public init() {}

    /// One line, for the DEBUG state string and the capture log: "tap=1.2,ride=1.9,...".
    public var compact: String {
        func f(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "-" }
        return "tap=\(f(titleTap)),ride=\(f(firstRide)),input=\(f(firstInput)),move=\(f(firstManeuver)),clean=\(f(firstCleanWave)),reward=\(f(firstReward)),done=\(f(tutorialDone)),rides=\(rides),wipe=\(wipeouts),retry=\(retries),nav=\(interruptions),relaunch=\(relaunches),skip=\(skipped ? 1 : 0)"
    }
}

public struct OnboardingState: Codable, Equatable {
    public static let key = "onboarding.v1"

    public var done: Set<Lesson> = []
    /// Lessons that stopped nagging (ignored or skipped) without being shown.
    public var givenUp: Set<Lesson> = []
    /// Rides each lesson's line was offered on.
    public var attempts: [Lesson: Int] = [:]
    public var revealed: Set<Reveal> = []
    /// Waves finished since the first launch (the profile's own count can be seeded by QA, so this one is ours).
    public var rides = 0
    /// Active seconds since the first launch.
    public var clock = 0.0
    public var metrics = FirstSessionMetrics()
    /// A player who had ridden before onboarding existed: everything open, nothing taught.
    public var veteran = false
    /// Lessons whose XP has been paid (once ever: replaying the tips never pays again).
    public var paid: Set<Lesson> = []
    public init() {}

    enum CodingKeys: String, CodingKey { case done, givenUp, attempts, revealed, rides, clock, metrics, veteran, paid }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = Set(((try? c.decode([String].self, forKey: .done)) ?? []).compactMap(Lesson.init))
        givenUp = Set(((try? c.decode([String].self, forKey: .givenUp)) ?? []).compactMap(Lesson.init))
        let a = (try? c.decode([String: Int].self, forKey: .attempts)) ?? [:]
        attempts = Dictionary(uniqueKeysWithValues: a.compactMap { k, v in Lesson(rawValue: k).map { ($0, v) } })
        revealed = Set(((try? c.decode([String].self, forKey: .revealed)) ?? []).compactMap(Reveal.init))
        rides = (try? c.decode(Int.self, forKey: .rides)) ?? 0
        clock = (try? c.decode(Double.self, forKey: .clock)) ?? 0
        metrics = (try? c.decode(FirstSessionMetrics.self, forKey: .metrics)) ?? FirstSessionMetrics()
        veteran = (try? c.decode(Bool.self, forKey: .veteran)) ?? false
        paid = Set(((try? c.decode([String].self, forKey: .paid)) ?? []).compactMap(Lesson.init))
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(done.map(\.rawValue).sorted(), forKey: .done)
        try c.encode(givenUp.map(\.rawValue).sorted(), forKey: .givenUp)
        try c.encode(Dictionary(uniqueKeysWithValues: attempts.map { ($0.key.rawValue, $0.value) }), forKey: .attempts)
        try c.encode(revealed.map(\.rawValue).sorted(), forKey: .revealed)
        try c.encode(rides, forKey: .rides)
        try c.encode(clock, forKey: .clock)
        try c.encode(metrics, forKey: .metrics)
        try c.encode(veteran, forKey: .veteran)
        try c.encode(paid.map(\.rawValue).sorted(), forKey: .paid)
    }
}

// MARK: - The engine

/// A line to show over the wave while riding.
public struct LessonPrompt: Equatable {
    public let lesson: Lesson
    public let text: String
    public let demo: String
}

/// A line between waves or over the wave (a success, a newly opened system).
public struct OnboardingNote: Equatable {
    public enum Kind: Equatable { case success, reveal }
    public let kind: Kind
    public let title: String
    public let detail: String
    public init(kind: Kind, title: String, detail: String) { self.kind = kind; self.title = title; self.detail = detail }
}

public struct Onboarding: Equatable {
    public let config: OnboardingConfig
    public private(set) var state: OnboardingState
    /// Lesson XP earned and not yet paid into the profile (the app takes it the same frame).
    public private(set) var pendingXP = 0

    // This ride only (not saved: a relaunch mid-wave starts a new wave).
    public private(set) var riding = false
    /// Seconds since the player got control of this wave.
    public private(set) var rideClock = 0.0
    private var hasControl = false
    private var swungUp = false, swungDown = false
    private var lessonThisRide: Lesson?
    private var lastRideWiped = false
    /// What the app should show next; it takes them with `takeNotes()`.
    public private(set) var notes: [OnboardingNote] = []
    /// The lesson was shown by the player this ride: its line goes away.
    private var promptCleared = false

    public init(config: OnboardingConfig = .standard, state: OnboardingState = OnboardingState()) {
        self.config = config
        self.state = state
    }

    /// Loads the saved state. `existingRides` is the profile's ride count: a player who already rode before this
    /// existed is a veteran with everything open (an old save never starts the tutorial over).
    public static func load(_ store: KeyValueStore, config: OnboardingConfig = .standard, existingRides: Int, key: String = OnboardingState.key) -> Onboarding {
        if let d = store.data(for: key), let s = try? JSONDecoder().decode(OnboardingState.self, from: d) {
            return Onboarding(config: config, state: s)
        }
        var o = Onboarding(config: config)
        if existingRides > 0 { o.graduateAsVeteran() }
        return o
    }

    public func save(_ store: KeyValueStore, key: String = OnboardingState.key) {
        store.set(try? JSONEncoder().encode(state), for: key)
    }

    // MARK: questions the app asks

    /// Still in the first-session tips.
    public var active: Bool { !state.veteran && !state.metrics.skipped && Lesson.allCases.contains { !finished($0) } }
    /// Nothing ridden yet: the title goes straight into the water.
    public var firstTime: Bool { !state.veteran && state.rides == 0 && !state.metrics.skipped }
    public func isRevealed(_ r: Reveal) -> Bool { state.veteran || state.metrics.skipped || state.revealed.contains(r) }
    public func finished(_ l: Lesson) -> Bool { state.done.contains(l) || state.givenUp.contains(l) }
    /// 1-based number of the wave being ridden (or about to be).
    public var rideNumber: Int { state.rides + 1 }

    /// The lesson this ride teaches, if any: the first unfinished one whose ride has come.
    public var lessonForRide: Lesson? {
        guard active else { return nil }
        for spec in config.lessons where !finished(spec.lesson) && rideNumber >= spec.fromRide { return spec.lesson }
        return nil
    }

    /// The line over the wave right now, or nil.
    public var prompt: LessonPrompt? {
        guard riding, hasControl, !promptCleared, let l = lessonThisRide, let spec = config.spec(l), rideClock >= spec.delayS else { return nil }
        var text = spec.text
        if let v = spec.variants, !v.isEmpty { text = v[max(0, (state.attempts[l] ?? 1) - 1) % v.count] }
        return LessonPrompt(lesson: l, text: text, demo: spec.demo)
    }

    /// The curated wave for the ride about to start (a wave-design id), nil once the first rides are past.
    public var curatedWave: String? {
        guard !state.veteran, !state.metrics.skipped else { return nil }
        return config.curatedWaves[String(rideNumber)]
    }
    /// The assist for the ride about to start (FreeOptions.assistQ10), nil for normal.
    public var assistQ10: Int? { firstTime ? config.firstRideAssistQ10 : nil }
    /// The in-ride speed/momentum bar stays hidden until the ride that teaches building energy (it means nothing
    /// before pumping is taught); veterans, skippers and anyone past that lesson always see it.
    public var showsMomentumBar: Bool { !active || finished(.energy) || lessonForRide == .energy || lessonForRide == .express }
    public var takeoffSkippable: Bool { !(firstTime && config.firstRideUnskippable) }

    // MARK: what happened

    public mutating func advance(_ dt: Double) {
        state.clock += dt
        if riding && hasControl { rideClock += dt }
    }

    public mutating func handle(_ s: OnboardingSignal) {
        let now = state.clock
        switch s {
        case .launched:
            if state.metrics.titleTap != nil && active { state.metrics.relaunches += 1 }
        case .titleTapped:
            if state.metrics.titleTap == nil { state.metrics.titleTap = now }
        case .rideStarted:
            riding = true
            hasControl = false
            rideClock = 0
            swungUp = false; swungDown = false
            promptCleared = false
            if state.metrics.firstRide == nil { state.metrics.firstRide = now }
            if lastRideWiped { state.metrics.retries += 1 }
            lessonThisRide = lessonForRide
            if let l = lessonThisRide { state.attempts[l, default: 0] += 1 }
        case .controlGiven:
            if riding { hasControl = true }
        case .thumbDown:
            if state.metrics.firstInput == nil, riding { state.metrics.firstInput = now }
        case .thumbSwing(let up):
            if up { swungUp = true } else { swungDown = true }
            if swungUp && swungDown { complete(.move) }
        case .maneuver(let name, let tier):
            let n = name.lowercased()
            guard !n.contains("bottom") else { return }
            if config.turnPrefixes.contains(where: { n.hasPrefix($0) || n.contains($0) }) {
                if state.metrics.firstManeuver == nil { state.metrics.firstManeuver = now }
                complete(.turn)
            }
            if tier >= config.expressTier { complete(.express) }
        case .pumpOn:
            complete(.energy)
        case .airLanded, .barrel:
            complete(.express)
        case .rideEnded(let o):
            endRide(o)
        case .reward:
            if state.metrics.firstReward == nil { state.metrics.firstReward = now }
        case .navigated:
            if active { state.metrics.interruptions += 1 }
        case .skipped:
            skip()
        }
    }

    private mutating func endRide(_ o: RideOutcome) {
        // Maneuvers the ride reported only at the end still count (the summary's trick list).
        for t in o.tricks { handle(.maneuver(t, tier: 0)) }
        if o.scoreMilli >= config.expressScoreMilli && o.clean { complete(.express) }
        riding = false
        hasControl = false
        state.rides += 1
        state.metrics.rides += 1
        lastRideWiped = !o.clean
        if o.clean {
            if state.metrics.firstCleanWave == nil { state.metrics.firstCleanWave = state.clock }
        } else { state.metrics.wipeouts += 1 }
        if let l = lessonThisRide, !finished(l), let spec = config.spec(l), (state.attempts[l] ?? 0) >= spec.maxAttempts {
            state.givenUp.insert(l)
        }
        lessonThisRide = nil
        if o.levelsGained > 0 { handle(.reward); openEvent("level") }
        if o.streak > 1 { openEvent("streak") }
        openByRule()
        checkGraduated()
    }

    private mutating func complete(_ l: Lesson) {
        guard !state.done.contains(l) else { return }
        // Praise a lesson that is being taught or was offered before (so the player knows that was it). A lesson
        // discovered before it was ever offered is simply never taught.
        let offered = lessonThisRide == l || (state.attempts[l] ?? 0) > 0
        state.done.insert(l)
        state.givenUp.remove(l)
        if !state.veteran, !state.metrics.skipped, !state.paid.contains(l), let xp = config.spec(l)?.xp, xp > 0 {
            state.paid.insert(l)
            pendingXP += xp
        }
        if lessonThisRide == l { promptCleared = true }
        if offered, riding, !state.metrics.skipped, let spec = config.spec(l) {
            notes.append(OnboardingNote(kind: .success, title: spec.success, detail: ""))
        }
        checkGraduated()
    }

    private mutating func openEvent(_ e: String) {
        for r in config.reveals where r.onEvent == e { open(r) }
    }

    private mutating func openByRule() {
        for r in config.reveals where r.onEvent == nil {
            let byRides = r.afterRides.map { state.rides >= $0 }
            let byLesson = r.afterLesson.map { finished($0) }
            // Either condition opens it (the lesson opens it early; the ride count makes sure it opens).
            if byRides == true || byLesson == true { open(r) }
        }
    }

    private mutating func open(_ r: OnboardingConfig.RevealRule) {
        guard !state.revealed.contains(r.reveal) else { return }
        state.revealed.insert(r.reveal)
        if let t = r.intro, !state.veteran, !state.metrics.skipped {
            notes.append(OnboardingNote(kind: .reveal, title: t, detail: r.introDetail ?? ""))
        }
    }

    private mutating func checkGraduated() {
        if !active, state.metrics.tutorialDone == nil, !state.veteran { state.metrics.tutorialDone = state.clock }
    }

    /// The notes waiting to be shown, oldest first; taking them clears them.
    public mutating func takeNotes() -> [OnboardingNote] {
        defer { notes = [] }
        return notes
    }

    /// Opens one system now (the player went there by themselves, e.g. ended the session to the beach).
    public mutating func reveal(_ r: Reveal) {
        if let rule = config.reveals.first(where: { $0.reveal == r }) { open(rule) } else { state.revealed.insert(r) }
    }

    /// Skip the tips (Pause > SKIP TIPS): everything opens, nothing more is taught.
    /// The lesson XP to pay into the profile now (and clears it).
    public mutating func takeXP() -> Int { defer { pendingXP = 0 }; return pendingXP }

    public mutating func skip() {
        state.metrics.skipped = true
        for l in Lesson.allCases where !state.done.contains(l) { state.givenUp.insert(l) }
        state.revealed = Set(Reveal.allCases)
        promptCleared = true
        if state.metrics.tutorialDone == nil { state.metrics.tutorialDone = state.clock }
    }

    /// Settings > REPLAY TIPS: the lessons again; what is open stays open.
    public mutating func replayLessons() {
        state.done = []
        state.givenUp = []
        state.attempts = [:]
        state.metrics.skipped = false
        state.veteran = false
        state.revealed = Set(Reveal.allCases)
        // Lessons count rides from here.
        let base = state.rides
        state.rides = 0
        state.metrics.rides = base
    }

    public mutating func graduateAsVeteran() {
        state.veteran = true
        state.done = Set(Lesson.allCases)
        state.revealed = Set(Reveal.allCases)
    }

    /// For the DEBUG state string: "stage;lesson;revealed".
    public var debugString: String {
        let stage = state.veteran ? "veteran" : state.metrics.skipped ? "skipped" : active ? "ride\(rideNumber)" : "done"
        let open = Reveal.allCases.filter { isRevealed($0) }.map(\.rawValue).joined(separator: ",")
        let done = Lesson.allCases.filter { state.done.contains($0) }.map(\.rawValue).joined(separator: ",")
        return "ob=\(stage);lesson=\(lessonThisRide?.rawValue ?? lessonForRide?.rawValue ?? "none");learned=\(done);open=\(open);prompt=\(prompt?.lesson.rawValue ?? "none");obm=\(state.metrics.compact)"
    }
}
