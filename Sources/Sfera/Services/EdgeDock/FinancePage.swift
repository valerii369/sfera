// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import Combine
import AppKit
import SwiftUI

enum FinanceTab: String, CaseIterable, Identifiable {
    case overview, income, spending, savings, wallets
    var id: String { rawValue }
    func title(_ ru: Bool) -> String {
        switch self {
        case .overview: ru ? "Обзор" : "Overview"
        case .income: ru ? "Доход" : "Income"
        case .spending: ru ? "Траты" : "Spending"
        case .savings: ru ? "Копилки" : "Savings"
        case .wallets: ru ? "Кошельки" : "Wallets"
        }
    }
}

/// The overview's blocks that Settings can take off.
enum FinancePart: String, CaseIterable, Identifiable {
    case daily, ring, ahead
    var id: String { rawValue }
    static let everything = allCases.map(\.rawValue).joined(separator: ",")
    static func shown(_ raw: String) -> Set<FinancePart> { Set(raw.split(separator: ",").compactMap { FinancePart(rawValue: String($0)) }) }
    func title(_ ru: Bool) -> String {
        switch self {
        case .daily: ru ? "Сегодня можно" : "Today's room"
        case .ring: ru ? "На что ушло" : "Where it went"
        case .ahead: ru ? "Впереди" : "Ahead"
        }
    }
}

/// The side panel's Finance page: the whole picture, what came in, what was
/// spent, what is being saved and where it lies.
struct EdgeDockFinanceView: View {
    var preview = false
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.financePage) private var tabID = FinanceTab.overview.rawValue
    /// The tab asked to open its entry form at once.
    @State private var asks: FinanceTab?

    static let tabsHeight: CGFloat = 28
    static let gap: CGFloat = 12
    private var ru: Bool { l10n.language == .ru }
    private var tab: FinanceTab { FinanceTab(rawValue: tabID) ?? .overview }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            FinanceSwitch(items: FinanceTab.allCases, chosen: tab, fills: true, title: { $0.title(ru) }) { asks = nil; tabID = $0.rawValue }
                .frame(height: Self.tabsHeight)
                .padding(.horizontal, 4)
            switch tab {
            case .income: EdgeDockIncomeView(preview: preview)
            case .overview: page { FinanceOverview(ru: ru) { ask($0) } }
            case .spending: page { FinanceSpending(ru: ru, asked: asks == .spending) }
            case .savings: page { FinanceSavings(ru: ru, asked: asks == .savings) }
            case .wallets: page { FinanceWallets(ru: ru) }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func ask(_ tab: FinanceTab) {
        asks = tab
        withAnimation(.easeInOut(duration: 0.2)) { tabID = tab.rawValue }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .softEdges(top: 6, bottom: 12)
        .padding(.top, -6)
        .frame(maxHeight: .infinity, alignment: .top)
        .id(tab)
    }
}

/// What every tab reads: the book, the payments and the main currency.
private struct FinanceReader: DynamicProperty {
    @ObservedObject var store = FinanceStore.shared
    @ObservedObject var ledger = PaymentLedger.shared
    @AppStorage(DefaultsKey.incomeRates) private var rates = "{}"
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var code = PaymentCurrency.usd.rawValue

    var currency: PaymentCurrency { PaymentCurrency(rawValue: code) ?? .usd }
    var math: FinanceMath { FinanceMath(book: store.book, payments: ledger.records, currency: currency, rates: IncomeTable.read(rates)) }
    var money: FinanceMoney { FinanceMoney(currency: currency) }
}

private func financeTotal(_ text: String, value: Double) -> some View {
    Text(text).font(.system(size: 28, weight: .medium)).monospacedDigit()
        .contentTransition(.numericText(value: value))
        .lineLimit(1).minimumScaleFactor(0.5)
        .animation(.easeInOut(duration: 0.35), value: value)
}

private func financeCaption(_ text: String) -> some View {
    Text(text).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.55)).lineLimit(1)
}

private func financeTitle(_ text: String) -> some View {
    Text(text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
}

private func financeWarning(_ left: Set<PaymentCurrency>, ru: Bool) -> String? {
    guard !left.isEmpty else { return nil }
    return (ru ? "Нет курса, не учтено: " : "No rate, not counted: ") + left.map(\.rawValue).sorted().joined(separator: ", ")
}

/// A tab with nothing in it yet: what it is for, in the middle of its width.
struct FinanceEmpty: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(.white.opacity(0.35)).frame(height: 28)
            Text(title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.75))
            Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity).padding(.vertical, 28)
    }
}

// MARK: - Overview

private struct FinanceOverview: View {
    let ru: Bool
    let open: (FinanceTab) -> Void
    private var data = FinanceReader()
    @AppStorage(DefaultsKey.financePeriod) private var periodID = FinancePeriod.month.rawValue
    @AppStorage(DefaultsKey.financeParts) private var parts = FinancePart.everything
    @State private var now = Date()
    private let clock = Timer.publish(every: 60, tolerance: 10, on: .main, in: .common).autoconnect()

    init(ru: Bool, open: @escaping (FinanceTab) -> Void) { self.ru = ru; self.open = open }

    private var period: FinancePeriod { FinancePeriod(rawValue: periodID) ?? .month }

