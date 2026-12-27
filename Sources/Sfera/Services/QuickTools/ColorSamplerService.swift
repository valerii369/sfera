// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit

/// The capture loupe's color readout: the value it shows and copies.
enum ColorSampler {
    /// The web value of this color,
    /// so a preview (the capture loupe's readout bar) can show exactly what
    /// a copy will put on the pasteboard.
    static func formattedValue(_ color: NSColor) -> String? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        return ColorValue.string(red: srgb.redComponent,
                                 green: srgb.greenComponent,
                                 blue: srgb.blueComponent,
                                 format: .hex,
                                 bareHex: false)
    }

    /// Copies without the HUD. The capture surface calls this while its
    /// shielding-level panels are still up, where the HUD would be invisible,
    /// and shows its own confirmation instead.
    @discardableResult
    static func copyQuietly(_ color: NSColor) -> String? {
        guard let value = formattedValue(color) else { return nil }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.declareSferaSource()
        pasteboard.setString(value, forType: .string)
        return value
    }
}
