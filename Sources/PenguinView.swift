import AppKit
import QuartzCore

/// Renders one `World` into a layer tree, one CALayer per penguin.
///
/// The simulation runs on a fixed 60ms tick (XPenguins' `delay 60`) while presentation is
/// driven by the display link, so motion keeps the original's deliberate choppiness
/// without inheriting timer jitter.
final class PenguinView: NSView {
    private var world: World
    private let sheet: [Genus: [Activity: [[CGImage]]]]
    private var layers: [CALayer] = []

    /// A CADisplayLink on macOS 14+, held as AnyObject so this class still compiles
    /// against a 10.15 deployment target where the type does not exist.
    private var link: AnyObject?
    private var timer: Timer?
    private var isRunning = false
    private var lastTimestamp: CFTimeInterval = 0
    private var accumulator: TimeInterval = 0

    /// Points per XPenguins unit.
    private var scale: Double { Prefs.penguinScale }

    init(frame: NSRect, sheet: [Genus: [Activity: [[CGImage]]]]) {
        self.sheet = sheet
        // Build the world at the real screen size straight away. Constructing it
        // empty and resizing afterwards spawned the whole colony into the 60-unit
        // minimum at the far left.
        let unit = Prefs.penguinScale
        self.world = World(count: Prefs.colonySize,
                           size: CGSize(width: frame.width / unit,
                                        height: frame.height / unit))
        super.init(frame: frame)

        wantsLayer = true
        layer?.backgroundColor = .clear
        // Work top-left down, matching the simulation's coordinate system.
        layer?.isGeometryFlipped = true
        layerContentsRedrawPolicy = .never

        syncWorldSize()
        rebuildLayers()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncWorldSize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let s = window?.backingScaleFactor ?? 2
        layer?.contentsScale = s
        for l in layers { l.contentsScale = s }
    }

    private func syncWorldSize() {
        world.resize(to: CGSize(width: bounds.width / scale, height: bounds.height / scale))
    }

    /// Rebuild the layer pool when the colony size changes.
    private func rebuildLayers() {
        layers.forEach { $0.removeFromSuperlayer() }
        layers = world.toons.map { _ in
            let l = CALayer()
            l.anchorPoint = .zero
            l.contentsScale = window?.backingScaleFactor ?? 2
            // Nearest-neighbour keeps the 30px art crisp and chunky when scaled up
            // instead of smearing it.
            l.magnificationFilter = .nearest
            l.minificationFilter = .nearest
            l.isHidden = true
            layer?.addSublayer(l)
            return l
        }
    }

    // MARK: - Run loop

    func start() {
        guard !isRunning else { return }
        isRunning = true
        world.setCount(Prefs.colonySize)
        if layers.count != world.toons.count { rebuildLayers() }
        syncWorldSize()
        lastTimestamp = 0
        accumulator = 0
        if #available(macOS 14, *) {
            let displayLink = displayLink(target: self, selector: #selector(step(_:)))
            displayLink.add(to: .main, forMode: .common)
            link = displayLink
        } else {
            // Pre-Sonoma there is no CADisplayLink on NSView. A plain 60ms timer is
            // no loss here: the simulation is fixed-tick, which is XPenguins' own cadence.
            let t = Timer(timeInterval: Activity.tickInterval, repeats: true) { [weak self] t in
                self?.step(t)
            }
            t.tolerance = Activity.tickInterval * 0.1
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func stop() {
        isRunning = false
        if #available(macOS 14, *) {
            (link as? CADisplayLink)?.invalidate()
        }
        link = nil
        timer?.invalidate()
        timer = nil
    }

    @objc private func step(_ sender: Any) {
        let now = CACurrentMediaTime()
        if lastTimestamp == 0 { lastTimestamp = now }
        // Clamp so a stall (app suspended, display asleep) doesn't fast-forward the world.
        let delta = min(now - lastTimestamp, 0.25)
        lastTimestamp = now
        accumulator += delta

        var ticked = false
        while accumulator >= Activity.tickInterval {
            accumulator -= Activity.tickInterval
            world.tick()
            ticked = true
        }
        if ticked { present() }
    }

    private func present() {
        let s = CGFloat(scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (toon, layer) in zip(world.toons, layers) {
            guard toon.isVisible else {
                layer.isHidden = true
                continue
            }
            let spec = toon.spec
            let dirs = (sheet[toon.genus] ?? sheet[.classic]!)[toon.activity]!
            let image = dirs[min(toon.direction, dirs.count - 1)][min(toon.frame, spec.frames - 1)]
            let origin = toon.boxOrigin
            layer.isHidden = false
            layer.contents = image
            layer.frame = CGRect(x: CGFloat(origin.x) * s,
                                 y: CGFloat(origin.y) * s,
                                 width: CGFloat(spec.width) * s,
                                 height: CGFloat(spec.height) * s)
        }
        CATransaction.commit()
    }

    /// Called when the colony size or penguin scale changes from the menu.
    func settingsChanged() {
        world.setCount(Prefs.colonySize)
        if layers.count != world.toons.count { rebuildLayers() }
        syncWorldSize()
    }
}
