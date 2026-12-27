// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Combine
import Foundation

// MARK: - What is kept

/// Where money lies: a wallet, or a savings goal with a sum to reach.
struct FinancePocket: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case wallet, goal }
    var id = UUID()
    var kind: Kind
    var name: String
    var symbol: String
    /// What was in it when it was made, by currency.
    var start: [String: Double] = [:]
    /// A goal's sum, its currency and the day to have it by.
    var target: Double?
    var targetCurrency: String?
    var until: Date?
    /// The part of each payment put here by itself, in per cent.
    var share: Double?
}

struct FinanceCategory: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var symbol: String
    /// Its colour's place among the ring's; it never changes with the sums.
    var color: Int
    /// The most to spend on it in a month, and in what.
    var limit: Double?
    var limitCurrency: String?
}

/// Money spent (`from` a pocket) or moved (`from` one `to` another). Money
/// that comes in is kept by the payments themselves and lands in the main
/// wallet.
struct FinanceOperation: Codable, Identifiable, Equatable {
    var id = UUID()
    var amount: Double
    var currency: String
    var from: UUID
    var to: UUID?
    var category: String?
    var note: String
    var date: Date
    /// The repeating payment it was written down by.
    var repeatID: UUID?
    /// The payment it was set aside from.
    var paymentID: UUID?

    var isMove: Bool { to != nil }
}

struct FinanceRepeat: Codable, Identifiable, Equatable {
    enum Every: String, Codable, CaseIterable, Identifiable {
        case week, month, quarter, year
        var id: String { rawValue }
        func title(_ ru: Bool) -> String {
            switch self {
            case .week: ru ? "Каждую неделю" : "Every week"
            case .month: ru ? "Каждый месяц" : "Every month"
            case .quarter: ru ? "Раз в 3 месяца" : "Every 3 months"
            case .year: ru ? "Каждый год" : "Every year"
            }
        }
    }
    var id = UUID()
    var amount: Double
    var currency: String
    var from: UUID
    var category: String?
    var note: String
    var every: Every
    /// The first payment; each next one is counted from it, so the 31st
    /// comes back after a short month.
    var start: Date
    /// How many have been written down.
    var done = 0
    /// The one already reminded of, by its number.
    var reminded: Int?

    func date(_ index: Int, calendar: Calendar = .current) -> Date {
        let (unit, value): (Calendar.Component, Int) = switch every {
        case .week: (.day, 7 * index)
        case .month: (.month, index)
        case .quarter: (.month, 3 * index)
        case .year: (.year, index)
        }
        return calendar.date(byAdding: unit, value: value, to: start) ?? start
    }
    var next: Date { date(done) }
}

struct FinanceBook: Codable, Equatable {
    var pockets: [FinancePocket] = []
    var main: UUID?
    var categories: [FinanceCategory] = []
    var operations: [FinanceOperation] = []
    var repeats: [FinanceRepeat] = []
    /// Each payment is spread over the pockets by their shares.
    var spreads = false
    /// The most to spend in a month, and in what.
    var monthLimit: Double?
    var limitCurrency: String?

    /// Every currency met here, so each can be given its rate.
    var currencies: Set<String> {
        var all = Set(operations.map(\.currency)).union(repeats.map(\.currency))
        for pocket in pockets {
            all.formUnion(pocket.start.keys)
            if let code = pocket.targetCurrency { all.insert(code) }
        }
        for category in categories { if let code = category.limitCurrency { all.insert(code) } }
        if let limitCurrency { all.insert(limitCurrency) }
        return all
    }

    static func fresh(ru: Bool) -> FinanceBook {
        var book = FinanceBook()
        let wallet = FinancePocket(kind: .wallet, name: ru ? "Общий" : "Main", symbol: "wallet.bifold")
        book.pockets = [wallet]
        book.main = wallet.id
        let list: [(String, String, String, String)] = [
            ("home", "Дом", "Home", "house"), ("food", "Еда", "Food", "fork.knife"),
            ("ads", "Реклама", "Ads", "megaphone"), ("subs", "Подписки", "Subscriptions", "repeat"),
            ("fun", "Отдых", "Leisure", "sparkles"), ("health", "Здоровье", "Health", "heart"),
            ("study", "Обучение", "Learning", "book"), ("ride", "Транспорт", "Transport", "car"),
        ]
        book.categories = list.enumerated().map {
            FinanceCategory(id: $1.0, name: ru ? $1.1 : $1.2, symbol: $1.3, color: $0)
        } + [FinanceCategory(id: "other", name: ru ? "Другое" : "Other", symbol: "circle.grid.2x2", color: -1)]
        return book
    }
}

