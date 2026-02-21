import Foundation
import SwiftUI

@Observable
class CanvasViewModel {
    // State
    var items: [CanvasItem] = []
    var connections: [Connection] = []
    var overview: Overview = .empty
    var ambientText: String = ""
    var undoSnapshot: UndoSnapshot?
    var activeCardPrompt: CardPromptState?
    var searchOpen: Bool = false
    var sessionId: String = "demo-001"

    // Services
    let api = APIService()
    let ws = WebSocketManager()
    let calendar = CalendarService()
    let screenCapture = ScreenCaptureService()

    private var inferDebounceTask: Task<Void, Never>?
    private var animationTimer: Timer?
    private var nodeIdCounter: Int = Int(Date.now.timeIntervalSince1970 * 1000)

    struct UndoSnapshot {
        let positions: [(id: String, x: CGFloat, y: CGFloat)]
        let reason: String
    }

    struct CardPromptState {
        let nodeId: String
        let position: CGPoint
    }

    // MARK: - Lifecycle

    func start() {
        api.sessionId = sessionId
        ws.onMessage = { [weak self] message in
            self?.handleMessage(message)
        }
        ws.connect(sessionId: sessionId)
        calendar.requestAccessAndFetch(api: api)

        // Delay screen capture slightly
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            self.screenCapture.start(api: self.api)
        }
    }

    // MARK: - WebSocket Message Handling (port of App.jsx switch)

    private func handleMessage(_ message: WebSocketMessage) {
        switch message {
        case .state(let sessionState):
            items = sessionState.canvasItems
            // Assign radial positions to items with missing/invalid coordinates
            for i in items.indices {
                if items[i].position.x.isNaN || items[i].position.y.isNaN {
                    items[i].position = getRadialPosition()
                }
            }
            if sessionState.overview.hasContent {
                overview = sessionState.overview
            }
            // Clean connections referencing removed items
            let ids = Set(items.map(\.id))
            connections = connections.filter { ids.contains($0.fromId) && ids.contains($0.toId) }

        case .ambientLabel(let text):
            ambientText = text

        case .canvasTag(let itemId, let tags):
            if let idx = items.firstIndex(where: { $0.id == itemId }) {
                items[idx].tags = Array(Set(items[idx].tags + tags))
            }

        case .canvasAnnotate(let itemId, let note):
            if let idx = items.firstIndex(where: { $0.id == itemId }) {
                items[idx].agentNote = note
            }

        case .canvasGroup(let groupId, let itemIds, let label):
            for id in itemIds {
                if let idx = items.firstIndex(where: { $0.id == id }) {
                    items[idx].group = CanvasItem.ItemGroup(id: groupId, label: label)
                }
            }

        case .canvasConnect(let fromId, let toId, let label, let strength):
            let exists = connections.contains {
                ($0.fromId == fromId && $0.toId == toId) ||
                ($0.fromId == toId && $0.toId == fromId)
            }
            if !exists {
                let conn = Connection(
                    id: "conn-\(Int(Date.now.timeIntervalSince1970 * 1000))-\(Int.random(in: 1000...9999))",
                    fromId: fromId,
                    toId: toId,
                    label: label,
                    strength: Connection.Strength(rawValue: strength) ?? .subtle
                )
                connections.append(conn)
            }

        case .canvasRearrange(let moves, let reason):
            // Save undo snapshot
            undoSnapshot = UndoSnapshot(
                positions: items.map { ($0.id, $0.position.x, $0.position.y) },
                reason: reason
            )
            // Set target positions for animation
            for move in moves {
                if let idx = items.firstIndex(where: { $0.id == move.itemId }) {
                    items[idx].targetPosition = CGPoint(x: move.x, y: move.y)
                    items[idx].isAnimating = true
                }
            }
            startAnimation()

        case .canvasOverview(let themes, let insights, let suggestions):
            overview = Overview(themes: themes, insights: insights, suggestions: suggestions)

        case .canvasCardResponse(let itemId, let response):
            if let idx = items.firstIndex(where: { $0.id == itemId }) {
                items[idx].agentNote = response
            }

        case .canvasIntelligence(let itemId, let intelligence):
            if let idx = items.firstIndex(where: { $0.id == itemId }) {
                items[idx].itemIntelligence = intelligence
            }

        case .unknown:
            break
        }
    }

    // MARK: - Node Management

    func generateId() -> String {
        nodeIdCounter += 1
        return "item-\(nodeIdCounter)"
    }

    /// Fibonacci sphere → 2D projection for naturally-spaced card layout.
    /// Golden angle distributes N points evenly on a sphere, then projects (x, y) to screen.
    /// Ported from teammate's ImageCards Fibonacci layout.
    func getRadialPosition() -> CGPoint {
        let n = items.count
        let spreadRadius: CGFloat = 320
        let goldenAngle = CGFloat.pi * (3.0 - sqrt(5.0)) // ~2.3999 rad

        guard n > 0 else { return CGPoint(x: -140, y: -40) }

        let i = n // next index (items.count before adding)
        let total = max(n, 1)
        let t = total <= 1 ? 0.0 : CGFloat(i) / CGFloat(total)
        let phi = CGFloat(i) * goldenAngle
        let cosTheta = 1.0 - 2.0 * t
        let sinTheta = sqrt(max(0, 1.0 - cosTheta * cosTheta))

        let sx = sinTheta * cos(phi)
        let sy = sinTheta * sin(phi)

        return CGPoint(
            x: sx * spreadRadius - 80,
            y: sy * spreadRadius - 30
        )
    }

    func addNode(type: CanvasItem.ItemType, content: String, position: CGPoint? = nil) {
        let id = generateId()
        let pos = position ?? getRadialPosition()
        let item = CanvasItem(
            id: id,
            type: type,
            content: content,
            position: pos,
            tags: [],
            agentNote: nil,
            itemIntelligence: nil,
            group: nil,
            createdAt: ISO8601DateFormatter().string(from: Date())
        )
        items.append(item)

        // Sync to backend + analyze + trigger inference
        Task {
            do {
                try await api.postItem(item)
                try await api.analyzeItem(itemId: id, type: type.rawValue, content: content)
            } catch {
                print("[api] addNode error: \(error.localizedDescription)")
            }
        }
        triggerInference(type: type, content: content, itemId: id)

        // System sound feedback
        NSSound(named: "Pop")?.play()
    }

    func deleteNode(id: String) {
        items.removeAll { $0.id == id }
        connections.removeAll { $0.fromId == id || $0.toId == id }
        Task {
            do { try await api.deleteItem(id: id) }
            catch { print("[api] deleteNode error: \(error.localizedDescription)") }
        }
    }

    func updateNodePosition(id: String, position: CGPoint) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].position = position
        }
    }

    func syncNodePosition(id: String) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        Task {
            do { try await api.postItem(item) }
            catch { print("[api] syncPosition error: \(error.localizedDescription)") }
        }
    }

    // MARK: - Inference

    func triggerInference(type: CanvasItem.ItemType, content: String, itemId: String) {
        inferDebounceTask?.cancel()
        inferDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }

            let text: String
            switch type {
            case .image:
                text = "[User added an image to the canvas] (item_id: \(itemId))"
            case .link:
                text = "User pasted a link: \(content) (item_id: \(itemId))"
            case .text:
                text = "User added a note: \"\(content)\" (item_id: \(itemId))"
            case .drawing:
                text = "[User drew on the canvas] (item_id: \(itemId))"
            }
            do { try await api.infer(input: text) }
            catch { print("[api] infer error: \(error.localizedDescription)") }
        }
    }

    // MARK: - Card Prompting

    func handleCardPrompt(nodeId: String, question: String) async {
        guard let node = items.first(where: { $0.id == nodeId }) else { return }
        let context = "card_prompt:\(nodeId)"
        let text = "[User asks about card \"\(node.content.prefix(50))\"]: \(question)"
        do { try await api.infer(input: text, context: context) }
        catch { print("[api] cardPrompt error: \(error.localizedDescription)") }
    }

    // MARK: - Undo

    func undoRearrange() {
        guard let snapshot = undoSnapshot else { return }
        for saved in snapshot.positions {
            if let idx = items.firstIndex(where: { $0.id == saved.id }) {
                items[idx].targetPosition = CGPoint(x: saved.x, y: saved.y)
                items[idx].isAnimating = true
            }
        }
        undoSnapshot = nil
        startAnimation()
    }

    // MARK: - Animation (port of InfiniteCanvas.jsx rearrangement animation)

    private func startAnimation() {
        animationTimer?.invalidate()
        animationTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }

            var stillAnimating = false
            for i in self.items.indices {
                guard self.items[i].isAnimating, let target = self.items[i].targetPosition else { continue }

                let dx = target.x - self.items[i].position.x
                let dy = target.y - self.items[i].position.y
                let dist = sqrt(dx * dx + dy * dy)

                if dist < 1 {
                    self.items[i].position = target
                    self.items[i].targetPosition = nil
                    self.items[i].isAnimating = false
                    Task { try? await self.api.postItem(self.items[i]) }
                } else {
                    stillAnimating = true
                    self.items[i].position.x += dx * 0.12
                    self.items[i].position.y += dy * 0.12
                }
            }

            if !stillAnimating {
                timer.invalidate()
                self.animationTimer = nil
            }
        }
    }
}
