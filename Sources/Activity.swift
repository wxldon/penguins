import Foundation

/// The XPenguins activity set.
///
/// Names and numbers below come straight from Robin Hogan's original "Penguins" and
/// "Classic Penguins" theme config files, so the motion matches the animation that
/// MobaXterm's idle screensaver is imitating. Sizes and speeds are in *XPenguins pixels*
/// per 60ms tick; `World` scales them to points at render time.
enum Activity: CaseIterable {
    case walker
    case faller
    case tumbler
    case climber
    case floater
    /// `action0` in the original theme: the penguin sits down with a book.
    case reader
    case splatted
    case zapped
    case explosion
    /// `exit` in the original theme: the penguin lights a fuse and detonates.
    case bomber
    case angel
}

struct ActivitySpec {
    var frames: Int
    var width: Int
    var height: Int
    var directions: Int
    var speed: Double
    var acceleration: Double
    var terminalVelocity: Double
    /// `loop -x` in the theme file means a 1-in-x chance of ending the loop each cycle.
    var loopStopChance: Int
    /// Death and one-shot animations play through once and then hand off.
    var oneShot: Bool
    /// Ticks each frame is held for. Everything runs at one frame per tick except the
    /// single-frame explosion, which would otherwise flash by in 60ms.
    var ticksPerFrame: Int

    init(frames: Int = 8,
         width: Int = 30,
         height: Int = 30,
         directions: Int = 1,
         speed: Double = 4,
         acceleration: Double = 0,
         terminalVelocity: Double = 0,
         loopStopChance: Int = 0,
         oneShot: Bool = false,
         ticksPerFrame: Int = 1) {
        self.frames = frames
        self.width = width
        self.height = height
        self.directions = directions
        self.speed = speed
        self.acceleration = acceleration
        self.terminalVelocity = terminalVelocity
        self.loopStopChance = loopStopChance
        self.oneShot = oneShot
        self.ticksPerFrame = ticksPerFrame
    }
}

extension Activity {
    /// Theme-wide `delay 60` — the original runs at roughly 16.7 simulation ticks a second,
    /// and that deliberate choppiness is a large part of how the animation reads.
    static let tickInterval: TimeInterval = 0.060

    var spec: ActivitySpec {
        switch self {
        case .walker:
            return ActivitySpec(directions: 2, speed: 4)
        case .faller:
            return ActivitySpec(speed: 3)
        case .tumbler:
            return ActivitySpec(speed: 1, acceleration: 1, terminalVelocity: 8)
        case .climber:
            return ActivitySpec(directions: 2, speed: 4)
        case .floater:
            return ActivitySpec(speed: 3)
        case .reader:
            return ActivitySpec(frames: 12, speed: 0, loopStopChance: 4)
        case .splatted:
            return ActivitySpec(frames: 12, width: 32, height: 32, speed: 0, oneShot: true)
        case .zapped:
            return ActivitySpec(frames: 10, width: 33, height: 32, directions: 2,
                                speed: 0, oneShot: true)
        case .explosion:
            return ActivitySpec(frames: 1, width: 64, height: 64, speed: 0,
                                oneShot: true, ticksPerFrame: 5)
        case .bomber:
            return ActivitySpec(frames: 16, width: 32, height: 32, speed: 0, oneShot: true)
        case .angel:
            return ActivitySpec(frames: 4, width: 46, height: 30, speed: 3)
        }
    }

    /// True for the animations that end with the penguin dead and awaiting rebirth.
    var isDeath: Bool {
        switch self {
        case .splatted, .zapped, .explosion, .bomber: return true
        default: return false
        }
    }
}
