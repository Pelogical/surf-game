// EXPERIMENTAL (WS05 graphics evaluation, 2026-12-09). The Metal riding view: when on, RideView skips the CPU
// renderer's pixels and this draws the same frame (RideScene.snapshot()) with SurfGPU into an MTKView placed under the
// transparent SpriteKit view, scaled up with nearest filtering. Off by default; turned on from the Graphics Lab panel
// (three-finger long press) or with the launch argument -gpuRidingView YES. The CPU renderer stays the default and is
// untouched.
import UIKit
import MetalKit
import SurfRide
import SurfGPU

final class GPURideHost {
    /// Non-nil while the Metal view draws the ride.
    static var active: GPURideHost?

    static var wanted: Bool {
        get { GameViewController.internalBuild && UserDefaults.standard.bool(forKey: "gpuRidingView") }
        set { UserDefaults.standard.set(newValue, forKey: "gpuRidingView") }
    }
    static var resolution: Int {
        get { let w = UserDefaults.standard.integer(forKey: "gpuRidingWidth"); return [130, 195, 260, 390].contains(w) ? w : 260 }
        set { UserDefaults.standard.set(newValue, forKey: "gpuRidingWidth") }
    }
    static var enhanced: Bool {
        get { UserDefaults.standard.object(forKey: "gpuEnhanced") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "gpuEnhanced") }
    }

    let view: MTKView
    let renderer: GPURideRenderer
    let presenter: GPUPresenter
    /// Rolling timings for the Graphics Lab readout (ms): CPU build + encode, GPU.
    private(set) var cpuMs = [Double](), gpuMs = [Double]()
    private let lock = NSLock()

    init?(frame: CGRect) {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let w = GPURideHost.resolution, h = Int((Double(w) * 282 / 130).rounded())
        var o = GPURideRenderer.Options(); o.width = w; o.height = h; o.enhanced = GPURideHost.enhanced
        o.subdivide = GPURideHost.enhanced ? 3 : 1; o.sections = GPURideHost.enhanced ? 168 : 84
        guard let r = GPURideRenderer(device: device, options: o) else { return nil }
        let v = MTKView(frame: frame, device: device)
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = true
        v.isPaused = true
        v.enableSetNeedsDisplay = false
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.isUserInteractionEnabled = false
        guard let p = GPUPresenter(device: device, pixelFormat: v.colorPixelFormat) else { return nil }
        view = v; renderer = r; presenter = p
    }

    /// Draws the scene's current frame (already updated with draw: false) and presents it.
    func draw(_ scene: RideScene) {
        let t0 = CACurrentMediaTime()
        guard let drawable = view.currentDrawable, let cb = renderer.commandQueue.makeCommandBuffer() else { return }
        _ = renderer.encode(scene.snapshot(), world: scene.world, into: cb)
        presenter.encode(renderer.output, to: drawable.texture, in: cb)
        cb.present(drawable)
        let cpu = (CACurrentMediaTime() - t0) * 1000
        cb.addCompletedHandler { [weak self] b in
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            self.gpuMs.append((b.gpuEndTime - b.gpuStartTime) * 1000); if self.gpuMs.count > 240 { self.gpuMs.removeFirst() }
        }
        cb.commit()
        lock.lock(); cpuMs.append(cpu); if cpuMs.count > 240 { cpuMs.removeFirst() }; lock.unlock()
    }

    func readout() -> String {
        lock.lock(); defer { lock.unlock() }
        func m(_ a: [Double]) -> String { a.isEmpty ? "-" : String(format: "%.2f", a.reduce(0, +) / Double(a.count)) }
        return "Metal \(renderer.options.width)x\(renderer.options.height)\(renderer.options.enhanced ? "+" : "")  CPU \(m(cpuMs)) ms  GPU \(m(gpuMs)) ms"
    }
}
