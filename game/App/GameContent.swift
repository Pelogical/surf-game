// Loads the bundled copies of /data: the rules content, the Newport wave, and the few extra fields
// only the drawing needs.
import Foundation
import SurfCore

struct GameContent {
    struct SectionLook {
        let startM: Double, lengthM: Double, sweetM: Double, lip: Double, type: String
    }

    let surf: SurfContent
    let wave: Wave
    let sections: [SectionLook]
    let presentation: Presentation

    enum LoadError: Error { case missing(String) }

    private struct TypeLooks: Decodable {
        struct T: Decodable { let id: String; let lipQ10: Int }
        let sectionTypes: [T]
    }
    private struct WaveLooks: Decodable {
        struct S: Decodable { let type: String; let startMm: Int; let lengthMm: Int; let sweetMm: Int }
        let sections: [S]
    }

    init(bundle: Bundle) throws {
        guard let dir = bundle.resourceURL else { throw LoadError.missing("resources") }
        surf = try SurfContent(dataDir: dir)
        let waveURL = dir.appendingPathComponent("newport_rep.json")
        wave = try SurfContent.loadWave(waveURL)

        let dec = JSONDecoder()
        presentation = try dec.decode(Presentation.self, from: Data(contentsOf: dir.appendingPathComponent("presentation.json")))
        let types = try dec.decode(TypeLooks.self, from: Data(contentsOf: dir.appendingPathComponent("section_types.json")))
        let looks = try dec.decode(WaveLooks.self, from: Data(contentsOf: waveURL))
        sections = try looks.sections.map { s in
            guard let t = types.sectionTypes.first(where: { $0.id == s.type }) else { throw LoadError.missing(s.type) }
            return SectionLook(startM: Double(s.startMm) / 1000, lengthM: Double(s.lengthMm) / 1000,
                               sweetM: Double(s.sweetMm) / 1000, lip: Double(t.lipQ10) / 1000, type: s.type)
        }
    }

    /// Lip height as a fraction of the wave's nominal height at `s` metres. Port of Renderer.lipFrac in
    /// prototype/app/render.js. Drawing only: the rules never see it.
    func lipFraction(at s: Double, foam: Double) -> Double {
        func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
        var i = 0
        while i < sections.count - 1 && s >= sections[i].startM + sections[i].lengthM { i += 1 }
        let sec = sections[i]
        var f = sec.lip
        let toEnd = sec.startM + sec.lengthM - s, toStart = s - sec.startM
        if toEnd < 4 && i < sections.count - 1 { f = lerp(sections[i + 1].lip, f, smooth(0.5 + toEnd / 8)) }
        if toStart < 4 && i > 0 { f = lerp(sections[i - 1].lip, f, smooth(0.5 + toStart / 8)) }
        let d = s - sec.sweetM
        if sec.type == "bowl" { f += 0.2 * exp(-(d * d) / 30) }
        else if sec.type == "ramp" {
            if d > -8 && d <= 0 { f += 0.34 * smooth((d + 8) / 8) } else if d > 0 && d < 1.6 { f += 0.34 * (1 - d / 1.6) }
        } else if sec.type == "crumble" { f -= 0.12 * exp(-(d * d) / 60) }
        if s < 0 { f *= smooth(1 + s / 6) }
        if s < foam { f = lerp(f, 0.42 + 0.05 * sin(s * 1.7), smooth((foam - s) / 2.5)) }
        return f
    }
}
