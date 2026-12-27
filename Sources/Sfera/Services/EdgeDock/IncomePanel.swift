// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import SwiftUI

/// The figures the income panel can show.
enum IncomePart: String, CaseIterable, Identifiable {
    case today, days7, days30, month, forecast

    static let everything = allCases.map(\.rawValue).joined(separator: ",")
    var id: String { rawValue }

    func short(_ ru: Bool) -> String {
        switch self {
        case .today: ru ? "Сегодня" : "Today"
        case .days7: ru ? "7 дней" : "7 days"
        case .days30: ru ? "30 дней" : "30 days"
        case .month: ru ? "В месяц" : "Monthly"
        case .forecast: ru ? "Прогноз" : "Forecast"
        }
    }

    static func shown(_ list: String) -> [IncomePart] {
        let ids = Set(list.split(separator: ",").map(String.init))
        return allCases.filter { ids.contains($0.rawValue) }
    }
}

/// The income panel: a glass card pinned at the top right with how much came
/// in over a period, its goal, averages and a chart. Payment cards and
/// reminders go below it.
final class IncomePanelService {
    static let shared = IncomePanelService()
    static let width: CGFloat = 320

    private var panel: IncomePanelWindow?
    private var height: CGFloat = 0
    private var defaultsWatch: NSObjectProtocol?
    private var pageWatch: AnyCancellable?
    /// The side panel's opened page, and whether the card has left for it.
    private var page: CGRect?
    private var aside = false

    static var isOn: Bool { UserDefaults.standard.object(forKey: DefaultsKey.incomePanelOn) as? Bool ?? true }

    func start() {
        guard defaultsWatch == nil else { return }
        defaultsWatch = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                                               queue: .main) { [weak self] _ in
            guard let self, Self.isOn != (self.panel != nil) else { return }
            // Never at once: drawing the panel's first text changes defaults
            // itself, and answering that here would build a second panel
            // inside the first one's making.
            DispatchQueue.main.async { self.sync() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                               queue: .main) { [weak self] _ in self?.place(animated: false) }
        pageWatch = EdgeDockService.shared.pageRects.sink { [weak self] rect in
            self?.page = rect
            self?.makeWay()
        }
        DispatchQueue.main.async { self.sync() }
    }

    /// Fades out while an opened page of the side panel lies over it.
    private func makeWay() {
        guard let panel, let target else { return }
        let covered = page.map { $0.intersects(target) } ?? false
        guard covered != aside else { return }
        aside = covered
        panel.ignoresMouseEvents = covered
        NSAnimationContext.runAnimationGroup { context in
            context.duration = covered ? 0.18 : 0.3
            panel.animator().alphaValue = covered ? 0 : 1
        }
    }

    /// Out or away, as Settings says.
    private func sync() {
        guard Self.isOn != (panel != nil) else { return }
        if Self.isOn {
            let view = IncomePanelView { [weak self] height in self?.fit(height) }
            let window = IncomePanelWindow(view)
            panel = window
            height = 0
            aside = false
            // Unseen until the view tells its height.
            window.alphaValue = 0
            window.orderFrontRegardless()
            EdgeDockService.shared.keepInFront()
        } else if let window = panel {
            panel = nil
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.2
                window.animator().alphaValue = 0
            }, completionHandler: { window.orderOut(nil) })
        }
        EventAlertService.shared.relayout()
    }

    /// The view changed its height: the window follows, its top held.
    private func fit(_ new: CGFloat) {
        let new = new.rounded(.up)
        guard panel != nil, new > 0, new != height else { return }
        let first = height == 0
        height = new
        // Not inside SwiftUI's own update.
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel else { return }
            self.place(animated: !first)
            if first {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.3
                    panel.animator().alphaValue = 1
                }
            }
            self.makeWay()
            EventAlertService.shared.relayout()
        }
    }

    private var target: CGRect? {
        guard height > 0, let area = NSScreen.screens.first?.visibleFrame else { return nil }
        return CGRect(x: area.maxX - 10 - Self.width, y: area.maxY - 10 - height, width: Self.width, height: height)
    }

    private func place(animated: Bool) {
        guard let panel, let target else { return }
        guard animated else {
            panel.setFrame(target, display: true)
            panel.invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.4
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.8, 0.25, 1)
            panel.animator().setFrame(target, display: true)
        }, completionHandler: { panel.invalidateShadow() })
    }

    /// The panel's lower edge where the cards on `screen` begin below it;
    /// nil when it is not there, as over a full-screen app.
    func bottom(on screen: NSScreen) -> CGFloat? {
        guard let panel, panel.isOnActiveSpace, screen == NSScreen.screens.first else { return nil }
        return target?.minY
    }

    static func openSettings() {
        SettingsRouter.shared.request(FeatureSettingsDestination(.sidePanel))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

private final class IncomePanelWindow: NSPanel {
    init(_ view: IncomePanelView) {
        super.init(contentRect: CGRect(x: 0, y: 0, width: IncomePanelService.width, height: 200),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        // With the side panel, over other apps' windows; not over a
        // full-screen one, where it would stand in the way.
        level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        isMovable = false
        hidesOnDeactivate = false
        let host = IncomeHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }

    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        // A click brings a window forward: the side panel stays above.
        if event.type == .leftMouseDown || event.type == .rightMouseDown { EdgeDockService.shared.keepInFront() }
    }
}

/// Takes the first click though the panel never becomes key.
private final class IncomeHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private extension View {
    /// Its own height as it comes and as it changes. A view on its way out no
    /// longer speaks, so folding does not wait for the card to fade.
    func tellsHeight(_ tell: @escaping (CGFloat) -> Void) -> some View {
        frame(width: IncomePanelService.width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { tell(proxy.size.height) }
                    .onChange(of: proxy.size.height) { _, height in tell(height) }
            })
            .transition(.opacity)
    }
}

