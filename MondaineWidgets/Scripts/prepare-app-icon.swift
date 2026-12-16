// Run from project directory: swift Scripts/prepare-app-icon.swift .
// Preserve the artwork; remove the old baked-in outside margin and export opaque.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".", isDirectory: true)
let sourceURL = root.appendingPathComponent("SourceAssets/AppIcon-iOS6-original.png")
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let original = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Missing source icon") }
// The visible bezel's straight edges are x=24…999, y=10…985 in the original.
// Crop an undistorted 976px square, then scale to the iOS 1024px canvas.
let rect = CGRect(x: 24, y: 10, width: 976, height: 976)
guard let cropped = original.cropping(to: rect),
      let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("Image allocation failed") }
context.setFillColor(CGColor(gray: 0.91, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
context.interpolationQuality = .high
context.draw(cropped, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
guard let result = context.makeImage() else { fatalError("Rendering failed") }
let directory = root.appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset")
for suffix in ["", " 1", " 2"] {
    let path = directory.appendingPathComponent("icon@2x~ipad-1024x1024\(suffix).png")
    guard let output = CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError("Export failed") }
    CGImageDestinationAddImage(output, result, nil)
    precondition(CGImageDestinationFinalize(output))
    print(path.path)
}
