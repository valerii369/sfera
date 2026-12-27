// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// A payment that came in: its amount, what was bought and where the news
/// came from (mail, Telegram, a bot). Nothing feeds it yet; a source will
/// call `PaymentAlertService.shared.announce(_:)` once one is connected.
struct Payment {
    var amount: Double
    /// An ISO code such as "USD"; nil uses the currency chosen in Settings.
    var currency: String?
    var product: String
    var source: String
    var date = Date()
    /// From the practice flow: nothing real was paid.
    var practice = false
}

/// The currencies a payment can be shown in, with where the sign goes.
enum PaymentCurrency: String, CaseIterable, Identifiable {
    case usd = "USD", eur = "EUR", gbp = "GBP", rub = "RUB", uah = "UAH", kzt = "KZT"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .usd: "$"
        case .eur: "€"
        case .gbp: "£"
        case .rub: "₽"
        case .uah: "₴"
        case .kzt: "₸"
        }
    }
    private var signFirst: Bool { [.usd, .eur, .gbp].contains(self) }

    static var chosen: PaymentCurrency {
        PaymentCurrency(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.paymentAlertCurrency) ?? "") ?? .usd
    }

    /// "+$49", "+$49.90" or "+12 500 ₽".
    func format(_ amount: Double) -> String {
        let number = NumberFormatter()
        number.numberStyle = .decimal
        number.groupingSeparator = "\u{00A0}"
        number.usesGroupingSeparator = true
        number.decimalSeparator = signFirst ? "." : ","
        let whole = amount.rounded() == amount
        number.minimumFractionDigits = whole ? 0 : 2
        number.maximumFractionDigits = whole ? 0 : 2
        let digits = number.string(from: NSNumber(value: abs(amount))) ?? "\(abs(amount))"
        return signFirst ? "+\(symbol)\(digits)" : "+\(digits) \(symbol)"
    }

    /// "$289" or "12 500 ₽": a total, without the plus.
    func total(_ amount: Double) -> String { String(format(amount).dropFirst()) }
}

/// The sounds a payment can play.
enum PaymentAlertSounds {
    typealias Sound = (id: String, ru: String, en: String)
    static let all: [Sound] = [
        ("Clinking", "Звон монет", "Clinking coins"), ("Dense", "Плотный звон", "Dense clink"),
        ("Scatter", "Россыпь монет", "Scattered coins"), ("Stack", "Пачка монет", "Stack of coins"),
        ("Payout", "Выплата", "Payout"),
        ("Win", "Монетка-победа", "Coin win"), ("Magic", "Волшебные монеты", "Magical coins"),
        ("Ding", "Выплата с динь", "Payout ding"),
    ]
    static let fallback = "Clinking"

    static var current: String {
        UserDefaults.standard.string(forKey: DefaultsKey.paymentAlertSoundName) ?? fallback
    }

    static func title(_ id: String, ru: Bool) -> String {
        guard let sound = all.first(where: { $0.id == id }) else { return id }
        return ru ? sound.ru : sound.en
    }

    private static var playing: NSSound?

    static func play(_ id: String) {
        playing?.stop()
        let url = Bundle.main.url(forResource: "SferaPay\(id)", withExtension: "m4a", subdirectory: "Sounds")
            ?? Bundle.main.url(forResource: "SferaPay\(fallback)", withExtension: "m4a", subdirectory: "Sounds")
        playing = url.flatMap { NSSound(contentsOf: $0, byReference: true) }
        let volume = UserDefaults.standard.object(forKey: DefaultsKey.paymentAlertVolume) as? Double ?? 100
        playing?.volume = Float(max(0, min(100, volume)) / 100)
        playing?.play()
    }
}

/// Announces payments: the sound of coins and a glass card at the top right,
/// each on its own switch, stacked with the event reminders.
final class PaymentAlertService {
    static let shared = PaymentAlertService()

