import AppKit
import Foundation

enum SetupPaths {
    static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Switchy")
    }

    static var runtimeWatcher: URL {
        supportDir.appendingPathComponent("runtime/SwitchyWatcher")
    }

    static var bundledWatcher: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/SwitchyWatcher")
    }

    static var watcherURL: URL {
        FileManager.default.fileExists(atPath: runtimeWatcher.path) ? runtimeWatcher : bundledWatcher
    }

    static var installedExtension: URL {
        supportDir.appendingPathComponent("extension")
    }

    static var bundledExtension: URL {
        Bundle.main.resourceURL?.appendingPathComponent("extension")
            ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/extension")
    }

    static func extensionFolder() -> URL? {
        let candidates = [
            installedExtension,
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("code/switchy/extension"),
            bundledExtension,
            Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("extension"),
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("manifest.json").path) }
    }

    /// Runs the installed SwitchyWatcher through launchd so macOS judges the
    /// watcher's own Accessibility grant. A copy started by Switchy.app or a
    /// terminal can inherit that parent's grant and report trusted wrongly.
    private static func runWatcherViaLaunchd(_ argument: String, label: String, waitForExit: Bool) -> String? {
        let watcher = watcherURL
        guard FileManager.default.isExecutableFile(atPath: watcher.path) else { return nil }
        let output = supportDir.appendingPathComponent("\(label).txt")
        try? FileManager.default.removeItem(at: output)
        _ = launchctl(["remove", label])
        guard launchctl(["submit", "-l", label, "-o", output.path, "--", watcher.path, argument]) else { return nil }
        // Removing the job stops its process, so only the finished check is removed here.
        defer { if waitForExit { _ = launchctl(["remove", label]) } }
        guard waitForExit else { return nil }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if let text = try? String(contentsOf: output, encoding: .utf8),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return nil
    }

    private static func launchctl(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    static func watcherAccessibilityTrusted() -> Bool? {
        guard let text = runWatcherViaLaunchd("--check-accessibility", label: "com.switchy.axcheck", waitForExit: true) else {
            return nil
        }
        if text == "true" { return true }
        if text == "false" { return false }
        return nil
    }

    /// Asks macOS to list SwitchyWatcher itself under Accessibility, then opens that pane.
    static func promptWatcherAccessibility() {
        _ = runWatcherViaLaunchd("--prompt-accessibility", label: "com.switchy.axprompt", waitForExit: false)
        openSystemSettings("Privacy_Accessibility")
    }

    static func openSystemSettings(_ pane: String) {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?\(pane)",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
        // An accessory (menu bar) app cannot always bring Finder forward, so activate it directly.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
                .first?.activate(options: [.activateAllWindows])
        }
    }

    /// A menu bar app cannot always bring a browser forward by opening a page in it, so activate it directly.
    static func openExtensionsPage(in browser: SetupBrowser) {
        guard let app = browser.installedURL else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([browser.extensionsPage], withApplicationAt: app, configuration: configuration) { app, _ in
            DispatchQueue.main.async { app?.activate(options: [.activateAllWindows]) }
        }
    }

    static var streamDeckApp: URL? {
        ["com.elgato.StreamDeck", "com.elgato.StreamDeckXL"].lazy
            .compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .first
    }

    static func openStreamDeck() {
        guard let app = streamDeckApp else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func openStreamDeckDownload() {
        NSWorkspace.shared.open(URL(string: "https://www.elgato.com/downloads")!)
    }

    static func restartDaemon() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/com.switchy.core"]
        try? process.run()
    }
}
