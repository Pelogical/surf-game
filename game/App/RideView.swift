import SpriteKit
import SurfCore
import SurfRide

/// The approved look (pixel look v5: wave, rider rig built from the board's motion, barrel camera) drawn from the
/// rules each frame. SurfRide paints a 130 x 282 art-pixel buffer on the CPU; this shows it on the screen's pixel
/// grid with nearest filtering. It replaces the older riding view and barrel view while `enabled`.
final class RideView: SKNode {
    /// The approved look is the riding view. Launching with `-oldRidingView` (Xcode scheme argument) brings back the
    /// older WaveRenderer / BarrelRenderer pair, until the owner has played the new one on his phone.
    static var enabled = !ProcessInfo.processInfo.arguments.contains("-oldRidingView")

    let ride = RideScene()
    private var adapter = RideAdapter()
    private let sprite = SKSpriteNode(color: .black, size: CGSize(width: World.W, height: World.H))
    private var fallT = 0.0
    private var lastTick = -1
    private var lastSize = CGSize.zero

    override init() {
        super.init()
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        addChild(sprite)
        // Frontside / backside barrel stances (art/production/anim/barrel_poses.json, bundled as the anim folder). Without the file the v5 tube
        // pose is used.
        if let url = Bundle.main.url(forResource: "barrel_poses", withExtension: "json", subdirectory: "anim")
            ?? Bundle.main.url(forResource: "barrel_poses", withExtension: "json"), let data = try? Data(contentsOf: url) {
            try? ride.loadBarrelPoses(data)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Scale the art grid to cover the screen (portrait phones are close to 130 x 282), centred.
    func layout(size: CGSize) {
        guard size != lastSize else { return }
        lastSize = size
        let k = max(size.width / CGFloat(World.W), size.height / CGFloat(World.H))
        sprite.size = CGSize(width: CGFloat(World.W) * k, height: CGFloat(World.H) * k)
        sprite.position = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    /// A new ride: the rider's smoothing, spray and camera start over.
    func restart() { ride.resetRider(); adapter.reset(); fallT = 0; lastTick = -1 }

    /// Where the rules throw a barrel, mm ahead of the white water: the covered stretch now, or the next barrel section.
    private func barrelSpan(_ sim: FreeSim) -> (Int, Int)? {
        let now = sim.barrelLength
        if now > 0 { return (0, unitsToMm(now) + 3000) }
        guard let a = sim.hollowAhead() else { return nil }
        let start = unitsToMm(a.distance)
        return (start, start + 30000)
    }

    func draw(session: GameSession, dt: Double, goofy: Bool, right: Bool, size: CGSize) {
        layout(size: size)
        let sim = session.sim, st = sim.st
        if st.tick < lastTick { restart() }
        lastTick = st.tick
        ride.stance = goofy ? .goofy : .regular
        ride.waveDir = right ? .right : .left
        let fell = session.finished && ["fall_lip", "fall_tube", "foam", "closeout"].contains(sim.outcome)
        fallT = fell ? fallT + dt : 0
        adapter.apply(st, waveHeightMm: session.content.wave.heightMm, inBarrel: st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                      fell: fell, fallT: fallT, barrelSpanMm: barrelSpan(sim), to: ride, dt: dt)
        if ride.ts.lipContact && fell && fallT == dt { ride.wipeoutBurst() }
        ride.frame(dt: dt, body: adapter.body)
        let tex = SKTexture(data: Data(ride.world.buf), size: CGSize(width: World.W, height: World.H), flipped: true)
        tex.filteringMode = .nearest
        sprite.texture = tex
    }
}
