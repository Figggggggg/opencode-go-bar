import AppKit
import SwiftUI
import OpenCodeGoCore

/// Renders the popover offscreen so the layout can be checked without screen recording.
enum AppPreview {
    static func makeSnapshot() -> GoSnapshot {
        let now = Date()
        return GoSnapshot(
            windows: [
                WindowQuota(
                    window: .fiveHour,
                    percentUsed: 8,
                    resetsAt: now.addingTimeInterval(3 * 3600 + 44 * 60),
                    usedUSD: Decimal(string: "0.96"),
                    limitUSD: 12
                ),
                WindowQuota(
                    window: .weekly,
                    percentUsed: 30,
                    resetsAt: now.addingTimeInterval(2 * 24 * 3600 + 9 * 3600),
                    usedUSD: Decimal(string: "9.00"),
                    limitUSD: 30
                ),
                WindowQuota(
                    window: .monthly,
                    percentUsed: 68,
                    resetsAt: now.addingTimeInterval(1 * 24 * 3600 + 7 * 3600),
                    usedUSD: Decimal(string: "40.80"),
                    limitUSD: 60
                )
            ],
            fetchedAt: now.addingTimeInterval(-42),
            source: .console,
            plan: PlanInfo(
                termEndsAt: now.addingTimeInterval(2 * 24 * 3600),
                cancelAtPeriodEnd: false,
                renewalUSD: 8,
                renewalCurrency: "usd",
                product: "go"
            )
        )
    }

    @MainActor
    static func render() throws {
        _ = NSApplication.shared
        let model = AppModel.preview(snapshot: makeSnapshot())

        let outputDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("preview", isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let content = PopoverView(model: model)
                .frame(width: 340)
                .environment(\.colorScheme, scheme)
                .background(scheme == .dark ? Color(white: 0.12) : Color(white: 0.98))

            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(width: 340, height: nil)

            guard let image = renderer.nsImage,
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else {
                throw NSError(
                    domain: "AppPreview",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "render failed"]
                )
            }

            let url = outputDirectory.appendingPathComponent("popover-\(name).png")
            try png.write(to: url)
            print("wrote \(url.path) (\(Int(image.size.width))x\(Int(image.size.height)) @\(renderer.scale)x)")
        }
    }
}
