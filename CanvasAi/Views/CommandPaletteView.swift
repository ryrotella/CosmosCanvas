import SwiftUI

/// Expandable search bar — port of CommandPalette.jsx
struct CommandPaletteView: View {
    let onSubmit: (String) -> Void
    let onDismiss: () -> Void
    var loading: Bool = false

    @State private var value = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack {
            HStack {
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)

                    if loading {
                        ProgressView()
                            .controlSize(.mini)
                    }

                    TextField(loading ? "Thinking..." : "Search or ask anything...", text: $value)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .disabled(loading)
                        .focused($isFocused)
                        .onSubmit {
                            let trimmed = value.trimmingCharacters(in: .whitespaces)
                            if !trimmed.isEmpty && !loading {
                                onSubmit(trimmed)
                            }
                            onDismiss()
                        }
                        .onExitCommand {
                            onDismiss()
                        }

                    Text("Esc")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.4))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(width: 380)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.secondary.opacity(0.15)))
                .shadow(color: .black.opacity(0.15), radius: 16, y: 4)
                .padding(20)
            }
            Spacer()
        }
        .onAppear {
            isFocused = true
        }
    }
}
