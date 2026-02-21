import SwiftUI
import Combine
import UniformTypeIdentifiers

/// Infinite pannable/zoomable canvas — port of InfiniteCanvas.jsx (1,268 lines)
struct InfiniteCanvasView: View {
    @Bindable var viewModel: CanvasViewModel
    var promptExpanded: Bool = false

    // Camera
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    // Interaction
    @State private var spaceHeld = false
    @State private var draggingItemId: String?
    @State private var dragStartPositions: [String: CGPoint] = [:]
    @State private var selectedItemId: String?
    @State private var showOnboarding = true
    @State private var editingItemId: String?
    @State private var editingText: String = ""
    @FocusState private var editingFocused: Bool
    @State private var scrollMonitor: Any?

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)

            ZStack {
                // Layer 1: Background (handled by parent ContentView)

                // Layer 2: Canvas content (transformed by pan/zoom)
                canvasContent(center: center, geo: geo)

                // Layer 3: Fixed UI overlays
                fixedOverlays(geo: geo)
            }
            .contentShape(Rectangle())
            .accessibilityIdentifier("canvasView")
            // Zoom gesture (simultaneous, no conflict with drag)
            .simultaneousGesture(zoomGesture)
            // Canvas pan gesture (only when space held — simultaneous so it doesn't block card drags)
            .simultaneousGesture(canvasPanGesture)
            // Double-click to add note (inline editable)
            .onTapGesture(count: 2) { location in
                let canvasPos = screenToCanvas(screenPoint: location, center: center)
                let id = viewModel.addNode(type: .text, content: "", position: canvasPos)
                editingItemId = id
                editingText = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    editingFocused = true
                }
            }
            // Paste
            .onPasteCommand(of: [.png, .tiff, .url, .plainText]) { _ in
                handlePaste()
            }
            // Drop
            .onDrop(of: [.image, .url, .plainText], isTargeted: nil) { providers, location in
                let canvasPos = screenToCanvas(screenPoint: location, center: center)
                Task {
                    let results = await PasteboardService.processDropProviders(providers)
                    for result in results {
                        await MainActor.run {
                            viewModel.addNode(type: result.type, content: result.content, position: canvasPos)
                        }
                    }
                }
                return true
            }
            // Only grab keyboard focus when no overlay is active
            .focusable(!hasActiveOverlay)
            .onKeyPress(.space, phases: .down) { _ in
                guard !hasActiveOverlay else { return .ignored }
                spaceHeld = true
                return .handled
            }
            .onKeyPress(.space, phases: .up) { _ in
                guard !hasActiveOverlay else { return .ignored }
                spaceHeld = false
                return .handled
            }
            .onKeyPress(.escape) {
                if viewModel.detailItem != nil {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        viewModel.detailItem = nil
                    }
                    return .handled
                }
                if selectedItemId != nil {
                    selectedItemId = nil
                    return .handled
                }
                return .ignored
            }
            .onKeyPress(.return) {
                guard !hasActiveOverlay else { return .ignored }
                if let id = selectedItemId,
                   let item = viewModel.items.first(where: { $0.id == id }) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        viewModel.detailItem = item
                    }
                    return .handled
                }
                return .ignored
            }
            .onKeyPress(.delete) {
                guard !hasActiveOverlay else { return .ignored }
                if let id = selectedItemId {
                    viewModel.deleteNode(id: id)
                    selectedItemId = nil
                    return .handled
                }
                return .ignored
            }
            .onReceive(NotificationCenter.default.publisher(for: .canvasZoomIn)) { _ in
                scale = min(5.0, scale * 1.25)
                lastScale = scale
            }
            .onReceive(NotificationCenter.default.publisher(for: .canvasZoomOut)) { _ in
                scale = max(0.1, scale / 1.25)
                lastScale = scale
            }
            .onReceive(NotificationCenter.default.publisher(for: .canvasZoomReset)) { _ in
                scale = 1.0
                lastScale = 1.0
                offset = .zero
                lastOffset = .zero
            }
            // Cmd+K handled by AnimatedPromptBarView via .canvasSearch notification
            .onAppear { startScrollMonitor() }
            .onDisappear { stopScrollMonitor() }
        }
    }

    /// True when any overlay (detail view, prompt bar) is active and should receive keyboard input
    private var hasActiveOverlay: Bool {
        viewModel.detailItem != nil || promptExpanded
    }

    // MARK: - Canvas Content (transformed layer)

    @ViewBuilder
    func canvasContent(center: CGPoint, geo: GeometryProxy) -> some View {
        ZStack {
            // Connection lines
            ConnectionLinesView(
                connections: viewModel.connections,
                items: viewModel.items,
                centerOffset: center,
                selectedItemId: selectedItemId
            )
            .frame(width: geo.size.width, height: geo.size.height)

            // Central AI Node at origin
            CentralAINodeView(
                overview: viewModel.overview,
                onPrompt: { text in
                    Task {
                        do { try await viewModel.api.infer(input: text) }
                        catch { print("[api] Central node infer error: \(error.localizedDescription)") }
                    }
                }
            )
            .position(x: center.x, y: center.y)
            .zIndex(10)

            // Data cards
            ForEach(viewModel.items) { item in
                let tilt = computeTilt(item: item)
                let cardCenter = CGPoint(
                    x: center.x + item.position.x,
                    y: center.y + item.position.y
                )

                let isSelected = selectedItemId == item.id
                let hasSelection = selectedItemId != nil
                let isEditing = editingItemId == item.id

                if isEditing {
                    // Inline editing TextField for new/editing notes
                    InlineNoteEditor(
                        text: $editingText,
                        isFocused: $editingFocused,
                        onCommit: {
                            commitEditing()
                        },
                        onCancel: {
                            cancelEditing()
                        }
                    )
                    .position(cardCenter)
                    .zIndex(100)
                } else {
                    DataCardView(
                        item: item,
                        isSelected: isSelected,
                        tilt: tilt
                    )
                    .scaleEffect(isSelected ? 1.1 : (hasSelection ? 0.95 : 1.0))
                    .opacity(isSelected ? 1.0 : (hasSelection ? 0.6 : 1.0))
                    .shadow(color: isSelected ? .black.opacity(0.2) : .clear, radius: 16, y: 8)
                    .animation(.spring(response: 0.35), value: selectedItemId)
                    .position(cardCenter)
                    .gesture(cardDragGesture(for: item, center: center))
                    .onTapGesture(count: 2) {
                        if item.type == .text {
                            // Double-tap text card → inline edit
                            editingItemId = item.id
                            editingText = item.content
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                editingFocused = true
                            }
                        } else {
                            // Double-tap non-text card → open detail
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                selectedItemId = item.id
                                viewModel.detailItem = item
                            }
                        }
                    }
                    .onTapGesture(count: 1) {
                        // Single-click → select only (no detail modal)
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            selectedItemId = item.id
                        }
                    }
                    .zIndex(isSelected ? 5 : 1)
                }
            }
        }
        .scaleEffect(scale)
        .offset(offset)
    }

    // MARK: - Fixed Overlays

    @ViewBuilder
    func fixedOverlays(geo: GeometryProxy) -> some View {
        // Zoom indicator (bottom-right)
        VStack {
            Spacer()
            HStack {
                Spacer()
                Text("\(Int(scale * 100))%")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary.opacity(0.7))
                    .monospacedDigit()
                    .accessibilityIdentifier("zoomIndicator")
                    .padding(.trailing, 24)
                    .padding(.bottom, 24)
            }
        }
        .allowsHitTesting(false)

        // Connection status indicator (top-right)
        VStack {
            HStack {
                Spacer()
                ConnectionStatusView(isConnected: viewModel.ws.isConnected)
                    .padding(.trailing, 24)
                    .padding(.top, 16)
            }
            Spacer()
        }

        // Hint bar (bottom-left)
        VStack {
            Spacer()
            HStack {
                Text("Scroll to pan \u{00B7} Pinch to zoom \u{00B7} Double-click to add note \u{00B7} Click to select, double-click to inspect \u{00B7} \u{2318}K to prompt")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .padding(.leading, 24)
                    .padding(.bottom, 24)
                Spacer()
            }
        }
        .allowsHitTesting(false)

        // Onboarding
        if viewModel.items.isEmpty && showOnboarding {
            OnboardingView(onDismiss: { showOnboarding = false })
                .accessibilityIdentifier("onboardingView")
        }
    }

    // MARK: - Gestures

    var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = max(0.1, min(5.0, lastScale * value.magnification))
            }
            .onEnded { _ in
                lastScale = scale
            }
    }

    var canvasPanGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard spaceHeld else { return }
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                if spaceHeld {
                    lastOffset = offset
                }
            }
    }

    func cardDragGesture(for item: CanvasItem, center: CGPoint) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard !spaceHeld else { return }
                draggingItemId = item.id
                selectedItemId = item.id

                // Capture position at drag start (fixed anchor)
                if dragStartPositions[item.id] == nil {
                    dragStartPositions[item.id] = item.position
                }

                guard let startPos = dragStartPositions[item.id] else { return }

                // Apply cumulative translation from the fixed anchor, scaled for zoom
                let dx = value.translation.width / scale
                let dy = value.translation.height / scale

                viewModel.updateNodePosition(
                    id: item.id,
                    position: CGPoint(
                        x: startPos.x + dx,
                        y: startPos.y + dy
                    )
                )
            }
            .onEnded { _ in
                if draggingItemId == item.id {
                    viewModel.syncNodePosition(id: item.id)
                    draggingItemId = nil
                    dragStartPositions.removeValue(forKey: item.id)
                }
            }
    }

    // MARK: - Scroll-to-Pan (trackpad two-finger scroll)

    func startScrollMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [self] event in
            guard !hasActiveOverlay else { return event }

            // Pinch-to-zoom (magnification events have phase)
            if event.phase.contains(.changed) && event.momentumPhase == [] {
                let panX = event.scrollingDeltaX
                let panY = event.scrollingDeltaY

                offset = CGSize(
                    width: lastOffset.width + panX,
                    height: lastOffset.height + panY
                )
                lastOffset = offset
            }

            // Momentum scrolling (trackpad inertia)
            if event.momentumPhase.contains(.changed) {
                offset = CGSize(
                    width: lastOffset.width + event.scrollingDeltaX,
                    height: lastOffset.height + event.scrollingDeltaY
                )
                lastOffset = offset
            }

            return event
        }
    }

    func stopScrollMonitor() {
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
            scrollMonitor = nil
        }
    }

    // MARK: - Coordinate Conversion

    /// Screen point → canvas point — port of InfiniteCanvas.jsx:screenToCanvas (lines 190-200)
    func screenToCanvas(screenPoint: CGPoint, center: CGPoint) -> CGPoint {
        CGPoint(
            x: (screenPoint.x - center.x - offset.width) / scale,
            y: (screenPoint.y - center.y - offset.height) / scale
        )
    }

    // MARK: - 2.5D Tilt

    /// Compute tilt toward center — port of InfiniteCanvas.jsx:computeTilt (lines 13-25)
    func computeTilt(item: CanvasItem) -> (rotateX: Double, rotateY: Double) {
        guard item.type != .drawing else { return (0, 0) }
        let width: Double = item.type == .image ? 300 : 280
        let height: Double = item.type == .image ? 300 : 60
        let cx = item.position.x + width / 2
        let cy = item.position.y + height / 2
        let dist = sqrt(cx * cx + cy * cy)
        guard dist > 50 else { return (0, 0) }
        let maxTilt = 10.0
        let tiltFactor = min(dist / 800, 1) * maxTilt
        let angle = atan2(cy, cx)
        let rotateY = -Foundation.sin(angle) * tiltFactor
        let rotateX = Foundation.cos(angle) * tiltFactor * 0.6
        return (rotateX, rotateY)
    }

    // MARK: - Inline Editing

    func commitEditing() {
        guard let id = editingItemId else { return }
        let trimmed = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Delete empty note
            viewModel.deleteNode(id: id)
        } else {
            viewModel.updateNodeContent(id: id, content: trimmed)
        }
        editingItemId = nil
        editingText = ""
        editingFocused = false
    }

    func cancelEditing() {
        guard let id = editingItemId else { return }
        // If the note was just created with empty content, delete it
        if let item = viewModel.items.first(where: { $0.id == id }), item.content.isEmpty {
            viewModel.deleteNode(id: id)
        }
        editingItemId = nil
        editingText = ""
        editingFocused = false
    }

    // MARK: - Paste Handler

    func handlePaste() {
        if let result = PasteboardService.readPasteboard() {
            viewModel.addNode(type: result.type, content: result.content)
        }
    }
}

