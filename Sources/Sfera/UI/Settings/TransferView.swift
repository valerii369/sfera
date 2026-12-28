// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// What a file from the site would bring, in words.
struct TransferSummary {
    struct Line: Identifiable {
        let id: String, symbol: String, title: String, detail: String
    }
    var made: Date?
    var lines: [Line] = []
    /// Records that are both here and in the file, but not the same.
    var differ: [String] = []
    /// Said in small print: what the file has and the app does not know.
    var notes: [String] = []
    /// The mandala here and the one in the file were made apart.
    var apart = false

    private struct Kind { let name, symbol, ru, en: String; let words: (String, String, String), single, plural: String }
    /// In the order of the right panel, with its icons.
    private static let kinds: [Kind] = [
        Kind(name: "events.json", symbol: "calendar", ru: "Календарь", en: "Calendar", words: ("событие", "события", "событий"), single: "event", plural: "events"),
        Kind(name: "scratchpad.json", symbol: "note.text", ru: "Черновик", en: "Scratchpad", words: ("лист", "листа", "листов"), single: "sheet", plural: "sheets"),
        Kind(name: "stickers.json", symbol: "note", ru: "Стикеры", en: "Stickers", words: ("стикер", "стикера", "стикеров"), single: "sticker", plural: "stickers"),
        Kind(name: "tasks.json", symbol: "checklist", ru: "Фокус", en: "Focus", words: ("шаг", "шага", "шагов"), single: "step", plural: "steps"),
        Kind(name: "ideas.json", symbol: "lightbulb", ru: "Идеи", en: "Ideas", words: ("идея", "идеи", "идей"), single: "idea", plural: "ideas"),
        Kind(name: "selfwork.json", symbol: "circle.lefthalf.filled", ru: "Отпускаю / Выбираю", en: "Self-work", words: ("практика", "практики", "практик"), single: "practice", plural: "practices"),
        Kind(name: "mymandala.json", symbol: "person", ru: "Аватар", en: "Avatar", words: ("запись", "записи", "записей"), single: "record", plural: "records"),
        Kind(name: "water.json", symbol: "drop", ru: "Вода", en: "Water", words: ("стакан", "стакана", "стаканов"), single: "glass", plural: "glasses"),
        Kind(name: "state.json", symbol: "heart", ru: "Состояние", en: "State", words: ("отметка", "отметки", "отметок"), single: "mark", plural: "marks"),
        Kind(name: "shelves.json", symbol: "books.vertical", ru: "Полка", en: "Shelf", words: ("запись", "записи", "записей"), single: "record", plural: "records"),
        Kind(name: "finance.json", symbol: CoinsGlyph.name, ru: "Финансы", en: "Finances", words: ("запись", "записи", "записей"), single: "record", plural: "records"),
        Kind(name: "payments.json", symbol: "banknote", ru: "Доход", en: "Income", words: ("поступление", "поступления", "поступлений"), single: "payment", plural: "payments"),
        Kind(name: "days.json", symbol: "chart.bar", ru: "История дней", en: "Day history", words: ("день", "дня", "дней"), single: "day", plural: "days"),
        Kind(name: "flow.json", symbol: "testtube.2", ru: "Тренировочный доход", en: "Practice income", words: ("поступление", "поступления", "поступлений"), single: "payment", plural: "payments"),
    ]

    static func title(_ name: String, ru: Bool) -> String {
        kinds.first { $0.name == name }.map { ru ? $0.ru : $0.en } ?? name
    }