    func announce(_ payment: Payment, sound: Bool = true) {
        // Practice has switches of its own, and a stack of its own.
        let defaults = UserDefaults.standard
        let (ringing, showing) = payment.practice
            ? (DefaultsKey.paymentFlowSound, DefaultsKey.paymentFlowPopup)
            : (DefaultsKey.paymentAlertSound, DefaultsKey.paymentAlertPopup)
        if sound, defaults.object(forKey: ringing) as? Bool ?? true {
            PaymentAlertSounds.play(PaymentAlertSounds.current)
        }
        guard defaults.object(forKey: showing) as? Bool ?? true else { return }
        let stay = defaults.object(forKey: DefaultsKey.paymentAlertStay) as? Int ?? 0
        EventAlertService.shared.present(stay: stay, group: payment.practice ? EventAlertService.practiceGroup : EventAlertService.paymentGroup,
                                         amount: (payment.amount, payment.currency)) { close in
            PaymentAlertCard(payment: payment, close: close)
        }
    }

    /// The button in Settings: a payment as one would look.
    func preview() {
        announce(Payment(amount: 49, currency: nil, product: L10n.shared.language == .ru ? "Консультация" : "Consultation",
                         source: L10n.shared.language == .ru ? "Почта" : "Mail"))
    }
}

/// One product the flow sells: its name and price.
struct FlowProduct: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var price: Double
    /// Its part of the whole sum, in %; nil shares equally.
    var share: Double?
}

/// The flow: payments for the chosen products come one after another, every
/// 0.2–1 s, with the coins' sound, until they add up to the target. A
/// practice of seeing it come; nothing real is paid.
final class PaymentFlow: ObservableObject {
    static let shared = PaymentFlow()
    static let maxProducts = 3

    @Published var products: [FlowProduct] { didSet { save() } }
    @Published var target: Double { didSet { UserDefaults.standard.set(target, forKey: DefaultsKey.paymentFlowTarget) } }
    @Published private(set) var running = false
    @Published private(set) var filled: Double = 0
    /// What each product has brought so far, by id.
    private var brought: [UUID: Double] = [:]
    private var next: DispatchWorkItem?

    private init() {
        let defaults = UserDefaults.standard
        let saved = defaults.data(forKey: DefaultsKey.paymentFlowProducts)
            .flatMap { try? JSONDecoder().decode([FlowProduct].self, from: $0) }
        products = saved ?? [FlowProduct(name: L10n.shared.language == .ru ? "Мой продукт" : "My product", price: 49)]
        target = defaults.object(forKey: DefaultsKey.paymentFlowTarget) as? Double ?? 10_000
    }

    private func save() {
        if let data = try? JSONEncoder().encode(products) {
            UserDefaults.standard.set(data, forKey: DefaultsKey.paymentFlowProducts)
        }
    }

    private var priced: [FlowProduct] { products.filter { $0.price > 0 && share(of: $0) > 0 } }

    /// A product's part of the whole, 0…1: its % against the sum of all the
    /// %, so 80 and 20 work, and so do 4 and 1.
    func share(of product: FlowProduct) -> Double {
        let all = products.filter { $0.price > 0 }
        let total = all.reduce(0) { $0 + ($1.share ?? 100 / Double(max(all.count, 1))) }
        guard product.price > 0, total > 0 else { return 0 }
        return (product.share ?? 100 / Double(all.count)) / total
    }

    /// The product furthest behind its share, now and then another, so the
    /// order stays alive while the sums keep to the %.
    private func pick(from candidates: [FlowProduct]) -> FlowProduct? {
        let behind = candidates.max { lag($0) < lag($1) }
        if Double.random(in: 0..<1) < 0.25 {
            return candidates.randomElement { share(of: $0) / $0.price }
        }
        return behind
    }

    private func lag(_ product: FlowProduct) -> Double {
        share(of: product) * max(filled, 1) - brought[product.id, default: 0]
    }
    static var isOn: Bool { UserDefaults.standard.object(forKey: DefaultsKey.paymentFlowOn) as? Bool ?? true }
    var canStart: Bool { Self.isOn && !priced.isEmpty && target > 0 }

    func start() {
        guard canStart else { return }
        next?.cancel()
        filled = 0
        brought = [:]
        running = true
        tick()
    }

    func stop() {
        next?.cancel()
        next = nil
        running = false
    }

