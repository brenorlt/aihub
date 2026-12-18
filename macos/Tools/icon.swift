import AppKit

let icon = NSImage(size: NSSize(width: 1024, height: 1024))
icon.lockFocus()
let bg = NSBezierPath(
  roundedRect: NSRect(x: 60, y: 60, width: 904, height: 904), xRadius: 205, yRadius: 205)
NSGradient(colors: [.white, NSColor(red: 0.87, green: 0.86, blue: 1, alpha: 1)])!.draw(
  in: bg, angle: -65)
let transform = NSAffineTransform()
transform.translateX(by: 512, yBy: 512)
transform.rotate(byDegrees: 39)
transform.concat()
let ring = NSBezierPath(ovalIn: NSRect(x: -346, y: -218, width: 692, height: 436))
ring.lineWidth = 133
NSColor(red: 0.44, green: 0.23, blue: 0.95, alpha: 1).setStroke()
ring.stroke()
let planet = NSBezierPath(ovalIn: NSRect(x: 123, y: 67, width: 214, height: 214))
NSColor.white.setStroke()
planet.lineWidth = 40
planet.stroke()
NSColor(red: 0.25, green: 0.58, blue: 1, alpha: 1).setFill()
planet.fill()
icon.unlockFocus()
try NSBitmapImageRep(data: icon.tiffRepresentation!)!.representation(using: .png, properties: [:])!
  .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
