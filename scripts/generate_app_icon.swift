import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    fatalError("Usage: generate_app_icon.swift <repository-root>")
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let source = root.appendingPathComponent("assets/canonical/Portrait_subject_looking_at_camera_33a59cd1_2K.jpg")
let outputDirectory = root.appendingPathComponent("Assets.xcassets/AppIcon.appiconset", isDirectory: true)
let output = outputDirectory.appendingPathComponent("AppIcon.png")

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
guard let image = NSImage(contentsOf: source) else {
    fatalError("Canonical Chyren portrait is missing: \(source.path)")
}
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: 1024,
    pixelsHigh: 1024,
    bitsPerSample: 8,
    samplesPerPixel: 3,
    hasAlpha: false,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Could not allocate the 1024×1024 app icon bitmap.")
}

NSGraphicsContext.saveGraphicsState()
guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fatalError("Could not create the app icon graphics context.")
}
NSGraphicsContext.current = context
context.imageInterpolation = .high

NSColor(calibratedRed: 6.0 / 255, green: 6.0 / 255, blue: 5.0 / 255, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()

let sourceSize = image.size
let scale = max(1024 / sourceSize.width, 1024 / sourceSize.height)
let drawSize = NSSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
let destination = NSRect(
    x: (1024 - drawSize.width) / 2,
    y: (1024 - drawSize.height) / 2,
    width: drawSize.width,
    height: drawSize.height
)
image.draw(
    in: destination,
    from: NSRect(origin: .zero, size: sourceSize),
    operation: .sourceOver,
    fraction: 1,
    respectFlipped: false,
    hints: [.interpolation: NSImageInterpolation.high]
)

// A restrained Onyx/gold frame; the canonical face itself is not altered.
NSColor(calibratedRed: 245.0 / 255, green: 183.0 / 255, blue: 0, alpha: 0.95).setStroke()
let goldRing = NSBezierPath(ovalIn: NSRect(x: 24, y: 24, width: 976, height: 976))
goldRing.lineWidth = 8
goldRing.stroke()

NSColor(calibratedRed: 34.0 / 255, green: 211.0 / 255, blue: 238.0 / 255, alpha: 0.9).setFill()
NSBezierPath(ovalIn: NSRect(x: 492, y: 68, width: 40, height: 40)).fill()

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not encode the app icon as PNG.")
}
try png.write(to: output, options: .atomic)
print("Generated canonical Chyren app icon: \(output.path)")
