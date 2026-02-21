import Foundation

@MainActor @Observable
class WebSocketManager {
    private var task: URLSessionWebSocketTask?
    private(set) var isConnected = false
    private var sessionId: String = "demo-001"
    var onMessage: ((WebSocketMessage) -> Void)?
    private var listenTask: Task<Void, Never>?

    private static let maxRetries = 10
    private static let maxBackoff: TimeInterval = 30

    func connect(sessionId: String) {
        self.sessionId = sessionId
        disconnect()

        guard let url = URL(string: "ws://localhost:3001?user=\(sessionId)") else { return }
        task = URLSession.shared.webSocketTask(with: url)
        task?.maximumMessageSize = 16 * 1024 * 1024  // 16 MB (default is 1 MB)
        task?.resume()
        print("[ws] Connecting as session \"\(sessionId)\"")
        startListening()
    }

    func disconnect() {
        listenTask?.cancel()
        listenTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        isConnected = false
    }

    private func startListening() {
        listenTask?.cancel()
        listenTask = Task { [weak self] in
            var retryCount = 0
            while !Task.isCancelled {
                guard let wsTask = self?.task else { return }
                do {
                    let message = try await wsTask.receive()
                    retryCount = 0
                    if self?.isConnected == false { self?.isConnected = true }

                    switch message {
                    case .string(let text):
                        if let data = text.data(using: .utf8) {
                            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                               let type = json["type"] as? String {
                                print("[ws] Received: \(type)")
                            }
                            if let wsMessage = WebSocketMessage.decode(from: data) {
                                self?.onMessage?(wsMessage)
                            }
                        }
                    case .data(let data):
                        if let wsMessage = WebSocketMessage.decode(from: data) {
                            self?.onMessage?(wsMessage)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    guard let self else { return }
                    self.isConnected = false
                    retryCount += 1

                    if retryCount > WebSocketManager.maxRetries {
                        print("[ws] Max retries (\(WebSocketManager.maxRetries)) reached — giving up")
                        return
                    }

                    let delay = min(pow(2.0, Double(retryCount)), WebSocketManager.maxBackoff)
                    print("[ws] Receive error: \(error.localizedDescription) — retry \(retryCount)/\(WebSocketManager.maxRetries) in \(Int(delay))s")

                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled else { return }

                    self.task?.cancel(with: .goingAway, reason: nil)
                    guard let url = URL(string: "ws://localhost:3001?user=\(self.sessionId)") else { return }
                    self.task = URLSession.shared.webSocketTask(with: url)
                    self.task?.maximumMessageSize = 16 * 1024 * 1024
                    self.task?.resume()
                    print("[ws] Reconnecting as session \"\(self.sessionId)\"")
                }
            }
        }
    }
}
