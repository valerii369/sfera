// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Advanced page: a clean way to reset every permission the app holds, and a
/// full self-uninstall. Both actions are confirmation-gated and scoped entirely
/// to this app (see `SelfUninstall`).
struct AdvancedSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @State private var showClearConfirm = false
    @State private var showUninstallConfirm = false
    @State private var uninstallFailed = false
    @State private var uninstallFailedBody = ""
    @State private var working = false
    @State private var cleared: Bool?
    @State private var exported: Bool?
    @State private var importFailed = false
    @State private var pendingImport: [String: Any]?
    @State private var showImportConfirm = false

    private var backup: BackupFeatureStrings {
        FeatureStrings.backup(l10n.language)
    }

    var body: some View {
        SettingsForm(l10n.language == .ru ? "Данные и сброс" : "Data and reset") {
            DataCopiesCard(ru: l10n.language == .ru)
            TransferCard(ru: l10n.language == .ru)
            StatsResetCard(ru: l10n.language == .ru)
            SettingsSection(backup.title) {
                SettingsNote(backup.description)
                HStack(spacing: 10) {
                    Button {
                        importFailed = false
                        exported = SettingsBackup.runExportPanel()
                    } label: {
                        Label(backup.exportButton, systemImage: "square.and.arrow.up")
                    }
                    Button {
                        exported = nil
                        importFailed = false
                        guard let url = SettingsBackup.runImportPanel() else { return }
                        if let settings = SettingsBackup.readSettings(at: url) {
                            pendingImport = settings
                            showImportConfirm = true
                        } else {
                            importFailed = true
                        }
                    } label: {
                        Label(backup.importButton, systemImage: "square.and.arrow.down")
                    }
                }
                if exported == true {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(backup.exported).font(.settingsSmall).foregroundStyle(.green)
                    }
                } else if exported == false {
                    Text(backup.exportFailed)
                        .font(.settingsSmall)
                        .foregroundStyle(.orange)
                }
                if importFailed {
                    Text(backup.invalidFile)
                        .font(.settingsSmall)
                        .foregroundStyle(.orange)
                }
            }

            SettingsSection(l10n.s.advancedResetSection) {
                SettingsNote(l10n.s.advancedResetDescription)
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label(l10n.s.advancedClearButton, systemImage: "lock.slash")
                }
                .disabled(working)
                if cleared == true {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text(l10n.s.advancedCleared).font(.settingsSmall).foregroundStyle(.green)
                    }
                } else if cleared == false {
                    Text(l10n.s.advancedClearFailed)
                        .font(.settingsSmall)
                        .foregroundStyle(.orange)
                }
            }

            SettingsSection(l10n.s.advancedUninstallSection) {
                SettingsNote(l10n.s.advancedUninstallDescription)
                Button(role: .destructive) {
                    showUninstallConfirm = true
                } label: {
                    Label(l10n.s.advancedUninstallButton, systemImage: "trash")
                }
                .disabled(working)
            }
        }
        .alert(l10n.s.advancedClearConfirmTitle, isPresented: $showClearConfirm) {
            Button(l10n.s.uninstallerCancel, role: .cancel) {}
            Button(l10n.s.advancedClearButton, role: .destructive) {
                working = true
                cleared = nil
                SelfUninstall.clearPermissions { succeeded in
                    working = false
                    cleared = succeeded
                }
            }
        } message: {
            Text(l10n.s.advancedClearConfirmBody)
        }
        .alert(l10n.s.advancedUninstallConfirmTitle, isPresented: $showUninstallConfirm) {
            Button(l10n.s.uninstallerCancel, role: .cancel) {}
            Button(l10n.s.advancedUninstallButton, role: .destructive) {
                working = true
                SelfUninstall.uninstallCompletely { body in
                    working = false
                    uninstallFailedBody = body
                    // Stopping leaves the Mac exactly as it was, so the only
                    // thing left to do is say so: the button going quiet on
                    // its own reads as the app ignoring the request.
                    uninstallFailed = true
                }
            }
        } message: {
            Text(l10n.s.advancedUninstallConfirmBody + (l10n.language == .ru
                ? "\n\nВаши записи останутся в «Библиотеки → Application Support → Sfera» и в «Sfera — копии данных». Вид папок и значков тоже останется: чтобы вернуть прежний, сначала нажмите «Вернуть как было» в «Папки и значки»."
                : "\n\nYour records stay in Library → Application Support → Sfera and in “Sfera — копии данных”. Folders and icons keep their look: to bring the old one back, press “Put everything back” in Folders and icons first."))
        }
        .alert(l10n.s.advancedUninstallFailedTitle, isPresented: $uninstallFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(uninstallFailedBody)
        }
        .alert(backup.importConfirmTitle, isPresented: $showImportConfirm) {
            Button(l10n.s.uninstallerCancel, role: .cancel) { pendingImport = nil }
            Button(backup.importAction) {
                if let pendingImport {
                    SettingsBackup.applyAndRelaunch(settings: pendingImport)
                }
            }
        } message: {
            Text(SettingsBackupSupport.omitsDynamicIslandSettings(pendingImport ?? [:])
                 ? backup.importMissingIslandBody : backup.importConfirmBody)
        }
    }
}
