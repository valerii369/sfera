// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

enum NotchSettingsTab: CaseIterable {
    /// What the island holds, how it looks, what it shows closed, how it opens.
    case sections, look, closed, opening
}

/// The Dynamic Island page's tabs, with the button that opens the island.
/// Four tab names can need more room than the narrowest window leaves the
/// page in longer languages, and a page wider than its column is centered and
/// cut on both sides, under the sidebar. The segments give way to a menu
/// whenever they don't fit beside the button.
struct NotchSettingsTabRow: View {
    @Binding var tab: NotchSettingsTab
    let language: AppLanguage
    let canOpen: Bool
    let open: () -> Void

    var body: some View {
        let text = FeatureStrings.notch(language)
        HStack {
            ViewThatFits(in: .horizontal) {
                SettingsSegmented(FeatureStrings.notch(language).title, selection: $tab) { options }
                    .labelsHidden()
                picker.pickerStyle(.menu)
            }
            Button(action: open) { Image(systemName: "arrow.up.forward.app") }
                .buttonStyle(.settings).disabled(!canOpen).help(text.open).accessibilityLabel(text.open)
        }
    }

    private var picker: some View {
        Picker(FeatureStrings.notch(language).title, selection: $tab) { options }
            .labelsHidden()
    }

    @ViewBuilder private var options: some View {
        let ru = language == .ru
        Text(ru ? "Разделы" : "Sections").tag(NotchSettingsTab.sections)
        Text(ru ? "Вид" : "Look").tag(NotchSettingsTab.look)
        Text(ru ? "Закрытый остров" : "Closed").tag(NotchSettingsTab.closed)
        Text(ru ? "Открытие" : "Opening").tag(NotchSettingsTab.opening)
    }
}
