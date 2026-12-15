// The continuous Free Surf loop (owner 2026-12-08): no results screen between waves, a streak that is the mode's
// signature, session totals, set waves at streak milestones. Rules in data/progression.json `streak`:
// finish clean at 5.0+ grows a step; clean under 5.0, a kick-out, a missed takeoff or a passed wave holds; a wipeout,
// being caught inside, a fall in the barrel or quitting mid-wave resets to x1, and that wave's points count raw.
// No streak in Practice (or in Career contests, which use Heat).
import Foundation

public struct FreeSurfSession: Codable, Equatable {
    public enum StreakChange: String, Codable { case grew, held, reset, none }

    /// What one wave did, for the floating score card.
    public struct WaveResult: Equatable {
        public let scoreMilli: Int
        /// What the wave added to the session score (raw on a reset).
        public let sessionPointsMilli: Int
        public let stepBefore: Int
        public let stepAfter: Int
        public let change: StreakChange
        public let payout: Payout
        /// True when the next wave is a set wave.
        public let setWaveNext: Bool
        /// Daily goals and challenges this wave completed (also in payout.grants).
        public var completed: [Grant] { payout.grants.filter { if case .dailyGoal = $0 { return true }; if case .challenge = $0 { return true }; return false } }
    }

    public struct Summary: Equatable {
        public let waves: Int
        public let sessionScoreMilli: Int
        public let bestWaveMilli: Int
        public let bestTwoMilli: Int
        public let longestStep: Int
        public let xp: Int
        public let coins: Int
        public let goalsDone: Int
        public let setWaves: Int
    }

    public let breakId: String
    /// The tier the break pays at (its Career tier, or the highest cleared tier for a pass-only break).
    public let payTier: Int
    public let practice: Bool
    /// The day number daily goals count toward (`DailyGoals.dayNumber`).
    public let day: Int

    public private(set) var step = 0
    /// Waves that grew the streak since it last reset. Every Nth brings a set wave.
    public private(set) var growsSinceReset = 0
    public private(set) var nextIsSetWave = false
    public private(set) var sessionScoreMilli = 0
    public private(set) var waves = 0
    public private(set) var bestWaveMilli = 0
    public private(set) var secondWaveMilli = 0
    public private(set) var longestStep = 0
    public private(set) var xp = 0
    public private(set) var coins = 0
    public private(set) var goalsDone = 0
    public private(set) var setWaves = 0
    public private(set) var ended = false

    public init(breakId: String, payTier: Int, practice: Bool = false, day: Int) {
        self.breakId = breakId; self.payTier = payTier; self.practice = practice; self.day = day
    }

    /// Starts a session at `breakId`, paying at its Career tier (or at the highest cleared tier if Career has not
    /// opened it, so an All Breaks pass cannot farm a high tier's pay).
    public static func start(at breakId: String, profile: PlayerProfile, campaign: CampaignRules?, practice: Bool = false,
                             day: Int = DailyGoals.dayNumber(Date())) -> FreeSurfSession {
        FreeSurfSession(breakId: breakId, payTier: campaign.map { profile.payTier(at: breakId, campaign: $0) } ?? 1,
                        practice: practice, day: day)
    }

    /// The streak label for the HUD chip (x1 ... x5).
    public func label(_ rules: ProgressionRules) -> String { rules.streak.labels[rules.streak.clamp(step)] }

    /// The session score multiplier (permille) the next wave rides at.
    public func sessionMultiplier(_ rules: ProgressionRules) -> Int { rules.streak.sessionScorePermille[rules.streak.clamp(step)] }