    var body: some View {
        let math = data.math, money = data.money, shown = FinancePart.shown(parts)
        let (sums, left) = math.balances()
        let wallets = math.book.wallets.reduce(0) { $0 + (sums[$1.id] ?? 0) }
        let goals = math.book.goals.reduce(0) { $0 + (sums[$1.id] ?? 0) }
        let moment = max(now, Date())
        let range = period.range(now: moment)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    financeTotal(money.exact(wallets + goals), value: wallets + goals)
                    financeCaption(goals == 0 && math.book.goals.isEmpty ? (ru ? "всего денег сейчас" : "all the money now")
                                   : (ru ? "в кошельках \(money.about(wallets)) · в копилках \(money.about(goals))"
                                         : "wallets \(money.about(wallets)) · savings \(money.about(goals))"))
                    if let warning = financeWarning(left, ru: ru) {
                        Text(warning).font(.system(size: 10.5)).foregroundStyle(.orange).lineLimit(1)
                            .help(ru ? "Курс задаётся в настройках «Панели дохода»" : "Set the rate in the Income panel's settings")
                    }
                }
                Spacer(minLength: 6)
                StickerIcon(symbol: "plus", help: ru ? "Внести трату" : "Add spending", size: 28) { open(.spending) }
            }
            FinanceSwitch(items: FinancePeriod.allCases, chosen: period, fills: true, title: { $0.title(ru) }) { periodID = $0.rawValue }
            flow(math, money, range, moment)
            if shown.contains(.daily), let daily = math.daily(now: moment) { room(daily, money) }
            if shown.contains(.ring) { ring(math, money, range) }
            if shown.contains(.ahead), !math.ahead.isEmpty { ahead(math, moment) }
        }
        .onReceive(clock) { now = $0 }
    }

    private func flow(_ math: FinanceMath, _ money: FinanceMoney, _ range: Range<Date>, _ now: Date) -> some View {
        let income = math.income(range), spent = math.spent(range), before = period.before(now: now)
        return HStack(spacing: 8) {
            side(ru ? "Пришло" : "Came in", (income > 0 ? "+" : "") + money.exact(income), income > 0 ? incomeGreen : .white, before.map { change(income, math.income($0)) }) { open(.income) }
            side(ru ? "Ушло" : "Went out", money.exact(-spent), .white, before.map { change(spent, math.spent($0)) }) { open(.spending) }
        }
        .animation(.easeInOut(duration: 0.3), value: income - spent)
    }

    /// Against as many days of the period before.
    private func change(_ value: Double, _ before: Double) -> String {
        guard before > 0 else { return ru ? "раньше не было" : "none before" }
        let part = Int(((value - before) / before * 100).rounded())
        let than: String = switch period {
        case .days7: ru ? "к прошлым 7 дням" : "on the last 7 days"
        case .month: ru ? "к прошлому месяцу" : "on last month"
        case .quarter: ru ? "к прошлому кварталу" : "on last quarter"
        case .year, .all: ru ? "к прошлому году" : "on last year"
        }
        return (part > 0 ? "+" : part < 0 ? "−" : "") + "\(abs(part))% " + than
    }

    private func side(_ title: String, _ sum: String, _ color: Color, _ note: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                Text(sum).font(.system(size: 17, weight: .medium)).monospacedDigit().foregroundStyle(color)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let note { Text(note).font(.system(size: 9.5)).monospacedDigit().foregroundStyle(.white.opacity(0.45)).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .padding(.horizontal, 11).padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(FinanceBlock())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func room(_ daily: FinanceMath.Daily, _ money: FinanceMoney) -> some View {
        let over = daily.today < 0
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(over ? (ru ? "Сегодня сверх нормы" : "Over for today") : (ru ? "Сегодня можно ещё" : "Room for today"))
                    .font(.system(size: 12, weight: .medium))
                financeCaption((ru ? "до конца месяца " : "left this month ") + money.about(daily.month - daily.kept))
                    .help(ru ? "Лимит месяца минус траты и платежи, которые ещё впереди, поделённые на оставшиеся дни" : "The month's limit less spending and the payments ahead, over the days left")
            }
            Spacer(minLength: 6)
            Text(money.about(abs(daily.today))).font(.system(size: 17, weight: .medium)).monospacedDigit()
                .foregroundStyle(over ? .orange : .white).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .modifier(FinanceBlock())
    }

    private struct Slice: Identifiable {
        let id: String
        let name: String
        let color: Color
        let sum: Double
    }

    private func ring(_ math: FinanceMath, _ money: FinanceMoney, _ range: Range<Date>) -> some View {
        let parts = math.parts(range), all = parts.reduce(0) { $0 + $1.sum }
        // Six at most: the small ones join, «Другое» among them, or there would
        // be two grey lines saying nearly the same.
        let named = parts.filter { $0.id != math.book.categories.last?.id }
        let kept = parts.count > 6 ? Array(named.prefix(5)) : parts
        var slices = kept.map { Slice(id: $0.id, name: $0.category.name, color: FinanceColor.of($0.category), sum: $0.sum) }
        if parts.count > 6 {
            slices.append(Slice(id: "+", name: ru ? "Остальное" : "The rest", color: FinanceColor.rest, sum: all - kept.reduce(0) { $0 + $1.sum }))
        }
        let percents = FinanceMath.percents(slices.map(\.sum))
        return VStack(alignment: .leading, spacing: 10) {
            financeTitle(ru ? "На что ушло" : "Where it went")
            if slices.isEmpty {
                Text(ru ? "Трат за этот период нет" : "Nothing spent over this period")
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
            } else {
                HStack(spacing: 16) {
                    ZStack {
                        FinanceRing(shares: slices.map { ($0.color, $0.sum / all) }, width: 11)
                        VStack(spacing: 0) {
                            Text(money.about(all)).font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                            Text(ru ? "потрачено" : "spent").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(.horizontal, 16)
                    }
                    .frame(width: 104, height: 104)
                    VStack(spacing: 6) {
                        ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                            HStack(spacing: 6) {
                                Circle().fill(slice.color).frame(width: 7, height: 7)
                                Text(slice.name).font(.system(size: 11.5)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(money.about(slice.sum)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                                Text("\(percents[index])%").font(.system(size: 11.5, weight: .semibold)).frame(width: 32, alignment: .trailing)
                            }
                            .monospacedDigit()
                        }
                    }
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FinanceBlock())
    }

    private func ahead(_ math: FinanceMath, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            financeTitle(ru ? "Впереди" : "Ahead")
            ForEach(math.ahead.prefix(3)) { item in
                let category = math.book.category(item.category)
                HStack(spacing: 8) {
                    FinanceMark(symbol: category?.symbol ?? "circle.grid.2x2", color: FinanceColor.of(category), size: 24)
                    Text(item.note.isEmpty ? category?.name ?? "" : item.note).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(FinanceDay.title(item.next, ru: ru)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                    Text("−" + (PaymentCurrency(rawValue: item.currency) ?? .usd).total(item.amount)).font(.system(size: 12, weight: .semibold))
                }
                .monospacedDigit()
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FinanceBlock())
    }
}

/// Shares around a circle, a small gap between them, from the top.
struct FinanceRing: View {
    let shares: [(Color, Double)]
    let width: CGFloat

    var body: some View {
        GeometryReader { g in
            let round = max(1, .pi * (min(g.size.width, g.size.height) - width))
            // The round ends take half a width each; two points stay between.
            let gap = shares.count > 1 ? Double((width + 2) / round) : 0
            ZStack {
                ForEach(Array(shares.enumerated()), id: \.offset) { index, share in
                    let from = shares.prefix(index).reduce(0) { $0 + $1.1 }
                    let start = from + gap / 2
                    // A sliver is still a dot.
                    let end = max(start + 0.0005, from + share.1 - gap / 2)
                    Circle().inset(by: width / 2).trim(from: start, to: min(1, end))
                        .stroke(share.0, style: StrokeStyle(lineWidth: width, lineCap: shares.count > 1 ? .round : .butt))
                        .rotationEffect(.degrees(-90))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Spending

private enum FinanceGrouping: String, CaseIterable, Identifiable {
    case days, categories
    var id: String { rawValue }
    func title(_ ru: Bool) -> String { self == .days ? (ru ? "Дни" : "Days") : (ru ? "Категории" : "Categories") }
}

private struct FinanceSpending: View {
    let ru: Bool
    let asked: Bool
    private var data = FinanceReader()
    @AppStorage(DefaultsKey.financePeriod) private var periodID = FinancePeriod.month.rawValue
    @AppStorage(DefaultsKey.financeGrouping) private var groupingID = FinanceGrouping.days.rawValue
    @State private var adding = false
    @State private var editing: UUID?
    @State private var deleting: UUID?
    @State private var opened: Set<String> = []
    @State private var limit = 60

    init(ru: Bool, asked: Bool) {
        self.ru = ru
        self.asked = asked
        _adding = State(initialValue: asked)
    }

    private var period: FinancePeriod { FinancePeriod(rawValue: periodID) ?? .month }
    private var grouping: FinanceGrouping { FinanceGrouping(rawValue: groupingID) ?? .days }

    var body: some View {
        let math = data.math, money = data.money, range = period.range(now: Date())
        let items = math.spends(range), sum = math.spent(range)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    financeTotal(money.exact(-sum), value: sum)
                    financeCaption(items.isEmpty ? (ru ? "трат нет" : "nothing spent") : count(items.count))
                    if let warning = financeWarning(math.unrated(items), ru: ru) {
                        Text(warning).font(.system(size: 10.5)).foregroundStyle(.orange).lineLimit(1)
                            .help(ru ? "Курс задаётся в настройках «Панели дохода»" : "Set the rate in the Income panel's settings")
                    }
                }
                Spacer(minLength: 6)
                StickerIcon(symbol: "plus", help: ru ? "Внести трату" : "Add spending", size: 28, active: adding) {
                    let open = !adding
                    close()
                    withAnimation(.easeOut(duration: 0.18)) { adding = open }
                }
            }
            FinanceSwitch(items: FinancePeriod.allCases, chosen: period, fills: true, title: { $0.title(ru) }) { limit = 60; periodID = $0.rawValue }
            if adding { FinanceDraftCard(ru: ru) { close() } }
            if !items.isEmpty {
                HStack {
                    financeTitle(ru ? "Траты" : "Spending")
                    Spacer()
                    FinanceSwitch(items: FinanceGrouping.allCases, chosen: grouping, title: { $0.title(ru) }) { groupingID = $0.rawValue }
                }
                if grouping == .days { days(items, math, money) } else { categories(items, math, money, range) }
            } else if !adding {
                FinanceEmpty(symbol: "creditcard", title: math.book.operations.contains { !$0.isMove } ? (ru ? "За этот период трат нет" : "Nothing spent over this period") : (ru ? "Трат пока нет" : "Nothing spent yet"),
                             text: ru ? "Нажмите «+» и напишите: 25 кофе вчера" : "Press + and write: 25 coffee yesterday")
            }
            if !math.book.repeats.isEmpty { repeating(math) }
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { adding = false; editing = nil; deleting = nil }
    }

    private func count(_ n: Int) -> String {
        guard ru else { return n == 1 ? "1 payment" : "\(n) payments" }
        let (tens, ones) = (n % 100, n % 10)
        return "\(n) " + ((11...14).contains(tens) ? "трат" : ones == 1 ? "трата" : (2...4).contains(ones) ? "траты" : "трат")
    }

    @ViewBuilder private func days(_ items: [FinanceOperation], _ math: FinanceMath, _ money: FinanceMoney) -> some View {
        let shown = items.prefix(limit)
        let groups = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }.sorted { $0.key > $1.key }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(groups, id: \.key) { day, list in
                HStack {
                    Text(FinanceDay.heading(day, ru: ru)).foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text(money.exact(-list.reduce(0) { $0 + (math.amount($1.amount, $1.currency) ?? 0) })).monospacedDigit().foregroundStyle(.white.opacity(0.75))
                }
                .font(.system(size: 11, weight: .medium)).padding(.horizontal, 4).padding(.top, day == groups.first?.key ? 0 : 8)
                ForEach(list) { row($0, math, dated: false) }
            }
            if items.count > limit {
                Button { limit += 60 } label: {
                    Text(ru ? "Показать ещё" : "Show more").font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .choice(false, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func categories(_ items: [FinanceOperation], _ math: FinanceMath, _ money: FinanceMoney, _ range: Range<Date>) -> some View {
        let parts = math.parts(range), percents = FinanceMath.percents(parts.map(\.sum)), most = parts.first?.sum ?? 1
        return VStack(spacing: 6) {
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                let open = opened.contains(part.id)
                // A category's limit is a month's.
                let cap = period == .month ? math.limit(part.category.limit, part.category.limitCurrency) : nil
                let over = cap.map { part.sum > $0 } ?? false
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { if open { opened.remove(part.id) } else { opened.insert(part.id) } }
                } label: {
                    HStack(spacing: 10) {
                        FinanceMark(symbol: part.category.symbol, color: FinanceColor.of(part.category))
                        VStack(spacing: 5) {
                            HStack(spacing: 6) {
                                Text(part.category.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                                Text("\(percents[index])%").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                                Spacer(minLength: 4)
                                Text(money.exact(part.sum)).font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(over ? .orange : .white)
                                if let cap { Text((ru ? "из " : "of ") + money.about(cap)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)) }
                                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.45))
                                    .rotationEffect(.degrees(open ? 90 : 0))
                            }
                            .monospacedDigit().lineLimit(1)
                            GeometryReader { g in
                                Capsule().fill(.white.opacity(0.08)).overlay(alignment: .leading) {
                                    Capsule().fill(over ? .orange : FinanceColor.of(part.category))
                                        .frame(width: max(4, g.size.width * min(1, part.sum / (cap ?? most))))
                                }
                            }
                            .frame(height: 4)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .modifier(FinanceBlock())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if open {
                    ForEach(items.filter { (math.book.category($0.category)?.id ?? math.book.categories.last?.id) == part.id }.prefix(limit)) {
                        row($0, math, dated: true).padding(.leading, 12)
                    }
                }
            }
        }
    }

    @ViewBuilder private func row(_ item: FinanceOperation, _ math: FinanceMath, dated: Bool) -> some View {
        if editing == item.id {
            FinanceDraftCard(source: .operation(item), kinds: [.spend], ru: ru) { close() }
        } else {
            let category = math.book.category(item.category)
            let own = PaymentCurrency(rawValue: item.currency) ?? math.currency
            Group {
                if deleting == item.id {
                    FinanceSure(text: (ru ? "Удалить " : "Delete ") + own.total(item.amount) + "?", ru: ru, cancel: close) {
                        FinanceStore.shared.change { $0.operations.removeAll { $0.id == item.id } }
                        close()
                    }
                } else {
                    HStack(spacing: 9) {
                        FinanceMark(symbol: category?.symbol ?? "circle.grid.2x2", color: FinanceColor.of(category), repeats: item.repeatID != nil)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.note.isEmpty ? category?.name ?? (ru ? "Другое" : "Other") : item.note).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text([dated ? FinanceDay.title(item.date, ru: ru) : item.note.isEmpty ? nil : category?.name,
                                  math.book.pockets.count > 1 ? math.book.pocket(item.from)?.name : nil].compactMap { $0 }.joined(separator: " · "))
                                .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("−" + own.total(item.amount)).font(.system(size: 12.5, weight: .semibold))
                            if own != math.currency {
                                Text(math.amount(item.amount, item.currency).map { "≈ " + data.money.exact($0) } ?? (ru ? "нет курса" : "no rate"))
                                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                            }
                        }
                        .monospacedDigit().fixedSize()
                        FinanceMore(ru: ru, items: [
                            NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { close(); withAnimation(.easeOut(duration: 0.18)) { editing = item.id } },
                            NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { close(); withAnimation(.easeOut(duration: 0.18)) { deleting = item.id } },
                        ])
                    }
                }
            }
            .frame(minHeight: 32)
            .padding(.leading, 9).padding(.trailing, 5).padding(.vertical, 5)
            .modifier(FinanceBlock())
        }
    }

    private func repeating(_ math: FinanceMath) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            financeTitle(ru ? "Повторяются" : "Repeating").padding(.top, 4)
            ForEach(math.ahead) { item in
                let category = math.book.category(item.category)
                let own = PaymentCurrency(rawValue: item.currency) ?? math.currency
                let name = item.note.isEmpty ? category?.name ?? "" : item.note
                if editing == item.id {
                    FinanceDraftCard(source: .repeating(item), kinds: [.spend], ru: ru) { close() }
                } else {
                    Group {
                        if deleting == item.id {
                            FinanceSure(text: ru ? "Больше не повторять «\(name)»?" : "Stop repeating “\(name)”?", ru: ru, cancel: close) {
                                FinanceStore.shared.change { $0.repeats.removeAll { $0.id == item.id } }
                                close()
                            }
                        } else {
                            HStack(spacing: 9) {
                                FinanceMark(symbol: category?.symbol ?? "circle.grid.2x2", color: FinanceColor.of(category))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text(item.every.title(ru) + (ru ? " · след. " : " · next ") + FinanceDay.title(item.next, ru: ru).lowercased())
                                        .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                Text("−" + own.total(item.amount)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit().fixedSize()
                                FinanceMore(ru: ru, items: [
                                    NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { close(); withAnimation(.easeOut(duration: 0.18)) { editing = item.id } },
                                    NotchMenuItem(title: ru ? "Не повторять" : "Stop", symbol: "trash") { close(); withAnimation(.easeOut(duration: 0.18)) { deleting = item.id } },
                                ])
                            }
                        }
                    }
                    .frame(minHeight: 32)
                    .padding(.leading, 9).padding(.trailing, 5).padding(.vertical, 5)
                    .modifier(FinanceBlock())
                }
            }
        }
    }
}

// MARK: - Savings

private struct FinanceSavings: View {
    let ru: Bool
    private var data = FinanceReader()
    @State private var adding = false
    @State private var editing: UUID?
    @State private var deleting: UUID?
    /// Money put in or taken back, and which.
    @State private var moving: (goal: UUID, back: Bool)?

    init(ru: Bool, asked: Bool) { self.ru = ru; _adding = State(initialValue: asked) }

    var body: some View {
        let math = data.math, money = data.money, sums = math.balances().sums, goals = math.book.goals
        let saved = goals.reduce(0) { $0 + (sums[$1.id] ?? 0) }
        let wanted = goals.reduce(0) { $0 + (math.limit($1.target, $1.targetCurrency) ?? 0) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    financeTotal(money.exact(saved), value: saved)
                    financeCaption(goals.isEmpty ? (ru ? "отложено" : "saved") : (ru ? "отложено из \(money.about(wanted))" : "saved of \(money.about(wanted))"))
                }
                Spacer(minLength: 6)
                StickerIcon(symbol: "plus", help: ru ? "Новая копилка" : "A new goal", size: 28, active: adding) {
                    let open = !adding
                    close()
                    withAnimation(.easeOut(duration: 0.18)) { adding = open }
                }
            }
            if adding { FinancePocketCard(kind: .goal, ru: ru) { close() } }
            ForEach(goals) { goal in
                if editing == goal.id {
                    FinancePocketCard(kind: .goal, pocket: goal, ru: ru) { close() }
                } else {
                    card(goal, sums[goal.id] ?? 0, math, money)
                }
                if let moving, moving.goal == goal.id {
                    FinanceDraftCard(kinds: [.move], startKind: .move, startFrom: moving.back ? goal.id : nil,
                                     startTo: moving.back ? math.book.mainID : goal.id, ru: ru) { close() }
                        .id("\(goal.id)\(moving.back)")
                }
            }
            if goals.isEmpty, !adding {
                FinanceEmpty(symbol: "target", title: ru ? "Копилок пока нет" : "No goals yet",
                             text: ru ? "Машина, дом, поездка: нажмите «+»" : "A car, a house, a trip: press +")
            }
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { adding = false; editing = nil; deleting = nil; moving = nil }
    }
    private func move(_ goal: FinancePocket, back: Bool) {
        let same = moving?.goal == goal.id && moving?.back == back
        close()
        if !same { withAnimation(.easeOut(duration: 0.18)) { moving = (goal.id, back) } }
    }

    private func card(_ goal: FinancePocket, _ saved: Double, _ math: FinanceMath, _ money: FinanceMoney) -> some View {
        let target = math.limit(goal.target, goal.targetCurrency) ?? 0, share = target > 0 ? min(1, max(0, saved / target)) : 0, full = target > 0 && saved >= target
        return Group {
            if deleting == goal.id {
                FinanceSure(text: saved == 0 ? (ru ? "Удалить копилку?" : "Delete the goal?")
                            : (ru ? "Удалить? \(money.about(saved)) вернутся в «\(math.book.pocket(math.book.mainID)?.name ?? "")»" : "Delete? \(money.about(saved)) go back to the main wallet"),
                            ru: ru, cancel: close) {
                    FinanceStore.shared.change { $0.remove(pocket: goal.id) }
                    close()
                }
                .frame(minHeight: 50)
            } else {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().inset(by: 2.5).stroke(incomeGreen.opacity(0.17), lineWidth: 5)
                        if share > 0 {
                            Circle().inset(by: 2.5).trim(from: 0, to: share)
                                .stroke(AngularGradient(colors: [incomeGreen.opacity(0.55), incomeGreen], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(share, 0.05))),
                                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        Image(systemName: full ? "checkmark" : goal.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(full ? incomeGreen : .white.opacity(0.9))
                    }
                    .frame(width: 50, height: 50)
                    .animation(.easeOut(duration: 0.4), value: share)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(goal.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text("\(Int((share * 100).rounded(.down)))%").font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(incomeGreen)
                        }
                        Text(money.exact(saved) + (ru ? " из " : " of ") + (target > 0 ? money.about(target) : (goal.targetCurrency.flatMap(PaymentCurrency.init) ?? math.currency).total(goal.target ?? 0))).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                        financeCaption(pace(goal, saved, full, math, money))
                    }
                    Spacer(minLength: 4)
                    StickerIcon(symbol: "plus", help: ru ? "Отложить" : "Put aside", size: 26, active: moving?.goal == goal.id && moving?.back == false) { move(goal, back: false) }
                    FinanceMore(ru: ru, items: [
                        NotchMenuItem(title: ru ? "Снять" : "Take back", symbol: "arrow.uturn.left", enabled: saved > 0) { move(goal, back: true) },
                        NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { close(); withAnimation(.easeOut(duration: 0.18)) { editing = goal.id } },
                        NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { close(); withAnimation(.easeOut(duration: 0.18)) { deleting = goal.id } },
                    ])
                }
            }
        }
        .padding(.leading, 11).padding(.trailing, 6).padding(.vertical, 10)
        .modifier(FinanceBlock())
    }

    private func pace(_ goal: FinancePocket, _ saved: Double, _ full: Bool, _ math: FinanceMath, _ money: FinanceMoney) -> String {
        if full { return ru ? "цель собрана" : "all there" }
        if let pace = math.pace(goal, saved: saved, now: Date()), let until = goal.until {
            return ru ? "\(money.about(pace))/мес до \(FinanceDay.short(until, ru: ru))" : "\(money.about(pace))/mo by \(FinanceDay.short(until, ru: ru))"
        }
        if goal.until != nil { return ru ? "срок прошёл" : "the day has passed" }
        guard let target = math.limit(goal.target, goal.targetCurrency) else { return ru ? "нет курса" : "no rate" }
        return ru ? "осталось \(money.about(max(0, target - saved)))" : "\(money.about(max(0, target - saved))) to go"
    }
}

// MARK: - Wallets

private struct FinanceWallets: View {
    let ru: Bool
    private var data = FinanceReader()
    @State private var adding = false
    @State private var moving = false
    @State private var editing: UUID?
    @State private var deleting: UUID?

    init(ru: Bool) { self.ru = ru }

    var body: some View {
        let math = data.math, money = data.money, (sums, left) = math.balances(), book = math.book
        let all = book.wallets.reduce(0) { $0 + (sums[$1.id] ?? 0) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    financeTotal(money.exact(all), value: all)
                    financeCaption(ru ? "в кошельках" : "in the wallets")
                    if let warning = financeWarning(left, ru: ru) { Text(warning).font(.system(size: 10.5)).foregroundStyle(.orange).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if book.pockets.count > 1 {
                    StickerIcon(symbol: "arrow.left.arrow.right", help: ru ? "Перевести между кошельками" : "Move between wallets", size: 28, active: moving) {
                        let open = !moving
                        close()
                        withAnimation(.easeOut(duration: 0.18)) { moving = open }
                    }
                }
                StickerIcon(symbol: "plus", help: ru ? "Новый кошелёк" : "A new wallet", size: 28, active: adding) {
                    let open = !adding
                    close()
                    withAnimation(.easeOut(duration: 0.18)) { adding = open }
                }
            }
            if adding { FinancePocketCard(kind: .wallet, ru: ru) { close() } }
            if moving { FinanceDraftCard(kinds: [.move], startKind: .move, ru: ru) { close() } }
            ForEach(book.wallets) { wallet in
                if editing == wallet.id {
                    FinancePocketCard(kind: .wallet, pocket: wallet, balance: sums[wallet.id] ?? 0, ru: ru) { close() }
                } else {
                    row(wallet, sums[wallet.id] ?? 0, book, money)
                }
            }
            if book.pockets.count > 1 { spread(book) }
            moves(math)
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { adding = false; moving = false; editing = nil; deleting = nil }
    }

    private func row(_ wallet: FinancePocket, _ sum: Double, _ book: FinanceBook, _ money: FinanceMoney) -> some View {
        let main = wallet.id == book.mainID
        return Group {
            if deleting == wallet.id {
                FinanceSure(text: ru ? "Удалить? Деньги и история перейдут в «\(book.pocket(book.mainID)?.name ?? "")»" : "Delete? Its money and history go to the main wallet",
                            ru: ru, cancel: close) {
                    FinanceStore.shared.change { $0.remove(pocket: wallet.id) }
                    close()
                }
            } else {
                HStack(spacing: 10) {
                    FinanceMark(symbol: wallet.symbol, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(wallet.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        if main { financeCaption(ru ? "сюда приходят поступления" : "payments land here") }
                    }
                    Spacer(minLength: 6)
                    Text(money.exact(sum)).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(sum < 0 ? .orange : .white).fixedSize()
                    FinanceMore(ru: ru, items: [
                        NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { close(); withAnimation(.easeOut(duration: 0.18)) { editing = wallet.id } },
                        NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash", enabled: !main) { close(); withAnimation(.easeOut(duration: 0.18)) { deleting = wallet.id } },
                    ])
                }
            }
        }
        .frame(minHeight: 34)
        .padding(.leading, 10).padding(.trailing, 5).padding(.vertical, 6)
        .modifier(FinanceBlock())
    }

    /// Each new payment laid out by itself: so much here, so much there.
    private func spread(_ book: FinanceBook) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ru ? "Раскладывать поступления" : "Spread the payments").font(.system(size: 12.5, weight: .semibold))
                    financeCaption(ru ? "каждое новое — сразу по кошелькам и копилкам" : "each new one, over wallets and goals")
                }
                Spacer(minLength: 6)
                Toggle("", isOn: Binding { book.spreads } set: { on in FinanceStore.shared.change { $0.spreads = on } })
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            if book.spreads {
                ForEach(book.pockets.filter { $0.id != book.mainID }) { pocket in
                    HStack(spacing: 8) {
                        Image(systemName: pocket.symbol).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).frame(width: 18)
                        Text(pocket.name).font(.system(size: 12)).lineLimit(1)
                        Spacer(minLength: 6)
                        stepper(pocket, room: 100 - book.shareSum)
                    }
                }
                HStack {
                    Text(ru ? "Остаётся в «\(book.pocket(book.mainID)?.name ?? "")»" : "Stays in \(book.pocket(book.mainID)?.name ?? "")").foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    Spacer()
                    Text("\(Int((100 - book.shareSum).rounded()))%").fontWeight(.semibold).monospacedDigit()
                }
                .font(.system(size: 12))
            }
        }
        .padding(11)
        .modifier(FinanceBlock())
    }

    private func stepper(_ pocket: FinancePocket, room: Double) -> some View {
        let share = pocket.share ?? 0
        func set(_ value: Double) {
            FinanceStore.shared.change { book in
                if let index = book.pockets.firstIndex(where: { $0.id == pocket.id }) { book.pockets[index].share = value > 0 ? value : nil }
            }
        }
        func arrow(_ symbol: String, _ on: Bool, _ value: Double) -> some View {
            Button { set(value) } label: {
                Image(systemName: symbol).font(.system(size: 8.5, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.3)
        }
        return HStack(spacing: 0) {
            arrow("chevron.left", share > 0, max(0, share - 5))
            Text("\(Int(share.rounded()))%").font(.system(size: 11.5, weight: .semibold)).monospacedDigit().frame(width: 36)
            arrow("chevron.right", room > 0, share + min(5, room))
        }
        .choice(share > 0)
    }

    @ViewBuilder private func moves(_ math: FinanceMath) -> some View {
        let book = math.book
        let list = math.operations.filter(\.isMove).sorted { $0.date > $1.date }.prefix(8)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                financeTitle(ru ? "Последние переводы" : "Latest transfers").padding(.top, 4)
                ForEach(list) { item in
                    let own = PaymentCurrency(rawValue: item.currency) ?? data.currency
                    Group {
                        if editing == item.id {
                            FinanceDraftCard(source: .operation(item), kinds: [.move], ru: ru) { close() }
                        } else if deleting == item.id {
                            FinanceSure(text: (ru ? "Удалить перевод " : "Delete the transfer ") + own.total(item.amount) + "?", ru: ru, cancel: close) {
                                FinanceStore.shared.change { $0.operations.removeAll { $0.id == item.id } }
                                close()
                            }
                        } else {
                            HStack(spacing: 6) {
                                Text(book.pocket(item.from)?.name ?? "").lineLimit(1)
                                Image(systemName: "arrow.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                                Text(book.pocket(item.to)?.name ?? "").lineLimit(1)
                                Text(FinanceDay.title(item.date, ru: ru)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(own.total(item.amount)).font(.system(size: 12, weight: .semibold)).monospacedDigit().fixedSize()
                                FinanceMore(ru: ru, items: [
                                    NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { close(); withAnimation(.easeOut(duration: 0.18)) { editing = item.id } },
                                    NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { close(); withAnimation(.easeOut(duration: 0.18)) { deleting = item.id } },
                                ])
                            }
                            .font(.system(size: 12, weight: .medium))
                        }
                    }
                    .frame(minHeight: 26)
                    .padding(.leading, editing == item.id ? 0 : 10).padding(.trailing, editing == item.id ? 0 : 5).padding(.vertical, editing == item.id ? 0 : 3)
                    .modifier(FinanceBlock())
                }
            }
        }
    }
}

// MARK: - Settings

/// Settings → Side panel → Finance.
struct FinanceSettings: View {
    let ru: Bool
    @ObservedObject private var store = FinanceStore.shared
    @AppStorage(DefaultsKey.financeRemind) private var remind = true
    @AppStorage(DefaultsKey.financeParts) private var parts = FinancePart.everything
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var code = PaymentCurrency.usd.rawValue
    @State private var fresh = ""
    @State private var deleting: FinanceCategory?

    /// A limit stays in the currency it was given in.
    private func symbol(_ own: String?) -> String { (PaymentCurrency(rawValue: own ?? code) ?? .usd).symbol }
    private func uses(_ category: FinanceCategory) -> Int {
        store.book.operations.filter { $0.category == category.id }.count + store.book.repeats.filter { $0.category == category.id }.count
    }
    private func remove(_ category: FinanceCategory) {
        store.change { book in
            for index in book.operations.indices where book.operations[index].category == category.id { book.operations[index].category = "other" }
            for index in book.repeats.indices where book.repeats[index].category == category.id { book.repeats[index].category = "other" }
            book.categories.removeAll { $0.id == category.id }
        }
    }

    @ViewBuilder private var cards: some View {
        SettingsCard(title: ru ? "Финансы" : "Finance") {
            SettingsRow(symbol: "gauge.with.needle", title: ru ? "Лимит трат на месяц" : "Monthly spending limit",
                        caption: ru ? "По нему «Обзор» считает, сколько можно потратить сегодня. Пусто — без лимита." : "The overview works out today's room from it. Empty: none.") {
                IncomeNumberField(value: Binding { store.book.monthLimit ?? 0 } set: { value in
                        store.change { book in
                            book.limitCurrency = value > 0 ? (book.monthLimit == nil ? code : book.limitCurrency ?? code) : nil
                            book.monthLimit = value > 0 ? value : nil
                        }
                    }, width: 130, unit: symbol(store.book.limitCurrency))
            }
            SettingsRow(symbol: "bell", title: ru ? "Напоминать о платежах" : "Remind of payments",
                        caption: ru ? "За день до повторяющегося платежа придёт карточка. Сам платёж запишется в траты в свой день." : "A card the day before a repeating payment. The payment itself is written down on its day.") {
                Toggle(ru ? "Напоминать о платежах" : "Remind of payments", isOn: $remind).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            SettingsRow(symbol: "square.grid.2x2", title: ru ? "Показывать в «Обзоре»" : "Show in the overview",
                        caption: ru ? "«Сегодня можно» появится, когда задан лимит." : "Today's room shows once a limit is set.") {
                HStack(spacing: 5) {
                    ForEach(FinancePart.allCases) { part in
                        let shown = FinancePart.shown(parts), on = shown.contains(part)
                        SettingsChip(part.title(ru), on: on) {
                            parts = FinancePart.allCases.filter { $0 == part ? !on : shown.contains($0) }.map(\.rawValue).joined(separator: ",")
                        }
                    }
                }
            }
        }
        SettingsCard(title: ru ? "Категории трат" : "Spending categories") {
            SettingsNote(ru ? "Рядом — лимит на месяц, если нужен. Траты удалённой категории перейдут в «Другое»." : "Beside each, a monthly limit if you want one. A deleted one's spending goes to Other.")
            HStack(spacing: 8) {
                TextField(ru ? "Новая категория" : "A new category", text: $fresh).onSubmit(add).settingsField()
                Button(ru ? "Добавить" : "Add", action: add).disabled(fresh.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 8) {
                ForEach(store.book.categories) { category in
                    HStack(spacing: 8) {
                        Image(systemName: category.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(FinanceColor.of(category)).frame(width: 20)
                        Text(category.name).lineLimit(1)
                        Spacer(minLength: 4)
                        IncomeNumberField(value: Binding { category.limit ?? 0 } set: { value in
                            store.change { book in
                                guard let index = book.categories.firstIndex(where: { $0.id == category.id }) else { return }
                                let old = book.categories[index]
                                book.categories[index].limitCurrency = value > 0 ? (old.limit == nil ? code : old.limitCurrency ?? code) : nil
                                book.categories[index].limit = value > 0 ? value : nil
                            }
                        }, width: 92, unit: symbol(category.limitCurrency))
                        Button { if uses(category) > 0 { deleting = category } else { remove(category) } } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary) }
                            .buttonStyle(.plain).help(ru ? "Удалить категорию" : "Delete the category")
                            .opacity(category.id == "other" ? 0 : 1).disabled(category.id == "other")
                    }
                    .padding(.leading, 10).padding(.trailing, 12)
                    .frame(height: 40)
                    .background(Capsule().fill(.primary.opacity(0.05)))
                }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) { cards }
        .alert(ru ? "Удалить категорию «\(deleting?.name ?? "")»?" : "Delete “\(deleting?.name ?? "")”?",
               isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, presenting: deleting) { category in
            Button(ru ? "Удалить" : "Delete", role: .destructive) { remove(category) }
            Button(ru ? "Отмена" : "Cancel", role: .cancel) {}
        } message: { category in
            Text(ru ? "Записей в ней: \(uses(category)). Они перейдут в «Другое»." : "Entries in it: \(uses(category)). They go to Other.")
        }
    }

    private func add() {
        let name = fresh.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !store.book.categories.contains(where: { $0.name.lowercased() == name.lowercased() }) else { return }
        store.change { book in
            // The first colour no other has; past eight they come round again.
            let taken = Set(book.categories.map(\.color))
            let color = FinanceColor.ring.indices.first { !taken.contains($0) } ?? book.categories.count % FinanceColor.ring.count
            // «Другое» stays the last.
            book.categories.insert(FinanceCategory(id: UUID().uuidString, name: name, symbol: "tag", color: color), at: max(0, book.categories.count - 1))
        }
        fresh = ""
    }
}
