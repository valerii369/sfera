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

/// The flow's controls in Settings → Поступления: a row with ▶ and, under
/// «Настроить поток», the products (up to three), the target and how full it is.
