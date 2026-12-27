// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The colours of the spending ring, one a category for good. Checked for
/// colour blindness against the dark glass; «Другое» is grey.
enum FinanceColor {
    static let ring: [Color] = [
        Color(red: 0.20, green: 0.55, blue: 0.93), Color(red: 0.91, green: 0.40, blue: 0.14),
        Color(red: 0.00, green: 0.66, blue: 0.53), Color(red: 0.82, green: 0.56, blue: 0.02),
        Color(red: 0.89, green: 0.30, blue: 0.55), Color(red: 0.04, green: 0.67, blue: 0.14),
        Color(red: 0.60, green: 0.53, blue: 0.94), Color(red: 0.92, green: 0.38, blue: 0.39),
    ]
    static let rest = Color(white: 0.55)
    static func of(_ category: FinanceCategory?) -> Color {
        guard let index = category?.color, index >= 0 else { return rest }
        return ring[index % ring.count]
    }
}

/// How the sums read everywhere in Finance: whole once large.
struct FinanceMoney {
    let currency: PaymentCurrency
    func exact(_ value: Double) -> String {
        let size = abs(value)
        return (value < 0 ? "−" : "") + currency.total(size >= 1000 ? size.rounded() : FinanceBook.cents(size))
    }
    func about(_ value: Double) -> String {
        let size = abs(value)
        return (value < 0 ? "−" : "") + currency.total(size >= 10 ? size.rounded() : FinanceBook.cents(size))
    }
}

/// A round mark: a symbol on its colour, as a category or a pocket has.
struct FinanceMark: View {
    let symbol: String
    var color = Color.white
    var size: CGFloat = 28
    var repeats = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(color == .white ? .white.opacity(0.85) : color)
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(color == .white ? 0.08 : 0.17)))
            .overlay(alignment: .bottomTrailing) {
                if repeats {
                    Image(systemName: "repeat").font(.system(size: 6.5, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 12, height: 12).background(Circle().fill(Color(white: 0.28)))
                        .offset(x: 2, y: 2)
                }
            }
    }
}

struct FinanceBlock: ViewModifier {
    var bright = false
    func body(content: Content) -> some View {
        content
            .background(.white.opacity(bright ? 0.06 : 0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(bright ? 0.14 : 0.065), lineWidth: bright ? 1 : 0.5))
    }
}

/// A few choices in one capsule, as over the income list.
/// Its views in a row, each as wide as its words plus an even share of what is
/// left: a long name keeps the same air at its sides as a short one.
private struct EvenRow: Layout {
    let fills: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.zero) }
        let own = sizes.reduce(0) { $0 + $1.width }
        let width = fills ? max(own, proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? own) : own
        return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0.sizeThatFits(.zero).width }
        let extra = subviews.isEmpty ? 0 : max(0, bounds.width - widths.reduce(0, +)) / CGFloat(subviews.count)
        var x = bounds.minX
        for (view, width) in zip(subviews, widths) {
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width + extra, height: bounds.height))
            x += width + extra
        }
    }
}

struct FinanceSwitch<Item: Identifiable & Equatable>: View {
    let items: [Item]
    let chosen: Item
    var fills = false
    let title: (Item) -> String
    let pick: (Item) -> Void

    var body: some View {
        EvenRow(fills: fills) {
            ForEach(items) { item in
                let on = item == chosen
                Button { withAnimation(.easeInOut(duration: 0.2)) { pick(item) } } label: {
                    SteadyLabel(text: title(item), size: 11, on: on)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.55))
                        .padding(.horizontal, fills ? 4 : 9)
                        .frame(maxWidth: fills ? .infinity : nil).frame(height: 24)
                        .background(Capsule().fill(.white.opacity(on ? 0.16 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }
}

/// A menu that looks like the choice it stands for.
struct FinanceChoice: View {
    let help: String
    let title: String
    var symbol: String?
    var color = Color.white
    var on = false
    let items: [NotchMenuItem]

    var body: some View {
        NotchMenuButton(title: help, items: items, cornerRadius: 12) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)).foregroundStyle(color == .white ? .white.opacity(0.75) : color) }
                Text(title).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).frame(height: 24)
            .choice(on)
            .contentShape(Capsule())
        }
    }
}

