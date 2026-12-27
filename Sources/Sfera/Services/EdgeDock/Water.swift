// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - Store

/// One glass drunk: when and how much.
struct WaterEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var ml: Int
}

/// Water drunk, glass by glass, kept two months back. A day is counted from
/// midnight; the goal and the glass sizes are set in Settings.
final class WaterStore: ObservableObject {
    static let shared = WaterStore()

    @Published private(set) var entries: [WaterEntry] = []
    @Published private(set) var today = Date()
    private var dayObserver: Any?

    static let goalChoices = [1500, 2000, 2500, 3000, 3500]
    /// A goal of one's own: from half a litre to six, by a quarter.
    static let goalRange = 500...6000
    static let goalStep = 250
    static let sizeChoices = [100, 150, 200, 250, 300, 330, 350, 400, 500, 750, 1000]
    static let defaultSizes = [200, 250, 330, 500]

    private init() {
        if case .loaded(let saved) = SafeData.load([WaterEntry].self, from: file) { entries = saved }
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil,
                                                             queue: .main) { [weak self] _ in self?.today = Date() }
    }

    private var file: URL? { DataFiles.folder?.appendingPathComponent("water.json") }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(entries) { SafeData.save(data, to: file) }
    }

    var goal: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.waterGoal) as? Int ?? 2000
        return value > 0 ? value : 2000
    }

    /// The four glasses offered on the page.
    var sizes: [Int] {
        let raw = UserDefaults.standard.string(forKey: DefaultsKey.waterSizes) ?? ""
        let values = raw.split(separator: ",").compactMap { Int($0) }.filter { $0 > 0 }
        return values.count == 4 ? values : Self.defaultSizes
    }

    func setSize(_ index: Int, _ ml: Int) {
        var values = sizes
        guard values.indices.contains(index) else { return }
        values[index] = ml
        UserDefaults.standard.set(values.map(String.init).joined(separator: ","), forKey: DefaultsKey.waterSizes)
        objectWillChange.send()
    }

    var todayEntries: [WaterEntry] {
        let calendar = Calendar.current
        return entries.filter { calendar.isDate($0.date, inSameDayAs: today) }.sorted { $0.date > $1.date }
    }

    var todayTotal: Int { todayEntries.reduce(0) { $0 + $1.ml } }

    /// How full today is, 0…1 and on past 1 once the goal is passed.
    var share: Double { Double(todayTotal) / Double(goal) }

    func add(_ ml: Int) {
        today = Date()
        entries.append(WaterEntry(date: Date(), ml: ml))
        // Two months back is enough.
        let limit = Calendar.current.date(byAdding: .day, value: -60, to: Date()) ?? .distantPast
        entries.removeAll { $0.date < limit }
        save()
        DispatchQueue.main.async { EdgeDockService.shared.waterChanged() }
    }

    func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
        save()
        DispatchQueue.main.async { EdgeDockService.shared.waterChanged() }
    }

    /// A statistics reset: every glass, today's too; goal and sizes stay.
    func clearAll() {
        entries.removeAll()
        save()
        DispatchQueue.main.async { EdgeDockService.shared.waterChanged() }
    }

    func clearToday() {
        let calendar = Calendar.current
        entries.removeAll { calendar.isDate($0.date, inSameDayAs: today) }
        save()
        DispatchQueue.main.async { EdgeDockService.shared.waterChanged() }
    }
}

enum WaterStyle {
    static let aqua = Color(red: 0.25, green: 0.85, blue: 0.95)
    static let deep = Color(red: 0.12, green: 0.55, blue: 0.95)
    static let orange = Color(red: 1.0, green: 0.58, blue: 0.22)
    static let orangeLight = Color(red: 1.0, green: 0.72, blue: 0.35)

