// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchFilesView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var shelf = ShelfService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var shareAnchor = ShelfSharePickerAnchor.Anchor()

    private var showsTiles: Bool {
        !shelf.items.isEmpty
    }

    var body: some View {
        VStack(spacing: NotchLayout.rowSpacing) {
            if shelf.items.isEmpty {
                NotchEmptyView(symbol: "tray.and.arrow.down", message: FeatureStrings.notch(l10n.language).dropHint)
                    .frame(maxHeight: .infinity)
                    .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 0.75, dash: [4, 5])) }
            } else {
                ShelfTilesView(items: shelf.visibleItems,
                               contentRevision: shelf.contentRevision,
                               selection: shelf.selection,
                               expandedBatches: shelf.expandedBatches,
                               pinnedIDs: shelf.pinnedIDs,
                               revealID: shelf.revealTargetID,
                               revealSerial: shelf.addSerial,
                               sideways: true)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The shelf's hint and its actions sit in the island's top row, so the
        // tiles take the whole page.
        .notchBand(leading: {
            if showsTiles {
                shelfHint
            }
        }, trailing: {
            if showsTiles { shelfActions }
        })
    }

    // A sheet dims the window's transparent margins. A native menu keeps the
    // explicit confirmation beside its trigger and uses the existing menu tracking.
    private var clearMenu: some View {
        Menu {
            Button(l10n.s.shelfClearAll, role: .destructive) { shelf.clear() }
            Button(l10n.s.uninstallerCancel, role: .cancel) {}
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 28, height: 28)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(l10n.s.shelfClearAll)
        .accessibilityLabel(l10n.s.shelfClearAll)
    }

    /// Two lines of quiet guidance, or how many tiles are selected.
    @ViewBuilder private var shelfHint: some View {
        if shelf.selection.isEmpty {
            Text(l10n.s.shelfHint)
                .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                .help(l10n.s.shelfHint)
        } else {
            Text(String(format: l10n.s.shelfSelectedFormat, shelf.selection.count))
                .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var shelfActions: some View {
        HStack(spacing: 6) {
            NotchIconButton(symbol: "square.and.arrow.up", title: l10n.s.shelfActionShare) {
                shareAnchor.present(shelf.fileURLsForActions())
            }
            .background(ShelfSharePickerAnchor(anchor: shareAnchor))
            .disabled(!shelf.hasFilesForActions)
            // The shelf's trash takes the selection first, the whole
            // shelf only when nothing is selected.
            if shelf.selection.isEmpty {
                clearMenu
            } else {
                NotchIconButton(symbol: "trash.fill", title: l10n.s.shelfRemoveSelected) {
                    shelf.removeItems(Array(shelf.selection))
                }
            }
        }
    }

}
