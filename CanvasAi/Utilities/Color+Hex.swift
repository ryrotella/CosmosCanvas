import SwiftUI

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6: // RGB
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// Design system colors — matched to original canvasAi_hack palette
extension Color {
    /// Warm cream background: rgb(245, 242, 236)
    static let canvasBackground = Color(hex: "F5F2EC")
    /// Coral/terra cotta accent: rgb(222, 115, 86)
    static let terracotta = Color(hex: "DE7356")
    /// Subtle card border
    static let cardBorder = Color(hex: "E8E4DE")

    /// Deterministic group color from a 6-color palette
    private static let groupPalette: [Color] = [
        Color(hex: "DE7356"), // terracotta
        Color(hex: "5B8DEF"), // blue
        Color(hex: "6BC77B"), // green
        Color(hex: "E8A838"), // amber
        Color(hex: "A86BDB"), // purple
        Color(hex: "E85B8D"), // pink
    ]

    static func groupColor(for label: String) -> Color {
        let hash = abs(label.hashValue)
        return groupPalette[hash % groupPalette.count]
    }
}

// MARK: - Glassmorphism modifier (macOS 14+ substitute for .glassEffect)

struct GlassMorphism: ViewModifier {
    var cornerRadius: CGFloat = 20
    var tint: Color = .white
    var tintOpacity: Double = 0.12
    var borderOpacity: Double = 0.25
    var shadowRadius: CGFloat = 16
    var shadowY: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    // Solid white base for readability
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Color.white.opacity(0.85))
                    // Frosted material on top for glass feel
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(.thinMaterial)
                    // Color tint
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(tint.opacity(tintOpacity))
                }
                .shadow(color: .black.opacity(0.12), radius: shadowRadius, y: shadowY)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.black.opacity(borderOpacity * 0.3),
                                Color.black.opacity(borderOpacity * 0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

extension View {
    /// Frosted glass effect — macOS 14+ alternative to `.glassEffect()`.
    func glassMorphism(
        cornerRadius: CGFloat = 20,
        tint: Color = .white,
        tintOpacity: Double = 0.12,
        borderOpacity: Double = 0.25,
        shadowRadius: CGFloat = 16,
        shadowY: CGFloat = 8
    ) -> some View {
        modifier(GlassMorphism(
            cornerRadius: cornerRadius,
            tint: tint,
            tintOpacity: tintOpacity,
            borderOpacity: borderOpacity,
            shadowRadius: shadowRadius,
            shadowY: shadowY
        ))
    }
}
