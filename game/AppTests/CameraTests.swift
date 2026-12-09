import XCTest
import SpriteKit
import SurfCore
@testable import SurfExe

/// The riding camera (brief: riding camera pull-in, section 6.1) and what it costs to draw. The cost is a simulator
/// number from a Debug build; it says nothing about a phone.
final class CameraTests: XCTestCase {
    private func sprites(_ content: GameContent) throws -> RiderSprites {
        let look = content.presentation.rider
        return try RiderSprites(directory: Bundle.main.resourceURL!, variant: look.variant, ramps: look.ramps)
    }

    private func renderer(_ content: GameContent, _ size: CGSize) throws -> WaveRenderer {
        let r = WaveRenderer(presentation: content.presentation)
        r.resize(size)
        r.setRider(try sprites(content), bodyHeightM: content.presentation.rider.bodyHeightM)
        return r
    }

    /// Rider 0.3 up the face on Newport 1.4 m: the world at the rider is drawn at the sprite's scale on both phone sizes.
    func testTheWorldAtTheRiderIsDrawnAtTheSpritesScale() throws {
        let content = try GameContent(bundle: .main)
        XCTAssertEqual(content.wave.heightMm, 1400)
        for size in [CGSize(width: 390, height: 844), CGSize(width: 440, height: 956)] {
            let session = try GameSession(content: content)
            let r = try renderer(content, size)
            var st = session.sim.st
            st.h = 307                                          // 0.3 of the face, Q10
            r.draw(session: session, pose: Pose(st), dt: 1 / 60.0, time: 0)
            let want = r.riderPointsPerMetre
            XCTAssertEqual(want, 2 * 76 / 1.7, accuracy: 1e-9)
            XCTAssertEqual(Double(r.riderUnit), want, accuracy: want * 0.05, "\(size)")
            let f = r.riderFrame, pivot = CGPoint(x: f.minX + 88.5 * 2, y: size.height - (f.maxY - 112.5 * 2))
            print(String(format: "CAMERA %.0fx%.0f: unit %.1f pt/m (sprite %.1f), rider %.0f pt tall (%.1f%% of the screen), pivot %.0f,%.0f from the top left, foam rows %d",
                         size.width, size.height, r.riderUnit, want, 1.7 * want, 170 * want / size.height, pivot.x, pivot.y, r.foamRows))
        }
    }

