// Bot players for tuning and regression tables, from none to keen. Shared by WaveLifeTests, PocketDriveTests and
// the wave-design validation harness, so every table rides the same players.
import Foundation
@testable import SurfCore

enum RideBots {
    typealias Bot = (FreeSim, Int) -> FreeInput
    /// Players, from none to keen. Steer is the thumb's offset: negative aims up the face, positive down.
    static let all: [(String, Bot)] = [
        ("hands-off", { _, _ in FreeInput() }),
        // What the phone sends with no thumb down (ThumbInput.sample): steer 0, thumb 0.
        ("lifted", { _, _ in FreeInput(steer: 0, thumb: 0) }),
        ("thumb-still", { _, _ in FreeInput(steer: 0, thumb: 1) }),
        // A beginner who only notices every 3 s that they are low and nudges up for half a second.
        ("lazy-beginner", { sim, t in
            let nudge = t % 180 < 30 && sim.st.h < 520
            return FreeInput(steer: nudge ? -60 : 0, thumb: 1)
        }),
        // A beginner holding a line: aims back toward the middle of the face, reacting four times a second.
        ("beginner", { sim, t in
            let e = sim.st.h - 600
            return FreeInput(steer: max(-70, min(70, e / 4)), thumb: 1)
        }),
        // A beginner holding a line who lifts the thumb off for a second every four seconds (brief releases).
        ("releaser", { sim, t in
            if t % 240 >= 180 { return FreeInput() }
            let e = sim.st.h - 600
            return FreeInput(steer: max(-70, min(70, e / 4)), thumb: 1)
        }),
        // Carves between the bottom and the top of the face, turning on height like a player watching the wave.
        ("carver", { sim, _ in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 750
            return FreeInput(steer: down ? 70 : -70, thumb: 1)
        }),
        // Pumps: a quick swing around a held line in the middle of the face.
        ("pumper", { sim, t in FreeInput(steer: max(-90, min(90, (sim.st.h - 600) / 4 + Int(45 * sin(Double(t) / 20)))), thumb: 1) }),
        // Pumps at the rhythm the game recognises (Thumb.pump amp 16, 18 ticks a half stroke, inside rhythm.maxHalfTicks)
        // around a held line in the middle of the face: the pumping thread's rhythm pumping with wave life and the drive.
        ("rhythm-pumper", { sim, t in
            FreeInput(steer: max(-90, min(90, (sim.st.h - 600) / 4 + Thumb.pump(t, amp: 16, halfTicks: 18))), thumb: 1)
        }),
        // Carves and hits a top turn whenever it arrives high on the face, at most every 1.5 s: tricks for the score.
        ("ripper", { sim, t in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 700
            let hit = !down && sim.st.h > 600 && sim.st.ang > 100 && t % 90 < 3
            return FreeInput(steer: down ? 70 : -100, swipe: hit ? 2 : 0, thumb: 1)
        }),
        // A barrel hunter: holds a line, and from 40 m before a hollow section (and in the barrel) steers onto the
        // barrel's sweet line. Closed loop, so it stands for a player who reacts to the wave.
        ("barreler", { sim, _ in
            if sim.hollowNear || sim.st.inTube != 0 {
                let e = sim.st.hF / 64 - sim.tubeSweet
                let s = max(-70, min(70, e / 2))
                // Reads the wave (barrel anticipation, 2026-12-12): holds back (thumb down) while the barrel comes, so the
                // throwing lip catches it up instead of being outrun.
                let wait = sim.st.inTube == 0 && sim.barrelLength == 0
                return FreeInput(steer: s != 0 ? s : (e > 0 ? 13 : -13), thumb: 1, brake: wait ? 90 : 0)
            }
            return FreeInput(steer: max(-70, min(70, (sim.st.h - 600) / 4)), thumb: 1)
        }),
        // Blind swings that ignore the wave and keep dropping into the flats: the reference rules carried these along.
        ("naive-swing", { _, t in FreeInput(steer: (t / 60) % 2 == 0 ? 70 : -70, thumb: 1) }),
        ("naive-sine", { _, t in FreeInput(steer: Int(100 * sin(Double(t) / 25)), thumb: 1) }),
    ]


    static func named(_ n: String) -> Bot { all.first { $0.0 == n }!.1 }
}