/// `‹ Сегодня ›`, and the month to pick from at a click.
struct FinanceDay: View {
    @Binding var day: Date
    @Binding var picking: Bool
    /// A repeating payment may begin on a day still to come.
    var ahead = false
    /// No day before this one.
    var from: Date?
    let ru: Bool

    private var last: Bool { !ahead && Calendar.current.isDateInToday(day) }
    private var first: Bool { from.map { Calendar.current.startOfDay(for: day) <= $0 } ?? false }

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left") { move(-1) }.disabled(first).opacity(first ? 0.35 : 1)
            Button { withAnimation(.easeOut(duration: 0.18)) { picking.toggle() } } label: {
                Text(Self.title(day, ru: ru)).font(.system(size: 11.5, weight: .medium)).monospacedDigit().lineLimit(1)
                    .frame(minWidth: 62).frame(height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(ru ? "Выбрать день" : "Pick a day")
            arrow("chevron.right") { move(1) }.disabled(last).opacity(last ? 0.35 : 1)
        }
        .choice(picking)
        .fixedSize()
    }

    private func arrow(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).frame(width: 22, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func move(_ days: Int) {
        guard let date = Calendar.current.date(byAdding: .day, value: days, to: day) else { return }
        day = ahead ? date : min(date, Date())
    }

    static func title(_ day: Date, ru: Bool) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return ru ? "Сегодня" : "Today" }
        if calendar.isDateInYesterday(day) { return ru ? "Вчера" : "Yesterday" }
        if calendar.isDateInTomorrow(day) { return ru ? "Завтра" : "Tomorrow" }
        return short(day, ru: ru)
    }
    /// Over a day's payments: «Сегодня, 23 дек», then «20 дек, вс».
    static func heading(_ day: Date, ru: Bool) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) || calendar.isDateInYesterday(day) { return title(day, ru: ru) + ", " + short(day, ru: ru) }
        return short(day, ru: ru) + ", " + day.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: ru ? "ru_RU" : "en_US"))).lowercased()
    }
    static func short(_ day: Date, ru: Bool) -> String {
        let format = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: ru ? "ru_RU" : "en_US"))
        let own = Calendar.current.isDate(day, equalTo: Date(), toGranularity: .year)
        return day.formatted(own ? format : format.year())
            .replacingOccurrences(of: "[ \u{00A0}\u{202F}]г\\.$", with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: "")
    }
}

struct FinanceDays: View {
    @Binding var day: Date
    var from: Date?
    var ahead = false
    let ru: Bool

