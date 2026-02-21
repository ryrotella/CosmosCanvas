import Foundation

@Observable
class WebSocketManager {
    private var task: URLSessionWebSocketTask?
    private(set) var isConnected = false
    private var sessionId: String = "demo-001"
    var onMessage: ((WebSocketMessage) -> Void)?

    func connect(sessionId: String) {
        self.sessionId = sessionId
        disconnect()

        guard let url = URL(string: "ws://localhost:3001?user=\(sessionId)") else { return }
        task = URLSession.shared.webSocketTask(with: url)
        task?.resume()
        print("[ws] Connecting as session \"\(sessionId)\"")
        listen()
    }

    func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        isConnected = false
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }

            switch result {
            case .success(.string(let text)):
                if !self.isConnected {
                    DispatchQueue.main.async { self.isConnected = true }
                }
                if let data = text.data(using: .utf8),
                   let message = WebSocketMessage.decode(from: data) {
                    DispatchQueue.main.async {
                        self.onMessage?(message)
                    }
                }

            case .success(.data(let data)):
                if !self.isConnected {
                    DispatchQueue.main.async { self.isConnected = true }
                }
                if let message = WebSocketMessage.decode(from: data) {
                    DispatchQueue.main.async {
                        self.onMessage?(message)
                    }
                }

            case .failure(let error):
                print("[ws] Receive error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.isConnected = false
                }
                // Auto-reconnect after 2 seconds
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    self.connect(sessionId: self.sessionId)
                }
                return

            @unknown default:
                break
            }

            // Continue listening
            if self.isConnected {
                self.listen()
            }
        }
    }
}
