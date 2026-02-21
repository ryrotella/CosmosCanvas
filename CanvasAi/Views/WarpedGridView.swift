import SwiftUI

/// Warped perspective grid background — ported from teammate's CanvasAi_hack
struct WarpedGridView: View {
    private let lineColor = Color.terracotta.opacity(0.15)
    private let bgColor = Color.canvasBackground

    private let lineCount: Int = 5
    private let lineWidth: CGFloat = 0.5
    private let margin: CGFloat = 0.3
    private let warpStrength: CGFloat = 0.8
    private let segments: Int = 120

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let cx = w / 2
            let cy = h / 2
            let halfW = w / 2
            let halfH = h / 2
            let k = warpStrength

            // Fill background
            context.fill(Path(CGRect(origin: .zero, size: CGSize(width: w, height: h))), with: .color(bgColor))

            // Fisheye warp function
            func warp(_ p: CGPoint) -> CGPoint {
                let nx = (p.x - cx) / halfW
                let ny = (p.y - cy) / halfH
                let fx = 1.0 + k * ny * ny
                let fy = 1.0 + k * nx * nx
                return CGPoint(x: cx + nx * fx * halfW, y: cy + ny * fy * halfH)
            }

            let gridHalf = cy * (1 - margin)
            let spacing = gridHalf / CGFloat(lineCount)
            let vLineCount = Int(cx / spacing)

            // Horizontal lines
            for i in -lineCount...lineCount {
                let y = cy + CGFloat(i) * spacing
                var path = Path()
                for s in 0...segments {
                    let u = CGFloat(s) / CGFloat(segments)
                    let x = u * w
                    let wp = warp(CGPoint(x: x, y: y))
                    if s == 0 { path.move(to: wp) } else { path.addLine(to: wp) }
                }
                context.stroke(path, with: .color(lineColor), lineWidth: lineWidth)
            }

            // Vertical lines
            let topY = cy - gridHalf
            let bottomY = cy + gridHalf

            for i in -vLineCount...vLineCount {
                let x = cx + CGFloat(i) * spacing
                var path = Path()
                for s in 0...segments {
                    let u = CGFloat(s) / CGFloat(segments)
                    let y = topY + u * (bottomY - topY)
                    let wp = warp(CGPoint(x: x, y: y))
                    if s == 0 { path.move(to: wp) } else { path.addLine(to: wp) }
                }
                context.stroke(path, with: .color(lineColor), lineWidth: lineWidth)
            }
        }
        .clipped()
        .drawingGroup()
    }
}
