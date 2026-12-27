// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A section's page as the island draws it. The camera and the scratchpad
/// show a still instead: a preview must never turn the camera on or give a
/// text editor the keyboard.
struct NotchPagePreview: View {
    let module: NotchModule
    let size: CGSize
    @ObservedObject private var notch = NotchService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        switch module {
        case .timer: NotchTimerView(size: size)
        // The island hands these rows their clearing from outside the page.
        case .notifications:
            NotchNotificationsView(size: size).notchBand(trailing: { NotchClearNotificationsButton() })
        case .downloads: NotchDownloadsView(size: size)
        case .calendar: NotchCalendarView(size: size)
        case .controls: NotchControlsView(service: notch, size: size)
        case .music: NotchMusicView(size: size, extrasHeight: notch.geometry.musicExtrasHeight)
        case .clipboard: NotchClipboardView(service: notch, size: size)
        case .captures:
            RecentCapturesView(onClose: nil, notchSize: size).notchBand(trailing: { NotchClearCapturesButton() })
        case .files: NotchFilesView(service: notch)
        case .jarvis: NotchJarvisView(size: size)
        }
    }

}

/// The scratchpad page without its editor: the current note, or the prompt a
/// new one shows, and in the island's row the pads and the note's actions as
/// the page puts them there.
struct NotchScratchpadStill: View {
    @ObservedObject private var pad = ScratchpadService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.notchBand) private var band
    @AppStorage(DefaultsKey.scratchpadTextSize) private var storedTextSize = ScratchpadSupport.defaultTextSize

    var body: some View {
        let text = FeatureStrings.scratchpad(l10n.language)
        Text(pad.text.isEmpty ? text.placeholder : pad.text)
            .font(.system(size: ScratchpadSupport.sanitizedTextSize(storedTextSize)))
            .foregroundStyle(.white.opacity(pad.text.isEmpty ? 0.35 : 0.9))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .modifier(NotchControlSurface(cornerRadius: 12, interactive: false))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchBand(leading: {
                if band.besideCamera {
                    HStack(spacing: 4) {
                        Text(pad.selectedPadName)
                            .font(.settingsBlock)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 7)
                } else {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            let names = pad.pads.isEmpty ? [text.pageTitle] : pad.pads.map(\.name)
                            ForEach(Array(names.prefix(4).enumerated()), id: \.offset) { index, name in
                                tab(name, selected: pad.pads.isEmpty || pad.pads[index].id == pad.selectedPadID)
                            }
                        }
                        Spacer(minLength: 0)
                        glyph("plus")
                    }
                }
            }, trailing: {
                HStack(spacing: 6) {
                    ForEach(["textformat", "eye", "doc.on.doc"], id: \.self) { glyph($0) }
                }
            })
    }

    private func tab(_ name: String, selected: Bool) -> some View {
        HStack(spacing: 4) {
            Text(name)
                .font(.settingsBlock)
                .lineLimit(1)
            if selected {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
        }
        .foregroundStyle(selected ? .white : .white.opacity(0.6))
        .padding(.leading, 10)
        .padding(.trailing, selected ? 8 : 10)
        .frame(height: 22)
        .background(.white.opacity(selected ? 0.14 : 0.05), in: Capsule(style: .circular))
    }

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.settingsBlock)
            .foregroundStyle(.white.opacity(0.55))
            .frame(width: 28, height: 28)
    }
}
