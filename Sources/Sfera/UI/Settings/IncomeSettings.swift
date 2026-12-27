// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// Settings → Side panel: the income panel, its period, goals, chart and
/// figures, the rates of other currencies and payments put in by hand.
struct IncomePanelSettings: View {
    let ru: Bool
    @ObservedObject private var ledger = PaymentLedger.shared
    @ObservedObject private var finance = FinanceStore.shared
    @AppStorage(DefaultsKey.incomePanelOn) private var isOn = true
    @AppStorage(DefaultsKey.incomePeriod) private var periodID = IncomePeriod.month.rawValue
    @AppStorage(DefaultsKey.incomeGoals) private var goals = "{}"
    @AppStorage(DefaultsKey.incomeRates) private var rates = "{}"
    @AppStorage(DefaultsKey.incomeChartOn) private var chartOn = true
    @AppStorage(DefaultsKey.incomeChartKind) private var chartKind = "growth"
    @AppStorage(DefaultsKey.incomeParts) private var parts = IncomePart.everything
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var currencyCode = PaymentCurrency.usd.rawValue

    private var period: IncomePeriod { IncomePeriod(rawValue: periodID) ?? .month }
    private var currency: PaymentCurrency { PaymentCurrency(rawValue: currencyCode) ?? .usd }

    /// The currencies met in payments and in Finance, apart from the main one.
    private var others: [PaymentCurrency] {
        let codes = Set(ledger.records.map(\.currency)).union(finance.book.currencies)
        return PaymentCurrency.allCases.filter { codes.contains($0.rawValue) && $0 != currency }
    }

