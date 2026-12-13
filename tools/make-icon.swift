import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "icon.iconset")
let artwork = URL(fileURLWithPath: "tools/AppIcon.png")
guard let source = CGImageSourceCreateWithURL(artwork as CFURL, nil),
      let icon = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let space = CGColorSpace(name: CGColorSpace.sRGB)
else { fatalError("Cannot read \(artwork.path)") }

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let suffix = scale == 1 ? "" : "@2x"
        let url = output.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        else { fatalError("Cannot allocate \(pixels) px icon") }
        // Preserve the 64-cell pixel grid wherever a full cell fits.
        context.interpolationQuality = pixels >= 64 ? .none : .high
        context.draw(icon, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { fatalError("Cannot create \(url.path)") }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("Cannot write \(url.path)") }
    }
}
