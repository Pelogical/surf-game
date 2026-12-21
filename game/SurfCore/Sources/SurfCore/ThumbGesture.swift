// One-thumb gesture reading, shared by the app (game/App/ThumbInput.swift wraps it with CGPoint) and the Linux tests,
// so automated rides use exactly the phone's input semantics: touch points in view points (y down), sampled once per
// 60 Hz tick. A port of the touch half of FreeInput in prototype/app/input.js, plus the brake (pull the thumb down).
//
// Wherever the thumb lands is neutral. Dragging left of that point heads up the wave, right heads back down, harder
// the further out (a power curve). A large fast swipe commits a trick: right = turn, left = carve, up = air, whether
// the thumb stays down or lifts at the end of it. Still pushing right after a turn drags it out. Pulling the thumb
// down toward the bottom of the screen (back toward the pocket) brakes: stall, compress, drag a hand. A second
// finger is the hand drag. Every number is in data/free.json "input".
//
// Diagonal (the side-on ride, owner 2026-12-21: "up and left, vs down and right"): steering is read along the
// diagonal, so dragging up or left climbs and down or right drops (straight along either axis is full steering at
// rangePt; the diagonal itself gets there sooner). The brake moves to the other diagonal: pull down and to the left.
// Flicks are unchanged (right = turn, left = carve, up = air): they are read on the screen's own axes.
import Foundation

public struct ThumbPoint: Equatable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

public struct ThumbGesture {
    public let tuning: FreeData.Input
    /// Steering on the diagonal (see the top of the file). Off: the behind view's left/right steering and down brake.
    public let diagonal: Bool

    struct Pointer {
        var origin: ThumbPoint
        var position: ThumbPoint
        var history: [ThumbPoint] = []
        var left = 0                    // ticks still waiting to see if a left swipe turns upward
        var leftAt = 0.0                // x where that left swipe was recognised
        var follow = 0                  // ticks after an up flick in which movement does not steer
        var home = 0.0                  // x where the thumb landed
        var lastX = 0.0                 // x at the previous tick
        var restY = 0.0                 // the brake's neutral: where the thumb rests (an up flick never moves it)
        var settle = 0                  // ticks after a sideways flick in which its vertical arc carries restY along
        var settleRoom = 0.0            // how much more of that arc may still be carried (a new pull down is not arc)
        var lastY = 0.0                 // y at the previous tick
        var leftY = 0.0                 // y where that left swipe began
        let order: Int
    }

    var pointers: [AnyHashable: Pointer] = [:]
    var nextOrder = 0
    var queuedSwipe = 0
    var cooldown = 0

    /// For the debug overlay: how far the thumb moved inside the flick window, and the last flick seen.
    public private(set) var travel = ThumbPoint(0, 0)
    public private(set) var flickTravel = ThumbPoint(0, 0)
    /// Where the thumb lifted, in the sample that first saw it gone (the trace records it).
    public private(set) var lifted: ThumbPoint?
    var liftedNext: ThumbPoint?

    public init(tuning: FreeData.Input, diagonal: Bool = false) { self.tuning = tuning; self.diagonal = diagonal }

    /// A point's steering coordinate (screen x, or x + y on the diagonal: y is down, so up and left are both lower).
    func s(_ p: ThumbPoint) -> Double { diagonal ? p.x + p.y : p.x }
    /// A point's brake coordinate (screen y, or y - x on the diagonal: down and to the left is higher).
    func b(_ p: ThumbPoint) -> Double { diagonal ? p.y - p.x : p.y }
    /// A movement's brake share.
    func bd(_ fx: Double, _ fy: Double) -> Double { diagonal ? fy - fx : fy }

    /// The thumb is whichever finger has been down longest.
    var thumbID: AnyHashable? { pointers.min(by: { $0.value.order < $1.value.order })?.key }
    public var thumbPosition: ThumbPoint? { thumbID.flatMap { pointers[$0]?.position } }
    public var fingers: Int { pointers.count }

