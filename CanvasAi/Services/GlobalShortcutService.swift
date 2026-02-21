import AppKit
import Foundation

/// Monitors for double-tap Option (Alt) key and triggers a screenshot capture.
/// Uses both global and local monitors — global works when other apps are focused
/// (requires Screen Recording permission), local works when our app is focused.
@MainActor @Observable
class GlobalShortcutService {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var lastOptionDownTime: TimeInterval = 0
    private let doubleTapThreshold: TimeInterval = 0.4
    var onCapture: (() -> Void)?

    func start() {
        // Global monitor: fires when OTHER apps are focused
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        // Local monitor: fires when OUR app is focused
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }
        print("[shortcut] Global Option double-tap monitor started")
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let optionDown = event.modifierFlags.contains(.option)
        guard optionDown else { return }

        // Ignore if other modifiers are held
        let otherMods: NSEvent.ModifierFlags = [.command, .control, .shift]
        guard event.modifierFlags.intersection(otherMods).isEmpty else { return }

        let now = event.timestamp
        let elapsed = now - lastOptionDownTime
        lastOptionDownTime = now

        if elapsed < doubleTapThreshold && elapsed > 0.05 {
            print("[shortcut] Double-tap Option detected — capturing screenshot")
            Task { @MainActor [weak self] in
                self?.onCapture?()
            }
        }
    }

    // MARK: - Screenshot Capture

    /// Captures the full screen as a base64 PNG data URI.
    /// Requires Screen Recording permission (macOS prompts automatically on first call).
    static func captureScreen() -> String? {
        guard let cgImage = CGWindowListCreateImage(
            CGRect.null,
            .optionOnScreenOnly,
            kCGNullWindowID,
            [.bestResolution]
        ) else {
            print("[shortcut] CGWindowListCreateImage failed — check Screen Recording permission")
            return nil
        }

        let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
            print("[shortcut] PNG conversion failed")
            return nil
        }

        let base64 = pngData.base64EncodedString()
        return "data:image/png;base64,\(base64)"
    }

    static func playCaptureConfirmation() {
        NSSound(named: "Tink")?.play()
    }
}
