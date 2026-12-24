// Draws the picture behind the disk image window. Run it from the project folder:
//   swift installer/window.swift && tiffutil -cathidpicheck build/window.png build/window@2x.png -out installer/window.tiff
import AppKit

let width = 660.0, height = 480.0  // the window shows the top 420; the rest covers Finder's path bar
let edge = 318.0  // where the record begins, measured from the top like Finder does

func color(_ hex: Int, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
}

func disc(_ x: Double, _ y: Double, _ radius: Double) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
}

func text(_ string: String, font: NSFont, color: NSColor, middle y: Double, tracking: Double = 0) {
    let line = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .kern: tracking])
    line.draw(at: NSPoint(x: (width - line.size().width) / 2, y: y - line.size().height / 2))
}

/// A record rises like a hill at the bottom.
func drawRecord() {
    let radius = 700.0, middle = edge + radius
    color(0x120A12).setFill()
    disc(width / 2, middle, radius).fill()
    for (index, groove) in stride(from: radius - 9, to: radius - 170, by: -5).enumerated() {
        color(0xFFFFFF, index % 7 == 6 ? 0.02 : 0.085).setStroke()
        let ring = disc(width / 2, middle, groove)
        ring.lineWidth = 1
        ring.stroke()
    }
}

/// The way to Applications: a dashed trail that loops once, and the pointer that left it.
func drawTrail() {
    typealias P = (x: Double, y: Double)
    let curves: [[P]] = [[(220, 200), (268, 222), (341, 214), (341, 176)], [(341, 176), (341, 148), (303, 148), (303, 176)],
                         [(303, 176), (303, 212), (372, 214), (418, 184)]]
    var points: [P] = []
    for c in curves {
        for step in 0..<400 {
            let t = Double(step) / 400, u = 1 - t
            let k = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
            points.append((zip(k, c).reduce(0) { $0 + $1.0 * $1.1.x }, zip(k, c).reduce(0) { $0 + $1.0 * $1.1.y }))
        }
    }
    var lengths = [0.0]
    for i in 1..<points.count { lengths.append(lengths[i - 1] + hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)) }

    let total = lengths.last! - 5, count = 27.0, step = total / count  // whole dashes, so none is cut off
    for dash in 0..<Int(count) {
        let from = Double(dash) * step, part = points.indices.filter { lengths[$0] >= from && lengths[$0] <= from + step * 0.48 }
        let path = NSBezierPath()
        path.move(to: NSPoint(x: points[part[0]].x, y: points[part[0]].y))
        part.dropFirst().forEach { path.line(to: NSPoint(x: points[$0].x, y: points[$0].y)) }
        path.lineWidth = 2
        path.lineCapStyle = .round
        color(0xFFFFFF, 0.3 + 0.65 * Double(dash) / (count - 1)).setStroke()
        path.stroke()
    }

    let tip = (x: 419.0, y: 180.0), size = 0.9
    let pointer = NSBezierPath()
    pointer.move(to: NSPoint(x: tip.x, y: tip.y))
    for (x, y) in [(6.2, 19.0), (9.8, 10.6), (18.4, 7.2)] { pointer.line(to: NSPoint(x: tip.x + x * size, y: tip.y + y * size)) }
    pointer.close()
    pointer.lineJoinStyle = .round
    pointer.lineWidth = 5
    color(0xFFFFFF).setStroke()
    pointer.stroke()
    pointer.lineWidth = 2.4
    color(0x3A0F3F).set()
    pointer.stroke()
    pointer.fill()
}

func draw() {
    // Finder always writes the labels in black here, so the light is brightest right behind them, at 258 to 284.
    NSGradient(colorsAndLocations: (color(0x2B0B3C), 0), (color(0x7A1748), 0.26), (color(0xD93A2E), 0.52), (color(0xFF7A35), 0.72), (color(0xFFA652), 0.86), (color(0xFFC06B), 1))!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: 330), angle: 90)
    color(0xFFC06B).setFill()
    NSRect(x: 0, y: 329, width: width, height: 151).fill()
    drawRecord()
    drawTrail()
    text("Drag it to Applications", font: .systemFont(ofSize: 27, weight: .heavy, width: .expanded), color: color(0xFFFFFF), middle: 62, tracking: -0.6)
    text("Or double-click it, and it installs itself.", font: .systemFont(ofSize: 14, weight: .semibold), color: color(0xFFFFFF), middle: 366)
    text("macOS blocks the first launch. Allow it in System Settings › Privacy & Security.", font: .systemFont(ofSize: 12), color: color(0xE6CFC4), middle: 389)
}

for scale in [1, 2] {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width) * scale, pixelsHigh: Int(height) * scale, bitsPerSample: 8,
                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    image.size = NSSize(width: width, height: height)
    let page = NSGraphicsContext(bitmapImageRep: image)!
    page.cgContext.translateBy(x: 0, y: height)
    page.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: page.cgContext, flipped: true)
    draw()
    try! image.representation(using: .png, properties: [:])!.write(to: URL(filePath: scale == 1 ? "build/window.png" : "build/window@2x.png"))
}
