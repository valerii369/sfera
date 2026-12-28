// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Puts a file the site saved into the app's own records: looks first, keeps
/// a copy, then all of it or nothing; and takes it back when asked.
final class TransferLoad: ObservableObject {
    static let shared = TransferLoad()

    /// Why nothing was changed, in words for the person.
    struct Refusal: Error { let text: String }

    /// What the last load can be taken back to: the copy made just before it.
    struct Undo {
        let folder: String, files: [String], at: Date
        /// Every section there was then: one that came with a later version
        /// is not in the copy, and is left alone.
        var known = DataFiles.names
    }
    @Published private(set) var undo: Undo?

    private static let pads = "scratchpad.json", settingsCopy = "настройки.plist"
    /// Apple's Calendar holds the events here; they are not put there yet.
    private static let later: Set<String> = ["events.json", "spheres.json"]
    /// Taking back is offered this long.
    private static let undoDays = 7.0

    private var ru: Bool { L10n.shared.language == .ru }

    private init() {
        guard let saved = UserDefaults.standard.dictionary(forKey: DefaultsKey.transferUndo),
              let folder = saved["folder"] as? String, let files = saved["files"] as? [String], let known = saved["known"] as? [String], let at = saved["at"] as? Date,
              Date().timeIntervalSince(at) < Self.undoDays * 86_400 else { return }
        undo = Undo(folder: folder, files: files, at: at, known: known)
    }

    private func remember(_ new: Undo?) {
        undo = new
        if let new {
            UserDefaults.standard.set(["folder": new.folder, "files": new.files, "known": new.known, "at": new.at], forKey: DefaultsKey.transferUndo)
        } else { UserDefaults.standard.removeObject(forKey: DefaultsKey.transferUndo) }
    }

    // MARK: What is here

