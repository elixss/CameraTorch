// SPDX-License-Identifier: GPL-3.0-only
// Draw a simple original icon without an external asset or 3D model.
import AppKit

let side = 1024
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSColor(calibratedRed: 0.075, green: 0.087, blue: 0.12, alpha: 1).setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: side, height: side)).fill()

NSColor(calibratedRed: 0.17, green: 0.19, blue: 0.23, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 155, y: 155, width: 714, height: 714)).fill()

let yellow = NSColor(calibratedRed: 1, green: 0.78, blue: 0.02, alpha: 1)
yellow.setFill()
NSBezierPath(roundedRect: NSRect(x: 399, y: 255, width: 226, height: 405),
             xRadius: 56, yRadius: 56).fill()
NSBezierPath(roundedRect: NSRect(x: 366, y: 644, width: 292, height: 95),
             xRadius: 32, yRadius: 32).fill()

NSColor(calibratedRed: 0.075, green: 0.087, blue: 0.12, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 468, y: 441, width: 88, height: 88)).fill()
NSGraphicsContext.restoreGraphicsState()

let destination = CommandLine.arguments.dropFirst().first ??
    "Sources/CameraControlApp/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
let data = bitmap.representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: destination))