    /// 0 none, 1 up, 2 right, 4 left.
    func classify(_ fx: Double, _ fy: Double) -> Int {
        let need = Double(tuning.flickPt), axis = Double(tuning.flickAxisMilli) / 1000
        if abs(fx) >= need && abs(fx) > abs(fy) * axis { return fx > 0 ? 2 : 4 }
        if fy <= -need && abs(fy) > abs(fx) * axis { return 1 }
        return 0
    }

    mutating func queue(_ swipe: Int, _ fx: Double, _ fy: Double) {
        queuedSwipe = swipe
        cooldown = tuning.flickCooldownTicks
        flickTravel = ThumbPoint(fx, fy)
    }

    mutating func fire(_ swipe: Int, _ fx: Double, _ fy: Double, on thumb: inout Pointer) {
        queue(swipe, fx, fy)
        thumb.left = 0
        thumb.origin = ThumbPoint(swipe == 4 ? thumb.leftAt : s(thumb.position), b(thumb.position))   // new neutral: where it was recognised
        thumb.history = [thumb.position]
        thumb.lastX = s(thumb.position)
        thumb.follow = swipe == 1 ? tuning.flickCooldownTicks : 0     // what follows an up flick is not steering
        // A sideways flick resets the steering neutral, which takes the brake's arc allowance with it. The wrist arc
        // drawn during the flick (and while it finishes) is not a pull down, so the rest point moves by it; a brake
        // already held before the flick keeps its offset.
        if swipe != 1 && tuning.brakeDeadPt != nil { thumb.restY += swipe == 4 ? b(thumb.position) - thumb.leftY : bd(fx, fy); thumb.settle = tuning.flickCooldownTicks; thumb.settleRoom = Double(tuning.brakeDeadPt ?? 0) / 2 }
    }

    public mutating func pointerDown(_ id: AnyHashable, at p: ThumbPoint) {
        if pointers.count >= 2 { return }
        pointers[id] = Pointer(origin: ThumbPoint(s(p), b(p)), position: p, home: s(p), lastX: s(p), restY: b(p), lastY: b(p), order: nextOrder)
        nextOrder += 1
    }

    public mutating func pointerMove(_ id: AnyHashable, to p: ThumbPoint) { pointers[id]?.position = p }

    /// A lift. A swipe that ends here still counts, so the lift position is checked too.
    public mutating func pointerUp(_ id: AnyHashable) {
        guard let p = pointers[id] else { return }
        if id == thumbID { liftedNext = p.position }
        if cooldown == 0 && id == thumbID && !p.history.isEmpty {
            let h0 = p.history[max(0, p.history.count - tuning.flickTicks)]
            let fx = p.position.x - h0.x, fy = p.position.y - h0.y
            let swipe = classify(fx, fy)
            if p.left > 0 { queue(swipe == 1 ? 1 : 4, fx, fy) }     // lifting ends the wait
            else if swipe != 0 { queue(swipe, fx, fy) }
        }
        pointers[id] = nil
    }

    /// The system took the touch away: never a trick.
    public mutating func pointerCancel(_ id: AnyHashable) { pointers[id] = nil }

    public mutating func releaseAll() { pointers = [:]; queuedSwipe = 0 }