    static let format: RecordFormat? = Bundle.main.url(forResource: "records", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(RecordFormat.init)

    /// The book anyone starts with, in either language.
    private static let fresh = [true, false].compactMap { ru in
        (try? JSONEncoder().encode(FinanceBook.fresh(ru: ru))).flatMap { RecordValue(data: $0) }
    }

    /// Every section reads its file, whether its page was opened or not.
    private func open() {
        TaskStore.shared.start(); SelfStore.shared.start(); StickerStore.shared.start(); OwnMandalaStore.shared.start()
        _ = (IdeaStore.shared, WaterStore.shared, StateStore.shared, DayJournal.shared, ProjectShelfStore.shared,
             FinanceStore.shared, PaymentLedger.shared, PaymentLedger.practice)
    }

    private func here() throws -> [String: RecordValue] {
        open()
        try check(DataFiles.names)
        var all: [String: RecordValue] = [:]
        for name in DataFiles.names { all[name] = Records.shared.current(name).flatMap { RecordValue(data: $0) } }
        guard let pads = ScratchpadService.shared.transferDocument(), let value = RecordValue(data: pads) else {
            throw Refusal(text: ru ? "Черновик сейчас не читается или открыт в окне сохранения. Закройте его и повторите." : "The scratchpad cannot be read now. Close it and try again.")
        }
        all[Self.pads] = value
        return all
    }

    private func check(_ names: [String]) throws {
        func titles(_ list: [String]) -> String { list.map { TransferSummary.title($0, ru: ru) }.joined(separator: ", ") }
        switch Records.shared.refusal(names) {
        case .busy(let list)?:
            throw Refusal(text: (ru ? "Сначала закончите правку. Сейчас открыто для ввода: " : "Finish editing first. Being typed into: ") + titles(list) + ".")
        case .closed(let list)?:
            throw Refusal(text: (ru ? "Не читаются записи, которые есть здесь: " : "The records here cannot be read: ") + titles(list)
                + (ru ? ". Сначала верните их: «Восстановить из копии» на этой же странице." : ". Restore them from a copy first, on this same page."))
        default: break
        }
    }

    /// Goals and rates as they are now, and as they are till touched.
    private static let first: [String: RecordValue] = [
        "waterGoal": .number(2000), "waterSizes": .text(""), "paymentAlertCurrency": .text(PaymentCurrency.usd.rawValue), "incomeRates": .record([:]),
        "stateAsk": .bool(false), "stateAskEvery": .number(Double(StateSchedule.standard.every)),
        "stateAskFrom": .number(Double(StateSchedule.standard.from)), "stateAskTo": .number(Double(StateSchedule.standard.to)),
    ]
    private func settingsHere() -> [String: RecordValue] {
        var all = Self.first
        for key in Transfer.site {
            guard let value = UserDefaults.standard.object(forKey: key).flatMap({ RecordValue($0) }) else { continue }
            all[key] = key == "incomeRates" ? value.string.flatMap { RecordValue(data: Data($0.utf8)) } ?? .record([:]) : value
        }
        return all
    }
    private func write(_ settings: [String: RecordValue]) {
        for (key, value) in settings {
            if key == "incomeRates" { UserDefaults.standard.set(IncomeTable.write(value.fields.compactMapValues(\.double)), forKey: key) }
            else { UserDefaults.standard.set(value.any, forKey: key) }
        }
        WaterStore.shared.objectWillChange.send()
    }

    // MARK: Looking

    /// Reads the file and says what it would bring; nothing is changed.
    func look(at url: URL) throws -> (transfer: Transfer, summary: TransferSummary) {
        guard let format = Self.format else { throw Refusal(text: ru ? "В программе не хватает описания записей. Установите её заново." : "The app is missing its record description. Install it again.") }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size < 200_000_000, let data = try? Data(contentsOf: url) else {
            throw Refusal(text: ru ? "Файл не открылся. Если он в iCloud, проверьте интернет." : "The file did not open. If it is in iCloud, check the network.")
        }
        let whole: Transfer
        do { whole = try Transfer(data, format: format) } catch { throw Refusal(text: words(error)) }
        let transfer = whole.leaving(Self.later), here = try here()
        let preview = transfer.preview(with: here, format: format, fresh: Self.fresh)
        let settings = transfer.settings(over: settingsHere(), first: Self.first, prefer: .here)
        var summary = TransferSummary(transfer, counts: preview.counts, settings: (settings.next.count, settings.differ), ru: ru)
        let events = whole.files["events.json"]?.items.count ?? 0
        if events > 0 {
            summary.notes.append(ru ? "События календаря (\(events)) пока не загружаются. Сохраните файл: их можно будет загрузить позже."
                                    : "Calendar events (\(events)) are not loaded yet. Keep the file: they can be loaded later.")
        }
        let own = Set(here["tasks.json"]?.items.map(\.id) ?? [])
        if transfer.files["tasks.json"]?.items.contains(where: { $0["schedule"] != nil && !own.contains($0.id) }) == true {
            summary.notes.append(ru ? "Шаги со временем появятся в календаре «Я», как обычно." : "Steps with a time appear in the “Я” calendar, as usual.")
        }
        return (transfer, summary)
    }

    private func words(_ error: Error) -> String {
        switch error as? Transfer.Failure {
        case .foreign?: return ru ? "Это не файл с сайта Sfera Guro. Он делается на сайте: «Фокус» → шестерёнка → «Перенести на компьютер…»." : "This is not a file from the Sfera Guro site."
        case .newer?: return ru ? "Файл сделан более новой версией. Обновите Sfera Guro и повторите." : "The file was made by a newer version. Update Sfera Guro and try again."
        case .unreadable(let place)?: return (ru ? "Файл повреждён, ничего не загружено. Место: " : "The file is damaged, nothing was loaded. Place: ") + place + "."
        default: return ru ? "Файл повреждён, ничего не загружено. Сохраните его на сайте ещё раз." : "The file is damaged, nothing was loaded. Save it on the site again."
        }
    }

    // MARK: Loading

    func load(_ transfer: Transfer, prefer: Transfer.Side) throws {
        guard let format = Self.format else { return }
        // Joined anew: something may have changed while the window was open.
        let here = try here()
        var next = transfer.combine(with: here, prefer: prefer, format: format, fresh: Self.fresh).next
        let settings = transfer.settings(over: settingsHere(), first: Self.first, prefer: prefer).next
        guard !next.isEmpty || !settings.isEmpty else { return }
        // Payments that came are not spread over the pockets by themselves:
        // nobody was shown that.
        if next["payments.json"] != nil, next["finance.json"] == nil { next["finance.json"] = here["finance.json"] }
        // Offered before anything moves: should the app stop midway, the way
        // back is there.
        let earlier = undo
        remember(try copy("до загрузки с сайта"))
        do { try put(next, back: here) } catch {
            if !(error is HalfDone) { remember(earlier) }
            throw words(half: error)
        }
        write(settings)
    }

    /// Everything as it was before the last load.
    func takeBack() throws {
        guard let undo else { return }
        let folder = DataBackup.shared.root.appendingPathComponent(undo.folder, isDirectory: true)
        func read(_ name: String) throws -> RecordValue {
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)), let value = RecordValue(data: data) else {
                throw Refusal(text: ru ? "Копия «\(undo.folder)» не читается целиком. Ничего не изменилось. Если она в iCloud, проверьте интернет." : "The copy “\(undo.folder)” could not be read in full. Nothing was changed.")
            }
            return value
        }
        let here = try here()
        var next: [String: RecordValue] = [Self.pads: try read(DataBackup.padsName)]
        for name in DataFiles.names where undo.known.contains(name) {
            if undo.files.contains(name) { next[name] = try read(name) } else if here[name] != nil { next[name] = Self.empty(name, ru: ru) }
        }
        guard let plist = try? Data(contentsOf: folder.appendingPathComponent(Self.settingsCopy)),
              let was = (try? PropertyListSerialization.propertyList(from: plist, format: nil)) as? [String: Any] else {
            throw Refusal(text: ru ? "В копии «\(undo.folder)» не читаются настройки. Ничего не изменилось." : "The settings in the copy could not be read. Nothing was changed.")
        }
        _ = try copy("до возврата")
        // The pockets go with the payments, or they would be worked out anew.
        do { try put(next.filter { here[$0.key] != $0.value || $0.key == "finance.json" || $0.key == "mymandala.json" }, back: here) } catch { throw words(half: error) }
        for key in Transfer.site {
            if let value = was[key] { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
        WaterStore.shared.objectWillChange.send()
        remember(nil)
    }

    private static func empty(_ name: String, ru: Bool) -> RecordValue? {
        func made(_ value: some Encodable) -> RecordValue? { (try? JSONEncoder().encode(value)).flatMap { RecordValue(data: $0) } }
        switch name {
        case "finance.json": return made(FinanceBook.fresh(ru: ru))
        case "mymandala.json": return made(OwnMandala())
        case "days.json": return .record([:])
        default: return .list([])
        }
    }

    /// The records, the scratchpad and the settings, in a folder of their own.
    private func copy(_ what: String) throws -> Undo {
        let failed = Refusal(text: ru ? "Копию сохранить не удалось, поэтому ничего не изменилось. Проверьте место на диске." : "The copy could not be kept, so nothing was changed. Check the free space.")
        let now = Date(), second = String(format: "-%02d", Calendar.current.component(.second, from: now))
        let base = what + " " + DateFormatter.sferaStamp.string(from: now) + second
        // Never into a copy that is there already.
        func isFree(_ name: String) -> Bool { !FileManager.default.fileExists(atPath: DataBackup.shared.root.appendingPathComponent(name).path) }
        let label = isFree(base) ? base : (2...).lazy.map { "\(base) (\($0))" }.first(where: isFree)!
        guard let folder = DataBackup.shared.copyNow(label: label), DataBackup.shared.keepPads(in: folder),
              FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.settingsCopy).path) else { throw failed }
        // As on screen, not as on disk: an entry the disk had no room for is
        // only on screen, and must be in the copy.
        let files = DataFiles.names.filter { Records.shared.current($0) != nil }
        for name in files {
            guard (try? Records.shared.current(name)?.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil else { throw failed }
        }
        return Undo(folder: label, files: files, at: now)
    }

