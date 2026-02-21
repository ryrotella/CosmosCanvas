import SwiftUI

/// Individual data card — port of CanvasNode from InfiniteCanvas.jsx:672-798
struct DataCardView: View {
    let item: CanvasItem
    let isSelected: Bool
    let tilt: (rotateX: Double, rotateY: Double)

    @State private var decodedImage: NSImage?
    @State private var remoteImage: NSImage?
    @State private var isLoadingImage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Content by type
            switch item.type {
            case .text:
                Text(item.content)
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .leading)

            case .link:
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 14))
                        .foregroundStyle(Color.terracotta)
                    Text(displayURL(item.content))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.terracotta)
                        .lineLimit(2)
                }
                .frame(maxWidth: 300, alignment: .leading)

            case .image:
                if let nsImage = decodedImage ?? remoteImage {
                    Image(nsImage: nsImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 300, maxHeight: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.gray.opacity(0.1))
                        .frame(width: 200, height: 150)
                        .overlay(
                            Group {
                                if isLoadingImage {
                                    ProgressView()
                                } else {
                                    Image(systemName: "photo")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        )
                }

            case .drawing:
                // Placeholder for drawing content
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.terracotta.opacity(0.4), lineWidth: 1)
                    .frame(width: 120, height: 80)
                    .overlay(
                        Image(systemName: "scribble")
                            .foregroundStyle(Color.terracotta.opacity(0.6))
                    )
            }

            // Tags
            if !item.tags.isEmpty {
                FlowLayout(spacing: 4) {
                    ForEach(item.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.terracotta.opacity(0.18))
                            .foregroundStyle(Color.terracotta)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.terracotta.opacity(0.35), lineWidth: 1))
                    }
                }
            }

            // Agent annotation
            if let note = item.agentNote {
                HStack(alignment: .top, spacing: 0) {
                    Rectangle()
                        .fill(Color.terracotta.opacity(0.5))
                        .frame(width: 2)
                    Text(note)
                        .font(.system(size: 11))
                        .italic()
                        .foregroundStyle(.secondary)
                        .padding(.leading, 8)
                        .padding(.vertical, 4)
                }
                .background(Color.primary.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            // Group label
            if let group = item.group {
                Text(group.label.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Color.terracotta)
            }
        }
        .padding(12)
        .glassMorphism(
            cornerRadius: 12,
            tint: .white,
            tintOpacity: 0.15,
            borderOpacity: 0.5,
            shadowRadius: 10,
            shadowY: 5
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    isSelected
                        ? Color.terracotta
                        : Color.black.opacity(0.12),
                    lineWidth: isSelected ? 2.5 : 1
                )
        )
        // 2.5D tilt toward center
        .rotation3DEffect(.degrees(tilt.rotateX), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(tilt.rotateY), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .task(id: item.content) {
            if item.type == .image {
                decodedImage = nil
                remoteImage = nil
                if item.content.hasPrefix("data:") {
                    decodedImage = decodeBase64Image(item.content)
                } else {
                    await loadRemoteImage(item.content)
                }
            }
        }
    }

    // MARK: - Helpers

    private func displayURL(_ url: String) -> String {
        let cleaned = url.replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "www.", with: "")
        if cleaned.count > 40 {
            return String(cleaned.prefix(40)) + "..."
        }
        return cleaned
    }

    /// Decode base64 data URIs (cached via @State, not called in body)
    private func decodeBase64Image(_ content: String) -> NSImage? {
        guard content.hasPrefix("data:") else { return nil }
        guard let commaIndex = content.firstIndex(of: ",") else { return nil }
        let base64String = String(content[content.index(after: commaIndex)...])
        guard let data = Data(base64Encoded: base64String) else { return nil }
        return NSImage(data: data)
    }

    /// Async load for remote HTTP URLs (runs off main thread)
    private func loadRemoteImage(_ content: String) async {
        guard content.hasPrefix("https://") || content.hasPrefix("http://"),
              let url = URL(string: content) else { return }
        isLoadingImage = true
        defer { isLoadingImage = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let image = NSImage(data: data) {
                remoteImage = image
            }
        } catch {
            print("[image] Failed to load \(url): \(error.localizedDescription)")
        }
    }
}
