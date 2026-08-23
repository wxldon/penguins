import Foundation
import CoreGraphics

/// A ledge penguins can stand on. The floor is one of these, spanning the whole screen.
///
/// The rest are invisible and scattered at staggered heights. XPenguins gets this for
/// free by walking penguins along the top edges of real windows; here they are synthetic,
/// which gives the same layered look over any desktop.
struct Platform {
    var y: Double
    var x0: Double
    var x1: Double
    var isFloor: Bool

    /// Penguins turn a little before the true end, so they stand on the ledge
    /// rather than hanging off it.
    func bounds(halfWidth: Double) -> (min: Double, max: Double) {
        isFloor ? (halfWidth, x1 - halfWidth)
                : (x0 + halfWidth * 0.45, x1 - halfWidth * 0.45)
    }

    func spans(_ x: Double) -> Bool { x >= x0 && x <= x1 }
}

/// The XPenguins simulation for one screen.
///
/// Everything here is in *XPenguins units* — the 30px-tall grid the original theme was
/// authored on, advanced one step per 60ms tick. `PenguinView` scales it to points.
final class World {
    private(set) var toons: [Toon] = []
    private(set) var platforms: [Platform] = []
    /// Bounds in XPenguins units.
    private(set) var width: Double = 0
    private(set) var height: Double = 0

    private var count: Int

    init(count: Int, size: CGSize) {
        self.count = count
        resize(to: size)
        populate(count: count)
    }

    // MARK: - Geometry

    func resize(to size: CGSize) {
        let oldWidth = width
        let oldHeight = height
        width = max(Double(size.width), 60)
        height = max(Double(size.height), 60)

        let changed = abs(width - oldWidth) > 1 || abs(height - oldHeight) > 1
        guard changed else { return }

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

        generatePlatforms()

        // The ledges are all new, so anyone who was standing on one has to find
        // their footing again.
        for toon in toons where toon.activity == .walker || toon.activity == .reader {
            toon.platform = 0
            toon.begin(.faller)
        }
    }

    private func generatePlatforms() {
        platforms = [Platform(y: height, x0: 0, x1: width, isFloor: true)]
        guard width > 240, height > 240 else { return }

        // Roughly one ledge per 46k square units, so bigger screens get more layers.
        let wanted = max(5, min(18, Int(width * height / 90_000)))
        let headroom: Double = 78          // a penguin has to fit under a ledge
        var attempts = 0

        while platforms.count <= wanted && attempts < wanted * 40 {
            attempts += 1
            let span = Double.random(in: 140...340)
            let x0 = Double.random(in: 0...max(1, width - span))
            let x1 = min(width, x0 + span)
            // Keep the top strip clear so falling penguins have somewhere to appear.
            let y = Double.random(in: 115...max(120, height - 70))

            let crowded = platforms.contains { other in
                !other.isFloor
                    && x0 < other.x1 + 24 && x1 > other.x0 - 24
                    && abs(other.y - y) < headroom
            }
            if !crowded {
                platforms.append(Platform(y: y, x0: x0, x1: x1, isFloor: false))
            }
        }
    }

    /// The first ledge a penguin passes through on the way down, if any.
    private func landing(for toon: Toon, from previousY: Double, to newY: Double) -> Int? {
        var best: Int?
        var bestY = Double.infinity
        for (i, p) in platforms.enumerated() {
            guard i != toon.platform else { continue }
            guard p.y > previousY - 0.001, p.y <= newY, p.spans(toon.cx) else { continue }
            if p.y < bestY {
                bestY = p.y
                best = i
            }
        }
        return best
    }

    /// The nearest ledge above a penguin that it could rise onto.
    private func ledgeAbove(_ toon: Toon, minimumRise: Double = 40) -> Int? {
        var best: Int?
        var bestY = -Double.infinity
        for (i, p) in platforms.enumerated() {
            guard p.y < toon.feetY - minimumRise, p.spans(toon.cx) else { continue }
            if p.y > bestY {
                bestY = p.y
                best = i
            }
        }
        return best
    }

    // MARK: - Population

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
            let previous = toon.feetY
            toon.feetY += spec.speed
            // Plain fallers drop in from the sky and always land safely, as in
            // XPenguins; only tumblers ever hit the ground badly.
            settle(toon, from: previous, canSplat: false)

        case .tumbler:
            let previous = toon.feetY
            toon.vy = min(toon.vy + spec.acceleration, spec.terminalVelocity)
            toon.feetY += toon.vy
            settle(toon, from: previous, canSplat: true)

        case .walker:
            // Riders build speed up to their terminal velocity; classic penguins
            // have no acceleration and simply hold their pace.
            if spec.acceleration > 0 {
                toon.rideSpeed = min(toon.rideSpeed + spec.acceleration, spec.terminalVelocity)
            } else {
                toon.rideSpeed = spec.speed
            }
            toon.cx += (toon.direction == 1 ? 1 : -1) * toon.rideSpeed

            let ledge = platforms[min(toon.platform, platforms.count - 1)]
            let limits = ledge.bounds(halfWidth: halfW)
            if toon.cx <= limits.min || toon.cx >= limits.max {
                toon.cx = min(max(toon.cx, limits.min), limits.max)
                reachedEdge(toon, onFloor: ledge.isFloor)
            } else {
                wander(toon, onFloor: ledge.isFloor)
            }

        case .climber:
            toon.feetY -= spec.speed
            toon.cx = toon.direction == 1 ? width - halfW : halfW
            if toon.feetY <= toon.targetY {
                // Short climbs only: step onto a ledge if one is here, else float off.
                if toon.targetPlatform >= 0, toon.targetPlatform < platforms.count {
                    arrive(toon, on: toon.targetPlatform)
                } else {
                    beginFloat(toon)
                }
            }

