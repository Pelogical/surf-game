// Free-carve rules. A line-for-line port of prototype/sim/free.js (plus the wave/foam helpers it
// borrows from sim.js). Integer-only, 60 ticks a second. tests/fixtures/free/*.json are the contract:
// replaying their inputs must reproduce every per-tick checksum.
//
// heading `ang`: 1024 units per circle, 0 = straight down the line, +256 = straight up the face.

public enum Mode: Int { case ride = 0, move = 1, air = 2, tube = 3, done = 4 }

public let freeOutcomes = ["riding", "completed", "closeout", "foam", "fall_lip", "fall_tube"]

/// One tick of player input.
/// steer: -127...127, nil when the lean scheme is used. steer < 0 heads up the face, > 0 heads down.
/// swipe: 0 none, 1 air, 2 right trick (top turn / cutback), 4 left trick (carve).
/// thumb: 1 while a finger is down. Pumping, the release hold and smooth airs need it.
public struct FreeInput {
    public var lean = 0
    public var steer: Int? = nil
    public var tap = 0
    public var swipe = 0
    public var drag = 0
    public var hold = 0
    public var thumb = 0
    /// brake: 0...127, the thumb pulled down toward the bottom of the screen (stall: let the pocket catch up).
    public var brake = 0
    public init(lean: Int = 0, steer: Int? = nil, tap: Int = 0, swipe: Int = 0, drag: Int = 0, hold: Int = 0, thumb: Int = 0, brake: Int = 0) {
        self.lean = lean; self.steer = steer; self.tap = tap; self.swipe = swipe; self.drag = drag; self.hold = hold; self.thumb = thumb
        self.brake = brake
    }
}

public struct FreeEvent {
    public var type: String
    public var tick: Int
    public var name = ""
    public var tier = -1
    public var pointsMilli: Int? = nil
    public var text = ""
    public var values: [String: Int] = [:]

    public init(type: String, tick: Int, name: String = "", tier: Int = -1, pointsMilli: Int? = nil, text: String = "", values: [String: Int] = [:]) {
        self.type = type; self.tick = tick; self.name = name; self.tier = tier; self.pointsMilli = pointsMilli; self.text = text; self.values = values
    }
}

public struct SurferStats {
    public var skill: Int, speed: Int, style: Int
    public init(skill: Int, speed: Int, style: Int) { self.skill = skill; self.speed = speed; self.style = style }
}

public struct FreeOptions {
    public var surfer: SurferStats? = nil
    public var turnLoadout: [String]? = nil
    /// Rhythm pumping and the momentum reserve (Rhythm.swift, data/free.json "rhythm" and "momentum"). Off replays the
    /// older flow pumping exactly, which is what the JavaScript-recorded goldens in tests/fixtures/free were made with.
    public var rhythmPump = true
    /// Wave life (data/free.json `waveLife`): the wave's power fades and a released board's line sags. On in the game;
    /// off for the JavaScript golden fixtures and capture tapes, which were recorded from the reference rules.
    public var waveLife = true
    /// Pocket drive (data/free.json `pocketDrive`): the wave carries the board down the line at a pocket-relative speed,
    /// replacing the near/far assist. Only with wave life on, so the golden fixtures keep the reference rules.
    public var pocketDrive = true
    /// Assistance strength, Q10 (1024 normal). Higher gives a longer lead, a stronger catch-up and a slower sag for a
    /// released thumb: for a player's first wave.
    public var assistQ10 = 1024
    /// Launch speed off the takeoff (mm/s); nil = data/free.json startMmps. For the takeoff and Stoke.
    public var startMmps: Int? = nil
    /// Founder playtest 2026-12-10: the assisted top turn (data/free.json `assistedTurn`). Off = build 5's manual turns,
    /// for A/B on the phone (launch arg `-assistedTurns NO`). Game rules only (pocket drive on).
    public var assistedTurns = true
    /// Deliberate braking: the thumb pulled down stalls and lets the pocket catch up (data/free.json `stall`).
    public var stall = true
    /// The riding zone (data/free.json `ridingZone`): a closer neutral position, a shoulder whose push fades, pumping
    /// that banks maneuver energy past the zone. Off = the 6.5-9 m lead of build 5 (launch arg `-ridingZone NO`).
    public var ridingZone = true
    /// The assisted barrel (data/free.json `barrelAssist`): a neutral thumb holds the line, the brake goes deeper, a
    /// low line runs for the exit, and only the roof and the foam ball end the ride. Off = the band rules of build 5
    /// (launch arg `-assistedBarrel NO`).
    public var assistedBarrel = true
    /// Free movement (data/free.json `freeMovement`, Jack 2026-12-11): the wave carries the board down the line, the
    /// thumb moves it across the face at travelQ10 x the reference rate, speed above cruise is extra drive. Off = the
    /// pocket drive and riding zone of build 7 (launch arg `-freeMovement NO`).
    public var freeMovement = true
    /// Experiments only: overrides freeMovement.travelQ10 (1024 = the reference face traversal rate).
    public var faceTravelQ10: Int? = nil
    /// 2026-12-14: the swipe picks bottom turn, power carve, cutback or lip attack from height and heading.
    /// Off keeps the pre-refinement mapping. Default off so golden fixtures and existing tests stay put; the app turns it on.
    public var contextManeuvers = false
    /// A held drag after a low-face swipe lengthens the carve (capped). A quick release stays a bottom turn.
    public var sustainedTurn = false
    /// While airborne, a horizontal drag past a dead band biases visual spin. Launch and landing are unchanged.
    public var airRotate = false
    /// In the barrel, drag toward the curl deepens and drag away releases the exit. No new gesture.
    public var barrelDrag = false
    public init(surfer: SurferStats? = nil, turnLoadout: [String]? = nil, rhythmPump: Bool = true, waveLife: Bool = true,
                pocketDrive: Bool = true, assistQ10: Int = 1024, startMmps: Int? = nil, assistedTurns: Bool = true, stall: Bool = true, ridingZone: Bool = true, assistedBarrel: Bool = true, freeMovement: Bool = true, faceTravelQ10: Int? = nil, contextManeuvers: Bool = false, sustainedTurn: Bool = false, airRotate: Bool = false, barrelDrag: Bool = false) {
        self.surfer = surfer; self.turnLoadout = turnLoadout; self.rhythmPump = rhythmPump; self.waveLife = waveLife
        self.pocketDrive = pocketDrive; self.assistQ10 = assistQ10; self.startMmps = startMmps
        self.assistedTurns = assistedTurns; self.stall = stall; self.ridingZone = ridingZone; self.assistedBarrel = assistedBarrel
        self.freeMovement = freeMovement; self.faceTravelQ10 = faceTravelQ10
        self.contextManeuvers = contextManeuvers; self.sustainedTurn = sustainedTurn; self.airRotate = airRotate; self.barrelDrag = barrelDrag
    }
}

public enum FreeSimError: Error { case unknownSectionType(String), unknownAnimation(String) }

public struct FreeState {
    public init() {}
    public var tick = 0, s = 0, hF = 36000, h = 562, z = 0, vz = 0, rot = 0, ang = 0, v = 0
    public var foam = 0, fSec = 0, peelMmps = 0
    public var mode = Mode.ride
    public var outcome = 0, lastTap = -1000
    public var trT = 0, trDur = 0, trFrom = 0, trTier = 0, ret = 0, trKind = 0, trExt = 0
    public var trAnim = "", trName = ""
    public var trS0 = 0, trH0 = 0, trReach = 0, trDist = 0, trApexT = 0, trBase = 0, trTo = 0, trPeak = 0
    public var airAng1 = 0, airLipQ = 1024, dragging = 0, airVs = 0, airRotRate = 0, airAng0 = 0, airTicks = 0, airT = 0
    public var carry = 0, armed = 1, lastTrick = -1, inTube = 0, tubeAcc = 0, score = 0, nTricks = 0, nPumps = 0
    public var tubeT = 0, tubeGrace = 0, tubeSide = 0, tubeSpent = 0
    public var flowSide = 0, flowN = 0, flowT = 0
    public var flowDir = 0, flowExt = 0, flowFrom = 0, flowLo = 0, flowHi = 0
    public var relT = 0, low = 0, bufSwipe = 0, bufT = 0, airWait = 0
    public var dA = 0, dH = 0, trSwing = 0, trM0 = 0, trM0H = 0, trBoost = 0, driveT = 0, driveV = 0, driveTurn = 0, driveAng = 0
    public var floatT = 0, floatDwell = 0, floatReady = 1
    public var speedQ = 0
    public var assistW = 1024   // pocket drive weight now (Q10): relaxed in maneuvers, cutbacks and the barrel
    public var thumbNow = 0, tubeDepthAcc = 0, tubeLenPrev = 0, tubeClosing = 0
    public var steerNow = 0, dragNow = 0, tubeActive = 0, tubeUnchosen = 0   // this tick's thumb; steered since entering the barrel
    /// Barrel tracking (BarrelBalance.trackGainQ10): side-to-side work while covered, Q10, and the last tick's steer.
    public var tubeTrack = 0, tubePrevSteer = 0
    // Rhythm pumping (Rhythm.swift). pOn: pumping recognised. pCount: linked half strokes. pDir: the thumb's current
    // direction (+1 steering further down the face). pExtS/pExtT: furthest steer this half and its tick; pPrevExtS/T the
    // last extreme. pHalfQ4: running half-stroke length in 1/16 ticks. pAngLo/Hi: heading range this half (rail).
    // pPhase: animation phase, 65536 a cycle, 0 = top of the pump, 32768 = bottom. pW: animation weight 0..1024.
    // pDrive: speed still to be released (mm/s). pLastT: ticks since the last extreme was recognised.
    public var pOn = 0, pCount = 0, pMiss = 0, pDir = 0, pExtS = 0, pExtT = 0, pPrevExtS = 0, pPrevExtT = 0, pHalfQ4 = 0
    public var pAngLo = 0, pAngHi = 0, pPhase = 0, pW = 0, pDrive = 0, pLastT = 0, pStrokes = 0, pFrantic = 0, pQ = 0
    // Momentum reserve 0..65536 (mom), gains waiting to be released (momPend), retention hold ticks (momRetain), the
    // board speed averaged (vAvg), and which edge-triggered mistakes are armed (momArm bits: 1 stall, 2 flats, 4 foam).
    public var mom = 0, momPend = 0, momRetain = 0, vAvg = 0, momArm = 7
    /// Ticks since pumping last turned off (picking the rhythm back up after a turn needs fewer strokes).
    public var pSince = 100_000
    /// Braking (Q10 0..1024): follows the thumb pulled down (FreeInput.brake).
    public var brakeW = 0
    /// Assisted top turn. setupT > 0: the turn is set up (still climbing, compressing) and commits at setupH (hF).
    /// revLo: the thumb's recent most-up steer (a quick reversal from it is a top-turn intent without a flick).
    /// trPower: how powerful the committed turn is (Q10, presentation only); trAssist: 1 assisted, 2 from a reversal.
    public var setupT = 0, setupH = 0, revLo = 0, trPower = 0, trAssist = 0, upT = 0
    /// Low-face trick (1) and how many extra swing ticks a held drag has added. Not part of the checksum.
    public var trLow = 0, trExtra = 0
    /// Free movement: the wave's carry down the line now (mm/s) and the cruise speed it holds the board at.
    public var carryV = 0, cruiseV = 0, carryPeel = 0
}

struct Section {
    let start: Int, len: Int, end: Int, peelMmps: Int
    let pace: [[Int]]
    let barrel: Int
    let isFinal: Bool
    var power = Q10
}

struct Anim {
    let data: FreeData.Animation
    let ticks: Int, regTicks: Int
    let allowed: Bool
}

struct TrickDef {
    let key: String
    let t: FreeData.Trick
}

public final class FreeSim {
    public let F: FreeData
    public let wave: Wave
    public let hz: Int
    public let waveEnd: Int
    public let faceLen: Int
    /// The reference face length (build 7's): the barrel keeps its own rules, so inside it the face is crossed at this rate.
    let faceLenRef: Int
    /// Ticks the thumb has been off the screen while riding (free movement's released board).
    var releasedT = 0
    /// The barrel balance's pull-in has this barrel (set inside the entry window, kept until the barrel is spent or gone).
    var balLatched = false
    public let surfer: SurferStats
    public internal(set) var st = FreeState()

