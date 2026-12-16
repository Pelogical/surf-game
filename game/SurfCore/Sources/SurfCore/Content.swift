// Data files, decoded as-is from the repo's /data folder. Field names match the JSON.
import Foundation

public struct WaveSection: Codable {
    public let type: String
    public let startMm: Int
    public let lengthMm: Int
    public let peelMmps: Int
    public let pace: [[Int]]
    public let barrelMm: Int?
    /// Where the section's best spot is (generated waves carry it; the rules don't read it).
    public let sweetMm: Int?
    /// Wave design (data/wave_design.json): the readable section type (open_wall, performance, aerial, hollow, crumble,
    /// fast, shoulder, closeout, close_soft); `type` stays the rules type it rides as. Nil on older records.
    public var design: String? = nil
    /// Optional hints for the rules owner (1024 = neutral): how much an air launches here, how much a turn bites.
    public var liftQ10: Int? = nil
    public var powerQ10: Int? = nil
}

public struct Wave: Codable {
    public let breakId: String
    public let heightMm: Int
    public let lengthMm: Int
    public let startSurferMm: Int
    public let startFoamMm: Int
    public let sections: [WaveSection]
    /// The generator seed, for generated waves.
    public let seed: Int?
    /// Composed waves (WaveDesign): personality, tier and Newport condition. Nil on older records.
    public var design: WaveDesignTag? = nil

    /// The first section's design type and whether it throws a barrel (the takeoff cutscene throws the lip over the
    /// drop for a hollow first section).
    public var firstSection: (design: String, barrel: Bool)? {
        guard let s = sections.first else { return nil }
        return (s.design ?? s.type, (s.barrelMm ?? 0) > 0)
    }
}

public struct SectionType: Codable {
    public let id: String
    public let barrel: Bool
    public let isFinal: Bool
    /// How much push the section has (1024 = a plain ramp). Rhythm pumping reads it.
    public let powerQ10: Int?
    enum CodingKeys: String, CodingKey { case id, barrel, powerQ10; case isFinal = "final" }
}
struct SectionTypesFile: Codable { let sectionTypes: [SectionType] }

public struct SimData: Codable {
    public struct ScoreFactors: Codable { public let pocketByFoamDistanceMm: [[Int]] }
    public let tickHz: Int
    public let scoreFactors: ScoreFactors
}
struct TrigFile: Codable { let sin: [Int] }