        case .floater:
            // Floaters rise under their umbrella toward a higher ledge.
            toon.feetY -= spec.speed
            toon.cx += sin(Double(toon.frame) / 8 * 2 * .pi) * 0.9
            toon.cx = min(max(toon.cx, halfW), width - halfW)
            if toon.feetY <= toon.targetY {
                if toon.targetPlatform >= 0, toon.targetPlatform < platforms.count,
                   platforms[toon.targetPlatform].spans(toon.cx) {
                    arrive(toon, on: toon.targetPlatform)
                } else {
                    toon.begin(.faller)
                }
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

    /// Land on the first ledge crossed on the way down, or keep falling.
    private func settle(_ toon: Toon, from previousY: Double, canSplat: Bool) {
        let index: Int
        if let hit = landing(for: toon, from: previousY, to: toon.feetY) {
            index = hit
        } else if toon.feetY >= height {
            index = 0                       // the floor always catches them
        } else {
            return
        }

        toon.feetY = platforms[index].y
        // "Sometimes a tumbler will land with a bang." Hopping between neighbouring
        // ledges is survivable; a long plunge is not. Without a distance test every
        // single ledge drop rolled for a splat and a third of the colony was angels.
        let drop = toon.feetY - toon.fallStartY
        if canSplat && drop >= 260 && Double.random(in: 0..<1) < 0.20 {
            toon.platform = index
            toon.begin(.splatted)
        } else {
            arrive(toon, on: index)
        }
    }

    private func arrive(_ toon: Toon, on index: Int) {
        toon.platform = index
        toon.feetY = platforms[index].y
        toon.direction = Bool.random() ? 0 : 1
        toon.begin(.walker)
    }

    /// Reaching the end of the ledge underfoot.
    private func reachedEdge(_ toon: Toon, onFloor: Bool) {
        let roll = Double.random(in: 0..<1)
        if onFloor {
            // The floor's ends are the screen edges, so there is a wall to climb --
            // but only rarely, and only a short way up.
            if roll < 0.62 {
                toon.direction = toon.direction == 1 ? 0 : 1
            } else if roll < 0.85 {
                beginFloat(toon)
            } else {
                beginClimb(toon)
            }
        } else {
            // Out on a ledge: mostly turn back, often step off into a tumble down
            // to whatever is below, sometimes drift up to a higher one.
            if roll < 0.50 {
                toon.direction = toon.direction == 1 ? 0 : 1
            } else if roll < 0.88 {
                stepOff(toon)
            } else {
                beginFloat(toon)
            }
        }
    }

    /// Walk off the end of a ledge. The penguin has to clear the ledge horizontally
    /// or it simply lands straight back onto it.
    private func stepOff(_ toon: Toon) {
        let ledge = platforms[min(toon.platform, platforms.count - 1)]
        let halfW = Double(toon.spec.width) / 2
        toon.cx = toon.direction == 1 ? ledge.x1 + halfW * 0.6 : ledge.x0 - halfW * 0.6
        toon.cx = min(max(toon.cx, halfW), width - halfW)
        toon.feetY += 1                    // committed to the drop
        toon.platform = -1
        toon.begin(.tumbler)
    }

    private func beginFloat(_ toon: Toon) {
        if let above = ledgeAbove(toon) {
            toon.targetPlatform = above
            toon.targetY = platforms[above].y
        } else {
            // Nothing overhead: drift up a bounded distance, then fall back.
            toon.targetPlatform = -1
            toon.targetY = max(40, toon.feetY - Double.random(in: 70...190))
        }
        toon.begin(.floater)
    }

    private func beginClimb(_ toon: Toon) {
        // Deliberately capped. Scaling the full height of the screen looks silly,
        // and the interesting movement happens between ledges.
        let reach = Double.random(in: 70...200)
        if let above = ledgeAbove(toon), platforms[above].y >= toon.feetY - reach {
            toon.targetPlatform = above
            toon.targetY = platforms[above].y
        } else {
            toon.targetPlatform = -1
            toon.targetY = max(60, toon.feetY - reach)
        }
        toon.begin(.climber)
    }

    /// Things that can happen to a walker mid-stride.
    ///
    /// The floor spans the whole screen, so a penguin down there would otherwise march
    /// for four hundred ticks before reaching an edge and getting the chance to go
    /// anywhere. That made the floor an overwhelming attractor and confined every climb
    /// and float to the screen sides. Letting floor walkers launch upward from any point
    /// spreads the colony over the ledges and gets the vertical movement away from the
    /// edges.
    private func wander(_ toon: Toon, onFloor: Bool) {
        let roll = Double.random(in: 0..<1)
        if roll < 0.0012 {
            toon.begin(.reader)             // action0: stop and read a book
            return
        }
        if roll < 0.0012 + 0.00004 {
            toon.begin(.zapped)
            return
        }
        if roll < 0.0012 + 0.00008 {
            toon.begin(.bomber)
            return
        }
        guard onFloor else { return }
        if roll < 0.0012 + 0.00008 + 0.0055 {
            beginFloat(toon)
        } else if roll < 0.0012 + 0.00008 + 0.0055 + 0.0035 {
            toon.direction = toon.direction == 1 ? 0 : 1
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
        // Re-roll the genus each life, so a long session shows off the whole set.
        toon.genus = Genus.weightedRandom()
        let halfW = Double(Activity.faller.spec.width) / 2
        toon.cx = Double.random(in: halfW...(max(halfW + 1, width - halfW)))
        toon.feetY = -Double.random(in: 0...80)
        toon.direction = Bool.random() ? 0 : 1
        toon.vy = 0
        toon.delay = 0
        toon.platform = 0
        toon.targetPlatform = -1
        toon.begin(.faller)
    }
}
