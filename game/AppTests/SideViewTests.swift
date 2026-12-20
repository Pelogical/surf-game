import XCTest
import SpriteKit
import SurfCore
@testable import SurfExe

/// The side-on view (owner 2026-12-20: side view with a slight down-the-line angle). Writes review frames to
/// art/wave/review/side when the runner has WRITE_REVIEW=1, and checks the camera places the rider on screen.
final class SideViewTests: XCTestCase {
    static let size = CGSize(width: 844, height: 390)

    static func sprites(_ content: GameContent) throws -> RiderSprites {
        let look = content.presentation.rider
        return try RiderSprites(directory: Bundle.main.resourceURL!.appendingPathComponent("side"), variant: look.variant, ramps: look.ramps)
    }

    static func render(_ sc: WaveArtTests.Scene, content base: GameContent) throws -> (WaveArtTests.Frame, WaveRenderer) {
        var content = base
        if let w = sc.wave {
            content = base.riding(wave: try SurfContent.loadWave(WaveArtTests.repo.appendingPathComponent("data/waves/\(w).json")))
        }
        let session = try GameSession(content: content)
        let r = WaveRenderer(presentation: content.presentation, side: true)
        r.resize(size)
        let sp = try sprites(content)
        r.setRider(sp, bodyHeightM: content.presentation.rider.bodyHeightM)
        var pose = Pose(session.sim.st)
        pose.s = sc.s; pose.h = sc.h; pose.foam = sc.s - sc.ahead; pose.z = 0
        for _ in 0..<3 { r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0, rider: sc.look) }
        return (composite(r, sprites: sp, look: sc.look), r)
    }

    /// As WaveArtTests.composite, for the landscape size.
    static func composite(_ r: WaveRenderer, sprites: RiderSprites, look: WaveRenderer.RiderDraw) -> WaveArtTests.Frame {
        let back = r.canvases.back, front = r.canvases.front
        var out = back.px
        if !r.riderSprite.isHidden, let im = sprites.image(side: look.side, column: look.column) {
            let f = r.riderFrame
            let x0 = Int((f.minX / 2).rounded()), y0 = Int(((size.height - f.maxY) / 2).rounded())
            let px = WaveArtTests.rgba(im)
            for j in 0..<im.height { for i in 0..<im.width {
                let v = px[j * im.width + i]
                guard v >> 24 != 0 else { continue }
                let x = x0 + i, y = y0 + j
                if x >= 0 && y >= 0 && x < back.w && y < back.h { out[y * back.w + x] = v }
            } }
        }
        let fp = front.px
        for i in out.indices where fp[i] >> 24 != 0 { out[i] = fp[i] }
        return WaveArtTests.Frame(w: back.w, h: back.h, px: out, canvasOnly: out)
    }

    static let scenes = [
        WaveArtTests.Scene(name: "side-01-trim", ahead: 9, h: 0.42),
        WaveArtTests.Scene(name: "side-02-near-the-lip", ahead: 8, h: 0.85, look: .init(side: "BS", column: "snap_whip")),
        WaveArtTests.Scene(name: "side-03-bottom-turn", ahead: 6, h: 0.1, look: .init(side: "BS", column: "bottom_lean")),
        WaveArtTests.Scene(name: "side-04-white-water-close", ahead: 3, h: 0.35),
        WaveArtTests.Scene(name: "side-05-tube-lab", wave: "tube_lab", ahead: 5, h: 0.45, look: .init(side: "BS", column: "tube")),
        WaveArtTests.Scene(name: "side-06-frontside", ahead: 9, h: 0.5, look: .init(side: "FS", column: "trim")),
    ]

    func testSideSpritesLoad() throws {
        let content = try GameContent(bundle: .main)
        let sp = try Self.sprites(content)
        XCTAssertEqual(sp.manifest.pixelsPerBodyHeight, 40)
        XCTAssertNotNil(content.presentation.sideView)
    }

    func testTheRiderIsOnScreenInTheSideView() throws {
        let content = try GameContent(bundle: .main)
        for sc in Self.scenes.prefix(3) {
            let (_, r) = try Self.render(sc, content: content)
            let f = r.riderFrame
            XCTAssertTrue(CGRect(origin: .zero, size: Self.size).intersects(f), "\(sc.name): rider at \(f)")
        }
    }

    func testWriteSideFrames() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_REVIEW"] == "1", "set WRITE_REVIEW=1 to write them")
        let content = try GameContent(bundle: .main)
        let dir = WaveArtTests.repo.appendingPathComponent("art/wave/review/side")
        for sc in Self.scenes {
            let (f, _) = try Self.render(sc, content: content)
            try WaveArtTests.writePNG(f, dir.appendingPathComponent("\(sc.name).png"))
        }
    }
}
