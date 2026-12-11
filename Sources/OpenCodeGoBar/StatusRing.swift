import AppKit

enum StatusRing {
    static func color(for remaining: Double) -> NSColor {
        if remaining < 20 {
            return .systemRed
        }
        if remaining < 50 {
            return .systemOrange
        }
        return .systemGreen
    }

    static func make(remaining: Double?) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 5.25

            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = 3
            NSColor.labelColor.withAlphaComponent(0.2).setStroke()
            track.stroke()

            if let remaining {
                let fraction = max(0, min(1, remaining / 100))
                if fraction > 0.001 {
                    let arc = NSBezierPath()
                    arc.appendArc(
                        withCenter: center,
                        radius: radius,
                        startAngle: -90,
                        endAngle: -90 + 360 * fraction,
                        clockwise: false
                    )
                    arc.lineWidth = 3
                    arc.lineCapStyle = .round
                    color(for: remaining).setStroke()
                    arc.stroke()
                }
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
