import Foundation

/// A kind of penguin.
///
/// XPenguins calls these "toons": its default theme ships `normal` alongside a
/// `skateboarder` whose walker sprite is the board itself, ridden with
/// `acceleration 1` and `terminal_velocity 12`. The gear-riding genera here follow
/// that pattern, so a snowboarder really does pick up speed across the floor.
enum Genus: String, CaseIterable {
    case classic
    case skateboarder
    case snowboarder
    case skier
    case surfer
    case sledder

    /// Everyone except the classic penguin arrives with something strapped to their feet.
    var ridesGear: Bool { self != .classic }

    /// Only these activities get bespoke artwork; the rest reuse the classic frames,
    /// which keeps the sprite sheet small and the deaths consistent.
    var customActivities: [Activity] { ridesGear ? [.walker, .faller] : [] }

    func spec(for activity: Activity) -> ActivitySpec {
        var spec = activity.spec
        if ridesGear && activity == .walker {
            spec.acceleration = 1
            // A loaded toboggan tops out lower than a skateboard.
            spec.terminalVelocity = self == .sledder ? 9 : 12
        }
        return spec
    }

    /// Half the colony stays classic so the gear reads as a treat rather than the norm.
    static func weightedRandom() -> Genus {
        let table: [(Genus, Int)] = [
            (.classic, 50),
            (.skateboarder, 12),
            (.snowboarder, 12),
            (.skier, 10),
            (.surfer, 10),
            (.sledder, 6),
        ]
        let total = table.reduce(0) { $0 + $1.1 }
        var roll = Int.random(in: 0..<total)
        for (genus, weight) in table {
            roll -= weight
            if roll < 0 { return genus }
        }
        return .classic
    }
}
