// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The menu bar's corner of the screen with the panel open under Sfera's
/// mark: the tabs in their order, the open one with its name. A tab can be
/// clicked to look at it.
struct PanelPicture: View {
    let sections: [PanelSectionID]
    let active: PanelSectionID?
    let onSelect: (PanelSectionID) -> Void
    @ObservedObject private var l10n = L10n.shared

    static let width: CGFloat = 252
    private let gap: CGFloat = 8

    var body: some View {
        VStack(alignment: .trailing, spacing: gap) {
            menuBar
            panel
        }
        .padding(10)
        .frame(width: Self.width)
        .background {
            ZStack {
                SettingsArt.desk(dark: true)
                RadialGradient(colors: [SettingsArt.core.opacity(0.28), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: Self.width)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
    }

    private var menuBar: some View {
        HStack(spacing: 9) {
            Spacer(minLength: 0)
            Image(systemName: "wifi").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            if PowerSampler.hasInternalBattery {
                Image(systemName: "battery.75").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            MenuBarGlyph()
                .frame(width: 18, height: 14)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(Capsule(style: .circular).fill(SettingsArt.core.opacity(0.32)))
        }
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .frame(height: 28)
        .background(Capsule(style: .circular).fill(.black.opacity(0.72)))
        .accessibilityHidden(true)
    }

    private var panel: some View {
        VStack(spacing: gap) {
            tabs
            openTab
            HStack(spacing: 6) {
                foot("gearshape")
                foot("power")
            }
            .accessibilityHidden(true)
        }
        .padding(gap)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.black.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(sections) { id in
                let on = id == active
                Button { onSelect(id) } label: {
                    Image(systemName: id.symbolName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(on ? SettingsArt.core : .white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .background(Capsule(style: .circular).fill(.white.opacity(on ? 0.14 : 0)))
                        .contentShape(Capsule(style: .circular))
                }
                .buttonStyle(.plain)
                .help(id.title(l10n.s))
                .accessibilityLabel(id.title(l10n.s))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule(style: .circular).fill(.white.opacity(0.07)))
    }

    private var openTab: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let active {
                Text(active.title(l10n.s))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            line(1, SettingsArt.core.opacity(0.75), part: 0.6)
            line(1, .white.opacity(0.4), part: 0.35)
            line(1, .white.opacity(0.4), part: 0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.white.opacity(0.07)))
        .accessibilityHidden(true)
    }

    private func line(_ width: CGFloat, _ color: Color, part: CGFloat) -> some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Capsule(style: .circular).fill(.white.opacity(0.10))
                Capsule(style: .circular).fill(color).frame(width: area.size.width * part)
            }
        }
        .frame(height: 5)
    }

    private func foot(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(.white.opacity(0.6))
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .background(Capsule(style: .circular).fill(.white.opacity(0.07)))
    }
}
