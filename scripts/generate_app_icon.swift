import CoreGraphics
import Foundation
import ImageIO

guard CommandLine.arguments.count > 1 else {
    fatalError("Usage: generate_app_icon.swift <repository-root>")
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let source = root.appendingPathComponent("assets/canonical/Portrait_subject_looking_at_camera_33a59cd1_2K.jpg")
let outputDirectory = root.appendingPathComponent("Assets.xcassets/AppIcon.appiconset", isDirectory: true)
let output = outputDirectory.appendingPathComponent("AppIcon.png")

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
      let portrait = CGImageSourceCreateThumbnailAtIndex(
        imageSource,
        0,
        [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096
        ] as CFDictionary
      ) else {
    fatalError("Canonical Chyren portrait is missing or unreadable: \(source.path)")
}

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: bitmapInfo.rawValue
) else {
    fatalError("Could not create the 1024×1024 Core Graphics icon context.")
}

context.setFillColor(CGColor(red: 6.0 / 255, green: 6.0 / 255, blue: 5.0 / 255, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: size, height: size))
context.interpolationQuality = .high

let scale = max(CGFloat(size) / CGFloat(portrait.width), CGFloat(size) / CGFloat(portrait.height))
let drawWidth = CGFloat(portrait.width) * scale
let drawHeight = CGFloat(portrait.height) * scale
let destination = CGRect(
    x: (CGFloat(size) - drawWidth) / 2,
    y: (CGFloat(size) - drawHeight) / 2,
    width: drawWidth,
    height: drawHeight
)
context.saveGState()
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: 1, y: -1)
context.draw(portrait, in: destination)
context.restoreGState()

// A restrained Onyx/gold frame; the canonical face itself is not altered.
context.setStrokeColor(CGColor(red: 245.0 / 255, green: 183.0 / 255, blue: 0, alpha: 0.95))
context.setLineWidth(8)
context.strokeEllipse(in: CGRect(x: 24, y: 24, width: 976, height: 976))

guard let rendered = context.makeImage(),
      let destinationFile = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil) else {
    fatalError("Could not encode the generated app icon.")
}
CGImageDestinationAddImage(destinationFile, rendered, nil)
guard CGImageDestinationFinalize(destinationFile) else {
    fatalError("Could not write the generated app icon to \(output.path).")
}
print("Generated canonical Chyren app icon: \(output.path)")