// MARK: - The store

final class FinanceStore: ObservableObject {
    static let shared = FinanceStore()
    @Published private(set) var book: FinanceBook
    private var known: [UUID: PaymentRecord] = [:]
    private var watch: AnyCancellable?
    private var timer: Timer?

    private init() {
        if case .loaded(let saved) = SafeData.load(FinanceBook.self, from: Self.file), !saved.pockets.isEmpty {
            book = saved
        } else {
            // Written only once something is put in.
            book = .fresh(ru: L10n.shared.language == .ru)
        }
    }

    private static var file: URL? { DataFiles.folder?.appendingPathComponent("finance.json") }

    func change(_ edit: (inout FinanceBook) -> Void) {
        var new = book
        edit(&new)
        guard new != book else { return }
        book = new
        guard let file = Self.file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(new) { SafeData.save(data, to: file) }
    }

    /// Follows the payments (to spread new ones) and the calendar (to write
    /// down the repeating ones and remind of tomorrow's).
    func start() {
        guard watch == nil else { return }
        known = Dictionary(PaymentLedger.shared.records.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        watch = PaymentLedger.shared.$records.dropFirst().sink { [weak self] in self?.follow($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.tick() }
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 60
    }

    private func follow(_ records: [PaymentRecord]) {
        let new = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let old = known
        known = new
        change { $0.follow(old: old, new: new) }
    }

    func tick(now: Date = Date()) {
        change { $0.writeDue(now: now) }
        guard UserDefaults.standard.object(forKey: DefaultsKey.financeRemind) as? Bool ?? true else { return }
        let due = book.toRemind(now: now)
        guard !due.isEmpty else { return }
        change { book in
            for item in due {
                if let index = book.repeats.firstIndex(where: { $0.id == item.id }) { book.repeats[index].reminded = item.done }
            }
        }
        due.forEach(FinanceReminder.show)
    }
}

// MARK: - The rules

extension FinanceBook {
    var wallets: [FinancePocket] { pockets.filter { $0.kind == .wallet } }
    var goals: [FinancePocket] { pockets.filter { $0.kind == .goal } }
    var mainID: UUID { main ?? wallets.first?.id ?? UUID() }
    func pocket(_ id: UUID?) -> FinancePocket? { pockets.first { $0.id == id } }
    func category(_ id: String?) -> FinanceCategory? { categories.first { $0.id == id } }

    /// The shares given out; what is left of a payment stays in the main wallet.
    var shared: [FinancePocket] { pockets.filter { ($0.share ?? 0) > 0 && $0.id != mainID } }
    var shareSum: Double { shared.reduce(0) { $0 + ($1.share ?? 0) } }

    /// A payment came, changed or was taken back: the parts set aside from
    /// it follow. Turning the rule on never touches earlier payments.
    mutating func follow(old: [UUID: PaymentRecord], new: [UUID: PaymentRecord]) {
        operations.removeAll { $0.paymentID.map { old[$0] != nil && new[$0] == nil } ?? false }
        for (id, record) in new {
            guard let before = old[id] else {
                if spreads { spread(record) }
                continue
            }
            guard before != record, before.amount > 0 else { continue }
            for index in operations.indices where operations[index].paymentID == id {
                operations[index].amount = Self.cents(operations[index].amount * record.amount / before.amount)
                operations[index].currency = record.currency
                operations[index].date = record.date
            }
        }
    }

    mutating func spread(_ record: PaymentRecord) {
        guard shareSum <= 100.001 else { return }
        for pocket in shared {
            let part = Self.cents(record.amount * (pocket.share ?? 0) / 100)
            guard part > 0 else { continue }
            operations.append(FinanceOperation(amount: part, currency: record.currency, from: mainID, to: pocket.id,
                                               note: record.product, date: record.date, paymentID: record.id))
        }
    }

    static func cents(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    /// Every repeating payment whose day has come, each missed one too.
    mutating func writeDue(now: Date, calendar: Calendar = .current) {
        for index in repeats.indices {
            // A bound, should a date ever be far off.
            for _ in 0..<600 {
                let item = repeats[index]
                let day = item.date(item.done, calendar: calendar)
                guard calendar.startOfDay(for: day) <= now else { break }
                // Moved back onto a day already written down, it is not paid twice.
                if !operations.contains(where: { $0.repeatID == item.id && calendar.isDate($0.date, inSameDayAs: day) }) {
                    operations.append(FinanceOperation(amount: item.amount, currency: item.currency, from: item.from,
                                                       category: item.category, note: item.note, date: day, repeatID: item.id))
                }
                repeats[index].done += 1
            }
        }
    }

    /// Those to be paid tomorrow, not reminded of yet.
    func toRemind(now: Date, calendar: Calendar = .current) -> [FinanceRepeat] {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return [] }
        return repeats.filter { calendar.isDate($0.date($0.done, calendar: calendar), inSameDayAs: tomorrow) && $0.reminded != $0.done }
    }

    /// The pocket goes; its money and its history move to the main wallet.
    mutating func remove(pocket id: UUID) {
        guard id != mainID, let gone = pocket(id) else { return }
        let home = mainID
        if let index = pockets.firstIndex(where: { $0.id == home }) {
            pockets[index].start.merge(gone.start, uniquingKeysWith: +)
        }
        for index in operations.indices {
            if operations[index].from == id { operations[index].from = home }
            if operations[index].to == id { operations[index].to = home }
        }
        // A move from the main wallet to itself says nothing.
        operations.removeAll { $0.to != nil && $0.from == $0.to }
        for index in repeats.indices where repeats[index].from == id { repeats[index].from = home }
        pockets.removeAll { $0.id == id }
    }
}

// MARK: - The sums

enum FinancePeriod: String, CaseIterable, Identifiable {
    case days7, month, quarter, year, all
    var id: String { rawValue }
    func title(_ ru: Bool) -> String {
        switch self {
        case .all: ru ? "Всё" : "All"
        case .days7: ru ? "7 дней" : "7 days"
        case .month: ru ? "Месяц" : "Month"
        case .quarter: ru ? "Квартал" : "Quarter"
        case .year: ru ? "Год" : "Year"
        }
    }

    func range(now: Date, calendar: Calendar = .current) -> Range<Date> {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        return start(now: now, calendar: calendar)..<tomorrow
    }

    private func start(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .days7: return calendar.date(byAdding: .day, value: -6, to: today) ?? today
        case .month: return calendar.dateInterval(of: .month, for: now)?.start ?? today
        case .quarter:
            let parts = calendar.dateComponents([.year, .month], from: now)
            let month = ((parts.month ?? 1) - 1) / 3 * 3 + 1
            return calendar.date(from: DateComponents(year: parts.year, month: month, day: 1)) ?? today
        case .year: return calendar.dateInterval(of: .year, for: now)?.start ?? today
        case .all: return .distantPast
        }
    }

    /// As many days of the period before, so a part of a month is set
    /// against the same part of the last one.
    func before(now: Date, calendar: Calendar = .current) -> Range<Date>? {
        guard self != .all else { return nil }
        let range = range(now: now, calendar: calendar)
        let (unit, value): (Calendar.Component, Int) = switch self {
        case .days7: (.day, -7)
        case .month: (.month, -1)
        case .quarter: (.month, -3)
        case .year, .all: (.year, -1)
        }
        let start = calendar.date(byAdding: unit, value: value, to: range.lowerBound) ?? range.lowerBound
        let days = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 0
        let end = calendar.date(byAdding: .day, value: days, to: start) ?? range.lowerBound
        return start..<min(end, range.lowerBound)
    }
}

/// The book and the payments read in one currency.
struct FinanceMath {
    let book: FinanceBook
    let payments: [PaymentRecord]
    let currency: PaymentCurrency
    let rates: [String: Double]
    var calendar = Calendar.current

