// Readable sections (wave design, workstream 02): each composed section has a look (data/wave_design.json sections.*.look)
// that shapes the wave along X: a performance section stands taller and steeper, an aerial section throws a thin lip
// up ahead of the pocket, a crumbling section spills instead of throwing, a slow shoulder lies down. The player reads the
// next section from the water itself, not from markers. Drawing only: the rules never see it.
import Foundation
import SurfCore

/// Shape multipliers at one X (1 = the approved wave as it was).
public struct WaveLookK: Equatable {
    public var height = 1.0, steep = 1.0, reach = 1.0, thick = 1.0, crumble = 0.0
    public init() {}
    public init(_ l: WaveDesignConfig.Look) {
        height = Double(l.height) / 1000; steep = Double(l.steep) / 1000; reach = Double(l.reach) / 1000
        thick = Double(l.thick) / 1000; crumble = Double(l.crumble) / 1000
    }
    static func mix(_ a: WaveLookK, _ b: WaveLookK, _ t: Double) -> WaveLookK {
        var o = WaveLookK()
        o.height = a.height + (b.height - a.height) * t; o.steep = a.steep + (b.steep - a.steep) * t
        o.reach = a.reach + (b.reach - a.reach) * t; o.thick = a.thick + (b.thick - a.thick) * t
        o.crumble = a.crumble + (b.crumble - a.crumble) * t
        return o
    }
}

/// The looks of a composed wave's sections laid out in world X (X = mm along the wave / 609.6, as RideAdapter maps the
/// board), blended smoothly across each seam so the wave stays one body of water.
public final class WaveShape {
    struct Span { let x0, x1: Double; let k: WaveLookK }
    let spans: [Span]
    /// Half-width of the blend across a seam, world units (2 ft each).
    public var blend: Double
    private var hint = 0

    /// nil for a record without design sections (WaveGen waves keep today's look exactly).
    public init?(wave: Wave, looks: [String: WaveDesignConfig.Look], blend: Double = 3.5) {
        var s: [Span] = []
        for sec in wave.sections {
            guard let d = sec.design, let l = looks[d] else { return nil }
            s.append(Span(x0: Double(sec.startMm) / 609.6, x1: Double(sec.startMm + sec.lengthMm) / 609.6, k: WaveLookK(l)))
        }
        if s.isEmpty { return nil }
        spans = s; self.blend = blend
    }

    public convenience init?(wave: Wave, design: WaveDesignConfig) {
        self.init(wave: wave, looks: design.sections.mapValues(\.look))
    }

    @inline(__always) static func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

    public func at(_ X: Double) -> WaveLookK {
        var i = min(max(hint, 0), spans.count - 1)
        while i > 0 && X < spans[i].x0 { i -= 1 }
        while i < spans.count - 1 && X >= spans[i].x1 { i += 1 }
        hint = i
        let sp = spans[i]
        let toStart = X - sp.x0, toEnd = sp.x1 - X
        if toStart < blend && i > 0 { return WaveLookK.mix(spans[i - 1].k, sp.k, Self.smooth(0.5 + toStart / (2 * blend))) }
        if toEnd < blend && i < spans.count - 1 { return WaveLookK.mix(spans[i + 1].k, sp.k, Self.smooth(0.5 + toEnd / (2 * blend))) }
        // before the wave starts and after it ends the look holds (the closing fades out on its own data)
        return sp.k
    }
}
