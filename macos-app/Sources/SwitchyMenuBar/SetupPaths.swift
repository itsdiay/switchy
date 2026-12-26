import AppKit
import ApplicationServices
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

    static func nodeBinary() -> URL? {
        if let runtime = runtimeConfig(), let path = runtime["nodePath"] as? String, FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let which = Process()
        which.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        which.arguments = ["node"]
        let pipe = Pipe()
        which.standardOutput = pipe
        which.standardError = Pipe()
        do {
            try which.run()
            which.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !path.isEmpty, FileManager.default.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        } catch {
            return nil
        }
        return nil
    }

    static func runtimeConfig() -> [String: Any]? {
        let url = supportDir.appendingPathComponent("runtime.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    static func appAccessibilityTrusted(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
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

    static func openSettings(for permission: PopoverState.Permission) {
        switch permission {
        case .accessibility:
            // The daemon reports SwitchyWatcher's trust, so register the watcher, not Switchy.app.
            promptWatcherAccessibility()
        case .calendar:
            // Switchy.app asks for Calendar access through EventKit.
            openSystemSettings("Privacy_Calendars")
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

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func diaAppURL() -> URL? {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "company.thebrowser.dia") {
            return url
        }
        let fallback = URL(fileURLWithPath: "/Applications/Dia.app")
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    /// dia:// is not registered with Launch Services, so plain open fails.
    /// Handing the URL to Dia.app directly opens its Extensions page.
    static func openDiaExtensions() -> Bool {
        guard let url = URL(string: "dia://extensions"), let dia = diaAppURL() else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: dia, configuration: config) { app, _ in
            DispatchQueue.main.async {
                if let app {
                    app.activate(options: [.activateAllWindows])
                } else {
                    NSRunningApplication.runningApplications(withBundleIdentifier: "company.thebrowser.dia")
                        .first?.activate(options: [.activateAllWindows])
                }
            }
        }
        NSRunningApplication.runningApplications(withBundleIdentifier: "company.thebrowser.dia")
            .first?.activate(options: [.activateAllWindows])
        return true
    }

    static func openStreamDeck() {
        let ids = ["com.elgato.StreamDeck", "com.elgato.StreamDeckXL"]
        for id in ids {
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Elgato Stream Deck.app"))
    }

    static func restartDaemon() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/com.switchy.core"]
        try? process.run()
    }
}