    func amount(_ value: Double, _ code: String) -> Double? {
        IncomeRates.convert(value, from: PaymentCurrency(rawValue: code) ?? currency, to: currency, rates: rates)
    }

    /// Parts set aside from a payment that is not there (its list may have
    /// been put back from an older copy) do not count, but are kept.
    var operations: [FinanceOperation] {
        guard book.operations.contains(where: { $0.paymentID != nil }) else { return book.operations }
        let known = Set(payments.map(\.id))
        return book.operations.filter { $0.paymentID.map(known.contains) ?? true }
    }

    /// A limit or a goal's sum in the main currency; nil without a rate.
    func limit(_ value: Double?, _ code: String?) -> Double? {
        guard let value, value > 0 else { return nil }
        return code.map { amount(value, $0) } ?? value
    }

    /// The currencies of these that have no rate.
    func unrated(_ items: [FinanceOperation]) -> Set<PaymentCurrency> {
        Set(items.filter { amount($0.amount, $0.currency) == nil }.compactMap { PaymentCurrency(rawValue: $0.currency) })
    }

    /// What lies in each pocket now, and the currencies left out for want of
    /// a rate.
    func balances() -> (sums: [UUID: Double], left: Set<PaymentCurrency>) {
        var sums: [UUID: Double] = [:], left: Set<PaymentCurrency> = []
        func add(_ value: Double, _ code: String, to id: UUID) {
            if let amount = amount(value, code) { sums[id, default: 0] += amount }
            else if value != 0, let other = PaymentCurrency(rawValue: code) { left.insert(other) }
        }
        for pocket in book.pockets {
            sums[pocket.id] = 0
            for (code, value) in pocket.start { add(value, code, to: pocket.id) }
        }
        for payment in payments { add(payment.amount, payment.currency, to: book.mainID) }
        for item in operations {
            add(-item.amount, item.currency, to: item.from)
            if let to = item.to { add(item.amount, item.currency, to: to) }
        }
        return (sums.mapValues(FinanceBook.cents), left)
    }