    /// Call exactly once per simulation tick.
    public mutating func sample() -> FreeInput {
        if cooldown > 0 { cooldown -= 1 }
        lifted = liftedNext
        liftedNext = nil
        var steer = 0, hold = 0, touching = 0, brake = 0
        travel = ThumbPoint(0, 0)
        if let id = thumbID, var thumb = pointers[id] {
            touching = 1
            thumb.history.append(thumb.position)
            if thumb.history.count > tuning.flickTicks + 1 { thumb.history.removeFirst() }
            let h0 = thumb.history[0]
            let fx = thumb.position.x - h0.x, fy = thumb.position.y - h0.y
            travel = ThumbPoint(fx, fy)
            if cooldown == 0 && thumb.history.count > 1 {
                let swipe = classify(fx, fy)
                // A swipe left may be the start of "drag left, flick up", so it waits before it counts as a carve.
                if thumb.left > 0 {
                    if swipe == 1 { fire(1, fx, fy, on: &thumb) }
                    else {
                        thumb.left -= 1
                        if thumb.left == 0 { fire(4, fx, fy, on: &thumb) }
                    }
                } else if swipe == 4 {
                    thumb.left = tuning.leftWaitTicks
                    thumb.leftAt = s(thumb.position)
                    thumb.leftY = b(h0)
                } else if swipe != 0 { fire(swipe, fx, fy, on: &thumb) }
            }
            if thumb.follow > 0 { thumb.follow -= 1; thumb.origin.x = s(thumb.position) }
            else if thumb.origin.x != thumb.home {
                // A flick leaves the neutral far from where the thumb landed. Moving back toward that point
                // carries the neutral part of the way, so both directions have room again without lifting.
                let moved = s(thumb.position) - thumb.lastX, toHome = thumb.home - thumb.origin.x
                if moved * toHome > 0 {
                    thumb.origin.x += moved * (Double(tuning.recentreMilli) / 1000)
                    if (thumb.home - thumb.origin.x) * toHome <= 0 { thumb.origin.x = thumb.home }
                }
            }
            thumb.lastX = s(thumb.position)
            let n = max(-1, min(1, (s(thumb.position) - thumb.origin.x) / Double(tuning.rangePt)))
            let curved = (n < 0 ? -1 : n > 0 ? 1 : 0) * pow(abs(n), Double(tuning.expoMilli) / 1000) * 127
            steer = Int((curved + 0.5).rounded(.down))   // matches JavaScript Math.round
            if steer >= tuning.holdSteer { hold = 1 }
            // The brake: the thumb pulled down past a dead zone (toward the bottom of the screen, back toward the
            // pocket). Linear past the dead zone, so a little pull is a little stall. It is measured from where the
            // thumb rests, not from a flick's new neutral (an up flick and the return to rest is not a pull down). The
            // dead zone widens with sideways travel, so the arc a wrist draws while steering is not a brake, and the
            // rest point follows slow drift while the thumb is inside half the dead zone (a slow deliberate pull escapes it). Never during an up flick's follow.
            if thumb.settle > 0 {
                // Only the tail of the flick's own arc is carried: at most half the dead zone, so a brake pulled
                // straight after the flick (cutback, then stall) still reads.
                thumb.settle -= 1
                let carry = max(-thumb.settleRoom, min(thumb.settleRoom, b(thumb.position) - thumb.lastY))
                thumb.restY += carry; thumb.settleRoom -= abs(carry)
            }
            thumb.lastY = b(thumb.position)
            if let dead = tuning.brakeDeadPt, let range = tuning.brakeRangePt, range > 0, thumb.follow == 0 {
                let off = b(thumb.position) - thumb.restY
                let arc = diagonal ? (tuning.sideBrakeArcMilli ?? tuning.brakeArcMilli ?? 0) : (tuning.brakeArcMilli ?? 0)
                let zone = Double(dead) + abs(s(thumb.position) - thumb.origin.x) * Double(arc) / 1000
                if off > zone { brake = min(127, Int(((off - zone) / Double(range) * 127).rounded())) }
                else if abs(off) <= Double(dead) / 2, cooldown == 0 { thumb.restY += off * Double(tuning.brakeRecentreMilli ?? 0) / 1000 }
            }
            pointers[id] = thumb
        }
        let out = FreeInput(steer: steer, swipe: queuedSwipe, drag: pointers.count >= 2 ? 1 : 0, hold: hold, thumb: touching, brake: brake)
        queuedSwipe = 0
        return out
    }
}
