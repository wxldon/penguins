import Foundation

/// One penguin, and the activity state machine it runs.
///
/// Position is tracked as the penguin's *feet* — centre-x and the y its feet rest on —
/// because activities have differently sized sprite boxes and the feet are the thing
/// that has to stay put when one activity hands over to the next.
final class Toon {
    var activity: Activity = .faller
    var cx: Double = 0
    var feetY: Double = 0
    /// 0 faces left, 1 faces right.
    var direction: Int = 1
    var frame: Int = 0
    var tickInFrame: Int = 0
    /// Vertical velocity, used by the accelerating tumbler.
    var vy: Double = 0
    /// Ticks to wait before this penguin first appears, so a colony trickles in.
    var delay: Int = 0

    var isVisible: Bool { delay <= 0 }

    var spec: ActivitySpec { activity.spec }

    /// Top-left of the sprite box in world units.
    var boxOrigin: (x: Double, y: Double) {
        let s = spec
        let x = cx - Double(s.width) / 2
        // The explosion is a 64x64 burst that wants to be centred on the body,
        // not stood on its feet like a penguin.
        let y = activity == .explosion
            ? feetY - 15 - Double(s.height) / 2
            : feetY - Double(s.height)
        return (x, y)
    }

    func begin(_ next: Activity, keepFrame: Bool = false) {
        activity = next
        if !keepFrame {
            frame = 0
            tickInFrame = 0
        }
        vy = next.spec.speed
    }
}
