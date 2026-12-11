import AppKit
import SwiftUI
import OpenCodeGoCore

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let model: AppModel
    private var lastLoggedText: String?

    init(model: AppModel) {
        self.model = model
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleClick)
            button.sendAction(on: [.leftMouseUp])
            button.imagePosition = .imageLeft
            button.imageScaling = .scaleProportionallyDown
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        }

        let hosting = NSHostingController(rootView: PopoverView(model: model))
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = true

        refreshAppearance()
    }

    func refreshAppearance() {
        guard let button = statusItem.button else { return }

        let metric = model.settings.metric
        let text = QuotaFormat.menuBarText(snapshot: model.snapshot, metric: metric)
        let quota = QuotaFormat.selectedWindow(snapshot: model.snapshot, metric: metric)

        button.image = StatusRing.make(remaining: quota?.percentRemaining)
        button.attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
        )
        button.toolTip = tooltip()

        if text != lastLoggedText {
            lastLoggedText = text
            AppLog.write("status item: '\(text)' hasImage=\(button.image != nil)")
        }

        resizePopover()
    }

    private func resizePopover() {
        guard let view = popover.contentViewController?.view else { return }
        view.layoutSubtreeIfNeeded()
        let fitting = view.fittingSize
        guard fitting.height > 100 else { return }
        let size = NSSize(width: max(320, fitting.width), height: max(180, fitting.height))
        if abs(popover.contentSize.height - size.height) > 0.5 ||
            abs(popover.contentSize.width - size.width) > 0.5 {
            popover.contentSize = size
            AppLog.write("popover size \(Int(size.width))x\(Int(size.height))")
        }
    }

    private func tooltip() -> String {
        guard let snapshot = model.snapshot else {
            return "OpenCode Go · 正在获取…"
        }
        var lines = ["OpenCode Go"]
        for window in snapshot.sortedWindows {
            lines.append("\(window.window.displayName)剩余 \(QuotaFormat.percent(window.percentRemaining))")
        }
        lines.append("更新于 \(QuotaFormat.updatedAgo(snapshot.fetchedAt))")
        return lines.joined(separator: "\n")
    }

    @objc
    private func handleClick() {
        togglePopover()
    }

    func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }

        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        model.refreshIfStale()
        AppLog.write("popover shown=\(popover.isShown)")
    }
}
