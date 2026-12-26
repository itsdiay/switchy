import AppKit
import ApplicationServices
import Foundation

enum SetupPaths {
    static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Switchy")
    }

    static var bundledWatcher: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/SwitchyWatcher")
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

    static func appAccessibilityTrusted(prompt: Bool) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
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

    static func openExtensionsPage(in browser: SetupBrowser) {
        guard let app = browser.installedURL else { return }
        NSWorkspace.shared.open([browser.extensionsPage], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func restartDaemon() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/com.switchy.core"]
        try? process.run()
    }
}
