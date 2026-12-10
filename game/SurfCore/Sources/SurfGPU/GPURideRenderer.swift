// Experimental GPU riding renderer (WS05 graphics evaluation, 2026-12-09). Draws a RenderSnapshot (the same frame the
// approved CPU renderer draws: rules -> RideAdapter -> RideScene) with Metal into an offscreen texture at any internal
// resolution: sky and ocean in a full-screen pass, the wave as a continuous 3D mesh built from World.section with the
// approved water shading ported to a fragment shader, the rider as ray-cast capsules on the same skeleton, the board as
// a mesh, then a composite pass (silhouette lines, foam lines, rider ink, barrel light) and depth-tested spray and wake.
// The result is a small texture to be shown with nearest-neighbour scaling, like the approved look.
//
// Isolated: nothing in the game uses this unless a launch flag asks for it. SurfCore rules are never touched.
#if canImport(Metal)
import Metal
import Foundation
import SurfRide

public final class GPURideRenderer {
    public struct Options {
        /// Internal resolution (the approved look is 130 x 282).
        public var width = 130, height = 282
        /// Wave cross-sections along the line, and Catmull-Rom subdivisions of each profile (1 = the CPU's points).
        public var sections = 84, subdivide = 1
        /// How far behind the camera sections start (0 = like the CPU renderer, which only draws ahead).
        public var behind = 0.0
        /// GPU-only stylised light: lip translucency, barrel bounce light, sun glints (all through the same ramp + dither).
        public var enhanced = false
        public init() {}
    }

    public struct Timing {
        /// CPU time to build the meshes and instance buffers, and to encode the passes (ms).
        public var buildMs = 0.0, encodeMs = 0.0
        /// GPU execution time of the frame's command buffer (ms), from the command buffer's GPU timestamps.
        public var gpuMs = 0.0
        public var vertices = 0, instances = 0
    }

    public let device: MTLDevice
    let queue: MTLCommandQueue
    let skyPSO, wavePSO, capPSO, boardPSO, compPSO, partPSO: MTLRenderPipelineState
    let depthLess: MTLDepthStencilState, depthNone: MTLDepthStencilState
    public private(set) var options: Options
    var color: MTLTexture!, region: MTLTexture!, zc: MTLTexture!, rid: MTLTexture!, depth: MTLTexture!, final: MTLTexture!
    var readback: MTLBuffer!
    public private(set) var lastTiming = Timing()
    /// Bytes allocated for render targets (the CPU renderer's equivalent is World.buf + zbuf + rbuf).
    public private(set) var targetBytes = 0