    func spends(_ range: Range<Date>) -> [FinanceOperation] {
        book.operations.filter { !$0.isMove && range.contains($0.date) }.sorted { $0.date > $1.date }
    }
    func spent(_ range: Range<Date>) -> Double {
        spends(range).reduce(0) { $0 + (amount($1.amount, $1.currency) ?? 0) }
    }
    func income(_ range: Range<Date>) -> Double {
        payments.filter { range.contains($0.date) }.reduce(0) { $0 + (amount($1.amount, $1.currency) ?? 0) }
    }

    struct Part: Identifiable, Equatable {
        let category: FinanceCategory
        let sum: Double
        let count: Int
        var id: String { category.id }
    }
    /// Spending by category, the largest first. One whose category is gone
    /// counts as «Другое».
    func parts(_ range: Range<Date>) -> [Part] {
        let other = book.categories.last ?? FinanceCategory(id: "other", name: "", symbol: "circle.grid.2x2", color: -1)
        var sums: [String: (Double, Int)] = [:]
        for item in spends(range) {
            guard let sum = amount(item.amount, item.currency) else { continue }
            let id = (book.category(item.category) ?? other).id
            let old = sums[id] ?? (0, 0)
            sums[id] = (old.0 + sum, old.1 + 1)
        }
        return sums.map { Part(category: book.category($0.key) ?? other, sum: $0.value.0, count: $0.value.1) }
            .sorted { $0.sum != $1.sum ? $0.sum > $1.sum : $0.id < $1.id }
    }

    /// Whole per cents that make 100 together.
    static func percents(_ sums: [Double]) -> [Int] {
        let all = sums.reduce(0, +)
        guard all > 0 else { return sums.map { _ in 0 } }
        let exact = sums.map { $0 / all * 100 }
        var whole = exact.map { Int($0) }
        let order = exact.indices.sorted { exact[$0] - Double(whole[$0]) > exact[$1] - Double(whole[$1]) }
        for index in order.prefix(max(0, 100 - whole.reduce(0, +))) { whole[index] += 1 }
        return whole
    }

    /// The repeating payments ahead, the nearest first.
    var ahead: [FinanceRepeat] { book.repeats.sorted { $0.next < $1.next } }

    struct Daily: Equatable {
        /// What may still be spent today, and what is left of the month.
        let today: Double
        let month: Double
        let days: Int
        /// Repeating payments still to come this month, kept aside.
        let kept: Double
    }
    /// The month's limit spread over the days left, today's own spending
    /// taken off today's part.
    func daily(now: Date) -> Daily? {
        guard let limit = limit(book.monthLimit, book.limitCurrency), let month = calendar.dateInterval(of: .month, for: now) else { return nil }
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let days = max(1, calendar.dateComponents([.day], from: today, to: month.end).day ?? 1)
        var kept = 0.0
        for item in book.repeats {
            for index in item.done..<(item.done + 6) where item.date(index, calendar: calendar) >= tomorrow
                && item.date(index, calendar: calendar) < month.end {
                kept += amount(item.amount, item.currency) ?? 0
            }
        }
        let before = spent(month.start..<today), now = spent(today..<tomorrow)
        return Daily(today: FinanceBook.cents((limit - before - kept) / Double(days) - now),
                     month: FinanceBook.cents(limit - before - now), days: days, kept: kept)
    }

