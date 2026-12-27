// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// A payment kept: what came in, in which currency, for what and from where.
struct PaymentRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var amount: Double
    var currency: String
    var product: String
    var source: String
    var date: Date
}

/// The payments reported to Sfera (by Jarvis, by hand or another source),
/// all kept in `payments.json`, so income can be summed over any time. The
/// practice flow's payments are not real: they are a list of their own, in
/// `flow.json`, and never join the real sums.
final class PaymentLedger: ObservableObject {
    static let shared = PaymentLedger(file: "payments.json")
    static let practice = PaymentLedger(file: "flow.json", most: 1000)
    @Published private(set) var records: [PaymentRecord] = []
    private let name: String
    /// The oldest go past this many; nil keeps them all.
    private let most: Int?

    private init(file name: String, most: Int? = nil) {
        self.name = name
        self.most = most
        if case .loaded(let saved) = SafeData.load([PaymentRecord].self, from: file) { records = saved }
    }

    private var file: URL? { DataFiles.folder?.appendingPathComponent(name) }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(records) { SafeData.save(data, to: file) }
    }

    @discardableResult
    func add(_ payment: Payment) -> PaymentRecord {
        let record = PaymentRecord(amount: payment.amount,
                                   currency: payment.currency ?? PaymentCurrency.chosen.rawValue,
                                   product: payment.product, source: payment.source, date: payment.date)
        records.append(record)
        if let most, records.count > most { records.removeFirst(records.count - most) }
        save()
        return record
    }

    func delete(_ id: UUID) -> PaymentRecord? {
        guard let found = records.first(where: { $0.id == id }) else { return nil }
        records.removeAll { $0.id == id }
        save()
        return found
    }

    /// A payment changed by hand, kept in its place.
    func update(_ record: PaymentRecord) {
        guard let index = records.firstIndex(where: { $0.id == record.id }), records[index] != record else { return }
        records[index] = record
        save()
    }

    func clear() {
        guard !records.isEmpty else { return }
        records = []
        save()
    }

    /// The payments of one day, the newest first.
    func day(_ date: Date) -> [PaymentRecord] {
        records.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }.sorted { $0.date > $1.date }
    }
}
