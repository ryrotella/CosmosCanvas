import SwiftUI

/// Styled AI output card — shows overview data (themes, insights, suggestions).
/// Ported from teammate's OutputCard, wired to Overview model instead of hardcoded content.
struct OutputCardView: View {
    let overview: Overview
    let onSuggestionTap: (String) -> Void

    private let cardWidth: CGFloat = 260
    private let cornerRadius: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            VStack(alignment: .leading, spacing: 6) {
                // First theme as category tag
                if let firstTheme = overview.themes.first {
                    Text(firstTheme)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .textCase(.uppercase)
                        .tracking(1.2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(.white.opacity(0.2))
                        )
                }

                Text("Here's what I see in your research")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider()
                .overlay(.white.opacity(0.15))
                .padding(.horizontal, 16)

            // Body
            VStack(alignment: .leading, spacing: 14) {
                // Themes (beyond the first, shown as pills)
                if overview.themes.count > 1 {
                    OutputSectionView(
                        heading: "Themes",
                        items: Array(overview.themes.dropFirst())
                    )
                }

                // Insights
                if !overview.insights.isEmpty {
                    OutputSectionView(
                        heading: "Insights",
                        items: overview.insights
                    )
                }

                // Suggestions (tappable)
                if !overview.suggestions.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Suggestions")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                            .textCase(.uppercase)
                            .tracking(0.8)

                        ForEach(overview.suggestions, id: \.self) { suggestion in
                            Button {
                                onSuggestionTap(suggestion)
                            } label: {
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.5))
                                        .padding(.top, 3)
                                    Text(suggestion)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white.opacity(0.9))
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
        .frame(width: cardWidth)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.terracotta.opacity(0.85))
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.15), .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.3), .white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .shadow(color: Color.terracotta.opacity(0.35), radius: 16, y: 8)
        .transition(
            .scale(scale: 0.9)
            .combined(with: .opacity)
        )
    }
}

/// Section helper for OutputCardView — heading + bulleted items
struct OutputSectionView: View {
    let heading: String
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .textCase(.uppercase)
                .tracking(0.8)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 6) {
                    Circle()
                        .fill(.white.opacity(0.5))
                        .frame(width: 4, height: 4)
                        .padding(.top, 5)

                    Text(item)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
    }
}
