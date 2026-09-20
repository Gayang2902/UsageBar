// Draws the 1024px master icon: two concentric usage rings (Claude outer, Codex inner).
import AppKit

let out = CommandLine.arguments[1]
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let gc = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = gc
let ctx = gc.cgContext

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(deviceRed: r, green: g, blue: b, alpha: a) }

// Body: 824pt rounded square centered on the 1024 canvas, with a soft drop shadow.
let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: color(0, 0, 0, 0.35).cgColor)
color(0.1, 0.1, 0.14).setFill()
body.fill()
ctx.restoreGState()
NSGradient(starting: color(0.21, 0.21, 0.28), ending: color(0.09, 0.09, 0.13))!.draw(in: body, angle: -90)
color(1, 1, 1, 0.08).setStroke()
body.lineWidth = 3
body.stroke()

func ring(radius: CGFloat, fraction: CGFloat, tint: NSColor) {
    let center = NSPoint(x: 512, y: 512)
    let track = NSBezierPath()
    track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
    track.lineWidth = 70
    color(1, 1, 1, 0.10).setStroke()
    track.stroke()

    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * fraction, clockwise: true)
    arc.lineWidth = 70
    arc.lineCapStyle = .round
    tint.setStroke()
    arc.stroke()
}

ring(radius: 300, fraction: 0.72, tint: color(0.90, 0.50, 0.36))
ring(radius: 195, fraction: 0.45, tint: color(0.25, 0.75, 0.65))

color(1, 1, 1, 0.92).setFill()
NSBezierPath(ovalIn: NSRect(x: 512 - 34, y: 512 - 34, width: 68, height: 68)).fill()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