    init(_ transfer: Transfer, counts: [String: Transfer.Count], settings: (came: Int, differ: Int), ru: Bool) {
        made = transfer.made
        for kind in Self.kinds {
            guard let count = counts[kind.name] else { continue }
            func words(_ n: Int) -> String {
                let tens = n % 100, ones = n % 10
                let word = (11...14).contains(tens) ? kind.words.2 : ones == 1 ? kind.words.0 : (2...4).contains(ones) ? kind.words.1 : kind.words.2
                return "\(n) " + (ru ? word : n == 1 ? kind.single : kind.plural)
            }
            if count.came > 0 { lines.append(Line(id: kind.name, symbol: kind.symbol, title: ru ? kind.ru : kind.en, detail: "+ " + words(count.came))) }
            else if count.grown > 0 { lines.append(Line(id: kind.name, symbol: kind.symbol, title: ru ? kind.ru : kind.en, detail: ru ? "дополнится" : "filled in")) }
            if count.differ > 0 {
                if count.apart { apart = true }
                differ.append((ru ? kind.ru : kind.en) + (count.apart ? "" : " – \(count.differ)"))
            }
        }
        if settings.came > 0 { lines.append(Line(id: "settings", symbol: "target", title: ru ? "Цели и курсы" : "Goals and rates", detail: ru ? "придут" : "will come")) }
        if settings.differ > 0 { differ.append((ru ? "Цели и курсы" : "Goals and rates") + " – \(settings.differ)") }
        if !transfer.strange.isEmpty { notes.append((ru ? "Эта версия не знает и не загрузит: " : "This version does not know: ") + transfer.strange.joined(separator: ", ") + ".") }
    }

    var isEmpty: Bool { lines.isEmpty && differ.isEmpty }
}

/// Settings → Data: asks before anything from the file is put in.
struct TransferView: View {
    let summary: TransferSummary
    let ru: Bool
    @State var prefer: Transfer.Side = .here
    var cancel: () -> Void = {}
    var load: (Transfer.Side) -> Void = { _ in }

    private var when: String? {
        summary.made.map {
            let f = DateFormatter(); f.locale = Locale(identifier: ru ? "ru_RU" : "en_US"); f.dateFormat = "d MMMM, HH:mm"
            return (ru ? "Файл от " : "File of ") + f.string(from: $0)
        }
    }

    @ViewBuilder private func icon(_ symbol: String) -> some View {
        if symbol == CoinsGlyph.name { CoinsGlyph().scaleEffect(0.66) } else { Image(systemName: symbol).font(.system(size: 13)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
            VStack(alignment: .leading, spacing: 3) {
                Text(ru ? "Загрузить записи с сайта" : "Load records from the site").font(.system(size: 17, weight: .semibold))
                if let when { Text(when).font(.settingsText).foregroundStyle(.secondary) }
            }
            // On a small screen the list scrolls; the choice and the buttons
            // stay in sight.
            if !summary.lines.isEmpty {
                ViewThatFits(in: .vertical) {
                    added
                    ScrollView { added }
                }
                .frame(maxHeight: max(200, (NSScreen.main?.visibleFrame.height ?? 900) - (summary.differ.isEmpty ? 330 : 500)))
            }
            if !summary.differ.isEmpty { argued }
            VStack(alignment: .leading, spacing: 4) {
                Text(ru ? "Перед загрузкой сохранится копия, и всё можно будет вернуть. Если вы что-то здесь удалили, а в файле оно есть, оно вернётся." : "A copy is kept first, and all of it can be undone. What you removed here comes back if the file has it.")
                ForEach(summary.notes, id: \.self) { Text($0) }
            }
            .font(.settingsSmall).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel).buttonStyle(.settings).keyboardShortcut(.cancelAction)
                Button(ru ? "Загрузить" : "Load") { load(prefer) }.buttonStyle(.settingsProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(SettingsMetrics.page)
        .frame(width: 440)
    }

    private var added: some View {
        SettingsCard(title: ru ? "Добавится" : "To be added") {
            VStack(spacing: 11) {
                ForEach(summary.lines) { line in
                    HStack(spacing: 10) {
                        icon(line.symbol).foregroundStyle(Color.primary).opacity(0.55).frame(width: 20, height: 16)
                        Text(line.title).font(.settingsText)
                        Spacer(minLength: 12)
                        Text(line.detail).font(.settingsText).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
    }

    private var argued: some View {
        SettingsCard(title: ru ? "Отличается от того, что здесь" : "Not the same as here") {
            Text(summary.differ.joined(separator: ", ")).font(.settingsText).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(ru ? "Что оставить" : "Which to keep").font(.settingsText)
                Spacer(minLength: 12)
                SettingsSegmented(ru ? "Что оставить" : "Which to keep", selection: $prefer) {
                    Text(ru ? "Как здесь" : "As here").tag(Transfer.Side.here)
                    Text(ru ? "Как в файле" : "As in the file").tag(Transfer.Side.file)
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }
}