    /// Ends a ride: pays it, moves the streak, counts goals, challenges, mastery and records.
    @discardableResult
    /// With `packs`, a Free Surf wave also rolls the earned free-pack chance (data/packs.json earnedChance); a hit is a
    /// `.packCredit` grant the pack flow opens.
    /// With `pays: false` (product scope 2026-12-11: XP, coins, goals, challenges and packs paused) the wave still
    /// scores, moves the streak and counts in the session totals, but the profile is not touched at all.
    public mutating func finish(_ ride: RideReport, profile: inout PlayerProfile, rules: ProgressionRules,
                                career: CareerRules? = nil, packs: PackRules? = nil, pays: Bool = true) -> WaveResult {
        let S = rules.streak
        let before = step
        var r = ride
        r.setWave = r.setWave || nextIsSetWave
        let wasSet = r.setWave
        nextIsSetWave = false

        var change: StreakChange
        if practice { change = .none }
        else if S.reset.contains(ride.outcome) { change = .reset }
        else if S.grow.contains(ride.outcome) && ride.scoreMilli >= S.growAtScoreMilli { change = .grew }
        else { change = .held }

        let mult = change == .reset || practice ? 1000 : S.sessionScorePermille[S.clamp(before)]
        let points = max(0, ride.scoreMilli) * mult / 1000
        // A reset pays raw (x1); otherwise the wave pays at the streak it was ridden on.
        var payout = !pays ? Payout(newLevel: profile.level)
            : profile.pay(r, context: PayContext(mode: practice ? .practice : .free, breakTier: payTier,
                                                 streakStep: change == .reset ? 0 : before), rules: rules)
        switch change {
        case .grew:
            step = S.clamp(step + 1)
            growsSinceReset += 1
            if S.setWaveEveryGrowingWaves > 0, growsSinceReset % S.setWaveEveryGrowingWaves == 0 { nextIsSetWave = true }
        case .reset:
            step = 0; growsSinceReset = 0
        case .held, .none:
            break
        }

        if !practice && pays {
            payout = payout.merged(profile.countGoals(r, mode: .free, streakStep: step, breakTier: payTier, day: day, rules: rules))
            if let c = career { payout = payout.merged(profile.countChallenges(r, at: breakId, streakStep: step, career: c, rules: rules)) }
            if let pr = packs, change != .reset, let id = profile.rollEarnedPack(scoreMilli: ride.scoreMilli, rules: pr) {
                var p = profile.prog; p.packCredits[id, default: 0] += 1; profile.progress = p
                payout = payout.merged(Payout(newLevel: profile.level, grants: [.packCredit(id, count: 1)]))
            }
            var p = profile.prog
            p.bestStreak[breakId] = max(p.bestStreak[breakId] ?? 0, step)
            profile.progress = p
        }

        waves += 1
        sessionScoreMilli += points
        if ride.scoreMilli > bestWaveMilli { secondWaveMilli = bestWaveMilli; bestWaveMilli = ride.scoreMilli }
        else if ride.scoreMilli > secondWaveMilli { secondWaveMilli = ride.scoreMilli }
        longestStep = max(longestStep, step)
        xp += payout.xp; coins += payout.coins
        if wasSet { setWaves += 1 }
        goalsDone += payout.grants.filter { if case .dailyGoal = $0 { return true }; return false }.count
        return WaveResult(scoreMilli: ride.scoreMilli, sessionPointsMilli: points, stepBefore: before, stepAfter: step,
                          change: change, payout: payout, setWaveNext: nextIsSetWave)
    }

    /// A missed takeoff or a wave let through: the streak holds and nothing is paid.
    public mutating func skip() {}

    /// Quitting mid-wave counts as a wipeout: the streak resets.
    public mutating func quitMidWave() { step = 0; growsSinceReset = 0; nextIsSetWave = false }

    /// Ends the session (Session End screen) and saves the break's best session score.
    public mutating func end(profile: inout PlayerProfile, keepRecords: Bool = true) -> Summary {
        if !ended, !practice, keepRecords {
            var p = profile.prog
            p.bestSessionScoreMilli[breakId] = max(p.bestSessionScoreMilli[breakId] ?? 0, sessionScoreMilli)
            profile.progress = p
        }
        ended = true
        return Summary(waves: waves, sessionScoreMilli: sessionScoreMilli, bestWaveMilli: bestWaveMilli,
                       bestTwoMilli: bestWaveMilli + secondWaveMilli, longestStep: longestStep, xp: xp, coins: coins,
                       goalsDone: goalsDone, setWaves: setWaves)
    }
}

extension Payout {
    /// This payout plus another (XP, coins, levels and grants).
    public func merged(_ o: Payout) -> Payout {
        Payout(xp: xp + o.xp, coins: coins + o.coins, levelsGained: levelsGained + o.levelsGained,
               newLevel: max(newLevel, o.newLevel), grants: grants + o.grants)
    }
}
