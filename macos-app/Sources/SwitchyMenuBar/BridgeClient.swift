import Foundation

@MainActor
final class BridgeClient: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var connected = false
    @Published var lastError: String?

    var onNativeCommand: ((String) -> Void)?
    /// Called each time the daemon starts answering.
    var onConnect: (() -> Void)?

    private let role: String
    private var socket: URLSessionWebSocketTask?
    private var reconnectWork: DispatchWorkItem?
    private let session = URLSession(configuration: .default)

    init(role: String = "menubar") {
        self.role = role
    }

    func start() {
        connect()
    }

    func send(state: String, type: String) {
        guard connected else { return }
        socket?.send(.string(#"{"v":1,"type":"\#(type)","state":\#(state)}"#)) { _ in }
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
        let hello = #"{"v":1,"type":"hello","role":"\#(role)","token":"\#(token)","clientId":"macos-\#(role)"}"#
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
                    let isNew = !self.connected
                    self.connected = true
                    self.lastError = nil
                    if isNew { self.onConnect?() }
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
        } else if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object["type"] as? String == "native.command", let command = object["command"] as? String {
            onNativeCommand?(command)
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
