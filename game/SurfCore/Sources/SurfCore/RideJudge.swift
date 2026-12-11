// The ride judge: watches the rules tick by tick, names every move after the trick library (data/trick_library.json),
// and scores the wave 0 to 10 from data/trick_scoring.json. FreeSim's own points (st.score) stay as they are (the
// golden fixtures lock them); this is the score the player sees, contests judge and progression pays.
import Foundation

public struct JudgeData: Codable {
    public struct Move: Codable { public let x10: Int; public let family: String }
    public struct Tube: Codable { public let baseX10, perSecondX10, capX10, spitMinTicks, spitX10, stallSpeedMmps: Int; public let depthPermilleByQ10: [[Int]]?; public let spitMinDepthQ10: Int? }
    public struct Rules: Codable {
        public let carve360Turn, carve360WindowTicks, alleyOopLaunchAng, reverseLaunchAng, grabAirHQ10: Int
        public let foamReboundMm, longFloaterTicks, foamClimbMm: Int
        public let bottomTurnTiers: [String]
        public let trimAng, trimFaceLo, trimFaceHi, trimPocketMm: Int
        public let crossStepTicks, cheaterTicks, cheaterPocketMm, hangFiveTicks, hangTenTicks: Int
        public let handDragTicks, soulArchTicks, soulArchAfterMoveTicks: Int
        /// With the pocket drive the board trims at its lead without the player: trim moves then need the board held
        /// closer to the curl than that (Operation One More Wave 1.17: assistance itself is not rewarded).
        public let trimPocketAssistedMm: Int?
        /// Drawn carves (assisted rules): rail turns the player steers up and down the face without a flick. A climb of
        /// at least minSwingQ10 to topQ10 or higher, steered at least minSteer both ways (into the turn and back out of it), inside windowTicks, scores `tiers`
        /// by speed once the board has come back down turnBackQ10; the turn at the bottom scores a bottom turn.
        public struct DrawnCarve: Codable { public let minSwingQ10, topQ10, turnBackQ10, minSteer, windowTicks: Int; public let tiers: [String] }
        public let drawnCarve: DrawnCarve?
    }
    public struct WaveRules: Codable {
        public let weightsPermille: [Int]
        public let repeatPermille, sameFamilyPermille, unsetPermille: Int
        public let pocketPermilleByFoamMm: [[Int]]
        public let linkTicks, linkBonusPermille, linkMax: Int
        public let sizePermillePerMetre, sizeRefMm: Int
        public let sizeClampPermille: [Int]
        public let fallPermille, capX10: Int
    }
    public let version: Int
    public let names: [String: String]
    public let moves: [String: Move]
    public let tube: Tube
    public let rules: Rules
    public let wave: WaveRules

    public static func load(_ url: URL) throws -> JudgeData { try JSONDecoder().decode(JudgeData.self, from: Data(contentsOf: url)) }
}

/// One judged move.
public struct JudgedMove: Equatable {
    /// Trick library id.
    public let id: String
    public let tick: Int
    /// What it is worth on its own (x1000 of a 0-10 point), after pocket, setup and repeats.
    public let valueMilli: Int
    /// What it added to the wave score when it landed.
    public let addedMilli: Int
}

public final class RideJudge {
    public let data: JudgeData
    public let longboard: Bool
    public let backside: Bool
    let heightMm: Int
    let trimPocketMm: Int
    public private(set) var moves: [JudgedMove] = []
    /// The wave score so far, x1000 (10.000 = a perfect 10).
    public private(set) var scoreMilli = 0
    public private(set) var fell = false
    private var values: [Int] = []      // milli, per move that counts
    private var counts: [String: Int] = [:]
    private var lastFamily = ""
    private var lastMoveTick = -100_000
    private var links = 0
    private var setUp = true            // a bottom turn (or the drop) since the last scored move
    private var wasArmed = 1
    private var lastArmedTick = -100_000   // the last bottom turn the rules re-armed on
    private var angHistory: [(tick: Int, ang: Int)] = []
    private var lastAng: Int?
    private var turned = 0              // signed heading change since riding on the face, for the 360
    private var carved360At = -100_000
    private var air: (ang0: Int, hQ10: Int, tier: Int)?
    private var trimTicks = 0, trimPaid = 0
    private var dragTicks = 0, dragPaid = false
    private var straightTicks = 0
    private var floaterTicks = 0
    private var tubeMinV = Int.max
    let assisted: Bool
    // Drawn carves: the swing being tracked (dir 0 none, 1 climbing, -1 dropping), its extreme, where it started.
    private var swingDir = 0, swingExt = 0, swingFrom = 0, swingTick = 0, swingSteerLo = 0, swingSteerHi = 0