public struct FreeData: Codable {
    public struct Pump: Codable { public let gainMmps, quickTicks, slowQ10, capMmps: Int; public let enabled: Bool }
    /// The barrel (owner decisions 2026-12-05). See the note in data/free.json.
    public struct Tube: Codable {
        public let maxHQ10, sweetHQ10, sweetAtMm, sweetRiseHQ10PerM, sweetMinHQ10, sweetMaxHQ10: Int
        public let bandHalfStartHQ10, bandHalfMinHQ10, bandNarrowMs, hardMarginHQ10, graceMs, driftHQ10PerS, steerQ10, foamBallMm: Int
        public let potMilliPerSecond, graceQ10, paceRelaxQ10, exitDriftMmps, lineDriveMmpsPerHQ10: Int
        public let pullInMm, pullInMmps, pullInMs, pullInDepthQ10, pullInGainQ10: Int
        public let sizeQ10ByWaveMm: [[Int]]
    }
    public struct Surfer: Codable { public let skill, speed, style: Int }
    public struct Stats: Codable { public let pushQ10PerSpeed, pumpQ10PerSpeed, peakFullHPerStyle, lipFallPerStyle, distanceQ10PerSkill: Int }
    public struct Assist: Codable { public let nearMm, farMm, farDecelMmps2PerM, nearAccelMmps2PerM, pumpingFarQ10: Int }
    public struct Loadout: Codable { public let turn: [String] }
    public struct Slot: Codable { public let hQ10, returnTicks, returnTurnRate, returnGainQ10, returnMaxAng, softTopHQ10, softTopLimitHQ10, softTopTurnRate: Int }
    public struct Steer: Codable { public let maxAng, gainQ10: Int }
    public struct Charge: Codable { public let perUnitMmps, wideCap, maxHQ10: Int }
    public struct Flow: Codable {
        public let minSwing, minSteerSwing, minTicks, windowTicks, warmupReversals, linkBonusQ10, maxLinks: Int
        public let gainBySwing: [[Int]]
    }
    /// Touch tuning for the app's one-thumb input; the rules never read it.
    public struct Input: Codable {
        public let rangePt, expoMilli, flickPt, flickTicks, flickAxisMilli, flickCooldownTicks, leftWaitTicks, holdSteer, recentreMilli: Int
        /// The brake (thumb pulled down): dead zone and full-brake travel in points. nil = no brake gesture.
        public let brakeDeadPt: Int?, brakeRangePt: Int?
        /// The brake's dead zone widens by this share of the thumb's sideways travel (a steering arc is not a brake), and
        /// its rest point follows the thumb by this share per tick while inside the dead zone (slow drift is not a brake).
        public let brakeArcMilli: Int?, brakeRecentreMilli: Int?
    }
    public struct Release: Codable { public let holdTicks, returnAboveHQ10: Int }
    public struct AutoAir: Codable { public let minHQ10, minPush, minMmps: Int }
    public struct Combo: Codable { public let bufferTicks, keepTicks: Int }
    public struct Limit: Codable { public let aheadMm: Int }
    /// Wave life (Jack, 2026-12-09): no timers. The wave's power fades over its life and is weak in the trough, and a
    /// board left on its own line sags down the face, so a surfer who stops surfing falls out of the pocket.
    public struct WaveLife: Codable {
        public let powerByProgressQ10: [[Int]]   // wave power by how far the white water has run (Q10 of the wave's length)
        public let pushByFaceHQ10: [[Int]]       // share of the wave's push by height on the face (hQ10): the trough has little
        public let sagAngByWaveMm: [[Int]]       // heading (1024 = full turn) a held or released line eases down to
        public let sagRate: Int                  // angle units per tick the released board eases toward it
        public let stillSteer: Int               // a thumb within this of its touch point is holding still: the line sags
        public let trimDownSinQ10, trimUpSinQ10: Int   // the face share applies to a board trimming between these headings (sin, Q10)
        public let hollowHoldMm: Int             // a barrel section this close ahead of the white water stands the face up: no sag
    }
    /// The riding zone (2026-12-10): where the board cruises relative to the white water, how the wave's push fades on
    /// the shoulder past it, and how pumping past it becomes maneuver energy (the momentum reserve) instead of distance.
    public struct RidingZone: Codable {
        public let leadMmByWaveMm: [[Int]], shoulderPushQ10ByAheadMm: [[Int]], pumpSpeedQ10ByAheadMm: [[Int]]
        public let pumpAheadMm, pumpBankQ10, farFromLeadMm, farDecelMmps2PerM, powerMomQ10: Int
        /// The ride starts at most this far past the lead (the wave file's start is 10 m ahead).
        public let startAheadMm: Int?
        /// A thumb on the screen and the board behind its lead: the drive's catch-up keeps at least this share of the
        /// wave's push even in the trough (a released board still gets the trough's little push and is run down).
        public let catchUpMinQ10: Int?
        /// Ahead of a hollow section (where the older near/far band sets the pace) the far brake starts this far past
        /// the lead instead of at assist.farMm.
        public let hollowFarAheadMm: Int?
        /// A cutback that reaches the white water comes back off it: closer than reboundMm the swing turns into a
        /// reboundTicks swing back down the line, and the white water carries the board (never closer than
        /// reboundFloorMm) until the cutback is over.
        public let reboundMm: Int?, reboundTicks: Int?, reboundFloorMm: Int?
    }
    /// Free movement (Jack 2026-12-11, "Core gameplay redesign: freedom of movement"). Three layers that used to be one
    /// speed: the wave carries the board down the line (carry, toward a lead ahead of the white water), the thumb moves it
    /// across the face (face traversal, travelQ10 x the reference rate, never starved of speed: the board rides at a
    /// cruise speed set by the wave), and speed above cruise (pumping, drops, bottom turns) is extra drive down the line
    /// that fades over excessTauMs. See briefs/free-movement-2026-12-11.md.
    public struct FreeMovement: Codable {
        /// Face traversal rate vs the reference rules' (Q10, 1024 = the reference faceLenQ10).
        public let travelQ10: Int
        public let turnRate, steerGainQ10, steerMaxAng: Int
        /// Cruise speed: peel x cruiseQ10, at least cruiseMinMmps; how fast the wave gives it back; how fast an excess fades.
        public let cruiseQ10, cruiseMinMmps, cruiseRestoreMmps2, excessTauMs: Int
        /// Per metre past the lead, the excess fades this much faster (Q10 added to 1024).
        public let excessFadeQ10PerM: Int
        /// Gravity on board speed (Q10 of gravityFaceMmps2) and the share of it a climb spends.
        public let gravityQ10, climbQ10: Int
        /// The wave's carry: lead ahead of the white water, time constant, clamp round the peel, acceleration cap.
        public let leadMmByWaveMm: [[Int]]
        public let carryTauMs, carryBackMmps, carryAheadMmps, carryAccMmps2: Int
        /// Past lead + shoulderFromMm the carry drops by shoulderMmpsPerM per metre (the shoulder has less to give).
        public let shoulderFromMm, shoulderMmpsPerM: Int
        /// Heading cos (Q10) where the carry starts fading (cutCosHi) and is gone (cutCosLo): a cutback goes back.
        public let cutCosHi, cutCosLo: Int
        /// The carry's weight in a maneuver, and how fast it relaxes and restores (per tick, Q10).
        public let inMoveQ10, relaxRate, restoreRate: Int
        /// Braking: how much of the cruise speed the full brake takes away.
        public let brakeCruiseCutQ10: Int
        /// Soft bottom: below softBottomHQ10 a descent slows to nothing at bottomHQ10 (never dropped onto the flats).
        public let softBottomHQ10, bottomHQ10: Int
        /// A pump stroke's speed share by distance past the lead (the rest is banked as momentum).
        public let pumpSpeedQ10ByAheadMm: [[Int]]
        /// Pumping banks as momentum past lead + bankBeyondMm.
        public let bankBeyondMm: Int
        /// A released board (no thumb for releasedGraceTicks): cruise x releasedCruiseQ10, carry x releasedCarryQ10.
        public let releasedGraceTicks: Int?, releasedCruiseQ10: Int?, releasedCarryQ10: Int?
        /// The barrel under free movement (Jack 2026-12-11): pulled in for you, then a balance against the updraft.
        public let barrel: BarrelBalance?
    }
    /// Easy in, hard to stay: with a thumb down the carry takes the board under a throwing lip from pullInMm past its
    /// mouth (to pullDepthQ10 of the barrel, eased to the sweet line at pullHeightHQ10PerS). Covered, the water
    /// running up the wall lifts the board (updraftHQ10PerS, growing by updraftRampHQ10PerS2 each second to
    /// updraftMaxHQ10PerS, with gusts of +-gustHQ10PerS every gustPeriodMs); the neutral line-holding spring keeps
    /// only trimQ10 of its strength, so the thumb has to hold the board down. Over the roof for graceMs = thrown over.
    public struct BarrelBalance: Codable {
        public let pullInMm, pullDepthQ10, pullHeightHQ10PerS: Int
        public let updraftHQ10PerS, updraftRampHQ10PerS2, updraftMaxHQ10PerS, gustHQ10PerS, gustPeriodMs: Int
        public let trimQ10, graceMs, settleTicks: Int
        /// Entry window (game-2.2.0): the pull-in starts only within entryReachMm of the mouth and entryLineHQ10 of the
        /// barrel's line. Nil = anywhere within pullInMm (game-2.1).
        public var entryReachMm: Int? = nil, entryLineHQ10: Int? = nil
        /// Surges (game-2.3.0, Jack 2026-12-16): "the pull is always going to be towards the top of the wave, but at
        /// varying levels of speed, which should be randomly generated as your character is in the barrel. you will need
        /// to balance trying to move down the wave against the pull and not going too far either direction that you fall".
        /// With surgeMinQ10 set, the gust is replaced by a random strength (surgeMinQ10 ... surgeMaxQ10 of the updraft) drawn
        /// every surgeKnotMs and blended between, seeded by where and when the rider went in, so a replay rides the same
        /// surges; and a line held below the band falls after lowGraceMs. Nil = game-2.2 (steady gust, a low line runs out).
        public var surgeMinQ10: Int? = nil, surgeMaxQ10: Int? = nil, surgeKnotMs: Int? = nil, lowGraceMs: Int? = nil
        /// Tracking (game-2.3.0, Jack 2026-12-16: "for a big wave you should be tracking side to side to fight the
        /// water being sucked out from under you"). Each tick covered, the change in steer (|steer - last steer|)
        /// times trackGainQ10 / Q10 adds to a tracking level (0..Q10) that keeps trackDecayQ10 / Q10 of itself per
        /// tick. The updraft is cut by trackCutQ10 x the tracking level: a working thumb fights part of the lift, a
        /// still thumb none of it. Nil = no tracking (game-2.2).
        public var trackGainQ10: Int? = nil, trackDecayQ10: Int? = nil, trackCutQ10: Int? = nil
    }
    /// Braking (thumb pulled down): the pocket drive's lead shrinks and a stall drag lets the pocket catch up.
    public struct Stall: Codable { public let minLeadMm, softMm, dragMmps2, pushCutQ10, riseRate, fallRate: Int }
    /// The assisted top turn: setup up the face, commit at the right height, reach capped under the lip.
    public struct AssistedTurn: Codable {
        public let apexHQ10, setupMaxTicks, setupMinClimbHQ10, autoFromHQ10, reverseSteer, reverseDecay: Int
        public let powerSpeedLoMmps, powerSpeedHiMmps, powerSpeedQ10, powerSteepQ10, powerReachQ10: Int
    }
    /// Pocket drive (Operation One More Wave 1.5/1.6): forward speed is set by the wave, not by the player. Each tick the
    /// board's speed eases toward the along-line speed that holds it `lead` ahead of the white water at this peel speed.
    public struct PocketDrive: Codable {
        public let leadMmByWaveMm: [[Int]]       // comfortable distance ahead of the white water, by wave height
        public let tauMs: Int                    // how long the drive takes to close a gap (larger = softer, no leash feel)
        public let backMmps, aheadMmps: Int      // the target along-line speed stays within peel-back .. peel+ahead
        public let gainQ10, maxAccMmps2, maxDecMmps2: Int
        public let inMoveQ10: Int                // assistance weight during a maneuver or the return after it
        public let cutbackCos: Int               // heading cos (Q10) below which the board is turning back: no drive
        public let relaxRate, restoreRate: Int   // per tick, how fast assistance lets go and comes back (Q10)
        public let passiveTubeSteer: Int          // covered without steering beyond this: the barrel spits you out (0 = off)
        public let passiveTubeDriveMmps: Int     // how much faster than the peel the spit carries the board
        public let tubePaceRelaxQ10: Int
        public let unchosenBeforeTicks: Int      // covered this soon after the hand-off from the takeoff: not chosen either
        public let pumpAheadMm: Int?             // pumping may run this far past the lead before the drive slows it
        public let farFromLeadMm: Int?          // past lead + this, a brake that grows with the distance (any move)
        public let farDecelMmps2PerM: Int?
        public let brakeFull: Int?               // 1: slowing back into the pocket isn't scaled by trough share and power
        public let launchMmpsPerSpeed: Int?      // Stoke: launch speed off the takeoff gains this per Speed point above 1
        public let unchosenEntryAng: Int         // covered while heading further off the line than this (1024 = turn): spat out (0 = off)         // the board follows the barrel's pace this fast (tube.paceRelaxQ10 without the drive)
    }
    public struct Air: Codable {
        public let minHQ10, flickFromHQ10, flickWaitTicks, minAng, vzQ10, minVzMmps, gravityMmps2, landSpeedQ10: Int
        public let tierVzBonusMmps, spins, baseMilli: [Int]
        public let names: [String]
        public let scoreByLaunchH: [[Int]]
    }
    public struct Extend: Codable { public let target, decideQ10, driveAng: Int; public let ticks, regather, boost: [Int]; public let bonusQ10: Int; public let names: [String] }
    public struct Trick: Codable {
        public let code: Int
        public let ticks: [Int]
        public let target, dir: Int
        public let regather, boost: [Int]?              // carve and cutback; a top turn takes these from its animation
        public let driveAng: Int?                       // set when the drive should come round to this heading
        public let relative: Bool
        public let speedKeepQ10, baseMilli: [Int]
        public let names: [String]
        public let peakScored, tight: Bool
        public let extend: Extend?
    }
    public struct Animation: Codable {
        public let id, name: String
        public let durationMs, regatherMs, boostMmps, distanceMm, reachMm, apexQ10, minWaveHeightMm, baseMilli, speedKeepQ10: Int
    }
    public struct Animations: Codable { public let turn: [Animation]; public let endDropQ10, boostMs, takeoverSteer, driveTurnRate, keepLineWithin: Int }
    /// Rhythm pumping (FreeOptions.rhythmPump). See the note in data/free.json "rhythm" and Rhythm.swift.
    public struct Rhythm: Codable {
        public let minSteerSwing, maxSteerSwing, minHalfTicks, maxHalfTicks, tolQ10, holdTolQ10, tolQ10PerSkill, warmupHalves, missesToStop: Int
        public let exitHalfQ10, exitMinTicks, periodFollowQ10, phaseLockQ10, fadeInPerTick, fadeOutPerTick, warmupWeightQ10: Int
        public let strokeMmps, warmupPayQ10, releaseQ10, q10PerSkill, resumeHalves, resumeTicks: Int
        public let railBySwing, cadenceByHalfTicks, faceByHQ10, powerByFoamDistanceMm, powerBySectionQ10, powerByWaveMm, gainBySpeedQ10: [[Int]]
        /// Speed scrubbed per second while frantic spam is live, and the speed it stops at (optional keys).
        public let franticScrubPerS, scrubFloorMmps: Int?
        /// Smallest thumb sweep that counts as a pump stroke (smaller ones are steering); detection still turns on minSteerSwing.
        public let minPumpSwing: Int?
    }
    /// The momentum reserve (FreeOptions.rhythmPump). See the note in data/free.json "momentum" and Rhythm.swift.
    public struct Momentum: Codable {
        public let startQ10, releaseQ10, perStrokeQ10, avgTicks, bandMmps, fromSpeedPerS, lossPerS, decayPerS, retainTicks, pumpRetainTicks: Int
        public let gainByMomQ10, speedByMomQ10: [[Int]]
        public let landGain: [Int]
        public let trickCost, sustainPerS, keepQ10, driveQ10, carryLeadMmps: Int
        public let stallMmps, stallLoss, flatsLoss, foamNearMm, foamLoss, franticLoss, dragLossPerS: Int
        /// Share of the stall/flats loss when the thumb is relaxed (optional; Q10).
        public let relaxedLossQ10: Int?
        /// A thumb within this of its touch point counts as relaxed for the losses above (optional).
        public let stillSteer: Int?
        public let bankBeyondMm: Int?            // with the pocket drive on: further than this past its lead, pump speed banks as momentum
        public let chargeQ10, tubeExitGain, tubeFallLoss: Int
    }
    public struct Floater: Codable { public let code, enterHQ10, minPush, minAng, minMmps, dwellTicks, rideTicks, dropTicks, riseTicks, rideHQ10, dropAng, dragQ10, endSteer, baseMilli: Int }

