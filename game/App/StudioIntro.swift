// The Created Good Technologies studio intro: an old TV flips through three dead channels, goes black, and the
// owner's hand-drawn "Created Good" flickers on. It plays once per launch, over the title screen, before anything
// else. It is a finished film (art/intro/created-good-ident.mp4, made by tools/art/intro), not drawn live.
// A tap skips it. Presentation only: the rules never see it.
import UIKit
import AVFoundation

enum StudioIntro {
    static let resource = "created-good-ident"
    static let fileExtension = "mp4"

    /// The film in the app bundle, or nil if it is missing (then the game simply starts).
    static func url(in bundle: Bundle = .main) -> URL? { bundle.url(forResource: resource, withExtension: fileExtension) }

    /// Off with the launch argument `-skipIntro YES` (the UI tests use it).
    static func shouldPlay(_ defaults: UserDefaults = .standard) -> Bool { !defaults.bool(forKey: "skipIntro") }
}

/// Full-screen player for the intro. Swallows every touch while it is up, so nothing reaches the game; a tap ends it.
final class StudioIntroView: UIView {
    private let player: AVPlayer
    private let playerLayer: AVPlayerLayer
    private var finished = false
    var onFinish: (() -> Void)?

    init(url: URL) {
        player = AVPlayer(url: url)
        playerLayer = AVPlayerLayer(player: player)
        super.init(frame: .zero)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        playerLayer.videoGravity = .resizeAspectFill   // portrait film on a portrait screen: fill, trimming the edges
        playerLayer.backgroundColor = UIColor.black.cgColor
        layer.addSublayer(playerLayer)
        player.actionAtItemEnd = .pause
        NotificationCenter.default.addObserver(self, selector: #selector(ended), name: .AVPlayerItemDidPlayToEndTime,
                                               object: player.currentItem)
        NotificationCenter.default.addObserver(self, selector: #selector(resume), name: UIApplication.didBecomeActiveNotification,
                                               object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    func play() {
        // Ambient: mixes with the player's own music and follows the silent switch.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
    }

    @objc private func resume() { if !finished { player.play() } }

    @objc private func ended() { finish() }

    private func finish() {
        guard !finished else { return }
        finished = true
        player.pause()
        UIView.animate(withDuration: 0.25, animations: { self.alpha = 0 }, completion: { _ in
            self.removeFromSuperview()
            self.onFinish?()
        })
    }

    // Touches stop here (no call to super), so the game underneath never sees them.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
}