let incomeGreen = Color(red: 0.25, green: 0.86, blue: 0.5)

struct IncomePanelView: View {
    /// Told how tall the card wants to be.
    let resized: (CGFloat) -> Void

    @ObservedObject private var ledger = PaymentLedger.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.incomePanelFolded) private var folded = false
    @AppStorage(DefaultsKey.incomePeriod) private var periodID = IncomePeriod.month.rawValue
    @AppStorage(DefaultsKey.incomeGoals) private var goals = "{}"
    @AppStorage(DefaultsKey.incomeRates) private var rates = "{}"
    @AppStorage(DefaultsKey.incomeChartOn) private var chartOn = true
    @AppStorage(DefaultsKey.incomeChartKind) private var chartKind = "growth"
    @AppStorage(DefaultsKey.incomeParts) private var parts = IncomePart.everything
    @AppStorage(DefaultsKey.paymentAlertCurrency) private var currencyCode = PaymentCurrency.usd.rawValue
    @AppStorage(DefaultsKey.paymentAlertRim) private var rim = 100.0
    @AppStorage(DefaultsKey.glassStyle) private var glassStyle = GlassStyle.matte.rawValue
    @State private var now = Date()
    private let clock = Timer.publish(every: 60, tolerance: 10, on: .main, in: .common).autoconnect()

    init(resized: @escaping (CGFloat) -> Void) { self.resized = resized }

    private var ru: Bool { l10n.language == .ru }
    private var period: IncomePeriod { IncomePeriod(rawValue: periodID) ?? .month }
    private var currency: PaymentCurrency { PaymentCurrency(rawValue: currencyCode) ?? .usd }

    /// The payments in the panel's currency, and what has no rate, by currency.
    private var entries: (counted: [IncomeEntry], left: [PaymentCurrency: Double]) {
        let table = IncomeTable.read(rates)
        var counted: [IncomeEntry] = [], left: [PaymentCurrency: Double] = [:]
        for record in ledger.records {
            let from = PaymentCurrency(rawValue: record.currency) ?? currency
            if let amount = IncomeRates.convert(record.amount, from: from, to: currency, rates: table) {
                counted.append(IncomeEntry(date: record.date, amount: amount))
            } else {
                left[from, default: 0] += record.amount
            }
        }
        return (counted, left)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let (counted, left) = entries
        // A payment newer than the last tick of the clock counts at once.
        let summary = IncomeSummary.make(counted, period: period, now: max(now, Date()))
        let goal = IncomeTable.read(goals)[period.rawValue].flatMap { $0 > 0 ? $0 : nil }
        // As large as the window; the content hangs from its top.
        Color.clear
        .overlay(alignment: .top) {
            if folded { row(summary, goal).tellsHeight(resized) } else { card(summary, goal, left).tellsHeight(resized) }
        }
        .foregroundStyle(.white)
        .background {
            // It stands over windows for good and its figures are small: the
            // text behind is blurred before the cards' own glass goes on.
            ZStack {
                // Glossy glass stays clearer than matte, as everywhere else.
                blur(shape).opacity(glassStyle == GlassStyle.glossy.rawValue ? 0.55 : 1)
                AlertCardBackground(shape: shape)
            }
        }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .contentShape(shape)
        .contextMenu {
            Button(ru ? "Открыть список" : "Open the list") { EdgeDockService.shared.openFinance(.income) }
            Button(ru ? "Внести поступление…" : "Add a payment…") { IncomeEntryWindow.show() }
            Button(ru ? "Настроить…" : "Settings…") { IncomePanelService.openSettings() }
            Divider()
            Button(ru ? "Открепить" : "Unpin") { UserDefaults.standard.set(false, forKey: DefaultsKey.incomePanelOn) }
        }
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.45), value: summary.total)
        .onReceive(clock) { now = $0 }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in now = Date() }
    }

    @ViewBuilder private func blur(_ shape: RoundedRectangle) -> some View {
        let material = shape.fill(.ultraThinMaterial).environment(\.appearsActive, true)
        if #available(macOS 15.0, *) { material.materialActiveAppearance(.active) } else { material }
    }

    // MARK: Numbers

    /// A sum as it stands: whole once it is large, with cents while small.
    private func exact(_ value: Double) -> String {
        currency.total(value >= 1000 ? value.rounded() : (value * 100).rounded() / 100)
    }
    /// An average or an estimate: no cents, unless it is under ten.
    private func about(_ value: Double) -> String {
        currency.total(value >= 10 ? value.rounded() : (value * 100).rounded() / 100)
    }
    /// A forecast is not exact to the dollar, so it does not look it.
    private func rough(_ value: Double) -> String {
        let step: Double = value >= 1000 ? 100 : value >= 100 ? 10 : 1
        return currency.total((value / step).rounded() * step)
    }

    // MARK: The card

    private func card(_ summary: IncomeSummary, _ goal: Double?, _ left: [PaymentCurrency: Double]) -> some View {
        let shown = IncomePart.shown(parts)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text(ru ? "Поступления" : "Payments").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 6)
                periodMenu
                foldButton
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    sum(summary, size: 34)
                    Text(goalLine(summary, goal))
                        .font(.system(size: 10.5)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let goal { IncomeRing(part: summary.total / goal, size: 58, line: 6) }
            }
            if summary.first == nil {
                Button { IncomeEntryWindow.show() } label: {
                    Label(ru ? "Внести первое поступление" : "Add the first payment", systemImage: "plus")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .choice(false, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if chartOn {
                IncomeChart(summary: summary, goal: goal, columns: chartKind == "columns",
                            forecast: shown.contains(.forecast), ru: ru, exact: exact)
            }
            tiles(summary, shown)
            if shown.contains(.forecast), let line = forecastLine(summary, goal) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 10)).foregroundStyle(incomeGreen)
                    (Text(line.0) + Text(line.1).fontWeight(.semibold).foregroundColor(.white))
                        .font(.system(size: 10.5)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
            if !left.isEmpty {
                Text((ru ? "Нет курса, не учтено: " : "No rate, not counted: ")
                     + left.keys.sorted { $0.rawValue < $1.rawValue }.map { $0.total(left[$0] ?? 0) }.joined(separator: ", "))
                    .font(.system(size: 10.5)).foregroundStyle(.orange).lineLimit(1)
                    .help(ru ? "Задайте курс: правый клик → «Настроить…»" : "Set the rate: right click → Settings…")
            }
        }
        .padding(14)
    }

    private func sum(_ summary: IncomeSummary, size: CGFloat) -> some View {
        Text(exact(summary.total))
            .font(.system(size: size, weight: .medium)).monospacedDigit()
            .contentTransition(.numericText(value: summary.total))
            .lineLimit(1).minimumScaleFactor(0.5)
    }

    private func goalLine(_ summary: IncomeSummary, _ goal: Double?) -> String {
        guard let goal else {
            if period == .all, let first = summary.first {
                return (ru ? "с " : "since ") + first.formatted(.dateTime.day().month(.wide).year().locale(locale))
            }
            return ru ? "цель не задана" : "no goal set"
        }
        let of = (ru ? "из " : "of ") + exact(goal)
        let rest = goal - summary.total
        return of + (rest > 0 ? (ru ? " · осталось " : " · left ") + exact(rest) : (ru ? " · цель выполнена" : " · goal reached"))
    }

    private func forecastLine(_ summary: IncomeSummary, _ goal: Double?) -> (String, String)? {
        if let forecast = summary.forecast, let end = summary.monthEnd {
            let day = end.formatted(.dateTime.day().month(.abbreviated).locale(locale)).replacingOccurrences(of: ".", with: "")
            return ((ru ? "Таким темпом к " : "At this pace by ") + day + ": ", rough(forecast))
        }
        if period == .all, let goal, let days = summary.daysLeft(to: goal) {
            return (ru ? "Таким темпом до цели: " : "At this pace to the goal: ", ru ? "≈ \(days) дн" : "≈ \(days) d")
        }
        return nil
    }

    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }

    private struct Tile: Identifiable {
        let id: IncomePart
        let title: String, value: String
        var note: String?
        let help: String
    }

    @ViewBuilder private func tiles(_ summary: IncomeSummary, _ shown: [IncomePart]) -> some View {
        let list = shown.compactMap { part -> Tile? in
            switch part {
            case .today:
                return Tile(id: part, title: ru ? "Сегодня" : "Today", value: exact(summary.today),
                            help: ru ? "Пришло сегодня" : "Came in today")
            case .days7:
                return Tile(id: part, title: ru ? "В среднем за 7 дней" : "7-day average", value: about(summary.average7),
                            note: ru ? "в день" : "a day",
                            help: ru ? "Сумма за последние 7 дней, делённая на дни. Пустые дни тоже считаются." : "The last 7 days' sum by day, empty days included.")
            case .days30:
                return Tile(id: part, title: ru ? "В среднем за 30 дней" : "30-day average", value: about(summary.average30),
                            note: ru ? "в день" : "a day",
                            help: ru ? "Сумма за последние 30 дней, делённая на дни. Пустые дни тоже считаются." : "The last 30 days' sum by day, empty days included.")
            case .month:
                return Tile(id: part, title: ru ? "В среднем за месяц" : "Monthly average",
                            value: summary.averageMonth.map(about) ?? "—",
                            help: summary.averageMonth == nil
                                ? (ru ? "Появится, когда закончится первый месяц" : "Comes once the first month is over")
                                : (ru ? "По законченным месяцам, без текущего" : "Over finished months, without this one"))
            case .forecast: return nil
            }
        }
        if !list.isEmpty {
            VStack(spacing: 6) {
                ForEach(Array(stride(from: 0, to: list.count, by: 2)), id: \.self) { index in
                    HStack(spacing: 6) {
                        tile(list[index])
                        if index + 1 < list.count { tile(list[index + 1]) }
                    }
                }
            }
        }
    }

    private func tile(_ tile: Tile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tile.title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(tile.value).font(.system(size: 15, weight: .medium)).monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let note = tile.note { Text(note).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.06)))
        .help(tile.help)
        .accessibilityElement(children: .combine)
    }

    // MARK: Folded

    private func row(_ summary: IncomeSummary, _ goal: Double?) -> some View {
        HStack(spacing: 11) {
            if let goal { IncomeRing(part: summary.total / goal, size: 38, line: 4) }
            VStack(alignment: .leading, spacing: 1) {
                sum(summary, size: 20)
                Text(goal.map { (ru ? "из " : "of ") + exact($0) + " " + period.phrase(ru) } ?? period.phrase(ru))
                    .font(.system(size: 10)).monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            if chartOn, summary.total > 0 {
                IncomeGrowth(summary: summary, goal: nil, forecast: false, slots: max(1, summary.steps.count))
                    .frame(minWidth: 30, maxWidth: 62).frame(height: 26)
                    .accessibilityHidden(true)
            }
            foldButton
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }

    // MARK: Controls

    private var periodMenu: some View {
        NotchMenuButton(title: ru ? "Период" : "Period", items: IncomePeriod.allCases.map { choice in
            NotchMenuItem(title: choice.title(ru), checked: choice == period) { periodID = choice.rawValue }
        }, cornerRadius: 11) {
            HStack(spacing: 4) {
                Text(period.title(ru)).font(.system(size: 11, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).opacity(0.6)
            }
            .padding(.horizontal, 9).frame(height: 22)
            .background(Capsule().fill(.white.opacity(0.10)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .accessibilityValue(period.title(ru))
    }

    private var foldButton: some View {
        Button { withAnimation(.easeInOut(duration: 0.3)) { folded.toggle() } } label: {
            Image(systemName: folded ? "chevron.down" : "chevron.up")
                .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.white.opacity(0.08)))
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 11, lifts: false))
        .help(folded ? (ru ? "Развернуть" : "Unfold") : (ru ? "Свернуть" : "Fold"))
        .accessibilityLabel(folded ? (ru ? "Развернуть" : "Unfold") : (ru ? "Свернуть" : "Fold"))
    }
}

/// How much of the goal is there: a ring with the percent inside. Past the
/// goal the ring stays full and the number goes on.
private struct IncomeRing: View {
    let part: Double
    let size: CGFloat, line: CGFloat

    var body: some View {
        let filled = min(max(part, 0), 1)
        ZStack {
            Circle().stroke(incomeGreen.opacity(0.17), lineWidth: line)
            if filled > 0 {
                Circle().trim(from: 0, to: filled)
                    .stroke(AngularGradient(colors: [incomeGreen.opacity(0.55), incomeGreen], center: .center,
                                            startAngle: .zero, endAngle: .degrees(360 * filled)),
                            style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: incomeGreen.opacity(0.35), radius: 3)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0.5) {
                // Rounded down: 100% only once the goal is truly there.
                Text("\(Int(min(part * 100 + 1e-9, 99_999)))").font(.system(size: size * 0.28, weight: .medium)).monospacedDigit()
                Text("%").font(.system(size: size * 0.15, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, line)
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("\(Int(part * 100))%")
    }
}

/// The chart with its dates below; under the pointer, a day and its sum.
private struct IncomeChart: View {
    let summary: IncomeSummary
    let goal: Double?
    let columns: Bool
    let forecast: Bool
    let ru: Bool
    let exact: (Double) -> String
    @State private var hovered: Int?

    private var slices: [IncomeSummary.Slice] { columns ? summary.columns : summary.steps }
    private var slots: Int { max(1, columns && summary.columnsAreMonths ? summary.columns.count : summary.slots) }
    private var locale: Locale { Locale(identifier: ru ? "ru_RU" : "en_US") }

    var body: some View {
        VStack(spacing: 5) {
            Group {
                if columns {
                    IncomeColumns(slices: slices, slots: slots, hovered: hovered)
                } else {
                    IncomeGrowth(summary: summary, goal: goal, forecast: forecast, slots: slots, hovered: hovered,
                                 goalLabel: goal.map { (ru ? "Цель " : "Goal ") + exact($0) })
                        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.12)).frame(height: 0.75) }
                }
            }
            .frame(height: 92)
            .overlay {
                GeometryReader { proxy in
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let point) = phase {
                                let index = Int(point.x / max(proxy.size.width, 1) * CGFloat(slots))
                                hovered = slices.indices.contains(index) ? index : nil
                            } else { hovered = nil }
                        }
                }
            }
            ZStack {
                HStack {
                    Text(edge(slices.first?.start)).opacity(hovered == nil ? 1 : 0)
                    Spacer()
                    Text(lastLabel).opacity(hovered == nil ? 1 : 0)
                }
                .foregroundStyle(.white.opacity(0.45))
                if let hovered, slices.indices.contains(hovered) {
                    Text(caption(hovered)).foregroundStyle(.white.opacity(0.85))
                }
            }
            .font(.system(size: 9.5)).monospacedDigit().lineLimit(1)
        }
        .accessibilityElement()
        .accessibilityLabel(ru ? "График поступлений" : "Payments chart")
        .accessibilityValue(exact(summary.total))
    }

    private func date(_ date: Date) -> String {
        let text: String = columns && summary.columnsAreMonths
            ? date.formatted(.dateTime.month(.abbreviated).year().locale(locale))
            : date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        return text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "[ \u{00A0}\u{202F}]г$", with: "", options: .regularExpression)
    }

    private func edge(_ start: Date?) -> String {
        guard let start else { return "" }
        return summary.period == .today ? "0:00" : date(start)
    }

    private var lastLabel: String {
        switch summary.period {
        case .today: "24:00"
        case .month: summary.monthEnd.map(date) ?? ""
        default: columns && summary.columnsAreMonths ? date(slices.last?.start ?? Date()) : (ru ? "сегодня" : "today")
        }
    }

    /// "12 дек · +$149", and for the growth the sum by then.
    private func caption(_ index: Int) -> String {
        let slice = slices[index]
        let hour = Calendar.current.component(.hour, from: slice.start)
        let when = summary.period == .today ? "\(hour):00–\(hour + 1):00" : date(slice.start)
        let came = slice.sum > 0 ? "+" + exact(slice.sum) : exact(0)
        guard !columns else { return "\(when) · \(came)" }
        let sum = slices[0...index].reduce(0) { $0 + $1.sum }
        return "\(when) · \(came) · \(ru ? "всего" : "in all") \(exact(sum))"
    }
}

