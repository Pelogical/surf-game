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
    /// Portrait for the menus; the side-on ride (GameScene.sideView, the default) turns the screen to landscape while
    /// in the water and back when the session ends. The plist allows all three so the app may turn; this decides.
    private var landscape = false
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { landscape ? .landscape : .portrait }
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

    /// A debug build or a TestFlight install: developer tools may open. False on the App Store.
    static var internalBuild: Bool {
        #if DEBUG
        return true
        #else
        return FounderTools.enabled
        #endif
    }

    /// The state string the UI tests read through accessibilityValue, or a plain label when VoiceOver is reading the
    /// screen (VoiceOver would otherwise speak "screen=…;coins=…" to a player).
    static func testState(_ s: String) -> String {
        #if DEBUG
        return s
        #else
        return UIAccessibility.isVoiceOverRunning ? "SURF.EXE" : s
        #endif
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // WS05 graphics evaluation (experimental): a three-finger long press opens the Graphics Lab. Internal builds only
        // (debug or TestFlight): an App Store player never reaches a developer menu (launch review 2026-12-20).
        if Self.internalBuild {
            let lab = UILongPressGestureRecognizer(target: self, action: #selector(openGraphicsLab(_:)))
            lab.numberOfTouchesRequired = 3; lab.minimumPressDuration = 1.2; lab.cancelsTouchesInView = false
            view.addGestureRecognizer(lab)
        }
        // Founder feedback (internal builds only, game/App/Playtest): shake the phone, or hold two fingers on a menu.
        if FounderTools.enabled {
            let report = UILongPressGestureRecognizer(target: self, action: #selector(founderHold(_:)))
            report.numberOfTouchesRequired = 2; report.minimumPressDuration = 1.0; report.cancelsTouchesInView = false
            view.addGestureRecognizer(report)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(willResign), name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        skView.frame = view.bounds
        if game == nil && skView.bounds.width > 0 {
            do {
                let scene = GameScene(content: try GameContent(bundle: .main), size: skView.bounds.size)
                game = scene
                scene.onLandscape = { [weak self] on in DispatchQueue.main.async { self?.setLandscape(on) } }
                scene.founder.takePicture = { [weak scene] in scene?.ridePicture() }
                skView.presentScene(scene)
                // A replayed capture tape (marketing footage, visual QA) plays the bare ride with no menus over it.
                if !classicMenus && scene.capture.mode != .replay { installFrontEnd(over: scene) }
                showStudioIntro()
                applyGPURidingView()
            } catch {
                showFailure(error)
            }
        }
        game?.safeArea = view.safeAreaInsets
        frontEndScene?.safe = view.safeAreaInsets
    }

    /// Turns the screen to landscape for the side-on ride, or back to portrait for the menus.
    private func setLandscape(_ on: Bool) {
        guard on != landscape else { return }
        landscape = on
        setNeedsUpdateOfSupportedInterfaceOrientations()
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: on ? .landscape : .portrait)) { error in
            NSLog("SURF.EXE orientation request (\(on ? "landscape" : "portrait")) refused: \(error.localizedDescription)")
        }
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
        scene.onRideEvent = { [weak fe, weak scene] e in
            fe?.mirroredWave = scene?.settings.mirrored ?? false   // rights mirror the thumb, so its tips say right
            fe?.rideEvent(e)
        }
        // Arcade runs (owner 2026-12-20): Free Surf is 60-second runs on the side-on ride; `-arcade NO` keeps the plain loop.
        fe.arcadeOn = ArcadeConfig.wanted(sideView: scene.sideView)
        fe.diagonalThumb = scene.diagonalThumb
        scene.onArcadeOver = { [weak fe] run in fe?.arcadeOver(run) }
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
        // UI tests: `-arcadeStars N` starts the arcade with N stars and the boards they open.
        let presetStars = UserDefaults.standard.integer(forKey: "arcadeStars")
        if presetStars > 0 { fe.presetArcadeStars(presetStars) }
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
        intro.onFinish = { [weak self] in
            MenuAudio.shared.holdForIntro(false)
            if self?.frontEnd == nil { self?.skView.isPaused = false }
        }
        MenuAudio.shared.holdForIntro(true)   // the intro's own soundtrack plays alone
        view.addSubview(intro)
        intro.play()
    }

    private func showFailure(_ error: Error) {
        let label = UILabel(frame: view.bounds.insetBy(dx: 24, dy: 24))
        label.numberOfLines = 0
        label.textColor = .white
        label.textAlignment = .center
        #if DEBUG
        label.text = "Failed to load: \(error)"
        #else
        label.text = "SURF.EXE couldn't load its waves. Please close the app and open it again."
        #endif
        view.addSubview(label)
    }

    // MARK: Graphics Lab (WS05, experimental)

    /// Puts the experimental Metal riding view under the SpriteKit view, or takes it away, to match the Graphics Lab
    /// settings. Off by default: the CPU renderer draws the ride.
    private func applyGPURidingView() {
        let want = GPURideHost.wanted
        if want {
            if let h = GPURideHost.active, h.renderer.options.width == GPURideHost.resolution, h.renderer.options.enhanced == GPURideHost.enhanced { return }
            GPURideHost.active?.view.removeFromSuperview(); GPURideHost.active = nil
            guard let h = GPURideHost(frame: view.bounds) else { return }
            view.insertSubview(h.view, belowSubview: skView)
            GPURideHost.active = h
            skView.allowsTransparency = true
            skView.scene?.backgroundColor = .clear
        } else if let h = GPURideHost.active {
            h.view.removeFromSuperview(); GPURideHost.active = nil
            skView.scene?.backgroundColor = .black
        }
    }

    @objc private func openGraphicsLab(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, presentedViewController == nil else { return }
        game?.releaseAllTouches()
        let wasPaused = skView.isPaused
        skView.isPaused = true
        let lab = GraphicsLabViewController()
        lab.modalPresentationStyle = .fullScreen
        lab.onClose = { [weak self] in
            self?.skView.isPaused = wasPaused
            self?.applyGPURidingView()
        }
        present(lab, animated: true)
    }

    // MARK: Founder feedback (internal builds only)

    override var canBecomeFirstResponder: Bool { FounderTools.enabled }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if FounderTools.enabled { becomeFirstResponder() }
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake && FounderTools.enabled { openFounderReport() } else { super.motionEnded(motion, with: event) }
    }

    @objc private func founderHold(_ g: UILongPressGestureRecognizer) {
        // Two fingers mid-ride are the hand drag; on the menus and results they ask for a report.
        guard g.state == .began, !(game?.isRiding ?? false) else { return }
        openFounderReport()
    }

    private func openFounderReport() {
        guard FounderTools.enabled, presentedViewController == nil, let game else { return }
        let screen = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
            _ = view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }.pngData()
        game.releaseAllTouches()
        let wasPaused = skView.isPaused
        skView.isPaused = true
        FounderReportSheet.present(from: self, reporter: game.founder, screen: screen) { [weak self] in
            self?.skView.isPaused = wasPaused
            self?.becomeFirstResponder()
        }
    }

    // Nothing may stay held when the app loses focus.
    // Leaving mid-ride (a call, the home swipe) comes back to the pause sheet, not to a wave that kept going.
    @objc private func willResign() {
        let riding = game?.isRiding ?? false
        game?.releaseAllTouches(); frontEnd?.persist()
        if riding { frontEnd?.pause() }
    }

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
