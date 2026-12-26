import Foundation

@MainActor
final class BridgeClient: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var connected = false
    @Published var lastError: String?

    private var socket: URLSessionWebSocketTask?
    private var reconnectWork: DispatchWorkItem?
    private let session = URLSession(configuration: .default)

    func start() {
        connect()
    }

    func send(command: String, settings: [String: Any]? = nil, previewScene: String? = nil, tabId: Int? = nil) {
        var payload: [String: Any] = [
            "v": 1,
            "type": "command",
            "command": command,
        ]
        if let settings { payload["settings"] = settings }
        if let previewScene { payload["previewScene"] = previewScene }
        if let tabId { payload["tabId"] = tabId }
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(text)) { [weak self] error in
            if let error {
                Task { @MainActor in self?.lastError = error.localizedDescription }
            }
        }
    }

    private func token() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Switchy/bridge.token")
        return (try? String(contentsOf: url, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func connect() {
        reconnectWork?.cancel()
        guard let token = token(), !token.isEmpty else {
            lastError = "Waiting for Switchy daemon token"
            scheduleReconnect()
            return
        }
        guard let url = URL(string: "ws://127.0.0.1:17890") else { return }
        let task = session.webSocketTask(with: url)
        socket = task
        task.resume()
        let hello = #"{"v":1,"type":"hello","role":"menubar","token":"\#(token)","clientId":"macos-menubar"}"#
        task.send(.string(hello)) { [weak self] error in
            if let error {
                Task { @MainActor in
                    self?.connected = false
                    self?.lastError = error.localizedDescription
                    self?.scheduleReconnect()
                }
            }
        }
        listen()
    }

    private func listen() {
        socket?.receive { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .failure(let error):
                    self.connected = false
                    self.lastError = error.localizedDescription
                    self.scheduleReconnect()
                case .success(let message):
                    self.connected = true
                    self.lastError = nil
                    if case .string(let text) = message {
                        self.handle(text)
                    }
                    self.listen()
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
        }
    }

    private func scheduleReconnect() {
        reconnectWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.connect()
        }
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }
}