/// The sum growing over the period, with the goal and where it is heading.
private struct IncomeGrowth: View {
    let summary: IncomeSummary
    let goal: Double?
    let forecast: Bool
    let slots: Int
    var hovered: Int?
    var goalLabel: String?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            let sums = summary.steps.reduce(into: [0.0]) { $0.append(($0.last ?? 0) + $1.sum) }
            let end = sums.last ?? 0
            let ahead = forecast && slots > summary.steps.count ? summary.forecast : nil
            let top = max(goal ?? 0, end, ahead ?? 0, 1) * 1.06
            let x = { (step: Int) in width * CGFloat(step) / CGFloat(max(slots, 1)) }
            let y = { (value: Double) in height * (1 - CGFloat(value / top)) }
            let now = CGPoint(x: x(sums.count - 1), y: y(end))
            let line = Path { path in
                for (step, value) in sums.enumerated() {
                    let point = CGPoint(x: x(step), y: y(value))
                    step == 0 ? path.move(to: point) : path.addLine(to: point)
                }
            }
            let area = Path { path in
                path.addPath(line)
                path.addLine(to: CGPoint(x: now.x, y: height))
                path.addLine(to: CGPoint(x: 0, y: height))
                path.closeSubpath()
            }
            ZStack(alignment: .topLeading) {
                area.fill(LinearGradient(colors: [incomeGreen.opacity(0.30), incomeGreen.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                if let goal {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y(goal)))
                        path.addLine(to: CGPoint(x: width, y: y(goal)))
                    }
                    .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    // Under the line, unless the growth has already passed it there.
                    if let goalLabel, y(goal) < height - 16 {
                        Text(goalLabel).font(.system(size: 9.5)).monospacedDigit()
                            .foregroundStyle(.white.opacity(0.6)).offset(y: y(goal) + 3)
                    }
                }
                if let ahead {
                    Path { path in
                        path.move(to: now)
                        path.addLine(to: CGPoint(x: width, y: y(ahead)))
                    }
                    .stroke(incomeGreen.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 4]))
                }
                line.stroke(incomeGreen, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let hovered, sums.indices.contains(hovered + 1) {
                    Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: height).offset(x: x(hovered + 1) - 0.5)
                    dot.position(x: x(hovered + 1), y: y(sums[hovered + 1]))
                } else {
                    dot.position(now)
                }
            }
        }
    }

    private var dot: some View {
        Circle().fill(incomeGreen).frame(width: 7, height: 7)
            .padding(1.5).background(Circle().fill(.black.opacity(0.5)))
    }
}

/// What each day (or hour, or month) brought, side by side.
private struct IncomeColumns: View {
    let slices: [IncomeSummary.Slice]
    let slots: Int
    let hovered: Int?

    var body: some View {
        GeometryReader { proxy in
            let top = max(slices.map(\.sum).max() ?? 0, 1) * 1.04
            let gap: CGFloat = 2
            let step = proxy.size.width / CGFloat(max(slots, 1))
            let width = min(max(1, step - gap), 28)
            ZStack(alignment: .bottomLeading) {
                ForEach(Array(slices.enumerated()), id: \.offset) { index, slice in
                    let lit = hovered.map { $0 == index } ?? (index == slices.count - 1)
                    UnevenRoundedRectangle(topLeadingRadius: min(3, width / 2), topTrailingRadius: min(3, width / 2))
                        .fill(incomeGreen.opacity(lit ? 1 : 0.6))
                        .frame(width: width, height: slice.sum > 0 ? max(2, proxy.size.height * CGFloat(slice.sum / top)) : 0)
                        .offset(x: step * CGFloat(index) + (step - width) / 2)
                }
                Rectangle().fill(.white.opacity(0.12)).frame(height: 0.75)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomLeading)
        }
    }
}
