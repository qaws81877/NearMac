import AppKit
import Foundation

@MainActor
final class MacInputMonitor {
    private var monitor: Any?
    var onInput: (() -> Void)?

    func start() {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        ) { [weak self] _ in
            Task { @MainActor in
                self?.onInput?()
            }
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
