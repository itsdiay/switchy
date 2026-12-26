import Foundation

/// Runs SwitchyWatcher as part of the app, so macOS asks for and lists the Accessibility permission as "Switchy".
/// The daemon keeps a watcher of its own for when the app is not open.
@MainActor
final class AppWatcher {
    private let client = BridgeClient(role: "watcher")
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var lastState: String?

    func start() {
        guard FileManager.default.isExecutableFile(atPath: SetupPaths.bundledWatcher.path) else { return }
        client.onConnect = { [weak self] in self?.report() }
        client.onNativeCommand = { [weak self] command in
            try? self?.input?.write(contentsOf: Data("{\"command\":\"\(command)\"}\n".utf8))
        }
        client.start()
        launch()
    }

    /// A running helper can miss that it was just given permission. A new one never does.
    func restart() {
        process?.terminate()
    }

    private func report() {
        if let lastState { client.send(state: lastState, type: "native.state") }
    }

    private func launch() {
        let process = Process(), output = Pipe(), input = Pipe()
        process.executableURL = SetupPaths.bundledWatcher
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.read(data) } }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self?.launch() } }
        }
        buffer.removeAll()
        self.process = process
        self.input = input.fileHandleForWriting
        try? process.run()
    }

    private func read(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 0x0A) {
            lastState = String(data: buffer[buffer.startIndex..<end], encoding: .utf8)
            buffer.removeSubrange(buffer.startIndex...end)
            report()
        }
    }
}
