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
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.08), radius: shadowRadius, y: shadowY)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(tint.opacity(tintOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(borderOpacity),
                                .white.opacity(borderOpacity * 0.3)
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