    let trig: [Int]
    let sections: [Section]
    let pocket: [[Int]]
    let tricks: [Int: TrickDef]
    let anims: [Anim]                 // in data order
    let animIndex: [String: Int]
    let loadoutTurn: [String]
    let distQ: Int, pushQ: Int, pumpQ: Int, lipFall: Int
    /// Rhythm pumping and the momentum reserve are on (FreeOptions.rhythmPump and the data has both blocks).
    public let rhythmOn: Bool
    let techQ: Int, tolBonus: Int
    let peak: [[Int]]
    /// The barrel's sweet spot for this wave, its pot size factor, and its timers in ticks.
    public let tubeSweet: Int
    public let tubeSizeQ: Int, tubeNarrowTicks: Int, tubeGraceTicks: Int, tubeDriftF: Int, tubePullTicks: Int
    /// Wave life (nil = the reference rules): the line a board sags to on this wave, and the data.
    let life: FreeData.WaveLife?
    let drive: FreeData.PocketDrive?
    let driveLead: Int, assistQ: Int
    /// Founder playtest 2026-12-10 (game rules only): braking and the assisted top turn; nil = off.
    public let stallData: FreeData.Stall?
    public let barrelAssist: FreeData.BarrelAssist?
    public let zone: FreeData.RidingZone?
    /// Free movement (nil = off): carry, face traversal and drive as separate layers.
    public let fm: FreeData.FreeMovement?
    public let assistData: FreeData.AssistedTurn?
    let contextOn: Bool, sustainedOn: Bool, airRotateOn: Bool, barrelDragOn: Bool
    /// The pocket drive carries this ride (judges stop paying for plain trim).
    public var pocketDriveOn: Bool { drive != nil }
    /// Which rule set this ride plays: the shipping game rules when every game option is on, otherwise the reference
    /// rules version with the options that are off.
    public var rulesStamp: String {
        if rhythmOn && life != nil && drive != nil, let g = F.gameRulesVersion {
            let refine = (contextOn ? " +ctx" : "") + (sustainedOn ? " +hold" : "") + (airRotateOn ? " +airR" : "") + (barrelDragOn ? " +bDrag" : "")
            return g + (assistData == nil && F.assistedTurn != nil ? " -assist" : "") + (stallData == nil && F.stall != nil ? " -stall" : "") + (zone == nil && F.ridingZone != nil ? " -zone" : "") + (barrelAssist == nil && F.barrelAssist != nil ? " -barrel" : "") + (fm == nil && F.freeMovement != nil ? " -free" : "") + (fm != nil && travelOverride != nil ? " x\(travelOverride!)" : "") + refine
        }
        return F.rulesVersion + (rhythmOn ? "" : " -rhythm") + (life != nil ? "" : " -life") + (drive != nil ? "" : " -drive")
    }
    public let sagAng: Int
    let travelOverride: Int?

    public init(content: SurfContent, wave: Wave, options: FreeOptions = FreeOptions()) throws {
        let F = content.free
        self.F = F; self.wave = wave; self.trig = content.trig
        hz = content.sim.tickHz
        pocket = content.sim.scoreFactors.pocketByFoamDistanceMm
        var typeById: [String: SectionType] = [:]
        for t in content.sectionTypes { typeById[t.id] = t }
        var secs: [Section] = []
        for sec in wave.sections {
            guard let t = typeById[sec.type] else { throw FreeSimError.unknownSectionType(sec.type) }
            secs.append(Section(start: mmToUnits(sec.startMm), len: mmToUnits(sec.lengthMm), end: mmToUnits(sec.startMm + sec.lengthMm),
                                peelMmps: sec.peelMmps, pace: sec.pace, barrel: t.barrel ? mmToUnits(sec.barrelMm ?? 0) : 0, isFinal: t.isFinal,
                                power: t.powerQ10 ?? Q10))
        }
        sections = secs
        waveEnd = mmToUnits(wave.lengthMm)
        let fmOn = options.waveLife && options.pocketDrive && options.freeMovement ? F.freeMovement : nil
        fm = fmOn
        travelOverride = fmOn != nil ? options.faceTravelQ10 : nil
        // Free movement: the face is crossed travelQ10 x faster (the reference face is five wave heights long; the drawn
        // face is about one and a quarter).
        let travel = fmOn.map { options.faceTravelQ10 ?? $0.travelQ10 } ?? Q10
        faceLen = mmToUnits(idiv(idiv(wave.heightMm * F.faceLenQ10, Q10) * Q10, max(256, travel)))
        faceLenRef = mmToUnits(idiv(wave.heightMm * F.faceLenQ10, Q10))

        var tr: [Int: TrickDef] = [:]
        for (key, t) in F.tricks { tr[t.code] = TrickDef(key: key, t: t) }
        tricks = tr

        let o = options.surfer ?? SurferStats(skill: F.surfer.skill, speed: F.surfer.speed, style: F.surfer.style)
        let su = SurferStats(skill: clampi(o.skill, 1, 10), speed: clampi(o.speed, 1, 10), style: clampi(o.style, 1, 10))
        surfer = su
        let X = F.stats
        var pk = F.scoreByPeakH
        pk[2][0] = clampi(pk[2][0] + (su.style - 5) * X.peakFullHPerStyle, pk[1][0] + 10, pk[3][0] - 10)
        peak = pk
        distQ = Q10 + (su.skill - 5) * X.distanceQ10PerSkill
        pushQ = Q10 + (su.speed - 5) * X.pushQ10PerSpeed
        pumpQ = Q10 + (su.speed - 5) * X.pumpQ10PerSpeed
        lipFall = F.lipFallQ10 + (su.style - 5) * X.lipFallPerStyle
        rhythmOn = options.rhythmPump && F.rhythm != nil && F.momentum != nil
        techQ = Q10 + (su.skill - 5) * (F.rhythm?.q10PerSkill ?? 0)
        tolBonus = (su.skill - 5) * (F.rhythm?.tolQ10PerSkill ?? 0)

        var list: [Anim] = [], idx: [String: Int] = [:]
        for a in F.animations.turn {
            idx[a.id] = list.count
            list.append(Anim(data: a, ticks: max(6, rdiv(a.durationMs * content.sim.tickHz, 1000)), regTicks: rdiv(a.regatherMs * content.sim.tickHz, 1000), allowed: wave.heightMm >= a.minWaveHeightMm))
        }
        anims = list; animIndex = idx
        let lo = Array((options.turnLoadout ?? F.loadout.turn).prefix(F.tierSpeedMmps.count))
        for id in lo where idx[id] == nil { throw FreeSimError.unknownAnimation(id) }
        loadoutTurn = lo

        let T = F.tube
        tubeSweet = clampi(T.sweetHQ10 + idiv((wave.heightMm - T.sweetAtMm) * T.sweetRiseHQ10PerM, 1000), T.sweetMinHQ10, T.sweetMaxHQ10)
        tubeSizeQ = keysAt(T.sizeQ10ByWaveMm, wave.heightMm)
        tubeNarrowTicks = max(1, rdiv(T.bandNarrowMs * hz, 1000))
        tubeGraceTicks = max(1, rdiv(T.graceMs * hz, 1000))
        tubeDriftF = idiv(T.driftHQ10PerS * 64, hz)
        tubePullTicks = rdiv(T.pullInMs * hz, 1000)

        life = options.waveLife ? F.waveLife : nil
        drive = options.waveLife && options.pocketDrive ? F.pocketDrive : nil
        let aq = max(256, options.assistQ10)
        assistQ = aq
        let zn = drive != nil && options.ridingZone ? F.ridingZone : nil
        zone = zn
        driveLead = drive.map { idiv(keysAt(fmOn?.leadMmByWaveMm ?? zn?.leadMmByWaveMm ?? $0.leadMmByWaveMm, wave.heightMm) * aq, Q10) } ?? 0
        sagAng = life.map { idiv(keysAt($0.sagAngByWaveMm, wave.heightMm) * Q10, aq) } ?? 0
        stallData = drive != nil && options.stall ? F.stall : nil
        barrelAssist = drive != nil && options.assistedBarrel ? F.barrelAssist : nil
        assistData = drive != nil && options.assistedTurns ? F.assistedTurn : nil
        contextOn = options.contextManeuvers; sustainedOn = options.sustainedTurn
        airRotateOn = options.airRotate; barrelDragOn = options.barrelDrag

        st.s = mmToUnits(wave.startSurferMm)
        st.foam = mmToUnits(wave.startFoamMm)
        // Riding zone: the ride begins near where it will cruise, so the first second is not spent braking back to it.
        if let Z = zone, let ahead = Z.startAheadMm { st.s = min(st.s, st.foam + mmToUnits(driveLead + ahead)) }
        st.peelMmps = wave.sections[0].peelMmps
        // Stoke: a faster launch off the takeoff for a surfer with more Speed (only with the game's drive, and only for a
        // real surfer, so the reference rules and stat-less tests keep data/free.json startMmps).
        let launch = F.startMmps + (options.surfer != nil ? (su.speed - 1) * (drive?.launchMmpsPerSpeed ?? 0) : 0)
        st.v = options.startMmps ?? launch
        st.carry = st.v
        if let M = fmOn { st.carryV = st.peelMmps; st.cruiseV = max(M.cruiseMinMmps, idiv(st.peelMmps * M.cruiseQ10, Q10)) }
        if rhythmOn, let M = F.momentum { st.mom = M.startQ10 * 64; st.vAvg = st.v }
    }

    // MARK: - Read-outs

    public var outcome: String { freeOutcomes[st.outcome] }
    /// Wave life: a hollow section close ahead stands the face up, and in the barrel the pocket holds you: no sag.
    var faceStands: Bool {
        guard let L = life else { return false }
        if st.inTube != 0 { return true }
        return hollowAhead().map { $0.distance < mmToUnits(L.hollowHoldMm) } ?? false
    }
    /// A barrel section within hollowHoldMm ahead of the white water (not counting being in the barrel).
    var hollowNear: Bool {
        guard let L = life else { return false }
        return hollowAhead().map { $0.distance < mmToUnits(L.hollowHoldMm) } ?? false
    }
    /// Wave life: the share of the wave's push a board gets at this height. Low in the trough while trimming; a board
    /// dropping down the face or driving up it is carving and takes the full push.
    func trimShare(_ sn: Int) -> Int {
        guard let L = life, sn >= -L.trimDownSinQ10, sn <= L.trimUpSinQ10 else { return Q10 }
        return keysAt(L.pushByFaceHQ10, idiv(st.hF, 64))
    }
    /// The wave's power now (Q10): fades as the white water runs down the line. Q10 without wave life.
    public var wavePower: Int { life.map { keysAt($0.powerByProgressQ10, clampi(idiv(st.foam * Q10, max(1, waveEnd)), 0, Q10)) } ?? Q10 }
    public var tier: Int { tierFor(st.carry) }

    public func checksum() -> UInt32 {
        var h = hashInit()
        for v in [st.tick, st.s, st.hF, st.z, st.vz, st.rot, st.ang, st.v, st.carry, st.ret, st.foam, st.mode.rawValue, st.outcome, st.score, st.nTricks, st.nPumps, st.tubeAcc, st.tubeT, st.tubeGrace, st.tubeSide, st.tubeSpent, st.flowSide, st.flowN, st.flowT, st.flowDir, st.flowExt, st.flowFrom, st.flowLo, st.flowHi, st.relT, st.low, st.bufSwipe, st.bufT, st.airWait, st.dA, st.dH, st.trSwing, st.driveT, st.driveTurn, st.driveAng, st.floatT, st.floatDwell, st.floatReady] {
            h = hashInt(h, v)
        }
        if rhythmOn {
            for v in [st.pOn, st.pCount, st.pMiss, st.pDir, st.pExtS, st.pExtT, st.pPrevExtS, st.pPrevExtT, st.pHalfQ4, st.pAngLo, st.pAngHi,
                      st.pPhase, st.pW, st.pDrive, st.pLastT, st.pStrokes, st.pFrantic, st.mom, st.momPend, st.momRetain, st.vAvg, st.momArm, st.pSince] {
                h = hashInt(h, v)
            }
        }
        return h
    }

    public func tierFor(_ v: Int) -> Int {
        var t = 0
        for i in 0..<F.tierSpeedMmps.count where v >= F.tierSpeedMmps[i] { t = i }
        return t
    }

