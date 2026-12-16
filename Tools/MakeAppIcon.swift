import AppKit
import Foundation

// Draws the 1024x1024 master icon PNG used by build-app.sh.
// A folder with a play button: pick a folder, run the PWA inside it.

let outputPath = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()

let backgroundRect = NSRect(x: 64, y: 64, width: 896, height: 896)
let backgroundPath = NSBezierPath(roundedRect: backgroundRect, xRadius: 220, yRadius: 220)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.04, green: 0.62, blue: 0.60, alpha: 1),
    NSColor(calibratedRed: 0.08, green: 0.36, blue: 0.78, alpha: 1)
])
gradient?.draw(in: backgroundPath, angle: -90)

let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.set()

NSColor(calibratedRed: 0.96, green: 0.72, blue: 0.25, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 205, y: 675, width: 300, height: 105), xRadius: 45, yRadius: 45).fill()
NSBezierPath(roundedRect: NSRect(x: 205, y: 335, width: 614, height: 390), xRadius: 55, yRadius: 55).fill()

NSColor.white.withAlphaComponent(0.97).setFill()
NSBezierPath(roundedRect: NSRect(x: 180, y: 270, width: 664, height: 455), xRadius: 60, yRadius: 60).fill()

NSShadow().set()
let play = NSBezierPath()
play.move(to: NSPoint(x: 455, y: 390))
play.line(to: NSPoint(x: 455, y: 610))
play.line(to: NSPoint(x: 650, y: 500))
play.close()
NSColor(calibratedRed: 0.03, green: 0.52, blue: 0.50, alpha: 1).setFill()
play.fill()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("Could not render app icon.\n".utf8))
    exit(1)
}

do {
    try png.write(to: URL(fileURLWithPath: outputPath), options: [.atomic])
} catch {
    FileHandle.standardError.write(Data("Could not write app icon: \(error.localizedDescription)\n".utf8))
    exit(1)
}
