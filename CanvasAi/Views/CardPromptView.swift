import SwiftUI

/// Per-card inline prompt input — port of CardPrompt.jsx
struct CardPromptView: View {
    let nodeId: String
    let position: CGPoint
    let canvasCenter: CGPoint
    let scale: CGFloat
    let offset: CGSize
    let onSubmit: (String, String) async -> Void
    let onDismiss: () -> Void

    @State private var value = ""
    @State private var loading = false
    @FocusState private var isFocused: Bool

    // Convert canvas position to screen position
    var screenX: CGFloat {
        (position.x * scale) + canvasCenter.x + offset.width
    }
    var screenY: CGFloat {
        (position.y * scale) + canvasCenter.y + offset.height + 8
    }

    var body: some View {
        HStack(spacing: 6) {
            if loading {
                ProgressView()
                    .controlSize(.small)
            }

            TextField(loading ? "Thinking..." : "Ask about this item...", text: $value)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .disabled(loading)
                .focused($isFocused)
                .onSubmit {
                    submitPrompt()
                }
                .onExitCommand {
                    onDismiss()
                }

            Text(loading ? "..." : "Enter")
                .font(.system(size: 10))
                .foregroundColor(.secondary.opacity(0.5))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassMorphism(
            cornerRadius: 12,
            tint: .white,
            tintOpacity: 0.3,
            borderOpacity: 0.25,
            shadowRadius: 12,
            shadowY: 4
        )
        .frame(minWidth: 240)
        .position(x: screenX, y: screenY)
        .onAppear {
            isFocused = true
        }
    }

    private func submitPrompt() {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !loading else { return }
        loading = true
        Task {
            await onSubmit(nodeId, trimmed)
            loading = false
            value = ""
            onDismiss()
        }
    }
}
