// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import UniformTypeIdentifiers

/// Arranges the menu bar panel against a miniature of it: one row per
/// section with its icon, what it shows and a switch, dragged into the order
/// the panel's tabs follow. The miniature redraws from the same saved order
/// and visibility keys the live panel observes, so what it shows is what
/// the next click on the menu bar icon opens. Pointing at a row lights its
/// tab in the miniature, which is how an icon gets its name.
struct PanelLayoutEditor: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var order: [PanelSectionID] = PanelLayout.order
    @State private var dragging: PanelSectionID?
    @State private var selected: PanelSectionID?
    @State private var hovered: PanelSectionID?
    /// Bumped whenever a section is shown or hidden so the miniature and the
    /// "can't hide the last one" guard recompute.
    @State private var visibilityChanges = 0

    private var text: GeneralSettingsStrings { FeatureStrings.generalSettings(l10n.language) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 18) {
                rows
                    .frame(minWidth: 280, idealWidth: 320, maxWidth: .infinity)
                miniature
            }
            VStack(alignment: .leading, spacing: 16) {
                rows
                miniature
            }
        }
        .onAppear { order = PanelLayout.order }
    }

    /// The picture with its one-line caption under it.
    private var miniature: some View {
        PanelPicture(sections: visibleSections, active: previewSection) { id in
            selected = id
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: visibleSections)
        .help(text.panelReorderHint)
        .frame(width: PanelPicture.width)
    }

    private var rows: some View {
        let ids = editableOrder
        return VStack(spacing: 0) {
            ForEach(ids) { id in
                PanelSectionRow(id: id,
                                title: id.title(l10n.s),
                                description: id.description(text),
                                isActive: previewSection == id,
                                isHovered: hovered == id,
                                isDragging: dragging == id,
                                // Keep at least one section visible.
                                canHide: visibleSections.count > 1,
                                dragProvider: {
                                    dragging = id
                                    SettingsDrag.whenReleased { dragging = nil }
                                    return NSItemProvider(object: id.rawValue as NSString)
                                },
                                onSelect: { selected = id },
                                onHover: { inside in
                                    if inside {
                                        hovered = id
                                    } else if hovered == id {
                                        hovered = nil
                                    }
                                },
                                onVisibilityChange: { visibilityChanges += 1 })
                    .onDrop(of: [UTType.text],
                            delegate: PanelOrderDropDelegate(target: id, order: $order, dragging: $dragging))
            }
        }
    }

    private var editableOrder: [PanelSectionID] {
        order.filter(\.isAvailable)
    }

    /// The tabs the panel would show right now, in order.
    private var visibleSections: [PanelSectionID] {
        _ = visibilityChanges
        return editableOrder.filter(PanelLayout.isVisibleInPanel)
    }

    /// The tab the miniature opens: the row under the pointer, else the one
    /// last clicked, else the panel's own first tab. A hidden section has no
    /// tab to open, so it falls through.
    private var previewSection: PanelSectionID? {
        let visible = visibleSections
        return [hovered, selected].compactMap { $0 }.first { visible.contains($0) } ?? visible.first
    }
}

private extension PanelSectionID {
    func description(_ text: GeneralSettingsStrings) -> String {
        switch self {
        case .keepAwake: return text.sectionKeepAwake
        case .mixer: return text.sectionMixer
        case .system: return text.sectionSystem
        case .network: return text.sectionNetwork
        case .disk: return text.sectionDisks
        case .power: return text.sectionPower
        case .utilities: return text.sectionUtilities
        case .controls: return text.sectionControls
        case .wallpaper: return FeatureStrings.wallpaper(L10n.shared.language).panelDescription
        case .edgeLight: return FeatureStrings.edgeLight(L10n.shared.language).hubDescription
        }
    }
}

/// One section of the panel: drag handle, icon, name, what it shows, and the
/// switch backed by that section's own visibility key so the live panel
/// updates immediately.
private struct PanelSectionRow: View {
    let id: PanelSectionID
    let title: String
    let description: String
    let isActive: Bool
    let isHovered: Bool
    let isDragging: Bool
    let canHide: Bool
    let dragProvider: () -> NSItemProvider
    let onSelect: () -> Void
    let onHover: (Bool) -> Void
    let onVisibilityChange: () -> Void
    @AppStorage private var shown: Bool

    init(id: PanelSectionID, title: String, description: String, isActive: Bool, isHovered: Bool,
         isDragging: Bool, canHide: Bool, dragProvider: @escaping () -> NSItemProvider,
         onSelect: @escaping () -> Void, onHover: @escaping (Bool) -> Void,
         onVisibilityChange: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.description = description
        self.isActive = isActive
        self.isHovered = isHovered
        self.isDragging = isDragging
        self.canHide = canHide
        self.dragProvider = dragProvider
        self.onSelect = onSelect
        self.onHover = onHover
        self.onVisibilityChange = onVisibilityChange
        _shown = AppStorage(wrappedValue: id.shownByDefault, id.visibilityKey)
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14)
                Image(systemName: id.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(shown ? Color.primary : Color.secondary)
                    .frame(width: 20)
                SettingsRows {
                    Text(title)
                                                .foregroundStyle(shown ? .primary : .secondary)
                    SettingsNote(description)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onDrag(dragProvider)
            Toggle(title, isOn: $shown)
                .labelsHidden()
                .toggleStyle(PanelSwitchStyle())
                .controlSize(.small)
                .disabled(shown && !canHide)
                .onChange(of: shown) { _, _ in onVisibilityChange() }
        }
        .padding(.vertical, 3)
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .background(rowFill, in: Capsule(style: .circular))
        .contentShape(Rectangle())
        .opacity(isDragging ? 0.45 : 1)
        .onHover(perform: onHover)
        .onTapGesture(perform: onSelect)
    }

    private var rowFill: Color {
        if isActive { return Color.settingsAccent.opacity(0.10) }
        return isHovered ? Color.primary.opacity(0.04) : Color.clear
    }
}

private struct PanelOrderDropDelegate: DropDelegate {
    let target: PanelSectionID
    @Binding var order: [PanelSectionID]
    @Binding var dragging: PanelSectionID?

    func dropEntered(info: DropInfo) {
        guard let dragging,
              dragging != target,
              let from = order.firstIndex(of: dragging),
              let to = order.firstIndex(of: target) else { return }

        withAnimation(.easeInOut(duration: 0.12)) {
            order.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
        PanelLayout.setOrder(order)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        PanelLayout.setOrder(order)
        return true
    }
}
