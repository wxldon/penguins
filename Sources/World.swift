import Foundation
import CoreGraphics

/// The XPenguins simulation for one screen.
///
/// Everything here is in *XPenguins units* — the 30px-tall grid the original theme was
/// authored on, advanced one step per 60ms tick. `PenguinView` scales it to points.
final class World {
    private(set) var toons: [Toon] = []
    /// Bounds in XPenguins units.
    private(set) var width: Double = 0
    private(set) var height: Double = 0

    private var count: Int

    init(count: Int, size: CGSize) {
        self.count = count
        resize(to: size)
        populate(count: count)
    }

    func resize(to size: CGSize) {
        let oldWidth = width
        let oldHeight = height
        width = max(Double(size.width), 60)
        height = max(Double(size.height), 60)

        // Move everyone proportionally rather than merely clamping them. Clamping
        // alone leaves the colony piled against an edge whenever the world grows.
        let sx = oldWidth > 0 ? width / oldWidth : 1
        let sy = oldHeight > 0 ? height / oldHeight : 1
        for toon in toons {
            let half = Double(toon.spec.width) / 2
            toon.cx = min(max(toon.cx * sx, half), width - half)
            // Negative feetY means "still falling in from above"; leave that alone
            // so a resize doesn't fling newcomers far off the top of the screen.
            if toon.feetY > 0 {
                toon.feetY = min(toon.feetY * sy, height)
            }
        }
    }

    func setCount(_ newCount: Int) {
        guard newCount != count else { return }
        count = newCount
        populate(count: newCount)
    }

    private func populate(count: Int) {
        if count < toons.count {
            toons.removeLast(toons.count - count)
            return
        }
        for i in toons.count..<count {
            let toon = Toon()
            respawn(toon)
            // Stagger arrivals so the colony trickles in the way MobaXterm's does,
            // instead of all landing on the same tick.
            toon.delay = Int.random(in: 0...6) + i * Int.random(in: 3...14)
            toons.append(toon)
        }
    }

    // MARK: - Tick

    func tick() {
        for toon in toons {
            if toon.delay > 0 {
                toon.delay -= 1
                continue
            }
            move(toon)
            advanceFrame(toon)
        }
    }

    private func move(_ toon: Toon) {
        let spec = toon.spec
        let halfW = Double(spec.width) / 2

        switch toon.activity {
        case .faller:
            toon.feetY += spec.speed
            if toon.feetY >= height {
                toon.feetY = height
                land(toon, impact: spec.speed)
            }

        case .walker:
            toon.cx += (toon.direction == 1 ? 1 : -1) * spec.speed
            if toon.cx - halfW <= 0 || toon.cx + halfW >= width {
                toon.cx = min(max(toon.cx, halfW), width - halfW)
                hitWall(toon)
            } else {
                maybeIdleOrDie(toon)
            }

        case .climber:
            toon.feetY -= spec.speed
            // Stay pinned to the wall being climbed.
            toon.cx = toon.direction == 1 ? width - halfW : halfW
            if toon.feetY - Double(spec.height) <= 0 {
                toon.feetY = Double(spec.height)
                // Reaching the top: either float off, or lose grip and tumble.
                toon.begin(Bool.random() ? .floater : .tumbler)
            }

        case .floater:
            // Floaters rise under their umbrella until they bump their head.
            toon.feetY -= spec.speed
            toon.cx += sin(Double(toon.frame) / 8 * 2 * .pi) * 0.9
            toon.cx = min(max(toon.cx, halfW), width - halfW)
            if toon.feetY - Double(spec.height) <= 0 {
                toon.feetY = Double(spec.height)
                toon.begin(.faller)
            }

        case .tumbler:
            toon.vy = min(toon.vy + spec.acceleration, spec.terminalVelocity)
            toon.feetY += toon.vy
            if toon.feetY >= height {
                toon.feetY = height
                land(toon, impact: toon.vy)
            }

        case .angel:
            // Dead penguins ascend before being reborn, exactly as in XPenguins.
            toon.feetY -= spec.speed
            if toon.feetY < -Double(spec.height) {
                respawn(toon)
            }

        case .reader, .splatted, .zapped, .explosion, .bomber:
            break   // stationary; these end via their frame counters
        }
    }

    private func land(_ toon: Toon, impact: Double) {
        // "Sometimes a tumbler will land with a bang."
        if impact >= 5 && Double.random(in: 0..<1) < 0.55 {
            toon.begin(.splatted)
        } else {
            toon.direction = Bool.random() ? 0 : 1
            toon.begin(.walker)
        }
    }

    private func hitWall(_ toon: Toon) {
        // "When a walker walks into something it can turn round, float off, or climb."
        let roll = Double.random(in: 0..<1)
        if roll < 0.55 {
            toon.direction = toon.direction == 1 ? 0 : 1
        } else if roll < 0.85 {
            toon.begin(.climber)
        } else {
            toon.begin(.floater)
        }
    }

    private func maybeIdleOrDie(_ toon: Toon) {
        let roll = Double.random(in: 0..<1)
        if roll < 0.0012 {
            toon.begin(.reader)             // action0: stop and read a book
        } else if roll < 0.0012 + 0.00004 {
            toon.begin(.zapped)
        } else if roll < 0.0012 + 0.00008 {
            toon.begin(.bomber)
        }
    }

    private func advanceFrame(_ toon: Toon) {
        let spec = toon.spec
        toon.tickInFrame += 1
        guard toon.tickInFrame >= spec.ticksPerFrame else { return }
        toon.tickInFrame = 0
        toon.frame += 1
        guard toon.frame >= spec.frames else { return }

        toon.frame = 0
        if spec.oneShot {
            finishOneShot(toon)
        } else if toon.activity == .reader {
            // `loop -4`: a one-in-four chance of getting up after each read-through.
            if Int.random(in: 0..<spec.loopStopChance) == 0 {
                toon.direction = Bool.random() ? 0 : 1
                toon.begin(.walker)
            }
        }
    }

    private func finishOneShot(_ toon: Toon) {
        switch toon.activity {
        case .bomber:
            toon.begin(.explosion)
        case .splatted, .zapped, .explosion:
            toon.begin(.angel)
        default:
            toon.begin(.walker)
        }
    }

    private func respawn(_ toon: Toon) {
        let halfW = Double(Activity.faller.spec.width) / 2
        toon.cx = Double.random(in: halfW...(max(halfW + 1, width - halfW)))
        toon.feetY = -Double.random(in: 0...80)
        toon.direction = Bool.random() ? 0 : 1
        toon.vy = 0
        toon.delay = 0
        toon.begin(.faller)
    }
}
