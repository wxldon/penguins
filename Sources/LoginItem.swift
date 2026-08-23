import AppKit
import ServiceManagement

/// Launch at login, with a fallback for macOS 12 and earlier.
///
/// `SMAppService` is the modern answer but only exists from Ventura. Older systems get
/// a LaunchAgent plist written to ~/Library/LaunchAgents, which is how this was always
/// done before and which takes effect at the next login.
enum LoginItem {
    private static var label: String {
        Bundle.main.bundleIdentifier ?? "com.weldonyang.Penguins"
    }

    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    /// Older systems only notice the agent at the next login, so the menu can say so.
    static var appliesAtNextLogin: Bool {
        if #available(macOS 13, *) { return false }
        return true
    }

    static var isEnabled: Bool {
        if #available(macOS 13, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return FileManager.default.fileExists(atPath: agentURL.path)
    }

    static func setEnabled(_ enabled: Bool) throws {
        if #available(macOS 13, *) {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } else {
            try setLegacyAgent(enabled)
        }
    }

    private static func setLegacyAgent(_ enabled: Bool) throws {
        let fm = FileManager.default
        guard enabled else {
            if fm.fileExists(atPath: agentURL.path) {
                try fm.removeItem(at: agentURL)
            }
            return
        }
        guard let executable = Bundle.main.executableURL?.path else {
            throw CocoaError(.fileNoSuchFile)
        }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive",
        ]
        try fm.createDirectory(at: agentURL.deletingLastPathComponent(),
                               withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: plist,
                                                      format: .xml, options: 0)
        try data.write(to: agentURL, options: .atomic)
    }
}
