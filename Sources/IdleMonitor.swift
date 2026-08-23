import AppKit
import CoreGraphics

/// Watches how long the user has been away from the keyboard and trackpad.
///
/// `CGEventSource.secondsSinceLastEventType` is a system-wide aggregate counter, so unlike
/// an event tap or a global NSEvent monitor it needs no Accessibility or Input Monitoring
/// permission — the app never prompts for anything. Waking up uses the same counter
/// rather than an event monitor, for exactly that reason.
final class IdleMonitor {
    /// How often to check while waiting for the user to go away.
    private let watchInterval: TimeInterval = 1.0
    /// How often to check once the penguins are out, so dismissal feels instant.
    private let activeInterval: TimeInterval = 0.15

    var onIdle: (() -> Void)?
    var onActivity: (() -> Void)?

    private var timer: Timer?
    private var isActive = false
    private var paused = false
    /// Dismissal stays disarmed until the user has actually been still for a moment.
    /// Without this, "Release the penguins now" would be undone by the very click
    /// that chose the menu item.
    private var dismissArmed = false

    /// `kCGAnyInputEventType` is `(CGEventType)(~0)` in the C headers, which has no Swift
    /// case. It is the only value that reports real input idle time: `.null` returns time
    /// since the last *null* event, which is effectively uptime and never resets.
    private static let anyInputEvent = CGEventType(rawValue: ~0)

    static var idleSeconds: TimeInterval {
        if let any = anyInputEvent {
            return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any)
        }
        // Fallback if that ever stops importing: the earliest of the input events we care about.
        let types: [CGEventType] = [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown,
                                    .scrollWheel, .flagsChanged, .otherMouseDown]
        return types
            .map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }
            .min() ?? 0
    }

    func start() {
        schedule(interval: watchInterval)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Suspend polling entirely (display asleep, screen locked, feature switched off).
    func setPaused(_ value: Bool) {
        paused = value
        if value {
            stop()
        } else if timer == nil {
            schedule(interval: isActive ? activeInterval : watchInterval)
        }
    }

    /// Called by the controller when the overlay goes up or comes down, so polling
    /// can tighten up while penguins are on screen.
    func setOverlayActive(_ value: Bool) {
        guard value != isActive else { return }
        isActive = value
        dismissArmed = false
        guard !paused else { return }
        schedule(interval: value ? activeInterval : watchInterval)
    }

    private func schedule(interval: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.check()
        }
        t.tolerance = interval * 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func check() {
        guard !paused, Prefs.enabled else { return }
        let idle = Self.idleSeconds
        if isActive {
            guard dismissArmed else {
                if idle > 1.0 { dismissArmed = true }
                return
            }
            // Any input at all resets the counter, so a small threshold means
            // "the user just touched something".
            if idle < activeInterval * 3 {
                onActivity?()
            }
        } else if idle >= Prefs.idleSeconds {
            onIdle?()
        }
    }
}