    /// What to put aside each month to have a goal's sum by its day.
    func pace(_ goal: FinancePocket, saved: Double, now: Date) -> Double? {
        guard let target = limit(goal.target, goal.targetCurrency), let until = goal.until, saved < target else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: until).day ?? 0
        guard days > 0 else { return nil }
        return (target - saved) / max(1, (Double(days) / 30.44).rounded(.up))
    }
}

// MARK: - One line in words

/// «25 кофе вчера», «$10 Netflix каждый месяц», «+149 курс»: the sum, for
/// what, when and how often, as one would say it.
struct FinanceLine: Equatable {
    var amount: Double?
    var currency: PaymentCurrency?
    var note = ""
    var date: Date?
    var every: FinanceRepeat.Every?
    /// A plus before the sum: money came in.
    var isIncome = false

    static func read(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> FinanceLine {
        var line = FinanceLine()
        var rest = " " + text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ") + " "
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
                  let whole = Range(match.range, in: rest) else { return nil }
            let groups = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: rest).map { String(rest[$0]) } ?? "" }
            rest.replaceSubrange(whole, with: " ")
            return groups
        }
        let today = calendar.startOfDay(for: now)

        for (pattern, every) in [("каждую неделю|еженедельно|every week|weekly", FinanceRepeat.Every.week),
                                 ("каждый месяц|ежемесячно|раз в месяц|every month|monthly", .month),
                                 ("каждый квартал|раз в (?:3|три) месяца|quarterly|every quarter", .quarter),
                                 ("каждый год|ежегодно|раз в год|every year|yearly", .year)] {
            if take("(?<=\\s)(?:\(pattern))(?=\\s)") != nil { line.every = every; break }
        }

        // The day goes first: «20 декабря» must not be read as the sum.
        for (word, back) in [("позавчера|the day before yesterday", 2), ("вчера|yesterday", 1), ("сегодня|today", 0)] {
            if take("(?<=\\s)(?:\(word))(?=\\s)") != nil {
                line.date = calendar.date(byAdding: .day, value: -back, to: today)
                break
            }
        }
        if line.date == nil {
            // Only a month's own forms: «маркетинг» and «майки» are not dates.
            let months = ["янв(?:аря|арь)?", "фев(?:раля|раль|р)?", "мар(?:та|т)?", "апр(?:еля|ель)?", "ма[йя]", "июн[ья]?", "июл[ья]?",
                          "авг(?:уста|уст)?", "сен(?:тября|тябрь|т)?", "окт(?:ября|ябрь)?", "ноя(?:бря|брь|б)?", "дек(?:абря|абрь)?"]
            for (index, month) in months.enumerated() {
                if let found = take("(?<=\\s)(\\d{1,2})\\s+(?:\(month))\\.?(?=\\s)"), let day = Int(found[1]) {
                    line.date = nearest(day: day, month: index + 1, ahead: line.every != nil, now: now, calendar: calendar)
                    break
                }
            }
        }
        if line.date == nil, let found = take("(?<=\\s)(\\d{1,2})\\.(0[1-9]|1[0-2])(?:\\.(?:20)?\\d{2})?(?=\\s)"),
           rest.rangeOfCharacter(from: .decimalDigits) != nil, let day = Int(found[1]), let month = Int(found[2]) {
            // «12.05» is a day only with a sum beside it.
            line.date = nearest(day: day, month: month, ahead: line.every != nil, now: now, calendar: calendar)
        } else if line.date == nil, rest.rangeOfCharacter(from: .decimalDigits) == nil {
            rest = " " + text + " "
            // Put back what was tried, without what was understood.
            if line.every != nil { rest = strip(rest) }
        }

        let signs = "[$€£₽₴₸]"
        // «10к» only glued: «500 к врачу» is five hundred.
        let unit = "(?:(к|k)(?=\\s|\(signs))|\\s?(тыс(?:яч[аи]?)?\\.?|млн\\.?|миллион(?:а|ов)?)(?=\\s|\(signs)))?"
        let after = "\\s?(\(signs)|руб(?:лей|ля|ли|ль|\\.)?|р\\.?|долл[а-я]*\\.?|бакс[а-я]*|евро|usd|eur|gbp|rub|uah|kzt|грн|тенге)(?=\\s)"
        let number = "(\\d{1,3}(?: \\d{3})+(?:[.,]\\d{1,2})?|\\d+(?:[.,]\\d{1,2})?)"
        let start = "(?<=\\s)([+\\-−]?)\\s?"
        // The number with a currency beside it is the sum: «2 кофе 500 ₽».
        if let found = take(start + "(\(signs))\\s?" + number + unit + "()(?=\\s)") ?? take(start + "()" + number + unit + after)
            ?? take(start + "()" + number + unit + "()(?=\\s)") {
            line.isIncome = found[1] == "+"
            let digits = found[3].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
            let word = (found[4] + found[5]).lowercased()
            let times: Double = word.isEmpty ? 1 : word.hasPrefix("м") ? 1_000_000 : 1000
            line.amount = Double(digits).map { FinanceBook.cents($0 * times) }
            line.currency = currency(found[2].isEmpty ? found[6] : found[2])
        }
        line.note = rest.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",.;—–- "))
        if let first = line.note.first { line.note = first.uppercased() + line.note.dropFirst() }
        return line
    }

    private static func strip(_ text: String) -> String {
        text.replacingOccurrences(of: "(каждую неделю|еженедельно|каждый месяц|ежемесячно|раз в месяц|каждый квартал|каждый год|ежегодно|раз в год)",
                                  with: " ", options: [.regularExpression, .caseInsensitive])
    }

    /// The last such day, or the coming one for a payment that repeats.
    private static func nearest(day: Int, month: Int, ahead: Bool, now: Date, calendar: Calendar) -> Date? {
        let year = calendar.component(.year, from: now), today = calendar.startOfDay(for: now)
        for year in ahead ? [year, year + 1] : [year, year - 1] {
            let parts = DateComponents(year: year, month: month, day: day)
            if let date = calendar.date(from: parts), calendar.component(.day, from: date) == day,
               ahead ? date >= today : date <= now { return date }
        }
        return nil
    }

    private static func currency(_ text: String) -> PaymentCurrency? {
        let word = text.lowercased()
        if let own = PaymentCurrency.allCases.first(where: { $0.symbol == text || $0.rawValue.lowercased() == word }) { return own }
        if word.hasPrefix("р") { return .rub }
        if word.hasPrefix("долл") || word.hasPrefix("бакс") { return .usd }
        if word == "евро" { return .eur }
        if word == "грн" { return .uah }
        if word == "тенге" { return .kzt }
        return nil
    }
}

