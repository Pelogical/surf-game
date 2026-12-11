// A deterministic day-by-day model of a player, run through the real rules in this package (pay, streaks, daily goals,
// challenges, heats against seeded rivals, level track, earned boards, Legend levels). It measures pacing against the
// targets in progression_proposal_v2.json. The player model (waves an hour, score spread, wipeouts, skill growth) is
// the same crude model as the design simulations and must be re-fitted with TestFlight data. Every break is treated as
// playable here so the whole tour can be measured.
import Foundation

public struct PacingSim {
    public struct Player {
        public let name: String
        public let minutesPerDay: Int
        public let firstDayMinutes: Int
        /// Token order: repeated round-robin through these stat ids.
        public let build: [String]

        public init(name: String, minutesPerDay: Int, firstDayMinutes: Int, build: [String] = ["technique", "stoke", "style"]) {
            self.name = name; self.minutesPerDay = minutesPerDay; self.firstDayMinutes = firstDayMinutes; self.build = build
        }

        public static let casual = Player(name: "casual", minutesPerDay: 15, firstDayMinutes: 30)
        public static let regular = Player(name: "regular", minutesPerDay: 30, firstDayMinutes: 40)
        public static let core = Player(name: "core", minutesPerDay: 60, firstDayMinutes: 60)
    }

    /// A reward the player saw, at minute of play.
    public struct Event: Equatable {
        public let minute: Double
        public let day: Int
        public let what: String
        /// Counts toward reward density (levels, boards, items, breaks, contests, challenges, mastery, perks).
        public let major: Bool
    }

    public struct Report {
        public let player: String
        public var firstDayAtLevel: [Int: Int] = [:]
        public var clearDay: [String: Int] = [:]
        public var heatsByTier: [Int: (entered: Int, cleared: Int)] = [:]
        public var firstAttemptClears: [Int: (tries: Int, cleared: Int)] = [:]
        public var minutesToCap: Double?
        public var coinsAtCap: Int?
        public var coinsAtEnd = 0
        public var legendLevelsAtEnd = 0
        public var events: [Event] = []
        public var bestStreakSeen = 0
        /// The day the last stop the run could play was cleared.
        public var tourDoneDay: Int?

        /// Longest stretch of play (minutes) with no major reward between `from` and `to` minutes.
        /// With `packs`, free packs (level track, earned chance) count as rewards too.
        public func longestGap(from: Double, to: Double, packs: Bool = false) -> Double {
            let ts = events.filter { ($0.major || (packs && $0.what.hasPrefix("pack "))) && $0.minute >= from && $0.minute <= to }.map(\.minute)
            let pts = [from] + ts + [to]
            return zip(pts, pts.dropFirst()).map { $1 - $0 }.max() ?? (to - from)
        }

        public func majors(from: Double, to: Double) -> Int { events.filter { $0.major && $0.minute >= from && $0.minute <= to }.count }
    }

    public let rules: ProgressionRules
    public let career: CareerRules
    public let wavesPerHour: Double
    /// Riding styles the model buys and wears (Style rank needed, coins): the economy thread owns the real list and
    /// prices; these are the v2 proposal's, so style mastery and purchases show up in reward density.
    public var styles: [(id: String, styleRank: Int, coins: Int)] = [
        ("groundswell", 1, 1500), ("low_pro", 1, 2000), ("drift", 2, 2500), ("long_line", 2, 3000),
        ("heavy_rail", 3, 3500), ("pit_rat", 4, 4000), ("fly_line", 5, 4500), ("heat_mode", 6, 5000)]

    /// With pack rules, Free Surf waves roll the earned free-pack chance as the app does.
    public var packs: PackRules?
    /// Only Career stops playable in this build (the launch scope); false plays every stop as if built.
    public var playableOnly = false

    public init(rules: ProgressionRules, career: CareerRules, wavesPerHour: Double = 50) {
        self.rules = rules; self.career = career; self.wavesPerHour = wavesPerHour
    }

    /// Runs `days` days for `player` with `seed`.
    public func run(_ player: Player, days: Int, seed: UInt64 = 3) -> Report {
        var rng = SplitMix64(seed: seed)
        var n = 0
        var me = PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: seed) { n += 1; return "i\(n)" }
        var rep = Report(player: player.name)
        let c = career.campaign
        var minute = 0.0
        var waves = 0
        var buildIndex = 0
        var attempted = Set<String>()
        var owned: [String] = []
        let minutesPerWave = 60.0 / wavesPerHour

