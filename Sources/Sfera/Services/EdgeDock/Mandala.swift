// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

// MARK: - Look

enum MandalaStyle {
    static let sun = Color(red: 1, green: 0.58, blue: 0.2)
}

/// The place the mandala is made for, and how far it shrinks where the
/// columns leave it less room.
enum MandalaLayout {
    static let size = CGSize(width: 920, height: 1056)
    /// Smaller than this it could not be read, and is not shown.
    static let least: CGFloat = 0.5

    static func scale(in room: CGSize) -> CGFloat { min(1, room.width / size.width, room.height / size.height) }
}

/// A glass circle holding words.
struct MandalaDisc: ViewModifier {
    let size: CGFloat
    let lift: Double
    let rim: Double
    func body(content: Content) -> some View {
        content
            .frame(width: size, height: size)
            .background {
                ZStack {
                    AlertCardBackground(shape: RoundedRectangle(cornerRadius: size / 2, style: .circular), soft: true)
                    Circle().fill(.white.opacity(lift))
                }
            }
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(rim), .white.opacity(rim * 0.45)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .contentShape(Circle())
    }
}
