// WS05 graphics evaluation bench (macOS, headless). Replays recorded rides through the real rules (FreeSim ->
// RideAdapter -> RideScene) and draws every frame twice from the same state: with the approved CPU renderer (World,
// 130 x 282 and the experimental 1.5x / 2x / 3x grids) and with the experimental Metal renderer (SurfGPU). Writes
// per-frame timings (bench.json) and, for the clips listed, PNG frames at 30 fps for the comparison videos.
//
//   swift run -c release --package-path game/SurfCore SurfGPUBench --repo . --out /tmp/gpu-bench [--quick]
//
// These are Mac numbers (a CI virtual machine, or a developer Mac), not iPhone numbers.
import Foundation
import SurfCore
import SurfRide
#if canImport(Metal) && canImport(ImageIO)
import Metal
import SurfGPU
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
import Darwin

// MARK: arguments
var repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
var out = URL(fileURLWithPath: "/tmp/gpu-bench")
var quick = false
do {
    var it = CommandLine.arguments.dropFirst().makeIterator()
    while let a = it.next() {
        switch a {
        case "--repo": repo = URL(fileURLWithPath: it.next()!)
        case "--out": out = URL(fileURLWithPath: it.next()!)
        case "--quick": quick = true
        default: break
        }
    }
}
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
setvbuf(stdout, nil, _IOLBF, 0)

guard let device = MTLCreateSystemDefaultDevice() else { print("NO METAL DEVICE"); exit(2) }
print("Metal device:", device.name, "unified:", device.hasUnifiedMemory, "thermal:", ProcessInfo.processInfo.thermalState.rawValue)
let host: [String: Any] = {
    var size = 0; sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
    var buf = [CChar](repeating: 0, count: size); sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
    return ["gpu": device.name, "cpu": String(cString: buf), "cores": ProcessInfo.processInfo.activeProcessorCount,
            "os": ProcessInfo.processInfo.operatingSystemVersionString, "unifiedMemory": device.hasUnifiedMemory]
}()

func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

func writePNG(_ rgba: [UInt8], _ w: Int, _ h: Int, _ url: URL) {
    var data = rgba
    for i in stride(from: 3, to: data.count, by: 4) { data[i] = 255 }
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let prov = CGDataProvider(data: Data(data) as CFData),
          let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
          let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dst, img, nil); CGImageDestinationFinalize(dst)
}

// MARK: scenarios
struct Scenario { let name, fixture: String; let goofy: Bool; let label: String }
let scenarios = [
    Scenario(name: "turns", fixture: "owner_b_ride3", goofy: false, label: "Owner ride: turns, Newport 4.6 ft"),
    Scenario(name: "bigwave", fixture: "big_wave_gouges", goofy: false, label: "Big wave gouges, 15 ft"),
    Scenario(name: "barrel", fixture: "barrel_clean", goofy: true, label: "Barrel entry and exit, 7 ft, backside"),
    Scenario(name: "pump", fixture: "pump_back_and_forth", goofy: false, label: "Pumping down the line"),
    Scenario(name: "airs", fixture: "thumb_airs", goofy: false, label: "Airs"),
]
enum Cam: String { case chase, beach, tube }
struct Res { let w, h: Int; var tag: String { "\(w)x\(h)" } }
let resolutions = [Res(w: 130, h: 282), Res(w: 195, h: 423), Res(w: 260, h: 564), Res(w: 390, h: 846)]
/// Which renderers record frames for which scenario, camera and resolution (everything is timed).
struct Clip { let scenario: String; let cam: Cam; let res: Int; let renderer: String }
var clips: [Clip] = []
for s in ["turns", "bigwave", "barrel", "pump", "airs"] {
    clips += [Clip(scenario: s, cam: .chase, res: 130, renderer: "cpu"), Clip(scenario: s, cam: .chase, res: 130, renderer: "gpu"),
              Clip(scenario: s, cam: .chase, res: 260, renderer: "gpu+"), Clip(scenario: s, cam: .chase, res: 390, renderer: "gpu+")]
}
for w in [195, 260, 390] { clips.append(Clip(scenario: "turns", cam: .chase, res: w, renderer: "cpu")) }
for w in [130, 195] { clips.append(Clip(scenario: "bigwave", cam: .chase, res: w, renderer: "gpu+")) }
clips.append(Clip(scenario: "bigwave", cam: .chase, res: 260, renderer: "gpu+"))
for s in ["bigwave", "barrel"] {
    clips += [Clip(scenario: s, cam: .beach, res: 130, renderer: "cpu"), Clip(scenario: s, cam: .beach, res: 260, renderer: "gpu+"),
              Clip(scenario: s, cam: .beach, res: 390, renderer: "gpu+")]
}
clips += [Clip(scenario: "barrel", cam: .tube, res: 130, renderer: "cpu"), Clip(scenario: "barrel", cam: .tube, res: 260, renderer: "gpu+"),
          Clip(scenario: "barrel", cam: .tube, res: 390, renderer: "gpu+")]
