// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// The stretch of time the income page lists.
enum IncomeListPeriod: String, CaseIterable, Identifiable {
    case today, days7, month, lastMonth, days30, all, custom

    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .today: IncomePeriod.today.title(ru)
        case .days7: IncomePeriod.days7.title(ru)
        case .month: IncomePeriod.month.title(ru)
        case .lastMonth: ru ? "Прошлый месяц" : "Last month"
        case .days30: IncomePeriod.days30.title(ru)
        case .all: IncomePeriod.all.title(ru)
        case .custom: ru ? "Свои даты" : "Own dates"
        }
    }

    /// The first moment that counts and the first that no longer does. The
    /// days are the income panel's own, so both show the same sum.
    func range(now: Date = Date(), from: Date, to: Date, calendar: Calendar = .current) -> Range<Date> {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, _ date: Date) -> Date { calendar.date(byAdding: .day, value: offset, to: date) ?? date }
        let tomorrow = day(1, today)
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? today
        switch self {
        case .today: return today..<tomorrow
        case .days7: return day(-6, today)..<tomorrow
        case .month: return month..<tomorrow
        case .lastMonth: return (calendar.date(byAdding: .month, value: -1, to: month) ?? month)..<month
        case .days30: return day(-29, today)..<tomorrow
        case .all: return Date.distantPast..<tomorrow
        case .custom:
            let first = calendar.startOfDay(for: min(from, to)), last = calendar.startOfDay(for: max(from, to))
            return first..<day(1, last)
        }
    }
}

/// How the income page sorts its payments.
enum IncomeGrouping: String, CaseIterable, Identifiable {
    case days, months, products

    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .days: ru ? "Дни" : "Days"
        case .months: ru ? "Месяцы" : "Months"
        case .products: ru ? "Продукты" : "Products"
        }
    }
}

/// A payment on the income page.
struct IncomeItem: Identifiable, Equatable {
    var record: PaymentRecord
    /// It came from the practice flow, not for real.
    var practice = false
    /// In the page's currency; nil without a rate.
    var amount: Double?

    var id: UUID { record.id }
}

/// One day, month or product with its payments, the newest first.
struct IncomeGroup: Identifiable, Equatable {
    var id: String
    /// The day's or the month's start; nil for a product.
    var date: Date?
    /// The product's name; empty when none was given.
    var name = ""
    var items: [IncomeItem] = []

    var sum: Double { items.reduce(0) { $0 + ($1.amount ?? 0) } }
    var first: Date? { items.map(\.record.date).min() }
    var last: Date? { items.map(\.record.date).max() }

    /// Days and months from the newest; products from the largest sum.
    static func make(_ items: [IncomeItem], by grouping: IncomeGrouping, calendar: Calendar = .current) -> [IncomeGroup] {
        var order: [String] = [], groups: [String: IncomeGroup] = [:]
        for item in items.sorted(by: { $0.record.date > $1.record.date }) {
            let key: String, date: Date?
            // The newest payment's spelling names the product.
            let name = item.record.product.trimmingCharacters(in: .whitespacesAndNewlines)
            switch grouping {
            case .days:
                let day = calendar.startOfDay(for: item.record.date)
                (key, date) = ("d\(Int(day.timeIntervalSince1970))", day)
            case .months:
                let month = calendar.dateInterval(of: .month, for: item.record.date)?.start ?? item.record.date
                (key, date) = ("m\(Int(month.timeIntervalSince1970))", month)
            case .products:
                (key, date) = ("p" + name.lowercased(), nil)
            }
            if groups[key] == nil {
                order.append(key)
                groups[key] = IncomeGroup(id: key, date: date, name: grouping == .products ? name : "")
            }
            groups[key]?.items.append(item)
        }
        let list = order.compactMap { groups[$0] }
        guard grouping == .products else { return list }
        // Equal sums keep the newest first.
        return list.enumerated().sorted {
            $0.element.sum != $1.element.sum ? $0.element.sum > $1.element.sum : $0.offset < $1.offset
        }.map(\.element)
    }

    /// The products of the latest payments, for one click instead of typing.
    static func products(_ records: [PaymentRecord], most: Int) -> [String] {
        var seen = Set<String>(), names: [String] = []
        for record in records.sorted(by: { $0.date > $1.date }) {
            let name = record.product.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { continue }
            names.append(name)
            if names.count == most { break }
        }
        return names
    }
}
