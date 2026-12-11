import AppKit

if CommandLine.arguments.contains("--render-preview") {
    Task { @MainActor in
        do {
            try AppPreview.render()
            exit(0)
        } catch {
            fputs("preview failed: \(error)\n", stderr)
            exit(1)
        }
    }
    RunLoop.main.run()
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
