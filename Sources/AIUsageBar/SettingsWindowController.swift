import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show(viewModel: UsageViewModel, initialTab: SettingsTab = .display) {
        if let existing = window {
            existing.contentViewController = NSHostingController(
                rootView: SettingsView(viewModel: viewModel, initialTab: initialTab, onClose: { [weak self] in
                    self?.close()
                })
            )
            bringToFront(existing)
            return
        }

        let hostingController = NSHostingController(
            rootView: SettingsView(viewModel: viewModel, initialTab: initialTab, onClose: { [weak self] in
                self?.close()
            })
        )

        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.title = "AIUsageBar 偏好设置"
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        newWindow.setContentSize(NSSize(width: 780, height: 630))
        newWindow.minSize = NSSize(width: 700, height: 520)
        newWindow.center()
        newWindow.isReleasedWhenClosed = false
        newWindow.delegate = self

        self.window = newWindow
        bringToFront(newWindow)
    }

    func close() {
        window?.close()
    }

    private func bringToFront(_ target: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        target.makeKeyAndOrderFront(nil)
        target.orderFrontRegardless()
    }
}
