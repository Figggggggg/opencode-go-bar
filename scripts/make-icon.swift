import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
NSGraphicsContext.current?.imageInterpolation = .high

let full = NSRect(x: 0, y: 0, width: size, height: size)
let tile = NSBezierPath(
    roundedRect: full.insetBy(dx: 72, dy: 72),
    xRadius: 190,
    yRadius: 190
)

let background = NSGradient(colors: [
    NSColor(calibratedRed: 0.075, green: 0.085, blue: 0.10, alpha: 1),
    NSColor(calibratedRed: 0.13, green: 0.15, blue: 0.18, alpha: 1)
])!
background.draw(in: tile, angle: -90)

let center = NSPoint(x: size / 2, y: size / 2)
let radius: CGFloat = 255

let track = NSBezierPath()
track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
track.lineWidth = 86
NSColor.white.withAlphaComponent(0.10).setStroke()
track.stroke()

let arc = NSBezierPath()
arc.appendArc(
    withCenter: center,
    radius: radius,
    startAngle: -90,
    endAngle: -90 + 360 * 0.76,
    clockwise: false
)
arc.lineWidth = 86
arc.lineCapStyle = .round
NSColor(calibratedRed: 0.20, green: 0.86, blue: 0.48, alpha: 1).setStroke()
arc.stroke()

let inner = NSBezierPath(ovalIn: NSRect(
    x: center.x - 74,
    y: center.y - 74,
    width: 148,
    height: 148
))
NSColor(calibratedRed: 0.36, green: 0.62, blue: 1.0, alpha: 1).setFill()
inner.fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("icon render failed\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png")
try png.write(to: output)
print("wrote \(output.path)")
