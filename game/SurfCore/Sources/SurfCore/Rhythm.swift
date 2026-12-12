// Rhythm pumping and the momentum reserve (owner brief 2026-12-09, "Pumping mechanics, animation and momentum").
// On when FreeOptions.rhythmPump is set (the default) and data/free.json has "rhythm" and "momentum"; it then replaces
// the older flow pumping. Integer-only and fixed 60 Hz like the rest of FreeSim; every number is in the data.
//
// Pumping is read from the thumb itself, never from a button. Every time the steering turns back by minSteerSwing from
// its furthest point is an extreme; the time between two extremes is a half stroke. Small, steady back-and-forth drags
// link half strokes into a chain; two whole cycles of them (warmupHalves) say the player means it and pumping turns on.
// Steering is never delayed or changed by any of this: the detector only watches.
//
// Momentum is the energy the surfer has built (st.mom, 0..65536), kept apart from the board's speed this tick (st.v).
// It rises slowly, mostly from rhythmic pumping and landed maneuvers, sits still through ordinary surfing, and drops
// on real mistakes. It feeds back into the ride: it holds the board's trim speed up, softens the speed a maneuver
// costs, strengthens the drive out of it, and lifts the speed the next trick's power is judged on.

/// 65536 is a full momentum reserve.
public let MOM_MAX = 65536

extension FreeSim {
    /// Momentum as 0..1024.
    public var momentumQ10: Int { idiv(st.mom * Q10, MOM_MAX) }

    /// The board speed (mm/s) the current reserve stands for.
    public var momentumSpeed: Int { keysAt(F.momentum!.speedByMomQ10, momentumQ10) }

    /// The animation's pump cycle: weight 0..1 and phase 0..1 (0 = top of the pump, 0.5 = bottom). Drawing only.
    public var pumpCycle: (weight: Double, phase: Double) {
        (Double(st.pW) / Double(Q10), Double(st.pPhase) / 65536)
    }

    // MARK: - Detection