    /// Newport head-high (owner 2026-12-05): with the rider at the foot of the wave, the crest is about level with the top
    /// of the standing surfer's head (within a tenth of the 76-pixel body), the face is drawn 1.7 m tall on an open
    /// wall, and the rider is still drawn at scale 2 on the pixel grid. Rules untouched: only the drawing changed.
    func testNewportIsDrawnHeadHigh() throws {
        let content = try GameContent(bundle: .main)
        XCTAssertEqual(content.presentation.ridingCamera.baseYM, 2.55)
        let session = try GameSession(content: content)
        let r = try renderer(content, CGSize(width: 390, height: 844))
        var pose = Pose(session.sim.st)
        pose.s = 20; pose.h = 0; pose.foam = 11; pose.z = 0                 // an open wall, the white water 9 m behind
        XCTAssertEqual(content.lipFraction(at: pose.s, foam: pose.foam), 0.9, accuracy: 1e-9)
        r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0)
        let crest = r.pixelPoint(s: pose.s, h: 1), head = r.pixelPoint(s: pose.s, h: 0, lift: 1.7)
        let foot = r.pixelPoint(s: pose.s, h: 0)
        print(String(format: "CAMERA head-high: foot y %.1f, head top y %.1f, crest y %.1f (art pixels; %.1f apart)", foot.y, head.y, crest.y, crest.y - head.y))
        XCTAssertEqual(foot.y - head.y, 76, accuracy: 76 * 0.05, "the standing body is 76 art pixels at the rider")
        XCTAssertEqual(crest.y, head.y, accuracy: 7.6, "crest about level with the head")
        // The drawn face in metres, from the drawing's own numbers: 1.4 m Newport record x 1.214 = 1.7 m.
        XCTAssertEqual(Double(session.sim.wave.heightMm) / 1000 * r.art.face.perWaveHeight, 1.7, accuracy: 0.01)
        let n = r.riderSprite, f = r.riderFrame
        XCTAssertEqual(n.xScale, 2); XCTAssertEqual(n.yScale, 2); XCTAssertEqual(n.zRotation, 0)
        func onGrid(_ v: CGFloat) -> Bool { abs(v / 2 - (v / 2).rounded()) < 0.001 }
        XCTAssertTrue(onGrid(f.minX) && onGrid(f.minY))
    }

    /// A bigger wave keeps its own height: tube_lab (2.2 m record) is drawn taller than Newport at the same place, by
    /// the ratio of the records' heights.
    func testBiggerWavesDrawAtTheirOwnHeight() throws {
        let content = try GameContent(bundle: .main)
        let tube = try SurfContent.loadWave(RecordedRides.repo.appendingPathComponent("data/waves/tube_lab.json"))
        var heights: [Double] = []
        for c in [content, content.riding(wave: tube)] {
            let session = try GameSession(content: c)
            let r = try renderer(c, CGSize(width: 390, height: 844))
            var pose = Pose(session.sim.st)
            pose.s = 20; pose.h = 0.3; pose.foam = 11
            r.draw(session: session, pose: pose, dt: 1 / 60.0, time: 0)
            heights.append(Double(session.sim.wave.heightMm) / 1000 * r.art.face.perWaveHeight)
        }
        XCTAssertEqual(heights[0], 1.7, accuracy: 0.01)
        XCTAssertEqual(heights[1] / heights[0], 2200.0 / 1400.0, accuracy: 1e-6)
    }

    /// Every frame of every recorded ride, wipeouts included: the sprite is exactly 2 points per pixel, never rotated,
    /// and on the canvases' pixel grid.
    func testTheRiderIsPixelForPixelOnEveryRecordedFrame() throws {
        let content = try GameContent(bundle: .main)
        let size = CGSize(width: 390, height: 844)
        var frames = 0
        for ride in try RecordedRides.all() {
            let session = try GameSession(content: content.riding(wave: ride.wave), options: ride.options)
            let r = try renderer(content, size)
            r.paints = false
            var k = 0, wipeout: Wipeout?
            func check() {
                let n = r.riderSprite, f = r.riderFrame
                XCTAssertEqual(n.xScale, WaveRenderer.pixelPoints, "\(ride.name) frame \(frames)")
                XCTAssertEqual(n.yScale, WaveRenderer.pixelPoints, "\(ride.name) frame \(frames)")
                XCTAssertEqual(n.zRotation, 0, "\(ride.name) frame \(frames)")
                // SpriteKit keeps positions as 32-bit floats: on the grid means within a thousandth of a point of it.
                func onGrid(_ v: CGFloat) -> Bool { abs(v / 2 - (v / 2).rounded()) < 0.001 }
                XCTAssertTrue(onGrid(f.minX) && onGrid(f.minY), "\(ride.name) frame \(frames): \(f.origin)")
                frames += 1
            }
            while k < ride.inputs.count && !session.finished {
                _ = session.advance(1 / 60.0, input: { defer { k += 1 }; return ride.inputs[min(k, ride.inputs.count - 1)] })
                r.draw(session: session, dt: 1 / 60.0, time: Double(k) / 60)
                check()
            }
            if let kind = Wipeout.kind(for: session.sim.outcome) {
                wipeout = Wipeout(kind: kind, tuning: content.presentation)
                while wipeout!.progress < 1 {
                    _ = wipeout!.advance(1 / 60.0)
                    r.draw(session: session, dt: 1 / 60.0, time: 0, wipeout: wipeout)
                    check()
                }
            }
        }
        print("CAMERA checked \(frames) frames")
        XCTAssertGreaterThan(frames, 30000)
    }

    /// The foam warning: nothing at 8 m and beyond, the full 14 rows at 4 m and closer, rising in between.
    func testFoamWarningRows() throws {
        let w = try GameContent(bundle: .main).presentation.foamWarning
        XCTAssertEqual([w.startGapM, w.fullGapM], [8, 4])
        XCTAssertEqual(w.maxRows, 14)
        for g in [8.0, 9, 20] { XCTAssertEqual(w.rows(gapM: g), 0) }
        for g in [4.0, 2, 0, -1] { XCTAssertEqual(w.rows(gapM: g), 14) }
        var last = 0
        for i in 1...39 {
            let n = w.rows(gapM: 8 - Double(i) * 0.1)
            XCTAssertGreaterThanOrEqual(n, last)
            last = n
        }
        XCTAssertEqual(w.rows(gapM: 6), 7)
    }

    /// The scene at rest: the renderer is not scaled or moved (only the camera kick and the takeoff pull do that).
    func testRendererIsAtRestOnAPlainFrame() throws {
        let scene = GameScene(content: try GameContent(bundle: .main), size: CGSize(width: 390, height: 844))
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        view.presentScene(scene)
        scene.update(1)
        scene.update(1 + 1 / 60.0)
        let r = try XCTUnwrap(scene.children.first { $0 is WaveRenderer })
        // Settings may mirror a right; either way the scale is exactly 1 and, unmirrored, the position exactly zero.
        XCTAssertEqual(abs(r.xScale), 1)
        XCTAssertEqual(r.yScale, 1)
        XCTAssertEqual(r.position.x, r.xScale < 0 ? 390 : 0)
        XCTAssertEqual(r.position.y, 0)
    }

    /// 600 frames of the renderer on a recorded ride (the rules step once per frame inside the timed block too).
    func testDrawCost() throws {
        let content = try GameContent(bundle: .main)
        let ride = try RecordedRides.all().first { $0.name == "cutback_carve" }!
        let options = XCTMeasureOptions()
        options.iterationCount = 2
        measure(options: options) {
            let session = try! GameSession(content: content.riding(wave: ride.wave), options: ride.options)
            let renderer = try! self.renderer(content, CGSize(width: 390, height: 844))
            var k = 0
            for f in 0..<600 {
                _ = session.advance(1 / 60.0, input: { defer { k += 1 }; return k < ride.inputs.count ? ride.inputs[k] : FreeInput() })
                renderer.draw(session: session, dt: 1 / 60.0, time: Double(f) / 60)
            }
        }
    }
}