        func note(_ grants: [Grant], day: Int) {
            for g in grants {
                let (what, major): (String, Bool)
                switch g {
                case .level(let l): (what, major) = ("level \(l)", true)
                case .legendLevel(let l): (what, major) = ("legend \(l)", true)
                case .board(_, let label): (what, major) = ("board: \(label)", true)
                case .cosmetic(let id, _): (what, major) = ("cosmetic \(id)", true)
                case .styleTrial(let s, _): (what, major) = ("style trial \(s)", true)
                case .title(let t): (what, major) = ("title \(t)", true)
                case .mastery(let t, let r): (what, major) = ("mastery \(t) \(r)", true)
                case .challenge(let id): (what, major) = ("challenge \(id)", true)
                case .contestClear(let b, let p): (what, major) = ("contest \(b) place \(p)", true)
                case .contestPrize(let id): (what, major) = (id, true)
                case .perfect10(let b): (what, major) = ("perfect 10 \(b)", true)
                case .breakOpened(let b): (what, major) = ("opens \(b)", true)
                case .badge(let b): (what, major) = ("badge \(b)", true)
                case .packCredit(let p, let k): (what, major) = ("pack \(p) x\(k)", false)
                case .dailyGoal(let id): (what, major) = ("goal \(id)", false)
                case .milestone(let m): (what, major) = ("milestone \(m)", false)
                case .coins, .xp: continue
                }
                rep.events.append(Event(minute: minute, day: day, what: what, major: major))
                if case .level(let l) = g, rep.firstDayAtLevel[l] == nil {
                    rep.firstDayAtLevel[l] = day
                    if l == rules.levelCap { rep.minutesToCap = minute; rep.coinsAtCap = me.coins }
                }
            }
        }

        func spendTokens(day: Int) {
            while me.unspentTokens > 0 {
                var spent = false
                for _ in 0..<player.build.count {
                    let stat = player.build[buildIndex % player.build.count]
                    buildIndex += 1
                    let perksBefore = me.activePerks(rules).count
                    if me.spendToken(on: stat, rules: rules) {
                        spent = true
                        if me.activePerks(rules).count > perksBefore {
                            rep.events.append(Event(minute: minute, day: day, what: "perk \(stat) \(me.rank(stat))", major: true))
                        }
                        break
                    }
                }
                if !spent { break }
            }
        }

        func skill() -> Double { min(1, Double(waves) / 1500) }

        func rideScore(tier: Int) -> Int {
            Int(max(0, min(10, 4.8 + 2.2 * skill() + rng.gaussian() * 1.3)) * 1000)
        }

        func nextContest() -> CampaignRules.Break? {
            c.breaks.first { (!playableOnly || $0.playable) && me.isUnlocked($0.id, campaign: c) && !me.isCleared($0.id) }
        }

        func surfHeat(_ b: CampaignRules.Break, day: Int) {
            guard var heat = me.makeHeat(at: b.id, career: career) else { return }
            let count = max(2, heat.seconds / 50)
            let scores = (0..<count).map { _ in rideScore(tier: b.tier) }
            heat.simulate(playerScores: scores, rules: career.contests)
            minute += 6
            let o = me.finishHeat(heat, career: career, rules: rules, day: day)
            var t = rep.heatsByTier[b.tier] ?? (0, 0)
            t.entered += 1; if o.cleared { t.cleared += 1 }
            rep.heatsByTier[b.tier] = t
            if !attempted.contains(b.id) {
                attempted.insert(b.id)
                var f = rep.firstAttemptClears[b.tier] ?? (0, 0)
                f.tries += 1; if o.cleared { f.cleared += 1 }
                rep.firstAttemptClears[b.tier] = f
            }
            if o.cleared && rep.clearDay[b.id] == nil { rep.clearDay[b.id] = day }
            if o.cleared, rep.tourDoneDay == nil, !c.breaks.contains(where: { (!playableOnly || $0.playable) && !me.isCleared($0.id) }) {
                rep.tourDoneDay = day
            }
            note(o.payout.grants, day: day)
            spendTokens(day: day)
        }