    /// One tick of the rhythm detector, the animation phase and the release of pumped speed. Runs after the ride's
    /// steering and physics for the tick.
    func rhythmStep(_ ev: inout [FreeEvent], _ inp: FreeInput) {
        let R = F.rhythm!
        let riding = st.mode == .ride && st.floatT == 0 && st.inTube == 0 && inp.thumb != 0 && st.airWait == 0
        let sv = inp.steer ?? 0
        if !riding {
            if st.pOn != 0 { pumpOff(&ev, st.mode == .move || st.mode == .air || st.floatT > 0 ? "maneuver" : st.inTube != 0 ? "barrel" : "lifted") }
            st.pCount = 0; st.pMiss = 0; st.pDir = 0; st.pExtS = sv; st.pExtT = st.tick; st.pPrevExtS = sv; st.pPrevExtT = st.tick
            st.pAngLo = st.ang; st.pAngHi = st.ang; st.pLastT = 0; st.pFrantic = 0
        } else {
            st.pLastT += 1
            if st.ang < st.pAngLo { st.pAngLo = st.ang }
            if st.ang > st.pAngHi { st.pAngHi = st.ang }
            if st.pDir == 0 {
                // No direction yet: the first move of minSteerSwing either way from where the thumb was starts one.
                if sv >= st.pExtS + R.minSteerSwing || sv <= st.pExtS - R.minSteerSwing {
                    st.pDir = sv > st.pExtS ? 1 : -1
                    st.pPrevExtS = st.pExtS; st.pPrevExtT = st.pExtT; st.pExtS = sv; st.pExtT = st.tick
                } else if st.pLastT > R.maxHalfTicks {
                    st.pExtS = sv; st.pExtT = st.tick; st.pLastT = 0     // a still thumb: the anchor follows it
                }
            } else if (sv - st.pExtS) * st.pDir > 0 {
                st.pExtS = sv; st.pExtT = st.tick                          // still going the same way
            } else if (st.pExtS - sv) * st.pDir >= R.minSteerSwing {
                extreme(&ev, R, sv)                                        // turned back: the last furthest point was an extreme
            }
            // This half sweeps much further than a pump (a jump or a slide alike): a turn has started.
            // Hand over now, not at the next extreme.
            if st.pOn != 0 && st.pDir != 0 && abs(st.pExtS - st.pPrevExtS) > R.maxSteerSwing { st.pCount = 0; pumpOff(&ev, "turn") }
            // The rhythm stopped: no extreme for a couple of strokes.
            let half = max(1, st.pHalfQ4 >> 4)
            if st.pOn != 0 && st.pLastT > max(R.exitMinTicks, idiv(half * R.exitHalfQ10, Q10)) { pumpOff(&ev, "stopped") }
            if st.pOn == 0 && st.pCount > 0 && st.pLastT > 2 * R.maxHalfTicks { st.pCount = 0 }
        }
        // Animation phase: runs at the cadence between extremes (each extreme pulls it into line, see extreme()).
        if st.pHalfQ4 > 0 { st.pPhase = (st.pPhase + idiv(32768 * 16, max(st.pHalfQ4, 16 * R.minHalfTicks))) & 65535 }
        // Its weight: full while pumping, a hint while the chain is building, fading when a stroke is overdue.
        let half = max(1, st.pHalfQ4 >> 4)
        var want = st.pOn != 0 ? Q10 : (riding && st.pCount >= 2 ? R.warmupWeightQ10 : 0)
        if want > 0 && st.pLastT > idiv(half * 3, 2) { want = 0 }
        st.pW = clampi(st.pW + clampi(want - st.pW, -R.fadeOutPerTick, R.fadeInPerTick), 0, Q10)
        // Pumped speed goes into the board over the next few ticks: gradual acceleration, never a jump.
        if st.pDrive > 0 {
            if st.mode == .air { st.pDrive = 0 }
            else {
                let r = min(st.pDrive, max(1, idiv(st.pDrive * R.releaseQ10, Q10)))
                st.pDrive -= r
                // Riding zone: a stroke's drive is speed inside the zone; past it more and more of it is banked as
                // maneuver energy (the momentum reserve) instead of carrying the board away from the pocket.
                if let Z = zone, let M = F.momentum {
                    // Free movement: pumping is drive down the line (space ahead of the pocket) for longer before it banks.
                    let pay = idiv(r * keysAt(fm?.pumpSpeedQ10ByAheadMm ?? Z.pumpSpeedQ10ByAheadMm, unitsToMm(st.s - st.foam) - driveLead), Q10)
                    st.momPend += idiv(idiv((r - pay) * 8 * M.perStrokeQ10, Q10) * Z.pumpBankQ10, Q10)
                    st.v = clampi(st.v + pay, 0, F.vCapMmps)
                }
                // Without the zone (build 5 spacing): far out ahead of the pocket the board can't use more speed, so
                // the stroke banks it in the momentum reserve for the next turn, at the rate a stroke charges it.
                else if pastPocket { st.momPend += r * 8 }
                else { st.v = clampi(st.v + r, 0, F.vCapMmps) }
            }
        }
        // Thrashing the board side to side scrubs speed instead of making it (brief 1.8: no reward for spam).
        // Only while a frantic streak is live, and never below scrubFloorMmps, so it reads as a stall, not a stop.
        if let scrub = R.franticScrubPerS, st.pFrantic >= 3, st.pLastT <= R.minHalfTicks, st.mode != .air {
            let floor = R.scrubFloorMmps ?? 5000
            if st.v > floor { st.v = max(floor, st.v - max(1, scrub / 60)) }
        }
    }