func recording(_ s: String, _ c: Cam, _ w: Int, _ r: String) -> Bool { clips.contains { $0.scenario == s && $0.cam == c && $0.res == w && $0.renderer == r } }

// MARK: stats
final class Series {
    var v: [Double] = []
    func add(_ x: Double) { v.append(x) }
    func summary() -> [String: Double] {
        guard !v.isEmpty else { return [:] }
        let s = v.sorted(), n = Double(s.count)
        func q(_ p: Double) -> Double { s[min(s.count - 1, Int((n - 1) * p))] }
        let mean = v.reduce(0, +) / n
        let sd = (v.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / n).squareRoot()
        // pacing: share of frames over the 16.67 ms budget
        let over = Double(v.filter { $0 > 1000.0 / 60 }.count) / n
        return ["mean": mean, "p50": q(0.5), "p95": q(0.95), "p99": q(0.99), "max": s.last!, "sd": sd, "over16_7": over, "n": n]
    }
}

let content = try SurfContent(dataDir: repo.appendingPathComponent("data"))
let barrelPoses = try? Data(contentsOf: repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json"))
func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }

var results: [[String: Any]] = []
let maxTicks = quick ? 120 : 900

for sc in scenarios {
    let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent("tests/fixtures/free/\(sc.fixture).json"))) as! [String: Any]
    let wave = try SurfContent.loadWave(repo.appendingPathComponent(fx["wave"] as! String))
    let inputs = fx["inputs"] as! [[Any]]
    let cams: [Cam] = sc.name == "barrel" ? [.chase, .beach, .tube] : sc.name == "bigwave" ? [.chase, .beach] : [.chase]
    for cam in cams {
        for res in resolutions {
            if quick && res.w != 130 && res.w != 390 { continue }
            // the CPU renderer's grid is fixed when a scene is made
            World.W = res.w; World.H = res.h
            let scene = RideScene()
            if let d = barrelPoses { try? scene.loadBarrelPoses(d) }
            scene.stance = sc.goofy ? .goofy : .regular
            var gopt = GPURideRenderer.Options(); gopt.width = res.w; gopt.height = res.h
            gopt.behind = cam == .beach ? 70 : 0
            if cam == .beach { gopt.sections = 160 }
            guard let gpu = GPURideRenderer(device: device, options: gopt) else { print("GPU renderer init failed"); exit(3) }
            var eopt = gopt; eopt.enhanced = true; eopt.subdivide = 3; eopt.sections = cam == .beach ? 240 : 168
            guard let gpuE = GPURideRenderer(device: device, options: eopt) else { print("GPU renderer init failed"); exit(3) }
            let sim = try FreeSim(content: content, wave: wave)
            var ad = RideAdapter()
            var fallT = 0.0
            let tUpd = Series(), tCPU = Series(), tUpload = Series(), tSnap = Series()
            let gBuild = Series(), gEnc = Series(), gGPU = Series(), eBuild = Series(), eEnc = Series(), eGPU = Series()
            var verts = 0, vertsE = 0
            let recCPU = recording(sc.name, cam, res.w, "cpu"), recG = recording(sc.name, cam, res.w, "gpu"), recE = recording(sc.name, cam, res.w, "gpu+")
            func dir(_ r: String) -> URL {
                let d = out.appendingPathComponent("frames/\(sc.name)_\(cam.rawValue)/\(r)_\(res.tag)")
                try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
                return d
            }
            let dC = recCPU ? dir("cpu") : nil, dG = recG ? dir("gpu") : nil, dE = recE ? dir("gpu+") : nil
            var frameNo = 0
            let mem0 = footprintMB()
            var memPeak = mem0
            let dt = 1.0 / 60
            for (t, rec) in inputs.enumerated() {
                if t >= maxTicks { break }
                let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                    drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
                if sim.st.mode != .done { _ = sim.step(inp) } else { fallT += dt }
                if fallT > 1.5 { break }
                // 1. scene update (rules -> look): adapter, tube space, pose, camera, spray; no pixels
                let a0 = DispatchTime.now().uptimeNanoseconds
                let fell = sim.st.mode == .done && sim.outcome != "completed"
                ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: fell, fallT: fallT,
                         barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) },
                         to: scene, dt: dt)
                scene.frame(dt: dt, body: ad.body, draw: false)
                // comparison cameras: the same override for both renderers
                let P = scene.rs.p, W = scene.world
                switch cam {
                case .chase: break
                case .beach:
                    // beach side, slightly behind and shoreward of the surfer, looking across the face down the line
                    let S = W.section(P.x)
                    scene.overrideCamera(pos: V3(P.x - 4.5 * W.SZ, 0.6 + 0.3 * W.H0, S.fw + 5.5 * W.SZ), target: V3(P.x + 3 * W.SZ, 0.6 * W.H0, P.z - 0.5),
                                         focal: 150, cyFrac: 0.5)
                case .tube:
                    let bx = P.x - 3.2
                    if let ceil = scene.tubeCeiling(bx, P.z), ceil > P.y + 0.8 {
                        scene.overrideCamera(pos: V3(bx, P.y + (ceil - P.y) * 0.55, P.z - 0.1), target: V3(P.x + 8, P.y + 0.7, P.z - 0.3), focal: 78, cyFrac: 0.5)
                    }
                }
                let a1 = DispatchTime.now().uptimeNanoseconds
                tUpd.add(Double(a1 - a0) / 1e6)
                // 2. CPU renderer + what the app does with its buffer every frame (copy into a new texture)
                scene.redrawCPU()
                let a2 = DispatchTime.now().uptimeNanoseconds
                tCPU.add(Double(a2 - a1) / 1e6)
                do {
                    let data = Data(scene.world.buf)
                    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: World.W, height: World.H, mipmapped: false)
                    let tex = device.makeTexture(descriptor: d)!
                    data.withUnsafeBytes { tex.replace(region: MTLRegionMake2D(0, 0, World.W, World.H), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: World.W * 4) }
                }
                let a3 = DispatchTime.now().uptimeNanoseconds
                tUpload.add(Double(a3 - a2) / 1e6)
                // 3. GPU renderers from the same frame
                let snap = scene.snapshot()
                let a4 = DispatchTime.now().uptimeNanoseconds
                tSnap.add(Double(a4 - a3) / 1e6)
                let g = gpu.render(snap, world: W)
                gBuild.add(g.buildMs); gEnc.add(g.encodeMs); gGPU.add(g.gpuMs); verts = g.vertices
                let gPix = recG && t % 2 == 1 ? gpu.readPixels() : nil
                let e = gpuE.render(snap, world: W)
                eBuild.add(e.buildMs); eEnc.add(e.encodeMs); eGPU.add(e.gpuMs); vertsE = e.vertices
                if t % 2 == 1 {
                    if let d = dC { writePNG(scene.world.buf, World.W, World.H, d.appendingPathComponent(String(format: "%05d.png", frameNo))) }
                    if let d = dG, let px = gPix { writePNG(px, res.w, res.h, d.appendingPathComponent(String(format: "%05d.png", frameNo))) }
                    if let d = dE { writePNG(gpuE.readPixels(), res.w, res.h, d.appendingPathComponent(String(format: "%05d.png", frameNo))) }
                    frameNo += 1
                }
                if t % 60 == 0 { memPeak = max(memPeak, footprintMB()) }
            }
            let row: [String: Any] = [
                "scenario": sc.name, "camera": cam.rawValue, "res": res.tag, "frames": tUpd.v.count,
                "update": tUpd.summary(), "cpuRender": tCPU.summary(), "cpuUpload": tUpload.summary(), "snapshot": tSnap.summary(),
                "gpu": ["build": gBuild.summary(), "encode": gEnc.summary(), "gpu": gGPU.summary(), "vertices": verts, "targetBytes": gpu.targetBytes],
                "gpuEnhanced": ["build": eBuild.summary(), "encode": eEnc.summary(), "gpu": eGPU.summary(), "vertices": vertsE, "targetBytes": gpuE.targetBytes],
                "cpuBufferBytes": World.W * World.H * (4 + 4 + 1 + 1), "footprintMB": ["start": mem0, "peak": memPeak],
            ]
            results.append(row)
            func m(_ s: Series) -> String { String(format: "%.2f", s.summary()["mean"] ?? -1) }
            func p(_ s: Series) -> String { String(format: "%.2f", s.summary()["p95"] ?? -1) }
            print("\(sc.name) \(cam.rawValue) \(res.tag): frames \(tUpd.v.count) | update \(m(tUpd)) | CPU render \(m(tCPU)) (p95 \(p(tCPU))) upload \(m(tUpload)) | GPU build \(m(gBuild)) enc \(m(gEnc)) gpu \(m(gGPU)) (p95 \(p(gGPU))) | GPU+ build \(m(eBuild)) enc \(m(eEnc)) gpu \(m(eGPU)) (p95 \(p(eGPU))) | verts \(verts)/\(vertsE) | mem peak \(Int(memPeak)) MB")
        }
    }
}
World.W = 130; World.H = 282

