import AppKit
import CoreGraphics
import Foundation

@Observable
class ScreenCaptureService {
    private var timer: Timer?

    func start(api: APIService) {
        print("[screen] Starting context capture (every 10s)")
        timer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.captureActiveWindowContext(api: api)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func captureActiveWindowContext(api: APIService) {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }

        let appName = frontApp.localizedName ?? "Unknown"

        let skipApps = ["Finder", "CanvasAi", "loginwindow", "WindowServer"]
        if skipApps.contains(appName) { return }

        let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        let frontWindows = windowList.filter { info in
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? Int32 else { return false }
            return ownerPID == frontApp.processIdentifier
        }

        guard let topWindow = frontWindows.first,
              let windowTitle = topWindow[kCGWindowName as String] as? String,
              !windowTitle.isEmpty else {
            return
        }

        let context = "User is viewing: \(appName) — \"\(windowTitle)\""
        print("[screen] Context: \(context)")

        Task {
            do { try await api.infer(input: context, context: "screen_capture_context") }
            catch { print("[screen] Infer error: \(error.localizedDescription)") }
        }
    }
}
