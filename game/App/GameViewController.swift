import UIKit
import SpriteKit

/// Hosts the SpriteKit view and turns touches into one-thumb input. Touch positions are taken in view
/// points, y down, which is what ThumbInput expects.
final class GameViewController: UIViewController {
    private let skView = SKView()
    private var game: GameScene?

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func loadView() {
        view = skView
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
        if game == nil && skView.bounds.width > 0 {
            do {
                let scene = GameScene(content: try GameContent(bundle: .main), size: skView.bounds.size)
                game = scene
                skView.presentScene(scene)
                showStudioIntro()
            } catch {
                showFailure(error)
            }
        }
        game?.safeArea = view.safeAreaInsets
    }

    /// The studio intro plays once, over the title screen, with the scene paused underneath it.
    private func showStudioIntro() {
        guard StudioIntro.shouldPlay(), let url = StudioIntro.url() else { return }
        let intro = StudioIntroView(url: url)
        intro.frame = view.bounds
        intro.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        skView.isPaused = true
        intro.onFinish = { [weak self] in self?.skView.isPaused = false }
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
    @objc private func willResign() { game?.releaseAllTouches() }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { game?.touchDown(ObjectIdentifier(t), at: t.location(in: view)) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { game?.touchMove(ObjectIdentifier(t), at: t.location(in: view)) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            game?.touchMove(ObjectIdentifier(t), at: t.location(in: view))   // where the swipe ended
            game?.touchUp(ObjectIdentifier(t))
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { game?.touchCancel(ObjectIdentifier(t)) }
    }
}
