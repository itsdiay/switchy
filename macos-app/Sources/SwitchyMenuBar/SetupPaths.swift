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

    static func watcherAccessibilityTrusted() -> Bool? {
        let watcher = watcherURL
        guard FileManager.default.isExecutableFile(atPath: watcher.path) else { return nil }
        let process = Process()
        process.executableURL = watcher
        process.arguments = ["--check-accessibility"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if text == "true" { return true }
            if text == "false" { return false }
        } catch {
            return nil
        }
        return nil
    }

    static func promptWatcherAccessibility() {
        let watcher = watcherURL
        guard FileManager.default.isExecutableFile(atPath: watcher.path) else { return }
        let process = Process()
        process.executableURL = watcher
        process.arguments = ["--prompt-accessibility"]
        try? process.run()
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
            openSystemSettings("Privacy_Accessibility")
        case .calendar:
            // The daemon still reads the calendar file itself. Change this to "Privacy_Calendars"
            // when the app asks for Calendar access.
            openSystemSettings("Privacy_AllFiles")
        }
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func openDiaExtensions() -> Bool {
        guard let url = URL(string: "dia://extensions") else { return false }
        return NSWorkspace.shared.open(url)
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