    /// The thumb turned back: (pExtS, pExtT) was the furthest point of this half stroke.
    func extreme(_ ev: inout [FreeEvent], _ R: FreeData.Rhythm, _ sv: Int) {
        let half = st.pExtT - st.pPrevExtT, amp = abs(st.pExtS - st.pPrevExtS), rail = st.pAngHi - st.pAngLo
        let bottom = st.pDir > 0                                       // steering furthest down the face: the bottom of the pump
        let halfQ4 = half * 16
        var linked = false
        if half < R.minHalfTicks {
            // Frantic: faster than a board can be pumped. Pays nothing and breaks the chain.
            // One quick flick of the thumb is a correction; three in a row is spam, and that costs momentum.
            st.pFrantic += 1; st.pCount = 0
            if st.pOn != 0 { st.pMiss += 1 }
            if st.pFrantic >= 3 {
                momentumLose(&ev, F.momentum!.franticLoss, "frantic")
                ev.append(FreeEvent(type: "pump_frantic", tick: st.tick, values: ["halfTicks": half]))
            }
        } else if amp > R.maxSteerSwing {
            st.pFrantic = 0
            // A big sweep of the thumb is a turn, not a pump: pumping hands over to it at once.
            st.pCount = 0
            if st.pOn != 0 { pumpOff(&ev, "turn") }
        } else if half > R.maxHalfTicks || amp < (R.minPumpSwing ?? R.minSteerSwing) {
            // Ordinary steering. This extreme can start a new chain.
            st.pFrantic = 0
            st.pCount = 1; st.pHalfQ4 = halfQ4
            if st.pOn != 0 { st.pMiss += 1 }
        } else if st.pCount == 0 {
            st.pFrantic = 0
            st.pCount = 1; st.pHalfQ4 = halfQ4
        } else {
            st.pFrantic = 0
            let tol = (st.pOn != 0 ? R.holdTolQ10 : R.tolQ10) + tolBonus
            if abs(halfQ4 - st.pHalfQ4) * Q10 <= tol * st.pHalfQ4 {
                linked = true
                st.pCount = min(st.pCount + 1, 64); st.pMiss = 0
                st.pHalfQ4 += idiv((halfQ4 - st.pHalfQ4) * R.periodFollowQ10, Q10)
            } else if st.pOn != 0 {
                st.pMiss += 1                                              // a stumble: pumping survives one
                st.pHalfQ4 += idiv(halfQ4 - st.pHalfQ4, 2)
            } else {
                st.pCount = 1; st.pHalfQ4 = halfQ4                         // a new cadence: start counting again
            }
        }
        // Back into a rhythm soon after a turn, the intent is already known: fewer halves to pick it up again.
        if st.pOn == 0 && st.pCount >= (st.pSince <= R.resumeTicks ? R.resumeHalves : R.warmupHalves) {
            st.pOn = 1
            ev.append(FreeEvent(type: "pump_on", tick: st.tick, values: ["halfTicks": st.pHalfQ4 >> 4]))
        }
        if st.pOn != 0 && st.pMiss >= R.missesToStop { pumpOff(&ev, "rhythm") }
        if linked { stroke(&ev, R, half: half, rail: rail, bottom: bottom) }
        // Pull the animation phase toward where this extreme says it is, without restarting it.
        if st.pHalfQ4 > 0 {
            let at = (bottom ? 32768 : 0) + idiv((st.tick - st.pExtT) * 32768 * 16, max(st.pHalfQ4, 16))
            var d = (at - st.pPhase) & 65535
            if d >= 32768 { d -= 65536 }
            st.pPhase = (st.pPhase + idiv(d * R.phaseLockQ10, Q10)) & 65535
        }
        st.pPrevExtS = st.pExtS; st.pPrevExtT = st.pExtT
        st.pDir = -st.pDir; st.pExtS = sv; st.pExtT = st.tick
        st.pAngLo = st.ang; st.pAngHi = st.ang; st.pLastT = 0
    }

    /// What one linked half stroke is worth here and now, in mm/s, and where it goes.
    func strokeValue(_ R: FreeData.Rhythm, half: Int, rail: Int) -> (mmps: Int, quality: Int) {
        if st.hF < 0 { return (0, 0) }                                // nothing to push against on the flats
        let hQ = idiv(st.hF, 64), gapMm = unitsToMm(st.s - st.foam)
        let sec = sections[sectionAt(st.s, st.fSec)]
        // quality: what the player controls (rhythm and rail); the rest is where and on what they are pumping
        let quality = idiv(keysAt(R.railBySwing, rail) * keysAt(R.cadenceByHalfTicks, half), Q10)
        var g = idiv(R.strokeMmps * quality, Q10)
        for q in [keysAt(R.faceByHQ10, hQ), keysAt(R.powerByFoamDistanceMm, gapMm), keysAt(R.powerBySectionQ10, sec.power),
                  keysAt(R.powerByWaveMm, wave.heightMm), keysAt(R.gainBySpeedQ10, idiv(st.v * Q10, max(1, F.vCapMmps))), pumpQ, techQ] {
            g = idiv(g * max(0, q), Q10)
        }
        if st.pOn == 0 { g = idiv(g * R.warmupPayQ10, Q10) }
        return (g, quality)
    }