    var body: some View {
        DatePicker("", selection: $day, in: (from ?? .distantPast)...(ahead ? Date.distantFuture : Date()), displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden()
            .environment(\.locale, Locale(identifier: ru ? "ru_RU" : "en_US"))
            .tint(.orange).frame(maxWidth: .infinity)
    }
}

/// The field every Finance form uses.
struct FinanceField: ViewModifier {
    var height: CGFloat = 32
    func body(content: Content) -> some View {
        content.textFieldStyle(.plain)
            .padding(.horizontal, 9).frame(height: height)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

/// «Отмена» and the one orange button.
struct FinanceDone: View {
    let title: String
    let ready: Bool
    let ru: Bool
    let cancel: () -> Void
    let done: () -> Void

    var body: some View {
        Button(ru ? "Отмена" : "Cancel", action: cancel)
            .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
        Button(action: done) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).frame(height: 24)
                .background(Capsule().fill(.orange)).contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(!ready).opacity(ready ? 1 : 0.45)
    }
}

/// «…» at a row's end.
struct FinanceMore: View {
    let ru: Bool
    let items: [NotchMenuItem]
    var body: some View {
        NotchMenuButton(title: ru ? "Действия" : "Actions", items: items, cornerRadius: 8) {
            Image(systemName: "ellipsis").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
    }
}

/// «Удалить …?» in the row's own place.
struct FinanceSure: View {
    let text: String
    let ru: Bool
    let cancel: () -> Void
    let delete: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(text).font(.system(size: 12, weight: .medium)).monospacedDigit().lineLimit(2)
            Spacer(minLength: 6)
            Button(ru ? "Отмена" : "Cancel", action: cancel)
                .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
            Button(action: delete) {
                Text(ru ? "Удалить" : "Delete").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.red)
                    .padding(.horizontal, 10).frame(height: 24).choice(false).contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - The entry form

/// Money spent, come in or moved, put in as one line of words. What the line
/// does not say is chosen below it; what is chosen by hand stays.
struct FinanceDraftCard: View {
    enum Kind: String, CaseIterable, Identifiable {
        case spend, income, move
        var id: String { rawValue }
        func title(_ ru: Bool) -> String {
            switch self {
            case .spend: ru ? "Трата" : "Spent"
            case .income: ru ? "Доход" : "Income"
            case .move: ru ? "Перевод" : "Transfer"
            }
        }
    }
    /// What is being changed; nil, something new.
    enum Source { case operation(FinanceOperation), repeating(FinanceRepeat) }

    var source: Source?
    var kinds = Kind.allCases
    var startKind = Kind.spend
    var startFrom: UUID?
    var startTo: UUID?
    let ru: Bool
    let close: () -> Void

