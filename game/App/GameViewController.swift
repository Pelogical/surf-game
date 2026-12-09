import UIKit
import SpriteKit
import SurfFrontEnd

/// Hosts the SpriteKit view and turns touches into one-thumb input. Touch positions are taken in view
/// points, y down, which is what ThumbInput expects.
final class GameViewController: UIViewController {
    private let skView = SKView()
    private var game: GameScene?
    /// The menus and in-water HUD: a transparent view over the game (game/App/FrontEnd).
    private let frontEndView = FrontEndView()
    private var frontEnd: FrontEnd?
    private var frontEndScene: FrontEndScene?
    /// `-classicMenus YES` keeps the old text menus (for comparison while the new front end is reviewed).
    private let classicMenus = UserDefaults.standard.bool(forKey: "classicMenus")

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func loadView() {
        // A plain container: the game view, and the front end's view beside it (so UI tests can read both).
        let root = UIView()
        root.backgroundColor = .black
        root.isMultipleTouchEnabled = true
        skView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        root.addSubview(skView)
        view = root
        skView.isMultipleTouchEnabled = true
        skView.preferredFramesPerSecond = 60
        skView.ignoresSiblingOrder = false
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(willResign), name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        skView.frame = view.bounds
        if game == nil && skView.bounds.width > 0 {
            do {
                let scene = GameScene(content: try GameContent(bundle: .main), size: skView.bounds.size)
                game = scene
                skView.presentScene(scene)
                // A replayed capture tape (marketing footage, visual QA) plays the bare ride with no menus over it.
                if !classicMenus && scene.capture.mode != .replay { installFrontEnd(over: scene) }
                showStudioIntro()
            } catch {
                showFailure(error)
            }
        }
        game?.safeArea = view.safeAreaInsets
        frontEndScene?.safe = view.safeAreaInsets
    }

    /// The v2 front end: title, the beach menu, My Surfer, Shop, World Tour, pause and the Free Surf loop.
    private func installFrontEnd(over scene: GameScene) {
        guard let progress = scene.progress else { return }
        // A fresh profile (UI tests) also starts the front end's picks and hints fresh.
        let store = Self.frontEndStore()
        let fe = FrontEnd(port: MetaAdapter(progress: progress), store: store, settings: Settings.load())
        fe.host = scene
        scene.frontEndDriven = true
        // Ride sounds and haptics through the shared audio service (settings, buses, haptics switch).
        scene.cueSink = MenuAudio.shared
        scene.onRideFinished = { [weak fe] summary, payout in fe?.rideFinished(summary, payout: payout) }
        scene.onRideEvent = { [weak fe] e in fe?.rideEvent(e) }
        let menus = FrontEndScene(fe: fe, size: skView.bounds.size)
        frontEndView.frame = skView.bounds
        frontEndView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        frontEndView.allowsTransparency = true
        frontEndView.backgroundColor = .clear
        frontEndView.isOpaque = false
        frontEndView.isMultipleTouchEnabled = false
        frontEndView.preferredFramesPerSecond = 60
        frontEndView.ignoresSiblingOrder = false
        frontEndView.frontEnd = menus
        frontEndView.isAccessibilityElement = true
        frontEndView.accessibilityIdentifier = "frontEnd"
        view.addSubview(frontEndView)
        frontEndView.presentScene(menus)
        frontEnd = fe
        frontEndScene = menus
        menus.safe = view.safeAreaInsets
        // The game waits, paused, behind the title until the player goes surfing.
        scene.end()
        // UI tests: `-returningPlayer YES` has already had the first-wave lesson, so the title goes to the menu.
        if UserDefaults.standard.bool(forKey: "returningPlayer") { fe.markReturningPlayer() }
        #if DEBUG
        // Fresh-profile test mode (brief 3.10): `-persona NAME` plays the first session by itself with ordinary touches.
        if let name = UserDefaults.standard.string(forKey: "persona"),
           let p = PersonaDriver(name: name, frontEnd: fe, rides: UserDefaults.standard.integer(forKey: "personaRides")) {
            persona = p
            p.onThumb = { [weak self] phase, point in self?.thumb(phase, point) }
            p.viewSize = { [weak self] in self?.view.bounds.size ?? .zero }
            p.ready = { [weak self] in !(self?.view.subviews.contains { $0 is StudioIntroView } ?? true) }
            menus.onFrame = { [weak p] dt in p?.step(dt) }
        }
        #endif
        if let s = UserDefaults.standard.string(forKey: "frontEndScreen") { fe.openForTesting(s) }
    }

    #if DEBUG
    private var persona: PersonaDriver?
    #endif

    /// Where the front end's prefs and onboarding are saved. `-freshProfile YES`: nothing kept. `-qaProfile NAME`: a
    /// named save of its own (so a fresh-profile run can be relaunched and carry on), wiped by `-qaReset YES`.
    private static func frontEndStore() -> KeyValueStore {
        let d = UserDefaults.standard
        if d.bool(forKey: "freshProfile") { return MemoryStore() }
        #if DEBUG
        if let name = d.string(forKey: "qaProfile"), !name.isEmpty {
            let suite = "com.pelogical.surfexe.qa." + name
            if d.bool(forKey: "qaReset") { UserDefaults().removePersistentDomain(forName: suite) }
            if let qa = UserDefaults(suiteName: suite) { return DefaultsStore(qa) }
        }
        #endif
        return DefaultsStore()
    }

    /// A thumb on the game (real or the persona's): to the game, and to the front end for the lessons.
    private func thumb(_ phase: UITouch.Phase, _ t: (id: ObjectIdentifier, point: CGPoint)) {
        switch phase {
        case .began: game?.touchDown(t.id, at: t.point)
        case .moved: game?.touchMove(t.id, at: t.point)
        case .ended:
            game?.touchMove(t.id, at: t.point)
            game?.touchUp(t.id)
        default: game?.touchCancel(t.id)
        }
        frontEnd?.thumb(phase, x: t.point.x)
    }

    /// The studio intro plays once, over the title screen, with the scene paused underneath it.
    private func showStudioIntro() {
        guard StudioIntro.shouldPlay(), let url = StudioIntro.url() else { return }
        let intro = StudioIntroView(url: url)
        intro.frame = view.bounds
        intro.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        skView.isPaused = true
        // With the new front end the game stays parked behind the title; the classic menus resume it.
        intro.onFinish = { [weak self] in if self?.frontEnd == nil { self?.skView.isPaused = false } }
        view.addSubview(intro)
        intro.play()
    }

    private func showFailure(_ error: Error) {
        let label = UILabel(frame: view.bounds.insetBy(dx: 24, dy: 24))
        label.numberOfLines = 0
        label.textColor = .white
        label.text = "Failed to load: \(error)"
        view.addSubview(label)
    }

    // Nothing may stay held when the app loses focus.
    @objc private func willResign() { game?.releaseAllTouches(); frontEnd?.persist() }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { thumb(.began, (ObjectIdentifier(t), t.location(in: view))) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { thumb(.moved, (ObjectIdentifier(t), t.location(in: view))) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { thumb(.ended, (ObjectIdentifier(t), t.location(in: view))) }   // moves to where the swipe ended, then lifts
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { thumb(.cancelled, (ObjectIdentifier(t), t.location(in: view))) }
    }
}