    /// "1 330" with a thin space between thousands.
    static func ml(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "\u{2009}"
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

// MARK: - Page

/// The side panel's water page: a glass that fills with a living wave as the
/// day's water is drunk, the goal beside it, the glass sizes to choose from,
/// one orange button to add the chosen glass, and today's glasses below.
struct EdgeDockWaterView: View {
    var preview = false
    @ObservedObject private var store = WaterStore.shared
    @AppStorage(DefaultsKey.waterSize) private var chosen = 250
    @AppStorage(DefaultsKey.waterGoal) private var goalRaw = 2000
    @AppStorage(DefaultsKey.waterSizes) private var sizesRaw = ""
    /// The level drawn, following the real one with a soft spring.
    @State private var level: Double = 0
    private var ru: Bool { L10n.shared.language == .ru }

    /// The custom glass, typed in its own chip, and whether it is the one chosen.
    @AppStorage(DefaultsKey.waterCustom) private var custom = 0
    @AppStorage(DefaultsKey.waterCustomChosen) private var customChosen = false
    @State private var typing = false
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool

    /// Three set sizes; the fourth chip is one's own.
    private var sizes: [Int] { _ = sizesRaw; return Array(store.sizes.prefix(3)) }
    private var glass: Int {
        if customChosen, custom > 0 { return custom }
        return sizes.contains(chosen) ? chosen : sizes[min(1, sizes.count - 1)]
    }
    private var customOn: Bool { customChosen && custom > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            HStack(alignment: .top, spacing: 18) {
                WaterGlass(level: level, animate: !preview)
                    .frame(width: 88, height: 150)
                summary
                    .padding(.top, 14)
                Spacer(minLength: 0)
            }
            chips
            addButton
            log
        }
        .padding(.horizontal, 4)
        .onAppear { level = min(1, store.share) }
        .onChange(of: store.todayTotal) { _, _ in
            withAnimation(.spring(response: 0.9, dampingFraction: 0.72)) { level = min(1, store.share) }
        }
        .onChange(of: goalRaw) { _, _ in
            withAnimation(.easeInOut(duration: 0.5)) { level = min(1, store.share) }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(ru ? "Вода" : "Water").font(.system(size: 14, weight: .semibold))
            Spacer()
            NotchMenuButton(title: ru ? "Настройки воды" : "Water settings", items: settingsItems, cornerRadius: 9) {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 28, height: 28)
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .help(ru ? "Настройки воды" : "Water settings")
        }
        .frame(height: 28)
    }

    private var settingsItems: [NotchMenuItem] {
        var items = WaterStore.goalChoices.map { goal in
            NotchMenuItem(title: (ru ? "Цель: " : "Goal: ") + Self.litres(goal, ru), checked: goal == store.goal) {
                goalRaw = goal
            }
        }
        let own = !WaterStore.goalChoices.contains(store.goal)
        items.append(NotchMenuItem(title: own ? (ru ? "Своя цель: " : "Own goal: ") + Self.litres(store.goal, ru) + "…"
                                              : (ru ? "Своя цель…" : "Own goal…"),
                                   checked: own, symbol: own ? nil : "pencil") { askGoal() })
        items.append(.separator)
        items.append(NotchMenuItem(title: ru ? "Начать день заново" : "Start the day over", symbol: "arrow.counterclockwise") {
            confirmClear()
        })
        return items
    }

    /// Asks for a goal of one's own, in litres ("2,2") or millilitres ("2200").
    private func askGoal() {
        let alert = NSAlert()
        alert.messageText = ru ? "Своя цель на день" : "Your own daily goal"
        alert.informativeText = ru ? "В литрах (например, 2,2) или в миллилитрах (2200)."
                                   : "In litres (e.g. 2.2) or millilitres (2200)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.stringValue = Self.litres(store.goal, ru).replacingOccurrences(of: ru ? " л" : " L", with: "")
        alert.accessoryView = field
        alert.addButton(withTitle: ru ? "Сохранить" : "Save")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn,
              let ml = Self.parseGoal(field.stringValue) else { return }
        goalRaw = ml
    }

    /// "2,2" or "2.2 л" read as litres, "2200" as millilitres; rounded to
    /// 50 ml and kept within half a litre to six.
    static func parseGoal(_ text: String) -> Int? {
        let cleaned = text.lowercased()
            .replacingOccurrences(of: ",", with: ".")
            .filter { "0123456789.".contains($0) }
        guard let value = Double(cleaned), value > 0 else { return nil }
        let ml = value < 20 ? value * 1000 : value
        let rounded = Int((ml / 50).rounded()) * 50
        return min(WaterStore.goalRange.upperBound, max(WaterStore.goalRange.lowerBound, rounded))
    }

    private func confirmClear() {
        let alert = NSAlert()
        alert.messageText = ru ? "Очистить сегодняшнюю воду?" : "Clear today's water?"
        alert.informativeText = ru ? "Все стаканы за сегодня удалятся. Это нельзя отменить."
                                   : "Every glass logged today is removed. This cannot be undone."
        alert.addButton(withTitle: ru ? "Очистить" : "Clear")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { store.clearToday() }
    }

    static func litres(_ ml: Int, _ ru: Bool) -> String {
        let value = Double(ml) / 1000
        let digits = value == value.rounded() ? 0 : ml % 100 == 0 ? 1 : 2
        return String(format: "%.\(digits)f", locale: Locale(identifier: ru ? "ru_RU" : "en_US"), value) + (ru ? " л" : " L")
    }

    private var summary: some View {
        let total = store.todayTotal, goal = store.goal
        let left = max(0, goal - total)
        let reached = total >= goal
        return VStack(alignment: .leading, spacing: 6) {
            (Text(WaterStyle.ml(total)).font(.system(size: 30, weight: .bold, design: .rounded))
             + Text(ru ? " мл" : " ml").font(.system(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.55)))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(total)))
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: total)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text((ru ? "из " : "of ") + WaterStyle.ml(goal) + (ru ? " мл" : " ml"))
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            Capsule().fill(.white.opacity(0.08)).frame(width: 140, height: 5)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [WaterStyle.orange, WaterStyle.aqua], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, 140 * min(1, store.share)))
                        .shadow(color: WaterStyle.aqua.opacity(0.5), radius: 4)
                        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: total)
                }
            Group {
                if reached {
                    Label(ru ? "Цель выполнена" : "Goal reached", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(WaterStyle.aqua)
                } else {
                    let glasses = Int((Double(left) / Double(max(1, glass))).rounded(.up))
                    Text(ru ? "ещё \(WaterStyle.ml(left)) мл · ≈\(glasses) по \(glass)"
                            : "\(WaterStyle.ml(left)) ml left · ≈\(glasses) × \(glass)")
                        .foregroundStyle(WaterStyle.orange.opacity(0.95))
                }
            }
            .font(.system(size: 10.5, weight: .medium))
            .lineLimit(1)
            .fixedSize()
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(Array(sizes.enumerated()), id: \.offset) { _, ml in
                let on = !customOn && ml == glass
                Button {
                    customChosen = false
                    chosen = ml
                    typing = false
                } label: {
                    VStack(spacing: 1) {
                        Text("\(ml)").font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                        Text(ru ? "мл" : "ml").font(.system(size: 9)).opacity(0.6)
                    }
                    .modifier(WaterChip(on: on))
                }
                .buttonStyle(.plain)
            }
            customChip
        }
        .animation(.easeOut(duration: 0.18), value: glass)
        .animation(.easeOut(duration: 0.18), value: typing)
    }

    /// One's own glass: a tap opens a field in the chip itself, a number and
    /// Return choose it; the orange button then adds it. The last one stays.
    @ViewBuilder
    private var customChip: some View {
        if typing {
            HStack(spacing: 2) {
                TextField("", text: $draft, prompt: Text("мл").foregroundColor(.black.opacity(0.4)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.black)
                    .focused($fieldFocused)
                    .onSubmit(commitCustom)
                    .onChange(of: draft) { _, new in
                        let digits = String(new.filter(\.isNumber).prefix(4))
                        if digits != new { draft = digits; return }
                        // Taken at once, as it is typed: the button says it,
                        // and a click anywhere else keeps it.
                        if let ml = Int(digits), ml >= 10 {
                            custom = min(3000, ml)
                            customChosen = true
                        }
                    }
                    .onChange(of: fieldFocused) { _, focused in
                        if !focused, typing { commitCustom() }
                    }
                    .onExitCommand { typing = false }
            }
            .padding(.horizontal, 6)
            .modifier(WaterChip(on: true))
            .onAppear { DispatchQueue.main.async { fieldFocused = true } }
        } else {
            Button(action: startCustom) {
                VStack(spacing: 1) {
                    if custom > 0 {
                        Text("\(custom)").font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                        Text(ru ? "свой" : "own").font(.system(size: 9)).opacity(0.6)
                    } else {
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                        Text(ru ? "свой" : "own").font(.system(size: 9)).opacity(0.6)
                    }
                }
                .modifier(WaterChip(on: customOn))
            }
            .buttonStyle(.plain)
            .help(ru ? "Свой объём: нажмите, введите миллилитры и Return" : "Your own amount: click, type millilitres, Return")
        }
    }

    private func startCustom() {
        // Already chosen, a tap edits it; otherwise the last one is chosen,
        // or a new one typed.
        if custom > 0, !customChosen {
            customChosen = true
            return
        }
        draft = custom > 0 ? "\(custom)" : ""
        typing = true
    }

    private func commitCustom() {
        if let ml = Int(draft), ml >= 10 {
            custom = min(3000, ml)
            customChosen = true
        }
        typing = false
    }

    private var addButton: some View {
        Button {
            if typing { commitCustom() }
            store.add(glass)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                Text(ru ? "Выпил \(glass) мл" : "Drank \(glass) ml").font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(LinearGradient(colors: [WaterStyle.orange, WaterStyle.orangeLight],
                                       startPoint: .leading, endPoint: .trailing), in: Capsule())
            .shadow(color: WaterStyle.orange.opacity(0.4), radius: 7)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var log: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(store.todayEntries) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: "drop.fill").font(.system(size: 9)).foregroundStyle(WaterStyle.aqua.opacity(0.8))
                        Text(entry.date.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Text("\(entry.ml) " + (ru ? "мл" : "ml"))
                            .font(.system(size: 11.5, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.85))
                        Button { withAnimation(.easeOut(duration: 0.2)) { store.remove(entry.id) } } label: {
                            Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.4))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(ru ? "Убрать этот стакан" : "Remove this glass")
                    }
                    .padding(.leading, 10).padding(.trailing, 4).frame(height: 28)
                    .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if store.todayEntries.isEmpty {
                    Text(ru ? "Сегодня пока ни стакана" : "No glass yet today")
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity).padding(.top, 14)
                }
            }
            .animation(.easeOut(duration: 0.25), value: store.todayEntries)
        }
        .scrollIndicators(.hidden)
    }
}

