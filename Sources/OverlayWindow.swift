import AppKit

/// A borderless, transparent, click-through window covering one whole screen.
final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame,
                   styleMask: [.borderless],
                   backing: .buffered,
                   defer: false)

        // Above normal windows and the menu bar, the same level the system's own
        // screen saver uses.
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true          // clicks fall through to the real desktop
        isReleasedWhenClosed = false
        displaysWhenScreenProfileChanges = true

        // `.fullScreenAuxiliary` is the one that matters: without it the overlay
        // disappears whenever a full-screen app has focus.
        collectionBehavior = [.canJoinAllSpaces, .stationary,
                              .ignoresCycle, .fullScreenAuxiliary]

        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
