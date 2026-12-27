// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The side panel's income page: every payment over a period, by day, month
/// or product, each to be changed or deleted, and new ones put in by hand.
struct EdgeDockIncomeView: View {
    var preview = false
    @ObservedObject private var ledger = PaymentLedger.shared
    @ObservedObject private var practice = PaymentLedger.practice
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.incomeListPeriod) private var periodID = IncomeListPeriod.month.rawValue
    @AppStorage(DefaultsKey.incomeListGrouping) private var groupingID = IncomeGrouping.days.rawValue
    /// Its own dates, in seconds; 0, not chosen yet.
    @AppStorage(DefaultsKey.incomeListFrom) private var fromTime = 0.0
    @AppStorage(DefaultsKey.incomeListTo) private var toTime = 0.0
    @AppStorage(DefaultsKey.incomeRates) private var rates = "{}"
    @AppStorage(DefaultsKey.paymentFlowOn) private var flowOn = true
    @ObservedObject private var flow = PaymentFlow.shared
    /// The practice list, in place of the real one; never both at once.
    @State private var showsPractice = false
    @AppStorage(DefaultsKey.incomePanelOn) private var panelOn = true
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var currencyCode = PaymentCurrency.usd.rawValue

    private enum Edge { case from, to }
    @State private var adding = false
    @State private var editing: UUID?
    @State private var deleting: UUID?
    /// The months and products opened to their payments.
    @State private var opened: Set<String> = []
    @State private var picking: Edge?
    @State private var limit = Self.step
    @State private var today = Date()

    /// How many payments are drawn before «Показать ещё».
    private static let step = 60

    private var ru: Bool { l10n.language == .ru }
    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }
    private var period: IncomeListPeriod { IncomeListPeriod(rawValue: periodID) ?? .month }
    private var grouping: IncomeGrouping { IncomeGrouping(rawValue: groupingID) ?? .days }
    private var currency: PaymentCurrency { PaymentCurrency(rawValue: currencyCode) ?? .usd }
    private var from: Date {
        fromTime > 0 ? Date(timeIntervalSince1970: fromTime)
            : Calendar.current.dateInterval(of: .month, for: today)?.start ?? today
    }
    private var to: Date { toTime > 0 ? Date(timeIntervalSince1970: toTime) : today }

    private var items: [IncomeItem] {
        let range = period.range(from: from, to: to), table = IncomeTable.read(rates)
        func list(_ records: [PaymentRecord], practice: Bool) -> [IncomeItem] {
            records.filter { range.contains($0.date) }.map { record in
                IncomeItem(record: record, practice: practice,
                           amount: IncomeRates.convert(record.amount, from: PaymentCurrency(rawValue: record.currency) ?? currency,
                                                       to: currency, rates: table))
            }
        }
        return practising ? list(practice.records, practice: true) : list(ledger.records, practice: false)
    }

    private var practising: Bool { flowOn && showsPractice }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 10) {
            head(items)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if adding {
                        IncomeDraftCard(record: nil, products: products, ru: ru) { add($0) } cancel: { close() }
                    }
                    if items.isEmpty {
                        if !adding { empty }
                    } else {
                        list(items)
                    }
                }
                .padding(.top, 6).padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .softEdges(top: 6, bottom: 12)
            .padding(.top, -6)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 4)
        .frame(maxHeight: .infinity, alignment: .top)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in today = Date() }
    }

    private var products: [String] { IncomeGroup.products((practising ? practice : ledger).records, most: 6) }

    // MARK: Head

    private func head(_ items: [IncomeItem]) -> some View {
        let sum = items.reduce(0) { $0 + ($1.amount ?? 0) }
        return VStack(alignment: .leading, spacing: 10) {
            // The buttons lie over the sum's line: the facts below it run the whole
            // width. The plus stands last, as on the other tabs.
            ZStack(alignment: .topTrailing) {
                total(items, sum).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    if flowOn {
                        StickerIcon(symbol: "sparkles", help: practising ? (ru ? "К настоящим поступлениям" : "Back to the real payments")
                                        : (ru ? "Тренировочные поступления" : "Practice payments"), size: 28, active: practising) {
                            close()
                            limit = Self.step
                            withAnimation(.easeOut(duration: 0.18)) { showsPractice.toggle() }
                        }
                    }
                    NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 14, fresh: { moreMenu }) {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.white.opacity(0.08)))
                            .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                            .contentShape(Circle())
                    }
                    if practising {
                        StickerIcon(symbol: flow.running ? "stop.fill" : "play.fill",
                                    help: flow.running ? (ru ? "Остановить поток" : "Stop the flow") : (ru ? "Запустить поток" : "Start the flow"),
                                    size: 28, active: flow.running) { flow.running ? flow.stop() : flow.start() }
                            .disabled(!flow.canStart && !flow.running)
                    } else {
                        StickerIcon(symbol: "plus", help: ru ? "Внести поступление" : "Add a payment", size: 28, active: adding) {
                            let open = !adding
                            close()
                            withAnimation(.easeOut(duration: 0.18)) { adding = open }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                periodMenu
                Spacer(minLength: 6)
                FinanceSwitch(items: IncomeGrouping.allCases, chosen: grouping, title: { $0.title(ru) }) {
                    deleting = nil; editing = nil; limit = Self.step
                    groupingID = $0.rawValue
                }
            }
            .frame(height: 28)
            if period == .custom { ownDates }
        }
    }

    private func total(_ items: [IncomeItem], _ sum: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(money(sum))
                .font(.system(size: 28, weight: .medium)).monospacedDigit()
                .contentTransition(.numericText(value: sum))
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.trailing, flowOn ? 110 : 74)
                .animation(.easeInOut(duration: 0.35), value: sum)
            Text((practising ? (ru ? "тренировка · " : "practice · ") : "") + facts(items, sum))
                .font(.system(size: 10.5)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            if let left = left(items) {
                Text(left).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.orange).lineLimit(1)
                    .help(ru ? "Задайте курс: «…» → «Настроить…»" : "Set the rate: … → Settings…")
            }
        }
    }

    private var periodMenu: some View {
        let choices = IncomeListPeriod.allCases.map { item in
            NotchMenuItem(title: item.title(ru), checked: item == period) {
                limit = Self.step
                withAnimation(.easeOut(duration: 0.18)) { picking = nil; periodID = item.rawValue }
            }
        }
        return NotchMenuButton(title: ru ? "Период" : "Period", items: choices, cornerRadius: 14) {
            HStack(spacing: 6) {
                Image(systemName: "calendar").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Text(period.title(ru)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .choice(true)
            .contentShape(Capsule())
        }
        .fixedSize()
    }

    private var moreMenu: [NotchMenuItem] {
        [
            NotchMenuItem(title: ru ? "Панель сверху закреплена" : "Pinned at the top", checked: panelOn, symbol: "pin") { panelOn.toggle() },
            .separator,
            NotchMenuItem(title: ru ? "Настроить…" : "Settings…", symbol: "gearshape") { IncomePanelService.openSettings() },
        ]
    }

    /// «с 1 дек по 23 дек»: a click on a date opens the days below.
    private var ownDates: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(ru ? "с" : "from").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                dateButton(.from, from)
                Text(ru ? "по" : "to").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                dateButton(.to, to)
                Spacer(minLength: 0)
            }
            if let picking {
                IncomeDays(day: Binding(get: { picking == .from ? from : to }, set: { pick(picking, $0) }), locale: locale)
            }
        }
    }

    private func dateButton(_ edge: Edge, _ date: Date) -> some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { picking = picking == edge ? nil : edge } } label: {
            Text(day(date))
                .font(.system(size: 11.5, weight: .medium)).monospacedDigit().lineLimit(1)
                .padding(.horizontal, 10).frame(height: 24)
                .choice(picking == edge)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// The other date follows when they would cross.
    private func pick(_ edge: Edge, _ date: Date) {
        let (oldFrom, oldTo) = (from, to)
        fromTime = (edge == .from ? date : min(oldFrom, date)).timeIntervalSince1970
        toTime = (edge == .to ? date : max(oldTo, date)).timeIntervalSince1970
    }

    // MARK: Words

    /// Whole once it is large, with cents while small; as on the panel.
    private func money(_ value: Double) -> String {
        currency.total(value >= 1000 ? value.rounded() : (value * 100).rounded() / 100)
    }

    private func day(_ date: Date) -> String {
        let thisYear = Calendar.current.isDate(date, equalTo: today, toGranularity: .year)
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(locale)
        return date.formatted(thisYear ? format : format.year())
            .replacingOccurrences(of: "[ \u{00A0}\u{202F}]г\\.$", with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: "")
    }

    private func span(_ first: Date?, _ last: Date?) -> String {
        guard let first, let last else { return "" }
        let (a, b) = (day(first), day(last))
        if a == b { return a }
        // «2–23 дек»; in English the month leads, so it stays in full.
        if ru, Calendar.current.isDate(first, equalTo: last, toGranularity: .month) {
            return "\(Calendar.current.component(.day, from: first))–\(b)"
        }
        return "\(a) – \(b)"
    }

    private func count(_ n: Int) -> String {
        guard ru else { return n == 1 ? "1 payment" : "\(n) payments" }
        let (tens, ones) = (n % 100, n % 10)
        let word = (11...14).contains(tens) ? "поступлений" : ones == 1 ? "поступление"
            : (2...4).contains(ones) ? "поступления" : "поступлений"
        return "\(n) \(word)"
    }

    private func facts(_ items: [IncomeItem], _ sum: Double) -> String {
        guard !items.isEmpty else { return ru ? "поступлений нет" : "no payments" }
        var parts = [count(items.count), span(items.map(\.record.date).min(), items.map(\.record.date).max())]
        let counted = items.filter { $0.amount != nil }.count
        if counted > 1 {
            let average = sum / Double(counted)
            parts.append((ru ? "в среднем " : "average ") + currency.total(average >= 10 ? average.rounded() : (average * 100).rounded() / 100))
        }
        return parts.joined(separator: " · ")
    }

    private func left(_ items: [IncomeItem]) -> String? {
        var sums: [PaymentCurrency: Double] = [:]
        for item in items where item.amount == nil {
            if let code = PaymentCurrency(rawValue: item.record.currency) { sums[code, default: 0] += item.record.amount }
        }
        guard !sums.isEmpty else { return nil }
        return (ru ? "Нет курса, не учтено: " : "No rate, not counted: ")
            + sums.keys.sorted { $0.rawValue < $1.rawValue }.map { $0.total(sums[$0] ?? 0) }.joined(separator: ", ")
    }

    private func title(_ group: IncomeGroup) -> String {
        guard let date = group.date else {
            return group.name.isEmpty ? (ru ? "Без названия" : "No name") : group.name
        }
        if grouping == .months {
            let text = date.formatted(.dateTime.month(.wide).locale(locale))
            let thisYear = Calendar.current.isDate(date, equalTo: today, toGranularity: .year)
            let name = text.prefix(1).uppercased() + text.dropFirst()
            return thisYear ? name : "\(name) \(Calendar.current.component(.year, from: date))"
        }
        if Calendar.current.isDateInToday(date) { return (ru ? "Сегодня, " : "Today, ") + day(date) }
        if Calendar.current.isDateInYesterday(date) { return (ru ? "Вчера, " : "Yesterday, ") + day(date) }
        return day(date) + ", " + date.formatted(.dateTime.weekday(.abbreviated).locale(locale)).lowercased()
    }

    // MARK: List

    @ViewBuilder private func list(_ items: [IncomeItem]) -> some View {
        let groups = IncomeGroup.make(items, by: grouping)
        if grouping == .days {
            let shown = cut(groups)
            ForEach(shown) { group in
                HStack {
                    Text(title(group)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 6)
                    Text(money(group.sum)).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 4)
                .padding(.top, group.id == shown.first?.id ? 0 : 8)
                ForEach(group.items) { row($0) }
            }
        } else {
            let all = groups.reduce(0) { $0 + $1.sum }
            let largest = groups.map(\.sum).max() ?? 0
            ForEach(groups) { group in
                card(group, share: all > 0 ? group.sum / all : 0, bar: largest > 0 ? group.sum / largest : 0)
                if opened.contains(group.id) {
                    ForEach(group.items.prefix(limit)) { row($0).padding(.leading, 12) }
                }
            }
        }
        if longest(groups) > limit {
            Button { limit += Self.step } label: {
                Text(ru ? "Показать ещё" : "Show more")
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(maxWidth: .infinity).frame(height: 28)
                    .choice(false, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// The first `limit` payments, still by day.
    private func cut(_ groups: [IncomeGroup]) -> [IncomeGroup] {
        var room = limit, shown: [IncomeGroup] = []
        for group in groups {
            guard room > 0 else { break }
            // A day is never split: its sum stands above its payments.
            shown.append(group)
            room -= group.items.count
        }
        return shown
    }

    private func longest(_ groups: [IncomeGroup]) -> Int {
        if grouping == .days {
            // Days left out, not the payments of a long last day.
            return cut(groups).count < groups.count ? .max : 0
        }
        return groups.filter { opened.contains($0.id) }.map(\.items.count).max() ?? 0
    }

    /// A month or a product: its sum, its share, when it came; a click opens
    /// its payments.
    private func card(_ group: IncomeGroup, share: Double, bar: Double) -> some View {
        let open = opened.contains(group.id)
        return Button {
            withAnimation(.easeOut(duration: 0.18)) {
                if open { opened.remove(group.id) } else { opened.insert(group.id) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(title(group)).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(money(group.sum)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                GeometryReader { g in
                    Capsule().fill(.white.opacity(0.08))
                        .overlay(alignment: .leading) {
                            Capsule().fill(incomeGreen).frame(width: bar > 0 ? max(4, g.size.width * bar) : 0)
                        }
                }
                .frame(height: 4)
                HStack {
                    Text("\(count(group.items.count)) · \(span(group.first, group.last))").lineLimit(1)
                    Spacer(minLength: 6)
                    Text(share > 0 && share < 0.005 ? "<1%" : "\(Int((share * 100).rounded()))%")
                }
                .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.55))
            }
            .padding(.horizontal, 11).padding(.vertical, 9)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func row(_ item: IncomeItem) -> some View {
        if editing == item.id {
            IncomeDraftCard(record: item.record, products: products, ru: ru) { change(item, $0) } cancel: { close() }
        } else {
            HStack(spacing: 8) {
                if deleting == item.id { sure(item) } else { facts(item) }
            }
            .frame(height: 32)
            .padding(.leading, 11).padding(.trailing, 6).padding(.vertical, 5)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
        }
    }

    @ViewBuilder private func facts(_ item: IncomeItem) -> some View {
        let own = PaymentCurrency(rawValue: item.record.currency) ?? currency
        // Under a product's own card its name would only repeat.
        let named = grouping != .products
        VStack(alignment: .leading, spacing: 2) {
            Text(named ? (item.record.product.isEmpty ? (ru ? "Без названия" : "No name") : item.record.product)
                       : day(item.record.date))
                .font(.system(size: 12, weight: .medium)).lineLimit(1)
            HStack(spacing: 4) {
                if item.practice { Image(systemName: "sparkles").font(.system(size: 9)) }
                Text(origin(item)).lineLimit(1)
            }
            .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
        }
        Spacer(minLength: 6)
        VStack(alignment: .trailing, spacing: 2) {
            Text(own.format(item.record.amount))
                .font(.system(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(incomeGreen)
            if own != currency {
                Text(item.amount.map { "≈ " + money($0) } ?? (ru ? "нет курса" : "no rate"))
                    .font(.system(size: 10.5)).monospacedDigit()
                    .foregroundStyle(item.amount == nil ? AnyShapeStyle(.orange) : AnyShapeStyle(.white.opacity(0.5)))
            }
        }
        .fixedSize()
        NotchMenuButton(title: ru ? "Действия" : "Actions", items: [
            NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") {
                close()
                withAnimation(.easeOut(duration: 0.18)) { editing = item.id }
            },
            NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") {
                close()
                withAnimation(.easeOut(duration: 0.18)) { deleting = item.id }
            },
        ], cornerRadius: 8) {
            Image(systemName: "ellipsis").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
    }

    /// Where it came from and when: «Почта · 13:28», with the day by month.
    private func origin(_ item: IncomeItem) -> String {
        var parts: [String] = []
        if grouping == .months { parts.append(day(item.record.date)) }
        if !item.record.source.isEmpty { parts.append(item.record.source) }
        // A past day put in by hand sits at its noon: the hour is not known.
        let time = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: item.record.date)
        if !(time.hour == 12 && time.minute == 0 && time.second == 0 && time.nanosecond == 0) {
            parts.append(item.record.date.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).locale(locale)))
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func sure(_ item: IncomeItem) -> some View {
        let sum = (PaymentCurrency(rawValue: item.record.currency) ?? currency).total(item.record.amount)
        Text(ru ? "Удалить \(sum)?" : "Delete \(sum)?").font(.system(size: 12, weight: .medium)).monospacedDigit().lineLimit(1)
        Spacer(minLength: 6)
        Button(ru ? "Отмена" : "Cancel") { withAnimation(.easeOut(duration: 0.18)) { deleting = nil } }
            .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
        Button {
            withAnimation(.easeOut(duration: 0.18)) {
                deleting = nil
                _ = (item.practice ? practice : ledger).delete(item.id)
            }
        } label: {
            Text(ru ? "Удалить" : "Delete").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.red)
                .padding(.horizontal, 10).frame(height: 24)
                .choice(false).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var empty: some View {
        let never = (practising ? practice : ledger).records.isEmpty
        let title = never ? (practising ? (ru ? "Тренировочных пока нет" : "No practice payments yet") : (ru ? "Поступлений пока нет" : "No payments yet"))
            : (ru ? "За этот период ничего не приходило" : "Nothing came in over this period")
        return FinanceEmpty(symbol: practising ? "sparkles" : "tray.and.arrow.down", title: title,
                            text: practising ? (ru ? "Нажмите ▶ вверху: деньги начнут приходить" : "Press ▶ above and they start coming in")
                                : (ru ? "Нажмите «+» и внесите первое" : "Press + to add one"))
    }

    // MARK: Actions

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { adding = false; editing = nil; deleting = nil }
    }

    private func add(_ draft: IncomeDraft) {
        let payment = Payment(amount: draft.amount, currency: draft.currency.rawValue, product: draft.product,
                              source: ru ? "Вручную" : "By hand", date: draft.date)
        ledger.add(payment)
        // The coins ring; the card stays away, or it would cover the very list
        // where the payment and the sum have just come in.
        if Calendar.current.isDateInToday(draft.date),
           UserDefaults.standard.object(forKey: DefaultsKey.paymentAlertSound) as? Bool ?? true {
            PaymentAlertSounds.play(PaymentAlertSounds.current)
        }
        // Out of the period shown, it would seem lost.
        if !period.range(from: from, to: to).contains(draft.date) { periodID = IncomeListPeriod.all.rawValue }
        close()
    }

    private func change(_ item: IncomeItem, _ draft: IncomeDraft) {
        var record = item.record
        record.amount = draft.amount
        record.currency = draft.currency.rawValue
        record.product = draft.product
        record.date = draft.date
        (item.practice ? practice : ledger).update(record)
        close()
    }
}

/// What the form gives back.
struct IncomeDraft {
    var amount: Double
    var currency: PaymentCurrency
    var product: String
    var date: Date
}

/// A payment put in or changed, in the page itself: the sum, for what, when.
private struct IncomeDraftCard: View {
    let record: PaymentRecord?
    let products: [String]
    let ru: Bool
    let save: (IncomeDraft) -> Void
    let cancel: () -> Void

    @State private var sum = ""
    @State private var currency = PaymentCurrency.chosen
    @State private var product = ""
    @State private var day = Date()
    @State private var picking = false
    @State private var loaded = false
    @FocusState private var focus: Field?
    private enum Field { case sum, product }

    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }
    private var amount: Double { IncomeNumberField.number(sum) }
    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField(ru ? "Сумма" : "Sum", text: $sum)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .medium)).monospacedDigit()
                    .focused($focus, equals: .sum)
                    .padding(.horizontal, 9).frame(height: 32)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .onChange(of: sum) { _, typed in
                        let clean = IncomeNumberField.clean(typed)
                        if clean != typed { sum = clean }
                    }
                NotchMenuButton(title: ru ? "Валюта" : "Currency", items: PaymentCurrency.allCases.map { item in
                    NotchMenuItem(title: "\(item.symbol)  \(item.rawValue)", checked: item == currency) { currency = item }
                }, cornerRadius: 9) {
                    HStack(spacing: 5) {
                        Text(currency.symbol).font(.system(size: 14, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(width: 48, height: 32)
                    .choice(false, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
            }
            TextField(ru ? "За что: курс, консультация…" : "For what: a course, a consultation…", text: $product)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .focused($focus, equals: .product)
                .padding(.horizontal, 9).frame(height: 30)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            if !products.isEmpty {
                // The same name each time keeps a product in one group.
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(products, id: \.self) { name in
                            Button { product = name } label: {
                                Text(name).font(.system(size: 11, weight: .medium)).lineLimit(1)
                                    .foregroundStyle(.white.opacity(product == name ? 1 : 0.75))
                                    .padding(.horizontal, 9).frame(height: 22)
                                    .choice(product == name).contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    arrow("chevron.left", ru ? "Днём раньше" : "A day earlier") { move(-1) }
                    Button { withAnimation(.easeOut(duration: 0.18)) { picking.toggle() } } label: {
                        Text(dayTitle).font(.system(size: 11.5, weight: .medium)).monospacedDigit().lineLimit(1)
                            .frame(minWidth: 78).frame(height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(ru ? "Выбрать день" : "Pick a day")
                    arrow("chevron.right", ru ? "Днём позже" : "A day later") { move(1) }.disabled(isToday).opacity(isToday ? 0.35 : 1)
                }
                .choice(picking)
                Spacer(minLength: 4)
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button(action: done) {
                    Text(record == nil ? (ru ? "Внести" : "Add") : (ru ? "Сохранить" : "Save"))
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 24)
                        .background(Capsule().fill(.orange))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(amount <= 0).opacity(amount > 0 ? 1 : 0.45)
            }
            if picking { IncomeDays(day: $day, locale: locale) }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .onSubmit(done)
        .onExitCommand(perform: cancel)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let record {
                sum = IncomeNumberField.show(record.amount)
                currency = PaymentCurrency(rawValue: record.currency) ?? .chosen
                product = record.product
                day = record.date
            }
            DispatchQueue.main.async { focus = .sum }
        }
    }

    private func arrow(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var dayTitle: String {
        if isToday { return ru ? "Сегодня" : "Today" }
        if Calendar.current.isDateInYesterday(day) { return ru ? "Вчера" : "Yesterday" }
        return day.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    private func move(_ days: Int) {
        if let date = Calendar.current.date(byAdding: .day, value: days, to: day) { day = min(date, Date()) }
    }

    private func done() {
        guard amount > 0 else { return }
        save(IncomeDraft(amount: amount, currency: currency, product: product.trimmingCharacters(in: .whitespacesAndNewlines),
                         date: Self.moment(day, was: record?.date)))
    }

    /// The moment kept for the chosen day: a payment's own while its day
    /// stands, now for today, and noon for a past day, whose hour is not known.
    static func moment(_ day: Date, was: Date?, now: Date = Date(), calendar: Calendar = .current) -> Date {
        if let was, calendar.isDate(was, inSameDayAs: day) { return was }
        if calendar.isDate(day, inSameDayAs: now) { return now }
        return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }
}

/// The days to pick from, in the page itself: a pop-up of its own would take
/// the pointer off the side panel, and the panel would leave.
private struct IncomeDays: View {
    @Binding var day: Date
    let locale: Locale

    var body: some View {
        DatePicker("", selection: $day, in: ...Date(), displayedComponents: .date)
            .datePickerStyle(.graphical)
            .labelsHidden()
            .environment(\.locale, locale)
            .tint(.orange)
            .frame(maxWidth: .infinity)
    }
}