/// A glass-size chip: aqua when chosen.
private struct WaterChip: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity).frame(height: 38)
            .foregroundStyle(on ? Color.black : Color.white.opacity(0.85))
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(on ? AnyShapeStyle(LinearGradient(colors: [WaterStyle.aqua, WaterStyle.deep],
                                                            startPoint: .top, endPoint: .bottom))
                             : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(.white.opacity(on ? 0.3 : 0.08), lineWidth: 0.6))
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

// MARK: - Glass

/// A glass, slightly wider at the top, filling with water: two waves move
/// across its surface, a few bubbles rise, light runs down its left side,
/// marks at a quarter, half and three quarters. Full, it glows.
struct WaterGlass: View {
    var level: Double
    var animate = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animate)) { context in
            let t = animate ? context.date.timeIntervalSinceReferenceDate : 0
            let shape = GlassShape()
            ZStack {
                shape.fill(.white.opacity(0.05))
                WaterSurface(level: level, phase: t * 1.6, amplitude: level > 0.01 && level < 0.995 ? 3.5 : 0, waves: 1.2)
                    .fill(LinearGradient(colors: [WaterStyle.aqua.opacity(0.75), WaterStyle.deep.opacity(0.95)],
                                         startPoint: .top, endPoint: .bottom))
                    .clipShape(shape)
                WaterSurface(level: level - 0.012, phase: -t * 1.1 + 1.7, amplitude: level > 0.01 && level < 0.995 ? 2.6 : 0, waves: 1.7)
                    .fill(WaterStyle.aqua.opacity(0.3))
                    .clipShape(shape)
                bubbles(t)
                    .clipShape(shape)
                // Light down the left side of the glass.
                shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0),
                                                  .init(color: .white.opacity(0.02), location: 0.22),
                                                  .init(color: .clear, location: 0.5)],
                                          startPoint: .leading, endPoint: .trailing))
                marks
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.12)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.1)
            }
            .shadow(color: WaterStyle.aqua.opacity(level >= 0.995 ? 0.55 : 0.18), radius: level >= 0.995 ? 12 : 6)
        }
    }

    private var marks: some View {
        GeometryReader { g in
            ForEach([0.25, 0.5, 0.75], id: \.self) { m in
                Rectangle()
                    .fill(.white.opacity(level >= m ? 0.45 : 0.22))
                    .frame(width: m == 0.5 ? 12 : 8, height: 1)
                    .position(x: g.size.width * GlassShape.inset(at: m) + (m == 0.5 ? 12 : 8) / 2 + 9,
                              y: g.size.height * (1 - m))
            }
        }
        .allowsHitTesting(false)
    }

    private func bubbles(_ t: Double) -> some View {
        GeometryReader { g in
            let top = g.size.height * (1 - level)
            ForEach(0..<6, id: \.self) { i in
                let x = Double(i)
                let speed = 0.14 + 0.05 * abs(sin(x * 7.3))
                let age = (t * speed + abs(sin(x * 12.9898))).truncatingRemainder(dividingBy: 1)
                let span = max(0, g.size.height - top)
                let y = g.size.height - age * span
                let r = 1.2 + 1.2 * abs(sin(x * 3.1))
                Circle()
                    .fill(.white.opacity(0.35 * sin(.pi * age)))
                    .frame(width: r * 2, height: r * 2)
                    .position(x: g.size.width * (0.25 + 0.5 * abs(sin(x * 4.7))) + sin(t * 2 + x) * 2, y: y)
            }
            .opacity(level > 0.06 ? 1 : 0)
        }
    }
}

