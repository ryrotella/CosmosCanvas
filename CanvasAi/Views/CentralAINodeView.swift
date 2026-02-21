import SwiftUI

/// Central AI hub node at canvas origin — port of CentralNode.jsx
struct CentralAINodeView: View {
    let overview: Overview
    let onPrompt: (String) -> Void
    @State private var promptValue = ""
    @State private var pulseAnimation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header with pulsing dot
            HStack(spacing: 10) {
                Circle()
                    .fill(Color.terracotta)
                    .frame(width: 10, height: 10)
                    .shadow(color: Color.terracotta.opacity(0.5), radius: 4)
                    .scaleEffect(pulseAnimation ? 1.1 : 0.9)
                    .animation(.easeInOut(duration: 3).repeatForever(autoreverses: true), value: pulseAnimation)

                Text("AI Overview")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.terracotta)
            }

            // Empty state
            if !overview.hasContent {
                Text("Start collecting your research")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            }

            // Themes as pills
            if !overview.themes.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(overview.themes, id: \.self) { theme in
                        Text(theme)
                            .font(.system(size: 11))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                            .background(Color.terracotta.opacity(0.12))
                            .foregroundStyle(Color.terracotta)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.terracotta.opacity(0.2), lineWidth: 1))
                    }
                }
            }

            // Insights
            if !overview.insights.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(overview.insights, id: \.self) { insight in
                        Text(insight)
                            .font(.system(size: 13))
                            .foregroundStyle(.primary.opacity(0.85))
                            .lineSpacing(2)
                            .padding(.bottom, 4)
                    }
                }
            }

            // Suggestions (clickable)
            if !overview.suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(overview.suggestions, id: \.self) { suggestion in
                        Button {
                            onPrompt(suggestion)
                        } label: {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.terracotta.opacity(0.6))
                                    .padding(.top, 2)
                                Text(suggestion)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.terracotta.opacity(0.8))
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 8)
                            .background(Color.terracotta.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Inline prompt
            TextField("Ask about your research...", text: $promptValue)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(8)
                .background(Color.terracotta.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.terracotta.opacity(0.2)))
                .onSubmit {
                    let trimmed = promptValue.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        onPrompt(trimmed)
                        promptValue = ""
                    }
                }
        }
        .padding(20)
        .frame(width: 320)
        .glassMorphism(
            cornerRadius: 20,
            tint: .white,
            tintOpacity: 0.85,
            borderOpacity: 0.4,
            shadowRadius: 16,
            shadowY: 8
        )
        .shadow(color: Color.terracotta.opacity(0.1), radius: 12, y: 6)
        .onAppear { pulseAnimation = true }
    }
}
