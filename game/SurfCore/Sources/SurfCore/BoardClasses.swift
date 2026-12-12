// Board classes (data/board_classes.json): how a shortboard, fish, midlength, longboard and gun ride and paddle.
// A class is a set of multipliers applied to the free-carve rules (data/free.json) and the takeoff rules
// (data/wave_catching.json) before a ride starts, so FreeSim itself has no board-specific code.
// Shortboard is all 1024 and reproduces the base tuning exactly. Contract: tests/fixtures/boards/
// (recorded by tools/boards/make-fixtures.mjs, whose transform mirrors this file).
import Foundation

public struct BoardClass: Codable, Equatable {
    public struct Ride: Codable, Equatable {
        /// Board turn rate and steering gain: how quickly it answers the thumb.
        public let turnQ10, steerQ10: Int
        /// Less drag: holds speed through flat spots and across the flats.
        public let glideQ10: Int
        public let topSpeedQ10: Int
        /// Speed taken from the wave's push.
        public let driveQ10: Int
        /// What each pump pays.
        public let pumpQ10: Int
        /// Turn and trick distance: bigger is a wider, more drawn-out arc.
        public let radiusQ10: Int
        /// Rail hold: speed kept through a turn and the drive out of it.
        public let railQ10: Int
        /// Pop off the lip.
        public let airQ10: Int
        /// Added to free.json lipFallQ10: how far toward the lip you can push before going over.
        public let stabilityHQ10: Int
        /// The board's natural pump cadence: scales rhythm.cadenceByHalfTicks along its length (bigger = a slower,
        /// longer stroke suits it). Optional; 1024 when absent.
        public let pumpCadenceQ10: Int?
    }
    public struct Paddle: Codable, Equatable { public let strokeQ10, vmaxQ10, pickupQ10, lateQ10: Int }
    public let id: String
    public let name: String
    public let ride: Ride
    /// Q10 on drive by wave height in mm: where the board is at home.
    public let fitByWaveMm: [[Int]]
    public let paddle: Paddle
}

public struct BoardClasses: Codable {
    public let version: Int
    public let classes: [BoardClass]
    public static func load(_ url: URL) throws -> BoardClasses {
        try JSONDecoder().decode(BoardClasses.self, from: Data(contentsOf: url))
    }
    public subscript(id: String) -> BoardClass? { classes.first { $0.id == id } }
}

public enum BoardError: Error { case malformed(String) }

@inline(__always) func q10(_ x: Int, _ m: Int) -> Int { rdiv(x * m, Q10) }

private func num(_ v: Any?) throws -> Int {
    guard let n = v as? NSNumber else { throw BoardError.malformed("expected a number") }
    return n.intValue
}

/// Round-trips a Codable value through a JSON object so the transform can be written against the data's field names.
private func edit<T: Codable>(_ value: T, _ body: (inout [String: Any]) throws -> Void) throws -> T {
    var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    try body(&obj)
    return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: obj))
}

private func scaleKeys(_ v: Any?, _ f: (Int) -> Int) throws -> [[Int]] {
    guard let keys = v as? [[Any]] else { throw BoardError.malformed("expected keyframes") }
    return try keys.map { [try num($0[0]), f(try num($0[1]))] }
}