/// A glass: its top a little wider than its rounded bottom.
struct GlassShape: InsettableShape {
    var insetAmount: CGFloat = 0
    /// How far in, as a share of the width, the side stands at a height
    /// (0 the bottom, 1 the top).
    static func inset(at height: Double) -> CGFloat { CGFloat(0.09 * (1 - height)) }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let taper = r.width * 0.09, bottom: CGFloat = 20, top: CGFloat = 5
        var p = Path()
        p.move(to: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 0.3, y: r.minY + top), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - taper, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.maxX - taper - bottom, y: r.maxY), control: CGPoint(x: r.maxX - taper, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + taper + bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX + taper, y: r.maxY - bottom), control: CGPoint(x: r.minX + taper, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + 0.3, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> GlassShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// Water up to a level, its surface a moving wave.
struct WaterSurface: Shape {
    var level: Double
    var phase: Double
    var amplitude: CGFloat
    var waves: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard level > 0 else { return p }
        let y0 = rect.maxY - rect.height * CGFloat(min(1.02, level))
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 48
        for i in 0...steps {
            let f = Double(i) / Double(steps)
            let y = y0 + CGFloat(sin(f * 2 * .pi * waves + phase)) * amplitude
            p.addLine(to: CGPoint(x: rect.minX + rect.width * CGFloat(f), y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Around the water button in the panel: today's share as a thin ring,
/// orange into aqua.
struct EdgeDockWaterRing: View {
    @ObservedObject private var store = WaterStore.shared

    var body: some View {
        let share = min(1, store.share)
        ZStack {
            if share > 0 {
                Circle()
                    .trim(from: 0, to: share)
                    .stroke(AngularGradient(colors: [WaterStyle.orange, WaterStyle.aqua, WaterStyle.aqua],
                                            center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * share)),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.5)
                    .shadow(color: WaterStyle.aqua.opacity(share >= 1 ? 0.6 : 0.25), radius: 3)
            }
        }
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: share)
        .allowsHitTesting(false)
    }
}
