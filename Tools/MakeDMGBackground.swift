// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

// Renders the installer (DMG) window background: a clean light panel with the
// app title and an arrow pointing from the app icon toward the Applications
// folder. The two icons themselves are placed by Finder on top of this image.
// Usage: swift Tools/MakeDMGBackground.swift <output.png>
import AppKit

// The design is 720×440 pt; render at 2× for Retina sharpness.
let scale: CGFloat = 2
let widthPt: CGFloat = 720, heightPt: CGFloat = 440
// macOS may open the window at the size the person last used, so the picture
// goes on past the window's own edges; Finder keeps its top left corner.
let canvasWidth: CGFloat = 1800, canvasHeight: CGFloat = 1200
let px = Int(canvasWidth * scale), py = Int(canvasHeight * scale)

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "dmg-background.png"

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: py,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0),
      let ctx = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
rep.size = NSSize(width: canvasWidth, height: canvasHeight)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.cgContext.scaleBy(x: scale, y: scale)   // draw in points, output at 2×
ctx.cgContext.translateBy(x: 0, y: canvasHeight - heightPt)   // the window sits at the top left

let below = NSRect(x: 0, y: heightPt - canvasHeight, width: canvasWidth, height: canvasHeight - heightPt)
let full = NSRect(x: 0, y: 0, width: canvasWidth, height: heightPt)

// Soft vertical gradient, light and warm: Finder writes the names in black.
NSGradient(colors: [
    NSColor(calibratedRed: 0.97, green: 0.96, blue: 0.94, alpha: 1),
    NSColor(calibratedRed: 0.88, green: 0.86, blue: 0.83, alpha: 1),
])?.draw(in: full, angle: -90)
NSColor(calibratedRed: 0.88, green: 0.86, blue: 0.83, alpha: 1).setFill()
below.fill()

// Title (origin is bottom-left, so high y = near the top).
let title = "Sfera Guro"
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 32, weight: .bold),
    .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1),
]
let titleSize = title.size(withAttributes: titleAttrs)
title.draw(at: NSPoint(x: (widthPt - titleSize.width) / 2, y: heightPt - 74), withAttributes: titleAttrs)

// Subtitle / instruction.
let subtitle = "Перетащите значок в папку «Программы»"
let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 17, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.30, alpha: 1),
]
let subSize = subtitle.size(withAttributes: subAttrs)
subtitle.draw(at: NSPoint(x: (widthPt - subSize.width) / 2, y: 62), withAttributes: subAttrs)

let english = "Drag the icon to the Applications folder"
let englishAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13, weight: .regular),
    .foregroundColor: NSColor(calibratedWhite: 0.45, alpha: 1),
]
let englishSize = english.size(withAttributes: englishAttrs)
english.draw(at: NSPoint(x: (widthPt - englishSize.width) / 2, y: 38), withAttributes: englishAttrs)

// Arrow between the icon columns (icons sit at x≈235 and x≈485, centered at y≈210
// from the top of this 440-tall design).
let arrowY: CGFloat = heightPt - 210
let arrow = NSBezierPath()
arrow.lineWidth = 10
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 336, y: arrowY))
arrow.line(to: NSPoint(x: 382, y: arrowY))
arrow.move(to: NSPoint(x: 368, y: arrowY + 16))
arrow.line(to: NSPoint(x: 384, y: arrowY))
arrow.line(to: NSPoint(x: 368, y: arrowY - 16))
NSColor(calibratedRed: 0.35, green: 0.70, blue: 0.96, alpha: 1).setStroke()
arrow.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let data = rep.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try data.write(to: URL(fileURLWithPath: out))
    print("dmg background written to \(out)")
} catch {
    print("failed: \(error)")
    exit(1)
}
