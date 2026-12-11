import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var statusController: StatusItemController!
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = AppModel()
        self.model = model

        let statusController = StatusItemController(model: model)
        self.statusController = statusController

        model.onUpdate = { [weak statusController] in
            statusController?.refreshAppearance()
        }
        model.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        model.start()

        if CommandLine.arguments.contains("--demo-popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.statusController.togglePopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppLog.write("app terminating")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func showSettings() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(
            rootView: SettingsView(model: model, settings: model.settings)
        )
        let window = NSWindow(contentViewController: hosting)
        window.title = "OpenCode Go Bar 设置"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 460, height: 470))
        window.center()
        window.isReleasedWhenClosed = false
        settingsWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
