import SwiftUI

/// Empty state glass card — frosted glassmorphism matching original canvasAi_hack .glassEffect()
struct GlassCardView: View {
    private let cardWidth: CGFloat = 340
    private let cardHeight: CGFloat = 400
    private let cornerRadius: CGFloat = 20

    @State private var shimmer = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Color.terracotta.opacity(0.85))

            Text("CanvasAi")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.terracotta)

            Text("Drop an image to begin")
                .font(.system(size: 13))
                .foregroundStyle(Color.terracotta.opacity(0.6))
        }
        .frame(width: cardWidth, height: cardHeight)
        // Glass layers — simulates .glassEffect() for macOS 14+
        .background(
            ZStack {
                // Blurred material base
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)

                // Warm terracotta tint (low opacity to show through)
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.terracotta.opacity(0.08))

                // Inner light wash for glass depth
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [
                                .white.opacity(0.25),
                                .white.opacity(0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Animated shimmer highlight
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                .white.opacity(0.12),
                                .clear
                            ],
                            startPoint: shimmer ? .topLeading : .bottomTrailing,
                            endPoint: shimmer ? .bottomTrailing : .topLeading
                        )
                    )
            }
        )
        // Glass border — subtle gradient edge
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.4),
                            .white.opacity(0.1),
                            Color.terracotta.opacity(0.15)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        // Soft warm shadow
        .shadow(color: Color.terracotta.opacity(0.15), radius: 24, y: 10)
        .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
        .transition(.scale.combined(with: .opacity))
        .accessibilityIdentifier("emptyStateCard")
        .onAppear {
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                shimmer = true
            }
        }
    }
}
