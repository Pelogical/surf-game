// Daily goals (3 a day from data/progression.json `dailyGoals`) and Career challenges (data/contests.json
// `challenges`). Both read raw wave scores, never the multiplied session score, and never count in Practice.
import Foundation

public struct DailyState: Codable, Equatable {
    public var day: Int
    public var goals: [String]
    public var progress: [String: Int]
    public var done: [String]
}

public enum DailyGoals {
    /// Days since 1 January 2001 in `calendar`'s time zone, so goals change at local midnight.
    public static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// The goals for `day`: the same all day, different each day, never one that needs a tier the player can't reach.
    public static func pick(day: Int, rules: ProgressionRules, maxTier: Int) -> [DailyGoal] {
        var pool = rules.dailyGoals.pool.filter { ($0.goal.minBreakTier ?? 1) <= maxTier }
        var rng = SplitMix64(seed: UInt64(truncatingIfNeeded: day) &* 0x9E37_79B9_7F4A_7C15 ^ 0xDA11_60A1)
        var out: [DailyGoal] = []
        while out.count < rules.dailyGoals.count, !pool.isEmpty {
            out.append(pool.remove(at: rng.nextInt(pool.count)))
        }
        return out
    }
}

extension Goal {
    /// How far one ride moves this goal from `current`. Wave-scoped goals must be met on a single wave.
    func advance(_ current: Int, ride: RideReport, streakStep: Int, heats: Int = 0) -> Int {
        if let cls = boardClass, cls != ride.boardClass, kind != "heats" { return current }
        let clean = ride.outcome == "completed" || ride.outcome == "closeout" || ride.outcome == "kick_out"
        let thisWave: Int
        switch kind {
        case "waves_ridden": thisWave = heats > 0 ? 0 : 1
        case "waves_at_least": thisWave = heats == 0 && ride.scoreMilli >= (scoreMilli ?? 0) ? 1 : 0
        case "clean_finishes": thisWave = heats == 0 && clean ? 1 : 0
        case "maneuvers": thisWave = heats > 0 ? 0 : (ride.maneuvers[maneuver ?? ""] ?? 0)
        case "barrels": thisWave = heats > 0 ? 0 : ride.barrels
        case "set_waves": thisWave = heats == 0 && ride.setWave ? 1 : 0
        case "heats": thisWave = heats
        case "streak_step": return max(current, streakStep)
        default: thisWave = 0
        }
        return scope == "wave" ? max(current, thisWave) : current + thisWave
    }
}

extension PlayerProfile {
    /// Today's goals, picking a new set when the day changes.
    public mutating func dailyGoals(day: Int, rules: ProgressionRules, campaign: CampaignRules? = nil) -> [DailyGoal] {
        var p = prog
        if p.daily?.day != day {
            let maxTier = campaign.map { highestClearedTier($0) } ?? 1
            p.daily = DailyState(day: day, goals: DailyGoals.pick(day: day, rules: rules, maxTier: max(1, maxTier)).map(\.id),
                                 progress: [:], done: [])
            progress = p
        }
        let ids = prog.daily?.goals ?? []
        return ids.compactMap { id in rules.dailyGoals.pool.first { $0.id == id } }
    }

    /// Counts a ride (or a finished heat) toward today's goals and pays any it completes.
    mutating func countGoals(_ ride: RideReport, mode: PlayMode, streakStep: Int, breakTier: Int, day: Int,
                             rules: ProgressionRules, heats: Int = 0) -> Payout {
        guard mode != .practice else { return Payout(newLevel: level) }
        let goals = dailyGoals(day: day, rules: rules)
        var p = prog
        guard var d = p.daily else { return Payout(newLevel: level) }
        var finished: [String] = []
        for g in goals where !d.done.contains(g.id) {
            if let t = g.goal.minBreakTier, breakTier < t { continue }
            let now = g.goal.advance(d.progress[g.id] ?? 0, ride: ride, streakStep: streakStep, heats: heats)
            d.progress[g.id] = min(now, g.goal.target)
            if now >= g.goal.target { d.done.append(g.id); finished.append(g.id) }
        }
        p.daily = d
        progress = p
        var out = Payout(newLevel: level)
        for id in finished {
            coins += rules.dailyGoals.coinsEach
            out = out.merged(addXP(rules.dailyGoals.xpEach, rules: rules))
            out.coins += rules.dailyGoals.coinsEach
            out.grants.append(.dailyGoal(id))
        }
        return out
    }

    /// Counts a Free Surf ride at `breakId` toward that Career stop's challenges and pays any it completes.
    mutating func countChallenges(_ ride: RideReport, at breakId: String, streakStep: Int, career: CareerRules,
                                  rules: ProgressionRules) -> Payout {
        var out = Payout(newLevel: level)
        guard let b = career.campaign.breaks.first(where: { $0.id == breakId }), isUnlocked(breakId, campaign: career.campaign)
        else { return out }
        var p = prog
        var finished: [Challenge] = []
        for c in career.contests.challenges.breaks[breakId] ?? [] where !p.career.challengesDone.contains(c.id) {
            let now = c.goal.advance(p.career.challengeProgress[c.id] ?? 0, ride: ride, streakStep: streakStep)
            p.career.challengeProgress[c.id] = min(now, c.goal.target)
            if now >= c.goal.target { p.career.challengesDone.append(c.id); finished.append(c) }
        }
        progress = p
        for c in finished {
            out = out.merged(addXP(career.contests.challenges.xp(tier: b.tier), rules: rules))
            out.grants.append(.challenge(c.id))
        }
        return out
    }

    /// Progress on one challenge, 0...target.
    public func challengeProgress(_ id: String) -> Int { prog.career.challengeProgress[id] ?? 0 }
    public func isChallengeDone(_ id: String) -> Bool { prog.career.challengesDone.contains(id) }
}
