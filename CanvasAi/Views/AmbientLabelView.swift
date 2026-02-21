import SwiftUI

/// Claude's visible reasoning — port of AmbientLabel.jsx
/// Typewriter effect with auto-hide after 6 seconds
struct AmbientLabelView: View {
    let text: String

    @State private var revealedCount: Int = 0
    @State private var visible: Bool = false
    @State private var currentText: String = ""
    @State private var typewriterTimer: Timer?
    @State private var hideTimer: Timer?

    var body: some View {
        Group {
            if visible && !currentText.isEmpty {
                HStack(spacing: 0) {
                    Text(String(currentText.prefix(revealedCount)))
                        .foregroundStyle(.primary.opacity(0.85))
                    Text(String(currentText.dropFirst(revealedCount)))
                        .foregroundStyle(.primary.opacity(0.3))
                }
                .font(.system(size: 14))
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.3), .white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                    }
                )
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.5), value: visible)
        .onChange(of: text) { _, newValue in
            guard !newValue.isEmpty, newValue != currentText else { return }
            startTypewriter(newValue)
        }
    }

    private func startTypewriter(_ newText: String) {
        // Cancel previous timers
        typewriterTimer?.invalidate()
        hideTimer?.invalidate()

        currentText = newText
        revealedCount = 0
        visible = true

        // Typewriter reveal at 25ms per character
        let totalChars = newText.count
        typewriterTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { timer in
            DispatchQueue.main.async {
                revealedCount += 1
                if revealedCount >= totalChars {
                    timer.invalidate()
                }
            }
        }

        // Auto-hide after 6 seconds
        hideTimer = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: false) { _ in
            DispatchQueue.main.async {
                visible = false
            }
        }
    }
}
