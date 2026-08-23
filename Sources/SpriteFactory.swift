import AppKit
import CoreGraphics

/// Palette lifted from the original XPenguins sprites so the birds read as the same
/// character, even though every pixel here is drawn from scratch.
enum Pal {
    static func rgb(_ hex: UInt32) -> CGColor {
        CGColor(red:   CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue:  CGFloat(hex & 0xFF) / 255,
                alpha: 1)
    }
    static let black     = rgb(0x000000)
    static let white     = rgb(0xF7F7F7)
    static let grey      = rgb(0x787878)
    static let lightGrey = rgb(0xECECEC)
    static let beakLight = rgb(0xFFC832)
    static let beak      = rgb(0xFFA713)
    static let beakDark  = rgb(0xFF9803)
    static let flame     = rgb(0xFF5A18)
    // Gear accents. Deliberately a short list: more colours than this and the
    // colony stops looking like one set of sprites.
    static let wood      = rgb(0x8A5A32)
    static let woodDark  = rgb(0x5E3C20)
    static let crimson   = rgb(0xD6453C)
    static let azure     = rgb(0x3C9BD6)
    static let silver    = rgb(0xC8C8C8)
    static let clear     = CGColor(red: 0, green: 0, blue: 0, alpha: 0)
}

enum EyeStyle {
    case open, wide, closed, dead, dizzy
}

/// Everything about how one penguin is posed for one frame. Each activity fills this
/// in per frame; `drawTux` is the single renderer that turns it into pixels.
struct TuxPose {
    var scale: CGFloat = 1
    var bob: CGFloat = 0            // negative is up
    var lean: CGFloat = 0           // radians
    var pivot: CGPoint = .zero      // rotation pivot, local coords, origin between the feet
    var squash: CGFloat = 1         // vertical scale toward the feet
    var stretchX: CGFloat = 1
    var frontLeg: CGFloat = 0       // horizontal swing, art units
    var backLeg: CGFloat = 0
    var frontLegLift: CGFloat = 0   // negative lifts the foot
    var backLegLift: CGFloat = 0
    var flipperFront: CGFloat = 0   // radians from hanging at rest
    var flipperBack: CGFloat = 0
    var eyes: EyeStyle = .open
    var invert: Bool = false        // white body / black belly, for the zap flicker
    var showFeet: Bool = true
    var alpha: CGFloat = 1
}

enum SpriteFactory {
    /// Bitmap pixels per XPenguins art pixel. 1 keeps the original 30x30 grid, which
    /// reads as chunky pixel art once it is scaled up on a Retina display.
    static var artScale: Int = 1
    static var antialiased: Bool = false

    // MARK: - Sheet

    /// Frames for every genus, indexed `[genus][activity][direction][frame]`.
    /// Direction 0 faces left, direction 1 faces right.
    ///
    /// Only the activities a genus actually customises are re-rendered; the rest
    /// share the classic penguin's images, so adding riders costs almost nothing.
    static func makeSheet() -> [Genus: [Activity: [[CGImage]]]] {
        var classic: [Activity: [[CGImage]]] = [:]
        for activity in Activity.allCases {
            classic[activity] = frames(of: activity, genus: .classic)
        }

        var sheet: [Genus: [Activity: [[CGImage]]]] = [.classic: classic]
        for genus in Genus.allCases where genus != .classic {
            var variant = classic
            for activity in genus.customActivities {
                variant[activity] = frames(of: activity, genus: genus)
            }
            sheet[genus] = variant
        }
        return sheet
    }

    private static func frames(of activity: Activity, genus: Genus) -> [[CGImage]] {
        let spec = activity.spec
        return (0..<spec.directions).map { direction in
            (0..<spec.frames).map {
                render(activity, direction: direction, frame: $0, genus: genus)
            }
        }
    }