    private func tick() {
        // Near the end, only what still fits, so the sum lands close to the target.
        let left = target - filled
        let fitting = priced.filter { $0.price <= left }
        guard running, let product = fitting.isEmpty ? priced.min(by: { $0.price < $1.price }) : pick(from: fitting)
        else { return stop() }
        filled += product.price
        brought[product.id, default: 0] += product.price
        let ru = L10n.shared.language == .ru
        let payment = Payment(amount: product.price, currency: nil, product: product.name, source: ru ? "Поток" : "Flow",
                              practice: true)
        PaymentLedger.practice.add(payment)
        PaymentAlertService.shared.announce(payment)
        // A long flow must not pile up windows: a stack keeps its three, a
        // list fills the screen down to the bottom and then moves along.
        EventAlertService.shared.trimToFit(group: EventAlertService.practiceGroup)
        guard filled < target else { return stop() }
        let work = DispatchWorkItem { [weak self] in self?.tick() }
        next = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int.random(in: 200...1000)), execute: work)
    }
}

private let paymentGreen = Color(red: 0.25, green: 0.86, blue: 0.5)

/// One payment card. Style 1 has a green bar beside the text, like the event
/// reminders; style 2 a gold coin with the currency's sign.
private struct PaymentAlertCard: View {
    let payment: Payment
    let close: () -> Void
    @State private var hovering = false
    @AppStorage(DefaultsKey.paymentAlertStyle) private var style = 1
    @AppStorage(DefaultsKey.paymentAlertRim) private var rim = 100.0

    private var ru: Bool { L10n.shared.language == .ru }
    private var currency: PaymentCurrency {
        payment.currency.flatMap(PaymentCurrency.init(rawValue:)) ?? .chosen
    }
    private var time: String { payment.date.formatted(date: .omitted, time: .shortened) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Group {
            if style == 2 { coinLayout } else { barLayout }
        }
        .padding(.trailing, 32)
        .padding(.leading, 14).padding(.vertical, 14)
        .frame(width: 320, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(hovering ? 0.16 : 0.08)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(ru ? "Закрыть" : "Close")
            .padding(10)
        }
        .foregroundStyle(.white)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private var amount: some View {
        Text(currency.format(payment.amount))
            .font(.system(size: 24, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(paymentGreen)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var product: some View {
        Text(payment.product)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(1)
    }

    private var barLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(payment.practice ? (ru ? "Тренировка" : "Practice") : (ru ? "Поступление" : "Payment")) · \(payment.source) · \(time)")
                .font(.system(size: 10.5))
                .foregroundStyle(paymentGreen.opacity(0.9))
                .lineLimit(1)
                .padding(.bottom, 1)
            amount.padding(.bottom, 2)
            product
        }
        .padding(.leading, 13)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(paymentGreen).frame(width: 3)
        }
    }

    private var coinLayout: some View {
        HStack(spacing: 12) {
            PaymentCoin(symbol: currency.symbol)
            VStack(alignment: .leading, spacing: 1) {
                (Text(payment.source).fontWeight(.semibold).foregroundColor(.white.opacity(0.7))
                    + Text(" · \(time)").foregroundColor(.white.opacity(0.45)))
                    .font(.system(size: 10.5))
                    .lineLimit(1)
                amount
                product
            }
        }
    }
}

/// A gold coin stamped with the currency's sign.
private struct PaymentCoin: View {
    let symbol: String
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.4),
                                                  Color(red: 0.85, green: 0.6, blue: 0.15)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(.white.opacity(0.45), lineWidth: 1).padding(size * 0.075)
            Text(symbol)
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.45, green: 0.3, blue: 0.05))
        }
        .frame(width: size, height: size)
        .shadow(color: .orange.opacity(0.35), radius: size * 0.15)
        .accessibilityHidden(true)
    }
}

private extension Array {
    /// A random element, each as likely as its weight.
    func randomElement(weight: (Element) -> Double) -> Element? {
        let weights = map { Swift.max(0, weight($0)) }
        let total = weights.reduce(0, +)
        guard total > 0 else { return randomElement() }
        var roll = Double.random(in: 0..<total)
        for (element, value) in zip(self, weights) {
            if roll < value { return element }
            roll -= value
        }
        return last
    }
}
