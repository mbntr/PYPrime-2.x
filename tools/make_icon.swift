// Renders the app icon at 1024x1024.
// Usage: swift make_icon.swift <out.png>
import AppKit

let px = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                           pixelsWide: Int(px), pixelsHigh: Int(px),
                           bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: px, height: px)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let margin: CGFloat = 96
let rect = CGRect(x: margin, y: margin, width: px - 2 * margin, height: px - 2 * margin)
let radius: CGFloat = 196
let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

// Diagonal indigo → azure fill, matching the macOS system accent family.
let gradient = NSGradient(
    starting: NSColor(calibratedRed: 0.30, green: 0.27, blue: 0.85, alpha: 1.0),
    ending: NSColor(calibratedRed: 0.09, green: 0.50, blue: 0.95, alpha: 1.0))
gradient?.draw(in: path, angle: -50)

// Soft top-light sheen for depth.
NSGraphicsContext.saveGraphicsState()
path.addClip()
let sheen = NSGradient(
    starting: NSColor.white.withAlphaComponent(0.18),
    ending: NSColor.white.withAlphaComponent(0.0))
sheen?.draw(in: path, angle: 90)
NSGraphicsContext.restoreGraphicsState()

// The mark: a heavy "P".
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 540, weight: .heavy),
    .foregroundColor: NSColor.white,
    .paragraphStyle: paragraph,
    .kern: -8.0,
]
let glyph = "P" as NSString
let glyphSize = glyph.size(withAttributes: attrs)
glyph.draw(
    at: CGPoint(x: rect.midX - glyphSize.width / 2,
                y: rect.midY - glyphSize.height / 2 - 14),
    withAttributes: attrs)

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("wrote \(CommandLine.arguments[1])")
