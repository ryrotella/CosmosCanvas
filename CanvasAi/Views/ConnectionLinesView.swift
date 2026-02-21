import SwiftUI

/// Relationship lines between connected items — port of RelationshipLine from InfiniteCanvas.jsx:857-1017
/// Uses SwiftUI Canvas for single-draw-call performance
struct ConnectionLinesView: View {
    let connections: [Connection]
    let items: [CanvasItem]
    let centerOffset: CGPoint // center of the canvas in screen coords

    var body: some View {
        Canvas { context, size in
            for conn in connections {
                guard let fromItem = items.first(where: { $0.id == conn.fromId }),
                      let toItem = items.first(where: { $0.id == conn.toId }) else { continue }

                // Card dimensions
                let fromWidth: CGFloat = fromItem.type == .image ? 300 : 280
                let fromHeight: CGFloat = fromItem.type == .image ? 300 : 60
                let toWidth: CGFloat = toItem.type == .image ? 300 : 280
                let toHeight: CGFloat = toItem.type == .image ? 300 : 60

                // Card centers in canvas space (relative to origin)
                let x1 = centerOffset.x + fromItem.position.x + fromWidth / 2
                let y1 = centerOffset.y + fromItem.position.y + fromHeight / 2
                let x2 = centerOffset.x + toItem.position.x + toWidth / 2
                let y2 = centerOffset.y + toItem.position.y + toHeight / 2

                // Bezier control points — port from InfiniteCanvas.jsx:877-885
                let dx = x2 - x1
                let dy = y2 - y1
                let dist = sqrt(dx * dx + dy * dy)
                let curvature = min(dist * 0.15, 60)
                let nx = -dy / max(dist, 1) * curvature
                let ny = dx / max(dist, 1) * curvature

                let cp1 = CGPoint(x: x1 + dx * 0.25 + nx, y: y1 + dy * 0.25 + ny)
                let cp2 = CGPoint(x: x1 + dx * 0.75 + nx, y: y1 + dy * 0.75 + ny)

                // Draw bezier curve
                var path = Path()
                path.move(to: CGPoint(x: x1, y: y1))
                path.addCurve(
                    to: CGPoint(x: x2, y: y2),
                    control1: cp1,
                    control2: cp2
                )

                let isStrong = conn.strength == .strong
                let lineColor = Color.terracotta
                context.stroke(
                    path,
                    with: .color(lineColor.opacity(isStrong ? 0.5 : 0.25)),
                    lineWidth: isStrong ? 1.5 : 1
                )

                // Label at bezier midpoint
                let labelX = 0.125 * x1 + 0.375 * cp1.x + 0.375 * cp2.x + 0.125 * x2
                let labelY = 0.125 * y1 + 0.375 * cp1.y + 0.375 * cp2.y + 0.125 * y2

                // Diamond marker at midpoint (from teammate's design)
                let d: CGFloat = 5
                var diamond = Path()
                diamond.move(to: CGPoint(x: labelX, y: labelY - d))
                diamond.addLine(to: CGPoint(x: labelX + d, y: labelY))
                diamond.addLine(to: CGPoint(x: labelX, y: labelY + d))
                diamond.addLine(to: CGPoint(x: labelX - d, y: labelY))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(lineColor.opacity(0.35)))

                // Draw label text
                let text = Text(conn.label)
                    .font(.system(size: 10))
                    .foregroundColor(lineColor.opacity(0.8))
                context.draw(text, at: CGPoint(x: labelX, y: labelY - 12))
            }
        }
        .allowsHitTesting(false)
    }
}