    var body: some View {
        SettingsCard(title: ru ? "Панель дохода" : "Income panel") {
            SettingsRow(symbol: "pin", title: ru ? "Закрепить панель" : "Pin the panel",
                        caption: ru ? "Справа сверху, поверх окон. Новые поступления появляются под ней. В полноэкранных программах прячется."
                                    : "At the top right, over windows. New payments appear below it. Hidden over full-screen apps.") {
                Toggle(ru ? "Закрепить панель" : "Pin the panel", isOn: $isOn)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            Group {
                SettingsRow(symbol: "calendar", title: ru ? "Период" : "Period",
                            caption: ru ? "Меняется и на самой панели. «Месяц» — с первого числа, «30 дней» — последние 30 дней."
                                        : "Also changed on the panel itself. Month runs from the 1st; 30 days are the last 30.") {
                    SettingsSegmented(ru ? "Период" : "Period", selection: $periodID) {
                        ForEach(IncomePeriod.allCases) { Text($0.short(ru)).tag($0.rawValue) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsRow(symbol: "target", title: period.goalTitle(ru),
                            caption: ru ? "У каждого периода своя цель. Пусто — без цели." : "Each period has its own goal. Empty: none.") {
                    IncomeNumberField(value: number(in: $goals, period.rawValue), width: 130, unit: currency.symbol).id(period)
                }
                SettingsRow(symbol: "chart.xyaxis.line", title: ru ? "График" : "Chart",
                            caption: ru ? "«Рост суммы» — как она копилась. «По дням» — сколько пришло в каждый день."
                                        : "Growth: how the sum built up. By day: how much each day brought.") {
                    HStack(spacing: 10) {
                        SettingsSegmented(ru ? "График" : "Chart", selection: $chartKind) {
                            Text(ru ? "Рост суммы" : "Growth").tag("growth")
                            Text(ru ? "По дням" : "By day").tag("columns")
                        }
                        .labelsHidden()
                        .fixedSize()
                        .disabled(!chartOn)
                        Toggle(ru ? "График" : "Chart", isOn: $chartOn)
                            .labelsHidden().toggleStyle(PanelSwitchStyle())
                    }
                }
                SettingsRow(symbol: "square.grid.2x2", title: ru ? "Показывать" : "Show",
                            caption: ru ? "«7 дней» и «30 дней» — в среднем в день. «В месяц» — в среднем за законченный месяц. «Прогноз» — сколько выйдет к концу месяца таким темпом."
                                        : "7 and 30 days: a day's average. Monthly: a finished month's average. Forecast: where the month ends at this pace.") {
                    HStack(spacing: 5) {
                        ForEach(IncomePart.allCases) { part in chip(part) }
                    }
                }
            }
            .disabled(!isOn)
            ForEach(others) { other in
                let pair = IncomeRates.pair(other, currency)
                SettingsRow(symbol: "arrow.left.arrow.right", title: ru ? "Курс \(other.rawValue)" : "\(other.rawValue) rate",
                            caption: ru ? "По нему поступления и траты в этой валюте входят в суммы. Без курса не считаются." : "Payments and spending in this currency join the sums by it; without one they are left out.") {
                    HStack(spacing: 6) {
                        Text("1 \(pair.unit.symbol) =").foregroundStyle(.secondary)
                        IncomeNumberField(value: number(in: $rates, IncomeRates.key(other, currency)), width: 110, unit: pair.counted.symbol)
                    }
                }
            }
            SettingsRow(symbol: "plus.circle", title: ru ? "Внести поступление" : "Add a payment",
                        caption: ru ? "Вручную: сумма, за что и когда пришло. Там же последние поступления, лишнее можно удалить."
                                    : "By hand: the sum, what for and when. The latest are there too, to delete a wrong one.") {
                Button(ru ? "Внести…" : "Add…") { IncomeEntryWindow.show() }
            }
        }
    }

    private func number(in table: Binding<String>, _ key: String) -> Binding<Double> {
        Binding {
            IncomeTable.read(table.wrappedValue)[key] ?? 0
        } set: { value in
            var all = IncomeTable.read(table.wrappedValue)
            all[key] = value > 0 ? value : nil
            table.wrappedValue = IncomeTable.write(all)
        }
    }

    private func chip(_ part: IncomePart) -> some View {
        let shown = IncomePart.shown(parts), on = shown.contains(part)
        return SettingsChip(part.short(ru), on: on) {
            let new = IncomePart.allCases.filter { $0 == part ? !on : shown.contains($0) }
            parts = new.map(\.rawValue).joined(separator: ",")
        }
    }
}

/// Settings → Side panel: practice payments, apart from the real ones: their
/// own switch, card, coins, list and sum.
struct PracticeSettings: View {
    let ru: Bool
    @ObservedObject private var practice = PaymentLedger.practice
    @AppStorage(DefaultsKey.paymentFlowOn) private var isOn = true
    @AppStorage(DefaultsKey.paymentFlowPopup) private var popup = true
    @AppStorage(DefaultsKey.paymentFlowSound) private var sound = true

    var body: some View {
        SettingsCard(title: ru ? "Тренировочные поступления" : "Practice payments") {
            SettingsRow(symbol: "sparkles", title: ru ? "Тренировка" : "Practice",
                        caption: ru ? "Посмотреть, как приходят деньги. Это отдельный список: в доход, цели и календарь он не попадает."
                                    : "To see money come in. A list of its own: it never joins the income, the goals or the calendar.") {
                Toggle(ru ? "Тренировка" : "Practice", isOn: $isOn)
                    .labelsHidden().toggleStyle(PanelSwitchStyle())
                    .onChange(of: isOn) { _, on in if !on { PaymentFlow.shared.stop() } }
            }
            if isOn {
                PaymentFlowSettings(ru: ru)
                SettingsRow(symbol: "rectangle.on.rectangle", title: ru ? "Всплывающее окно" : "Pop-up card",
                            caption: ru ? "Свой тумблер, настоящие поступления он не трогает." : "Its own switch; real payments keep theirs.") {
                    Toggle(ru ? "Всплывающее окно" : "Pop-up card", isOn: $popup)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
                SettingsRow(symbol: "speaker.wave.2", title: ru ? "Звук" : "Sound",
                            caption: ru ? "Тот же звон, что у настоящих." : "The same coins as the real ones.") {
                    Toggle(ru ? "Звук" : "Sound", isOn: $sound)
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
                if !practice.records.isEmpty {
                    SettingsRow(symbol: "trash", title: ru ? "Тренировочный список" : "The practice list",
                                caption: ru ? "Записей: \(practice.records.count). Смотреть: «Финансы» → «Доход», название вверху."
                                            : "Records: \(practice.records.count). See them in Finance → Income, by its title.") {
                        Button(ru ? "Очистить…" : "Clear…") { clearPractice() }
                    }
                }
            }
        }
    }

    private func clearPractice() {
        let alert = NSAlert()
        alert.messageText = ru ? "Очистить тренировочный список?" : "Clear the practice list?"
        alert.informativeText = ru ? "Уйдут только тренировочные: \(practice.records.count). Настоящие поступления останутся."
                                   : "Only the practice ones go: \(practice.records.count). Real payments stay."
        alert.addButton(withTitle: ru ? "Очистить" : "Clear")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        practice.clear()
    }
}

/// A sum typed as text: every digit can be erased, an empty field is 0.
struct IncomeNumberField: View {
    @Binding var value: Double
    let width: CGFloat
    var unit: String?
    @State private var text = ""

    static func show(_ value: Double) -> String {
        value == 0 ? "" : (value.rounded() == value && abs(value) < 1e15 ? String(Int(value)) : String(value))
    }
    static func number(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    /// Digits and one separator.
    static func clean(_ typed: String) -> String {
        var seen = false
        return String(typed.filter { character in
            if character.isASCII, character.isNumber { return true }
            guard character == "." || character == ",", !seen else { return false }
            seen = true
            return true
        }.prefix(14))
    }

    var body: some View {
        TextField("0", text: $text)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .settingsField(width: width, unit: unit)
            .onAppear { text = Self.show(value) }
            .onChange(of: text) { _, typed in
                let clean = Self.clean(typed)
                if clean != typed { text = clean; return }
                if Self.number(clean) != value { value = Self.number(clean) }
            }
            .onChange(of: value) { _, new in
                if Self.number(text) != new { text = Self.show(new) }
            }
    }
}

/// The small window where a payment is put in by hand.
enum IncomeEntryWindow {
    private static var window: NSWindow?

    static func show() {
        let ru = L10n.shared.language == .ru
        if window == nil {
            let host = NSHostingController(rootView: IncomeEntryForm())
            host.sizingOptions = [.preferredContentSize]
            let new = NSWindow(contentViewController: host)
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            new.appearance = NSAppearance(named: .darkAqua)
            new.center()
            window = new
        }
        window?.title = ru ? "Внести поступление" : "Add a payment"
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct IncomeEntryForm: View {
    @ObservedObject private var ledger = PaymentLedger.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var defaultCurrency = PaymentCurrency.usd.rawValue
    @State private var amount = 0.0
    @State private var code: String?
    @State private var product = ""
    /// The day it came; nil is today, now.
    @State private var day: Date?
    @State private var picking = false
    @FocusState private var typing: Bool

    private var ru: Bool { l10n.language == .ru }
    private var currency: PaymentCurrency { PaymentCurrency(rawValue: code ?? defaultCurrency) ?? .usd }
    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }
    private var shownDay: Date { day ?? Date() }
    private var isToday: Bool { Calendar.current.isDateInToday(shownDay) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            line(ru ? "Сумма" : "Sum") {
                IncomeNumberField(value: $amount, width: 130).focused($typing)
                SettingsMenuPicker(ru ? "Валюта" : "Currency", selection: Binding(get: { currency.rawValue }, set: { code = $0 })) {
                    ForEach(PaymentCurrency.allCases) { Text("\($0.symbol)  \($0.rawValue)").tag($0.rawValue) }
                }
            }
            line(ru ? "За что" : "For") {
                TextField(ru ? "Например, консультация" : "A consultation, say", text: $product)
                    .settingsField()
            }
            line(ru ? "Когда" : "When") {
                HStack(spacing: 0) {
                    arrow("chevron.left", ru ? "Днём раньше" : "A day earlier") { move(-1) }
                    Button { picking.toggle() } label: {
                        Text(dayTitle).font(.settingsBlock).monospacedDigit()
                            .frame(minWidth: 96).frame(height: SettingsMetrics.control).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $picking) {
                        DatePicker("", selection: Binding(get: { shownDay }, set: { pick($0) }), in: ...Date(), displayedComponents: .date)
                            .datePickerStyle(.graphical).labelsHidden().environment(\.locale, locale).padding(10)
                    }
                    arrow("chevron.right", ru ? "Днём позже" : "A day later") { move(1) }.disabled(isToday)
                }
                .background(SettingsValueCapsule())
            }
            HStack {
                Spacer()
                Button(ru ? "Внести" : "Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.settingsProminent)
                    .disabled(amount <= 0)
            }
            if !ledger.records.isEmpty { latest }
        }
        .padding(18)
        .frame(width: 380)
        .onAppear { typing = true }
    }

    private func line<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    private func arrow(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).frame(width: 30, height: SettingsMetrics.control).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var dayTitle: String {
        if isToday { return ru ? "Сегодня" : "Today" }
        if Calendar.current.isDateInYesterday(shownDay) { return ru ? "Вчера" : "Yesterday" }
        return shownDay.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    private func move(_ days: Int) {
        if let date = Calendar.current.date(byAdding: .day, value: days, to: shownDay) { pick(date) }
    }
    private func pick(_ date: Date) {
        day = Calendar.current.isDateInToday(date) || date > Date() ? nil : date
    }

    private func add() {
        guard amount > 0 else { return }
        // A past day's payment sits at its noon: the hour is not known.
        let date = day.flatMap { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: $0) } ?? Date()
        let payment = Payment(amount: amount, currency: currency.rawValue, product: product.trimmingCharacters(in: .whitespaces),
                              source: ru ? "Вручную" : "By hand", date: date)
        ledger.add(payment)
        if day == nil { PaymentAlertService.shared.announce(payment) }
        amount = 0
        product = ""
        typing = true
    }

    private var latest: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            Text(ru ? "Последние" : "Latest").font(.settingsSmall).foregroundStyle(.secondary)
            ForEach(ledger.records.sorted { $0.date > $1.date }.prefix(5)) { record in
                HStack(spacing: 8) {
                    Text((PaymentCurrency(rawValue: record.currency) ?? .usd).total(record.amount))
                        .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    Text(record.product.isEmpty ? record.source : record.product)
                        .font(.settingsText).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(record.date.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                        .font(.settingsSmall).monospacedDigit().foregroundStyle(.secondary)
                    Button { delete(record) } label: {
                        Image(systemName: "trash").font(.settingsSmall).frame(width: 22, height: 22).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help(ru ? "Удалить" : "Delete")
                }
            }
        }
    }

    private func delete(_ record: PaymentRecord) {
        let alert = NSAlert()
        let sum = (PaymentCurrency(rawValue: record.currency) ?? .usd).total(record.amount)
        alert.messageText = ru ? "Удалить поступление \(sum)?" : "Delete the \(sum) payment?"
        alert.informativeText = ru ? "Оно уйдёт из суммы, средних и графика." : "It leaves the sum, the averages and the chart."
        alert.addButton(withTitle: ru ? "Удалить" : "Delete")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        _ = ledger.delete(record.id)
    }
}
