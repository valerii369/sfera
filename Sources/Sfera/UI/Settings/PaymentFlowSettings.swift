// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI
import AppKit

struct PaymentFlowSettings: View {
    let ru: Bool
    @ObservedObject private var flow = PaymentFlow.shared
    @State private var open: Bool

    init(ru: Bool, open: Bool = false) {
        self.ru = ru
        _open = State(initialValue: open)
    }

    /// `--preview-flow`: this block in a window of its own, opened, and the
    /// flow running, to look at both without going through Settings.
    static func preview() {
        let ru = L10n.shared.language == .ru
        let host = NSHostingController(rootView: SettingsCard(title: ru ? "Поступления" : "Payments") {
            PaymentFlowSettings(ru: ru, open: true)
        }.frame(width: 560).padding(20))
        let window = NSWindow(contentViewController: host)
        window.title = ru ? "Поток" : "Flow"
        window.setFrameOrigin(NSPoint(x: 120, y: 300))
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
        PaymentFlow.shared.start()
    }
    private static var previewWindow: NSWindow?
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var currencyCode = PaymentCurrency.usd.rawValue

    private var currency: PaymentCurrency { PaymentCurrency(rawValue: currencyCode) ?? .usd }
    private func money(_ value: Double) -> String { String(currency.format(value).dropFirst()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsRow(symbol: "sparkles", title: ru ? "Поток" : "Flow",
                        caption: ru ? "Поступления за ваши продукты приходят одно за другим, пока не наберётся цель."
                                    : "Payments for your products come one after another until they reach the target.") {
                HStack(spacing: 8) {
                    Button(open ? (ru ? "Скрыть" : "Hide") : (ru ? "Настроить поток" : "Set up the flow")) {
                        withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
                    }
                    Button {
                        flow.running ? flow.stop() : flow.start()
                    } label: {
                        Image(systemName: flow.running ? "stop.fill" : "play.fill")
                    }
                    .disabled(!flow.canStart && !flow.running)
                    .help(flow.running ? (ru ? "Остановить" : "Stop") : (ru ? "Запустить поток" : "Start the flow"))
                }
            }
            if flow.running || flow.filled > 0 { progress }
            if open { editor }
        }
    }

    private var progress: some View {
        HStack(spacing: 10) {
            ProgressView(value: min(flow.filled, flow.target), total: max(flow.target, 1))
                .tint(Color(red: 0.25, green: 0.86, blue: 0.5))
            Text("\(money(flow.filled)) \(ru ? "из" : "of") \(money(flow.target))")
                .font(.settingsBlock)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.leading, settingsRowTextInset)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach($flow.products) { $product in
                HStack(spacing: 8) {
                    TextField(ru ? "Продукт" : "Product", text: $product.name)
                        .settingsField()
                    FlowNumberField(value: $product.price, width: 110, unit: currency.symbol)
                    // Its part of the whole sum; with one product it is all of it.
                    if flow.products.count > 1 {
                        FlowNumberField(value: Binding(
                            get: { product.share ?? (100 / Double(flow.products.count)).rounded() },
                            set: { product.share = $0 }), width: 72, unit: "%")
                            .help(ru ? "Доля от общей суммы" : "Its part of the whole sum")
                    }
                    Button {
                        flow.products.removeAll { $0.id == product.id }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                            .frame(width: 20, height: SettingsMetrics.control).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(flow.products.count <= 1)
                    .help(ru ? "Убрать" : "Remove")
                }
            }
            if flow.products.count < PaymentFlow.maxProducts {
                Button {
                    flow.products.append(FlowProduct(name: "", price: 0))
                } label: {
                    Label(ru ? "Добавить продукт" : "Add a product", systemImage: "plus")
                }
            }
            HStack(spacing: 8) {
                Text(ru ? "Цель" : "Target")
                Spacer(minLength: 8)
                FlowNumberField(value: $flow.target, width: 130, unit: currency.symbol)
            }
        }
        .disabled(flow.running)
        .padding(.leading, settingsRowTextInset)
    }
}

/// A number typed as text: every digit can be erased, an empty field is 0,
/// and the value follows each keystroke.
private struct FlowNumberField: View {
    @Binding var value: Double
    let width: CGFloat
    var unit: String?
    @State private var text = ""

    private static func show(_ value: Double) -> String {
        value == 0 ? "" : (value.rounded() == value ? String(Int(value)) : String(value))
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
                let clean = typed.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
                if clean != typed { text = clean; return }
                value = Double(clean) ?? 0
            }
            .onChange(of: value) { _, new in
                if (Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0) != new { text = Self.show(new) }
            }
    }
}
