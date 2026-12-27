// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// The action capsule as it opens, to arrange: click an action to change it,
/// drag it to another place, "+" adds one.
struct CapsuleMenuCanvas: View {
    let items: [RadialMenuItem]
    let tint: Color
    let text: RadialMenuFeatureStrings
    let submenu: RadialMenuItem?
    let canAdd: Bool
    let onSelect: (RadialMenuItem) -> Void
    let onSwap: (RadialMenuItem, RadialMenuItem) -> Void
    let onRemove: (RadialMenuItem) -> Void
    let onOpenSubmenu: (RadialMenuItem) -> Void
    let onBack: () -> Void
    let onAdd: () -> Void
    let onReset: (() -> Void)?

    @State private var hovered: Int?
    @State private var dragged: Int?
    @State private var shift: CGFloat = 0
    @State private var asksReset = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let height: CGFloat = 176

    var body: some View {
        GeometryReader { area in
            // Twelve actions still fit: the capsule is drawn smaller then.
            let cells = items.count + (submenu == nil ? 0 : 1) + (canAdd ? 1 : 0)
            let scale = min(1, (area.size.width - 40) / CapsuleMenuLayout.width(cells: cells))
            capsule(cells: cells, scale: scale)
                .scaleEffect(scale)
                .frame(width: area.size.width, height: area.size.height)
        }
        .frame(height: height)
        .background {
            ZStack {
                SettingsArt.desk(dark: true)
                RadialGradient(colors: [tint.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 260)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let onReset {
                Button(text.resetActionsButton) { asksReset = true }
                    .buttonStyle(.settings)
                    .padding(10)
                    .confirmationDialog(text.resetActionsConfirm, isPresented: $asksReset, titleVisibility: .visible) {
                        Button(text.resetActionsConfirm, role: .destructive, action: onReset)
                    } message: {
                        Text(text.resetActionsConfirmMessage)
                    }
            }
        }
        .overlay(alignment: .bottom) {
            Text(caption).font(.settingsBlock).foregroundStyle(.white.opacity(hovered == nil ? 0.5 : 0.9))
                .lineLimit(1)
                .padding(.bottom, 16)
        }
        .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private var caption: String {
        if let index = dragged ?? hovered, items.indices.contains(index) { return items[index].displayName(text) }
        if let submenu { return submenu.displayName(text) }
        return items.isEmpty ? text.emptyCaption : " "
    }

    private func capsule(cells: Int, scale: CGFloat) -> some View {
        HStack(spacing: CapsuleMenuLayout.gap) {
            if submenu != nil {
                Button(action: onBack) { chip(lit: false) { Image(systemName: "chevron.backward").font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary) } }
                    .buttonStyle(.plain).help(text.backButton).accessibilityLabel(text.backButton)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let lit = hovered == index || dragged == index
                chip(lit: lit) { CapsuleMenuIcon(item: item, lit: lit, size: 30) }
                    .scaleEffect(lit ? 1.08 : 1)
                    .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.75), value: lit)
                    .offset(x: dragged == index ? shift : 0)
                    .zIndex(dragged == index ? 1 : 0)
                    .onHover { inside in
                        guard dragged == nil else { return }
                        if inside { hovered = index } else if hovered == index { hovered = nil }
                    }
                    .gesture(drag(index, scale: scale))
                    .contextMenu {
                        Button(text.actionLabel) { onSelect(item) }
                        if item.kind == .submenu { Button(text.editActionsButton) { onOpenSubmenu(item) } }
                        Divider()
                        Button(text.deleteButton, role: .destructive) { onRemove(item) }
                    }
                    .help(item.displayName(text))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.displayName(text))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onSelect(item) }
            }
            if canAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: CapsuleMenuLayout.chip, height: CapsuleMenuLayout.chip)
                        .overlay(Circle().strokeBorder(.white.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain).help(text.addButton).accessibilityLabel(text.addButton)
            }
        }
        .frame(width: CapsuleMenuLayout.width(cells: cells), height: CapsuleMenuLayout.height)
        .background(Capsule(style: .circular).fill(.black.opacity(0.55)))
        .overlay(Capsule(style: .circular).strokeBorder(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
        .fixedSize()
    }

    private func chip<Icon: View>(lit: Bool, @ViewBuilder _ icon: () -> Icon) -> some View {
        icon()
            .frame(width: CapsuleMenuLayout.chip, height: CapsuleMenuLayout.chip)
            .background(Circle().fill(lit ? AnyShapeStyle(tint) : AnyShapeStyle(.white.opacity(0.12))))
            .overlay(Circle().strokeBorder(.white.opacity(lit ? 0.4 : 0.14), lineWidth: 1))
            .contentShape(Circle())
    }

    private func drag(_ index: Int, scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard dragged != nil || abs(value.translation.width) > 6 else { return }
                dragged = index
                shift = value.translation.width / scale
            }
            .onEnded { value in
                defer { dragged = nil; shift = 0 }
                guard dragged != nil else {
                    if hypot(value.translation.width, value.translation.height) <= 6 { onSelect(items[index]) }
                    return
                }
                let steps = Int((value.translation.width / scale / (CapsuleMenuLayout.chip + CapsuleMenuLayout.gap)).rounded())
                let target = min(max(index + steps, 0), items.count - 1)
                guard target != index, items.indices.contains(index) else { return }
                withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8)) { onSwap(items[index], items[target]) }
            }
    }
}