    public init?(device: MTLDevice? = MTLCreateSystemDefaultDevice(), options: Options = Options()) {
        guard let device, let queue = device.makeCommandQueue() else { return nil }
        self.device = device; self.queue = queue; self.options = options
        let lib: MTLLibrary
        do { lib = try device.makeLibrary(source: GPUShaders.source, options: nil) } catch { print("GPU shader compile failed: \(error)"); return nil }
        func pso(_ v: String, _ f: String, masks: [MTLColorWriteMask], depth: Bool = true) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
            let fmts: [MTLPixelFormat] = [.rgba8Unorm, .r8Unorm, .r32Float, .rg32Float]
            for (i, m) in masks.enumerated() { d.colorAttachments[i].pixelFormat = fmts[i]; d.colorAttachments[i].writeMask = m }
            if depth { d.depthAttachmentPixelFormat = .depth32Float }
            do { return try device.makeRenderPipelineState(descriptor: d) } catch { print("PSO \(f): \(error)"); return nil }
        }
        let all: MTLColorWriteMask = .all
        guard let sky = pso("fsVert", "skyFrag", masks: [all, [], [], []]),
              let wave = pso("waveVert", "waveFrag", masks: [all, all, all, []]),
              let cap = pso("capVert", "capFrag", masks: [all, [], [], all]),
              let board = pso("boardVert", "boardFrag", masks: [all, [], [], all]),
              let comp = pso("fsVert", "compFrag", masks: [all], depth: false),
              let part = pso("partVert", "partFrag", masks: [all], depth: false) else { return nil }
        skyPSO = sky; wavePSO = wave; capPSO = cap; boardPSO = board; compPSO = comp; partPSO = part
        let dl = MTLDepthStencilDescriptor(); dl.depthCompareFunction = .less; dl.isDepthWriteEnabled = true
        let dn = MTLDepthStencilDescriptor(); dn.depthCompareFunction = .always; dn.isDepthWriteEnabled = false
        depthLess = device.makeDepthStencilState(descriptor: dl)!; depthNone = device.makeDepthStencilState(descriptor: dn)!
        resize(options.width, options.height)
    }

    public func setOptions(_ o: Options) {
        let resized = o.width != options.width || o.height != options.height
        options = o
        if resized { resize(o.width, o.height) }
    }

    func resize(_ w: Int, _ h: Int) {
        func tex(_ f: MTLPixelFormat, _ usage: MTLTextureUsage) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            d.usage = usage; d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        color = tex(.rgba8Unorm, [.renderTarget, .shaderRead]); region = tex(.r8Unorm, [.renderTarget, .shaderRead])
        zc = tex(.r32Float, [.renderTarget, .shaderRead]); rid = tex(.rg32Float, [.renderTarget, .shaderRead])
        depth = tex(.depth32Float, [.renderTarget]); final = tex(.rgba8Unorm, [.renderTarget, .shaderRead])
        readback = device.makeBuffer(length: w * h * 4, options: .storageModeShared)
        targetBytes = w * h * (4 + 1 + 4 + 8 + 4 + 4)
    }

    /// The finished frame (internal resolution, RGBA8), for an on-screen view to scale up with nearest filtering.
    public var output: MTLTexture { final }

    // MARK: geometry built on the CPU from the approved geometry (World.section) each frame

    struct WaveV { var a: SIMD4<Float>, b: SIMD4<Float>, c: SIMD4<Float> }
    struct BoardV { var p: SIMD4<Float>, tu: SIMD4<Float> }
    struct Cap { var a, b, t0, t1, t2, look, up, h0, h1, h2: SIMD4<Float> }

    var waveVerts: [WaveV] = []
    var boardVerts: [BoardV] = []
    var caps: [Cap] = []
    var parts: [SIMD4<Float>] = []

    static func f4(_ v: V3, _ w: Double) -> SIMD4<Float> { SIMD4(Float(v.x), Float(v.y), Float(v.z), Float(w)) }

    /// One profile, optionally subdivided with Catmull-Rom so the lip and face curve smoothly at higher resolutions.
    static func profile(_ S: Section, subdivide: Int) -> [(z: Double, y: Double, reg: Int, w: Double, ny: Double, nz: Double)] {
        let P = S.pts
        if subdivide <= 1 { return P.map { ($0.z, $0.y, $0.reg, $0.w, $0.ny, $0.nz) } }
        var out: [(z: Double, y: Double, reg: Int, w: Double, ny: Double, nz: Double)] = []
        for i in 0..<(P.count - 1) {
            let p0 = P[max(0, i - 1)], p1 = P[i], p2 = P[i + 1], p3 = P[min(P.count - 1, i + 2)]
            for k in 0..<subdivide {
                let t = Double(k) / Double(subdivide), t2 = t * t, t3 = t2 * t
                func cr(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
                }
                // the far flats are straight; only curve the wave itself
                let curve = abs(p2.z - p1.z) < 12 * S.h + 1
                let z = curve ? cr(p0.z, p1.z, p2.z, p3.z) : p1.z + (p2.z - p1.z) * t
                let y = curve ? cr(p0.y, p1.y, p2.y, p3.y) : p1.y + (p2.y - p1.y) * t
                let ny = p1.ny + (p2.ny - p1.ny) * t, nz = p1.nz + (p2.nz - p1.nz) * t
                out.append((z, y, k == 0 ? p1.reg : p2.reg, p1.w + (p2.w - p1.w) * t, ny, nz))
            }
        }
        let l = P[P.count - 1]; out.append((l.z, l.y, l.reg, l.w, l.ny, l.nz))
        return out
    }

    func buildWave(_ s: RenderSnapshot, world: World) {
        waveVerts.removeAll(keepingCapacity: true)
        let o = options
        var xs: [Double] = []
        let n = o.sections
        // spacing grows with distance like the CPU renderer's 0.05 i^1.74; more sections = finer near the camera
        let k = 84.0 / Double(n)
        for i in 0..<n { xs.append(s.camPos.x + 0.6 + 0.05 * pow(Double(i) * k, 1.74)) }
        if o.behind > 0 {
            var back: [Double] = []
            var i = 1.0
            while true { let x = s.camPos.x + 0.6 - 0.05 * pow(i * k, 1.74); if x < s.camPos.x - o.behind { break }; back.append(x); i += 1 }
            xs = back.reversed() + xs
        }
        var prev: [WaveV]? = nil
        for X in xs {
            let S = world.section(X)
            let prof = GPURideRenderer.profile(S, subdivide: o.subdivide)
            let row = prof.map { p in
                WaveV(a: SIMD4(Float(X), Float(p.y), Float(p.z), Float(p.w)), b: SIMD4(Float(p.ny), Float(p.nz), Float(S.ph), Float(S.raw)),
                      c: SIMD4(Float(S.fw), Float(p.reg), Float(S.h), Float(S.q)))
            }
            if let prev, prev.count == row.count {
                for j in 0..<(row.count - 1) {
                    let reg = prev[j + 1].c.y
                    var A = prev[j], B = prev[j + 1], C = row[j], D = row[j + 1]
                    A.c.y = reg; B.c.y = reg; C.c.y = reg; D.c.y = reg
                    waveVerts.append(A); waveVerts.append(B); waveVerts.append(C)
                    waveVerts.append(B); waveVerts.append(D); waveVerts.append(C)
                }
            }
            prev = row
        }
    }

    func buildRider(_ s: RenderSnapshot) {
        caps.removeAll(keepingCapacity: true); boardVerts.removeAll(keepingCapacity: true)
        guard s.riderVisible else { return }
        let z4 = SIMD4<Float>(0, 0, 0, 0)
        for c in s.capsules {
            caps.append(Cap(a: Self.f4(c.a, c.ra), b: Self.f4(c.b, c.rb), t0: Self.f4(c.tones[0] / 255, Double(c.group)), t1: Self.f4(c.tones[1] / 255, 0),
                            t2: Self.f4(c.tones[2] / 255, 0), look: z4, up: z4, h0: z4, h1: z4, h2: z4))
        }
        let h = s.head
        let wear: Double = h.headwear == "hood" ? 1 : h.headwear == "cap" ? 2 : h.headwear == "band" ? 3 : 0
        caps.append(Cap(a: Self.f4(h.c, h.r), b: Self.f4(h.c, h.r), t0: Self.f4(h.skin[0] / 255, 6), t1: Self.f4(h.skin[1] / 255, 1), t2: Self.f4(h.skin[2] / 255, 0),
                        look: Self.f4(h.look, 0), up: Self.f4(h.up, wear), h0: Self.f4(h.hair[0] / 255, 0), h1: Self.f4(h.hair[1] / 255, 0), h2: Self.f4(h.hair[2] / 255, 0)))
        // board: outline of Rig.boardShape (rounded nose, squarer tail) extruded to a thin slab
        let b = s.board
        let N = 24
        func pr(_ t: Double) -> Double { t > 0 ? pow(cos(t * Double.pi / 2), 0.62) : 1 - 0.4 * pow(max(0, (-t - 0.55) / 0.45), 2) }
        func pt(_ t: Double, _ u: Double, _ side: Double) -> BoardV {
            let rock = 0.06 * t * t * b.halfLength * 0.5     // a little nose and tail rocker
            let p = b.p + b.H * (t * b.halfLength) + b.Y * (u * b.halfWidth) + b.Z * (side * b.thickness * 0.5 + rock + b.thickness * 0.5)
            return BoardV(p: Self.f4(p, side), tu: SIMD4(Float(t), Float(u), Float(pr(t)), 0))
        }
        for i in 0..<N {
            let t0 = -1 + 2 * Double(i) / Double(N), t1 = -1 + 2 * Double(i + 1) / Double(N)
            let w0 = pr(t0), w1 = pr(t1)
            for side in [1.0, -1.0] {
                let a = pt(t0, -w0, side), bb = pt(t0, w0, side), c = pt(t1, -w1, side), d = pt(t1, w1, side)
                boardVerts += [a, bb, c, bb, d, c]
            }
            for u in [-1.0, 1.0] {     // rails
                let a = pt(t0, u * w0, 1), bb = pt(t0, u * w0, -1), c = pt(t1, u * w1, 1), d = pt(t1, u * w1, -1)
                var r = [a, bb, c, bb, d, c]
                for k in r.indices { r[k].p.w = 0 }
                boardVerts += r
            }
        }
    }

    func buildParticles(_ s: RenderSnapshot) {
        parts.removeAll(keepingCapacity: true)
        for q in s.particles {
            let ci: Double = q.k > 0.6 ? 2 : q.k > 0.3 ? 1 : 0
            let big = q.big && q.k < 0.5
            parts.append(Self.f4(q.p, ci + (big ? 20 : 10) + 300))
        }
        // wake: two lines of foam spreading behind the board (RideScene.drawWake), thinned with age
        for w in s.wake {
            let spread = 0.06 + w.age * 0.35
            for side in [-1.0, 1.0] {
                let skip = hash01(Double(w.seed * 3 + (side > 0 ? 1 : 0)), (s.tms / 90).rounded(.down)) < w.age * 0.9
                if skip { continue }
                let ci: Double = w.age < 0.3 ? 0 : w.age < 0.6 ? 1 : 2
                parts.append(Self.f4(V3(w.p.x, w.p.y, w.p.z + side * spread), ci + 10 + 300))
            }
        }
    }

    func hash01(_ a: Double, _ b: Double) -> Double {
        var h = UInt32(truncatingIfNeeded: Int(a)) &* 374761393 &+ UInt32(truncatingIfNeeded: Int(b)) &* 668265263
        h = (h ^ (h >> 13)) &* 1274126177
        h ^= h >> 16
        return Double(h) / 4294967296
    }

    func uniforms(_ s: RenderSnapshot, horizonY: Double) -> [SIMD4<Float>] {
        let o = options, sc = Double(o.width) / Double(s.baseW)
        var U = [SIMD4<Float>](repeating: .zero, count: 48)
        U[0] = Self.f4(s.camPos, s.focal * sc); U[1] = Self.f4(s.camR, Double(o.width) / 2); U[2] = Self.f4(s.camU, s.cy * Double(o.height) / Double(s.baseH))
        U[3] = Self.f4(s.camF, s.mirror ? -1 : 1)
        U[4] = SIMD4(Float(o.width), Float(o.height), Float(sc), Float(horizonY))
        U[5] = SIMD4(Float(s.H0), Float(s.LP), Float(s.Xb), Float(s.flowT))
        U[6] = SIMD4(Float(s.propT), Float(s.tms), Float(s.tubeDark), Float(s.exitLift))
        U[7] = SIMD4(o.enhanced ? 1 : 0, 0, s.palette == .gold ? 1 : 0, 0.2)
        for i in 0..<11 { U[8 + i] = Self.f4(s.ramp[i] / 255, 0) }
        for i in 0..<4 { U[19 + i] = Self.f4(s.sky[i] / 255, 0) }
        for i in 0..<2 { U[23 + i] = Self.f4(s.cloud[i] / 255, 0) }
        for i in 0..<4 { U[25 + i] = Self.f4(s.foam[i] / 255, 0) }
        U[29] = Self.f4(s.sun / 255, 0); U[30] = Self.f4(s.glint / 255, 0)
        U[31] = s.palette == .gold ? SIMD4(92.0 / 255, 84.0 / 255, 110.0 / 255, 0) : SIMD4(96.0 / 255, 140.0 / 255, 170.0 / 255, 0)
        U[32] = Self.f4(s.inkOutline / 255, 0)
        let L = V3(-0.25, 0.75, 0.6); U[33] = Self.f4(L / (L * L).sum().squareRoot(), 0)
        // rider ink in art pixels: 1 px, or 2 px from 3x up in enhanced mode so the silhouette still reads at arm's length
        U[46] = SIMD4(0, o.enhanced && sc >= 2.5 ? 2 : 1, 0, 0)
        let b = s.board
        for i in 0..<3 { U[34 + i] = Self.f4(b.deck[i] / 255, 0); U[37 + i] = Self.f4(b.bottom[i] / 255, 0); U[40 + i] = Self.f4(b.pad[i] / 255, 0); U[43 + i] = Self.f4(b.gfx[i] / 255, 0) }
        return U
    }

    /// Renders one frame. `world` supplies the approved wave geometry (World.section) for the snapshot's frame.
    /// With `wait`, blocks until the GPU is done and fills `lastTiming.gpuMs`.
    @discardableResult
    public func render(_ s: RenderSnapshot, world: World, wait: Bool = true) -> Timing {
        guard let cb = queue.makeCommandBuffer() else { return Timing() }
        var tm = encode(s, world: world, into: cb)
        cb.commit()
        if wait {
            cb.waitUntilCompleted()
            tm.gpuMs = max(0, (cb.gpuEndTime - cb.gpuStartTime) * 1000)
        }
        lastTiming = tm
        return tm
    }

    public var commandQueue: MTLCommandQueue { queue }

    /// Builds the frame's geometry and encodes its passes into `cb` (an on-screen view adds its own present pass
    /// after this and commits). `output` holds the frame once `cb` has run.
    public func encode(_ s: RenderSnapshot, world: World, into cb: MTLCommandBuffer) -> Timing {
        var tm = Timing()
        let t0 = DispatchTime.now().uptimeNanoseconds
        buildWave(s, world: world); buildRider(s); buildParticles(s)
        // horizon row (World.drawSky): a point far down the camera's heading at sea level
        let yaw = atan2(-s.camF.z, s.camF.x)
        let far = V3(s.camPos.x + 5000 * cos(yaw), 0, s.camPos.z - 5000 * sin(yaw)) - s.camPos
        let zf = (far * s.camF).sum()
        let sc = Double(options.width) / Double(s.baseW)
        let cyT = s.cy * Double(options.height) / Double(s.baseH)
        let hy = zf > 0.2 ? (cyT - s.focal * sc * (far * s.camU).sum() / zf).rounded() : 60 * sc
        var U = uniforms(s, horizonY: hy)
        let t1 = DispatchTime.now().uptimeNanoseconds
        tm.buildMs = Double(t1 - t0) / 1e6

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = color; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[1].texture = region; rp.colorAttachments[1].loadAction = .clear; rp.colorAttachments[1].storeAction = .store
        rp.colorAttachments[1].clearColor = MTLClearColor(red: 1, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[2].texture = zc; rp.colorAttachments[2].loadAction = .clear; rp.colorAttachments[2].storeAction = .store
        rp.colorAttachments[2].clearColor = MTLClearColor(red: 1e9, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[3].texture = rid; rp.colorAttachments[3].loadAction = .clear; rp.colorAttachments[3].storeAction = .store
        rp.colorAttachments[3].clearColor = MTLClearColor(red: 0, green: 1e9, blue: 0, alpha: 0)
        rp.depthAttachment.texture = depth; rp.depthAttachment.loadAction = .clear; rp.depthAttachment.clearDepth = 1; rp.depthAttachment.storeAction = .dontCare
        let ub = U.withUnsafeMutableBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
        if let e = cb.makeRenderCommandEncoder(descriptor: rp) {
            e.setCullMode(.none)
            e.setVertexBuffer(ub, offset: 0, index: 1); e.setFragmentBuffer(ub, offset: 0, index: 1)
            e.setRenderPipelineState(skyPSO); e.setDepthStencilState(depthNone)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.setDepthStencilState(depthLess)
            if !waveVerts.isEmpty {
                let vb = waveVerts.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
                e.setRenderPipelineState(wavePSO); e.setVertexBuffer(vb, offset: 0, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: waveVerts.count)
            }
            if !boardVerts.isEmpty {
                let bb = boardVerts.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
                e.setRenderPipelineState(boardPSO); e.setVertexBuffer(bb, offset: 0, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: boardVerts.count)
            }
            if !caps.isEmpty {
                let cbuf = caps.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
                e.setRenderPipelineState(capPSO); e.setVertexBuffer(cbuf, offset: 0, index: 0); e.setFragmentBuffer(cbuf, offset: 0, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: caps.count)
            }
            e.endEncoding()
        }
        let cp = MTLRenderPassDescriptor()
        cp.colorAttachments[0].texture = final; cp.colorAttachments[0].loadAction = .dontCare; cp.colorAttachments[0].storeAction = .store
        if let e = cb.makeRenderCommandEncoder(descriptor: cp) {
            e.setFragmentBuffer(ub, offset: 0, index: 1); e.setVertexBuffer(ub, offset: 0, index: 1)
            e.setFragmentTexture(color, index: 0); e.setFragmentTexture(region, index: 1); e.setFragmentTexture(zc, index: 2); e.setFragmentTexture(rid, index: 3)
            e.setRenderPipelineState(compPSO)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if !parts.isEmpty {
                let pb = parts.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
                e.setRenderPipelineState(partPSO); e.setVertexBuffer(pb, offset: 0, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: parts.count)
            }
            e.endEncoding()
        }
        let t2 = DispatchTime.now().uptimeNanoseconds
        tm.encodeMs = Double(t2 - t1) / 1e6
        tm.vertices = waveVerts.count + boardVerts.count; tm.instances = caps.count + parts.count
        return tm
    }

    /// Copies the last frame to CPU memory (RGBA8, row-major, top row first). For recordings and tests only.
    public func readPixels() -> [UInt8] {
        let w = options.width, h = options.height
        guard let cb = queue.makeCommandBuffer(), let bl = cb.makeBlitCommandEncoder() else { return [] }
        bl.copy(from: final, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: w, height: h, depth: 1),
                to: readback, destinationOffset: 0, destinationBytesPerRow: w * 4, destinationBytesPerImage: w * h * 4)
        bl.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        let p = readback.contents().bindMemory(to: UInt8.self, capacity: w * h * 4)
        return Array(UnsafeBufferPointer(start: p, count: w * h * 4))
    }
}
#endif
