import AppKit

/// Owns one overlay window per screen and the shared sprite sheet.
final class OverlayController {
    private var windows: [OverlayWindow] = []
    private var views: [PenguinView] = []
    private lazy var sheet = SpriteFactory.makeSheet()

    private(set) var isShowing = false

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
    }

    func show() {
        guard !isShowing else { return }
        isShowing = true
        build()
    }

    func hide() {
        guard isShowing else { return }
        isShowing = false
        teardown()
    }

    func settingsChanged() {
        guard isShowing else { return }
        views.forEach { $0.settingsChanged() }
    }

    private func build() {
        teardown()
        for screen in NSScreen.screens {
            let window = OverlayWindow(screen: screen)
            let view = PenguinView(frame: NSRect(origin: .zero, size: screen.frame.size),
                                   sheet: sheet)
            view.autoresizingMask = [.width, .height]
            window.contentView = view
            window.orderFrontRegardless()
            view.start()
            windows.append(window)
            views.append(view)
        }
    }

    private func teardown() {
        views.forEach { $0.stop() }
        windows.forEach { $0.orderOut(nil) }
        views.removeAll()
        windows.removeAll()
    }

    @objc private func screensChanged() {
        // A monitor was plugged in, unplugged, or rearranged: rebuild to match.
        guard isShowing else { return }
        build()
    }
}
