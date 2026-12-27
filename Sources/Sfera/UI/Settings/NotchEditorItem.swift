// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct NotchEditorItem: View {
    let symbol: String
    let title: String
    @Binding var included: Bool
    var selected = false
    var available = true
    var unavailableReason: String? = nil
    var unavailableAction: (() -> Void)? = nil
    /// Keeps a card as tall as a neighbour that explains why it is off.
    var reservesReason = false
    let select: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    /// Glass build: one even tile, the title on one line, the reason in the
    /// hover bubble rather than three lines of small print.
    private var glass: Bool { PanelSurface.usesOwnWindow && colorScheme == .dark }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button {
                if available { select() } else { unavailableAction?() }
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                        .foregroundStyle(included && available ? Color.settingsAccent : .secondary)
                    if glass {
                        // The tile has room for two lines; a shorter name
                        // stands in the middle with its picture.
                        Text(title).font(.settingsBlock)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    } else {
                        Text(title).font(.system(size: 11, weight: .medium)).lineLimit(2)
                            .multilineTextAlignment(.center).frame(height: 28)
                    }
                    if !glass, unavailableReason != nil || reservesReason {
                        // A fixed area leaves every card in a row the same height;
                        // the full reason is also in the tooltip.
                        Text(unavailableReason ?? " ").font(.caption2)
                            .foregroundStyle(unavailableAction == nil ? Color.secondary : Color.settingsAccent)
                            .multilineTextAlignment(.center).lineLimit(3, reservesSpace: true)
                            .accessibilityHidden(unavailableReason == nil)
                    }
                }.frame(maxWidth: .infinity, minHeight: glass ? 64 : 76).padding(10)
                    .opacity(glass && !available ? 0.55 : 1)
                    .background(selected ? Color.settingsAccent.opacity(0.10) : Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: glass ? 16 : 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: glass ? 16 : 12, style: .continuous).strokeBorder(selected ? Color.settingsAccent.opacity(0.55) : .clear, lineWidth: 1) }
            }.buttonStyle(.plain).disabled(!available && unavailableAction == nil)
                .accessibilityAddTraits(selected ? .isSelected : [])
            Button {
                if available { included.toggle() } else { unavailableAction?() }
            } label: {
                Image(systemName: !available ? (unavailableAction == nil ? "minus.circle" : "arrow.up.right.circle")
                      : included ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 15)).foregroundStyle(included && available ? Color.settingsAccent : .secondary)
                    .frame(width: 28, height: 28).contentShape(Circle())
            }.buttonStyle(.plain).disabled(!available && unavailableAction == nil)
                .accessibilityLabel(!available ? unavailableReason ?? title : title)
                .accessibilityAddTraits(included && available ? .isSelected : [])
        }
        .help(glass ? "" : unavailableReason ?? title)
        .settingsHoverNote(glass ? unavailableReason : nil)
    }
}
