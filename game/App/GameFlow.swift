// Which screen is up and what a tap does there: title -> lineup -> ride -> results -> title (practice skips the lineup).
// No graphics and no touches, so it can be tested on its own.

struct LandedTrick: Equatable {
    let name: String
    let pointsMilli: Int
}

struct RideResult: Equatable {
    let outcome: String
    let scoreMilli: Int
    let tricks: [LandedTrick]       // in the order they landed
    let ticks: Int
    /// The ride judge's 0-10 wave score (x1000), what the player saw; nil without the judge. scoreMilli stays raw.
    var judgedMilli: Int? = nil
}

/// The results screen's lines. Past `limit` lines the last one says how many more there were.
enum TrickList {
    static func lines(_ tricks: [LandedTrick], limit: Int) -> [String] {
        func line(_ t: LandedTrick) -> String {
            let tenths = t.pointsMilli / 100
            return "\(t.name.uppercased())  \(tenths / 10).\(tenths % 10)"
        }
        if tricks.count <= limit { return tricks.map(line) }
        return tricks.prefix(limit - 1).map(line) + ["+ \(tricks.count - limit + 1) MORE"]
    }
}

struct GameFlow {
    enum Screen: Equatable { case title, lineup, riding, results(RideResult) }
    enum Action: Equatable { case none, startRide, showLineup, showTitle }

    /// Seconds the finished ride stays on screen before the results.
    static let resultsDelay = 1.1
    /// Seconds a menu screen ignores taps after appearing.
    static let tapGuard = 0.4

    private(set) var screen = Screen.title
    private var onScreen = 0.0
    private var over = 0.0

    /// Once per frame. `ended` is the finished ride's result, nil while it is still going.
    mutating func advance(_ dt: Double, ended: RideResult?, delay: Double = GameFlow.resultsDelay) {
        onScreen += dt
        guard screen == .riding, let result = ended else { return }
        over += dt
        if over >= delay { show(.results(result)) }
    }

    /// A tap on a menu screen. From the title, a practice wave starts at once; otherwise the lineup opens.
    /// In the lineup and on the wave, touches belong to the game, never to a menu.
    mutating func tap(practice: Bool = true) -> Action {
        guard screen != .riding, screen != .lineup, onScreen >= Self.tapGuard else { return .none }
        if screen == .title {
            if practice { show(.riding); return .startRide }
            show(.lineup)
            return .showLineup
        }
        show(.title)
        return .showTitle
    }

    /// The front end starts a wave directly (Free Surf, Career): straight onto the wave, or into the lineup.
    mutating func begin(lineup: Bool) {
        show(lineup ? .lineup : .riding)
    }

    /// The front end parks the game behind the menus.
    mutating func park() {
        show(.title)
    }

    /// A wave caught in the lineup: the ride starts.
    mutating func caught() {
        guard screen == .lineup else { return }
        show(.riding)
    }

    private mutating func show(_ next: Screen) {
        screen = next
        onScreen = 0
        over = 0
    }
}