    /// The barrel balance rules (free movement + assisted barrel only).
    var bal: FreeData.BarrelBalance? { barrelAssist != nil ? fm?.barrel : nil }
    /// A throwing barrel the carry is taking the rider into (thumb down, within reach of its mouth).
    func balPull(_ B: FreeData.BarrelBalance) -> Int? {
        let barrel = barrelLen(st.foam, st.fSec)
        guard barrel > 0, st.tubeSpent == 0, st.thumbNow != 0, st.mode == .ride, st.inTube == 0 else { return nil }
        let bm = unitsToMm(barrel), gap = unitsToMm(st.s - st.foam)
        guard gap > 0, gap < bm + B.pullInMm else { return nil }
        // Entry window (Jack 2026-12-12: a barrel can be missed by outrunning it, falling behind it or a wrong line): the
        // carry only finishes a pull-in the rider has set up, close to the mouth and near the barrel's line. Once it has
        // them it keeps them (the line is eased toward the sweet spot on the way).
        if let reach = B.entryReachMm, !balLatched {
            guard gap < bm + reach else { return nil }
            if let line = B.entryLineHQ10, abs(idiv(st.hF, 64) - tubeSweet) > line { return nil }
        }
        return max(F.tube.foamBallMm + 600, bm - idiv(bm * B.pullDepthQ10, Q10))
    }
    /// The carry is taking the rider under a throwing lip this tick (read-only, for the camera).
    public var barrelPullingIn: Bool { bal.flatMap { balPull($0) } != nil }
    /// The updraft this tick (hF units): ramps in over the settle, grows with time covered, gusts.
    func balUpdraftF(_ B: FreeData.BarrelBalance) -> Int {
        let t = st.tubeT
        var up = min(B.updraftMaxHQ10PerS, B.updraftHQ10PerS + idiv(B.updraftRampHQ10PerS2 * t, hz))
        if B.surgeMinQ10 != nil {
            up = idiv(up * balSurgeQ10(B), Q10)
        } else {
            let per = max(4, rdiv(B.gustPeriodMs * hz, 1000)), ph = (t + tubeSweet * 7) % per
            let tri = ph * 2 < per ? idiv(ph * 4 * Q10, per) - Q10 : 3 * Q10 - idiv(ph * 4 * Q10, per)   // -Q10..Q10
            up += idiv(B.gustHQ10PerS * tri, Q10)
        }
        up = idiv(up * min(t, max(1, B.settleTicks)), max(1, B.settleTicks))
        return idiv(up * 64, hz)
    }

    /// How hard the water is running up the wall this tick, as a share of the updraft (Q10): a new random strength every
    /// surgeKnotMs, eased between. Seeded by the tick the rider went in and the barrel's line, so it is the same on replay.
    func balSurgeQ10(_ B: FreeData.BarrelBalance) -> Int {
        let lo = B.surgeMinQ10 ?? Q10, hi = max(lo, B.surgeMaxQ10 ?? lo)
        let per = max(2, rdiv((B.surgeKnotMs ?? 500) * hz, 1000))
        let t = max(0, st.tubeT), k = t / per, seed = hashInt(hashInt(hashInit(), st.tick - st.tubeT), tubeSweet)
        func level(_ i: Int) -> Int { lo + Int(hashInt(seed, i) % UInt32(hi - lo + 1)) }
        let a = level(k), b = level(k + 1), s = idiv((t % per) * Q10, per)
        let ease = idiv(idiv(s * s, Q10) * (3 * Q10 - 2 * s), Q10)          // smoothstep, no corners in the pull
        return a + idiv((b - a) * ease, Q10)
    }
    /// The water's run up the wall now (Q10 of the plain updraft; Q10 when the barrel has no surges or the rider is not
    /// covered). Read-only, for the renderer: the faster it runs, the faster the wall is drawn rushing up.
    public var barrelSurgeQ10: Int {
        guard st.inTube != 0, let B = bal, B.surgeMinQ10 != nil else { return Q10 }
        return balSurgeQ10(B)
    }

    /// Length of the covered barrel ahead of the foam, in units.
    public var barrelLength: Int { barrelLen(st.foam, st.fSec) }

    // MARK: - The wave ahead (read-only; barrel anticipation, Jack 2026-12-12)
    // The wave is laid out before the ride: every barrel section's place, length and throw are in the record. These read
    // it for the renderer, the camera and the barrel phases; nothing here feeds the rules.

    /// A barrel section of this wave: where it is down the line (mm), the most it throws over (mm) and its peel speed.
    public struct BarrelZone: Equatable { public let index, startMm, endMm, barrelMm, peelMmps: Int }
    public var barrelZones: [BarrelZone] {
        sections.enumerated().filter { $0.element.barrel > 0 }.map {
            BarrelZone(index: $0.offset, startMm: unitsToMm($0.element.start), endMm: unitsToMm($0.element.end),
                       barrelMm: unitsToMm($0.element.barrel), peelMmps: $0.element.peelMmps)
        }
    }
    /// The covered length (units) ahead of white water standing at `foam` (units): the rules' own barrelLen there.
    public func cover(atFoam foam: Int) -> Int { barrelLen(foam, sectionAt(foam, st.fSec)) }
    /// Where the white water will be `ticks` from now (units), following the sections' peel and pace exactly as the rules
    /// advance it.
    public func foamAfter(_ ticks: Int, from foam0: Int? = nil) -> Int {
        var f = foam0 ?? st.foam, i = st.fSec
        for _ in 0..<max(0, ticks) {
            i = sectionAt(f, i)
            let sec = sections[i], p = clampi(idiv((f - sec.start) * Q10, sec.len), 0, Q10)
            f += idiv(idiv(sec.peelMmps * keysAt(sec.pace, p), Q10) * UNIT, 1000 * hz)
        }
        return f
    }

    /// The safe band round the sweet spot after `ticks` covered: widest at the pull-in, narrowing to a floor.
    public func tubeBandHalf(_ ticks: Int) -> Int {
        let T = F.tube
        if let B = barrelAssist {
            return B.bandHalfStartHQ10 - idiv((B.bandHalfStartHQ10 - B.bandHalfMinHQ10) * min(ticks, tubeNarrowTicks), tubeNarrowTicks)
        }
        return T.bandHalfStartHQ10 - idiv((T.bandHalfStartHQ10 - T.bandHalfMinHQ10) * min(ticks, tubeNarrowTicks), tubeNarrowTicks)
    }

    /// The barrel as the rules see it this tick, for the camera, the renderer and audio (read-only; nothing here
    /// feeds back into the rules). Heights are face heights in HQ10 (0 trough, 1024 lip), distances in mm.
    public struct TubeView {
        /// Covered by the lip this tick; `chosen` false = carried with a lifted thumb (unscored).
        public let covered: Bool, chosen: Bool
        /// The covered length ahead of the white water, and how fast it is shrinking (mm/s, positive = closing).
        public let barrelMm: Int, closingMmps: Int
        /// The rider: distance behind the mouth (0 at the exit), the same as a share of the barrel (Q10), distance
        /// ahead of the foam ball (0 = the fall), and height on the face.
        public let depthMm: Int, depthQ10: Int, toFoamBallMm: Int, lineHQ10: Int
        /// The line the wave holds a neutral thumb on, the roof (above it the grace runs), the height that is an
        /// instant fall, and the bottom of the scored band (below it the rider only runs out; never a fall when the
        /// assisted barrel is on).
        public let sweetHQ10: Int, roofHQ10: Int, hardRoofHQ10: Int, floorHQ10: Int
        /// 0 safe, rising to 1024 as the roof's grace runs out. 1024 at the mouth, 0 at 1.5 m or more inside.
        public let dangerQ10: Int, exitQ10: Int
    }
    public var tubeView: TubeView {
        let T = F.tube, barrel = barrelLen(st.foam, st.fSec)
        let half = tubeBandHalf(st.tubeT), hi = tubeSweet + half
        let depth = unitsToMm(st.foam + barrel - st.s)
        let graceTicks = barrelAssist.map { max(1, rdiv((bal?.graceMs ?? $0.graceMs) * hz, 1000)) } ?? tubeGraceTicks
        return TubeView(covered: st.inTube != 0, chosen: st.inTube != 0 && st.tubeActive != 0 && st.tubeUnchosen == 0,
                        barrelMm: unitsToMm(barrel), closingMmps: unitsToMm(st.tubeClosing),
                        depthMm: depth, depthQ10: barrel > 0 ? clampi(idiv((st.foam + barrel - st.s) * Q10, barrel), 0, Q10) : 0,
                        toFoamBallMm: unitsToMm(st.s - st.foam) - T.foamBallMm, lineHQ10: idiv(st.hF, 64),
                        sweetHQ10: tubeSweet, roofHQ10: hi, hardRoofHQ10: min(T.maxHQ10, hi + T.hardMarginHQ10), floorHQ10: tubeSweet - half,
                        dangerQ10: st.inTube != 0 && (st.tubeSide > 0 || (st.tubeSide < 0 && bal?.lowGraceMs != nil))
                            ? clampi(Q10 - idiv(st.tubeGrace * Q10, st.tubeSide < 0 ? max(1, rdiv((bal?.lowGraceMs ?? 0) * hz, 1000)) : graceTicks), 0, Q10) : 0,
                        exitQ10: st.inTube != 0 ? clampi(Q10 - idiv(depth * Q10, 1500), 0, Q10) : 0)
    }

    /// The pot so far, in milli-points: banked on a clean exit, lost on a fall.
    public var tubePot: Int { idiv(st.tubeAcc, hz) }

    /// The section ahead of the foam that will throw a barrel, and how far ahead its start is (units); nil if none.
    /// Drawing only (the tell): the rules never read it.
    public func hollowAhead() -> (index: Int, distance: Int, peelMmps: Int)? {
        var i = st.fSec
        while i < sections.count {
            if sections[i].barrel > 0 && sections[i].end > st.foam { return (i, max(0, sections[i].start - st.foam), sections[i].peelMmps) }
            i += 1
        }
        return nil
    }

    // MARK: - Helpers

    @inline(__always) func sinQ(_ a: Int) -> Int { trig[((a % 1024) + 1024) % 1024] }
    @inline(__always) func cosQ(_ a: Int) -> Int { sinQ(a + 256) }
    @inline(__always) func perTick(_ mmps: Int) -> Int { idiv(mmps * UNIT, 1000 * hz) }
    func anim(_ id: String) -> Anim { anims[animIndex[id]!] }

    func sectionAt(_ pos: Int, _ hint: Int) -> Int {
        var i = clampi(hint, 0, sections.count - 1)
        while i > 0 && pos < sections[i].start { i -= 1 }
        while i < sections.count - 1 && pos >= sections[i].end { i += 1 }
        return i
    }

    func barrelLen(_ foam: Int, _ fSec: Int) -> Int {
        let sec = sections[fSec]
        if sec.barrel == 0 || foam < sec.start || foam >= sec.end { return 0 }
        let p = idiv((foam - sec.start) * Q10, sec.len)
        var ramp = Q10
        if p < 150 { ramp = smoothQ(idiv(p * Q10, 150)) }
        else if p > 800 { ramp = smoothQ(idiv((Q10 - p) * Q10, 224)) }
        return idiv(sec.barrel * ramp, Q10)
    }

    func advanceFoam() {
        st.fSec = sectionAt(st.foam, st.fSec)
        let sec = sections[st.fSec]
        let p = clampi(idiv((st.foam - sec.start) * Q10, sec.len), 0, Q10)
        st.peelMmps = idiv(sec.peelMmps * keysAt(sec.pace, p), Q10)
        st.foam += idiv(st.peelMmps * UNIT, 1000 * hz)
    }

    func finish(_ ev: inout [FreeEvent], _ outcome: Int) {
        st.mode = .done; st.outcome = outcome
        ev.append(FreeEvent(type: "wave_finished", tick: st.tick, text: freeOutcomes[outcome], values: ["scoreMilli": st.score]))
    }

    func award(_ ev: inout [FreeEvent], _ kind: Int, _ tier: Int, _ base: Int, _ name: String) {
        var pts = base
        pts = idiv(pts * keysAt(pocket, unitsToMm(st.s - st.foam)), Q10)
        if st.armed == 0 { pts = idiv(pts * F.unarmedQ10, Q10) }          // no bottom turn since the last trick
        if st.lastTrick == kind * 10 + tier { pts = idiv(pts * F.repeatQ10, Q10) }
        st.lastTrick = kind * 10 + tier; st.armed = 0; st.score += pts; st.nTricks += 1
        if rhythmOn { momentumLanded(tier) }
        ev.append(FreeEvent(type: "trick_scored", tick: st.tick, name: name, tier: tier, pointsMilli: pts))
    }

    /// Equivalent of absolute heading `target` reached from `from` going in `dir` (-1 clockwise, +1 counter-clockwise).
    func reach(_ from: Int, _ target: Int, _ dir: Int) -> Int {
        var t = from + normAng(target - from)
        if dir < 0 && t > from { t -= 1024 }
        if dir > 0 && t < from { t += 1024 }
        return t
    }

