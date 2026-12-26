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

    /// Starts the installed SwitchyWatcher through launchd so macOS judges the
    /// watcher itself. Started as a child of Switchy.app, the prompt would be
    /// credited to Switchy.app and only add Switchy.app to Accessibility.
    private static func promptWatcherViaLaunchd() {
        let watcher = watcherURL
        guard FileManager.default.isExecutableFile(atPath: watcher.path) else { return }
        let label = "com.switchy.axprompt"
        for arguments in [["remove", label], ["submit", "-l", label, "--", watcher.path, "--prompt-accessibility"]] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                return
            }
        }
    }

    /// Asks macOS to list SwitchyWatcher itself under Accessibility, then opens that pane.
    static func promptWatcherAccessibility() {
        promptWatcherViaLaunchd()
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
