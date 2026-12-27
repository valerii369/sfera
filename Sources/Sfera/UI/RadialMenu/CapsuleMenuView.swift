// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The action capsule at the pointer: the actions in one row on glass, a
/// light that glides to the pointed one and its name above.
struct CapsuleMenuView: View {
    @ObservedObject private var service = RadialMenuService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private typealias Layout = CapsuleMenuLayout
    private var text: RadialMenuFeatureStrings { FeatureStrings.radialMenu(l10n.language) }
    private var items: [RadialMenuItem] { service.stack.last ?? [] }
    private var hasBack: Bool { service.stack.count > 1 }
    private var cells: Int { items.count + (hasBack ? 1 : 0) }
    private var tint: Color { service.activeProfile?.color.color(for: scheme) ?? .accentColor }

    /// The lit cell, the way back included.
    private var litCell: Int? {
        if service.backPointed { return 0 }
        return service.highlightedIndex.map { $0 + (hasBack ? 1 : 0) }
    }

    private func name(_ item: RadialMenuItem) -> String {
        item.displayName(text, nowPlayingState: service.nowPlayingState)
    }

    private var caption: String? {
        if service.backPointed { return text.backButton }
        if let index = service.highlightedIndex, items.indices.contains(index) { return name(items[index]) }
        if hasBack, let parent = service.trail.last { return parent.isEmpty ? text.kindSubmenu : parent }
        return nil
    }

    var body: some View {
        ZStack {
            CapsuleMenuGlass()
                .frame(width: Layout.width(cells: cells), height: Layout.height)
                .shadow(color: .black.opacity(scheme == .light ? 0.22 : 0.5), radius: 22, y: 9)
            glow
            row.id(service.stack.count)
            label
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The whole window takes the click; the service decides by the place.
        .contentShape(Rectangle())
        .onTapGesture { service.activatePointer() }
        .scaleEffect(service.visible || reduceMotion ? 1 : 0.88)
        .animation(reduceMotion ? nil : (service.visible ? .spring(response: 0.27, dampingFraction: 0.84) : .easeIn(duration: 0.13)),
                   value: service.visible)
        .accessibilityLabel(text.pageTitle)
    }

    /// The light under the pointed action: it glides from one to the next.
    private var glow: some View {
        Capsule(style: .circular)
            .fill(LinearGradient(colors: [tint.opacity(scheme == .light ? 0.22 : 0.34), tint.opacity(0.08)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: Layout.chip + Layout.gap + 4, height: Layout.height - 8)
            .offset(x: Layout.offset(cell: litCell ?? cells / 2, of: cells))
            .opacity(litCell == nil ? 0 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.84), value: litCell)
    }

    private var row: some View {
        ZStack {
            if hasBack {
                CapsuleMenuChip(lit: service.backPointed, tint: tint, at: Layout.offset(cell: 0, of: cells),
                                delay: 0, open: service.visible) {
                    Image(systemName: "chevron.backward").font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(service.backPointed ? .white : .secondary)
                }
                .accessibilityLabel(text.backButton)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let cell = index + (hasBack ? 1 : 0)
                let lit = service.highlightedIndex == index
                CapsuleMenuChip(lit: lit, tint: tint, at: Layout.offset(cell: cell, of: cells),
                                delay: 0.17 * Double(index) / Double(max(items.count - 1, 1)), open: service.visible) {
                    CapsuleMenuIcon(item: item, lit: lit, size: 30, nowPlaying: service.nowPlayingState)
                }
                .accessibilityLabel(name(item))
            }
        }
    }

    @ViewBuilder private var label: some View {
        ZStack {
            if let caption {
                Text(caption)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 13)
                    .frame(height: Layout.nameHeight)
                    .background(CapsuleMenuGlass())
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                    .id(caption)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .offset(y: -(Layout.height + Layout.nameHeight) / 2 - Layout.nameGap)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: caption)
        .allowsHitTesting(false)
    }
}

/// The capsule's glass, lit from above.
private struct CapsuleMenuGlass: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(DefaultsKey.liquidGlassEnabled) private var liquidGlass = false

    var body: some View {
        material
            .overlay(Capsule(style: .circular).strokeBorder(PanelSurface.rimHighlight(for: scheme), lineWidth: 1.2))
            .overlay(Capsule(style: .circular).strokeBorder(PanelSurface.border(for: scheme), lineWidth: 0.8))
    }

    @ViewBuilder private var material: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), liquidGlass, !reduceTransparency {
            Color.clear
                .glassEffect(.regular, in: Capsule(style: .circular))
                .overlay(Capsule(style: .circular).fill(PanelSurface.baseFill(for: scheme).opacity(scheme == .light ? 0.35 : 0.45)))
        } else {
            plain
        }
#else
        plain
#endif
    }

    private var plain: some View {
        Capsule(style: .circular).fill(.regularMaterial).overlay(Capsule(style: .circular).fill(PanelSurface.baseFill(for: scheme)))
    }
}

/// One action's round button. It flies out of the middle as the capsule
/// opens and gathers back as it closes.
private struct CapsuleMenuChip<Icon: View>: View {
    let lit: Bool
    let tint: Color
    let at: CGFloat
    let delay: Double
    let open: Bool
    @ViewBuilder let icon: Icon
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        let shown = settled || reduceMotion
        ZStack {
            Circle()
                .fill(lit ? AnyShapeStyle(tint) : AnyShapeStyle(PanelSurface.raisedFill(for: scheme)))
                .overlay(Circle().strokeBorder(lit ? .white.opacity(0.35) : PanelSurface.raisedBorder(for: scheme), lineWidth: 0.8))
                .shadow(color: lit ? tint.opacity(0.45) : PanelSurface.raisedShadow(for: scheme), radius: lit ? 12 : 4, y: lit ? 4 : 2)
            icon
        }
        .frame(width: CapsuleMenuLayout.chip, height: CapsuleMenuLayout.chip)
        .scaleEffect(lit && !reduceMotion ? 1.1 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72), value: lit)
        .scaleEffect(shown ? 1 : 0.35)
        .opacity(shown ? 1 : 0)
        .offset(x: shown ? at : at * 0.25)
        .onAppear { settle(open) }
        .onChange(of: open) { _, now in settle(now) }
    }

    private func settle(_ now: Bool) {
        guard !reduceMotion else { settled = now; return }
        withAnimation(now ? .spring(response: 0.36, dampingFraction: 0.75).delay(delay)
                          : .easeIn(duration: 0.1).delay(delay * 0.25)) { settled = now }
    }
}

/// An action's picture: its own, the app's or the file's, or a symbol.
struct CapsuleMenuIcon: View {
    let item: RadialMenuItem
    let lit: Bool
    let size: CGFloat
    var nowPlaying: RadialNowPlayingState?

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: item.mediaKey == .nowPlaying ? "music.note" : item.effectiveSymbolName)
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(lit ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
    }

    private var image: NSImage? {
        if item.mediaKey == .nowPlaying {
            guard case let .playing(snapshot)? = nowPlaying else { return nil }
            return RadialNowPlayingApplication.icon(for: snapshot)
        }
        if item.symbolName.isEmpty, let own = RadialMenuIconStore.customIcon(for: item) { return own }
        return item.usesFileIcon ? RadialMenuIconStore.fileIcon(for: item.payload) : nil
    }
}
