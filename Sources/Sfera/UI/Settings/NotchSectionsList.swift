// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI
import UniformTypeIdentifiers

/// One list for what the island holds: the order here is the order in the
/// bar under it, and a switch puts a section in or takes it out.
struct NotchSectionsList: View {
    @Binding var selected: NotchQuickAction
    /// Watched, so a change made elsewhere shows here.
    @AppStorage(DefaultsKey.notchBarItems) private var items = ""
    @AppStorage(DefaultsKey.notchHiddenModules) private var hidden = ""
    @AppStorage(DefaultsKey.notchModuleOrder) private var order = ""
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @State private var dragged: NotchQuickAction?

    private var ru: Bool { l10n.language == .ru }

    private var buttons: [NotchQuickAction] {
        // A control that only opens a section is left out: the section itself is in the list.
        [.explore] + NotchControlItem.allCases.filter { !$0.isLevel && ![.music, .timer, .calendar].contains($0) }
            .map(NotchQuickAction.control)
    }

    var body: some View {
        let on = NotchSectionBar.actions(), off = NotchSectionBar.left()
        let full = NotchSectionBar.chosen().count >= NotchSectionBar.limit
        let free = buttons.filter { $0.isAvailable() && !on.contains($0) }
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(ru ? "В острове" : "In the island").font(.headline)
                SettingsInfoIcon(text: ru
                    ? "Порядок здесь такой же, как в полосе под островом. Перетащите строку, чтобы поменять место. Нажмите на строку, чтобы настроить раздел."
                    : "The order is the bar’s own. Drag a row to move it. Click a row to set the section up.")
                Spacer(minLength: 4)
                Menu {
                    ForEach(free) { action in
                        Button { put(action, on: true) } label: { Label(action.title(l10n), systemImage: action.symbol) }
                    }
                } label: { Image(systemName: "plus") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .menuIndicator(.hidden)
                    .disabled(free.isEmpty || full)
                    .help(ru ? "Добавить быструю кнопку" : "Add a quick button")
                    .accessibilityLabel(ru ? "Добавить быструю кнопку" : "Add a quick button")
            }
            .padding(.horizontal, 8)
            .frame(height: SettingsMetrics.row)
            ForEach(on) { row($0, on: true, last: on.count == 1) }
            if !off.isEmpty {
                Text(ru ? "Выключены" : "Off").font(.settingsText).foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.top, 10).frame(height: 34)
                ForEach(off) { row(.module($0), on: false, last: false, full: full && !NotchSectionBar.chosen().contains(.module($0))) }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, SettingsMetrics.cardPadding)
        .background(SettingsCardBackground(cornerRadius: SettingsMetrics.corner))
        .animation(.smooth(duration: 0.2), value: on)
    }

    private func row(_ action: NotchQuickAction, on: Bool, last: Bool, full: Bool = false) -> some View {
        let usable = on || isUsable(action)
        let name = action.title(l10n)
        return HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary).frame(width: 12).opacity(on ? 1 : 0)
            Image(systemName: action.symbol).font(.settingsBlock).frame(width: 20)
                .foregroundStyle(on ? Color.primary : .secondary)
            Text(name).font(.system(size: 13, weight: selected == action ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(on ? Color.primary : .secondary)
            Spacer(minLength: 4)
            Toggle(name, isOn: Binding { on } set: { put(action, on: $0) })
                .labelsHidden().toggleStyle(PanelSwitchStyle())
                .disabled(!usable || last || full)
                .help(full ? (ru ? "В полосе уже \(NotchSectionBar.limit) кнопок. Уберите одну, чтобы включить раздел."
                                 : "The bar already holds \(NotchSectionBar.limit) buttons. Take one out first.") : "")
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(Capsule(style: .circular).fill(selected == action ? Color.settingsAccent.opacity(0.16) : .clear))
        .contentShape(Rectangle())
        .onTapGesture { selected = action }
        .opacity(dragged == action ? 0.4 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: ru ? "Настроить" : "Set up") { selected = action }
        .accessibilityAction(named: ru ? "Выше" : "Move up") { step(action, by: -1) }
        .accessibilityAction(named: ru ? "Ниже" : "Move down") { step(action, by: 1) }
        .modifier(NotchSectionDrag(action: action, enabled: on, dragged: $dragged, move: move))
    }

    /// A section whose feature is not installed has nothing to switch on.
    private func isUsable(_ action: NotchQuickAction) -> Bool {
        if case .module(let module) = action { return module.isAvailable() }
        return action.isAvailable()
    }

    private func put(_ action: NotchQuickAction, on: Bool) {
        NotchSectionBar.set(action, on: on)
        if on { selected = action } else if case .control = action { selected = NotchSectionBar.actions().first ?? selected }
        NotchService.shared.syncWithPreferences()
    }

    private func move(_ action: NotchQuickAction, to other: NotchQuickAction) {
        NotchSectionBar.move(action, to: other)
        NotchService.shared.syncWithPreferences()
    }

    private func step(_ action: NotchQuickAction, by offset: Int) {
        let list = NotchSectionBar.actions()
        guard let index = list.firstIndex(of: action), list.indices.contains(index + offset) else { return }
        move(action, to: list[index + offset])
    }
}

private struct NotchSectionDrag: ViewModifier {
    let action: NotchQuickAction
    let enabled: Bool
    @Binding var dragged: NotchQuickAction?
    let move: (NotchQuickAction, NotchQuickAction) -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .onDrag { dragged = action; SettingsDrag.whenReleased { dragged = nil }; return NSItemProvider(object: action.id as NSString) }
                .onDrop(of: [.text], delegate: Target(action: action, dragged: $dragged, move: move))
        } else { content }
    }

    private struct Target: DropDelegate {
        let action: NotchQuickAction
        @Binding var dragged: NotchQuickAction?
        let move: (NotchQuickAction, NotchQuickAction) -> Void

        func dropEntered(info: DropInfo) { if let dragged, dragged != action { move(dragged, action) } }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
        func performDrop(info: DropInfo) -> Bool { dragged = nil; return true }
    }
}
