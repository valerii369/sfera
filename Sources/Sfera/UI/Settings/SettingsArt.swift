// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The colours of the little pictures in Settings: graphite, white and the
/// warm core of Sfera's own mark.
enum SettingsArt {
    static let core = Color(red: 1, green: 0.72, blue: 0.36)

    static func desk(dark: Bool) -> LinearGradient {
        LinearGradient(colors: dark
                           ? [Color(white: 0.20), Color(white: 0.07)]
                           : [Color(red: 0.93, green: 0.92, blue: 0.90), Color(red: 0.76, green: 0.74, blue: 0.71)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// A desk with Sfera on it: the island and its bar at the top, a card, and
/// the side panel at the right edge, in the appearance it stands for.
struct SferaDesk: View {
    let dark: Bool

    var body: some View {
        GeometryReader { area in
            let ink = dark ? Color.white : Color.black
            let glass = dark ? Color(white: 0.30) : .white
            ZStack {
                SettingsArt.desk(dark: dark)
                RadialGradient(colors: [SettingsArt.core.opacity(dark ? 0.30 : 0.45), .clear],
                               center: .init(x: 0.2, y: 1), startRadius: 0, endRadius: area.size.width * 0.6)
                VStack(spacing: 3) {
                    Capsule(style: .circular).fill(.black).frame(width: 46, height: 12)
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { index in
                            Circle().fill(index == 1 ? SettingsArt.core : .white.opacity(0.55)).frame(width: 3, height: 3)
                        }
                    }
                    .frame(width: 34, height: 7)
                    .background(Capsule(style: .circular).fill(.black))
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 7)
                VStack(alignment: .leading, spacing: 5) {
                    Capsule(style: .circular).fill(ink.opacity(0.55)).frame(width: 34, height: 3)
                    Capsule(style: .circular).fill(ink.opacity(0.25)).frame(width: 52, height: 3)
                    Capsule(style: .circular).fill(ink.opacity(0.25)).frame(width: 44, height: 3)
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(glass.opacity(dark ? 0.6 : 0.85)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(12)
                VStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { index in
                        Circle().fill(index == 0 ? SettingsArt.core : .white.opacity(0.4)).frame(width: 6, height: 6)
                    }
                }
                .padding(.vertical, 6)
                .frame(width: 13)
                .background(UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6, style: .continuous).fill(.black))
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A window drawn as a small card; the chosen one is lit by the warm core.
struct SferaWindow: View {
    var selected = false

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(LinearGradient(colors: [.white.opacity(selected ? 0.95 : 0.34), .white.opacity(selected ? 0.75 : 0.2)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .topLeading) {
                Capsule(style: .circular).fill(selected ? SettingsArt.core : .black.opacity(0.35))
                    .frame(height: 3).padding(.horizontal, 4).padding(.top, 4)
            }
    }
}
