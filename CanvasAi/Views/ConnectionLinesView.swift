import SwiftUI

/// Relationship lines between connected items — port of RelationshipLine from InfiniteCanvas.jsx:857-1017
/// Uses SwiftUI Canvas for single-draw-call performance
struct ConnectionLinesView: View {
    let connections: [Connection]
    let items: [CanvasItem]
    let centerOffset: CGPoint // center of the canvas in screen coords
    var selectedItemId: String?

    var body: some View {
        Canvas { context, size in
            // --- Group encompassing circles ---
            drawGroupCircles(context: &context, size: size)

            // --- Connection bezier lines ---
            for conn in connections {
                guard let fromItem = items.first(where: { $0.id == conn.fromId }),
                      let toItem = items.first(where: { $0.id == conn.toId }) else { continue }

                let fromCenter = cardCenter(for: fromItem)
                let toCenter = cardCenter(for: toItem)

                let x1 = fromCenter.x, y1 = fromCenter.y
                let x2 = toCenter.x, y2 = toCenter.y

                // Bezier control points
                let dx = x2 - x1
                let dy = y2 - y1
                let dist = sqrt(dx * dx + dy * dy)
                let curvature = min(dist * 0.15, 60)
                let nx = -dy / max(dist, 1) * curvature
                let ny = dx / max(dist, 1) * curvature

                let cp1 = CGPoint(x: x1 + dx * 0.25 + nx, y: y1 + dy * 0.25 + ny)
                let cp2 = CGPoint(x: x1 + dx * 0.75 + nx, y: y1 + dy * 0.75 + ny)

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

                // Diamond marker at midpoint
                let d: CGFloat = 5
                var diamond = Path()
                diamond.move(to: CGPoint(x: labelX, y: labelY - d))
                diamond.addLine(to: CGPoint(x: labelX + d, y: labelY))
                diamond.addLine(to: CGPoint(x: labelX, y: labelY + d))
                diamond.addLine(to: CGPoint(x: labelX - d, y: labelY))
                diamond.closeSubpath()
                context.fill(diamond, with: .color(lineColor.opacity(0.35)))

                let text = Text(conn.label)
                    .font(.system(size: 10))
                    .foregroundStyle(lineColor.opacity(0.8))
                context.draw(text, at: CGPoint(x: labelX, y: labelY - 12))
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Group Circles

    private func drawGroupCircles(context: inout GraphicsContext, size: CGSize) {
        // Collect items by group
        var groups: [String: (label: String, items: [CanvasItem])] = [:]
        for item in items {
            guard let group = item.group else { continue }
            if groups[group.id] == nil {
                groups[group.id] = (label: group.label, items: [])
            }
            groups[group.id]?.items.append(item)
        }

        for (_, group) in groups {
            guard group.items.count >= 2 else { continue }

            let color = Color.groupColor(for: group.label)
            let hasSelectedItem = group.items.contains { $0.id == selectedItemId }

            // Calculate average position + max distance for circle radius
            let centers = group.items.map { cardCenter(for: $0) }
            let avgX = centers.map(\.x).reduce(0, +) / CGFloat(centers.count)
            let avgY = centers.map(\.y).reduce(0, +) / CGFloat(centers.count)
            let center = CGPoint(x: avgX, y: avgY)

            let maxDist = centers.map { pt in
                sqrt(pow(pt.x - avgX, 2) + pow(pt.y - avgY, 2))
            }.max() ?? 0
            let radius = maxDist + 70

            // Filled ellipse
            let fillOpacity: Double = hasSelectedItem ? 0.15 : 0.05
            let strokeOpacity: Double = hasSelectedItem ? 0.6 : 0.3
            let lineWidth: CGFloat = hasSelectedItem ? 1.5 : 1.0

            let circleRect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            let circlePath = Path(ellipseIn: circleRect)

            context.fill(circlePath, with: .color(color.opacity(fillOpacity)))
            context.stroke(
                circlePath,
                with: .color(color.opacity(strokeOpacity)),
                style: StrokeStyle(lineWidth: lineWidth, dash: [6, 4])
            )

            // Intra-group lines with midpoint dots
            for i in 0..<group.items.count {
                for j in (i + 1)..<group.items.count {
                    let p1 = cardCenter(for: group.items[i])
                    let p2 = cardCenter(for: group.items[j])
                    var linePath = Path()
                    linePath.move(to: p1)
                    linePath.addLine(to: p2)
                    context.stroke(
                        linePath,
                        with: .color(color.opacity(0.15)),
                        lineWidth: 0.5
                    )
                    // Midpoint dot
                    let mid = CGPoint(x: (p1.x + p2.x) / 2, y: (p1.y + p2.y) / 2)
                    let dotRect = CGRect(x: mid.x - 2, y: mid.y - 2, width: 4, height: 4)
                    context.fill(Path(ellipseIn: dotRect), with: .color(color.opacity(0.3)))
                }
            }

            // Group label above circle
            let labelText = Text(group.label.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color.opacity(0.7))
            context.draw(labelText, at: CGPoint(x: center.x, y: center.y - radius - 10))
        }
    }

    // MARK: - Helpers

    private func cardCenter(for item: CanvasItem) -> CGPoint {
        let w: CGFloat = item.type == .image ? 300 : 280
        let h: CGFloat = item.type == .image ? 300 : 60
        return CGPoint(
            x: centerOffset.x + item.position.x + w / 2,
            y: centerOffset.y + item.position.y + h / 2
        )
    }
}
