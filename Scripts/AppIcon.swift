import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Render every icon size from the same 1024-unit drawing in a bottom-left coordinate system.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let white = CGColor(gray: 1, alpha: 1)
let shadow = CGColor(red: 0.04, green: 0.08, blue: 0.29, alpha: 0.36)
let colors = [
    CGColor(red: 0.15, green: 0.84, blue: 1, alpha: 1),
    CGColor(red: 0.08, green: 0.45, blue: 0.98, alpha: 1),
    CGColor(red: 0.26, green: 0.15, blue: 0.79, alpha: 1)
] as CFArray

func icon(size: Int) -> CGImage {
    let g = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 1024
    g.scaleBy(x: scale, y: scale)
    let shape = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                       cornerWidth: 190, cornerHeight: 190, transform: nil)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 26 * scale, color: shadow)
    g.addPath(shape)
    g.fillPath()
    g.restoreGState()
    g.addPath(shape)
    g.clip()
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1])!
    g.drawLinearGradient(gradient, start: CGPoint(x: 354, y: 940), end: CGPoint(x: 690, y: 85),
                         options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.setLineWidth(10)
    g.setStrokeColor(white.copy(alpha: 0.32)!)
    g.addPath(shape)
    g.strokePath()
    g.setLineWidth(size < 64 ? 32 : 21)
    g.setStrokeColor(white.copy(alpha: 0.55)!)
    g.strokeEllipse(in: CGRect(x: 238, y: 238, width: 548, height: 548))
    g.strokeEllipse(in: CGRect(x: 380, y: 238, width: 264, height: 548))
    g.move(to: CGPoint(x: 238, y: 512))
    g.addLine(to: CGPoint(x: 786, y: 512))
    g.strokePath()
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: 778, y: 786))
    arrow.addLine(to: CGPoint(x: 551, y: 252))
    arrow.addQuadCurve(to: CGPoint(x: 509, y: 256), control: CGPoint(x: 526, y: 203))
    arrow.addLine(to: CGPoint(x: 458, y: 457))
    arrow.addLine(to: CGPoint(x: 256, y: 510))
    arrow.addQuadCurve(to: CGPoint(x: 252, y: 554), control: CGPoint(x: 202, y: 527))
    arrow.addLine(to: CGPoint(x: 750, y: 811))
    arrow.addQuadCurve(to: CGPoint(x: 778, y: 786), control: CGPoint(x: 797, y: 834))
    arrow.closeSubpath()
    g.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 26 * scale, color: shadow)
    g.addPath(arrow)
    g.setFillColor(white)
    g.fillPath()
    return g.makeImage()!
}

// Write standard PNG-backed ICNS records for 1x and 2x displays.
func record(_ type: String, _ payload: Data) -> Data {
    var result = Data(type.utf8)
    let length = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of: length) { result.append(contentsOf: $0) }
    result.append(payload)
    return result
}

var images = Data()
for (type, size) in [
    ("icp4", 16), ("icp5", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)
] {
    let png = NSMutableData()
    let destination = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, icon(size: size), nil)
    precondition(CGImageDestinationFinalize(destination))
    images.append(record(type, png as Data))
}
try record("icns", images).write(to: output)