    @ObservedObject private var store = FinanceStore.shared
    @State private var line = ""
    /// What is being changed has its sum and its words apart, so neither is
    /// read anew: «365 дней» stays a name.
    @State private var sum = ""
    @State private var note = ""
    @State private var loadedDay: Date?
    @State private var kind = Kind.spend
    @State private var category: String?
    @State private var from: UUID?
    @State private var to: UUID?
    @State private var day: Date?
    @State private var every: FinanceRepeat.Every?
    @State private var everyChosen = false
    @State private var picking = false
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var book: FinanceBook { store.book }
    private var read: FinanceLine {
        guard source != nil else { return FinanceLine.read(line) }
        return FinanceLine(amount: FinanceBook.cents(IncomeNumberField.number(sum)), note: note.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private var currency: PaymentCurrency {
        if let own = read.currency { return own }
        switch source {
        case .operation(let item): return PaymentCurrency(rawValue: item.currency) ?? .chosen
        case .repeating(let item): return PaymentCurrency(rawValue: item.currency) ?? .chosen
        case nil: return .chosen
        }
    }
    private var actual: Kind { source == nil && read.isIncome && kinds.contains(.income) ? .income : kind }
    private var date: Date {
        let chosen = day ?? read.date ?? Calendar.current.startOfDay(for: Date())
        // Only a repeating payment can wait for a day to come.
        return repeats == nil ? min(chosen, Date()) : chosen
    }
    private var repeats: FinanceRepeat.Every? { actual == .spend ? (everyChosen ? every : read.every) : nil }
    private var group: String { category ?? book.guess(read.note) ?? "other" }
    private var wallet: UUID { from ?? book.mainID }
    private var ready: Bool {
        guard (read.amount ?? 0) > 0 else { return false }
        return actual != .move || (to != nil && to != wallet)
    }
    private var editsRepeat: Bool { if case .repeating = source { return true } else { return false } }

    var body: some View {
        let ahead = repeats != nil
        VStack(alignment: .leading, spacing: 10) {
            if source == nil {
                TextField(placeholder, text: $line)
                    .font(.system(size: 15, weight: .medium)).monospacedDigit()
                    .focused($focused)
                    .modifier(FinanceField())
            } else {
                HStack(spacing: 6) {
                    TextField("0", text: $sum).font(.system(size: 14, weight: .medium)).monospacedDigit().focused($focused)
                        .onChange(of: sum) { _, typed in
                            let tidy = IncomeNumberField.clean(typed)
                            if tidy != typed { sum = tidy }
                        }
                        .modifier(FinanceField()).frame(width: 96)
                    TextField(ru ? "За что" : "What for", text: $note).font(.system(size: 13, weight: .medium)).modifier(FinanceField())
                }
            }
            if source == nil, kinds.count > 1 {
                FinanceSwitch(items: kinds, chosen: actual, fills: true, title: { $0.title(ru) }) { kind = $0; if $0 != .income { dropPlus() } }
            }
            if actual == .move {
                HStack(spacing: 6) {
                    pocketMenu(ru ? "Откуда" : "From", wallet) { from = $0 }
                    Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                    pocketMenu(ru ? "Куда" : "To", to) { to = $0 }
                    Spacer(minLength: 0)
                }
            } else if actual == .spend {
                HStack(spacing: 6) {
                    let chosen = book.category(group)
                    FinanceChoice(help: ru ? "Категория" : "Category", title: chosen?.name ?? (ru ? "Другое" : "Other"),
                                  symbol: chosen?.symbol, color: FinanceColor.of(chosen),
                                  items: book.categories.map { item in
                                      NotchMenuItem(title: item.name, checked: item.id == group, symbol: item.symbol) { category = item.id }
                                  })
                    // One wallet is no choice.
                    if book.pockets.count > 1 { pocketMenu(ru ? "Откуда" : "From", wallet) { from = $0 } }
                    Spacer(minLength: 0)
                }
            }
            HStack(spacing: 6) {
                FinanceDay(day: Binding { date } set: { day = $0 }, picking: $picking, ahead: ahead,
                           from: editsRepeat ? Calendar.current.startOfDay(for: Date()) : nil, ru: ru)
                if actual == .spend, !isOperation {
                    FinanceChoice(help: ru ? "Повтор" : "Repeat", title: repeats?.title(ru) ?? (ru ? "Без повтора" : "Once"),
                                  symbol: "repeat", on: repeats != nil,
                                  items: (editsRepeat ? [] : [NotchMenuItem(title: ru ? "Без повтора" : "Once", checked: repeats == nil) { set(nil) }])
                                      + FinanceRepeat.Every.allCases.map { item in
                                          NotchMenuItem(title: item.title(ru), checked: repeats == item) { set(item) }
                                      })
                }
                Spacer(minLength: 0)
            }
            if picking {
                FinanceDays(day: Binding { date } set: { day = $0 }, from: editsRepeat ? Calendar.current.startOfDay(for: Date()) : nil, ahead: ahead, ru: ru)
            }
            HStack(spacing: 8) {
                // What was understood, before it is put in.
                let empty = (read.amount ?? 0) <= 0
                Text(understood).font(.system(size: empty ? 11.5 : 14, weight: empty ? .regular : .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(empty ? .white.opacity(0.5) : actual == .income ? incomeGreen : .white)
                Spacer(minLength: 4)
                FinanceDone(title: source == nil ? (ru ? "Внести" : "Add") : (ru ? "Сохранить" : "Save"), ready: ready, ru: ru, cancel: close, done: done)
            }
        }
        .padding(10)
        .modifier(FinanceBlock(bright: true))
        .onSubmit(done)
        .onExitCommand(perform: close)
        .onAppear(perform: load)
    }

    private var isOperation: Bool { if case .operation = source { return true } else { return false } }

    private var placeholder: String {
        switch actual {
        case .spend: ru ? "25 кофе вчера" : "25 coffee yesterday"
        case .income: ru ? "149 курс" : "149 course"
        case .move: ru ? "200" : "200"
        }
    }

    private var understood: String {
        guard let amount = read.amount, amount > 0 else {
            return actual == .move ? (ru ? "Сколько перевести" : "How much to move") : (ru ? "Сумма и за что" : "A sum and what for")
        }
        let sum = currency.total(amount)
        switch actual {
        case .spend: return "−" + sum
        case .income: return "+" + sum
        case .move: return sum
        }
    }

    private func set(_ item: FinanceRepeat.Every?) {
        everyChosen = true
        every = item
        // Without a repeat a day to come has no meaning.
        if item == nil, date > Date() { day = Calendar.current.startOfDay(for: Date()) }
    }

    private func dropPlus() {
        if read.isIncome, let index = line.firstIndex(of: "+") { line.remove(at: index) }
    }

    private func pocketMenu(_ help: String, _ chosen: UUID?, pick: @escaping (UUID) -> Void) -> some View {
        let pocket = book.pocket(chosen)
        func item(_ pocket: FinancePocket) -> NotchMenuItem {
            NotchMenuItem(title: pocket.name, checked: pocket.id == chosen, symbol: pocket.symbol) { pick(pocket.id) }
        }
        return FinanceChoice(help: help, title: pocket?.name ?? help, symbol: pocket?.symbol,
                             items: book.wallets.map(item) + (book.goals.isEmpty ? [] : [.separator]) + book.goals.map(item))
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        kind = startKind
        from = startFrom
        to = startTo
        switch source {
        case .operation(let item):
            kind = item.isMove ? .move : .spend
            (from, to, category, day) = (item.from, item.to, item.category, item.date)
            (sum, note) = (IncomeNumberField.show(item.amount), item.note)
        case .repeating(let item):
            (from, category, day, every, everyChosen) = (item.from, item.category, item.next, item.every, true)
            (sum, note, loadedDay) = (IncomeNumberField.show(item.amount), item.note, item.next)
        case nil: break
        }
        DispatchQueue.main.async { focused = true }
    }

    private func done() {
        guard ready, let amount = read.amount else { return }
        let note = read.note, code = currency.rawValue, calendar = Calendar.current
        switch source {
        case .operation(var item):
            item.amount = amount
            item.currency = code
            item.note = note
            item.from = wallet
            item.to = actual == .move ? to : nil
            item.category = actual == .spend ? group : nil
            if !calendar.isDate(item.date, inSameDayAs: date) { item.date = moment(date) }
            store.change { book in
                if let index = book.operations.firstIndex(where: { $0.id == item.id }) { book.operations[index] = item }
            }
        case .repeating(var item):
            item.amount = amount
            item.currency = code
            item.note = note
            item.from = wallet
            item.category = group
            let moved = repeats != item.every || loadedDay.map { !calendar.isDate($0, inSameDayAs: date) } ?? true
            if let repeats, moved {
                item.every = repeats
                item.start = noon(date)
                item.done = 0
                item.reminded = nil
            }
            store.change { book in
                guard let index = book.repeats.firstIndex(where: { $0.id == item.id }) else { return }
                // One written down while the form was open stays counted.
                if !moved { (item.done, item.reminded) = (book.repeats[index].done, book.repeats[index].reminded) }
                book.repeats[index] = item
            }
            store.tick()
        case nil:
            switch actual {
            case .income:
                PaymentLedger.shared.add(Payment(amount: amount, currency: code, product: note, source: ru ? "Вручную" : "By hand", date: moment(date)))
                if calendar.isDateInToday(date), UserDefaults.standard.object(forKey: DefaultsKey.paymentAlertSound) as? Bool ?? true {
                    PaymentAlertSounds.play(PaymentAlertSounds.current)
                }
            case .move:
                store.change { $0.operations.append(FinanceOperation(amount: amount, currency: code, from: wallet, to: to, note: note, date: moment(date))) }
            case .spend:
                if let repeats {
                    store.change {
                        $0.repeats.append(FinanceRepeat(amount: amount, currency: code, from: wallet, category: group, note: note,
                                                        every: repeats, start: noon(date)))
                    }
                    // Today's, or one that began earlier, is written down at once.
                    store.tick()
                } else {
                    store.change {
                        $0.operations.append(FinanceOperation(amount: amount, currency: code, from: wallet, category: group, note: note, date: moment(date)))
                    }
                }
            }
        }
        close()
    }

    /// Now for today, noon for another day, whose hour is not known.
    private func moment(_ day: Date) -> Date { Calendar.current.isDateInToday(day) ? Date() : noon(day) }
    /// The middle of the day, so a move to another time zone keeps the date.
    private func noon(_ day: Date) -> Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }
}

/// A wallet or a goal made or changed.
struct FinancePocketCard: View {
    let kind: FinancePocket.Kind
    var pocket: FinancePocket?
    /// What lies in it now, for a wallet's sum to be put right.
    var balance = 0.0
    let ru: Bool
    let close: () -> Void
    @State private var name = ""
    @State private var sum = ""
    @State private var symbol = ""
    @State private var until: Date?
    @State private var picking = false
    @State private var loaded = false
    /// The sum as the form opened with it: money may come in meanwhile.
    @State private var opened: (text: String, balance: Double) = ("", 0)
    @FocusState private var focused: Bool

    private var code: String { goal ? pocket?.targetCurrency ?? PaymentCurrency.chosen.rawValue : PaymentCurrency.chosen.rawValue }
    private var goal: Bool { kind == .goal }
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { !clean.isEmpty && (!goal || IncomeNumberField.number(sum) > 0) }
    private var symbols: [(String, String)] {
        goal ? [("target", ru ? "Цель" : "Goal"), ("car", ru ? "Машина" : "Car"), ("house", ru ? "Дом" : "House"), ("airplane", ru ? "Путешествие" : "Trip"),
                ("umbrella", ru ? "Подушка" : "Safety"), ("graduationcap", ru ? "Учёба" : "Study"), ("laptopcomputer", ru ? "Техника" : "Tech"),
                ("gift", ru ? "Подарок" : "Gift"), ("heart", ru ? "Здоровье" : "Health")]
             : [("wallet.bifold", ru ? "Кошелёк" : "Wallet"), ("creditcard", ru ? "Карта" : "Card"), ("banknote", ru ? "Наличные" : "Cash"), ("briefcase", ru ? "Бизнес" : "Business"),
                ("building.columns", ru ? "Налоги" : "Taxes"), ("person", ru ? "Личное" : "Personal"), ("bitcoinsign.circle", ru ? "Крипта" : "Crypto")]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                NotchMenuButton(title: ru ? "Значок" : "Icon", items: symbols.map { item in
                    NotchMenuItem(title: item.1, checked: item.0 == symbol, symbol: item.0) {
                        // The icon's word is a name too, until one is typed.
                        if clean.isEmpty || symbols.contains(where: { $0.1 == clean }) { name = item.1 }
                        symbol = item.0
                    }
                }, cornerRadius: 9) {
                    Image(systemName: symbol.isEmpty ? symbols[0].0 : symbol).font(.system(size: 13, weight: .medium))
                        .frame(width: 36, height: 32).choice(false, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
                }
                TextField(goal ? (ru ? "На что: машина, дом…" : "For what: a car, a house…") : (ru ? "Название кошелька" : "The wallet's name"), text: $name)
                    .font(.system(size: 13, weight: .medium)).focused($focused).modifier(FinanceField())
            }
            HStack(spacing: 8) {
                TextField(goal ? (ru ? "Сколько нужно" : "How much") : (ru ? "Сколько там сейчас" : "How much is there now"), text: $sum)
                    .font(.system(size: 13, weight: .medium)).monospacedDigit().modifier(FinanceField())
                    .onChange(of: sum) { _, typed in
                        // A wallet can owe: its sum may start with a minus.
                        let minus = !goal && typed.hasPrefix("-") ? "-" : ""
                        let tidy = minus + IncomeNumberField.clean(typed)
                        if tidy != typed { sum = tidy }
                    }
                Text((PaymentCurrency(rawValue: code) ?? .chosen).symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            if goal {
                FinanceChoice(help: ru ? "Срок" : "By", title: until.map { (ru ? "До " : "By ") + FinanceDay.short($0, ru: ru) } ?? (ru ? "Без срока" : "No date"),
                              symbol: "calendar", on: until != nil, items: [
                                  NotchMenuItem(title: ru ? "Без срока" : "No date", checked: until == nil) { until = nil; picking = false },
                                  term(3, ru ? "Через 3 месяца" : "In 3 months"), term(6, ru ? "Через полгода" : "In half a year"),
                                  term(12, ru ? "Через год" : "In a year"), term(24, ru ? "Через 2 года" : "In 2 years"), .separator,
                                  NotchMenuItem(title: ru ? "Выбрать день…" : "Pick a day…") { until = until ?? after(6); picking = true },
                              ])
                if picking {
                    FinanceDays(day: Binding { until ?? after(6) } set: { until = $0 }, from: Calendar.current.startOfDay(for: Date()), ahead: true, ru: ru)
                }
            }
            HStack(spacing: 8) {
                Spacer()
                FinanceDone(title: pocket == nil ? (ru ? "Создать" : "Create") : (ru ? "Сохранить" : "Save"), ready: ready, ru: ru, cancel: close, done: done)
            }
        }
        .padding(10)
        .modifier(FinanceBlock(bright: true))
        .onSubmit(done)
        .onExitCommand(perform: close)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            symbol = pocket?.symbol ?? symbols[0].0
            name = pocket?.name ?? ""
            until = pocket?.until
            if let pocket { sum = IncomeNumberField.show(goal ? pocket.target ?? 0 : balance) }
            opened = (sum, balance)
            DispatchQueue.main.async { focused = true }
        }
    }

    private func after(_ months: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: months, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }
    private func term(_ months: Int, _ title: String) -> NotchMenuItem {
        NotchMenuItem(title: title) { until = after(months); picking = false }
    }

    private func done() {
        guard ready else { return }
        let value = Double(sum.replacingOccurrences(of: ",", with: ".")) ?? 0
        var item = pocket ?? FinancePocket(kind: kind, name: clean, symbol: symbol)
        item.name = clean
        item.symbol = symbol
        if goal {
            item.target = value
            item.targetCurrency = code
            item.until = until
        } else if pocket == nil {
            item.start = value == 0 ? [:] : [code: value]
        } else if sum != opened.text {
            // The sum put right: the difference goes to what it began with.
            item.start[code, default: 0] += value - opened.balance
        }
        FinanceStore.shared.change { book in
            if let index = book.pockets.firstIndex(where: { $0.id == item.id }) { book.pockets[index] = item } else { book.pockets.append(item) }
        }
        close()
    }
}

// MARK: - The reminder

/// «Завтра платёж»: a glass card the day before, stacked with the reminders.
enum FinanceReminder {
    static func show(_ item: FinanceRepeat) {
        EventAlertService.shared.present(stay: 0, group: EventAlertService.eventGroup) { close in
            FinanceReminderCard(item: item, close: close)
        }
    }
}

private struct FinanceReminderCard: View {
    let item: FinanceRepeat
    let close: () -> Void
    @AppStorage(DefaultsKey.eventAlertRim) private var rim = 100.0
    private var ru: Bool { L10n.shared.language == .ru }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let category = FinanceStore.shared.book.category(item.category)
        let color = FinanceColor.of(category)
        VStack(alignment: .leading, spacing: 0) {
            Text(ru ? "Завтра платёж" : "A payment tomorrow").font(.system(size: 10.5)).foregroundStyle(color).padding(.bottom, 2)
            Text(item.note.isEmpty ? category?.name ?? "" : item.note).font(.system(size: 14, weight: .semibold)).lineLimit(1).padding(.bottom, 3.5)
            Text("−" + (PaymentCurrency(rawValue: item.currency) ?? .chosen).total(item.amount) + " · " + item.every.title(ru).lowercased())
                .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.white.opacity(0.65)).lineLimit(1)
        }
        .padding(.leading, 13)
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3) }
        .padding(.trailing, 32).padding(.leading, 14).padding(.vertical, 14)
        .frame(width: 320, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) {
            StickerIcon(symbol: "xmark", help: ru ? "Закрыть" : "Close", size: 22, action: close).padding(10)
        }
        .foregroundStyle(.white)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }
}