    // travelQ scales displacement only: a pivoting board covers less ground than its speed suggests.
    func physics(_ leanIn: Int, _ drag: Int, _ travelQ: Int, _ climbQ: Int, _ steer: Int?, _ keepHeading: Bool = false) {
        // Free movement stops at the barrel's mouth: inside, the barrel overhaul's rules (pace, pull-in, roof band, foam
        // ball) run exactly as built, on the reference face.
        let fm = st.inTube != 0 ? nil : self.fm
        var lean = leanIn
        let a = normAng(st.ang), SL = F.slot, ang0 = st.ang
        if keepHeading {
            // thumb just lifted: the board keeps its line (the soft top edge below still applies)
        } else if let steer = steer, steer != 0 || st.ret == 0 {
            // One-thumb steering: the thumb's offset picks a heading; the board turns toward it at its turn rate.
            // A thumb held still (not pumping) sags its line (wave life alone); with the pocket drive a resting thumb is never punished.
            let sag = drive == nil && abs(steer) <= (life?.stillSteer ?? -1) && !faceStands && st.pOn == 0 ? sagAng : 0
            // Free movement: a wider reach and a quicker, still progressive, turn toward it.
            let maxA = fm?.steerMaxAng ?? F.steer.maxAng, gain = fm?.steerGainQ10 ?? F.steer.gainQ10, rate = fm?.turnRate ?? F.turnRate
            let d = normAng(idiv(-steer * maxA, 127) - sag - st.ang)
            var stepA = clampi(idiv(d * gain, Q10), -rate, rate)
            if stepA == 0 && d != 0 { stepA = d > 0 ? 1 : -1 }
            st.ang += stepA
            if steer != 0 { st.ret = 0 }
            lean = steer < -40 ? -1 : 0
        } else if lean != 0 {
            st.ang -= lean * F.turnRate; st.ret = 0
        } else if st.ret > 0 {
            // After a trick the board is steered back to the slot line; any lean hands control straight back.
            st.ret -= 1
            let want = clampi(idiv((SL.hQ10 - idiv(st.hF, 64)) * SL.returnGainQ10, Q10), -SL.returnMaxAng, SL.returnMaxAng)
            let d = normAng(want - st.ang)
            st.ang += clampi(d, -SL.returnTurnRate, SL.returnTurnRate)
        } else if life != nil && !faceStands {
            // Released, the nose eases down to the sag line instead of holding level: the board drifts down the face.
            let d = normAng(a + sagAng)
            if d > 0 && d <= F.centerWithin { st.ang -= min(max(F.centerRate, life!.sagRate), d) }
            else if d < 0 && d >= -F.centerWithin { st.ang += min(life!.sagRate, -d) }
        } else if a > 0 && a <= F.centerWithin {
            st.ang -= min(F.centerRate, a)
        } else if a < 0 && a >= -F.centerWithin {
            st.ang += min(F.centerRate, -a)
        }
        // Soft top edge: riding freely you are steered back under the lip rather than dropped over it.
        if lean != -1 && idiv(st.hF, 64) > SL.softTopHQ10 && normAng(st.ang) > 0 && normAng(st.ang) < 400 {
            st.ang -= min(SL.softTopTurnRate, normAng(st.ang))
        }
        let onFace = st.hF >= 0
        if !onFace {
            let b = normAng(st.ang)
            if b < 0 { st.ang += b > -256 ? F.flatsTurnBack : -F.flatsTurnBack }   // the flats curve you back toward the wave
        }
        let sn = sinQ(st.ang), cs = cosQ(st.ang)
        var dv = 0
        // Bottom-turn charge: carving from pointing down toward pointing up, low on the face, builds speed.
        let turned = st.ang - ang0, C = F.charge
        if onFace && turned > 0 && idiv(st.hF, 64) < C.maxHQ10 && normAng(st.ang) > -256 && normAng(st.ang) < 200 {
            dv += rhythmOn ? momentumCharge(min(turned, C.wideCap) * C.perUnitMmps) : min(turned, C.wideCap) * C.perUnitMmps
        }
        if let M = fm {
            dv += freeMoveDv(M, sn: sn, onFace: onFace)
        } else {
            if onFace {
                // dropping gains speed, climbing spends it (climbGravityQ10 below 1024 spends less than the drop gave)
                // Wave life: the lift that makes climbing cheaper than dropping comes from water running up the face, so it fades in the trough.
                let climbG = life.map { L in Q10 - idiv((Q10 - F.climbGravityQ10) * keysAt(L.pushByFaceHQ10, idiv(st.hF, 64)), Q10) } ?? F.climbGravityQ10
                dv -= idiv((sn > 0 ? idiv(F.gravityFaceMmps2 * climbG, Q10) : F.gravityFaceMmps2) * sn, Q10 * hz)
                var push = keysAt(F.pushByFoamDistanceMm, unitsToMm(st.s - st.foam))
                if life != nil { push = idiv(idiv(push * wavePower, Q10) * trimShare(sn), Q10) }
                // The shoulder: past the riding zone the face flattens and the wave has less to give, so the pocket catches up.
                if let Z = zone, !hollowNear { push = idiv(push * keysAt(Z.shoulderPushQ10ByAheadMm, unitsToMm(st.s - st.foam) - driveLead), Q10) }
                // Stalling digs the tail in: the board stops taking the wave's push (down to the stall lead).
                if let S = stallData, st.brakeW > 0 { push -= idiv(push * idiv(idiv(S.pushCutQ10 * st.brakeW, Q10) * stallReach(), Q10), Q10) }
                dv += idiv(push * (410 + idiv((cs > 0 ? cs : 0) * 614, Q10)) * pushQ, Q10 * Q10 * hz)
            } else {
                dv -= idiv(st.v * F.flatsDragQ10, Q10)
            }
            dv -= idiv(idiv(st.v * st.v * F.dragK, 1_000_000 * hz) * (onFace && sn > 0 ? F.climbDragQ10 : Q10), Q10)
            // Stay connected: too far out on the shoulder the board is eased back, too close to the foam it is driven clear.
            let gapMm = unitsToMm(st.s - st.foam), A = F.assist
            // Lining up for a barrel is the player's line: ahead of a hollow section the drive hands over to the
            // reference near/far assist the barrel lines were built on, and comes back gradually after it.
            let useDrive = drive != nil && !hollowNear
            let hollowFar = zone?.hollowFarAheadMm.map { min(A.farMm, driveLead + $0) } ?? A.farMm
            if drive != nil && !useDrive { st.assistW = 0 }
            if useDrive {
                dv += pocketDriveDv(sn: sn, cs: cs, gapMm: gapMm)
            } else if gapMm > hollowFar {
                dv -= idiv(idiv((gapMm - hollowFar) * A.farDecelMmps2PerM, 1000 * hz) * ((st.flowN > 0 || st.pOn != 0) && drive == nil ? A.pumpingFarQ10 : Q10), Q10)   // pumping earns room to run
            } else if drag == 0 && gapMm < A.nearMm && cs > 0 && (life == nil || onFace) {
                // Wave life: only the face drives you clear, and only as hard as the wave still pushes there.
                let near = idiv(idiv((A.nearMm - gapMm) * A.nearAccelMmps2PerM, 1000) * cs, Q10 * hz)
                dv += idiv((life != nil ? idiv(idiv(near * wavePower, Q10) * trimShare(sn), Q10) : near) * (Q10 - idiv(st.brakeW * stallReach(), Q10)), Q10)
            }
            // The stall: a drag that grows with the brake and fades out just ahead of the white water, so the pocket
            // catches up and the board parks there (barrel setup) rather than being fed to the foam.
            if let S = stallData, st.brakeW > 0, onFace {
                dv -= idiv(idiv(idiv(S.dragMmps2 * st.brakeW, Q10) * stallReach(), Q10), hz)
            }
        }
        if drag != 0 { dv -= idiv(st.v * F.handDragQ10, Q10) }              // hand / butt drag
        // In the barrel, and lined up at the sweet spot ahead of one that is throwing, the pocket sets the pace.
        let pace = onFace ? tubePace() : -1
        if pace >= 0 { dv = idiv((pace - st.v) * (drive?.tubePaceRelaxQ10 ?? F.tube.paceRelaxQ10), Q10) }
        st.v = clampi(st.v + dv, 0, F.vCapMmps)
        let vu = perTick(st.v)
        if let M = fm {
            // Free movement: the wave carries the board down the line; only speed above cruise (or a heading back
            // toward the white water) moves it relative to that carry.
            st.s += idiv(perTick(freeAlongMmps(M, cs: cs)) * travelQ, Q10)
        } else {
            st.s += idiv(idiv(vu * travelQ, Q10) * cs, Q10)
            // Leaving the barrel, the carry picks up from the board's own pace (no jump at the mouth).
            if self.fm != nil { st.carryV = idiv(st.v * max(cs, 0), Q10); st.assistW = 0 }
        }
        // Soft top edge, part two: the last stretch below the lip is climbed progressively slower.
        var room = Q10
        if sn > 0 {
            let hq = idiv(st.hF, 64)
            if hq > SL.softTopHQ10 { room = clampi(idiv((SL.softTopLimitHQ10 - hq) * Q10, SL.softTopLimitHQ10 - SL.softTopHQ10), 0, Q10) }
        } else if sn < 0, let M = fm {
            // Soft bottom: a fast descent eases out in the trough instead of running onto the flats.
            let hq = idiv(st.hF, 64)
            if hq < M.softBottomHQ10 { room = clampi(idiv((hq - M.bottomHQ10) * Q10, max(1, M.softBottomHQ10 - M.bottomHQ10)), 0, Q10) }
        }
        st.hF += idiv(idiv(idiv(vu * climbQ, Q10) * sn * 64, fm == nil && self.fm != nil ? faceLenRef : faceLen) * room, Q10)
    }

    /// Free movement: the speed the wave holds the board at (peel-relative), less what the brake takes away.
    func cruiseMmps(_ M: FreeData.FreeMovement, braked: Bool = true) -> Int {
        let base = max(M.cruiseMinMmps, idiv(st.peelMmps * M.cruiseQ10, Q10))
        guard braked, stallData != nil, st.brakeW > 0 else { return base }
        return base - idiv(base * idiv(idiv(M.brakeCruiseCutQ10 * st.brakeW, Q10) * stallReach(), Q10), Q10)
    }

    /// Free movement, board speed (layer B's fuel and layer C's drive): gravity on the face (dropping gains, climbing
    /// spends climbQ10 of that), the wave restoring cruise speed from below, and any excess above cruise fading over
    /// excessTauMs. The pocket is not controlled through this speed any more: see freeAlongMmps.
    func freeMoveDv(_ M: FreeData.FreeMovement, sn: Int, onFace: Bool) -> Int {
        var dv = 0
        // cruiseV (unbraked) is the reference the drive is measured from, so braking reads as falling back at once.
        var cruise = cruiseMmps(M)
        // The reference the drive is measured from moves at the rate the wave restores the board's speed, so a section
        // that speeds up does not read as the board falling behind (and the board's speed never snaps).
        st.cruiseV += clampi(cruiseMmps(M, braked: false) - st.cruiseV, -idiv(M.cruiseRestoreMmps2, hz), idiv(M.cruiseRestoreMmps2, hz))
        // A released board (no thumb, past a moment's grace) is not trimmed: the wave restores less than the peel, so the
        // white water comes for it (Jack 2026-12-09: no timers; an idle surfer's ride ends through the water itself).
        // The first-wave assist (assistQ10) lets it ride longer.
        if let r = M.releasedCruiseQ10, releasedT > M.releasedGraceTicks ?? 0 { cruise = idiv(idiv(cruise * r, Q10) * assistQ, Q10) }
        if onFace {
            var room = Q10
            let hq = idiv(st.hF, 64)
            if sn < 0 && hq < M.softBottomHQ10 { room = clampi(idiv((hq - M.bottomHQ10) * Q10, max(1, M.softBottomHQ10 - M.bottomHQ10)), 0, Q10) }
            let g = idiv(F.gravityFaceMmps2 * M.gravityQ10, Q10)
            dv -= idiv(idiv((sn > 0 ? idiv(g * M.climbQ10, Q10) : g) * sn, Q10) * room, Q10 * hz)
        } else {
            dv -= idiv(st.v * F.flatsDragQ10, Q10)
        }
        if st.v < cruise { dv += min(cruise - st.v, idiv(M.cruiseRestoreMmps2, hz)) }
        else {
            // Past the lead the shoulder has less to give: the excess fades faster the further out the board is.
            let past = max(0, unitsToMm(st.s - st.foam) - driveLead)
            let tau = idiv(M.excessTauMs * Q10, Q10 + idiv(past * M.excessFadeQ10PerM, 1000))
            dv -= max(1, idiv((st.v - cruise) * 1000, max(1, tau) * hz))
        }
        return dv
    }

