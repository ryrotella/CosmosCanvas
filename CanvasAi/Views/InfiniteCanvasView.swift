import SwiftUI
import Combine
import UniformTypeIdentifiers

/// Infinite pannable/zoomable canvas — port of InfiniteCanvas.jsx (1,268 lines)
struct InfiniteCanvasView: View {
    @Bindable var viewModel: CanvasViewModel

    // Camera
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    // Interaction
    @State private var spaceHeld = false
    @State private var draggingItemId: String?
    @State private var dragItemOffset: CGSize = .zero
    @State private var selectedItemId: String?
    @State private var showOnboarding = true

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
            // Zoom gesture (simultaneous, no conflict with drag)
            .simultaneousGesture(zoomGesture)
            // Canvas pan gesture (when space held or no card targeted)
            .gesture(canvasPanGesture)
            // Double-click to add note
            .onTapGesture(count: 2) { location in
                let canvasPos = screenToCanvas(screenPoint: location, center: center)
                // Create inline text input at this position
                viewModel.addNode(type: .text, content: "New note", position: canvasPos)
            }
            // Keyboard handling
            .onKeyPress(.space, phases: .down) { _ in
                spaceHeld = true
                return .handled
            }
            .onKeyPress(.space, phases: .up) { _ in
                spaceHeld = false
                return .handled
            }
            .onKeyPress(.escape) {
                selectedItemId = nil
                viewModel.activeCardPrompt = nil
                return .handled
            }
            .onKeyPress(.delete) {
                if let id = selectedItemId {
                    viewModel.deleteNode(id: id)
                    selectedItemId = nil
                    return .handled
                }
                return .ignored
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
            .focusable()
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
            .onReceive(NotificationCenter.default.publisher(for: .canvasSearch)) { _ in
                // Prompt bar now handled by AnimatedPromptBarView in ContentView
            }
        }
    }

    // MARK: - Canvas Content (transformed layer)

    @ViewBuilder
    func canvasContent(center: CGPoint, geo: GeometryProxy) -> some View {
        ZStack {
            // Connection lines
            ConnectionLinesView(
                connections: viewModel.connections,
                items: viewModel.items,
                centerOffset: center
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

                DataCardView(
                    item: item,
                    isSelected: selectedItemId == item.id,
                    tilt: tilt
                )
                .position(cardCenter)
                .gesture(cardDragGesture(for: item, center: center))
                .onTapGesture {
                    selectedItemId = item.id
                    let height: CGFloat = item.type == .image ? 300 : 60
                    viewModel.activeCardPrompt = CanvasViewModel.CardPromptState(
                        nodeId: item.id,
                        position: CGPoint(x: item.position.x, y: item.position.y + height + 10)
                    )
                }
                .zIndex(selectedItemId == item.id ? 5 : 1)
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
                    .foregroundColor(.secondary.opacity(0.7))
                    .monospacedDigit()
                    .padding(.trailing, 24)
                    .padding(.bottom, 24)
            }
        }
        .allowsHitTesting(false)

        // Hint bar (bottom-left)
        VStack {
            Spacer()
            HStack {
                Text("Space+drag to pan \u{00B7} Scroll to zoom \u{00B7} Double-click to add note \u{00B7} Click card to ask \u{00B7} Click circle to prompt")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary.opacity(0.5))
                    .padding(.leading, 24)
                    .padding(.bottom, 24)
                Spacer()
            }
        }
        .allowsHitTesting(false)

        // Onboarding
        if viewModel.items.isEmpty && showOnboarding {
            OnboardingView(onDismiss: { showOnboarding = false })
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

                // Convert drag translation to canvas coordinates (accounting for zoom)
                let dx = value.translation.width / scale
                let dy = value.translation.height / scale

                // Update position
                let originalPos = item.position
                viewModel.updateNodePosition(
                    id: item.id,
                    position: CGPoint(
                        x: originalPos.x + dx,
                        y: originalPos.y + dy
                    )
                )
            }
            .onEnded { _ in
                if draggingItemId == item.id {
                    viewModel.syncNodePosition(id: item.id)
                    draggingItemId = nil
                    dragItemOffset = .zero
                }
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

    // MARK: - Paste Handler

    func handlePaste() {
        if let result = PasteboardService.readPasteboard() {
            viewModel.addNode(type: result.type, content: result.content)
        }
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("Start collecting your research")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.primary)

            VStack(alignment: .leading, spacing: 12) {
                instructionRow(key: "Paste", text: "links, images, or text to create cards")
                instructionRow(key: "Drop", text: "files onto the canvas")
                instructionRow(key: "Double-click", text: "anywhere to add a note")
                instructionRow(key: "Click", text: "any card to ask about it")
                instructionRow(key: "\u{2318}K", text: "to search or ask Claude")
            }

            Text("Cards will orbit the AI hub. Claude will organize and synthesize as you go.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)

            Button("Got it") {
                onDismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(.terracotta)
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
                .foregroundColor(.terracotta)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
    }
}
