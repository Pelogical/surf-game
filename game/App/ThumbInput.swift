// One-thumb input. The gesture reading lives in SurfCore (ThumbGesture.swift) so the Linux tests drive the rules
// through exactly what the phone does; this wraps it in CoreGraphics types for UIKit touches.
//
// Wherever the thumb lands is neutral. Dragging left of that point heads up the wave, right heads back down, harder
// the further out (a power curve). A large fast swipe commits a trick: right = turn, left = carve, up = air, whether
// the thumb stays down or lifts at the end of it. Still pushing right after a turn drags it out. Pulling the thumb
// down brakes. A second finger is the hand drag. Every number is in data/free.json "input".
// The side-on ride reads the thumb on the diagonal (input.sideSteerAxis): up or left climbs, down or right drops, and
// the brake is a pull down and to the left. Flicks are the same in both.
import CoreGraphics
import Foundation
import SurfCore

struct ThumbInput {
    private var core: ThumbGesture
    var tuning: FreeData.Input { core.tuning }

    /// diagonal: the side-on ride's thumb (up or left climbs, down or right drops, the brake down and to the left).
    init(tuning: FreeData.Input, diagonal: Bool = false) { core = ThumbGesture(tuning: tuning, diagonal: diagonal) }

    private static func cg(_ p: ThumbPoint) -> CGPoint { CGPoint(x: p.x, y: p.y) }
    private static func tp(_ p: CGPoint) -> ThumbPoint { ThumbPoint(Double(p.x), Double(p.y)) }

    /// For the debug overlay: how far the thumb moved inside the flick window, and the last flick seen.
    var travel: CGVector { CGVector(dx: core.travel.x, dy: core.travel.y) }
    var flickTravel: CGVector { CGVector(dx: core.flickTravel.x, dy: core.flickTravel.y) }
    /// Where the thumb lifted, in the sample that first saw it gone (the trace records it).
    var lifted: CGPoint? { core.lifted.map(Self.cg) }
    var thumbPosition: CGPoint? { core.thumbPosition.map(Self.cg) }

    mutating func pointerDown(_ id: AnyHashable, at p: CGPoint) { core.pointerDown(id, at: Self.tp(p)) }
    mutating func pointerMove(_ id: AnyHashable, to p: CGPoint) { core.pointerMove(id, to: Self.tp(p)) }
    /// A lift. A swipe that ends here still counts, so the lift position is checked too.
    mutating func pointerUp(_ id: AnyHashable) { core.pointerUp(id) }
    /// The system took the touch away: never a trick.
    mutating func pointerCancel(_ id: AnyHashable) { core.pointerCancel(id) }
    mutating func releaseAll() { core.releaseAll() }
    /// Call exactly once per simulation tick.
    mutating func sample() -> FreeInput { core.sample() }
}