    /// Free movement, the board's speed down the line (mm/s): the wave's carry (layer A, eased toward the lead) plus the
    /// board's speed above cruise along its heading (layer C). The carry fades in a maneuver, in the barrel and when
    /// the board heads back toward the white water, where the board's own speed and heading take over.
    func freeAlongMmps(_ M: FreeData.FreeMovement, cs: Int) -> Int {
        var want = releasedT > (M.releasedGraceTicks ?? Int.max) ? (M.releasedCarryQ10 ?? Q10) : Q10
        if st.mode != .ride || st.ret > 0 { want = M.inMoveQ10 }
        if st.inTube != 0 { want = 0 }
        st.assistW += clampi(want - st.assistW, -M.relaxRate, M.restoreRate)
        let gap = unitsToMm(st.s - st.foam)
        // The lead: shrinks toward the stall lead on the brake (the pocket is allowed to catch up).
        var lead = stallData.map { driveLead - idiv((driveLead - min(driveLead, stallLeadMm($0))) * st.brakeW, Q10) } ?? driveLead
        // A barrel is throwing and the thumb is down: the carry takes the board under the lip (easy to pull in).
        if let B = bal, let inLead = balPull(B) { lead = min(lead, inLead) }
        let cw = clampi(idiv((cs - M.cutCosLo) * Q10, max(1, M.cutCosHi - M.cutCosLo)), 0, Q10)
        let k = idiv(st.assistW * smoothQ(cw), Q10)
        // Closing on the white water, the carry aims at where the board will stop, not where it is (no overshoot into
        // the foam when the brake parks it at the stall lead, or when a section speeds up).
        let rel = idiv(st.v * cs, Q10) + idiv(k * (st.carryV - idiv(st.cruiseV * max(cs, 0), Q10)), Q10) - st.peelMmps
        let gapEff = rel < 0 ? gap - idiv(rel * rel, 2 * max(1, M.carryAccMmps2)) : gap
        var target = clampi(st.peelMmps + idiv((lead - gapEff) * 1000, M.carryTauMs), st.peelMmps - M.carryBackMmps, st.peelMmps + M.carryAheadMmps)
        if gap > lead + M.shoulderFromMm { target -= idiv((gap - lead - M.shoulderFromMm) * M.shoulderMmpsPerM, 1000) }
        let acc = idiv(M.carryAccMmps2, hz)
        // The carry moves with the peel: a section that speeds up (or slows) carries the board with it at once.
        if st.carryPeel != 0 { st.carryV += st.peelMmps - st.carryPeel }
        st.carryPeel = st.peelMmps
        st.carryV += clampi(target - st.carryV, -acc, acc)
        return idiv(st.v * cs, Q10) + idiv(k * (st.carryV - idiv(st.cruiseV * max(cs, 0), Q10)), Q10)
    }

    /// How much of the stall still acts (Q10): all of it until softMm above the stall lead, none at it.
    func stallReach() -> Int {
        guard let S = stallData else { return 0 }
        return clampi(idiv((unitsToMm(st.s - st.foam) - stallLeadMm(S)) * Q10, max(1, S.softMm)), 0, Q10)
    }
    /// The closest to the white water the brake takes the board: the stall lead, or under a throwing lip the barrel's
    /// pull-in depth (the barrel's own pull sets the line from there; braking deeper only feeds the foam ball).
    func stallLeadMm(_ S: FreeData.Stall) -> Int {
        let barrel = barrelLen(st.foam, st.fSec)
        guard barrel > 0 else { return S.minLeadMm }
        return max(S.minLeadMm, unitsToMm(barrel - idiv(barrel * F.tube.pullInDepthQ10, Q10)) + F.tube.foamBallMm)
    }

    /// Pocket drive: ease the board's speed toward the along-line speed that keeps it `driveLead` ahead of the white
    /// water at the current peel speed. Smooth (a time constant and capped acceleration, never a snap), scaled by the
    /// wave's power and the trough's share, and relaxed while the rider commits to a move, a cutback or the barrel.
    func pocketDriveDv(sn: Int, cs: Int, gapMm: Int) -> Int {
        guard let D = drive else { return 0 }
        var want = Q10
        if st.mode != .ride || st.ret > 0 { want = D.inMoveQ10 }
        if cs < D.cutbackCos || st.inTube != 0 { want = 0 }
        st.assistW += clampi(want - st.assistW, -D.relaxRate, D.restoreRate)
        if (st.assistW <= 0 || cs <= 0) && gapMm <= driveLead + (zone?.farFromLeadMm ?? D.farFromLeadMm ?? Int.max / 2) { return 0 }
        // Braking: the lead the drive holds shrinks toward the stall lead (the pocket is allowed to catch up).
        let lead = stallData.map { driveLead - idiv((driveLead - min(driveLead, stallLeadMm($0))) * st.brakeW, Q10) } ?? driveLead
        let along = clampi(st.peelMmps + idiv((lead - gapMm) * 1000, D.tauMs), st.peelMmps - D.backMmps, st.peelMmps + D.aheadMmps)
        let vT = idiv(along * Q10, max(cs, 300))
        var e = vT - st.v
        // Pumping may run ahead of the pocket, up to pumpAheadMm past the lead; beyond that the shoulder slows it too.
        if e < 0 && (st.flowN > 0 || st.pOn != 0) && gapMm < min(driveLead + (zone?.pumpAheadMm ?? D.pumpAheadMm ?? Int.max / 2), F.limit.aheadMm - 1500) { e = 0 }
        let maxAcc = idiv(D.maxAccMmps2 * assistQ, Q10)
        var acc = clampi(idiv(e * D.gainQ10, Q10), -D.maxDecMmps2, maxAcc)   // mm/s per s
        // The wave's push (trough share, power) scales the drive forward. Running too far ahead is the shoulder
        // flattening out, which holds whatever the face angle (brakeFull), so the board settles back into the pocket.
        acc = idiv(acc * st.assistW, Q10)
        // The drive never pushes against the brake, until the board is down at the stall lead: there the wave carries it
        // again, so a section that speeds up never runs a braking board down.
        if acc > 0 && st.brakeW > 0 { acc = idiv(acc * (Q10 - idiv(st.brakeW * stallReach(), Q10)), Q10) }
        var share = trimShare(sn)
        // Riding zone: with a thumb on the board and the pocket closer than the lead, the catch-up is not left to the
        // trough's weak push (a rest low on the wave after a run of carves drifted back out too slowly).
        if let m = zone?.catchUpMinQ10, acc > 0, gapMm < lead, st.relT == F.release.holdTicks, st.brakeW == 0 { share = max(share, m) }
        if acc > 0 || D.brakeFull != 1 { acc = idiv(idiv(acc * share, Q10) * wavePower, Q10) }
        // Far past the lead the shoulder goes flat: a brake that grows with the distance, whatever the rider is doing
        // (the wave's own push and gravity can be stronger than the drive's capped brake), so nobody sits on the
        // forward limit. Pumping is not spared: past the pocket its surplus is the shoulder's.
        let farFrom = zone?.farFromLeadMm ?? D.farFromLeadMm ?? 0
        if let rate = zone?.farDecelMmps2PerM ?? D.farDecelMmps2PerM, cs > 0, gapMm > driveLead + farFrom {
            acc -= idiv((gapMm - driveLead - farFrom) * rate, 1000)
        }
        return idiv(acc, hz)
    }

    /// Cubic from 0 to `delta` over u = 0..Q10 that leaves at slope m0 and arrives at rest, so a motion already
    /// under way carries into it with no dip. m0 is the change per whole span, between 0 and 3 * delta.
    func swingTo(_ delta: Int, _ m0: Int, _ u: Int) -> Int {
        idiv(delta * smoothQ(u), Q10) + idiv(m0 * idiv(u * (Q10 - u) * (Q10 - u), Q10 * Q10), Q10)
    }
    func along(_ m0: Int, _ delta: Int) -> Int { delta >= 0 ? clampi(m0, 0, 3 * delta) : clampi(m0, 3 * delta, 0) }

    func startTrick(_ ev: inout [FreeEvent], _ def: TrickDef, as nameOverride: String? = nil, lowFace: Bool = false) {
        let T = def.t
        let tier = tierFor(st.carry)
        st.low = 0; st.driveT = 0; st.floatT = 0; st.floatDwell = 0; st.trBoost = 0; st.driveTurn = 0
        st.trLow = lowFace ? 1 : 0; st.trExtra = 0
        st.mode = .move; st.trKind = T.code; st.trExt = 0; st.trT = 0; st.trDur = T.ticks[tier]; st.trTier = tier; st.trPeak = st.hF
        st.trFrom = st.ang; st.ret = 0
        st.trTo = T.relative ? st.ang + T.dir * T.target : reach(st.ang, T.target, T.dir)
        var keep = T.speedKeepQ10[tier], name = T.names[tier]
        st.trBase = T.baseMilli[tier]; st.trAnim = ""; st.trSwing = st.trDur
        if let d = T.driveAng { st.driveTurn = 1; st.driveAng = d }
        if !T.tight {
            // Carve and cutback: the same swing, hold and drive as a top turn, but the board travels on its own speed.
            st.trDur = st.trSwing + T.regather![tier]; st.trBoost = T.boost![tier]
            st.trM0 = along(st.dA * st.trSwing, st.trTo - st.trFrom)
        }
        if T.tight {
            // The loadout's animation for this speed tier; if the wave is too small for it, the biggest one that fits.
            var A = anim(loadoutTurn[tier])
            if !A.allowed {
                ev.append(FreeEvent(type: "animation_too_big", tick: st.tick, name: A.data.name, values: ["needsWaveMm": A.data.minWaveHeightMm, "waveMm": wave.heightMm]))
                var i = tier
                while i >= 0 && !A.allowed { A = anim(loadoutTurn[i]); i -= 1 }
                if !A.allowed {
                    var best: Anim? = nil
                    for x in anims where x.allowed { if best == nil || x.ticks > best!.ticks { best = x } }
                    if let b = best { A = b }
                }
            }
            st.trAnim = A.data.id; st.trSwing = A.ticks; st.trDur = A.ticks + A.regTicks; st.trApexT = max(1, idiv(A.ticks * A.data.apexQ10, Q10))
            st.trBoost = A.data.boostMmps
            st.trS0 = st.s; st.trH0 = st.hF; st.trBase = A.data.baseMilli; keep = A.data.speedKeepQ10; name = A.data.name
            st.trReach = idiv(mmToUnits(A.data.reachMm) * 65536, faceLen)
            st.trPower = 0
            if let AT = assistData {
                // Assisted: the turn peaks at the lip at most; started high it is a tighter turn there, never a fall.
                let full = st.trReach
                st.trReach = clampi(AT.apexHQ10 * 64 - st.hF, 0, full)
                let sp = clampi(idiv((st.carry - AT.powerSpeedLoMmps) * Q10, max(1, AT.powerSpeedHiMmps - AT.powerSpeedLoMmps)), 0, Q10)
                let steep = clampi(sinQ(st.ang), 0, Q10)
                let used = full > 0 ? idiv(st.trReach * Q10, full) : 0
                // A turn hit right at the lip with little reach left is still the lip: the reach part counts the height too.
                let lip = max(used, clampi(idiv((st.hF - (AT.apexHQ10 - 300) * 64) * Q10, 300 * 64), 0, Q10))
                st.trPower = clampi(idiv(sp * AT.powerSpeedQ10 + steep * AT.powerSteepQ10 + lip * AT.powerReachQ10, Q10), 0, Q10)
                // Maneuver energy: what pumping banked makes the turn bigger (spray, camera, slowdown follow the power).
                if let Z = zone, rhythmOn { st.trPower = clampi(st.trPower + idiv(idiv(st.mom, 64) * Z.powerMomQ10, Q10), 0, Q10) }
            }
            st.trDist = idiv(mmToUnits(A.data.distanceMm) * distQ, Q10)
            st.trM0 = along(st.dA * st.trSwing, st.trTo - st.trFrom)   // the swing carries on from how the board was already turning
            st.trM0H = along(st.dH * st.trApexT, st.trReach)
        }
        if let o = nameOverride, !o.isEmpty { name = o }
        st.trName = name
        if rhythmOn { keep = momentumKeep(keep); momentumSpend() }
        st.v = idiv(st.v * keep, Q10)
        var vals = ["ticks": st.trDur, "hQ10": idiv(st.hF, 64)]
        if assistData != nil && T.tight { vals["powerQ10"] = st.trPower; vals["reachQ10"] = idiv(st.trReach, 64); vals["assisted"] = max(1, st.trAssist) }
        ev.append(FreeEvent(type: "trick_started", tick: st.tick, name: name, tier: tier, text: def.key, values: vals))
    }

    /// The reach (hF units) of the top-turn animation the loadout picks at this tier on this wave (as startTrick does).
    func turnReach(_ tier: Int) -> Int {
        var A = anim(loadoutTurn[tier])
        var i = tier
        while i >= 0 && !A.allowed { A = anim(loadoutTurn[i]); i -= 1 }
        if !A.allowed { for x in anims where x.allowed { if !A.allowed || x.ticks > A.ticks { A = x } } }
        return idiv(mmToUnits(A.data.reachMm) * 65536, faceLen)
    }

