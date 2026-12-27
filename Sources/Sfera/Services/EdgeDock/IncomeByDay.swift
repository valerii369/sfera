// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// What each day brought, in one currency; a payment without a rate is
/// counted in its own.
struct IncomeByDay {
    struct Day {
        var sum = 0.0
        var count = 0
        var left: [PaymentCurrency: Double] = [:]
    }
    let currency: PaymentCurrency
    private(set) var days: [Date: Day] = [:]

    init(_ records: [PaymentRecord], in currency: PaymentCurrency, rates: [String: Double], calendar: Calendar = .current) {
        self.currency = currency
        for record in records {
            let own = PaymentCurrency(rawValue: record.currency) ?? currency
            let day = calendar.startOfDay(for: record.date)
            if let amount = IncomeRates.convert(record.amount, from: own, to: currency, rates: rates) {
                days[day, default: Day()].sum += amount
            } else {
                days[day, default: Day()].left[own, default: 0] += record.amount
            }
            days[day, default: Day()].count += 1
        }
    }

    func day(_ date: Date) -> Day? { days[Calendar.current.startOfDay(for: date)] }
    func has(_ date: Date) -> Bool { day(date) != nil }

    /// The days together; nil when none of them brought anything.
    func total(_ dates: [Date]) -> Day? {
        dates.compactMap(day).reduce(nil) { sum, day in
            var sum = sum ?? Day()
            sum.sum += day.sum
            sum.count += day.count
            sum.left.merge(day.left, uniquingKeysWith: +)
            return sum
        }
    }

    /// "$149", "$1.5k", "$12k": it has a date's width to fit in.
    static func compact(_ value: Double, _ currency: PaymentCurrency, ru: Bool) -> String {
        let thousand = ru ? "к" : "k", million = ru ? "м" : "M"
        func short(_ number: Double, _ unit: String) -> String {
            let tenth = (number * 10).rounded() / 10
            let whole = tenth >= 100 || tenth == tenth.rounded()
            return (whole ? String(Int(tenth.rounded())) : String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), tenth)) + unit
        }
        let digits = value >= 999_950 ? short(value / 1_000_000, million)
            : value >= 1000 ? short(value / 1000, thousand) : String(Int(max(1, value.rounded())))
        // The sign stands where a whole sum in this currency has it.
        return currency.total(1).hasPrefix("1") ? digits + currency.symbol : currency.symbol + digits
    }

    /// The day's sum under its date; empty when nothing came.
    func short(_ date: Date, size: CGFloat = 9) -> some View {
        let ru = L10n.shared.language == .ru
        let day = day(date)
        let text = day.map { day in
            if day.sum > 0 { return Self.compact(day.sum, currency, ru: ru) }
            return day.left.max { $0.value < $1.value }.map { Self.compact($0.value, $0.key, ru: ru) } ?? ""
        } ?? ""
        return Text(text)
            .font(.system(size: size, weight: .semibold)).monospacedDigit()
            .foregroundStyle(incomeGreen)
            .lineLimit(1).fixedSize()
    }

    /// The whole of it in words: «$240 + 4 500 ₽».
    func full(_ day: Day) -> String {
        let own = day.left.keys.sorted { $0.rawValue < $1.rawValue }.map { $0.total(day.left[$0] ?? 0) }
        let sum = (day.sum * 100).rounded() / 100
        return ((day.sum > 0 || own.isEmpty ? [currency.total(sum)] : []) + own).joined(separator: " + ")
    }
}

/// A day's payments as one line of the side calendar; a click opens them.
struct IncomeDayLine: View {
    static let height: CGFloat = 32
    let income: IncomeByDay
    let day: Date
    let ru: Bool

    var body: some View {
        if let sum = income.day(day) {
            Button { EdgeDockService.shared.openFinance(.income) } label: {
                HStack(spacing: 6) {
                    Text(ru ? "Поступило" : "Came in").font(.system(size: 12, weight: .medium))
                    if sum.count > 1 {
                        Text("× \(sum.count)").font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                    }
                    Spacer(minLength: 6)
                    Text("+" + income.full(sum)).font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(incomeGreen)
                }
                .lineLimit(1)
                .padding(.leading, 22).padding(.trailing, 11)
                .frame(height: Self.height)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(incomeGreen).frame(width: 3).padding(.vertical, 8).padding(.leading, 10)
                }
                .background(incomeGreen.opacity(0.1), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.05), lineWidth: 0.75))
                .contentShape(Rectangle())
            }
            .buttonStyle(NotchButtonStyle(cornerRadius: 11, lifts: false))
            .help(ru ? "Открыть «Доход»" : "Open Income")
        }
    }
}