// sustained run: 3 minutes of the turns ride looped through the enhanced GPU renderer at 390 x 846, minute by minute
var sustained: [[String: Any]] = []
if !quick {
    World.W = 390; World.H = 846
    let scene = RideScene()
    var o = GPURideRenderer.Options(); o.width = 390; o.height = 846; o.enhanced = true; o.subdivide = 3; o.sections = 168
    let gpu = GPURideRenderer(device: device, options: o)!
    let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: repo.appendingPathComponent("tests/fixtures/free/owner_b_ride3.json"))) as! [String: Any]
    let wave = try SurfContent.loadWave(repo.appendingPathComponent(fx["wave"] as! String))
    let inputs = fx["inputs"] as! [[Any]]
    let start = Date()
    var minute = Series(), cpuMin = Series(), m = 0
    var sim = try FreeSim(content: content, wave: wave); var ad = RideAdapter(); var t = 0
    while Date().timeIntervalSince(start) < 180 {
        if t >= inputs.count - 1 || sim.st.mode == .done { sim = try FreeSim(content: content, wave: wave); ad = RideAdapter(); scene.resetRider(); t = 0 }
        let rec = inputs[t]; t += 1
        _ = sim.step(FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]), drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6])))
        let c0 = DispatchTime.now().uptimeNanoseconds
        ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil, fell: false, fallT: 0, to: scene, dt: 1.0 / 60)
        scene.frame(dt: 1.0 / 60, body: ad.body, draw: false)
        let tm = gpu.render(scene.snapshot(), world: scene.world)
        cpuMin.add(Double(DispatchTime.now().uptimeNanoseconds - c0) / 1e6 - tm.gpuMs)
        minute.add(tm.gpuMs)
        let mm = Int(Date().timeIntervalSince(start) / 60)
        if mm != m {
            sustained.append(["minute": m + 1, "gpu": minute.summary(), "cpu": cpuMin.summary(), "thermal": ProcessInfo.processInfo.thermalState.rawValue])
            print("sustained minute \(m + 1): gpu mean \(minute.summary()["mean"]!) p99 \(minute.summary()["p99"]!) cpu mean \(cpuMin.summary()["mean"]!)")
            minute = Series(); cpuMin = Series(); m = mm
        }
    }
    World.W = 130; World.H = 282
}

let report: [String: Any] = ["host": host, "note": "Mac measurements (CI virtual machine or developer Mac). Not iPhone numbers.",
                             "results": results, "sustained": sustained,
                             "clips": clips.map { ["scenario": $0.scenario, "camera": $0.cam.rawValue, "res": $0.res, "renderer": $0.renderer] }]
let json = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
try json.write(to: out.appendingPathComponent("bench.json"))
print("wrote", out.appendingPathComponent("bench.json").path)
#else
print("SurfGPUBench needs Metal (macOS).")
#endif