    func stroke(_ ev: inout [FreeEvent], _ R: FreeData.Rhythm, half: Int, rail: Int, bottom: Bool) {
        let (g, quality) = strokeValue(R, half: half, rail: rail)
        st.pDrive += g; st.pStrokes += 1; st.nPumps += 1; st.pQ = quality
        if g > 0 { st.momPend += idiv(g * 8 * F.momentum!.perStrokeQ10, Q10) }
        ev.append(FreeEvent(type: "pump_stroke", tick: st.tick, values: ["gainMmps": g, "halfTicks": half, "rail": rail, "quality": quality,
                                                                         "on": st.pOn, "links": st.pCount, "bottom": bottom ? 1 : 0]))
    }

    func pumpOff(_ ev: inout [FreeEvent], _ reason: String) {
        st.pOn = 0; st.pCount = 0; st.pMiss = 0; st.pSince = 0
        st.momRetain = max(st.momRetain, F.momentum!.pumpRetainTicks)
        ev.append(FreeEvent(type: "pump_off", tick: st.tick, text: reason, values: ["strokes": st.pStrokes]))
    }

    // MARK: - Momentum

    func momentumLose(_ ev: inout [FreeEvent], _ amount: Int, _ reason: String) {
        let lost = min(st.mom, amount)
        st.mom -= lost; st.momPend = 0
        ev.append(FreeEvent(type: "momentum_lost", tick: st.tick, text: reason, values: ["lost": lost, "mom": st.mom]))
    }

