// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The app's plain button outside Settings: a flat capsule, tinted when it is
/// the main action. The height follows the control size.
struct SoftCapsuleButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    private var metrics: (height: CGFloat, font: CGFloat, inset: CGFloat) {
        switch controlSize {
        case .mini: return (22, 10.5, 9)
        case .small: return (28, 11.5, 12)
        case .large, .extraLarge: return (32, 13, 16)
        default: return (30, 12, 12)
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let tint = configuration.role == .destructive ? Color.red : .accentColor
        configuration.label
            .font(.system(size: metrics.font, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(prominent ? Color.white : configuration.role == .destructive ? .red : .primary)
            .padding(.horizontal, metrics.inset)
            .frame(minHeight: metrics.height)
            .background(prominent ? tint.opacity(configuration.isPressed ? 0.75 : 0.95)
                        : Color.primary.opacity(configuration.isPressed ? 0.18 : 0.1), in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
    }
}

extension ButtonStyle where Self == SoftCapsuleButtonStyle {
    static var soft: SoftCapsuleButtonStyle { SoftCapsuleButtonStyle() }
    static var softProminent: SoftCapsuleButtonStyle { SoftCapsuleButtonStyle(prominent: true) }
}
