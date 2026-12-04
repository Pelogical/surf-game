// One-thumb input: a port of the touch half of FreeInput in prototype/app/input.js.
//
// Wherever the thumb lands is neutral. Dragging left of that point heads up the wave, right heads back
// down, harder the further out (a power curve). A fast flick commits a trick: right = turn, left = carve,
// up = air. Still pushing right after a turn drags it out. A second finger is the hand drag.
import CoreGraphics
import SurfCore

struct ThumbInput {
    // Same numbers as the browser bench (CSS pixels there, points here).
    var range: CGFloat = 95
    var expo: CGFloat = 1.8
    var flickPoints: CGFloat = 64
    var flickTicks = 5
    var cooldownTicks = 14
    var holdSteer = 70

    private struct Pointer {
        var origin: CGPoint
        var position: CGPoint
        var history: [CGPoint] = []
        let order: Int
    }

    private var pointers: [AnyHashable: Pointer] = [:]
    private var nextOrder = 0
    private var queuedSwipe = 0
    private var cooldown = 0

    mutating func pointerDown(_ id: AnyHashable, at p: CGPoint) {
        if pointers.count >= 2 { return }
        pointers[id] = Pointer(origin: p, position: p, order: nextOrder)
        nextOrder += 1
    }

    mutating func pointerMove(_ id: AnyHashable, to p: CGPoint) { pointers[id]?.position = p }

    /// Used for both lift and cancel.
    mutating func pointerUp(_ id: AnyHashable) { pointers[id] = nil }

    mutating func releaseAll() { pointers = [:]; queuedSwipe = 0 }

    /// Call exactly once per simulation tick.
    mutating func sample() -> FreeInput {
        if cooldown > 0 { cooldown -= 1 }
        var steer = 0, hold = 0
        // The thumb is whichever finger has been down longest.
        if let (id, first) = pointers.min(by: { $0.value.order < $1.value.order }) {
            var thumb = first
            thumb.history.append(thumb.position)
            if thumb.history.count > flickTicks + 1 { thumb.history.removeFirst() }
            let h0 = thumb.history[0]
            let fx = thumb.position.x - h0.x, fy = thumb.position.y - h0.y
            if cooldown == 0 && thumb.history.count > 2 {
                var swipe = 0
                if abs(fx) >= flickPoints && abs(fx) > abs(fy) * 1.2 { swipe = fx > 0 ? 2 : 4 }
                else if fy <= -flickPoints && abs(fy) > abs(fx) * 1.2 { swipe = 1 }
                if swipe != 0 {
                    queuedSwipe = swipe
                    cooldown = cooldownTicks
                    thumb.origin = thumb.position        // the flick's end is the new neutral
                    thumb.history = []
                }
            }
            let n = max(-1, min(1, (thumb.position.x - thumb.origin.x) / range))
            let curved = (n < 0 ? -1 : n > 0 ? 1 : 0) * pow(abs(n), expo) * 127
            steer = Int((curved + 0.5).rounded(.down))   // matches JavaScript Math.round
            if steer >= holdSteer { hold = 1 }
            pointers[id] = thumb
        }
        let out = FreeInput(steer: steer, swipe: queuedSwipe, drag: pointers.count >= 2 ? 1 : 0, hold: hold)
        queuedSwipe = 0
        return out
    }
}