    /// One tick of a committed trick. Every turn has the same shape: one swing carried on from how the board was
    /// already turning, a short hold once it has redirected, then a drive along the new line. A top turn is
    /// animation-driven (fixed distance and reach); carve, cutback and a wrap travel on the board's own speed.
    func moveStep(_ ev: inout [FreeEvent], _ inp: FreeInput) {
        let def = tricks[st.trKind]!, T = def.t, was = st.ang
        st.trT += 1
        let swinging = st.trT <= st.trSwing, scripted = T.tight && st.trExt == 0
        if scripted {
            // Fixed time, fixed distance along the line, fixed reach up the face. The hold keeps heading and height.
            st.s = st.trS0 + idiv(st.trDist * st.trT, st.trDur)
            if swinging {
                st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing))
                if st.trT <= st.trApexT {
                    st.hF = st.trH0 + swingTo(st.trReach, st.trM0H, idiv(st.trT * Q10, st.trApexT))
                } else {
                    st.hF = st.trH0 + st.trReach - idiv(idiv(st.trReach * F.animations.endDropQ10, Q10) * smoothQ(idiv((st.trT - st.trApexT) * Q10, st.trSwing - st.trApexT)), Q10)
                }
            }
        } else if swinging {
            st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing))
            physics(0, 0, Q10, Q10, nil, true)
            st.ang = st.trFrom + swingTo(st.trTo - st.trFrom, st.trM0, idiv(st.trT * Q10, st.trSwing))   // the swing owns the heading
            // Low-face turns stay below the lip. A power carve also drives up off the trough.
            if st.trLow != 0 {
                let cap = ManeuverContext.carveCapHQ * 64
                if st.trName == "power carve" {
                    let aim = ManeuverContext.carveAimHQ * 64
                    if st.hF < aim { st.hF += max(64, (aim - st.hF) / 5) }
                }
                if st.hF > cap { st.hF = cap }
            }
        } else {
            st.s += idiv(perTick(st.v) * cosQ(st.ang), Q10)
        }
        // The foam rebound: a cutback that gets back to the white water comes off it and down the line again, instead of
        // riding on into it (nearer the pocket there is less room behind the board than a roundhouse needs).
        if let Z = zone, let near = Z.reboundMm, def.key == "cutback", unitsToMm(st.s - st.foam) < near {
            st.s = max(st.s, st.foam + mmToUnits(Z.reboundFloorMm ?? 0))           // the white water carries the board
            if st.trExt != 2 {
                if swinging {
                    st.trExt = 2
                    st.trFrom = st.ang; st.trTo = st.ang + normAng((T.driveAng ?? 0) - st.ang)
                    st.trM0 = 0; st.trT = 0; st.trSwing = Z.reboundTicks ?? st.trSwing
                    st.trDur = st.trSwing + (T.regather?[st.trTier] ?? 0)
                } else {
                    st.trExt = 2; st.trDur = st.trT                                 // already redirected: drive out now
                }
                ev.append(FreeEvent(type: "foam_rebound", tick: st.tick, name: st.trName, tier: st.trTier, values: ["gapMm": unitsToMm(st.s - st.foam)]))
            }
        }
        if st.hF > st.trPeak { st.trPeak = st.hF }
        if sustainedOn && st.trLow != 0 && swinging && st.trT >= 4 && ManeuverContext.sustain(extra: st.trExtra, thumb: inp.thumb != 0, steer: inp.steer) {
            st.trExtra += 1; st.trSwing += 1; st.trDur += 1
            if st.trName != "power carve" { st.trName = "power carve" }
        }
        if st.trExt == 0 && st.trT == (st.trSwing >> 1) {
            ev.append(FreeEvent(type: "trick_hit", tick: st.tick, name: st.trName, tier: st.trTier))
        }
        // Still holding while the board is still rotating: the swing carries on and round instead of stopping.
        if let X = T.extend, st.trExt == 0, inp.hold != 0, st.trT == max(1, idiv(st.trSwing * X.decideQ10, Q10)) {
            let tier = st.trTier
            st.trExt = 1; st.trT = 0; st.trSwing = X.ticks[tier]; st.trDur = st.trSwing + X.regather[tier]; st.trBoost = X.boost[tier]
            st.driveTurn = 1; st.driveAng = X.driveAng
            st.trFrom = st.ang; st.trTo = reach(st.ang, X.target, T.dir); st.trM0 = along((st.ang - was) * st.trSwing, st.trTo - st.trFrom)
            ev.append(FreeEvent(type: "trick_extended", tick: st.tick, name: X.names[tier], values: ["ticks": st.trDur]))
            return
        }
        // The trick lands when the board has redirected: the end of the swing. A wrap lands the turn and the wrap together.
        if st.trT == st.trSwing {
            var base = st.trBase
            if T.peakScored { base = idiv(base * keysAt(peak, idiv(st.trPeak, 64)), Q10) }
            award(&ev, T.code, st.trTier, base, st.trName)
            ev[ev.count - 1].values["peakHQ10"] = idiv(st.trPeak, 64)
            if st.trExt != 0, let X = T.extend {
                st.armed = 1
                award(&ev, T.code + 10, st.trTier, idiv(st.trBase * (X.bonusQ10 - Q10), Q10), X.names[st.trTier])
                st.armed = 1
            }
        }
        if st.trT >= st.trDur {
            st.mode = .ride
            if abs(normAng(st.ang)) <= F.animations.keepLineWithin { st.driveTurn = 0 }     // facing forward enough: hold the line
            if st.trBoost > 0 { st.driveT = rdiv(F.animations.boostMs * hz, 1000); st.driveV = rhythmOn ? momentumDrive(st.trBoost) : st.trBoost }
            else { st.ret = F.slot.returnTicks }
        }
    }

    /// The floater: along the top for rideTicks, then down for dropTicks, scoring when it comes off.
    func floaterStep(_ ev: inout [FreeEvent], _ inp: FreeInput) {
        let L = F.floater
        st.floatT += 1
        if st.floatT <= L.rideTicks && inp.thumb != 0 && (inp.steer ?? 0) >= L.endSteer { st.floatT = L.rideTicks + 1 }
        if st.floatT <= L.rideTicks {
            st.ang -= clampi(normAng(st.ang), -F.turnRate, F.turnRate)        // level out along the lip
            st.hF += idiv(L.rideHQ10 * 64 - st.hF, L.riseTicks)
            st.v -= idiv(st.v * L.dragQ10, Q10)
            st.s += idiv(perTick(st.v) * cosQ(st.ang), Q10)
        } else {
            st.ang += clampi(normAng(L.dropAng - st.ang), -F.turnRate, F.turnRate)
            physics(0, 0, Q10, Q10, nil, true)
        }
        if st.floatT >= L.rideTicks + L.dropTicks {
            st.floatT = 0; st.ret = F.slot.returnTicks
            award(&ev, L.code, 0, L.baseMilli, "floater")
        }
    }

    func launchAir(_ ev: inout [FreeEvent], _ hQ: Int, _ smooth: Int) {
        let tier = tierFor(st.carry)
        var vz = idiv(idiv(st.v * sinQ(st.ang), Q10) * F.air.vzQ10, Q10) + F.air.tierVzBonusMmps[tier]
        if vz < F.air.minVzMmps { vz = F.air.minVzMmps }
        st.vz = perTick(vz); st.z = 0; st.mode = .air; st.trTier = tier; st.airT = 0; st.airAng0 = st.ang; st.airAng1 = reach(st.ang, -170, -1)
        st.airLipQ = keysAt(F.air.scoreByLaunchH, hQ)
        st.airVs = idiv(perTick(st.v) * max(650, cosQ(st.ang)), Q10)
        st.low = 0; st.driveT = 0; st.floatT = 0; st.floatDwell = 0
        st.airTicks = max(8, idiv(2 * vz * hz, F.air.gravityMmps2))
        st.airRotRate = idiv(F.air.spins[tier] * 3600, st.airTicks)
        ev.append(FreeEvent(type: "air_started", tick: st.tick, name: F.air.names[tier], tier: tier, values: ["vzMmps": vz, "speedMmps": st.v, "hQ10": hQ, "smooth": smooth]))
    }

    // MARK: - Step

    /// Advances the simulation by one tick (1/60 s) and returns what happened.
    @discardableResult
    // MARK: - The barrel (owner decisions 2026-12-05)
    // Covered is purely positional: between the foam and the barrel's mouth. Inside, a steady drift pushes up the face
    // and the thumb answers it; a band round the sweet spot narrows with time covered. Outside the band a grace timer
    // runs; too far out either side is an instant fall, and so is dropping back into the foam ball. The pot grows every
    // tick and banks only on the exit.

    /// The pocket's pace while covered, or lined up at the sweet spot within pullInMm of a throwing barrel's mouth.
    /// -1 elsewhere: the wave's ordinary push.
    func tubePace() -> Int {
        let T = F.tube
        let barrel = barrelLen(st.foam, st.fSec)
        if barrel <= 0 { return -1 }
        let hq = idiv(st.hF, 64), gapMm = unitsToMm(st.s - st.foam)
        // The pull: a spring toward pullInDepthQ10 deep, never faster back than pullInMmps.
        func pull(_ hi: Int) -> Int {
            clampi(-idiv((gapMm - unitsToMm(barrel - idiv(barrel * T.pullInDepthQ10, Q10))) * T.pullInGainQ10, Q10), -T.pullInMmps, hi)
        }
        if st.inTube != 0, let B = barrelAssist, !tubePassive {
            // Assisted barrel: pulled in to a shallow depth, then drifted out; the brake holds back against the drift
            // (deeper), a low line runs out, a high line sits deeper. Deeper fades out just ahead of the foam ball.
            let inDepth = unitsToMm(barrel - idiv(barrel * B.pullInDepthQ10, Q10))
            var drift = B.exitDriftMmps
            if st.tubeT < tubePullTicks && gapMm > inDepth {
                drift = clampi(-idiv((gapMm - inDepth) * T.pullInGainQ10, Q10), -T.pullInMmps, B.exitDriftMmps)
            }
            let off = tubeSweet - hq
            drift += off > 0 ? off * B.lineOutMmpsPerHQ10 : off * B.lineInMmpsPerHQ10
            drift -= idiv(B.brakeMmps * st.brakeW, Q10)
            // Where getting deeper stops: deepMarginMm ahead of the foam ball for a light brake, moving back by
            // deepOverMm at full brake (into the foam ball: holding everything back for too long is too deep).
            let stop = T.foamBallMm + B.deepMarginMm - idiv(B.deepOverMm * st.brakeW, Q10)
            if drift < 0 { drift = idiv(drift * clampi(idiv((gapMm - stop) * Q10, max(1, B.deepSoftMm)), 0, Q10), Q10) }
            return max(0, st.peelMmps + drift)
        }
        if st.inTube != 0 {
            if tubePassive {
                // Holding the brake under the lip: the wave holds the board at the pull-in depth, covered, clear of the
                // foam ball, for as long as the brake is held (unscored until the player steers the line).
                if st.brakeW > Q10 / 4 && st.tubeUnchosen == 0 { return max(0, st.peelMmps + pull(drive!.passiveTubeDriveMmps)) }
                return max(st.peelMmps + T.exitDriftMmps + drive!.passiveTubeDriveMmps, st.peelMmps + T.exitDriftMmps + (tubeSweet - hq) * T.lineDriveMmpsPerHQ10)
            }
            // The pull carries on for pullInMs after the lip comes over; then the barrel drifts you out.
            let drift = st.tubeT < tubePullTicks ? pull(T.exitDriftMmps) : T.exitDriftMmps
            return max(0, st.peelMmps + drift + (tubeSweet - hq) * T.lineDriveMmpsPerHQ10)
        }
        // Under the barrel balance's entry window (game-2.2.0) this older pull-in only acts inside the same window.
        if let B = bal, B.entryReachMm != nil, balPull(B) == nil { return -1 }
        if st.tubeSpent == 0 && gapMm > 0 && gapMm < unitsToMm(barrel) + T.pullInMm && abs(hq - tubeSweet) <= T.bandHalfStartHQ10 {
            return max(0, st.peelMmps + pull(0))
        }
        return -1
    }

    /// Covered by the lip without steering since (pocket drive on): the rider did not choose this barrel. The wave
    /// holds the line and spits the board out ahead of the foam ball; nothing is banked. Steering at all hands the
    /// barrel back to the player, with its full risk and reward.
    var tubePassive: Bool {
        guard let D = drive, D.passiveTubeSteer > 0, st.inTube != 0 else { return false }
        if barrelAssist != nil {                                             // a thumb on the screen is riding it
            // (a barrel entered in the ride's first takeoffTicks is the takeoff's: carried and unscored)
            if st.thumbNow != 0 && st.tick - st.tubeT >= (barrelAssist?.takeoffTicks ?? 0) { st.tubeActive = 1; st.tubeUnchosen = 0 }
            return st.tubeActive == 0
        }
        if st.tubeUnchosen != 0 { return true }
        if abs(st.steerNow) > D.passiveTubeSteer || st.dragNow != 0 { st.tubeActive = 1 }   // steering it is riding it; a stall alone is held and carried out
        return st.tubeActive == 0
    }

    func tubeFall(_ ev: inout [FreeEvent], _ reason: String) {
        let why = reason == "high" ? "carried up the wall and thrown over with the lip" : reason == "low" ? "the lip landed on you" : "the foam ball took you"
        ev.append(FreeEvent(type: "tube_fall", tick: st.tick, text: reason, values: ["lostMilli": tubePot]))
        ev.append(FreeEvent(type: "fell", tick: st.tick, text: why))
        finish(&ev, 5)
    }

    func tubeStep(_ ev: inout [FreeEvent]) {
        let T = F.tube
        if st.mode == .done { return }
        let barrel = barrelLen(st.foam, st.fSec)
        if barrel <= 0 { st.tubeSpent = 0; balLatched = false }              // a new barrel can draw you in again
        let ball = mmToUnits(T.foamBallMm)
        st.tubeClosing = (st.tubeLenPrev - barrel) * hz; st.tubeLenPrev = barrel
        let covered = barrel > 0 && st.s < st.foam + barrel && st.s > st.foam + (st.inTube != 0 ? 0 : ball)
        if st.inTube != 0 && st.s - st.foam <= ball { tubeFall(&ev, "foam"); return }
        if !covered, st.inTube == 0, let B = bal, balPull(B) != nil {
            balLatched = true
            // Pulling in: the board is eased to the barrel's line on the way.
            let cap = idiv(B.pullHeightHQ10PerS * 64, hz)
            st.hF += clampi(tubeSweet * 64 - st.hF, -cap, cap)
        }
        if !covered {
            if st.inTube != 0 {
                let spitOut = drive.map { $0.passiveTubeSteer > 0 } == true && (st.tubeActive == 0 || st.tubeUnchosen != 0)   // a barrel nobody rode
                st.inTube = 0; st.tubeSpent = 1
                let pts = tubePot
                st.score += pts
                let depthAvg = idiv(st.tubeDepthAcc, max(1, st.tubeT))
                ev.append(FreeEvent(type: "tube_exited", tick: st.tick, pointsMilli: pts, values: spitOut ? ["clean": 1, "ticks": st.tubeT, "passive": 1] : barrelAssist != nil ? ["clean": 1, "ticks": st.tubeT, "depthQ10": depthAvg] : ["clean": 1, "ticks": st.tubeT]))   // depth is judged only under the assisted barrel: the build 5 control scores as it did
            }
            return
        }
        if st.inTube == 0 {
            st.inTube = 1; st.tubeAcc = 0; st.tubeT = 0; st.tubeGrace = 0; st.tubeSide = 0; st.tubeActive = 0; st.tubeDepthAcc = 0; st.tubeTrack = 0; st.tubePrevSteer = st.steerNow
            // Swung into the barrel mid-carve (heading far off the line): not a barrel the rider chose. Spat out, unscored.
            st.tubeUnchosen = bal != nil ? 0 : (drive.map { ($0.unchosenEntryAng > 0 && abs(normAng(st.ang)) > $0.unchosenEntryAng) || st.tick < $0.unchosenBeforeTicks } ?? false) ? 1 : 0
            ev.append(FreeEvent(type: "tube_entered", tick: st.tick, text: "free",
                                values: ["depthMm": unitsToMm(st.foam + barrel - st.s), "sweetHQ10": tubeSweet, "bandHalfHQ10": tubeBandHalf(0)]))
        } else {
            st.tubeT += 1
            if st.mode == .ride && !tubePassive {
                if let B = barrelAssist, let U = bal {
                    // Balance: the water running up the wall lifts the board; the line-holding spring is weak, so
                    // the thumb has to hold it down (too far down runs out of the barrel, too high is thrown over).
                    let w = Q10 - min(Q10, idiv(abs(st.steerNow) * Q10, max(1, B.steerFull)))
                    let cap = idiv(B.trimMaxHQ10PerS * 64, hz)
                    st.hF += idiv(clampi(idiv(idiv(idiv((tubeSweet * 64 - st.hF) * B.trimGainQ10, Q10) * w, Q10), hz), -cap, cap) * U.trimQ10, Q10)
                    var updraft = balUpdraftF(U)
                    if let gain = U.trackGainQ10 {
                        let moved = abs(st.steerNow - st.tubePrevSteer)
                        st.tubeTrack = clampi(idiv(st.tubeTrack * (U.trackDecayQ10 ?? 960), Q10) + idiv(moved * gain, Q10), 0, Q10)
                        updraft -= idiv(idiv(updraft * (U.trackCutQ10 ?? 0), Q10) * st.tubeTrack, Q10)
                    }
                    st.tubePrevSteer = st.steerNow
                    st.hF += updraft
                    // Still settling in from a high line (the natural Lowers line): the wave brings the board down under
                    // the roof before the balance starts (review 2026-12-12: thrown on the first judged tick otherwise).
                    let roof = (tubeSweet + tubeBandHalf(st.tubeT) / 3) * 64   // well inside the band, so a resting thumb starts the balance like any other
                    if st.tubeT < U.settleTicks + 30 && st.hF > roof {
                        st.hF -= min(st.hF - roof, idiv(max(U.pullHeightHQ10PerS, 900) * 64, hz))
                    }
                } else if let B = barrelAssist {
                    // A neutral thumb is eased to the sweet line; the wall only draws the board up as far as it is steered.
                    let w = Q10 - min(Q10, idiv(abs(st.steerNow) * Q10, max(1, B.steerFull)))
                    let cap = idiv(B.trimMaxHQ10PerS * 64, hz)
                    st.hF += clampi(idiv(idiv(idiv((tubeSweet * 64 - st.hF) * B.trimGainQ10, Q10) * w, Q10), hz), -cap, cap)
                    st.hF += idiv(tubeDriftF * (Q10 - w), Q10)
                } else { st.hF += tubeDriftF }                                // the wave draws you up the wall
            }
        }
        if tubePassive { st.tubeSide = 0; st.tubeGrace = 0; return }
        let hq = idiv(st.hF, 64), half = tubeBandHalf(st.tubeT), lo = tubeSweet - half, hi = tubeSweet + half
        var fall = ""
        if let B = barrelAssist {
            // Only the roof ends it: nothing lands on a rider low in the trough (a low line just runs out), and a rider
            // still settling in, or finishing a committed turn, is not judged yet.
            // and the roof only takes a rider who is pushing up into it: with less than roofSteer of up-steer the
            // board is eased back under the roof and the grace does not run (a carving line is not a fall).
            let U = bal
            let settled = st.tubeT >= (U?.settleTicks ?? B.settleTicks) && st.mode == .ride
            let pushing = U != nil || st.steerNow <= -B.roofSteer
            if hq > hi && !pushing && st.mode == .ride {
                st.hF -= min(st.hF - hi * 64, idiv(B.roofEaseHQ10PerS * 64, hz))
            }
            let side = hq > hi ? (pushing ? 1 : 0) : hq < lo ? -1 : 0
            if side != st.tubeSide {
                if side > 0 { st.tubeGrace = max(1, rdiv((U?.graceMs ?? B.graceMs) * hz, 1000)) }
                if side < 0, let low = U?.lowGraceMs { st.tubeGrace = max(1, rdiv(low * hz, 1000)) }   // too far down the face
                ev.append(FreeEvent(type: "tube_band", tick: st.tick, text: (side != 0 ? side : st.tubeSide) > 0 ? "high" : "low", values: ["inside": side == 0 ? 1 : 0]))
                st.tubeSide = side
            }
            if side == 0 || (side < 0 && U?.lowGraceMs == nil) { st.tubeGrace = 0 }
            else if settled {
                st.tubeGrace -= 1
                if st.tubeGrace <= 0 || (side > 0 && U == nil && hq > min(T.maxHQ10, hi + T.hardMarginHQ10)) { fall = side > 0 ? "high" : "low" }   // balance: the grace always runs first
            }
        }
        else if hq > min(T.maxHQ10, hi + T.hardMarginHQ10) { fall = "high" }      // the lip hit follows the top of the band
        else if hq < lo - T.hardMarginHQ10 { fall = "low" }
        else {
            let side = hq > hi ? 1 : hq < lo ? -1 : 0
            if side != st.tubeSide {
                if st.tubeSide == 0 { st.tubeGrace = tubeGraceTicks }
                ev.append(FreeEvent(type: "tube_band", tick: st.tick, text: (side != 0 ? side : st.tubeSide) > 0 ? "high" : "low", values: ["inside": side == 0 ? 1 : 0]))
                st.tubeSide = side
            }
            if side == 0 { st.tubeGrace = 0 }
            else {
                st.tubeGrace -= 1
                if st.tubeGrace <= 0 { fall = side > 0 ? "high" : "low" }
            }
        }
        if !fall.isEmpty { tubeFall(&ev, fall); return }
        let depthQ = clampi(idiv((st.foam + barrel - st.s) * Q10, barrel), 0, Q10)
        st.tubeDepthAcc += depthQ
        st.tubeAcc += idiv(idiv(idiv(T.potMilliPerSecond * depthQ, Q10) * tubeSizeQ, Q10) * (st.tubeSide == 0 ? Q10 : T.graceQ10), Q10)
        ev.append(FreeEvent(type: "tube_pot", tick: st.tick, values: ["potMilli": tubePot, "depthQ10": depthQ, "side": st.tubeSide]))
    }

    public func step(_ inp: FreeInput) -> [FreeEvent] {
        var ev: [FreeEvent] = []
        if st.mode == .done { return ev }
        let ang0 = st.ang, h0 = st.hF
        let lean = inp.lean != 0 ? (inp.lean < 0 ? -1 : 1) : 0
        st.dragging = inp.drag != 0 && st.mode == .ride && st.inTube == 0 ? 1 : 0   // a second finger does nothing in the barrel
        st.steerNow = inp.steer ?? 0; st.dragNow = inp.drag != 0 ? 1 : 0; st.thumbNow = inp.thumb != 0 ? 1 : 0
        if let S = stallData {
            let want = inp.thumb != 0 && st.mode == .ride ? idiv(clampi(inp.brake, 0, 127) * Q10, 127) : 0
            st.brakeW += clampi(want - st.brakeW, -S.fallRate, S.riseRate)
        }
        if barrelDragOn && st.inTube != 0 {
            st.brakeW = ManeuverContext.barrelBrake(st.brakeW, steer: inp.thumb != 0 ? inp.steer : nil)
        }
        advanceFoam()
        // remember a flick made near the end of a trick or an air
        if inp.swipe != 0 && (st.mode == .move || st.mode == .air) {
            let left = st.mode == .air ? st.airTicks - st.airT : st.trDur - st.trT
            if left <= F.combo.bufferTicks {
                st.bufSwipe = inp.swipe; st.bufT = F.combo.keepTicks
                ev.append(FreeEvent(type: "trick_buffered", tick: st.tick, values: ["swipe": st.bufSwipe]))
            }
        }
        if st.mode == .air {
            st.airT += 1
            if airRotateOn { st.rot += ManeuverContext.airSpin(steer: inp.thumb != 0 ? inp.steer : nil) }
            st.s += st.airVs; st.z += st.vz; st.vz -= idiv(F.air.gravityMmps2 * UNIT, 1000 * hz * hz)
            st.rot += st.airRotRate
            st.ang = st.airAng0 + idiv((st.airAng1 - st.airAng0) * smoothQ(idiv(st.airT * Q10, st.airTicks)), Q10)
            if st.z <= 0 && st.vz < 0 {
                st.z = 0; st.vz = 0; st.rot = 0; st.mode = .ride; st.ret = F.slot.returnTicks
                st.v = idiv(st.v * F.air.landSpeedQ10, Q10)
                ev.append(FreeEvent(type: "air_landed", tick: st.tick, pointsMilli: 0, text: "clean", values: ["spins": F.air.spins[st.trTier]]))
                award(&ev, 1, st.trTier, idiv(F.air.baseMilli[st.trTier] * st.airLipQ, Q10), F.air.names[st.trTier])
            }
        } else {
            if F.pump.enabled && inp.tap != 0 && st.hF >= 0 {
                let quick = st.tick - st.lastTap <= F.pump.quickTicks
                st.lastTap = st.tick; st.nPumps += 1
                var gain = idiv((quick ? F.pump.gainMmps : idiv(F.pump.gainMmps * F.pump.slowQ10, Q10)) * pumpQ, Q10)
                if st.v + gain > F.pump.capMmps { gain = max(0, F.pump.capMmps - st.v) }
                if pastPocket { st.momPend += gain * 8 } else { st.v += gain }   // far ahead of the pocket it banks (Rhythm.swift)
                ev.append(FreeEvent(type: "pump", tick: st.tick, values: ["gainMmps": gain, "quick": quick ? 1 : 0]))
            }
            if st.mode == .move {
                st.upT = 0      // the climb a flick remembers belongs to the turn it started, not to the next flick
                moveStep(&ev, inp)
            } else {
                // A flick this tick wins; otherwise one remembered from the end of the last trick.
                // In the barrel the only job is steering: flicks do nothing there.
                let live = st.inTube == 0 ? inp.swipe : 0, swipe = live != 0 ? live : (st.bufT > 0 && st.inTube == 0 ? st.bufSwipe : 0)
                let hQ = idiv(st.hF, 64), a = normAng(st.ang), thumb = inp.thumb != 0
                // Right trick (2) depends on context, like a half-pipe wall: climbing = top turn, trimming high = cutback.
                // Left trick (4) is the counter-clockwise carve.
                var up = a >= 30 && a <= 482
                // Assisted: a flick takes a few ticks to travel far enough to count, and the thumb steers the board down
                // on the way; the turn the player meant is the one from the line they were on when the flick began.
                if assistData != nil { if up { st.upT = F.input.flickTicks + 4 } else if st.upT > 0 { st.upT -= 1; up = swipe == 2 } }
                var T: TrickDef? = nil
                var nameOverride: String? = nil
                var lowFace = false
                if swipe == 2 { T = up ? tricks[2] : (hQ >= F.cutbackMinHQ10 ? tricks[3] : nil) }
                else if swipe == 4 { T = tricks[4] }
                if contextOn, let pick = ManeuverContext.pick(hQ: hQ, climbing: up, swipe: swipe), st.inTube == 0 {
                    T = tricks[pick.code]
                    nameOverride = pick.name
                    lowFace = pick.lowFace
                }
                // Assisted top turn: a quick thumb reversal while climbing high is the same intent as a right flick.
                if let AT = assistData {
                    if thumb, let s = inp.steer, st.inTube == 0 {
                        st.revLo = min(s, st.revLo + AT.reverseDecay)
                        if T == nil && swipe == 0 && st.setupT == 0 && st.floatT == 0 && up && hQ >= AT.autoFromHQ10
                            && s - st.revLo >= AT.reverseSteer && s > 0 {
                            T = tricks[2]; st.revLo = s; st.trAssist = 2
                        }
                    } else { st.revLo = 0 }
                }
                if assistData != nil && st.setupT > 0 {
                    // Already set up: another right flick changes nothing; any other flick takes over from the setup.
                    if swipe == 2 { T = nil } else if swipe != 0 { st.setupT = 0 }
                }
                if let AT = assistData, let t = T, t.t.code == 2, st.setupT == 0, st.inTube == 0 {
                    // Below the height where this turn would peak at the lip, and still climbing: carry on up the face
                    // (setup) and commit when the board gets there.
                    let start = AT.apexHQ10 * 64 - turnReach(tierFor(st.carry))
                    if st.hF < start - 64 && sinQ(st.ang) > 0 {
                        st.setupT = 1; st.setupH = start; if st.trAssist == 0 { st.trAssist = 1 }
                        ev.append(FreeEvent(type: "turn_setup", tick: st.tick, values: ["hQ10": hQ, "commitHQ10": idiv(start, 64), "auto": st.trAssist == 2 ? 1 : 0]))
                        T = nil
                    } else if st.trAssist == 0 { st.trAssist = 1 }
                }
                let aimUp = a >= F.air.minAng && a <= 512 - F.air.minAng
                // An up flick a little early is held: the board keeps climbing and launches when it gets to the lip.
                if swipe == 1 && aimUp && hQ >= F.air.flickFromHQ10 && hQ < F.air.minHQ10 {
                    if st.airWait == 0 { ev.append(FreeEvent(type: "air_queued", tick: st.tick, values: ["hQ10": hQ])) }
                    st.airWait = F.air.flickWaitTicks; st.bufT = 0; st.bufSwipe = 0
                }
                let floating = st.floatT > 0                                 // a flick takes over from a floater
                let flickAir = (swipe == 1 || st.airWait > 0) && hQ >= F.air.minHQ10 && (aimUp || floating)
                // Arriving at the lip fast while pushing up launches too, once per drop.
                var smoothAir = false
                if let s = inp.steer {
                    smoothAir = !flickAir && T == nil && !floating && thumb && s <= -F.autoAir.minPush && st.low == 1 && hQ >= F.autoAir.minHQ10 && st.v >= F.autoAir.minMmps && aimUp
                }
                if flickAir || T != nil { st.airWait = 0 }
                if flickAir || smoothAir {
                    st.airWait = 0
                    launchAir(&ev, hQ, smoothAir ? 1 : 0)
                } else if let T = T {
                    st.setupT = 0
                    startTrick(&ev, T, as: nameOverride, lowFace: lowFace)
                    moveStep(&ev, inp)                           // no frozen tick: the swing starts at once
                } else if st.setupT > 0, let AT = assistData {
                    // Setup: the board keeps its line up the face (no steering, the soft top edge still applies)
                    // while the body compresses; commit at the planned height, when the climb stalls, or when the
                    // heading has fallen out of the top-turn range.
                    let hBefore = st.hF
                    physics(0, st.dragging, Q10, Q10, nil, true)
                    st.setupT += 1
                    let na = normAng(st.ang)
                    if st.hF >= st.setupH || st.setupT > AT.setupMaxTicks || (st.setupT > 3 && st.hF - hBefore < AT.setupMinClimbHQ10 * 64)
                        || na < 30 || na > 482 {
                        st.setupT = 0
                        startTrick(&ev, tricks[2]!)                  // physics already moved the board this tick: the swing starts on the next
                    }
                } else if floating {
                    if live != 0 { ev.append(FreeEvent(type: "swipe_missed", tick: st.tick, values: ["swipe": live, "hQ10": hQ, "ang": a])) }
                    if thumb { st.relT = F.release.holdTicks }
                    floaterStep(&ev, inp)
                } else if st.airWait > 0 {
                    // Waiting for the lip: the thumb is not steering, and the soft top edge stands aside.
                    if thumb { st.relT = F.release.holdTicks }
                    physics(-1, st.dragging, Q10, Q10, nil, true)
                    st.airWait -= 1
                    if st.airWait == 0 { ev.append(FreeEvent(type: "swipe_missed", tick: st.tick, values: ["swipe": 1, "hQ10": hQ, "ang": a])) }
                } else {
                    if live != 0 { ev.append(FreeEvent(type: "swipe_missed", tick: st.tick, values: ["swipe": live, "hQ10": hQ, "ang": a])) }
                    var keep = false, driving = st.driveT > 0
                    if driving {
                        // After the regather: speed up down the face, holding the line unless the thumb asks firmly.
                        let n = rdiv(F.animations.boostMs * hz, 1000)
                        st.v = clampi(st.v + idiv(st.driveV, n), 0, F.vCapMmps)
                        st.driveT -= 1
                        if thumb && abs(inp.steer ?? 0) >= F.animations.takeoverSteer { driving = false }
                        else {
                            keep = true; if st.driveT == 0 { st.ret = F.slot.returnTicks }
                            // A turn that finished facing back comes round down the line as it drives.
                            if st.driveTurn != 0 { st.ang += clampi(normAng(st.driveAng - st.ang), -F.animations.driveTurnRate, F.animations.driveTurnRate) }
                        }
                    }
                    if thumb { st.relT = F.release.holdTicks }
                    else if !driving && st.relT > 0 && (inp.steer ?? 0) == 0 && lean == 0 && st.ret == 0 {
                        keep = true; st.relT -= 1
                        if st.relT == 0 && hQ > F.release.returnAboveHQ10 { st.ret = F.slot.returnTicks }   // high on the face: come back down
                    }
                    // Covered, the thumb moves the line less for the same movement.
                    // A lifted thumb is a released board, whatever steer it reports: the phone sends steer 0 with thumb 0,
                    // the bots and tapes nil. (Wave life only, so the reference replays keep their recorded meaning.)
                    let held = drive == nil || thumb || st.dragging != 0
                    releasedT = held ? 0 : releasedT + 1
                    let s2 = held ? inp.steer.map { st.inTube != 0 ? idiv($0 * F.tube.steerQ10, Q10) : $0 } : nil
                    physics(lean, st.dragging, Q10, Q10, keep ? nil : s2, keep)
                    // Floater: parked at the top with the thumb still asking for more.
                    let L = F.floater, A = F.autoAir, now = idiv(st.hF, 64)
                    if let s = inp.steer {
                        let airComing = thumb && s <= -A.minPush && st.low == 1 && st.v >= A.minMmps && now < A.minHQ10 && st.hF > h0
                        if st.floatReady != 0 && thumb && st.driveT == 0 && !airComing && s <= -L.minPush && now >= L.enterHQ10 && normAng(st.ang) >= L.minAng && st.v >= L.minMmps && st.inTube == 0 {
                            st.floatDwell += 1
                            if st.floatDwell >= L.dwellTicks {
                                st.floatReady = 0; st.floatDwell = 0; st.floatT = 1; st.ret = 0
                                ev.append(FreeEvent(type: "trick_started", tick: st.tick, name: "floater", tier: 0, text: "floater", values: ["ticks": L.rideTicks + L.dropTicks, "hQ10": now]))
                            }
                        } else { st.floatDwell = 0 }
                    } else { st.floatDwell = 0 }
                }
                if st.mode != .ride { st.bufSwipe = 0; st.bufT = 0; st.relT = 0; st.airWait = 0; st.floatDwell = 0; st.setupT = 0; st.upT = 0 }
                else if st.bufT > 0 { st.bufT -= 1; if st.bufT == 0 { st.bufSwipe = 0 } }
                if st.mode == .ride && st.setupT == 0 && st.trAssist != 0 && T == nil { st.trAssist = 0 }
            }
            // Pumping: going back and forth. Every time the heading swings back by minSwing is a stroke; a stroke
            // that follows the last one in rhythm adds speed, and a longer chain makes each one worth more.
            let FL = F.flow
            if rhythmOn {
                rhythmStep(&ev, inp)
            } else if st.mode == .ride && st.floatT == 0 && inp.thumb != 0 {
                st.flowT += 1
                if st.flowT > FL.windowTicks { st.flowN = 0; st.flowSide = 0 }
                let sv = inp.steer ?? 0                                      // what the thumb itself did since the last reversal
                if sv < st.flowLo { st.flowLo = sv }
                if sv > st.flowHi { st.flowHi = sv }
                let d = normAng(st.ang - st.flowExt)
                if st.flowDir == 0 {
                    if d >= FL.minSwing || d <= -FL.minSwing { st.flowDir = d > 0 ? 1 : -1; st.flowFrom = st.flowExt; st.flowExt = st.ang }
                } else if d * st.flowDir > 0 {
                    st.flowExt = st.ang                                      // still swinging the same way
                } else if -d * st.flowDir >= FL.minSwing {                   // swung back: a reversal
                    if st.flowSide >= FL.warmupReversals && st.flowT >= FL.minTicks && st.flowHi - st.flowLo >= FL.minSteerSwing {
                        st.flowN = min(st.flowN + 1, FL.maxLinks)
                        let swing = abs(normAng(st.flowExt - st.flowFrom))   // how wide this stroke was
                        let gain = idiv(idiv(keysAt(FL.gainBySwing, swing) * (Q10 + (st.flowN - 1) * FL.linkBonusQ10), Q10) * pushQ, Q10)
                        if pastPocket { st.momPend += gain * 8 } else { st.v = clampi(st.v + gain, 0, F.vCapMmps) }   // banks far ahead
                        st.nPumps += 1
                        ev.append(FreeEvent(type: "flow", tick: st.tick, values: ["links": st.flowN, "gainMmps": gain, "swing": swing]))
                    }
                    st.flowDir = -st.flowDir; st.flowFrom = st.flowExt; st.flowExt = st.ang; st.flowSide = min(st.flowSide + 1, FL.warmupReversals); st.flowT = 0; st.flowLo = sv; st.flowHi = sv
                }
            } else {
                st.flowDir = 0; st.flowFrom = st.ang; st.flowExt = st.ang; st.flowSide = 0; st.flowN = 0; st.flowT = 0
                st.flowLo = inp.steer ?? 0; st.flowHi = st.flowLo
            }
            if idiv(st.hF, 64) < F.rearmBelowHQ10 { st.armed = 1; if st.mode == .ride { st.low = 1; st.floatReady = 1 } }
            if st.mode != .air && idiv(st.hF, 64) > lipFall {
                ev.append(FreeEvent(type: "fell", tick: st.tick, text: st.mode == .move ? "started the turn too late and went over the top" : "went over the top without a trick"))
                finish(&ev, 4)
            }
            tubeStep(&ev)
        }
        // Carried speed: the recent peak, fading slowly, so the speed built in the bottom turn
        // is what a trick at the top is judged on.
        // Forward limit: the surfer cannot outrun the wave past this distance ahead of the white water.
        if st.mode != .done && st.s > st.foam + mmToUnits(F.limit.aheadMm) { st.s = st.foam + mmToUnits(F.limit.aheadMm) }
        st.carry = max(st.v, st.carry - F.carryFadeMmpsPerTick)
        if rhythmOn && st.mode != .done { momentumStep(&ev, inp, h0) }
        st.dA = normAng(st.ang - ang0); st.dH = st.hF - h0
        st.h = idiv(st.hF, 64); st.speedQ = idiv(st.v * 25600, F.vCapMmps)
        if st.mode != .done {
            if st.mode != .air && st.s <= st.foam - mmToUnits(F.foamGraceMm) {
                finish(&ev, sections[sectionAt(st.s, st.fSec)].isFinal ? 2 : 3)
            } else if st.s >= waveEnd {
                finish(&ev, 1)
            }
        }
        st.tick += 1
        return ev
    }
}
