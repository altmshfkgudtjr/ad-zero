#!/usr/bin/env swift
import AppKit

let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let resources = project.appendingPathComponent("Resources")
let files = FileManager.default

func color(_ rgb: Int, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func render(width: Int, height: Int, scale: Int, to url: URL, draw: () -> Void) throws {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale,
                                 pixelsHigh: height * scale, bitsPerSample: 8, samplesPerPixel: 4,
                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    draw()
    NSGraphicsContext.restoreGraphicsState()
    image.size = NSSize(width: width, height: height)
    try image.representation(using: .png, properties: [:])!.write(to: url)
}

func drawIcon(size: CGFloat) {
    let unit = size / 1024
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: unit, y: unit)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 189, yRadius: 189)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -size * 0.016), blur: 25 * unit,
                      color: color(0x001928, alpha: 0.32).cgColor)
    color(0x00696A).setFill()
    tile.fill()
    context.restoreGState()
    NSGradient(colors: [color(0x32EBBF), color(0x04B6AC), color(0x006479)])!
        .draw(in: tile, angle: -58)
    context.saveGState()
    tile.addClip()
    let gleam = NSBezierPath(ovalIn: NSRect(x: -750, y: 370, width: 1860, height: 1170))
    NSGradient(starting: color(0xFFFFFF, alpha: 0.13), ending: color(0xFFFFFF, alpha: 0))!
        .draw(in: gleam, angle: 95)
    color(0xFFFFFF, alpha: 0.28).setStroke()
    tile.lineWidth = 9
    tile.stroke()
    context.restoreGState()

    let shield = NSBezierPath()
    shield.move(to: CGPoint(x: 512, y: 800))
    shield.curve(to: CGPoint(x: 771, y: 694), controlPoint1: CGPoint(x: 543, y: 800),
                 controlPoint2: CGPoint(x: 637, y: 731))
    shield.curve(to: CGPoint(x: 790, y: 664), controlPoint1: CGPoint(x: 784, y: 690),
                 controlPoint2: CGPoint(x: 790, y: 683))
    shield.curve(to: CGPoint(x: 527, y: 220), controlPoint1: CGPoint(x: 790, y: 437),
                 controlPoint2: CGPoint(x: 714, y: 320))
    shield.curve(to: CGPoint(x: 497, y: 220), controlPoint1: CGPoint(x: 517, y: 214),
                 controlPoint2: CGPoint(x: 507, y: 214))
    shield.curve(to: CGPoint(x: 234, y: 664), controlPoint1: CGPoint(x: 310, y: 320),
                 controlPoint2: CGPoint(x: 234, y: 437))
    shield.curve(to: CGPoint(x: 253, y: 694), controlPoint1: CGPoint(x: 234, y: 683),
                 controlPoint2: CGPoint(x: 240, y: 690))
    shield.curve(to: CGPoint(x: 512, y: 800), controlPoint1: CGPoint(x: 387, y: 731),
                 controlPoint2: CGPoint(x: 481, y: 800))
    shield.close()
    let cut = NSBezierPath(roundedRect: NSRect(x: 353, y: 486, width: 318, height: 102),
                           xRadius: 51, yRadius: 51)
    var transform = AffineTransform()
    transform.translate(x: 512, y: 537)
    transform.rotate(byDegrees: 23)
    transform.translate(x: -512, y: -537)
    cut.transform(using: transform)
    shield.append(cut)
    shield.windingRule = .evenOdd
    context.setShadow(offset: CGSize(width: 0, height: -size * 0.012), blur: 16 * unit,
                      color: color(0x005561, alpha: 0.26).cgColor)
    NSColor.white.setFill()
    shield.fill()
}

func drawBackground() {
    let canvas = NSRect(x: 0, y: 0, width: 640, height: 380)
    NSGradient(colors: [color(0xDEFAF4), color(0xFAFCFC), color(0xE2F6F9)])!
        .draw(in: canvas, angle: -44)
    color(0x00A79E, alpha: 0.1).setStroke()
    for center in [CGPoint(x: 5, y: 397), CGPoint(x: 642, y: -26)] {
        for radius in stride(from: CGFloat(105), through: 230, by: 26) {
            let ring = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                                   width: radius * 2, height: radius * 2))
            ring.lineWidth = 0.8
            ring.stroke()
        }
    }
    func centered(_ text: String, y: CGFloat, font: NSFont, ink: NSColor) {
        let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        line.draw(at: NSPoint(x: (640 - line.size().width) / 2, y: y - line.size().height / 2))
    }
    centered("Ad Zero", y: 313, font: .systemFont(ofSize: 33, weight: .bold), ink: color(0x07474C))
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 288, y: 193))
    arrow.line(to: NSPoint(x: 352, y: 193))
    arrow.move(to: NSPoint(x: 335, y: 210))
    arrow.line(to: NSPoint(x: 352, y: 193))
    arrow.line(to: NSPoint(x: 335, y: 176))
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 4
    color(0x008D85).setStroke()
    arrow.stroke()
    centered("Ad Zero를 응용 프로그램 폴더로 드래그하세요.", y: 52,
             font: .systemFont(ofSize: 15, weight: .medium), ink: color(0x23575D))
}

try files.createDirectory(at: resources, withIntermediateDirectories: true)
let temporary = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let iconset = temporary.appendingPathComponent("AppIcon.iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? files.removeItem(at: temporary) }
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let file = iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try render(width: size, height: size, scale: scale, to: file) {
            drawIcon(size: CGFloat(size))
        }
    }
}
let converter = Process()
converter.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
converter.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try converter.run()
converter.waitUntilExit()
guard converter.terminationStatus == 0 else { exit(converter.terminationStatus) }
try render(width: 640, height: 380, scale: 2,
           to: resources.appendingPathComponent("background.png"), draw: drawBackground)