    /// The scratchpad has a file of its own: it goes first, and back again
    /// should the rest not go in.
    private func put(_ next: [String: RecordValue], back here: [String: RecordValue]) throws {
        let refused = Refusal(text: ru ? "Записи не удалось положить на место. Ничего не изменилось." : "The records could not be put in. Nothing was changed.")
        var files = next.compactMapValues(\.data)
        guard files.count == next.count else { throw refused }
        let pads = files.removeValue(forKey: Self.pads)
        // A section the disk had no room for earlier is written now too.
        for name in DataFiles.names where files[name] == nil && !isOnDisk([name]) { files[name] = here[name]?.data }
        try check(Array(files.keys))
        if let pads, !ScratchpadService.shared.takeTransferred(pads) { throw refused }
        guard Records.shared.take(files) == .done else {
            if pads != nil, let was = here[Self.pads]?.data { _ = ScratchpadService.shared.takeTransferred(was) }
            throw refused
        }
        guard !isOnDisk(files.keys) else { return }
        // No room, or no right to write: back to what was, all of it.
        let was = Dictionary(uniqueKeysWithValues: files.keys.compactMap { name in (here[name] ?? Self.empty(name, ru: ru))?.data.map { (name, $0) } })
        if pads != nil, let old = here[Self.pads]?.data, !ScratchpadService.shared.takeTransferred(old) { throw HalfDone() }
        guard Records.shared.take(was) == .done, isOnDisk(was.keys) else { throw HalfDone() }
        throw Refusal(text: ru ? "Записи не поместились на диск. Всё осталось, как было. Освободите место и повторите." : "The records did not fit on the disk. All is as it was. Free some space and try again.")
    }

    /// The disk took neither the new records whole, nor the old ones back.
    private struct HalfDone: Error {}
    private func words(half error: Error) -> Error {
        guard error is HalfDone else { return error }
        return Refusal(text: ru ? "На диск записалось не всё. Освободите место и нажмите «Вернуть…» на этой же странице: копия сохранена целиком." : "Not all of it was written to disk. Free some space and press Take back… on this page: the copy is whole.")
    }

    private func isOnDisk(_ names: some Sequence<String>) -> Bool {
        names.allSatisfy { name in
            guard let file = DataFiles.folder?.appendingPathComponent(name), let data = try? Data(contentsOf: file), let now = Records.shared.current(name) else { return false }
            return RecordValue(data: data) == RecordValue(data: now)
        }
    }
}
