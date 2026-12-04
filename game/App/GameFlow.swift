// Which screen is up and what a tap does there: title -> ride -> results -> title.
// No graphics and no touches, so it can be tested on its own.

struct RideResult: Equatable {
    let outcome: String
    let scoreMilli: Int
    let tricks: Int
    let ticks: Int
}

struct GameFlow {
    enum Screen: Equatable { case title, riding, results(RideResult) }
    enum Action: Equatable { case none, startRide, showTitle }

    /// Seconds the finished ride stays on screen before the results.
    static let resultsDelay = 1.1
    /// Seconds a menu screen ignores taps after appearing.
    static let tapGuard = 0.4

    private(set) var screen = Screen.title
    private var onScreen = 0.0
    private var over = 0.0

    /// Once per frame. `ended` is the finished ride's result, nil while it is still going.
    mutating func advance(_ dt: Double, ended: RideResult?) {
        onScreen += dt
        guard screen == .riding, let result = ended else { return }
        over += dt
        if over >= Self.resultsDelay { show(.results(result)) }
    }

    /// A tap on a menu screen.
    mutating func tap() -> Action {
        guard screen != .riding, onScreen >= Self.tapGuard else { return .none }
        if screen == .title { show(.riding); return .startRide }
        show(.title)
        return .showTitle
    }

    private mutating func show(_ next: Screen) {
        screen = next
        onScreen = 0
        over = 0
    }
}
