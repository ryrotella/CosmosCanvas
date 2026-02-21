import SwiftUI

/// Undo rearrangement toast — bottom overlay with dismiss timer
struct UndoToastView: View {
    let reason: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text(reason)
                .font(.system(size: 13))
                .foregroundStyle(.primary.opacity(0.8))

            Button {
                onUndo()
            } label: {
                Text("Undo")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.terracotta)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color.terracotta.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.terracotta.opacity(0.3)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .glassMorphism(
            cornerRadius: 12,
            tint: .white,
            tintOpacity: 0.2,
            borderOpacity: 0.3,
            shadowRadius: 12,
            shadowY: 4
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