extension FinanceBook {
    /// The category for a note: the one the same words had last, or one the
    /// words themselves tell.
    func guess(_ note: String) -> String? {
        let words = note.lowercased()
        // By whole words: «домой» is not «Дом».
        let each = words.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !each.isEmpty else { return nil }
        let past = operations.filter { !$0.isMove && $0.category != nil }.sorted { $0.date > $1.date }
        if let same = past.first(where: { $0.note.lowercased() == words }), category(same.category) != nil { return same.category }
        let hints: [(String, [String])] = [
            ("food", ["кофе", "обед", "ужин", "завтрак", "продукт", "еда", "кафе", "ресторан", "магазин", "вкусвилл", "пицц", "coffee", "lunch", "dinner", "grocer", "food"]),
            ("ride", ["такси", "метро", "бензин", "автобус", "поезд", "парков", "uber", "taxi", "fuel"]),
            ("home", ["аренд", "квартир", "интернет", "свет", "коммунал", "мебел", "rent", "electric"]),
            ("subs", ["подписк", "netflix", "spotify", "youtube", "icloud", "claude", "chatgpt", "telegram", "хостинг", "домен", "subscri"]),
            ("ads", ["реклам", "таргет", "продвижен", "блогер", "advert", "promo"]),
            ("health", ["аптек", "врач", "лекарств", "стоматолог", "массаж", "спортзал", "фитнес", "витамин", "pharmacy", "doctor", "gym"]),
            ("study", ["курс", "книг", "обучен", "урок", "тренинг", "course", "book", "lesson"]),
            ("fun", ["кино", "отпуск", "путешеств", "билет", "концерт", "игр", "отель", "cinema", "hotel", "ticket", "game"]),
        ]
        // The category's own name comes before the hints.
        if let named = categories.first(where: { $0.id != "other" && (" " + each.joined(separator: " ") + " ").contains(" " + $0.name.lowercased() + " ") }) { return named.id }
        return hints.first { id, list in category(id) != nil && list.contains { hint in each.contains { $0.hasPrefix(hint) } } }?.0
    }
}