    /// Speed tiers as the rules count them (FreeData.tierSpeedMmps).
    let tierSpeeds: [Int]

    public init(data: JudgeData, wave: Wave, boardClass: String = "shortboard", backside: Bool = false, lateDrop: Double = 0,
                tierSpeeds: [Int] = [0, 8600, 11100], assisted: Bool = false) {
        self.tierSpeeds = tierSpeeds
        self.assisted = assisted
        trimPocketMm = assisted ? (data.rules.trimPocketAssistedMm ?? data.rules.trimPocketMm) : data.rules.trimPocketMm
        self.data = data; longboard = boardClass == "longboard"; self.backside = backside; heightMm = wave.heightMm
        if lateDrop >= 0.6 { add("late_drop", tick: 0, pocket: false) }
    }

    public var names: [String] { moves.map(\.id) }

    /// What a barrel of this many ticks is worth on the 0-10 scale (x1000), before the spit bonus: the number the
    /// barrel counter shows while the rider is in the tube.
    public func tubePreviewMilli(ticks: Int) -> Int {
        let T = data.tube
        return min(T.capX10, T.baseX10 + T.perSecondX10 * ticks / 60) * 100
    }

    private func pocketPermille(_ st: FreeState) -> Int { keysAt(data.wave.pocketPermilleByFoamMm, unitsToMm(st.s - st.foam)) }
    private var sizePermille: Int {
        let w = data.wave
        return clampi(1000 + w.sizePermillePerMetre * (heightMm - w.sizeRefMm) / 1000, w.sizeClampPermille[0], w.sizeClampPermille[1])
    }

    /// Adds a move worth its table value (or `x10`), scaled for the pocket, setup, repeats and family.
    /// `drawn`: a carve read off the board's line, not a commanded move. It is worth its own value (with repeats) but
    /// neither links with, sets up, nor breaks the family run of the moves the player commands.
    private func add(_ id: String, tick: Int, x10: Int? = nil, pocket: Bool = true, st: FreeState? = nil, counts asMove: Bool = true, drawn: Bool = false) {
        guard let m = data.moves[id] else { return }
        var v = (x10 ?? m.x10) * 100   // milli
        if pocket, let st { v = v * pocketPermille(st) / 1000 }
        if drawn {
            for _ in 0..<(counts[id] ?? 0) { v = v * data.wave.repeatPermille / 1000 }
            counts[id, default: 0] += 1
        } else if asMove && m.x10 > 0 {
            if !setUp && m.family != "bottom_turn" && m.family != "tube" { v = v * data.wave.unsetPermille / 1000 }
            for _ in 0..<(counts[id] ?? 0) { v = v * data.wave.repeatPermille / 1000 }
            if m.family == lastFamily && m.family != "tube" { v = v * data.wave.sameFamilyPermille / 1000 }
            if tick - lastMoveTick <= data.wave.linkTicks { links = min(data.wave.linkMax, links + 1) } else { links = 0 }
            counts[id, default: 0] += 1
            lastFamily = m.family
            lastMoveTick = tick
            setUp = m.family == "bottom_turn"
        }
        let before = scoreMilli
        if v > 0 { values.append(v) }
        rescore()
        moves.append(JudgedMove(id: id, tick: tick, valueMilli: v, addedMilli: scoreMilli - before))
    }

    private func rescore() {
        let w = data.wave
        let sorted = values.sorted(by: >)
        var sum = 0
        for (i, v) in sorted.enumerated() { sum += v * (i < w.weightsPermille.count ? w.weightsPermille[i] : w.weightsPermille.last!) / 1000 }
        sum = sum * (1000 + links * w.linkBonusPermille) / 1000
        sum = sum * sizePermille / 1000
        if fell { sum = sum * w.fallPermille / 1000 }
        scoreMilli = min(w.capX10 * 100, sum)
    }

