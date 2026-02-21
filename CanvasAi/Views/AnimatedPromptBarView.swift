import SwiftUI
import AppKit

/// Floating prompt circle that follows the mouse, then rolls open into a text input bar.
/// Ported from teammate's AnimatedPromptBar, adapted for CanvasViewModel API integration.
struct AnimatedPromptBarView: View {
    let onSubmit: (String) -> Void
    @Binding var isExpanded: Bool

    @State private var phase: PromptPhase = .circle
    @State private var mousePos: CGPoint = .zero
    @State private var rollOffset: CGFloat = 0
    @State private var rollRotation: Double = 0
    @State private var barWidth: CGFloat = 44
    @State private var promptText: String = ""
    @FocusState private var isFocused: Bool
    @State private var mouseMonitor: Any?
    @State private var lastScreenCx: CGFloat = 700
    @State private var lastAnchorY: CGFloat = 850

    private let circleSize: CGFloat = 44
    private let expandedWidth: CGFloat = 400

    enum PromptPhase {
        case circle, rolling, expanding, expanded
    }

    var body: some View {
        GeometryReader { geo in
            let screenCx = geo.size.width / 2
            let anchorY = geo.size.height - 50

            let posX: CGFloat = phase == .circle ? mousePos.x : screenCx + rollOffset
            let posY: CGFloat = phase == .circle ? mousePos.y : anchorY

            ZStack {
                // Dim backdrop when expanded — tappable to dismiss
                if phase == .expanded || phase == .expanding {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .onTapGesture {
                            collapseAnimation(screenCx: screenCx, anchorY: anchorY)
                        }
                }

                // The prompt circle / bar
                promptBarContent(screenCx: screenCx, anchorY: anchorY)
                    .frame(width: barWidth, height: circleSize)
                    .background(GlassCapsuleBackground())
                    .clipShape(Capsule())
                    .shadow(color: Color.terracotta.opacity(0.3), radius: 12, y: 4)
                    .rotationEffect(.degrees(rollRotation))
                    .position(x: posX, y: posY)
                    .animation(phase == .circle ? .smooth(duration: 0.15) : nil, value: mousePos)
            }
            .onChange(of: geo.size) { _, newSize in
                lastScreenCx = newSize.width / 2
                lastAnchorY = newSize.height - 50
            }
        }
        .allowsHitTesting(phase != .circle)
        // Small always-tappable circle overlay when in circle phase
        .overlay {
            if phase == .circle {
                GeometryReader { geo in
                    GlassCircleIndicator()
                        .frame(width: circleSize, height: circleSize)
                        .contentShape(Circle())
                        .accessibilityIdentifier("promptCircle")
                        .onTapGesture {
                            expandAnimation(
                                screenCx: geo.size.width / 2,
                                anchorY: geo.size.height - 50
                            )
                        }
                        .position(x: mousePos.x, y: mousePos.y)
                        .animation(.smooth(duration: 0.15), value: mousePos)
                }
                .allowsHitTesting(true) // Only the circle itself is hit-testable
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .canvasSearch)) { _ in
            guard phase == .circle else { return }
            expandAnimation(screenCx: lastScreenCx, anchorY: lastAnchorY)
        }
        .onAppear {
            startMouseTracking()
        }
        .onDisappear {
            stopMouseTracking()
        }
    }

    // MARK: - Extracted Sub-views

    @ViewBuilder
    private func promptBarContent(screenCx: CGFloat, anchorY: CGFloat) -> some View {
        HStack(spacing: 0) {
            if phase == .expanded {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))

                    TextField("Ask CanvasAi anything…", text: $promptText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .focused($isFocused)
                        .accessibilityIdentifier("promptTextField")
                        .onSubmit {
                            submitPrompt(screenCx: screenCx, anchorY: anchorY)
                        }

                    Button {
                        submitPrompt(screenCx: screenCx, anchorY: anchorY)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("promptSubmitButton")
                }
                .padding(.horizontal, 16)
                .transition(.opacity.animation(.easeIn(duration: 0.2)))
            }
        }
    }

    // MARK: - Mouse Tracking via NSEvent (doesn't interfere with canvas hit testing)

    private func startMouseTracking() {
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
            guard phase == .circle else { return event }
            if let window = event.window, let contentView = window.contentView {
                let windowPoint = event.locationInWindow
                let flippedY = contentView.frame.height - windowPoint.y
                mousePos = CGPoint(x: windowPoint.x, y: flippedY)
            }
            return event
        }
    }

    private func stopMouseTracking() {
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }

    // MARK: - Submit

    private func submitPrompt(screenCx: CGFloat, anchorY: CGFloat) {
        let trimmed = promptText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
        collapseAnimation(screenCx: screenCx, anchorY: anchorY)
    }

    // MARK: - Expand Animation (3-phase: snap → roll → expand)

    private func expandAnimation(screenCx: CGFloat, anchorY: CGFloat) {
        // Snap to bottom-left area
        withAnimation(.easeOut(duration: 0.25)) {
            mousePos = CGPoint(x: screenCx - 160, y: anchorY)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            isExpanded = true
            phase = .rolling

            // Roll to center
            withAnimation(.easeIn(duration: 0.45)) {
                rollOffset = 160
                rollRotation = 360
            }

            // Stop rolling, expand width
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                phase = .expanding
                rollRotation = 0
                withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                    rollOffset = 0
                    barWidth = expandedWidth
                }
            }

            // Show text field
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                phase = .expanded
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    isFocused = true
                }
            }
        }
    }

    // MARK: - Collapse Animation

    private func collapseAnimation(screenCx: CGFloat, anchorY: CGFloat) {
        isFocused = false
        promptText = ""

        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            barWidth = circleSize
            phase = .circle
            isExpanded = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            rollOffset = 0
            rollRotation = 0
            mousePos = CGPoint(x: screenCx, y: anchorY)
        }
    }
}

// MARK: - Glass Capsule Background (extracted for type-checker)

private struct GlassCapsuleBackground: View {
    var body: some View {
        ZStack {
            Capsule().fill(.ultraThinMaterial)
            Capsule().fill(Color.terracotta.opacity(0.85))
            Capsule().fill(
                LinearGradient(
                    colors: [.white.opacity(0.2), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1)
        }
    }
}

// MARK: - Glass Circle Indicator (extracted for type-checker)

private struct GlassCircleIndicator: View {
    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().fill(Color.terracotta.opacity(0.85))
            Circle().fill(
                LinearGradient(
                    colors: [.white.opacity(0.25), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1)
        }
        .shadow(color: Color.terracotta.opacity(0.3), radius: 12, y: 4)
    }
}