    /// One tick of the reserve, after the board has moved. `h0` is the height the tick started at.
    func momentumStep(_ ev: inout [FreeEvent], _ inp: FreeInput, _ h0: Int) {
        let M = F.momentum!
        if st.mode == .air && st.pOn != 0 { pumpOff(&ev, "maneuver") }
        if st.pOn == 0 && st.pSince < 100_000 { st.pSince += 1 }
        // The barrel: covered, the reserve is held; a clean exit adds to it, a fall in there costs it.
        for e in ev {
            if e.type == "tube_exited" { st.momPend += M.tubeExitGain; st.momRetain = max(st.momRetain, M.retainTicks) }
            if e.type == "tube_fall" { momentumLose(&ev, M.tubeFallLoss, "barrel") }
        }
        // Gains arrive gradually, and count for less as the reserve fills.
        if st.momPend > 0 {
            let r = min(st.momPend, max(1, idiv(st.momPend * M.releaseQ10, Q10)))
            st.momPend -= r
            st.mom = min(MOM_MAX, st.mom + idiv(r * keysAt(M.gainByMomQ10, momentumQ10), Q10))
        }
        st.vAvg += idiv(st.v - st.vAvg, max(1, M.avgTicks))
        let onFace = st.hF >= 0, riding = st.mode == .ride && st.inTube == 0
        let ms = momentumSpeed
        if riding && onFace {
            // Connected to the board's real speed, through an average and a dead zone so a single carve moves nothing.
            if st.vAvg > ms + M.bandMmps {
                st.momPend += idiv((st.vAvg - ms - M.bandMmps) * M.fromSpeedPerS, 1000 * hz)
            } else if st.vAvg < ms - M.bandMmps && st.momRetain == 0 {
                st.mom -= idiv((ms - M.bandMmps - st.vAvg) * M.lossPerS, 1000 * hz)
            }
            // The reserve holds the trim line's speed up (not the climb: gravity still takes its share going up).
            let a = normAng(st.ang)
            if a >= -256 && a <= 64 && st.v < ms - M.bandMmps && unitsToMm(st.s - st.foam) <= F.assist.farMm && !pastPocket {
                st.v = min(F.vCapMmps, st.v + max(1, idiv((ms - M.bandMmps - st.v) * M.sustainPerS, 1000 * hz)))
            }
        }
        if st.momRetain > 0 { st.momRetain -= 1 }
        else if st.pOn == 0 && st.inTube == 0 { st.mom -= idiv(M.decayPerS, hz) }
        if st.dragging != 0 { st.mom -= idiv(M.dragLossPerS, hz) }
        st.mom = clampi(st.mom, 0, MOM_MAX)
        // Mistakes, each once until it is put right. Stalling or running onto the flats with the thumb relaxed (resting
        // still or lifted) is the wave's doing, not a committed mistake: it costs relaxedLossQ10 of the full amount
        // (Jack 2026-12-09: don't punish briefly releasing the thumb; wave life decides when the ride is over).
        let committed = inp.drag != 0 || (inp.thumb != 0 && abs(inp.steer ?? 0) > (M.stillSteer ?? 12))   // dragging a rail is a choice too
        let lossQ10 = committed ? Q10 : (M.relaxedLossQ10 ?? Q10)
        if riding && onFace && st.v < M.stallMmps {
            if st.momArm & 1 != 0 { st.momArm &= ~1; momentumLose(&ev, idiv(M.stallLoss * lossQ10, Q10), "stall") }
        } else if st.v > M.stallMmps + 1500 { st.momArm |= 1 }
        if st.mode != .air && st.hF < 0 && h0 >= 0 {
            if st.momArm & 2 != 0 { st.momArm &= ~2; momentumLose(&ev, idiv(M.flatsLoss * lossQ10, Q10), "flats") }
        } else if st.hF > 64 * 160 { st.momArm |= 2 }
        let gap = unitsToMm(st.s - st.foam)
        if st.mode != .air && gap < M.foamNearMm {
            if st.momArm & 4 != 0 { st.momArm &= ~4; momentumLose(&ev, M.foamLoss, "foam") }
        } else if gap > 2 * M.foamNearMm { st.momArm |= 4 }
        // The speed the next trick's power is judged on leans toward the reserve's speed.
        st.carry = max(st.carry, min(ms, st.v + M.carryLeadMmps))
    }

    /// A maneuver keeps more of its speed the more momentum is behind it.
    func momentumKeep(_ keep: Int) -> Int {
        let M = F.momentum!
        return keep + idiv(idiv((Q10 - keep) * momentumQ10, Q10) * M.keepQ10, Q10)
    }

    /// Starting a maneuver spends a little of the reserve.
    func momentumSpend() { st.mom = max(0, st.mom - F.momentum!.trickCost) }

    /// The drive out of a maneuver, stronger with momentum behind it.
    func momentumDrive(_ boost: Int) -> Int {
        if pastPocket { return boost }                 // far ahead of the pocket the reserve adds no speed
        return boost + idiv(idiv(boost * momentumQ10, Q10) * F.momentum!.driveQ10, Q10)
    }

    /// Bottom-turn drive: a turn up the face from low on it pulls more out of the wave with momentum behind it.
    /// With the pocket drive on: the board is more than momentum.bankBeyondMm past the drive's lead.
    /// How far past the pocket's lead pumping banks into the reserve instead of the board (free movement leaves more room).
    public var bankBeyondMm: Int? { fm?.bankBeyondMm ?? F.momentum?.bankBeyondMm }
    var pastPocket: Bool {
        guard rhythmOn, driveLead > 0, let b = bankBeyondMm else { return false }
        return unitsToMm(st.s - st.foam) > driveLead + b
    }
    func momentumCharge(_ dv: Int) -> Int { pastPocket ? dv : dv + idiv(idiv(dv * momentumQ10, Q10) * F.momentum!.chargeQ10, Q10) }

    /// A landed maneuver: momentum carries through and is held for a moment.
    func momentumLanded(_ tier: Int) {
        let M = F.momentum!
        st.momPend += M.landGain[clampi(tier, 0, M.landGain.count - 1)]
        st.momRetain = max(st.momRetain, M.retainTicks)
    }
}
