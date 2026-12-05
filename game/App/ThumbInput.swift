// One-thumb input: a port of the touch half of FreeInput in prototype/app/input.js.
//
// Wherever the thumb lands is neutral. Dragging left of that point heads up the wave, right heads back
// down, harder the further out (a power curve). A large fast swipe commits a trick: right = turn,
// left = carve, up = air, whether the thumb stays down or lifts at the end of it. Still pushing right
// after a turn drags it out. A second finger is the hand drag. Every number is in data/free.json "input".
import CoreGraphics
import Foundation
import SurfCore

struct ThumbInput {
    let tuning: FreeData.Input

    private struct Pointer {
        var origin: CGPoint
        var position: CGPoint
        var history: [CGPoint] = []
        var left = 0                    // ticks still waiting to see if a left swipe turns upward
        var leftAt: CGFloat = 0         // x where that left swipe was recognised
        var follow = 0                  // ticks after an up flick in which movement does not steer
        var home: CGFloat = 0           // x where the thumb landed
        var lastX: CGFloat = 0          // x at the previous tick
        let order: Int
    }

    private var pointers: [AnyHashable: Pointer] = [:]
    private var nextOrder = 0
    private var queuedSwipe = 0
    private var cooldown = 0

    /// For the debug overlay: how far the thumb moved inside the flick window, and the last flick seen.
    private(set) var travel = CGVector.zero
    private(set) var flickTravel = CGVector.zero
    /// Where the thumb lifted, in the sample that first saw it gone (the trace records it).
    private(set) var lifted: CGPoint?
    private var liftedNext: CGPoint?

    init(tuning: FreeData.Input) { self.tuning = tuning }

    /// The thumb is whichever finger has been down longest.
    private var thumbID: AnyHashable? { pointers.min(by: { $0.value.order < $1.value.order })?.key }
    var thumbPosition: CGPoint? { thumbID.flatMap { pointers[$0]?.position } }

    /// 0 none, 1 up, 2 right, 4 left.
    private func classify(_ fx: CGFloat, _ fy: CGFloat) -> Int {
        let need = CGFloat(tuning.flickPt), axis = CGFloat(tuning.flickAxisMilli) / 1000
        if abs(fx) >= need && abs(fx) > abs(fy) * axis { return fx > 0 ? 2 : 4 }
        if fy <= -need && abs(fy) > abs(fx) * axis { return 1 }
        return 0
    }

    private mutating func queue(_ swipe: Int, _ fx: CGFloat, _ fy: CGFloat) {
        queuedSwipe = swipe
        cooldown = tuning.flickCooldownTicks
        flickTravel = CGVector(dx: fx, dy: fy)
    }

    private mutating func fire(_ swipe: Int, _ fx: CGFloat, _ fy: CGFloat, on thumb: inout Pointer) {
        queue(swipe, fx, fy)
        thumb.left = 0
        thumb.origin = CGPoint(x: swipe == 4 ? thumb.leftAt : thumb.position.x, y: thumb.position.y)   // new neutral: where it was recognised
        thumb.history = [thumb.position]
        thumb.lastX = thumb.position.x
        thumb.follow = swipe == 1 ? tuning.flickCooldownTicks : 0     // what follows an up flick is not steering
    }

    mutating func pointerDown(_ id: AnyHashable, at p: CGPoint) {
        if pointers.count >= 2 { return }
        pointers[id] = Pointer(origin: p, position: p, home: p.x, lastX: p.x, order: nextOrder)
        nextOrder += 1
    }

    mutating func pointerMove(_ id: AnyHashable, to p: CGPoint) { pointers[id]?.position = p }

    /// A lift. A swipe that ends here still counts, so the lift position is checked too.
    mutating func pointerUp(_ id: AnyHashable) {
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
    mutating func pointerCancel(_ id: AnyHashable) { pointers[id] = nil }

    mutating func releaseAll() { pointers = [:]; queuedSwipe = 0 }

    /// Call exactly once per simulation tick.
    mutating func sample() -> FreeInput {
        if cooldown > 0 { cooldown -= 1 }
        lifted = liftedNext
        liftedNext = nil
        var steer = 0, hold = 0, touching = 0
        travel = .zero
        if let id = thumbID, var thumb = pointers[id] {
            touching = 1
            thumb.history.append(thumb.position)
            if thumb.history.count > tuning.flickTicks + 1 { thumb.history.removeFirst() }
            let h0 = thumb.history[0]
            let fx = thumb.position.x - h0.x, fy = thumb.position.y - h0.y
            travel = CGVector(dx: fx, dy: fy)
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
                    thumb.leftAt = thumb.position.x
                } else if swipe != 0 { fire(swipe, fx, fy, on: &thumb) }
            }
            if thumb.follow > 0 { thumb.follow -= 1; thumb.origin.x = thumb.position.x }
            else if thumb.origin.x != thumb.home {
                // A flick leaves the neutral far from where the thumb landed. Moving back toward that point
                // carries the neutral part of the way, so both directions have room again without lifting.
                let moved = thumb.position.x - thumb.lastX, toHome = thumb.home - thumb.origin.x
                if moved * toHome > 0 {
                    thumb.origin.x += moved * (CGFloat(tuning.recentreMilli) / 1000)
                    if (thumb.home - thumb.origin.x) * toHome <= 0 { thumb.origin.x = thumb.home }
                }
            }
            thumb.lastX = thumb.position.x
            let n = max(-1, min(1, (thumb.position.x - thumb.origin.x) / CGFloat(tuning.rangePt)))
            let curved = (n < 0 ? -1 : n > 0 ? 1 : 0) * pow(abs(n), CGFloat(tuning.expoMilli) / 1000) * 127
            steer = Int((curved + 0.5).rounded(.down))   // matches JavaScript Math.round
            if steer >= tuning.holdSteer { hold = 1 }
            pointers[id] = thumb
        }
        let out = FreeInput(steer: steer, swipe: queuedSwipe, drag: pointers.count >= 2 ? 1 : 0, hold: hold, thumb: touching)
        queuedSwipe = 0
        return out
    }
}