    public let rulesVersion: String
    /// The shipping rule set (every game option on: rhythm pumping, wave life, pocket drive). Bump when default play
    /// changes, so recordings and TestFlight feedback can be traced to it. rulesVersion stays the reference rules'.
    public let gameRulesVersion: String?
    public let faceLenQ10, startMmps, vCapMmps, turnRate, centerRate, centerWithin, gravityFaceMmps2, climbGravityQ10, climbDragQ10: Int
    public let pushByFoamDistanceMm: [[Int]]
    public let dragK, flatsDragQ10, flatsTurnBack, handDragQ10: Int
    public let pump: Pump
    public let lipFallQ10, carryFadeMmpsPerTick: Int
    public let tierSpeedMmps: [Int]
    public let rearmBelowHQ10, unarmedQ10, repeatQ10: Int
    public let tube: Tube
    public let scoreByPeakH: [[Int]]
    public let foamGraceMm, cutbackMinHQ10: Int
    public let surfer: Surfer
    public let stats: Stats
    public let assist: Assist
    public let loadout: Loadout
    public let slot: Slot
    public let steer: Steer
    public let charge: Charge
    public let flow: Flow
    public let input: Input
    public let release: Release
    public let autoAir: AutoAir
    public let combo: Combo
    public let limit: Limit
    public let waveLife: WaveLife?
    public let pocketDrive: PocketDrive?
    public let floater: Floater
    public let air: Air
    /// Founder playtest 2026-12-10: deliberate braking and the assisted top turn (game rules only).
    public let stall: Stall?
    public let ridingZone: RidingZone?
    public let freeMovement: FreeMovement?
    /// The assisted barrel (Jack 2026-12-10, data/free.json `barrelAssist`).
    public struct BarrelAssist: Codable {
        public let trimGainQ10, trimMaxHQ10PerS, steerFull, bandHalfStartHQ10, bandHalfMinHQ10, graceMs, settleTicks: Int
        public let pullInDepthQ10, exitDriftMmps, brakeMmps, lineOutMmpsPerHQ10, lineInMmpsPerHQ10, deepMarginMm, deepSoftMm, deepOverMm: Int
        public let roofSteer, roofEaseHQ10PerS, takeoffTicks: Int
    }
    public let barrelAssist: BarrelAssist?
    public let assistedTurn: AssistedTurn?
    public let tricks: [String: Trick]
    public let animations: Animations
    /// Optional so data without them still loads; FreeSim falls back to the flow block.
    public let rhythm: Rhythm?
    public let momentum: Momentum?
}

public struct SurfContent {
    public let sim: SimData
    public let sectionTypes: [SectionType]
    public internal(set) var free: FreeData
    public let trig: [Int]

    /// Loads sim.json, section_types.json, free.json and trig_q10.json from a folder.
    public init(dataDir: URL) throws {
        let dec = JSONDecoder()
        func load<T: Decodable>(_ name: String, _ t: T.Type) throws -> T {
            try dec.decode(T.self, from: Data(contentsOf: dataDir.appendingPathComponent(name)))
        }
        sim = try load("sim.json", SimData.self)
        sectionTypes = try load("section_types.json", SectionTypesFile.self).sectionTypes
        free = try load("free.json", FreeData.self)
        trig = try load("trig_q10.json", TrigFile.self).sin
    }

    public static func loadWave(_ url: URL) throws -> Wave {
        try JSONDecoder().decode(Wave.self, from: Data(contentsOf: url))
    }
}