extension FreeData {
    /// These rules as ridden on board class `b`, on a wave whose face is `waveHeightMm` tall.
    public func riding(_ b: BoardClass, waveHeightMm: Int) throws -> FreeData {
        let r = b.ride, fit = keysAt(b.fitByWaveMm, waveHeightMm)
        return try edit(self) { F in
            F["turnRate"] = max(1, q10(try num(F["turnRate"]), r.turnQ10))
            var steer = F["steer"] as! [String: Any]
            steer["gainQ10"] = q10(try num(steer["gainQ10"]), r.steerQ10); F["steer"] = steer
            F["dragK"] = max(1, rdiv(try num(F["dragK"]) * Q10, r.glideQ10))
            F["vCapMmps"] = q10(try num(F["vCapMmps"]), r.topSpeedQ10)
            F["pushByFoamDistanceMm"] = try scaleKeys(F["pushByFoamDistanceMm"]) { q10(q10($0, r.driveQ10), fit) }
            var flow = F["flow"] as! [String: Any]
            flow["gainBySwing"] = try scaleKeys(flow["gainBySwing"]) { q10($0, r.pumpQ10) }; F["flow"] = flow
            if var rh = F["rhythm"] as? [String: Any] {
                // rhythm pumping: what a stroke pays, and the cadence the board likes
                rh["strokeMmps"] = q10(try num(rh["strokeMmps"]), r.pumpQ10)
                let cad = r.pumpCadenceQ10 ?? Q10
                guard let keys = rh["cadenceByHalfTicks"] as? [[Any]] else { throw BoardError.malformed("expected keyframes") }
                rh["cadenceByHalfTicks"] = try keys.map { [q10(try num($0[0]), cad), try num($0[1])] }
                rh["maxHalfTicks"] = q10(try num(rh["maxHalfTicks"]), max(Q10, cad))
                F["rhythm"] = rh
            }
            var anims = F["animations"] as! [String: Any]
            anims["turn"] = try (anims["turn"] as! [[String: Any]]).map { a0 in
                var a = a0
                a["distanceMm"] = q10(try num(a["distanceMm"]), r.radiusQ10)
                a["reachMm"] = q10(try num(a["reachMm"]), r.radiusQ10)
                // rail hold scales the speed a turn loses, not the speed it keeps
                a["speedKeepQ10"] = min(Q10, Q10 - q10(Q10 - (try num(a["speedKeepQ10"])), 2 * Q10 - r.railQ10))
                a["boostMmps"] = q10(try num(a["boostMmps"]), r.railQ10)
                return a
            }
            F["animations"] = anims
            var air = F["air"] as! [String: Any]
            air["vzQ10"] = q10(try num(air["vzQ10"]), r.airQ10); F["air"] = air
            F["lipFallQ10"] = (try num(F["lipFallQ10"])) + r.stabilityHQ10
            // Free movement (2026-12-11): the board's handling on the open face. turn/steer = how quickly and how far it
            // turns, travel = how fast it crosses the face (a long rail is slower to swing), drive x fit = how quickly the
            // wave brings it up to cruise, glide = how long speed above cruise lasts, top speed = how far ahead it can run.
            if var fm = F["freeMovement"] as? [String: Any] {
                fm["turnRate"] = max(1, q10(try num(fm["turnRate"]), r.turnQ10))
                fm["steerGainQ10"] = q10(try num(fm["steerGainQ10"]), r.steerQ10)
                fm["travelQ10"] = q10(try num(fm["travelQ10"]), (Q10 + r.turnQ10) / 2)
                fm["cruiseRestoreMmps2"] = q10(q10(try num(fm["cruiseRestoreMmps2"]), r.driveQ10), fit)
                fm["excessTauMs"] = q10(try num(fm["excessTauMs"]), r.glideQ10)
                fm["carryAheadMmps"] = q10(try num(fm["carryAheadMmps"]), r.topSpeedQ10)
                F["freeMovement"] = fm
            }
            // Wave life: glide holds a trim line, and a board out of its size range holds it worse.
            if var life = F["waveLife"] as? [String: Any] {
                life["sagAngByWaveMm"] = try scaleKeys(life["sagAngByWaveMm"]) { rdiv(rdiv($0 * Q10, r.glideQ10) * Q10, max(1, fit)) }
                F["waveLife"] = life
            }
        }
    }
}

extension WaveCatchConfig {
    /// Paddling and takeoff on board class `b`: stroke power, paddle speed, how early the wave picks it up, and
    /// how much time it gives you to stand on a steep wave.
    public func riding(_ b: BoardClass) throws -> WaveCatchConfig {
        let p = b.paddle
        return try edit(self) { C in
            var pd = C["paddle"] as! [String: Any], ct = C["catch"] as! [String: Any]
            pd["strokeGainPermille"] = q10(try num(pd["strokeGainPermille"]), p.strokeQ10)
            pd["vmaxPermille"] = q10(try num(pd["vmaxPermille"]), p.vmaxQ10)
            ct["pickupPermille"] = q10(try num(ct["pickupPermille"]), p.pickupQ10)
            ct["lateMs"] = q10(try num(ct["lateMs"]), p.lateQ10)
            C["paddle"] = pd; C["catch"] = ct
        }
    }
}

extension SurfContent {
    /// The same content with the free-carve rules as ridden on board class `b` for this wave.
    public func riding(_ b: BoardClass, wave: Wave) throws -> SurfContent {
        var c = self
        c.free = try free.riding(b, waveHeightMm: wave.heightMm)
        return c
    }
}