// MARK: - Inline Note Editor

struct InlineNoteEditor: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onCommit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        TextField("Type your note...", text: $text, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(.primary)
            .lineLimit(1...10)
            .focused(isFocused)
            .onSubmit {
                onCommit()
            }
            .onExitCommand {
                onCancel()
            }
            .padding(12)
            .frame(minWidth: 200, maxWidth: 300)
            .glassMorphism(
                cornerRadius: 12,
                tint: .white,
                tintOpacity: 0.55,
                borderOpacity: 0.0,
                shadowRadius: 8,
                shadowY: 4
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.terracotta, lineWidth: 2)
            )
    }
}

// MARK: - Connection Status View

struct ConnectionStatusView: View {
    let isConnected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isConnected ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(isConnected ? "Connected" : "Reconnecting...")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .animation(.easeInOut(duration: 0.3), value: isConnected)
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("Start collecting your research")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(alignment: .leading, spacing: 12) {
                instructionRow(key: "Paste", text: "links, images, or text to create cards")
                instructionRow(key: "Drop", text: "files onto the canvas")
                instructionRow(key: "Double-click", text: "anywhere to add a note")
                instructionRow(key: "Click", text: "to select a card, double-click to inspect")
                instructionRow(key: "Return", text: "to open detail for selected card")
                instructionRow(key: "\u{2318}K", text: "to ask Claude anything")
            }

            Text("Cards will orbit the AI hub. Claude will organize and synthesize as you go.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Button("Got it") {
                onDismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(.terracotta)
            .accessibilityIdentifier("gotItButton")
        }
        .padding(40)
        .frame(maxWidth: 440)
        .glassMorphism(
            cornerRadius: 20,
            tint: .white,
            tintOpacity: 0.3,
            borderOpacity: 0.3,
            shadowRadius: 20,
            shadowY: 10
        )
    }

    @ViewBuilder
    func instructionRow(key: String, text: String) -> some View {
        HStack(spacing: 8) {
            Text(key)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.terracotta.opacity(0.12))
                .foregroundStyle(Color.terracotta)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
        }
    }
}
