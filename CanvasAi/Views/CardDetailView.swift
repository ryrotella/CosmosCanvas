import SwiftUI

/// Expanded card detail modal — shows tags, intelligence, agent notes, connections, inline AI prompt
struct CardDetailView: View {
    let itemId: String
    let connections: [Connection]
    let items: [CanvasItem]
    let onPrompt: (String, String) async -> Void  // (nodeId, question)
    let onUpdateContent: (String, String) -> Void  // (nodeId, newContent)
    let onDelete: (String) -> Void               // (nodeId)
    let onDismiss: () -> Void

    /// Live item from the items array (updates as AI adds tags/notes)
    private var item: CanvasItem? {
        items.first(where: { $0.id == itemId })
    }

    @State private var promptText = ""
    @State private var isLoading = false
    @State private var isEditing = false
    @State private var editText = ""
    @FocusState private var isPromptFocused: Bool
    @FocusState private var isEditFocused: Bool

    var body: some View {
        if let item {
            cardContent(item: item)
        }
    }

    @ViewBuilder
    func cardContent(item: CanvasItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Top bar: group badge + action buttons
                HStack {
                    if let group = item.group {
                        Text(group.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color.groupColor(for: group.label))
                            .clipShape(Capsule())
                    }
                    Spacer()

                    // Edit button (text cards only)
                    if item.type == .text && !isEditing {
                        Button {
                            editText = item.content
                            isEditing = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                isEditFocused = true
                            }
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.terracotta.opacity(0.7))
                                .frame(width: 28, height: 28)
                                .background(Color.terracotta.opacity(0.08))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        onDelete(item.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.red.opacity(0.6))
                            .frame(width: 28, height: 28)
                            .background(Color.red.opacity(0.06))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.06))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // Content area — editable for text cards
                if isEditing {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Edit your note...", text: $editText, axis: .vertical)
                            .textFieldStyle(.plain)
                            .font(.system(size: 16, design: .serif))
                            .foregroundStyle(.primary)
                            .lineLimit(2...20)
                            .focused($isEditFocused)
                            .padding(12)
                            .background(Color.primary.opacity(0.03))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(Color.terracotta.opacity(0.3), lineWidth: 1)
                            )

                        HStack(spacing: 8) {
                            Button("Save") {
                                let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty {
                                    onUpdateContent(item.id, trimmed)
                                }
                                isEditing = false
                                isEditFocused = false
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.terracotta)
                            .controlSize(.small)

                            Button("Cancel") {
                                isEditing = false
                                isEditFocused = false
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                } else {
                    // Show full content (not truncated)
                    Text(item.content)
                        .font(.system(size: 18, design: .serif))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }

                // Tags
                if !item.tags.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(item.tags, id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 11))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.terracotta.opacity(0.12))
                                .foregroundStyle(Color.terracotta)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Color.terracotta.opacity(0.25), lineWidth: 1))
                        }
                    }
                }

                // Intelligence section
                if let intel = item.itemIntelligence {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Intelligence")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)

                        if let theme = intel.primaryTheme {
                            intelRow(label: "Theme", value: theme)
                        }
                        if let entities = intel.extractedEntities, !entities.isEmpty {
                            intelRow(label: "Entities", value: entities.joined(separator: ", "))
                        }
                        if let needs = intel.implicitUserNeeds, !needs.isEmpty {
                            intelRow(label: "Needs", value: needs.joined(separator: ", "))
                        }
                        if let sentiment = intel.sentiment {
                            intelRow(label: "Sentiment", value: sentiment)
                        }
                        if let factors = intel.decisionFactors, !factors.isEmpty {
                            intelRow(label: "Factors", value: factors.joined(separator: ", "))
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // Agent note
                if let note = item.agentNote {
                    HStack(alignment: .top, spacing: 0) {
                        Rectangle()
                            .fill(Color.terracotta.opacity(0.5))
                            .frame(width: 3)
                        Text(note)
                            .font(.system(size: 13))
                            .italic()
                            .foregroundStyle(.secondary)
                            .padding(.leading, 10)
                            .padding(.vertical, 6)
                    }
                    .background(Color.primary.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                // Connections
                let relatedConnections = connections.filter { $0.fromId == item.id || $0.toId == item.id }
                if !relatedConnections.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Connections")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)

                        ForEach(relatedConnections) { conn in
                            let otherId = conn.fromId == item.id ? conn.toId : conn.fromId
                            let otherItem = items.first(where: { $0.id == otherId })
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color.terracotta.opacity(0.4))
                                    .frame(width: 6, height: 6)
                                Text(conn.label)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color.terracotta)
                                if let other = otherItem {
                                    Text("- \(String(other.content.prefix(30)))")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }

                // Inline prompt
                Divider()
                HStack(spacing: 8) {
                    TextField("Ask about this card...", text: $promptText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .focused($isPromptFocused)
                        .onSubmit { submitPrompt() }

                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Button(action: submitPrompt) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(promptText.isEmpty ? AnyShapeStyle(.secondary.opacity(0.4)) : AnyShapeStyle(Color.terracotta))
                        }
                        .buttonStyle(.plain)
                        .disabled(promptText.isEmpty)
                    }
                }
                .padding(.vertical, 4)
            }
            .padding(24)
        }
        .frame(maxWidth: 400, maxHeight: 520)
        .glassMorphism(
            cornerRadius: 20,
            tint: .white,
            tintOpacity: 0.15,
            borderOpacity: 0.5,
            shadowRadius: 24,
            shadowY: 12
        )
        .transition(.scale(scale: 0.9).combined(with: .opacity))
        // No auto-focus on prompt — let user click it when ready
    }

    // MARK: - Helpers

    @ViewBuilder
    func intelRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.terracotta.opacity(0.8))
                .frame(width: 70, alignment: .trailing)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.8))
        }
    }

    private func submitPrompt() {
        let text = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isLoading = true
        promptText = ""
        Task {
            await onPrompt(itemId, text)
            isLoading = false
        }
    }
}