    /// Once per rules tick, after `sim.step`, with that step's events.
    public func observe(_ st: FreeState, _ events: [FreeEvent]) {
        let R = data.rules
        let face = clampi(st.hF / 64, 0, 1024)   // 0 at the trough, 1024 at the lip
        for e in events {
            switch e.type {
            case "trick_scored":
                guard var id = data.names[e.name] else { continue }
                if data.moves[id]?.family == "cutback" && unitsToMm(st.s - st.foam) <= R.foamReboundMm { id = "foam_rebound" }
                if id == "floater" {
                    if unitsToMm(st.s - st.foam) <= R.foamClimbMm { id = "foam_climb" } else if floaterTicks >= R.longFloaterTicks { id = "long_floater" }
                }
                if e.tick - carved360At < 30 && data.moves[id]?.family == "carve" { continue }   // already paid as the 360
                add(id, tick: e.tick, st: st)
            case "trick_started" where e.name == "floater":
                floaterTicks = e.values["ticks"] ?? 0
            case "air_started":
                air = (st.airAng0, e.values["hQ10"] ?? 0, e.tier)
            case "air_landed":
                guard let a = air else { continue }
                air = nil
                let spins = e.values["spins"] ?? 0
                let launch = normAng(a.ang0)
                let id: String
                if spins > 0 {
                    id = abs(launch) >= R.alleyOopLaunchAng ? "alley_oop" : abs(launch) >= R.reverseLaunchAng ? "air_reverse" : "full_rotation"
                } else {
                    id = a.tier >= 1 && a.hQ10 >= R.grabAirHQ10 ? "grab_air" : "straight_air"
                }
                add(id, tick: e.tick, x10: a.tier == 0 && spins == 0 ? (data.moves[id]!.x10 * 2 / 3) : nil, st: st)
            case "tube_entered":
                tubeMinV = st.v
            case "tube_exited" where (e.values["passive"] ?? 0) != 0:
                tubeMinV = Int.max                       // spat out of a barrel nobody steered in: not a maneuver
            case "tube_exited":
                let ticks = e.values["ticks"] ?? 0
                let T = data.tube
                let id = ticks >= T.spitMinTicks && (e.values["depthQ10"] ?? Q10) >= (T.spitMinDepthQ10 ?? 0) ? "deep_tube_spit" : backside ? "rail_grab" : tubeMinV <= T.stallSpeedMmps ? "tube_stall" : "tube_crouch"
                // Depth counts: the barrel's value scales with how deep the rider sat on average (assisted barrel).
                let depth = e.values["depthQ10"].flatMap { d in T.depthPermilleByQ10.map { keysAt($0, d) } } ?? 1000
                var x10 = min(T.capX10, (T.baseX10 + T.perSecondX10 * ticks / 60) * depth / 1000)
                if id == "deep_tube_spit" { x10 = min(T.capX10 + T.spitX10, x10 + T.spitX10) }
                add(id, tick: e.tick, x10: x10, pocket: false, st: st)
                tubeMinV = Int.max
            case "fell", "tube_fall":
                if !fell { fell = true; rescore() }
            case "wave_finished":
                if st.outcome == 1 && !fell { add("kick_out", tick: e.tick, pocket: false, counts: false); if scoreMilli >= 6000 { add("claim", tick: e.tick, pocket: false, counts: false) } }
                if st.outcome == 3 && !fell { add("straighten_out", tick: e.tick, pocket: false, counts: false) }
            default: break
            }
        }
        if st.inTube != 0 { tubeMinV = min(tubeMinV, st.v) }

        // Bottom turns: the rules re-arm after one; its weight follows the speed carried out of it.
        if st.armed == 1 && wasArmed == 0 {
            let tiers = R.bottomTurnTiers
            let tier = min(tiers.count - 1, max(0, tierIndex(st.v)))
            add(tiers[tier], tick: st.tick, st: st)
            lastArmedTick = st.tick
        }
        wasArmed = st.armed

        // Drawn carves: a rail turn steered up the face and back down without a flick (assisted rules).
        if assisted, let C = R.drawnCarve {
            if st.mode == .ride && st.inTube == 0 {
                if swingDir == 0 { swingDir = 1; swingExt = face; swingFrom = face; swingTick = st.tick; swingSteerLo = 0; swingSteerHi = 0 }
                // The window and the steer count from when the board leaves where the swing began: time spent trimming
                // there first does not cost the carve that follows.
                if abs(face - swingFrom) < C.turnBackQ10 { swingTick = st.tick; swingSteerLo = 0; swingSteerHi = 0 }
                swingSteerLo = min(swingSteerLo, st.steerNow); swingSteerHi = max(swingSteerHi, st.steerNow)
                if (face - swingExt) * swingDir > 0 { swingExt = face }
                else if (swingExt - face) * swingDir >= C.turnBackQ10 {
                    let drawn = (swingExt - swingFrom) * swingDir >= C.minSwingQ10 && swingSteerLo <= -C.minSteer && swingSteerHi >= C.minSteer && st.tick - swingTick <= C.windowTicks
                    let tier = max(0, tierIndex(st.v))
                    if drawn && swingDir == 1 && swingExt >= C.topQ10 && !C.tiers.isEmpty { add(C.tiers[min(C.tiers.count - 1, tier)], tick: st.tick, st: st, drawn: true) }
                    if drawn && swingDir == -1 && lastArmedTick < swingTick { add(R.bottomTurnTiers[min(R.bottomTurnTiers.count - 1, tier)], tick: st.tick, st: st, drawn: true) }
                    swingFrom = swingExt; swingDir = -swingDir; swingExt = face; swingTick = st.tick; swingSteerLo = min(0, st.steerNow); swingSteerHi = max(0, st.steerNow)
                }
            } else { swingDir = 0 }
        }

        // A 360 carve: a full turn of heading on the face (not in the air) inside the window.
        if st.mode == .ride || st.mode == .move {
            if let a = lastAng { turned += normAng(st.ang - a) }
            angHistory.append((st.tick, turned))
            while let f = angHistory.first, st.tick - f.tick > R.carve360WindowTicks { angHistory.removeFirst() }
            if let lo = angHistory.map(\.ang).min(), let hi = angHistory.map(\.ang).max(), hi - lo >= R.carve360Turn,
               st.tick - carved360At > R.carve360WindowTicks {
                carved360At = st.tick
                angHistory.removeAll()
                add("carve_360", tick: st.tick, st: st)
            }
            lastAng = st.ang
        } else { lastAng = nil; angHistory.removeAll() }

        // Trim: heading down the line, mid-to-upper face, in the pocket, no move. Longboards walk to the nose.
        let trimming = st.mode == .ride && st.inTube == 0 && abs(normAng(st.ang)) <= R.trimAng && face >= R.trimFaceLo &&
            face <= R.trimFaceHi && unitsToMm(st.s - st.foam) <= trimPocketMm
        if trimming { trimTicks += 1 } else { trimTicks = 0; trimPaid = 0 }
        if longboard && trimming {
            let close = unitsToMm(st.s - st.foam) <= R.cheaterPocketMm
            if trimPaid == 0 && trimTicks >= R.crossStepTicks { trimPaid = 1; add("cross_step", tick: st.tick, st: st) }
            if trimPaid == 1 && close && trimTicks >= R.cheaterTicks { trimPaid = 2; add("cheater_five", tick: st.tick, st: st) }
            if trimPaid <= 2 && trimTicks >= R.hangFiveTicks && !close { trimPaid = 3; add("hang_five", tick: st.tick, st: st) }
            if trimPaid == 3 && trimTicks >= R.hangTenTicks { trimPaid = 4; add("hang_ten", tick: st.tick, st: st) }
        }
        // Style: a soul arch trimming out of a move; a hand drag on the face (second finger).
        if !longboard && trimming && trimTicks == R.soulArchTicks && lastFamily != "style" && st.tick - lastMoveTick <= R.soulArchAfterMoveTicks + R.soulArchTicks {
            add("soul_arch", tick: st.tick, st: st)
        }
        if st.dragging != 0 { dragTicks += 1 } else { dragTicks = 0; dragPaid = false }
        if dragTicks >= R.handDragTicks && !dragPaid { dragPaid = true; add("hand_drag", tick: st.tick, st: st) }
    }

    private func tierIndex(_ v: Int) -> Int { var t = 0; for (i, s) in tierSpeeds.enumerated() where v >= s { t = i }; return t }
}

public extension JudgedMove {
    func family(in data: JudgeData) -> String { data.moves[id]?.family ?? "" }
}
