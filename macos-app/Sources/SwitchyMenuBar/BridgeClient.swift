import Foundation

@MainActor
final class BridgeClient: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var connected = false
    @Published var lastError: String?
    @Published private(set) var testScene: String?

    private var socket: URLSessionWebSocketTask?
    private var reconnectWork: DispatchWorkItem?
    private let session = URLSession(configuration: .default)
    private var started = false
    private var settingsVisible = false
    private var pendingPreviewStop = false

    var isOnline: Bool {
        connected && snapshot != nil && snapshot?.health.daemon == true
    }

    func start() {
        guard !started else { return }
        started = true
        connect()
    }

    func send(command: String, settings: [String: Any]? = nil, previewScene: String? = nil) {
        var payload: [String: Any] = [
            "v": 1,
            "type": "command",
            "command": command,
        ]
        if let settings { payload["settings"] = settings }
        if let previewScene { payload["previewScene"] = previewScene }
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8),
              let task = socket else { return }
        task.send(.string(text)) { [weak self, weak task] error in
            if let error {
                Task { @MainActor in
                    guard let self, let task, self.socket === task else { return }
                    self.fail(task, error: error)
                }
            }
        }
    }

    func setSource(_ key: String, path: WritableKeyPath<SourceToggles, Bool>, enabled: Bool) {
        guard isOnline, var current = snapshot else { return }
        current.settings.sources[keyPath: path] = enabled
        if let app = current.defaultApp {
            current.settings.defaultCallApp = app.rawValue
        }
        snapshot = current
        send(command: "updateSettings", settings: ["sources": [key: enabled]])
    }

    func setDefaultApp(_ app: DefaultCallApp) {
        guard isOnline, snapshot?.enabledCallApps.contains(app) == true else { return }
        snapshot?.settings.defaultCallApp = app.rawValue
        send(command: "updateSettings", settings: ["defaultCallApp": app.rawValue])
    }

    func setLookahead(_ minutes: Int) {
        guard isOnline else { return }
        snapshot?.settings.calendarLookaheadMinutes = minutes
        send(command: "updateSettings", settings: ["calendarLookaheadMinutes": minutes])
    }

    func openSettings() {
        settingsVisible = true
    }

    func closeSettings() {
        settingsVisible = false
        stopTesting()
    }

    func startTesting(_ scene: String) {
        guard isOnline, settingsVisible else { return }
        pendingPreviewStop = false
        testScene = scene
        send(command: "setPreview", settings: ["previewKeyStates": true, "previewScene": scene], previewScene: scene)
    }

    func stopTesting() {
        let active = testScene != nil || snapshot?.settings.previewKeyStates == true || snapshot?.preview == true
        testScene = nil
        guard active || pendingPreviewStop else { return }
        pendingPreviewStop = true
        if connected {
            send(command: "updateSettings", settings: ["previewKeyStates": false])
        }
    }

    private func token() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Switchy/bridge.token")
        return (try? String(contentsOf: url, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func connect() {
        reconnectWork?.cancel()
        reconnectWork = nil
        guard let token = token(), !token.isEmpty else {
            lastError = "Waiting for Switchy daemon token"
            scheduleReconnect()
            return
        }
        guard let url = URL(string: "ws://127.0.0.1:17890") else { return }
        let task = session.webSocketTask(with: url)
        socket = task
        task.resume()
        let hello: [String: Any] = [
            "v": 1,
            "type": "hello",
            "role": "menubar",
            "token": token,
            "clientId": "macos-menubar",
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: hello),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { [weak self, weak task] error in
            if let error {
                Task { @MainActor in
                    guard let self, let task else { return }
                    self.fail(task, error: error)
                }
            }
        }
        listen(task)
    }

    private func listen(_ task: URLSessionWebSocketTask) {
        task.receive { [weak self, weak task] result in
            Task { @MainActor in
                guard let self, let task, self.socket === task else { return }
                switch result {
                case .failure(let error):
                    self.fail(task, error: error)
                case .success(let message):
                    switch message {
                    case .string(let text):
                        self.handle(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handle(text)
                        }
                    @unknown default:
                        break
                    }
                    if self.socket === task {
                        self.listen(task)
                    }
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        if let envelope = try? JSONDecoder().decode(SnapshotEnvelope.self, from: data),
           envelope.type == "snapshot",
           let snapshot = envelope.snapshot {
            self.snapshot = snapshot
            connected = true
            lastError = nil

            if snapshot.settings.previewKeyStates || snapshot.preview {
                // Preview blocks real commands, so it must not survive outside Settings.
                if !settingsVisible || pendingPreviewStop {
                    testScene = nil
                    pendingPreviewStop = true
                    send(command: "updateSettings", settings: ["previewKeyStates": false])
                }
            } else {
                pendingPreviewStop = false
            }
        }
    }

    private func fail(_ task: URLSessionWebSocketTask, error: Error) {
        guard socket === task else { return }
        socket = nil
        task.cancel(with: .goingAway, reason: nil)
        connected = false
        if testScene != nil || snapshot?.settings.previewKeyStates == true {
            pendingPreviewStop = true
        }
        testScene = nil
        lastError = error.localizedDescription
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.connect()
            }
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }
}
