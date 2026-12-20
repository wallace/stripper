// Renders one caption as a transparent 1920×1080 PNG: a pill near the bottom
// in the screenshots' banana colours. Usage: caption "text" out.png
import AppKit

let text = CommandLine.arguments[1]
let out = URL(fileURLWithPath: CommandLine.arguments[2])
let size = NSSize(width: 1920, height: 1080)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1920, pixelsHigh: 1080, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 54, weight: .bold),
    .foregroundColor: NSColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1),
]
let string = NSAttributedString(string: text, attributes: attrs)
let textSize = string.size()
let pill = NSRect(x: (size.width - textSize.width) / 2 - 48, y: 70,
                  width: textSize.width + 96, height: textSize.height + 44)
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -6)
shadow.set()
NSColor(red: 1.0, green: 0.86, blue: 0.40, alpha: 0.97).setFill()
NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
NSShadow().set()
string.draw(at: NSPoint(x: pill.midX - textSize.width / 2, y: pill.minY + 22))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: out)
