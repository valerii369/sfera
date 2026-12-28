// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI
import AppKit

/// Clearing test runs out of the statistics, a part or all at once.
struct StatsResetCard: View {
    let ru: Bool

    var body: some View {
        SettingsCard(title: ru ? "Сброс статистики" : "Reset statistics") {
            SettingsRow(symbol: "checklist", title: ru ? "Фокус" : "Focus",
                        caption: ru ? "Снимает отметки «сделано» и историю дней. Шаги остаются." : "Takes ticks and day history off. Steps stay.") {
                Button(ru ? "Сбросить…" : "Reset…") { StatsReset.ask(.tasks) }
            }
            SettingsRow(symbol: "arrow.left.arrow.right", title: ru ? "Отпускаю / Выбираю" : "Self-work",
                        caption: ru ? "Шкалы с −100 заново, дни практик и баллы обнуляются. Программы остаются." : "Scales start over at −100. Programs stay.") {
                Button(ru ? "Сбросить…" : "Reset…") { StatsReset.ask(.selfWork) }
            }
            SettingsRow(symbol: "drop", title: ru ? "Вода" : "Water",
                        caption: ru ? "Удаляет все записи. Цель и стаканы остаются." : "Removes every glass. Goal and sizes stay.") {
                Button(ru ? "Сбросить…" : "Reset…") { StatsReset.ask(.water) }
            }
            SettingsRow(symbol: "heart", title: ru ? "Состояние" : "State",
                        caption: ru ? "Удаляет все отметки. Опрос и его время остаются." : "Removes every mark. The questions stay.") {
                Button(ru ? "Сбросить…" : "Reset…") { StatsReset.ask(.state) }
            }
            SettingsRow(symbol: "arrow.counterclockwise.circle", title: ru ? "Всё сразу" : "All at once",
                        caption: ru ? "Фокус, «Отпускаю / Выбираю», вода и состояние. Перед любым сбросом спросит и сохранит копию." : "All four. Always asks and keeps a copy first.") {
                Button(ru ? "Сбросить всё…" : "Reset all…") { StatsReset.ask(.all) }
            }
        }
    }
}

/// Daily copies of the side panel's data, and getting it back from one.
struct DataCopiesCard: View {
    let ru: Bool
    @ObservedObject private var backup = DataBackup.shared

    private var when: String {
        guard let date = backup.lastCopy else { return ru ? "ещё не делалась в этот запуск" : "not yet this launch" }
        let f = DateFormatter(); f.locale = Locale(identifier: ru ? "ru_RU" : "en_US"); f.dateFormat = "d MMMM, HH:mm"
        return f.string(from: date)
    }

    var body: some View {
        SettingsCard(title: ru ? "Копии данных" : "Data copies") {
            SettingsRow(symbol: backup.inICloud ? "icloud" : "externaldrive",
                        title: ru ? "Копии каждый день" : "Daily copies",
                        caption: ru
                            ? "Все записи боковой панели, финансы, «Аватар» и настройки копируются при запуске и каждые 6 часов в \(backup.inICloud ? "iCloud Drive" : "Документы") → «Sfera — копии данных», по папке на день. Хранятся 30 дней. Последняя копия: \(when)."
                            : "Everything in the side panel, the finances, the avatar and the settings are copied at launch and every 6 hours to \(backup.inICloud ? "iCloud Drive" : "Documents"), a folder a day, kept 30 days. Last copy: \(when).") {
                HStack(spacing: 6) {
                    Button(ru ? "Копия сейчас" : "Copy now") { backup.copyNow() }
                    Button(ru ? "Открыть папку" : "Open folder") { backup.openFolder() }
                }
            }
            SettingsRow(symbol: "arrow.counterclockwise", title: ru ? "Восстановить из копии" : "Restore from a copy",
                        caption: ru
                            ? "Выберите папку с датой. Текущие данные сначала сохранятся отдельной копией, потом Sfera Guro перезапустится. Голосовые записи и черновики — обычные файлы в своих папках, они сюда не входят."
                            : "Pick a dated folder. Today's data is kept as a copy first, then Sfera Guro restarts. Voice notes and drafts are files in their own folders and are not included.") {
                Button(ru ? "Восстановить…" : "Restore…") { backup.chooseAndRestore() }
            }
        }
    }
}