        for day in 1...days {
            if day > 1 { me.nextRideClass(rules) }
            let budget = Double(day == 1 ? player.firstDayMinutes : player.minutesPerDay)
            let end = minute + budget
            // Surf the newest open stop in Free Surf.
            let open = c.breaks.filter { me.isUnlocked($0.id, campaign: c) && (!playableOnly || $0.playable) }
            let newest = open.last ?? c.breaks[0]
            // Free Surf happens at a break (a contest stop's venue). The player follows Continue Career,
            // which surfs the first open stop that still has challenges (the app's session runs under that stop's id).
            var here = c.breakInfo(newest.venueId) ?? newest
            if case .stop(let b, let next, _) = me.careerStep(career), next != nil { here = b }
            var session = FreeSurfSession(breakId: here.id, payTier: me.payTier(at: here.id, campaign: c), day: day)
            var contestsToday = 0
            var w = 0
            while minute + minutesPerWave <= end {
                // A contest after a few waves (day 1: after 8 minutes), a second one early in the career.
                if (w == 7 || (w == 19 && me.level < 12)) && contestsToday < 2, let b = nextContest(), minute + 6 <= end {
                    contestsToday += 1
                    surfHeat(b, day: day)
                    continue
                }
                w += 1; waves += 1
                minute += minutesPerWave
                let tier = here.tier
                let wipeP = 0.22 - 0.12 * skill() + 0.03 * Double(tier - 1)
                var ride: RideReport
                if rng.unit() < wipeP {
                    ride = RideReport(outcome: "wipeout", scoreMilli: Int((1 + rng.unit() * 3) * 1000), boardClass: me.rideClass)
                } else {
                    var s = rideScore(tier: tier)
                    let kick = rng.unit() < 0.12
                    if kick { s = s * 6 / 10 }
                    ride = RideReport(outcome: kick ? "kick_out" : "completed", scoreMilli: s,
                                      maneuvers: ["turn": s / 2000 + rng.nextInt(2), "air": s > 6000 && rng.unit() < 0.15 ? 1 : 0],
                                      barrels: tier >= 3 && rng.unit() < 0.25 ? 1 : 0, boardClass: me.rideClass)
                }
                ride.ridingStyle = owned.last
                let r = session.finish(ride, profile: &me, rules: rules, career: career, packs: packs)
                rep.bestStreakSeen = max(rep.bestStreakSeen, r.stepAfter)
                note(r.payout.grants, day: day)
                if me.recordScore(ride.scoreMilli, at: here.id, campaign: c) {
                    note(me.payPerfect10(at: here.id, career: career, rules: rules).grants, day: day)
                }
                note(me.announceOpenings(c), day: day)
                spendTokens(day: day)
                // Continue Career again once this stop's challenges are done: a new session at the next one.
                if case .stop(let b, let next, _) = me.careerStep(career), next != nil, b.id != here.id,
                   (career.contests.challenges.breaks[here.id] ?? []).allSatisfy({ me.isChallengeDone($0.id) }) {
                    _ = session.end(profile: &me)
                    here = b
                    session = FreeSurfSession(breakId: here.id, payTier: me.payTier(at: here.id, campaign: c), day: day)
                }
                if let st = styles.first(where: { !owned.contains($0.id) }), me.rank("style") >= st.styleRank, me.coins >= st.coins {
                    me.coins -= st.coins
                    owned.append(st.id)
                    rep.events.append(Event(minute: minute, day: day, what: "riding style \(st.id)", major: true))
                }
            }
            _ = session.end(profile: &me)
            minute = end
        }
        rep.coinsAtEnd = me.coins
        rep.legendLevelsAtEnd = me.prog.legendLevel
        return rep
    }

    /// A plain-text table for the console and the PR.
    public static func table(_ reports: [Report], rules: ProgressionRules) -> String {
        var s = "player   | lv5 | lv10 | lv13 | lv19 | lv25 | hours to 25 | tour done | coins at 25 | legend lv d365 | coins d365\n"
        for r in reports {
            func d(_ l: Int) -> String { r.firstDayAtLevel[l].map { "d\($0)" } ?? "-" }
            let h = r.minutesToCap.map { String(format: "%.1f", $0 / 60) } ?? "-"
            s += "\(r.player.padding(toLength: 8, withPad: " ", startingAt: 0)) | \(d(5)) | \(d(10)) | \(d(13)) | \(d(19)) | \(d(25)) | \(h) | "
            s += "\(r.tourDoneDay.map { "d\($0)" } ?? "-") | \(r.coinsAtCap.map(String.init) ?? "-") | \(r.legendLevelsAtEnd) | \(r.coinsAtEnd)\n"
        }
        return s
    }
}
