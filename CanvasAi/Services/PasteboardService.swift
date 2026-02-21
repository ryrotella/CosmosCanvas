import AppKit
import UniformTypeIdentifiers

struct PasteboardService {
    /// Read the pasteboard and return the type + content (base64 for images)
    static func readPasteboard() -> (type: CanvasItem.ItemType, content: String)? {
        let pb = NSPasteboard.general

        // Check for images first (raw image data)
        if let imageData = pb.data(forType: .png) ?? pb.data(forType: .tiff) {
            let base64 = imageData.base64EncodedString()
            let mimeType = pb.data(forType: .png) != nil ? "image/png" : "image/tiff"
            return (.image, "data:\(mimeType);base64,\(base64)")
        }

        // Check for file URLs that are images
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls {
                if let uti = try? url.resourceValues(forKeys: [.typeIdentifierKey]).typeIdentifier,
                   UTType(uti)?.conforms(to: .image) == true,
                   let data = try? Data(contentsOf: url) {
                    let base64 = data.base64EncodedString()
                    let ext = url.pathExtension.lowercased()
                    let mime = ext == "png" ? "image/png" : ext == "gif" ? "image/gif" : "image/jpeg"
                    return (.image, "data:\(mime);base64,\(base64)")
                }
            }
        }

        // Text/URLs
        if let text = pb.string(forType: .string) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let isUrl = trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
            return (isUrl ? .link : .text, trimmed)
        }

        return nil
    }

    /// Convert dropped NSItemProvider to (type, content) — async
    static func processDropProviders(_ providers: [NSItemProvider]) async -> [(type: CanvasItem.ItemType, content: String)] {
        var results: [(type: CanvasItem.ItemType, content: String)] = []

        for provider in providers {
            // Image
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                if let data = try? await provider.loadItem(forTypeIdentifier: UTType.image.identifier) as? Data {
                    let base64 = data.base64EncodedString()
                    results.append((.image, "data:image/png;base64,\(base64)"))
                    continue
                }
            }

            // URL
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                    results.append((.link, url.absoluteString))
                    continue
                }
            }

            // Plain text
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    let isUrl = trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
                    results.append((isUrl ? .link : .text, trimmed))
                }
            }
        }

        return results
    }
}