/// Records made on the site, brought in from the file it saves.
struct TransferCard: View {
    let ru: Bool
    @ObservedObject private var transfer = TransferLoad.shared
    @State private var asked: Asked?
    @State private var said: String?

    private struct Asked: Identifiable { let id = UUID(), transfer: Transfer, summary: TransferSummary }

    var body: some View {
        SettingsCard(title: ru ? "Перенос с сайта" : "From the site") {
            SettingsRow(symbol: "square.and.arrow.down", title: ru ? "Загрузить записи с сайта" : "Load records from the site",
                        caption: ru
                            ? "Файл делает сайт: «Фокус» → шестерёнка → «Перенести на компьютер…». Новое добавится к вашим записям, ничего не сотрётся. Сначала покажет, что придёт."
                            : "The site makes the file: Focus → gear → Move to the computer… New records join yours, nothing is erased. You see what comes first.") {
                Button(ru ? "Выбрать файл…" : "Choose a file…", action: choose)
            }
            if let undo = transfer.undo {
                SettingsRow(symbol: "arrow.uturn.backward", title: ru ? "Вернуть, как было до загрузки" : "Take the load back",
                            caption: (ru ? "Загружено " : "Loaded ") + when(undo.at) + (ru ? ". Вернуть можно в течение недели." : ". Can be taken back for a week.")) {
                    Button(ru ? "Вернуть…" : "Take back…", action: takeBack)
                }
            }
            if let said {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(said).font(.settingsSmall).foregroundStyle(.green)
                }
            }
        }
        .sheet(item: $asked) { asked in
            TransferView(summary: asked.summary, ru: ru, cancel: { self.asked = nil }, load: { load(asked.transfer, $0) })
        }
    }

    private func when(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: ru ? "ru_RU" : "en_US"); f.dateFormat = "d MMMM, HH:mm"
        return f.string(from: date)
    }

    private func choose() {
        said = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = ru ? "Выбрать" : "Choose"
        panel.message = ru ? "Выберите файл, сохранённый на сайте" : "Choose the file saved on the site"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let (transfer, summary) = try transfer.look(at: url)
            guard !summary.isEmpty else {
                tell(ru ? "Нового в файле нет" : "Nothing new in the file",
                     ([ru ? "Все записи из него уже здесь." : "All its records are here already."] + summary.notes).joined(separator: "\n\n"))
                return
            }
            asked = Asked(transfer: transfer, summary: summary)
        } catch { refused(error) }
    }

    private func load(_ file: Transfer, _ prefer: Transfer.Side) {
        asked = nil
        // The sheet leaves first, so a refusal is not shown behind it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            do {
                try transfer.load(file, prefer: prefer)
                said = ru ? "Записи загружены" : "Records loaded"
            } catch { refused(error) }
        }
    }

    private func takeBack() {
        let alert = NSAlert()
        alert.messageText = ru ? "Вернуть записи, как было до загрузки?" : "Take the records back to before the load?"
        alert.informativeText = ru ? "Уйдёт и то, что вы записали после неё. Сегодняшние записи сначала сохранятся отдельной копией «до возврата»."
                                   : "What you wrote after it goes too. Today's records are first kept as a copy of their own."
        alert.addButton(withTitle: ru ? "Вернуть" : "Take back")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try transfer.takeBack()
            said = ru ? "Всё как до загрузки" : "All as before the load"
        } catch { refused(error) }
    }

    private func refused(_ error: Error) {
        said = nil
        tell(ru ? "Не получилось" : "It did not work", (error as? TransferLoad.Refusal)?.text ?? error.localizedDescription)
    }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

/// The flow's controls in Settings → Поступления: a row with ▶ and, under
/// «Настроить поток», the products (up to three), the target and how full it is.