    static func render(_ activity: Activity, direction: Int, frame: Int,
                       genus: Genus = .classic) -> CGImage {
        let spec = activity.spec
        let s = artScale
        let ctx = CGContext(data: nil,
                            width: spec.width * s,
                            height: spec.height * s,
                            bitsPerComponent: 8,
                            bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setShouldAntialias(antialiased)
        ctx.setAllowsAntialiasing(antialiased)
        ctx.interpolationQuality = .none

        ctx.scaleBy(x: CGFloat(s), y: CGFloat(s))
        // Work in art units with the origin at the top-left, y increasing downward,
        // matching how the original sprite sheets are laid out.
        ctx.translateBy(x: 0, y: CGFloat(spec.height))
        ctx.scaleBy(x: 1, y: -1)

        let facesRight = spec.directions == 1 || direction == 1
        if !facesRight {
            ctx.translateBy(x: CGFloat(spec.width), y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }

        draw(activity, frame: frame, in: ctx,
             size: CGSize(width: spec.width, height: spec.height), genus: genus)
        return ctx.makeImage()!
    }

    // MARK: - Per-activity posing

    private static func draw(_ activity: Activity, frame: Int,
                             in ctx: CGContext, size: CGSize, genus: Genus) {
        let spec = activity.spec
        let phase = CGFloat(frame) / CGFloat(max(spec.frames, 1)) * 2 * .pi
        let midX = size.width / 2
        let floor = size.height - 1

        // Riders get their own walker and faller; everything else falls through
        // to the classic penguin below.
        if genus.ridesGear, activity == .walker || activity == .faller {
            drawRider(ctx, size: size, genus: genus, phase: phase,
                      falling: activity == .faller)
            return
        }

        switch activity {
        case .walker:
            var p = TuxPose()
            p.frontLeg = sin(phase) * 3.6
            p.backLeg = -sin(phase) * 3.6
            p.bob = -abs(sin(phase * 2)) * 0.9
            p.frontLegLift = -max(0, sin(phase)) * 1.2
            p.backLegLift = -max(0, -sin(phase)) * 1.2
            p.flipperFront = sin(phase + .pi) * 0.34
            p.flipperBack = sin(phase) * 0.34
            p.lean = sin(phase) * 0.05
            drawTux(ctx, at: CGPoint(x: midX, y: floor), pose: p)

        case .faller:
            var p = TuxPose()
            p.flipperFront = -2.15 + sin(phase) * 0.30
            p.flipperBack = -2.15 - sin(phase) * 0.30
            p.frontLeg = 1.6
            p.backLeg = -1.6
            p.lean = sin(phase) * 0.11
            p.eyes = .wide
            drawTux(ctx, at: CGPoint(x: midX, y: floor), pose: p)

        case .tumbler:
            var p = TuxPose()
            p.lean = phase                       // a full rotation across the 8 frames
            p.pivot = CGPoint(x: 0, y: -13)
            p.frontLeg = 1.8
            p.backLeg = -1.8
            p.flipperFront = -1.0
            p.flipperBack = -1.0
            p.eyes = .dizzy
            drawTux(ctx, at: CGPoint(x: midX, y: floor - 1), pose: p)

        case .climber:
            var p = TuxPose()
            // Hugging the wall: flippers reach overhead in alternation, feet follow.
            p.flipperFront = -2.35 + sin(phase) * 0.35
            p.flipperBack = -2.35 - sin(phase) * 0.35
            p.frontLeg = 1.2
            p.backLeg = -1.2
            p.frontLegLift = -1.8 - sin(phase) * 1.8
            p.backLegLift = -1.8 + sin(phase) * 1.8
            p.lean = 0.10
            p.bob = -1
            drawTux(ctx, at: CGPoint(x: midX - 1, y: floor), pose: p)

        case .floater:
            drawUmbrella(ctx, size: size, phase: phase)
            var p = TuxPose()
            p.scale = 0.66
            p.flipperFront = -2.5
            p.flipperBack = -2.5
            p.frontLeg = 1.4 + sin(phase) * 0.6
            p.backLeg = -1.4 + sin(phase) * 0.6
            p.lean = sin(phase) * 0.07
            drawTux(ctx, at: CGPoint(x: midX + sin(phase) * 0.8, y: floor), pose: p)

        case .reader:
            var p = TuxPose()
            // Sitting down: squat, legs stuck out forward, flippers up holding the book.
            p.squash = 0.78
            p.stretchX = 1.10
            p.frontLeg = 5.0
            p.backLeg = 3.2
            p.flipperFront = 1.35
            p.flipperBack = 1.15
            p.eyes = .closed
            p.bob = 1.0
            drawTux(ctx, at: CGPoint(x: midX - 1, y: floor), pose: p)
            drawBook(ctx, size: size, frame: frame)

        case .splatted:
            let k = CGFloat(frame) / CGFloat(spec.frames - 1)
            var p = TuxPose()
            p.squash = 1 - 0.93 * k
            p.stretchX = 1 + 1.15 * k
            p.frontLeg = 2.5 + 4 * k
            p.backLeg = -2.5 - 4 * k
            p.flipperFront = 1.35
            p.flipperBack = 1.35
            p.eyes = k > 0.25 ? .dead : .wide
            drawTux(ctx, at: CGPoint(x: midX, y: floor), pose: p)
            if k > 0.3 { drawSplatterDots(ctx, size: size, k: k) }

        case .zapped:
            let k = CGFloat(frame) / CGFloat(spec.frames - 1)
            var p = TuxPose()
            p.invert = frame % 2 == 1               // strobing under the beam
            p.scale = 1 - 0.55 * max(0, k - 0.4) / 0.6
            p.eyes = .dead
            p.flipperFront = -0.9 - CGFloat(frame % 3) * 0.2
            p.flipperBack = -0.9 + CGFloat(frame % 3) * 0.2
            p.frontLeg = 2.2
            p.backLeg = -2.2
            p.alpha = k > 0.75 ? (1 - (k - 0.75) / 0.25) : 1
            drawTux(ctx, at: CGPoint(x: midX, y: floor), pose: p)
            if k < 0.7 { drawBolts(ctx, size: size, frame: frame) }

        case .explosion:
            drawExplosion(ctx, size: size)

        case .bomber:
            let k = CGFloat(frame) / CGFloat(spec.frames - 1)
            if frame < 12 {
                var p = TuxPose()
                p.scale = 0.9
                p.flipperFront = 0.85
                p.flipperBack = 0.55
                p.eyes = frame % 4 == 3 ? .closed : .wide
                p.bob = -abs(sin(CGFloat(frame) * 0.9)) * 0.8
                drawTux(ctx, at: CGPoint(x: midX - 2, y: floor), pose: p)
                drawBomb(ctx, size: size, progress: CGFloat(frame) / 11)
            } else {
                drawBlast(ctx, size: size, k: (k - 12.0 / 15.0) / (3.0 / 15.0))
            }

        case .angel:
            drawWings(ctx, size: size, phase: phase)
            var p = TuxPose()
            p.scale = 0.82
            p.flipperFront = 0.35
            p.flipperBack = 0.35
            p.frontLeg = 1.5
            p.backLeg = -1.5
            p.eyes = .closed
            p.bob = -abs(sin(phase)) * 1.2
            drawTux(ctx, at: CGPoint(x: midX, y: floor - 1), pose: p)
            drawHalo(ctx, size: size, phase: phase)
        }
    }

    // MARK: - The penguin itself

    /// Draws Tux with his feet at `feet`, in a y-down context.
    /// Local coordinates put the origin between the feet: negative y is up.
    static func drawTux(_ ctx: CGContext, at feet: CGPoint, pose p: TuxPose) {
        let body = p.invert ? Pal.white : Pal.black
        let belly = p.invert ? Pal.black : Pal.white

        ctx.saveGState()
        if p.alpha < 1 { ctx.setAlpha(p.alpha) }
        ctx.translateBy(x: feet.x, y: feet.y + p.bob)
        ctx.scaleBy(x: p.scale * p.stretchX, y: p.scale * p.squash)
        if p.lean != 0 {
            ctx.translateBy(x: p.pivot.x, y: p.pivot.y)
            ctx.rotate(by: p.lean)
            ctx.translateBy(x: -p.pivot.x, y: -p.pivot.y)
        }

        // Back flipper and back foot sit behind the body.
        flipper(ctx, shoulder: CGPoint(x: -7.2, y: -14.5), angle: -p.flipperBack, color: body)
        if p.showFeet {
            foot(ctx, x: -2.6 + p.backLeg, y: -0.6 + p.backLegLift, facing: -1)
        }

        ellipse(ctx, 0, -10, 18, 19, body)          // torso
        ellipse(ctx, 0, -20.5, 12.6, 12.6, body)    // head
        ellipse(ctx, 0.6, -9.5, 12, 14.5, belly)    // belly
        ellipse(ctx, 1.6, -20.6, 10, 8, belly)      // face patch

        eyes(ctx, style: p.eyes, color: body, backing: belly)
        beak(ctx)

        if p.showFeet {
            foot(ctx, x: 2.6 + p.frontLeg, y: -0.6 + p.frontLegLift, facing: 1)
        }
        flipper(ctx, shoulder: CGPoint(x: 7.2, y: -14.5), angle: p.flipperFront, color: body)

        ctx.restoreGState()
    }

    private static func flipper(_ ctx: CGContext, shoulder: CGPoint,
                                angle: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.translateBy(x: shoulder.x, y: shoulder.y)
        ctx.rotate(by: angle)
        ellipse(ctx, 0, 4.6, 4.0, 10.5, color)
        ctx.restoreGState()
    }

    private static func foot(_ ctx: CGContext, x: CGFloat, y: CGFloat, facing: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -2.4 * facing, y: -1.5))
        path.addLine(to: CGPoint(x: 4.0 * facing, y: -0.2))
        path.addLine(to: CGPoint(x: 4.0 * facing, y: 1.0))
        path.addLine(to: CGPoint(x: -2.4 * facing, y: 1.0))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor(Pal.beak)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func beak(_ ctx: CGContext) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1.0, y: -20.4))
        path.addLine(to: CGPoint(x: 8.6, y: -19.4))
        path.addLine(to: CGPoint(x: 8.6, y: -17.6))
        path.addLine(to: CGPoint(x: 1.0, y: -16.6))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor(Pal.beak)
        ctx.fillPath()
        // A lighter upper mandible, the way the original sprites shade the bill.
        let top = CGMutablePath()
        top.move(to: CGPoint(x: 1.0, y: -20.4))
        top.addLine(to: CGPoint(x: 8.6, y: -19.4))
        top.addLine(to: CGPoint(x: 8.6, y: -18.7))
        top.addLine(to: CGPoint(x: 1.0, y: -19.2))
        top.closeSubpath()
        ctx.addPath(top)
        ctx.setFillColor(Pal.beakLight)
        ctx.fillPath()
    }

    private static func eyes(_ ctx: CGContext, style: EyeStyle,
                             color: CGColor, backing: CGColor) {
        let positions: [CGFloat] = [-0.9, 3.3]
        for x in positions {
            switch style {
            case .open:
                rect(ctx, x, -22.4, 1.9, 2.2, color)
            case .wide:
                rect(ctx, x - 0.4, -22.9, 2.7, 3.0, color)
                rect(ctx, x + 0.5, -22.4, 0.9, 0.9, backing)
            case .closed:
                rect(ctx, x - 0.4, -21.6, 2.7, 0.9, color)
            case .dead:
                cross(ctx, cx: x + 0.9, cy: -21.4, r: 1.7, color: color)
            case .dizzy:
                rect(ctx, x - 0.4, -22.6, 2.7, 2.7, color)
                rect(ctx, x + 0.4, -21.8, 1.1, 1.1, backing)
            }
        }
    }

    // MARK: - Riders

    /// One penguin plus whatever they are standing on, in the same 30x30 grid and
    /// palette as the classic sprites. Rolling gear bobs and leans; the falling
    /// variant keeps the gear underfoot so it does not pop in and out on landing.
    private static func drawRider(_ ctx: CGContext, size: CGSize, genus: Genus,
                                  phase: CGFloat, falling: Bool) {
        let midX = size.width / 2
        let floor = size.height - 1
        let bob = falling ? sin(phase) * 0.5 : sin(phase * 2) * 0.45

        var p = TuxPose()
        p.bob = bob
        var deckTop: CGFloat = floor

        switch genus {
        case .classic:
            return

        case .skateboarder:
            deckTop = floor - 3.4
            drawSkateboard(ctx, cx: midX, floor: floor, phase: phase)
            p.scale = 0.84
            p.lean = falling ? 0.16 : 0.13
            p.frontLeg = 2.6
            p.backLeg = -2.6
            p.flipperFront = falling ? -2.1 : 0.85
            p.flipperBack = falling ? -2.1 : -0.70
            p.squash = 0.94

        case .snowboarder:
            deckTop = floor - 2.8
            drawSnowboard(ctx, cx: midX, floor: floor, phase: phase)
            // Knees bent, shoulders open: the classic board stance.
            p.scale = 0.82
            p.lean = falling ? -0.18 : 0.20
            p.squash = 0.88
            p.stretchX = 1.06
            p.frontLeg = 3.0
            p.backLeg = -3.0
            p.flipperFront = falling ? -2.1 : 1.00
            p.flipperBack = falling ? -2.1 : -1.00

        case .skier:
            deckTop = floor - 2.6
            drawSkis(ctx, cx: midX, floor: floor, phase: phase)
            p.scale = 0.84
            p.lean = falling ? 0.10 : 0.08
            p.squash = 0.92
            p.frontLeg = 1.7
            p.backLeg = -1.7
            p.flipperFront = falling ? -2.0 : 0.55
            p.flipperBack = falling ? -2.0 : 0.38

        case .surfer:
            deckTop = floor - 3.0
            drawSurfboard(ctx, cx: midX, floor: floor, phase: phase)
            p.scale = 0.82
            p.lean = falling ? -0.12 : -0.10
            p.frontLeg = 3.2
            p.backLeg = -3.2
            p.flipperFront = falling ? -2.1 : 1.05
            p.flipperBack = falling ? -2.1 : -1.05
            p.squash = 0.92

        case .sledder:
            deckTop = floor - 3.0
            drawSled(ctx, cx: midX, floor: floor, phase: phase)
            // Sitting down, gripping the tow rope out front.
            p.scale = 0.86
            p.squash = 0.74
            p.stretchX = 1.10
            p.frontLeg = 4.6
            p.backLeg = 2.6
            p.flipperFront = 1.10
            p.flipperBack = 0.90
        }

        if falling { p.eyes = .wide }
        drawTux(ctx, at: CGPoint(x: midX, y: deckTop + bob * 0), pose: p)

        if genus == .skier { drawSkiPoles(ctx, cx: midX, floor: floor, phase: phase) }
    }

    private static func drawSkateboard(_ ctx: CGContext, cx: CGFloat,
                                       floor: CGFloat, phase: CGFloat) {
        let y = floor - 2.2
        // Deck with kicked-up nose and tail.
        let deck = CGMutablePath()
        deck.move(to: CGPoint(x: cx - 11, y: y - 1.6))
        deck.addLine(to: CGPoint(x: cx - 8, y: y))
        deck.addLine(to: CGPoint(x: cx + 8, y: y))
        deck.addLine(to: CGPoint(x: cx + 11, y: y - 1.6))
        deck.addLine(to: CGPoint(x: cx + 11, y: y - 0.2))
        deck.addLine(to: CGPoint(x: cx - 11, y: y - 0.2))
        deck.closeSubpath()
        ctx.addPath(deck)
        ctx.setFillColor(Pal.wood)
        ctx.fillPath()
        rect(ctx, cx - 8, y - 0.2, 16, 1.2, Pal.woodDark)
        for wx in [cx - 5.5, cx + 5.5] {
            rect(ctx, wx - 0.8, y + 1.0, 1.6, 1.0, Pal.silver)   // truck
            ellipse(ctx, wx, floor - 0.4, 2.6, 2.6, Pal.silver)
            ellipse(ctx, wx, floor - 0.4, 1.1, 1.1, Pal.woodDark)
        }
    }

    private static func drawSnowboard(_ ctx: CGContext, cx: CGFloat,
                                      floor: CGFloat, phase: CGFloat) {
        let y = floor - 1.4
        let tilt = sin(phase) * 0.05
        ctx.saveGState()
        ctx.translateBy(x: cx, y: y)
        ctx.rotate(by: tilt)
        // Long board with both tips curled up.
        let board = CGMutablePath()
        board.move(to: CGPoint(x: -13, y: -2.2))
        board.addQuadCurve(to: CGPoint(x: 13, y: -2.2),
                           control: CGPoint(x: 0, y: 2.6))
        board.addQuadCurve(to: CGPoint(x: -13, y: -2.2),
                           control: CGPoint(x: 0, y: 0.4))
        board.closeSubpath()
        ctx.addPath(board)
        ctx.setFillColor(Pal.crimson)
        ctx.fillPath()
        rect(ctx, -9, -1.2, 18, 0.8, Pal.white)                  // graphic stripe
        for bx in [CGFloat(-4.5), 4.5] {                          // bindings
            rect(ctx, bx - 1.6, -2.6, 3.2, 1.2, Pal.black)
        }
        ctx.restoreGState()
    }

    private static func drawSkis(_ ctx: CGContext, cx: CGFloat,
                                 floor: CGFloat, phase: CGFloat) {
        // Two skis, slightly offset so both read at this size.
        for (i, dy) in [CGFloat(0), -1.6].enumerated() {
            let y = floor - 0.8 + dy
            let lead = CGFloat(i) * 1.4
            let ski = CGMutablePath()
            ski.move(to: CGPoint(x: cx - 11 + lead, y: y))
            ski.addLine(to: CGPoint(x: cx + 9 + lead, y: y))
            ski.addQuadCurve(to: CGPoint(x: cx + 12.5 + lead, y: y - 2.4),
                             control: CGPoint(x: cx + 12.5 + lead, y: y))
            ski.addLine(to: CGPoint(x: cx + 11.5 + lead, y: y - 2.4))
            ski.addQuadCurve(to: CGPoint(x: cx + 9 + lead, y: y - 1.0),
                             control: CGPoint(x: cx + 11 + lead, y: y - 1.0))
            ski.addLine(to: CGPoint(x: cx - 11 + lead, y: y - 1.0))
            ski.closeSubpath()
            ctx.addPath(ski)
            ctx.setFillColor(i == 0 ? Pal.azure : Pal.crimson)
            ctx.fillPath()
        }
    }

    private static func drawSkiPoles(_ ctx: CGContext, cx: CGFloat,
                                     floor: CGFloat, phase: CGFloat) {
        let swing = sin(phase) * 1.2
        ctx.setStrokeColor(Pal.silver)
        ctx.setLineWidth(1.0)
        for (i, dx) in [CGFloat(-7.5), 6.5].enumerated() {
            let top = CGPoint(x: cx + dx + (i == 0 ? -swing : swing), y: floor - 14)
            let bottom = CGPoint(x: cx + dx - 2.5 + (i == 0 ? -swing : swing), y: floor - 0.5)
            ctx.move(to: top)
            ctx.addLine(to: bottom)
        }
        ctx.strokePath()
        // Baskets near the tips.
        for (i, dx) in [CGFloat(-7.5), 6.5].enumerated() {
            let x = cx + dx - 2.2 + (i == 0 ? -swing : swing)
            rect(ctx, x - 1.2, floor - 3.0, 2.4, 0.8, Pal.silver)
        }
    }

    private static func drawSurfboard(_ ctx: CGContext, cx: CGFloat,
                                      floor: CGFloat, phase: CGFloat) {
        let y = floor - 1.6
        // Pointed nose leading the direction of travel.
        let board = CGMutablePath()
        board.move(to: CGPoint(x: cx + 13.5, y: y - 0.6))
        board.addQuadCurve(to: CGPoint(x: cx - 10, y: y - 2.4),
                           control: CGPoint(x: cx + 2, y: y - 3.0))
        board.addQuadCurve(to: CGPoint(x: cx - 10, y: y + 1.0),
                           control: CGPoint(x: cx - 13, y: y - 0.7))
        board.addQuadCurve(to: CGPoint(x: cx + 13.5, y: y - 0.6),
                           control: CGPoint(x: cx + 2, y: y + 1.6))
        board.closeSubpath()
        ctx.addPath(board)
        ctx.setFillColor(Pal.white)
        ctx.fillPath()
        // Centre stripe and a nose flash.
        rect(ctx, cx - 8, y - 1.2, 19, 0.9, Pal.crimson)
        rect(ctx, cx + 9.5, y - 1.4, 3.0, 1.3, Pal.azure)
        // A little foam under the tail.
        for i in 0..<3 {
            let fx = cx - 11 - CGFloat(i) * 2.2 + sin(phase + CGFloat(i)) * 0.8
            ellipse(ctx, fx, floor - 0.6, 2.6 - CGFloat(i) * 0.5, 1.6, Pal.lightGrey)
        }
    }

    private static func drawSled(_ ctx: CGContext, cx: CGFloat,
                                 floor: CGFloat, phase: CGFloat) {
        let y = floor - 1.8
        // Slatted deck with a curled front, plus runners underneath.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: cx - 10, y: y))
        body.addLine(to: CGPoint(x: cx + 8, y: y))
        body.addQuadCurve(to: CGPoint(x: cx + 12, y: y - 3.4),
                          control: CGPoint(x: cx + 12.5, y: y - 0.6))
        body.addLine(to: CGPoint(x: cx + 10.6, y: y - 3.6))
        body.addQuadCurve(to: CGPoint(x: cx + 8, y: y - 1.4),
                          control: CGPoint(x: cx + 10.6, y: y - 1.4))
        body.addLine(to: CGPoint(x: cx - 10, y: y - 1.4))
        body.closeSubpath()
        ctx.addPath(body)
        ctx.setFillColor(Pal.wood)
        ctx.fillPath()
        for i in 0..<4 {
            rect(ctx, cx - 8.4 + CGFloat(i) * 4.4, y - 1.4, 0.8, 1.4, Pal.woodDark)
        }
        rect(ctx, cx - 9, floor - 0.8, 18, 0.9, Pal.silver)       // runner
        // Tow rope up to the flippers.
        ctx.setStrokeColor(Pal.crimson)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: cx + 10.5, y: y - 3.2))
        ctx.addLine(to: CGPoint(x: cx + 3.5, y: y - 6.5 + sin(phase) * 0.6))
        ctx.strokePath()
    }

    // MARK: - Props

    private static func drawUmbrella(_ ctx: CGContext, size: CGSize, phase: CGFloat) {
        let cx = size.width / 2 + sin(phase) * 0.8
        let cy: CGFloat = 8.5
        // Canopy: a half disc built from alternating panels.
        let panels = 5
        for i in 0..<panels {
            let a0 = CGFloat.pi + CGFloat(i) / CGFloat(panels) * .pi
            let a1 = CGFloat.pi + CGFloat(i + 1) / CGFloat(panels) * .pi
            let path = CGMutablePath()
            path.move(to: CGPoint(x: cx, y: cy))
            path.addArc(center: CGPoint(x: cx, y: cy), radius: 11.5,
                        startAngle: a0, endAngle: a1, clockwise: false)
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(i % 2 == 0 ? Pal.beak : Pal.white)
            ctx.fillPath()
        }
        rect(ctx, cx - 0.5, cy, 1.0, 9, Pal.black)          // shaft
        rect(ctx, cx - 2.2, cy + 8.4, 2.4, 1.0, Pal.black)  // crook of the handle
    }

    private static func drawBook(_ ctx: CGContext, size: CGSize, frame: Int) {
        let cx = size.width / 2 + 9.5
        let cy = size.height - 9.0
        let flip = frame >= 6 && frame <= 8
        rect(ctx, cx - 3.5, cy - 3.0, 7, 6, Pal.black)          // covers / outline
        rect(ctx, cx - 2.9, cy - 2.4, 2.5, 4.8, Pal.white)
        rect(ctx, cx + 0.4, cy - 2.4, 2.5, 4.8, flip ? Pal.lightGrey : Pal.white)
        rect(ctx, cx - 0.25, cy - 3.0, 0.5, 6, Pal.black)       // spine
        rect(ctx, cx - 2.4, cy - 0.3, 1.6, 0.6, Pal.grey)       // a hint of text
        if !flip { rect(ctx, cx + 0.9, cy - 0.3, 1.6, 0.6, Pal.grey) }
    }

    private static func drawSplatterDots(_ ctx: CGContext, size: CGSize, k: CGFloat) {
        let cx = size.width / 2
        let y = size.height - 2.5
        let spread = 6 + 8 * k
        for i in 0..<6 {
            let t = CGFloat(i) / 5 * 2 - 1
            let x = cx + t * spread
            let h = 1.2 - abs(t) * 0.5
            rect(ctx, x - 0.6, y - h, 1.4, max(0.8, h), Pal.black)
        }
    }

    private static func drawBolts(_ ctx: CGContext, size: CGSize, frame: Int) {
        let cx = size.width / 2
        ctx.setStrokeColor(Pal.beakLight)
        ctx.setLineWidth(1.2)
        for side in [CGFloat(-1), 1] {
            let path = CGMutablePath()
            let x = cx + side * 13.5
            var y: CGFloat = 0
            path.move(to: CGPoint(x: x, y: y))
            for step in 0..<5 {
                y += 3.4
                path.addLine(to: CGPoint(x: x + CGFloat((frame + step) % 3 - 1) * 2.2, y: y))
            }
            ctx.addPath(path)
        }
        ctx.strokePath()
    }

    private static func drawExplosion(_ ctx: CGContext, size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let rings: [(CGFloat, CGColor)] = [
            (26, Pal.flame), (19, Pal.beakDark), (13, Pal.beakLight), (6, Pal.white),
        ]
        for (radius, color) in rings {
            let path = CGMutablePath()
            let spikes = 13
            for i in 0..<(spikes * 2) {
                let a = CGFloat(i) / CGFloat(spikes * 2) * 2 * .pi
                let r = i % 2 == 0 ? radius : radius * 0.58
                let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(color)
            ctx.fillPath()
        }
    }

    private static func drawBomb(_ ctx: CGContext, size: CGSize, progress: CGFloat) {
        let cx = size.width / 2 + 9
        let cy = size.height - 10
        ellipse(ctx, cx, cy, 11, 11, Pal.white)               // separator ring
        ellipse(ctx, cx, cy, 9, 9, Pal.black)
        ellipse(ctx, cx - 2, cy - 2, 2.4, 2.4, Pal.grey)      // highlight
        // Fuse burning down toward the bomb.
        let fuse = CGMutablePath()
        fuse.move(to: CGPoint(x: cx + 2, y: cy - 4.5))
        fuse.addLine(to: CGPoint(x: cx + 5, y: cy - 8))
        ctx.addPath(fuse)
        ctx.setStrokeColor(Pal.grey)
        ctx.setLineWidth(1.0)
        ctx.strokePath()
        let t = 1 - progress
        let sx = cx + 2 + 3 * t
        let sy = cy - 4.5 - 3.5 * t
        ellipse(ctx, sx, sy, 3.4, 3.4, Pal.beakLight)
        ellipse(ctx, sx, sy, 1.8, 1.8, Pal.white)
    }

    private static func drawBlast(_ ctx: CGContext, size: CGSize, k: CGFloat) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = 6 + k * 22
        ellipse(ctx, c.x, c.y, r, r, Pal.flame)
        ellipse(ctx, c.x, c.y, r * 0.66, r * 0.66, Pal.beakLight)
        ellipse(ctx, c.x, c.y, r * 0.3, r * 0.3, Pal.white)
    }

    private static func drawWings(_ ctx: CGContext, size: CGSize, phase: CGFloat) {
        let cx = size.width / 2
        let cy = size.height - 17
        let spread = 9 + sin(phase) * 3
        for side in [CGFloat(-1), 1] {
            ctx.saveGState()
            ctx.translateBy(x: cx + side * 6, y: cy)
            ctx.rotate(by: side * (0.5 + sin(phase) * 0.25))
            ellipse(ctx, side * 6, 0, spread * 1.7, 9, Pal.white)
            ellipse(ctx, side * 6, 0, spread * 1.7 - 2.5, 6, Pal.lightGrey)
            ctx.restoreGState()
        }
    }

    private static func drawHalo(_ ctx: CGContext, size: CGSize, phase: CGFloat) {
        let cx = size.width / 2 + 1
        let cy = size.height - 29 + sin(phase) * 0.6
        ellipse(ctx, cx, cy, 10, 3.4, Pal.beakLight)
        ellipse(ctx, cx, cy, 6.4, 1.4, Pal.clear, blendClear: true)
    }

    // MARK: - Primitives

    private static func ellipse(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat,
                                _ w: CGFloat, _ h: CGFloat, _ color: CGColor,
                                blendClear: Bool = false) {
        ctx.saveGState()
        if blendClear { ctx.setBlendMode(.clear) }
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h))
        ctx.restoreGState()
    }

    private static func rect(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat,
                             _ w: CGFloat, _ h: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    private static func cross(_ ctx: CGContext, cx: CGFloat, cy: CGFloat,
                              r: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(0.9)
        ctx.move(to: CGPoint(x: cx - r, y: cy - r))
        ctx.addLine(to: CGPoint(x: cx + r, y: cy + r))
        ctx.move(to: CGPoint(x: cx + r, y: cy - r))
        ctx.addLine(to: CGPoint(x: cx - r, y: cy + r))
        ctx.strokePath()
        ctx.restoreGState()
    }
}
