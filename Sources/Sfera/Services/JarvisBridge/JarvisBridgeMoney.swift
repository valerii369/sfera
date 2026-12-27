// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// «Финансы» and income over a period for Jarvis. Each command reads and
/// writes the same book and payments the side panel's pages use, so a spend
/// said aloud shows there at once, and its sums are the page's own.
extension JarvisBridge {
    // MARK: Shared

    /// The currency the pages count in, chosen in Settings.
    static var mainCurrency: PaymentCurrency {
        PaymentCurrency(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.paymentAlertCurrency) ?? "") ?? .usd
    }

    private static var rates: [String: Double] {
        IncomeTable.read(UserDefaults.standard.string(forKey: DefaultsKey.incomeRates) ?? "{}")
    }

    private static var financeMath: FinanceMath {
        FinanceMath(book: FinanceStore.shared.book, payments: PaymentLedger.shared.records, currency: mainCurrency, rates: rates)
    }

    private static func said(_ amount: Double, _ code: String) -> String {
        let value = FinanceBook.cents(amount)
        return PaymentCurrency(rawValue: code)?.total(value) ?? "\(value) \(code)"
    }

    private static func saidTotals(_ totals: [String: Double]) -> String {
        totals.keys.sorted().map { said(totals[$0] ?? 0, $0) }.joined(separator: " + ")
    }

    /// A sum as it may be said or typed: `1500`, `1 500`, `12.50`, `12,50`.
    static func amount(_ raw: String?) -> Result<Double, BridgeError> {
        guard var raw, !raw.isEmpty else { return .failure(BridgeError("amount= is required")) }
        raw = raw.filter { !$0.isWhitespace && $0 != "\u{00A0}" && $0 != "\u{202F}" }
        if raw.contains(","), raw.contains(".") {
            raw = raw.replacingOccurrences(of: ",", with: "")
        } else if let comma = raw.firstIndex(of: ",") {
            guard raw.filter({ $0 == "," }).count == 1, raw[raw.index(after: comma)...].count != 3 else {
                return .failure(BridgeError("amount= is ambiguous (\(raw)): use a dot for cents, no thousands separators"))
            }
            raw = raw.replacingOccurrences(of: ",", with: ".")
        }
        guard let value = Double(raw).map(FinanceBook.cents), value > 0, value <= 100_000_000 else {
            return .failure(BridgeError("amount= must be a positive number, at least 0.01"))
        }
        return .success(value)
    }

    static func currencyCode(_ raw: String?) -> Result<String?, BridgeError> {
        guard let code = raw?.trimmingCharacters(in: .whitespaces).uppercased(), !code.isEmpty else { return .success(nil) }
        guard PaymentCurrency(rawValue: code) != nil else {
            return .failure(BridgeError("currency= must be one of \(PaymentCurrency.allCases.map(\.rawValue).joined(separator: ", "))"))
        }
        return .success(code)
    }

    /// The days a question is about: `period=` today, yesterday, week (the
    /// last 7 days), days30, month, lastmonth, quarter, year or all; or
    /// `from=`/`to=` as `YYYY-MM-DD`, both days counted.
    private static func days(_ query: [String: String], fallback: String) -> Result<(range: Range<Date>, name: String), BridgeError> {
        let calendar = Calendar.current, now = Date()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        if query["from"] != nil || query["to"] != nil {
            func day(_ key: String) -> Result<Date?, BridgeError> {
                guard let raw = text(query, key) else { return .success(nil) }
                guard let parsed = parseTime(raw), parsed.dayOnly else { return .failure(BridgeError("\(key)= must be YYYY-MM-DD")) }
                return .success(parsed.date)
            }
            let from: Date?, to: Date?
            switch day("from") { case .success(let found): from = found; case .failure(let error): return .failure(error) }
            switch day("to") { case .success(let found): to = found; case .failure(let error): return .failure(error) }
            let start = from ?? .distantPast
            let end = to.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } ?? tomorrow
            guard start < end else { return .failure(BridgeError("from= must not come after to=")) }
            return .success((start..<end, "days"))
        }
        let name = text(query, "period")?.lowercased() ?? fallback
        func back(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today) ?? today }
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? today
        switch name {
        case "today": return .success((today..<tomorrow, name))
        case "yesterday": return .success((back(1)..<today, name))
        case "week", "days7": return .success((back(6)..<tomorrow, "week"))
        case "days30": return .success((back(29)..<tomorrow, name))
        case "month": return .success((month..<tomorrow, name))
        case "lastmonth":
            let start = calendar.date(byAdding: .month, value: -1, to: month) ?? month
            return .success((start..<month, name))
        case "quarter": return .success((FinancePeriod.quarter.range(now: now, calendar: calendar), name))
        case "year": return .success((FinancePeriod.year.range(now: now, calendar: calendar), name))
        case "all": return .success((Date.distantPast..<tomorrow, name))
        default: return .failure(BridgeError("period= must be today, yesterday, week, days30, month, lastmonth, quarter, year or all"))
        }
    }

    private static func rangeJSON(_ range: Range<Date>, _ name: String) -> [String: Any] {
        var item: [String: Any] = ["period": name,
                                   "to": dayFormat.string(from: range.upperBound.addingTimeInterval(-1))]
        if range.lowerBound > .distantPast { item["from"] = dayFormat.string(from: range.lowerBound) }
        return item
    }

    // MARK: Income over a period

    /// What came in over some days: per currency, in the main currency where
    /// a rate is set, and by product. `product=` keeps only those whose
    /// product has these words.
    static func paymentsSummary(_ query: [String: String]) -> Outcome {
        let span: (range: Range<Date>, name: String)
        switch days(query, fallback: "month") { case .success(let found): span = found; case .failure(let error): return .failure(error.message) }
        let filter = text(query, "product", limit: 200)?.lowercased()
        let list = PaymentLedger.shared.records.filter {
            span.range.contains($0.date) && (filter.map($0.product.lowercased().contains) ?? true)
        }
        let main = mainCurrency, rates = Self.rates
        var totals: [String: Double] = [:], total = 0.0, unrated: Set<String> = []
        var products: [String: (count: Int, totals: [String: Double], total: Double)] = [:]
        var dates: [Date: Double] = [:]
        let calendar = Calendar.current
        for record in list {
            totals[record.currency, default: 0] += record.amount
            let converted = IncomeRates.convert(record.amount, from: PaymentCurrency(rawValue: record.currency) ?? main, to: main, rates: rates)
            if let converted { total += converted } else { unrated.insert(record.currency) }
            let name = record.product.trimmingCharacters(in: .whitespaces)
            var line = products[name] ?? (0, [:], 0)
            line.count += 1
            line.totals[record.currency, default: 0] += record.amount
            line.total += converted ?? 0
            products[name] = line
            dates[calendar.startOfDay(for: record.date), default: 0] += converted ?? 0
        }
        let byProduct = products.sorted { $0.value.total != $1.value.total ? $0.value.total > $1.value.total : $0.key < $1.key }
            .prefix(30).map { name, line -> [String: Any] in
                ["product": name, "count": line.count, "totals": line.totals.mapValues(FinanceBook.cents),
                 "total": FinanceBook.cents(line.total), "said": saidTotals(line.totals)]
            }
        var reply = rangeJSON(span.range, span.name)
        reply["count"] = list.count
        reply["totals"] = totals.mapValues(FinanceBook.cents)
        reply["said"] = saidTotals(totals)
        reply["currency"] = main.rawValue
        reply["total"] = FinanceBook.cents(total)
        reply["totalSaid"] = main.total(FinanceBook.cents(total))
        if !unrated.isEmpty { reply["unrated"] = unrated.sorted() }
        reply["byProduct"] = Array(byProduct)
        if let best = dates.max(by: { $0.value < $1.value }), list.count > 1 {
            reply["bestDay"] = ["date": dayFormat.string(from: best.key), "total": FinanceBook.cents(best.value)]
        }
        return .success(reply)
    }

    // MARK: Finance: reading

    private static func pocketJSON(_ pocket: FinancePocket, _ book: FinanceBook, _ math: FinanceMath, _ sums: [UUID: Double]) -> [String: Any] {
        let balance = sums[pocket.id] ?? 0
        var item: [String: Any] = ["id": pocket.id.uuidString, "kind": pocket.kind.rawValue, "name": pocket.name,
                                   "balance": balance, "balanceSaid": (balance < 0 ? "−" : "") + math.currency.total(abs(balance))]
        if pocket.id == book.mainID { item["main"] = true }
        if let share = pocket.share, share > 0, pocket.id != book.mainID { item["share"] = share }
        if pocket.kind == .goal {
            if let target = pocket.target {
                item["target"] = target
                item["targetCurrency"] = pocket.targetCurrency ?? math.currency.rawValue
            }
            if let until = pocket.until { item["until"] = dayFormat.string(from: until) }
            if let target = math.limit(pocket.target, pocket.targetCurrency), target > 0 {
                item["left"] = FinanceBook.cents(max(0, target - balance))
                item["percent"] = Int((min(1, max(0, balance / target)) * 100).rounded(.down))
            }
            if let pace = math.pace(pocket, saved: balance, now: Date()) { item["perMonth"] = FinanceBook.cents(pace) }
        }
        return item
    }

    private static func operationJSON(_ item: FinanceOperation, _ book: FinanceBook) -> [String: Any] {
        var json: [String: Any] = ["id": item.id.uuidString, "kind": item.isMove ? "move" : "spend",
                                   "amount": item.amount, "currency": item.currency, "said": said(item.amount, item.currency),
                                   "note": item.note, "at": timeFormat.string(from: item.date),
                                   "from": book.pocket(item.from)?.name ?? ""]
        if let to = item.to { json["to"] = book.pocket(to)?.name ?? "" }
        if !item.isMove {
            let category = book.category(item.category) ?? book.categories.last
            json["category"] = category?.id ?? "other"
            json["categoryName"] = category?.name ?? ""
        }
        if item.repeatID != nil { json["repeating"] = true }
        if item.paymentID != nil { json["fromPayment"] = true }
        return json
    }

    private static func repeatJSON(_ item: FinanceRepeat, _ book: FinanceBook) -> [String: Any] {
        let category = book.category(item.category) ?? book.categories.last
        return ["id": item.id.uuidString, "amount": item.amount, "currency": item.currency, "said": said(item.amount, item.currency),
                "note": item.note, "every": item.every.rawValue, "next": dayFormat.string(from: item.next),
                "from": book.pocket(item.from)?.name ?? "", "category": category?.id ?? "other",
                "categoryName": category?.name ?? ""]
    }

    /// Wallets and goals with what lies in them, what was spent and came in
    /// over `period=` (the month by default) and by category, the month's
    /// limit, and the repeating payments ahead.
    static func financeStatus(_ query: [String: String]) -> Outcome {
        let span: (range: Range<Date>, name: String)
        switch days(query, fallback: "month") { case .success(let found): span = found; case .failure(let error): return .failure(error.message) }
        let book = FinanceStore.shared.book, math = financeMath
        let (sums, left) = math.balances()
        let spends = math.spends(span.range)
        let spent = FinanceBook.cents(math.spent(span.range)), income = FinanceBook.cents(math.income(span.range))
        let parts = math.parts(span.range), percents = FinanceMath.percents(parts.map(\.sum))
        let month = FinancePeriod.month.range(now: Date())
        let monthParts = Dictionary(math.parts(month).map { ($0.id, $0.sum) }, uniquingKeysWith: +)
        var reply = rangeJSON(span.range, span.name)
        reply["currency"] = math.currency.rawValue
        reply["wallets"] = book.wallets.map { pocketJSON($0, book, math, sums) }
        reply["goals"] = book.goals.map { pocketJSON($0, book, math, sums) }
        reply["spent"] = spent
        reply["spentSaid"] = math.currency.total(spent)
        reply["income"] = income
        reply["incomeSaid"] = math.currency.total(income)
        reply["byCategory"] = zip(parts, percents).map { part, percent -> [String: Any] in
            var item: [String: Any] = ["id": part.category.id, "name": part.category.name, "sum": FinanceBook.cents(part.sum),
                                       "count": part.count, "percent": percent]
            if let limit = math.limit(part.category.limit, part.category.limitCurrency) {
                item["monthLimit"] = FinanceBook.cents(limit)
                item["monthLeft"] = FinanceBook.cents(limit - (monthParts[part.category.id] ?? 0))
            }
            return item
        }
        if let daily = math.daily(now: Date()) {
            reply["limit"] = ["month": FinanceBook.cents(math.limit(book.monthLimit, book.limitCurrency) ?? 0),
                              "monthLeft": daily.month, "today": daily.today, "daysLeft": daily.days,
                              "keptForRepeats": FinanceBook.cents(daily.kept)]
        }
        reply["ahead"] = math.ahead.prefix(5).map { repeatJSON($0, book) }
        let unrated = left.union(math.unrated(spends))
        if !unrated.isEmpty { reply["unrated"] = unrated.map(\.rawValue).sorted() }
        return .success(reply)
    }

    /// The spends and moves over `period=` (the month by default), newest
    /// first: `kind=` spend, move or all, `category=`, `limit=` 1…200.
    static func financeList(_ query: [String: String]) -> Outcome {
        let span: (range: Range<Date>, name: String)
        switch days(query, fallback: "month") { case .success(let found): span = found; case .failure(let error): return .failure(error.message) }
        let book = FinanceStore.shared.book
        let kind = text(query, "kind")?.lowercased() ?? "all"
        guard ["spend", "move", "all"].contains(kind) else { return .failure("kind= must be spend, move or all") }
        var categoryID: String?
        if text(query, "category") != nil {
            switch category(query["category"], in: book) { case .success(let found): categoryID = found.id; case .failure(let error): return .failure(error.message) }
        }
        let limit = query["limit"].flatMap(Int.init) ?? 50
        guard (1...200).contains(limit) else { return .failure("limit= must be 1…200") }
        let other = book.categories.last?.id
        let list = financeMath.operations
            .filter { span.range.contains($0.date) }
            .filter { kind == "all" || (kind == "move") == $0.isMove }
            .filter { item in categoryID.map { !item.isMove && (book.category(item.category)?.id ?? other) == $0 } ?? true }
            .sorted { $0.date > $1.date }
        var reply = rangeJSON(span.range, span.name)
        reply["count"] = list.count
        reply["operations"] = list.prefix(limit).map { operationJSON($0, book) }
        reply["repeats"] = book.repeats.map { repeatJSON($0, book) }
        return .success(reply)
    }

    // MARK: Finance: writing

    /// A wallet or goal by id, by its name, or by a part of the name that
    /// fits only one.
    private static func pocket(_ raw: String?, in book: FinanceBook) -> Result<FinancePocket?, BridgeError> {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return .success(nil) }
        if let id = UUID(uuidString: raw), let found = book.pocket(id) { return .success(found) }
        let word = raw.lowercased()
        let exact = book.pockets.filter { $0.name.lowercased() == word }
        let partial = book.pockets.filter { $0.name.lowercased().contains(word) }
        if let found = exact.first ?? (partial.count == 1 ? partial.first : nil) { return .success(found) }
        return .failure(BridgeError("no wallet or goal \(raw); there are: \(book.pockets.map(\.name).joined(separator: ", "))"))
    }

    private static func category(_ raw: String?, in book: FinanceBook) -> Result<FinanceCategory, BridgeError> {
        let word = (raw ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        let exact = book.categories.filter { $0.id == word || $0.name.lowercased() == word }
        let partial = book.categories.filter { $0.name.lowercased().hasPrefix(word) }
        if !word.isEmpty, let found = exact.first ?? (partial.count == 1 ? partial.first : nil) { return .success(found) }
        return .failure(BridgeError("no category \(raw ?? ""); there are: \(book.categories.map { "\($0.name) (\($0.id))" }.joined(separator: ", "))"))
    }

    /// Now for today, noon for another day, as the page writes it.
    private static func moment(_ day: Date?) -> Date {
        let calendar = Calendar.current
        guard let day, !calendar.isDateInToday(day) else { return Date() }
        return noon(day)
    }
    private static func noon(_ day: Date) -> Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }

    /// A spend, as the page's line takes it: `text=` «500 кофе вчера»,
    /// «$10 Netflix каждый месяц», or `amount=` with `note=`. `currency=`,
    /// `category=`, `wallet=`, `date=` (YYYY-MM-DD) and `every=` (week,
    /// month, quarter, year) come over what the line says.
    static func financeSpend(_ query: [String: String]) -> Outcome {
        var line = FinanceLine()
        if let words = text(query, "text", limit: 300) {
            line = FinanceLine.read(words)
            if line.isIncome { return .failure("a plus is money that came in: use payments/add") }
        }
        if query["amount"] != nil {
            switch amount(query["amount"]) { case .success(let value): line.amount = value; case .failure(let error): return .failure(error.message) }
        }
        guard let value = line.amount, value > 0 else { return .failure("give amount= or text= with a sum, like text=500 кофе") }
        var code = line.currency?.rawValue ?? mainCurrency.rawValue
        switch currencyCode(query["currency"]) { case .success(let found): if let found { code = found }; case .failure(let error): return .failure(error.message) }
        if query["note"] != nil { line.note = text(query, "note", limit: 200) ?? "" }
        if let raw = text(query, "date") {
            guard let parsed = parseTime(raw), parsed.dayOnly else { return .failure("date= must be YYYY-MM-DD") }
            line.date = parsed.date
        }
        if let raw = text(query, "every")?.lowercased() {
            guard let every = FinanceRepeat.Every(rawValue: raw) else { return .failure("every= must be week, month, quarter or year") }
            line.every = every
        }
        let book = FinanceStore.shared.book
        let wallet: UUID
        switch pocket(query["wallet"], in: book) { case .success(let found): wallet = found?.id ?? book.mainID; case .failure(let error): return .failure(error.message) }
        let group: String
        if text(query, "category") != nil {
            switch category(query["category"], in: book) { case .success(let found): group = found.id; case .failure(let error): return .failure(error.message) }
        } else {
            // As the page does: «Другое» when nothing tells otherwise.
            group = book.guess(line.note) ?? "other"
        }
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        if let every = line.every {
            let item = FinanceRepeat(amount: value, currency: code, from: wallet, category: group, note: line.note,
                                     every: every, start: noon(line.date ?? today))
            FinanceStore.shared.change { $0.repeats.append(item) }
            // Today's, or one that began earlier, is written down at once.
            FinanceStore.shared.tick()
            let now = FinanceStore.shared.book
            var reply = repeatJSON(now.repeats.first { $0.id == item.id } ?? item, now)
            reply["written"] = now.operations.filter { $0.repeatID == item.id }.count
            return .success(reply)
        }
        if let day = line.date, calendar.startOfDay(for: day) > today {
            return .failure("a spend is for today or a day before; one to come goes with every=")
        }
        let item = FinanceOperation(amount: value, currency: code, from: wallet, category: group, note: line.note, date: moment(line.date))
        FinanceStore.shared.change { $0.operations.append(item) }
        let now = FinanceStore.shared.book, math = financeMath
        var reply = operationJSON(item, now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? Date()
        let spentToday = FinanceBook.cents(math.spent(today..<tomorrow))
        reply["spentTodaySaid"] = math.currency.total(spentToday)
        if let daily = math.daily(now: Date()) { reply["leftToday"] = daily.today; reply["leftMonth"] = daily.month }
        return .success(reply)
    }

    /// Money moved between wallets and goals: `amount=`, `to=`, `from=`
    /// (the main wallet by default), `currency=`, `note=`, `date=`.
    static func financeMove(_ query: [String: String]) -> Outcome {
        let value: Double
        switch amount(query["amount"]) { case .success(let found): value = found; case .failure(let error): return .failure(error.message) }
        var code = mainCurrency.rawValue
        switch currencyCode(query["currency"]) { case .success(let found): if let found { code = found }; case .failure(let error): return .failure(error.message) }
        let book = FinanceStore.shared.book
        guard text(query, "to") != nil else { return .failure("to= is required: a wallet or goal") }
        let from: UUID, to: UUID
        switch pocket(query["from"], in: book) { case .success(let found): from = found?.id ?? book.mainID; case .failure(let error): return .failure(error.message) }
        switch pocket(query["to"], in: book) {
        case .success(let found): guard let found else { return .failure("to= is required") }; to = found.id
        case .failure(let error): return .failure(error.message)
        }
        guard from != to else { return .failure("from= and to= are the same") }
        var day: Date?
        if let raw = text(query, "date") {
            guard let parsed = parseTime(raw), parsed.dayOnly else { return .failure("date= must be YYYY-MM-DD") }
            guard Calendar.current.startOfDay(for: parsed.date) <= Calendar.current.startOfDay(for: Date()) else {
                return .failure("a move is for today or a day before")
            }
            day = parsed.date
        }
        let item = FinanceOperation(amount: value, currency: code, from: from, to: to, note: text(query, "note", limit: 200) ?? "", date: moment(day))
        FinanceStore.shared.change { $0.operations.append(item) }
        let now = FinanceStore.shared.book, math = financeMath
        let (sums, _) = math.balances()
        var reply = operationJSON(item, now)
        reply["fromBalance"] = sums[from] ?? 0
        reply["toBalance"] = sums[to] ?? 0
        return .success(reply)
    }

    /// A spend or move by its id, or a repeating payment by its id: those it
    /// wrote down before stay, only the next ones are not written.
    static func financeDelete(_ query: [String: String]) -> Outcome {
        guard let raw = query["id"], let id = UUID(uuidString: raw) else { return .failure("id= must be an id from finance/list") }
        let book = FinanceStore.shared.book
        if let item = book.operations.first(where: { $0.id == id }) {
            FinanceStore.shared.change { $0.operations.removeAll { $0.id == id } }
            return .success(["deleted": true, "kind": item.isMove ? "move" : "spend", "said": said(item.amount, item.currency), "note": item.note])
        }
        if let item = book.repeats.first(where: { $0.id == id }) {
            FinanceStore.shared.change { $0.repeats.removeAll { $0.id == id } }
            return .success(["deleted": true, "kind": "repeat", "said": said(item.amount, item.currency), "note": item.note])
        }
        return .failure("no spend, move or repeating payment \(raw)")
    }
}
