// Riding styles (tools/art/pixel-look/v5/styles.js; owner decision 2026-12-08: styles are body expression only,
// never physics, scoring or barrel fit). One table of numbers per style; every move is built once.
import Foundation

public struct RidingStyle: Equatable {
    public enum Tube: String { case tall, compact, drag }
    public let id: String, name: String, arch: String
    /// Stance width, resting compression, extra compression in turns, rear-knee tuck, weight toward the front foot,
    /// waist bend, how low / wide / active the arms are, how far ahead head and shoulders lead (s), how smoothly
    /// the body moves (low = snappy), pump rhythm and body, how hard it extends, barrel posture, air posture.
    public let width, comp, turnComp, tuck, hipFore, torso, armLow, armWide, armAct, lead, flow, pumpT, pumpBody, extend: Double
    public let tube: Tube
    public let airTuck, airArms: Double

    public static let all: [RidingStyle] = [
        .init(id: "fundamentals", name: "Fundamentals", arch: "Balanced baseline", width: 1, comp: 0.0, turnComp: 1, tuck: 0.8, hipFore: 0.1, torso: 0.15, armLow: 0, armWide: 1, armAct: 1, lead: 0.32, flow: 1, pumpT: 1, pumpBody: 1, extend: 1, tube: .compact, airTuck: 0.5, airArms: 0.5),
        .init(id: "groundswell", name: "Groundswell", arch: "Classic and effortless", width: 0.92, comp: -0.06, turnComp: 0.85, tuck: 0.9, hipFore: 0.12, torso: 0.05, armLow: 0.08, armWide: 0.8, armAct: 0.55, lead: 0.42, flow: 1.6, pumpT: 1.25, pumpBody: 0.6, extend: 0.7, tube: .tall, airTuck: 0.3, airArms: 0.3),
        .init(id: "low_pro", name: "Low Pro", arch: "Low and compressed", width: 1.12, comp: 0.18, turnComp: 1.25, tuck: 1.1, hipFore: 0.05, torso: 0.22, armLow: 0.06, armWide: 1.1, armAct: 0.9, lead: 0.3, flow: 0.9, pumpT: 0.9, pumpBody: 1.2, extend: 0.9, tube: .compact, airTuck: 0.8, airArms: 0.4),
        .init(id: "heavy_rail", name: "Heavy Rail", arch: "Aggressive power surfing", width: 1.08, comp: 0.08, turnComp: 1.5, tuck: 1.35, hipFore: 0.0, torso: 0.18, armLow: -0.04, armWide: 1.25, armAct: 1.5, lead: 0.28, flow: 0.7, pumpT: 1.05, pumpBody: 1.3, extend: 1.5, tube: .drag, airTuck: 0.6, airArms: 0.7),
        .init(id: "long_line", name: "Long Line", arch: "Smooth rail surfing", width: 1.0, comp: 0.05, turnComp: 1.15, tuck: 1.0, hipFore: 0.08, torso: 0.1, armLow: 0.1, armWide: 0.75, armAct: 0.6, lead: 0.45, flow: 1.9, pumpT: 1.3, pumpBody: 0.7, extend: 0.8, tube: .tall, airTuck: 0.4, airArms: 0.3),
        .init(id: "fly_line", name: "Fly Line", arch: "Explosive progressive surfing", width: 0.88, comp: 0.02, turnComp: 1.1, tuck: 1.0, hipFore: 0.0, torso: 0.12, armLow: -0.1, armWide: 1.35, armAct: 1.35, lead: 0.24, flow: 0.55, pumpT: 0.8, pumpBody: 1.15, extend: 1.6, tube: .compact, airTuck: 1.0, airArms: 1.0),
        .init(id: "drift", name: "Drift", arch: "Relaxed free surfing", width: 0.95, comp: -0.02, turnComp: 0.9, tuck: 0.7, hipFore: -0.05, torso: 0.28, armLow: 0.12, armWide: 1.5, armAct: 0.7, lead: 0.5, flow: 1.4, pumpT: 1.35, pumpBody: 0.5, extend: 0.6, tube: .drag, airTuck: 0.4, airArms: 0.9),
        .init(id: "heat_mode", name: "Heat Mode", arch: "Technical competitive surfing", width: 1.02, comp: 0.06, turnComp: 1.1, tuck: 1.05, hipFore: 0.1, torso: 0.14, armLow: 0.0, armWide: 0.9, armAct: 0.85, lead: 0.3, flow: 0.8, pumpT: 0.85, pumpBody: 1.0, extend: 1.1, tube: .compact, airTuck: 0.7, airArms: 0.5),
        .init(id: "pit_rat", name: "Pit Rat", arch: "Compact barrel specialist", width: 1.05, comp: 0.12, turnComp: 1.2, tuck: 1.25, hipFore: -0.02, torso: 0.2, armLow: 0.05, armWide: 0.85, armAct: 0.8, lead: 0.36, flow: 1.1, pumpT: 1.0, pumpBody: 0.9, extend: 0.9, tube: .drag, airTuck: 0.6, airArms: 0.4),
    ]
    public static func named(_ id: String) -> RidingStyle { all.first { $0.id == id } ?? all[0] }
}
