import Foundation
import SwiftUI

@MainActor @Observable
class CanvasViewModel {
    // State
    var items: [CanvasItem] = []
    var connections: [Connection] = []
    var overview: Overview = .empty
    var ambientText: String = ""
    var undoSnapshot: UndoSnapshot?
    var activeCardPrompt: CardPromptState?
    var detailItem: CanvasItem?
    var searchOpen: Bool = false
    var sessionId: String = "demo-001"
    var screenCaptureEnabled: Bool = false

    // Services
    let api = APIService()
    let ws = WebSocketManager()
    let calendar = CalendarService()
    let screenCapture = ScreenCaptureService()
    let globalShortcut = GlobalShortcutService()

    private var inferDebounceTask: Task<Void, Never>?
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

    private var hasStarted = false

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        api.sessionId = sessionId
        ws.onMessage = { [weak self] message in
            self?.handleMessage(message)
        }
        ws.connect(sessionId: sessionId)
        calendar.requestAccessAndFetch(api: api)

        // Screen capture NOT started automatically — requires explicit opt-in via setScreenCapture(enabled:)

        // Global double-tap Option → screenshot to canvas
        globalShortcut.onCapture = { [weak self] in
            self?.captureScreenToCanvas()
        }
        globalShortcut.start()
    }

    func setScreenCapture(enabled: Bool) {
        screenCaptureEnabled = enabled
        if enabled {
            screenCapture.start(api: api)
        } else {
            screenCapture.stop()
        }
    }

    /// Capture full screen screenshot and add as image node to canvas
    func captureScreenToCanvas() {
        guard let dataURI = GlobalShortcutService.captureScreen() else { return }
        GlobalShortcutService.playCaptureConfirmation()
        addNode(type: .image, content: dataURI)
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
            // Restore persisted connections from backend, clean stale refs
            let ids = Set(items.map(\.id))
            if !sessionState.connections.isEmpty {
                connections = sessionState.connections.filter { ids.contains($0.fromId) && ids.contains($0.toId) }
            } else {
                connections = connections.filter { ids.contains($0.fromId) && ids.contains($0.toId) }
            }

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
            // Animate items to new positions using SwiftUI animation
            withAnimation(.easeInOut(duration: 0.5)) {
                for move in moves {
                    if let idx = items.firstIndex(where: { $0.id == move.itemId }) {
                        items[idx].position = CGPoint(x: move.x, y: move.y)
                    }
                }
            }
            // Batch sync final positions to backend after animation
            let movedIds = Set(moves.map(\.itemId))
            Task {
                try? await Task.sleep(for: .milliseconds(550))
                for item in items where movedIds.contains(item.id) {
                    try? await api.postItem(item)
                }
            }

        case .canvasOverview(let themes, let insights, let suggestions):
            overview = Overview(themes: themes, insights: insights, suggestions: suggestions)
            print("[vm] Overview updated: \(themes.count) themes, \(insights.count) insights, \(suggestions.count) suggestions")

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

    @discardableResult
    func addNode(type: CanvasItem.ItemType, content: String, position: CGPoint? = nil) -> String {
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

        // Only sync non-empty content to backend (empty = inline editing in progress)
        if !content.isEmpty {
            Task {
                do {
                    try await api.postItem(item)
                    try await api.analyzeItem(itemId: id, type: type.rawValue, content: content)
                } catch {
                    print("[api] addNode error: \(error.localizedDescription)")
                }
            }
            triggerInference(type: type, content: content, itemId: id)
        }

        // System sound feedback
        NSSound(named: "Pop")?.play()
        return id
    }

    func deleteNode(id: String) {
        items.removeAll { $0.id == id }
        connections.removeAll { $0.fromId == id || $0.toId == id }
        Task {
            do { try await api.deleteItem(id: id) }
            catch { print("[api] deleteNode error: \(error.localizedDescription)") }
        }
    }

    func updateNodeContent(id: String, content: String) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].content = content
        // Sync to backend and trigger analysis
        let item = items[idx]
        Task {
            do {
                try await api.postItem(item)
                try await api.analyzeItem(itemId: id, type: item.type.rawValue, content: content)
            } catch {
                print("[api] updateNodeContent error: \(error.localizedDescription)")
            }
        }
        triggerInference(type: item.type, content: content, itemId: id)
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
        withAnimation(.easeInOut(duration: 0.5)) {
            for saved in snapshot.positions {
                if let idx = items.firstIndex(where: { $0.id == saved.id }) {
                    items[idx].position = CGPoint(x: saved.x, y: saved.y)
                }
            }
        }
        let restoredIds = Set(snapshot.positions.map(\.id))
        undoSnapshot = nil
        Task {
            try? await Task.sleep(for: .milliseconds(550))
            for item in items where restoredIds.contains(item.id) {
                try? await api.postItem(item)
            }
        }
    }
}
