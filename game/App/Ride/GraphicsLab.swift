// EXPERIMENTAL (WS05 graphics evaluation, 2026-12-09). Graphics Lab: opened with a three-finger long press anywhere.
// Turns the Metal riding view on or off for real rides, picks its internal resolution, and runs an on-device renderer
// benchmark (the current CPU renderer vs the Metal prototype on the same scripted ride, at 130 x 282 up to 390 x 846)
// plus a 3-minute sustained test. Results show on screen, can be copied, and are saved to the app's Documents folder.
// Nothing here changes the default game.
import UIKit
import MetalKit
import SurfCore
import SurfRide
import SurfGPU

final class GraphicsLabViewController: UIViewController, MTKViewDelegate {
    var onClose: (() -> Void)?

    private var mtk: MTKView!
    private let text = UITextView()
    private var device: MTLDevice!
    private var presenter: GPUPresenter!

    // benchmark state
    private struct Config { let name: String; let width: Int; let gpu: Bool; let enhanced: Bool; let seconds: Double }
    private var queue: [Config] = []
    private var cur: Config?
    private var scene: RideScene?
    private var script = ScriptedRide()
    private var gpu: GPURideRenderer?
    private var started = 0.0, lastDraw = 0.0
    private var upd = [Double](), cpu = [Double](), gpuT = [Double](), interval = [Double]()
    private var thermalStart = 0
    private var results: [[String: Any]] = []
    private var sustainedWindows: [[String: Any]] = []
    private var sustained = false
    private let gpuLock = NSLock()
    private var summary = ""

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.04, green: 0.08, blue: 0.16, alpha: 1)
        device = MTLCreateSystemDefaultDevice()
        mtk = MTKView(frame: .zero, device: device)
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.framebufferOnly = true
        mtk.preferredFramesPerSecond = 60
        mtk.isPaused = true
        mtk.delegate = self
        presenter = device.flatMap { GPUPresenter(device: $0, pixelFormat: .bgra8Unorm) }
        view.addSubview(mtk)

        text.isEditable = false
        text.backgroundColor = .clear
        text.textColor = .white
        text.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        view.addSubview(text)

        let stack = UIStackView()
        stack.axis = .vertical; stack.spacing = 6
        let res = UISegmentedControl(items: ["130", "195", "260", "390"])
        res.selectedSegmentIndex = [130, 195, 260, 390].firstIndex(of: GPURideHost.resolution) ?? 2
        res.addAction(UIAction { _ in GPURideHost.resolution = [130, 195, 260, 390][res.selectedSegmentIndex] }, for: .valueChanged)
        stack.addArrangedSubview(row("Metal internal width", res))
        let on = UISwitch(); on.isOn = GPURideHost.wanted
        on.addAction(UIAction { _ in GPURideHost.wanted = on.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Ride with the Metal view", on))
        let enh = UISwitch(); enh.isOn = GPURideHost.enhanced
        enh.addAction(UIAction { _ in GPURideHost.enhanced = enh.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Enhanced water light", enh))
        // Founder playtest A/B (2026-12-10): each switch takes effect from the next ride.
        let at = UISwitch(); at.isOn = PlaytestSwitches.assistedTurns
        at.addAction(UIAction { _ in PlaytestSwitches.assistedTurns = at.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Assisted top turns (off = build 5)", at))
        let br = UISwitch(); br.isOn = PlaytestSwitches.thumbBrake
        br.addAction(UIAction { _ in PlaytestSwitches.thumbBrake = br.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Thumb down = brake", br))
        let mc = UISwitch(); mc.isOn = PlaytestSwitches.maneuverCam
        mc.addAction(UIAction { _ in PlaytestSwitches.maneuverCam = mc.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Turn camera and slow-mo", mc))
        let pf = UISwitch(); pf.isOn = PlaytestSwitches.pocketFraming
        pf.addAction(UIAction { _ in PlaytestSwitches.pocketFraming = pf.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Keep the pocket in frame", pf))
        let rz = UISwitch(); rz.isOn = PlaytestSwitches.ridingZone
        rz.addAction(UIAction { _ in PlaytestSwitches.ridingZone = rz.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Ride near the pocket (off = build 5)", rz))
        let mb = UISwitch(); mb.isOn = PlaytestSwitches.mouthBarrelCam
        mb.addAction(UIAction { _ in PlaytestSwitches.mouthBarrelCam = mb.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("New barrel camera (off = build 5)", mb))
        let ba = UISwitch(); ba.isOn = PlaytestSwitches.assistedBarrel
        ba.addAction(UIAction { _ in PlaytestSwitches.assistedBarrel = ba.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Assisted barrel (off = build 5)", ba))
        let fm = UISwitch(); fm.isOn = PlaytestSwitches.freeMovement
        fm.addAction(UIAction { _ in PlaytestSwitches.freeMovement = fm.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Free movement at Trestles (off = build 7)", fm))
        let bm = UISwitch(); bm.isOn = PlaytestSwitches.boardMechanics
        bm.addAction(UIAction { _ in PlaytestSwitches.boardMechanics = bm.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Board leans into the wave (off = build 8)", bm))
        let mo = UISwitch(); mo.isOn = PlaytestSwitches.mechOverlay
        mo.addAction(UIAction { _ in PlaytestSwitches.mechOverlay = mo.isOn }, for: .valueChanged)
        stack.addArrangedSubview(row("Board/body debug overlay", mo))
        let buttons = UIStackView(); buttons.axis = .horizontal; buttons.distribution = .fillEqually; buttons.spacing = 6
        buttons.addArrangedSubview(button("Benchmark") { [weak self] in self?.startBenchmark(sustained: false) })
        buttons.addArrangedSubview(button("3 min") { [weak self] in self?.startBenchmark(sustained: true) })
        buttons.addArrangedSubview(button("Play report") { [weak self] in self?.showPlayReport() })
        buttons.addArrangedSubview(button("Copy") { [weak self] in UIPasteboard.general.string = self?.summary })
        buttons.addArrangedSubview(button("Close") { [weak self] in self?.close() })
        stack.addArrangedSubview(buttons)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        mtk.translatesAutoresizingMaskIntoConstraints = false
        text.translatesAutoresizingMaskIntoConstraints = false
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            mtk.topAnchor.constraint(equalTo: g.topAnchor), mtk.centerXAnchor.constraint(equalTo: g.centerXAnchor),
            mtk.heightAnchor.constraint(equalTo: g.heightAnchor, multiplier: 0.5), mtk.widthAnchor.constraint(equalTo: mtk.heightAnchor, multiplier: 130.0 / 282.0),
            text.topAnchor.constraint(equalTo: mtk.bottomAnchor, constant: 4), text.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 8),
            text.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -8), text.bottomAnchor.constraint(equalTo: stack.topAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 8), stack.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -8),
            stack.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -6),
        ])
        text.text = "Graphics Lab (experimental)\n\(deviceLine())\n\nBenchmark: about 60 s, same scripted 7 ft ride through the current CPU renderer and the Metal prototype. Keep the phone still and unplugged if you can. The Metal riding switch takes effect on the next ride."
            + (GPURideHost.active.map { "\n\nIn game: " + $0.readout() } ?? "")
    }

    /// Real play since launch (PlayPerf): frame times, hitches and what caused them, memory, thermal, load times.
    private func showPlayReport() {
        PlayPerf.shared.save()
        summary = PlayPerf.shared.reportText()
        UIPasteboard.general.string = summary
        text.text = summary + "\n\nCopied to the clipboard. Saved in Documents/perf."
    }

    private func row(_ title: String, _ v: UIView) -> UIView {
        let l = UILabel(); l.text = title; l.textColor = .white; l.font = .systemFont(ofSize: 13)
        let s = UIStackView(arrangedSubviews: [l, v]); s.axis = .horizontal; s.distribution = .equalSpacing
        return s
    }
    private func button(_ title: String, _ f: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system); b.setTitle(title, for: .normal); b.backgroundColor = UIColor(white: 1, alpha: 0.12)
        b.setTitleColor(.white, for: .normal); b.layer.cornerRadius = 6; b.addAction(UIAction { _ in f() }, for: .touchUpInside)
        return b
    }

    private func deviceLine() -> String {
        var u = utsname(); uname(&u)
        let model = withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 256) { String(cString: $0) } }
        return "\(model) iOS \(UIDevice.current.systemVersion) GPU \(device?.name ?? "none") screen \(Int(UIScreen.main.maximumFramesPerSecond)) Hz lowPower \(ProcessInfo.processInfo.isLowPowerModeEnabled)"
    }

    private func close() {
        mtk.isPaused = true
        World.W = 130; World.H = 282
        dismiss(animated: true) { [weak self] in self?.onClose?() }
    }

    // MARK: benchmark

    private func startBenchmark(sustained s: Bool) {
        sustained = s
        results = []; sustainedWindows = []
        queue = s ? [Config(name: "Metal+", width: 390, gpu: true, enhanced: true, seconds: 180)] : [
            Config(name: "CPU", width: 130, gpu: false, enhanced: false, seconds: 7), Config(name: "CPU", width: 195, gpu: false, enhanced: false, seconds: 7),
            Config(name: "CPU", width: 260, gpu: false, enhanced: false, seconds: 7), Config(name: "CPU", width: 390, gpu: false, enhanced: false, seconds: 7),
            Config(name: "Metal", width: 130, gpu: true, enhanced: false, seconds: 7), Config(name: "Metal", width: 260, gpu: true, enhanced: false, seconds: 7),
            Config(name: "Metal+", width: 260, gpu: true, enhanced: true, seconds: 7), Config(name: "Metal+", width: 390, gpu: true, enhanced: true, seconds: 7),
        ]
        UIApplication.shared.isIdleTimerDisabled = true
        next()
        mtk.isPaused = false
    }

    private func next() {
        guard !queue.isEmpty else { finish(); return }
        let c = queue.removeFirst()
        cur = c
        let h = Int((Double(c.width) * 282 / 130).rounded())
        World.W = c.width; World.H = h
        let sc = RideScene()
        if let url = Bundle.main.url(forResource: "barrel_poses", withExtension: "json", subdirectory: "anim") ?? Bundle.main.url(forResource: "barrel_poses", withExtension: "json"),
           let d = try? Data(contentsOf: url) { try? sc.loadBarrelPoses(d) }
        scene = sc
        script = ScriptedRide(); script.reset(sc)
        if c.gpu {
            var o = GPURideRenderer.Options(); o.width = c.width; o.height = h; o.enhanced = c.enhanced
            o.subdivide = c.enhanced ? 3 : 1; o.sections = c.enhanced ? 168 : 84
            gpu = GPURideRenderer(device: device, options: o)
        } else { gpu = nil }
        upd = []; cpu = []; interval = []
        gpuLock.lock(); gpuT = []; gpuLock.unlock()
        started = CACurrentMediaTime(); lastDraw = 0
        thermalStart = ProcessInfo.processInfo.thermalState.rawValue
        text.text = "Running \(c.name) \(c.width)x\(h) ..."
    }

    private func stats(_ a: [Double]) -> [String: Double] {
        guard !a.isEmpty else { return [:] }
        let s = a.sorted(), n = Double(s.count)
        func q(_ p: Double) -> Double { s[min(s.count - 1, Int((n - 1) * p))] }
        return ["mean": a.reduce(0, +) / n, "p50": q(0.5), "p95": q(0.95), "p99": q(0.99), "max": s.last!, "n": n]
    }

    private func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    private func closeConfig() {
        guard let c = cur else { return }
        gpuLock.lock(); let g = gpuT; gpuLock.unlock()
        let missed = Double(interval.filter { $0 > 1000.0 / 60 * 1.5 }.count) / Double(max(1, interval.count))
        results.append(["renderer": c.name, "res": "\(World.W)x\(World.H)", "update": stats(upd), "cpu": stats(cpu), "gpu": stats(g),
                        "interval": stats(interval), "missedFrames": missed, "thermalStart": thermalStart,
                        "thermalEnd": ProcessInfo.processInfo.thermalState.rawValue, "footprintMB": footprintMB()])
    }

    private func finish() {
        mtk.isPaused = true
        UIApplication.shared.isIdleTimerDisabled = false
        World.W = 130; World.H = 282
        scene = nil; gpu = nil; cur = nil
        var lines = ["SURF.EXE Graphics Lab \(sustained ? "sustained" : "benchmark") — \(deviceLine())",
                     "ms per frame: update = rules->look; cpu = CPU render+upload (CPU) or build+encode (Metal); gpu = GPU time; frame = display interval",
                     "renderer      res       update  cpu(mean/p95)   gpu(mean/p95)   frame p95  missed  thermal  memMB"]
        func pad(_ x: String, _ n: Int) -> String { x.count >= n ? x + " " : x + String(repeating: " ", count: n - x.count) }
        for r in results {
            func f(_ k: String, _ q: String) -> String { String(format: "%.2f", ((r[k] as? [String: Double])?[q]) ?? -1) }
            let missed = String(format: "%.1f%%", ((r["missedFrames"] as? Double) ?? 0) * 100)
            let mem = String(format: "%.0f", (r["footprintMB"] as? Double) ?? -1)
            lines.append(pad(r["renderer"] as? String ?? "", 8) + pad(r["res"] as? String ?? "", 10) + pad(f("update", "mean"), 8)
                         + pad(f("cpu", "mean") + "/" + f("cpu", "p95"), 16) + pad(f("gpu", "mean") + "/" + f("gpu", "p95"), 16)
                         + pad(f("interval", "p95"), 11) + pad(missed, 8) + pad("\(r["thermalStart"] ?? "")->\(r["thermalEnd"] ?? "")", 9) + mem)
        }
        for w in sustainedWindows { lines.append("sustained \(w["t"]!) s: gpu \(w["gpu"]!) ms  frame p95 \(w["frameP95"]!) ms  thermal \(w["thermal"]!)") }
        lines.append("thermal: 0 nominal, 1 fair, 2 serious, 3 critical. These are iPhone numbers.")
        summary = lines.joined(separator: "\n")
        text.text = summary + "\n\nCopied to the clipboard. Saved in Documents."
        UIPasteboard.general.string = summary
        let doc = ["device": deviceLine(), "results": results, "sustained": sustainedWindows] as [String: Any]
        if let d = try? JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted]),
           let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? d.write(to: dir.appendingPathComponent("graphics-bench-\(Int(Date().timeIntervalSince1970)).json"))
        }
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let c = cur, let sc = scene, let device, let presenter else { return }
        let now = CACurrentMediaTime()
        if now - started > c.seconds { closeConfig(); next(); return }
        let warm = now - started > 1
        if lastDraw > 0 && warm { interval.append((now - lastDraw) * 1000) }
        lastDraw = now
        let t0 = CACurrentMediaTime()
        script.step(sc, dt: 1.0 / 60, draw: false)
        let t1 = CACurrentMediaTime()
        guard let drawable = view.currentDrawable else { return }
        if c.gpu, let g = gpu, let cb = g.commandQueue.makeCommandBuffer() {
            _ = g.encode(sc.snapshot(), world: sc.world, into: cb)
            presenter.encode(g.output, to: drawable.texture, in: cb)
            cb.present(drawable)
            if warm {
                cb.addCompletedHandler { [weak self] b in
                    guard let self else { return }
                    self.gpuLock.lock(); self.gpuT.append((b.gpuEndTime - b.gpuStartTime) * 1000); self.gpuLock.unlock()
                }
            }
            cb.commit()
        } else if let q = gpuQueue(device), let cb = q.makeCommandBuffer() {
            // what RideView does today: paint on the CPU, then copy the buffer into a new texture every frame
            sc.redrawCPU()
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: World.W, height: World.H, mipmapped: false)
            d.usage = .shaderRead
            if let tex = device.makeTexture(descriptor: d) {
                sc.world.buf.withUnsafeBytes { tex.replace(region: MTLRegionMake2D(0, 0, World.W, World.H), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: World.W * 4) }
                presenter.encode(tex, to: drawable.texture, in: cb)
            }
            cb.present(drawable)
            if warm {
                cb.addCompletedHandler { [weak self] b in
                    guard let self else { return }
                    self.gpuLock.lock(); self.gpuT.append((b.gpuEndTime - b.gpuStartTime) * 1000); self.gpuLock.unlock()
                }
            }
            cb.commit()
        }
        let t2 = CACurrentMediaTime()
        if warm { upd.append((t1 - t0) * 1000); cpu.append((t2 - t1) * 1000) }
        if sustained, Int(now - started) / 30 > sustainedWindows.count, now - started > 30 {
            gpuLock.lock(); let g = gpuT; gpuT = []; gpuLock.unlock()
            let iv = interval.sorted(); interval = []
            sustainedWindows.append(["t": Int(now - started), "gpu": String(format: "%.2f", g.isEmpty ? -1 : g.reduce(0, +) / Double(g.count)),
                                     "frameP95": String(format: "%.1f", iv.isEmpty ? -1 : iv[Int(Double(iv.count - 1) * 0.95)]),
                                     "thermal": ProcessInfo.processInfo.thermalState.rawValue])
        }
    }

    private var cpuQueue: MTLCommandQueue?
    private func gpuQueue(_ d: MTLDevice) -> MTLCommandQueue? { if cpuQueue == nil { cpuQueue = d.makeCommandQueue() }; return cpuQueue }
}
