// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// The stretch of time the income panel sums.
enum IncomePeriod: String, CaseIterable, Identifiable {
    case all, month, days30, days7, today

    var id: String { rawValue }

    /// On the panel's own button.
    func title(_ ru: Bool) -> String {
        switch self {
        case .all: ru ? "За всё время" : "All time"
        case .month: ru ? "За месяц" : "This month"
        case .days30: ru ? "30 дней" : "30 days"
        case .days7: ru ? "7 дней" : "7 days"
        case .today: ru ? "Сегодня" : "Today"
        }
    }

    /// Among the choices in Settings.
    func short(_ ru: Bool) -> String {
        switch self {
        case .all: ru ? "Всё время" : "All time"
        case .month: ru ? "Месяц" : "Month"
        default: title(ru)
        }
    }

    /// "Цель …"
    func goalTitle(_ ru: Bool) -> String {
        switch self {
        case .all: ru ? "Цель за всё время" : "All-time goal"
        case .month: ru ? "Цель на месяц" : "Monthly goal"
        case .days30: ru ? "Цель на 30 дней" : "30-day goal"
        case .days7: ru ? "Цель на 7 дней" : "7-day goal"
        case .today: ru ? "Цель на день" : "Daily goal"
        }
    }

    /// "из $5 000 …"
    func phrase(_ ru: Bool) -> String {
        switch self {
        case .all: ru ? "за всё время" : "all time"
        case .month: ru ? "за месяц" : "this month"
        case .days30: ru ? "за 30 дней" : "in 30 days"
        case .days7: ru ? "за 7 дней" : "in 7 days"
        case .today: ru ? "за сегодня" : "today"
        }
    }
}

/// One payment, already in the currency the panel shows.
struct IncomeEntry: Equatable {
    var date: Date
    var amount: Double
}

/// Everything the income panel shows, worked out from the payments.
struct IncomeSummary: Equatable {
    /// How much one slice of the period brought: an hour, a day or a month.
    struct Slice: Equatable {
        var start: Date
        var sum: Double
    }

    var period: IncomePeriod
    /// The period's sum.
    var total: Double = 0
    var today: Double = 0
    /// A day's average over the last 7 and 30 days, today and empty days
    /// included; over fewer while the history is shorter.
    var average7: Double = 0
    var average30: Double = 0
    /// A full month's average; nil before the first full month is over.
    var averageMonth: Double?
    /// The first payment ever.
    var first: Date?
    /// The growth's steps so far, oldest first: hours today, else days.
    var steps: [Slice] = []
    /// How many steps the whole period has, those ahead included.
    var slots = 1
    /// The columns: the steps, or months once the days are too many.
    var columns: [Slice] = []
    var columnsAreMonths = false
    /// Where the month ends at this pace; from its third day on.
    var forecast: Double?
    /// The month's last day, for the forecast's words.
    var monthEnd: Date?

    /// More days than this are shown as months in the columns.
    static let mostDayColumns = 62

