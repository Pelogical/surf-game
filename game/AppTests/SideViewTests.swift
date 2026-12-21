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

    static func render(_ sc: WaveArtTests.Scene, content base: GameContent, presentation: Presentation? = nil, covered: Bool? = nil) throws -> (WaveArtTests.Frame, WaveRenderer) {
        var content = base
        if let w = sc.wave {
            content = base.riding(wave: try SurfContent.loadWave(WaveArtTests.repo.appendingPathComponent("data/waves/\(w).json")))
        }
        let session = try GameSession(content: content)
        let r = WaveRenderer(presentation: presentation ?? content.presentation, side: true)
        r.coveredForReview = covered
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
        // Look pass 2026-12-21: the biggest record (capped), low and high on the face, and the white water rolling in.
        WaveArtTests.Scene(name: "side-09-big-wave-bottom", wave: "big_wave_test", ahead: 9, h: 0.05, look: .init(side: "BS", column: "bottom_lean")),
        WaveArtTests.Scene(name: "side-10-big-wave-top", wave: "big_wave_test", ahead: 9, h: 0.9, look: .init(side: "BS", column: "snap_whip")),
        WaveArtTests.Scene(name: "side-11-white-water-behind", ahead: 4.5, h: 0.45),
    ]

    /// Covered: the lip thrown over the rider in the side view itself (no switch to the behind-view tube).
    static let barrelScenes = [
        WaveArtTests.Scene(name: "side-07-barrel-covered", wave: "tube_lab", ahead: 2.5, h: 0.4, look: .init(side: "BS", column: "tube")),
        WaveArtTests.Scene(name: "side-08-barrel-covered-fs", wave: "tube_lab", ahead: 2.5, h: 0.45, look: .init(side: "FS", column: "tube")),
    ]

    /// The side view is the ride's default; `-view behind` (UserDefaults "view") brings back the behind view.
    func testTheSideViewIsTheDefaultAndViewBehindRestoresTheBehindView() throws {
        let content = try GameContent(bundle: .main)
        let suite = "SideViewTests.view"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        d.removeObject(forKey: "view")
        XCTAssertTrue(GameScene.wantsSideView(content.presentation, defaults: d))
        d.set("behind", forKey: "view")
        XCTAssertFalse(GameScene.wantsSideView(content.presentation, defaults: d))
        d.set("side", forKey: "view")
        XCTAssertTrue(GameScene.wantsSideView(content.presentation, defaults: d))
    }

    /// The side view draws the barrel moment itself: covered, the lip is thrown over the rider (pixels change around
    /// the rider) and the drawing never touches the rules' state.
    func testTheBarrelIsDrawnInTheSideViewAndDrawingLeavesTheRulesAlone() throws {
        let content = try GameContent(bundle: .main)
        let sc = Self.barrelScenes[0]
        let (opened, ro) = try Self.render(sc, content: content, covered: false)
        let (shut, rc) = try Self.render(sc, content: content, covered: true)
        XCTAssertEqual(ro.barrelK, 0)
        XCTAssertEqual(rc.barrelK, 1)
        let f = rc.riderFrame
        // Canvas pixels (2 points each, y down) in a box round the rider.
        let x0 = max(0, Int(f.minX / 2) - 20), x1 = min(opened.w - 1, Int(f.maxX / 2) + 20)
        let y0 = max(0, Int((Self.size.height - f.maxY) / 2) - 20), y1 = min(opened.h - 1, Int((Self.size.height - f.minY) / 2) + 20)
        var changed = 0, total = 0
        for y in y0...y1 { for x in x0...x1 { total += 1; if opened.px[y * opened.w + x] != shut.px[y * shut.w + x] { changed += 1 } } }
        XCTAssertGreaterThan(Double(changed) / Double(max(1, total)), 0.15, "the lip covers the rider's part of the screen")

        // Drawing a covered frame leaves the session exactly as it was (rendering never mutates the simulation).
        let c2 = content.riding(wave: try SurfContent.loadWave(WaveArtTests.repo.appendingPathComponent("data/waves/tube_lab.json")))
        let session = try GameSession(content: c2)
        _ = session.advance(0.5, input: { FreeInput() })
        let before = "\(session.sim.st)", tick = session.sim.st.tick
        let r = WaveRenderer(presentation: content.presentation, side: true)
        r.coveredForReview = true
        r.resize(Self.size)
        r.setRider(try Self.sprites(content), bodyHeightM: content.presentation.rider.bodyHeightM)
        for _ in 0..<10 { r.draw(session: session, dt: 1 / 60.0, time: 0) }
        XCTAssertEqual("\(session.sim.st)", before)
        XCTAssertEqual(session.sim.st.tick, tick)
    }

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

    /// Look pass 2026-12-21: on every wave size and wherever the rider is on the face, the drawn face is capped and the
    /// camera keeps the rider in the middle of the screen, with the crest, sky above it and flats below it in view.
    func testTheSideFramingKeepsTheRiderCrestSkyAndFlatsInView() throws {
        let content = try GameContent(bundle: .main)
        let cap = try XCTUnwrap(content.presentation.sideView?.faceCap)
        let rows = Double(Self.size.height) / Double(WaveRenderer.pixelPoints)
        var lines: [String] = []
        for wave in [nil, "tube_lab", "big_wave_test"] as [String?] {
            for h in [0.05, 0.5, 0.92] {
                let sc = WaveArtTests.Scene(name: "", wave: wave, ahead: 9, h: h)
                let (_, r) = try Self.render(sc, content: content)
                let f = r.riderFrame
                let rider = (Double(Self.size.height) - Double(f.midY)) / Double(Self.size.height)   // 0 top ... 1 bottom
                let crest = r.pixelPoint(s: sc.s, h: 1).y / rows, flats = r.pixelPoint(s: sc.s, h: -0.15).y / rows
                let what = "\(wave ?? "newport") h \(h)"
                lines.append(String(format: "FRAMING %@: face %.2f m, rider %.2f, crest %.2f, flats %.2f", what, r.drawnFace, rider, crest, flats))
                XCTAssertLessThanOrEqual(r.drawnFace, cap.toM + 1e-9, what)
                XCTAssertGreaterThan(rider, 0.25, "\(what): the rider sits in the middle of the screen, not at the top")
                XCTAssertLessThan(rider, 0.75, "\(what): the rider sits in the middle of the screen, not at the bottom")
                XCTAssertGreaterThan(crest, 0.06, "\(what): some sky shows above the crest")
                XCTAssertLessThan(flats, 0.97, "\(what): some flats show below the face")
            }
        }
        print(lines.joined(separator: "\n"))
    }

    /// Every pixel the side view paints is on the waveArt palette: every review scene and both barrels.
    func testEveryPixelOfASideFrameIsOnThePalette() throws {
        let content = try GameContent(bundle: .main)
        let palette = WaveArt.bundled.paletteColors
        for (sc, covered) in Self.scenes.map({ ($0, false) }) + Self.barrelScenes.map({ ($0, true) }) {
            let (_, r) = try Self.render(sc, content: content, covered: covered)
            for (n, c) in [("back", r.canvases.back), ("front", r.canvases.front)] {
                var off: [UInt32: Int] = [:]
                for v in c.px where !(n == "front" && v >> 24 == 0) && !palette.contains(v) { off[v, default: 0] += 1 }
                XCTAssertTrue(off.isEmpty, "\(sc.name) \(n): \(off.count) colours off the palette, e.g. \(String(format: "%08X", off.keys.first ?? 0))")
            }
        }
    }

    /// Framing study: three scenes (Newport trim, the biggest record low and high on the face) under a grid of side-camera
    /// numbers (writes side/grid-<n>-<a|b|c>.png and grid.txt).
    func testWriteSideCameraGrid() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_REVIEW"] == "1", "set WRITE_REVIEW=1 to write them")
        let content = try GameContent(bundle: .main)
        let url = Bundle.main.url(forResource: "presentation", withExtension: "json")!
        let dir = WaveArtTests.repo.appendingPathComponent("art/wave/review/side")
        let shots = [Self.scenes[0], Self.scenes[6], Self.scenes[7]]
        var lines: [String] = []
        // (horizon, followY, baseYM, baseX)
        for (i, v) in [(0.56, 0.62, 1.0, 18.0), (0.60, 0.60, 1.0, 18.0), (0.52, 0.65, 1.0, 18.0), (0.56, 0.62, 1.0, 22.0),
                       (0.56, 0.70, 0.8, 18.0), (0.50, 0.60, 1.2, 18.0)].enumerated() {
            var json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
            var sv = json["sideView"] as! [String: Any]
            var cam = sv["camera"] as! [String: Any]
            cam["horizon"] = v.0; cam["followY"] = v.1; cam["baseYM"] = v.2; cam["baseX"] = v.3
            sv["camera"] = cam; json["sideView"] = sv
            let p = try JSONDecoder().decode(Presentation.self, from: JSONSerialization.data(withJSONObject: json))
            for (j, sc) in shots.enumerated() {
                let (f, r) = try Self.render(sc, content: content, presentation: p)
                let tag = ["a", "b", "c"][j]
                try WaveArtTests.writePNG(f, dir.appendingPathComponent("grid-\(i)-\(tag).png"))
                lines.append("grid-\(i)-\(tag): horizon \(v.0) followY \(v.1) baseYM \(v.2) baseX \(v.3) face \(r.drawnFace) rider \(r.riderFrame)")
            }
        }
        try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("grid.txt"), atomically: true, encoding: .utf8)
    }

    func testWriteSideFrames() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_REVIEW"] == "1", "set WRITE_REVIEW=1 to write them")
        let content = try GameContent(bundle: .main)
        let dir = WaveArtTests.repo.appendingPathComponent("art/wave/review/side")
        for sc in Self.scenes {
            let (f, _) = try Self.render(sc, content: content)
            try WaveArtTests.writePNG(f, dir.appendingPathComponent("\(sc.name).png"))
        }
        for sc in Self.barrelScenes {
            let (f, _) = try Self.render(sc, content: content, covered: true)
            try WaveArtTests.writePNG(f, dir.appendingPathComponent("\(sc.name).png"))
        }
    }
}
