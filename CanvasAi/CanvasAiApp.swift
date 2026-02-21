import SwiftUI

@main
struct CanvasAiApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1400, height: 900)
        .windowResizability(.contentSize)
        .commands {
            // Zoom commands
            CommandMenu("Canvas") {
                Button("Zoom In") {
                    NotificationCenter.default.post(name: .canvasZoomIn, object: nil)
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Zoom Out") {
                    NotificationCenter.default.post(name: .canvasZoomOut, object: nil)
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Reset Zoom") {
                    NotificationCenter.default.post(name: .canvasZoomReset, object: nil)
                }
                .keyboardShortcut("0", modifiers: .command)

                Divider()

                Button("Ask CanvasAi") {
                    NotificationCenter.default.post(name: .canvasSearch, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
            }
        }
    }
}

// MARK: - Notification Names for menu commands

extension Notification.Name {
    static let canvasZoomIn = Notification.Name("canvasZoomIn")
    static let canvasZoomOut = Notification.Name("canvasZoomOut")
    static let canvasZoomReset = Notification.Name("canvasZoomReset")
    static let canvasSearch = Notification.Name("canvasSearch")
}