    static func make(_ entries: [IncomeEntry], period: IncomePeriod, now: Date = Date(),
                     calendar: Calendar = .current) -> IncomeSummary {
        var result = IncomeSummary(period: period)
        let past = entries.filter { $0.date <= now }
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, from date: Date) -> Date { calendar.date(byAdding: .day, value: offset, to: date) ?? date }
        func days(_ from: Date, _ to: Date) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        }

        var byDay: [Date: Double] = [:]
        for entry in past { byDay[calendar.startOfDay(for: entry.date), default: 0] += entry.amount }
        let first = past.map(\.date).min()
        result.first = first
        result.today = byDay[today] ?? 0

        func average(_ count: Int) -> Double {
            guard let first else { return 0 }
            let known = min(count, days(first, today) + 1)
            let start = day(1 - known, from: today)
            return byDay.reduce(0) { $1.key >= start ? $0 + $1.value : $0 } / Double(max(known, 1))
        }
        result.average7 = average(7)
        result.average30 = average(30)

        let month = calendar.dateInterval(of: .month, for: now) ?? DateInterval(start: today, duration: 86_400)
        if let first, var start = calendar.dateInterval(of: .month, for: first)?.start {
            // A first month begun late would pull the average down: it is
            // left out once a whole month follows it.
            if days(start, first) > 2, let next = calendar.date(byAdding: .month, value: 1, to: start), next < month.start {
                start = next
            }
            let count = calendar.dateComponents([.month], from: start, to: month.start).month ?? 0
            if count > 0 {
                let sum = byDay.reduce(0) { $1.key >= start && $1.key < month.start ? $0 + $1.value : $0 }
                result.averageMonth = sum / Double(count)
            }
        }

        // The steps of the period, up to now.
        if period == .today {
            let hour = calendar.component(.hour, from: now)
            result.slots = 24
            var hours = [Double](repeating: 0, count: hour + 1)
            for entry in past where entry.date >= today {
                hours[min(hour, calendar.component(.hour, from: entry.date))] += entry.amount
            }
            result.steps = hours.enumerated().map { Slice(start: today.addingTimeInterval(Double($0.offset) * 3600), sum: $0.element) }
        } else {
            let start: Date
            switch period {
            case .all: start = first.map { calendar.startOfDay(for: $0) } ?? today
            case .month: start = month.start
            case .days30: start = day(-29, from: today)
            default: start = day(-6, from: today)
            }
            let count = days(start, today) + 1
            result.steps = (0..<count).map { index in
                let date = calendar.startOfDay(for: day(index, from: start))
                return Slice(start: date, sum: byDay[date] ?? 0)
            }
            result.slots = period == .month ? (calendar.range(of: .day, in: .month, for: now)?.count ?? count) : count
        }
        result.total = result.steps.reduce(0) { $0 + $1.sum }

        result.columns = result.steps
        if period == .all, result.steps.count > mostDayColumns {
            var months: [Slice] = []
            for step in result.steps {
                let start = calendar.dateInterval(of: .month, for: step.start)?.start ?? step.start
                if months.last?.start == start { months[months.count - 1].sum += step.sum } else {
                    months.append(Slice(start: start, sum: step.sum))
                }
            }
            result.columns = months
            result.columnsAreMonths = true
        }

        if period == .month {
            result.monthEnd = day(-1, from: month.end)
            if result.steps.count >= 3, result.total > 0 {
                result.forecast = result.total / Double(result.steps.count) * Double(result.slots)
            }
        }
        return result
    }

    /// Days to an all-time goal at the last 30 days' pace.
    func daysLeft(to goal: Double) -> Int? {
        guard goal > total, average30 > 0 else { return nil }
        let days = ((goal - total) / average30).rounded(.up)
        return days < 3650 ? Int(days) : nil
    }
}

/// What one currency is worth in another, as typed in Settings: "1 $ = 90 ₽".
enum IncomeRates {
    /// The pair as it reads: one of `unit` is so many `counted`.
    static func pair(_ from: PaymentCurrency, _ to: PaymentCurrency) -> (unit: PaymentCurrency, counted: PaymentCurrency) {
        let strong: Set<PaymentCurrency> = [.usd, .eur, .gbp]
        return strong.contains(to) && !strong.contains(from) ? (to, from) : (from, to)
    }

    static func key(_ from: PaymentCurrency, _ to: PaymentCurrency) -> String {
        let pair = pair(from, to)
        return "\(pair.unit.rawValue)>\(pair.counted.rawValue)"
    }

    /// `amount` of `from` in `to`; nil without a rate.
    static func convert(_ amount: Double, from: PaymentCurrency, to: PaymentCurrency, rates: [String: Double]) -> Double? {
        if from == to { return amount }
        guard let rate = rates[key(from, to)], rate > 0 else { return nil }
        return pair(from, to).unit == from ? amount * rate : amount / rate
    }
}

/// A small table of numbers kept in the settings as JSON.
enum IncomeTable {
    static func read(_ text: String) -> [String: Double] {
        (try? JSONDecoder().decode([String: Double].self, from: Data(text.utf8))) ?? [:]
    }
    static func write(_ table: [String: Double]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(table)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}
