// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

// MARK: - Potential

/// How far along the way to oneself: every program «Отпускаю → Выбираю»
/// gives 0–200 points (−100 on its scale is 0, +100 is 200), one not yet
/// turned to the plus gives 0. The most is 200 a program, so it shows at
/// once what is still ahead. Ten levels, one per tenth.
struct JourneyStats {
    struct Part {
        var programs = 0
        var points = 0
        var most: Int { programs * 200 }
        var share: Double { most > 0 ? Double(points) / Double(most) : 0 }
        /// Where the centre stands, −100 … +100: the mean of its programs'
        /// scales, one not yet turned counting −100; none, 0 — in balance.
        var balance: Int { programs > 0 ? Int((Double(points) / Double(programs)).rounded()) - 100 : 0 }
        /// The balance as 0…1, for rings: 0.5 is balance.
        var fill: Double { Double(balance + 100) / 200 }
    }

    /// Index 0…6: the centres 1–7; 7: general, without a centre.
    var parts = Array(repeating: Part(), count: 8)
    var points: Int { parts.reduce(0) { $0 + $1.points } }
    var most: Int { parts.reduce(0) { $0 + $1.most } }
    var share: Double { most > 0 ? Double(points) / Double(most) : 0 }

    var level: Int { min(10, Int(share * 10) + 1) }
    /// Points still to make for the next level; nil at the last.
    var toNext: Int? {
        guard level < 10 else { return nil }
        let need = Int((Double(level) / 10 * Double(most)).rounded(.up))
        return max(1, need - points)
    }

    static let levels = ["Начало", "Пробуждение", "Осознание", "Выбор", "Опора",
                         "Сила", "Ясность", "Поток", "Сияние", "Суть"]
    static let levelsEn = ["Start", "Awakening", "Awareness", "Choice", "Footing",
                           "Strength", "Clarity", "Flow", "Radiance", "Essence"]
    static func levelName(_ level: Int, _ ru: Bool) -> String {
        let names = ru ? levels : levelsEn
        return names[min(max(level, 1), 10) - 1]
    }

    /// The way as it stood at the end of `day` (today: as it stands now).
    static func on(_ day: Date = Date()) -> JourneyStats {
        var stats = JourneyStats()
        let end = Calendar.current.startOfDay(for: day).addingTimeInterval(86_400)
        for program in SelfStore.shared.programs where !program.negative.isEmpty || program.positive != nil {
            guard program.created < end else { continue }
            let index = SelfCenter.of(program.center).map { $0.rawValue - 1 } ?? 7
            stats.parts[index].programs += 1
            if let since = program.plusSince, since < end, let score = program.score(today: day) {
                stats.parts[index].points += score - SelfProgram.low
            }
        }
        return stats
    }
}

// MARK: - The day

/// Today in numbers: tasks, practices, water; what was left undone.
struct DayStats {
    var tasksDone = 0
    var tasksPlanned = 0
    var onTime = 0
    var timed = 0
    var practicesDone = 0
    var practices = 0
    var water = 0
    var waterGoal = 2000
    var missed: [String] = []

    var taskShare: Double { tasksPlanned > 0 ? Double(tasksDone) / Double(tasksPlanned) : 0 }
    var practiceShare: Double { practices > 0 ? Double(practicesDone) / Double(practices) : 0 }
    var waterShare: Double { waterGoal > 0 ? min(1, Double(water) / Double(waterGoal)) : 0 }
    /// Points the practices brought today: +2 each.
    var gained: Int { practicesDone * SelfProgram.step }

    /// The day as one number: the mean of what was planned in it.
    var share: Double {
        var parts: [Double] = []
        if tasksPlanned > 0 { parts.append(min(1, taskShare)) }
        if practices > 0 { parts.append(practiceShare) }
        parts.append(waterShare)
        return parts.reduce(0, +) / Double(parts.count)
    }

    static func today() -> DayStats {
        var stats = DayStats()
        let now = Date()
        let calendar = Calendar.current
        let store = TaskStore.shared
        // Planned for today: every daily task (on its days), and the one-time
        // ones set for today or ticked off today. Practices count apart.
        var planned: [DayTask] = []
        for task in store.daily where task.schedule?.comes(on: now) ?? true { planned.append(task) }
        for task in store.oneOff {
            let doneToday = task.doneAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false
            let setToday = task.schedule?.comes(on: now) ?? false
            if doneToday || (setToday && task.doneAt == nil) { planned.append(task) }
        }
        for task in planned {
            let done = task.isDone(on: now) && (task.doneAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false)
            if done { stats.tasksDone += 1 } else { stats.missed.append(task.title) }
            if let schedule = task.schedule {
                stats.timed += 1
                let end = schedule.start(on: now).addingTimeInterval(TimeInterval(task.blockMinutes * 60 + 30 * 60))
                if done, let at = task.doneAt, at <= end { stats.onTime += 1 }
            }
        }
        stats.tasksPlanned = planned.count
        let practices = SelfStore.shared.inPlus
        stats.practices = practices.count
        stats.practicesDone = practices.filter { $0.isDone(on: now) }.count
        stats.water = WaterStore.shared.todayTotal
        stats.waterGoal = WaterStore.shared.goal
        return stats
    }
}

/// What each day of the week came to, kept for the week's rings: tasks are
/// not kept day by day anywhere else; practices and water are.
struct DayRecord: Codable, Equatable {
    var tasksDone: Int
    var tasksPlanned: Int
}

final class DayJournal {
    static let shared = DayJournal()
    private(set) var days: [String: DayRecord] = [:]

    private var file: URL? { DataFiles.folder?.appendingPathComponent("days.json") }

    private init() {
        if case .loaded(let saved) = SafeData.load([String: DayRecord].self, from: file) { days = saved }
    }

    /// Writes today's tasks down; kept 60 days.
    func note(_ stats: DayStats, on day: Date = Date()) {
        let record = DayRecord(tasksDone: stats.tasksDone, tasksPlanned: stats.tasksPlanned)
        let key = SelfProgram.key(day)
        guard days[key] != record else { return }
        days[key] = record
        let oldest = SelfProgram.key(Date().addingTimeInterval(-60 * 86_400))
        days = days.filter { $0.key >= oldest }
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(days) { SafeData.save(data, to: file) }
    }

    /// A statistics reset: the week's days forgotten.
    func clear() {
        days = [:]
        guard let file else { return }
        if let data = try? JSONEncoder().encode(days) { SafeData.save(data, to: file) }
    }

    /// One day's three shares: tasks, practices, water; nil when nothing is known.
    func shares(on day: Date) -> (tasks: Double, practices: Double, water: Double)? {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            let today = DayStats.today()
            return (min(1, today.taskShare), today.practiceShare, today.waterShare)
        }
        guard day < Date() else { return nil }
        let key = SelfProgram.key(day)
        let tasks = days[key].map { $0.tasksPlanned > 0 ? Double($0.tasksDone) / Double($0.tasksPlanned) : 0 }
        let plus = SelfStore.shared.inPlus.filter { ($0.plusSince ?? .distantFuture) < calendar.startOfDay(for: day).addingTimeInterval(86_400) }
        let practices = plus.isEmpty ? nil : Double(plus.filter { $0.isDone(on: day) }.count) / Double(plus.count)
        let drunk = WaterStore.shared.entries.filter { calendar.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.ml }
        let water = drunk > 0 ? min(1, Double(drunk) / Double(WaterStore.shared.goal)) : nil
        if tasks == nil, practices == nil, water == nil { return nil }
        return (min(1, tasks ?? 0), practices ?? 0, water ?? 0)
    }

    /// Days in a row with some practice done, up to today (today once done).
    func streak() -> Int {
        let done = Set(SelfStore.shared.programs.flatMap(\.doneDays))
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: Date())
        if !done.contains(SelfProgram.key(day)), let yesterday = calendar.date(byAdding: .day, value: -1, to: day) { day = yesterday }
        var count = 0
        while done.contains(SelfProgram.key(day)) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

// MARK: - Service

/// «Путь к себе» on a click, and the day's summary at its hour.
final class JourneyService {
    static let shared = JourneyService()

    static let reportChoices = Array(stride(from: 18 * 60, through: 23 * 60 + 30, by: 30))

    private var timer: Timer?
    private var pathOpen = false

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.tick()
            // For a look at the cards right after launch.
            if CommandLine.arguments.contains("--open-journey") { self?.showPath() }
            if CommandLine.arguments.contains("--open-day-report") { self?.showReport() }
        }
    }

    private func tick() {
        DayJournal.shared.note(DayStats.today())
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: DefaultsKey.dayReport) as? Bool ?? true else { return }
        let at = defaults.object(forKey: DefaultsKey.dayReportTime) as? Int ?? 21 * 60 + 30
        let now = Date()
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let key = SelfProgram.key(now)
        // Only within two hours of its time: a Mac woken late shows nothing stale.
        guard minute >= at, minute < at + 120, defaults.string(forKey: DefaultsKey.dayReportShown) != key else { return }
        defaults.set(key, forKey: DefaultsKey.dayReportShown)
        if defaults.bool(forKey: DefaultsKey.dayReportSound) {
            EventAlertSounds.play(defaults.string(forKey: DefaultsKey.dayReportSoundName) ?? "own:Zen")
        }
        showReport()
    }

    func showReport() {
        let stats = DayStats.today()
        DayJournal.shared.note(stats)
        EventAlertService.shared.present(stay: 0, width: 360) { close in DayReportCard(stats: stats, close: close) }
    }

    func showPath() {
        guard !pathOpen else { return }
        pathOpen = true
        EventAlertService.shared.presentUnderIsland(width: 400) { [weak self] close in
            JourneyPathCard(stats: JourneyStats.on(), close: {
                self?.pathOpen = false
                close()
            })
        }
    }
}

// MARK: - Pieces

enum JourneyStyle {
    static let tasks = Color(red: 1, green: 0.62, blue: 0.2)
    static let practices = Color(red: 0.36, green: 0.86, blue: 0.5)
    static let water = Color(red: 0.3, green: 0.84, blue: 0.95)
    static let general = Color(white: 0.62)

    static func color(_ index: Int) -> Color { index < 7 ? SelfCenter.allCases[index].color : general }

    /// «39,5»: one decimal, a comma in Russian.
    static func percent(_ share: Double, _ ru: Bool) -> String {
        String(format: "%.1f", locale: Locale(identifier: ru ? "ru_RU" : "en_US"), share * 100)
    }

    static func points(_ value: Int, _ ru: Bool) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ru ? "\u{202F}" : ","
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func programs(_ count: Int, _ ru: Bool) -> String {
        guard ru else { return count == 1 ? "1 program" : "\(count) programs" }
        let tail = count % 100
        let word = (11...14).contains(tail) ? "программ"
            : count % 10 == 1 ? "программа" : (2...4).contains(count % 10) ? "программы" : "программ"
        return "\(count) \(word)"
    }
}

/// A ring with a soft glow, its track the same colour faded.
struct JourneyRing: View {
    let share: Double
    let color: Color
    let size: CGFloat
    let line: CGFloat
    var glow = true

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.17), lineWidth: line)
            if share > 0 {
                Circle().trim(from: 0, to: min(1, share))
                    .stroke(AngularGradient(colors: [color.opacity(0.7), color], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * min(1, share))),
                            style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(glow ? 0.5 : 0), radius: 4)
            }
        }
        .frame(width: size, height: size)
    }
}

/// The seven centres as one ring of seven arcs, each filled as far as its
/// centre is worked through.
struct JourneyCentersRing: View {
    let stats: JourneyStats
    let size: CGFloat
    let line: CGFloat
    var gap = 0.012

    var body: some View {
        ZStack {
            ForEach(0..<7, id: \.self) { index in
                let from = Double(index) / 7 + gap
                let span = 1.0 / 7 - gap * 2
                let color = JourneyStyle.color(index)
                Circle().trim(from: from, to: from + span)
                    .stroke(color.opacity(0.18), style: StrokeStyle(lineWidth: line, lineCap: .round))
                if stats.parts[index].fill > 0 {
                    Circle().trim(from: from, to: from + span * stats.parts[index].fill)
                        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .shadow(color: color.opacity(0.5), radius: line / 2)
                }
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: size, height: size)
    }
}

/// The chip in the head of «Выбираю»: the centres' ring and the potential.
struct JourneyChip: View {
    @ObservedObject private var store = SelfStore.shared
    let ru: Bool
    @State private var hovering = false

    var body: some View {
        let stats = JourneyStats.on(store.today)
        Button { JourneyService.shared.showPath() } label: {
            // Round as the column's other buttons: the narrow head has no
            // room for words; the share is in the tooltip and the card.
            JourneyCentersRing(stats: stats, size: 18, line: 2.6, gap: 0.02)
                .frame(width: 26, height: 26)
                .background(Circle().fill(.white.opacity(hovering ? 0.16 : 0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(ru ? "Путь к себе · \(JourneyStyle.percent(stats.share, ru))% · уровень \(stats.level)"
                 : "The way to oneself · \(JourneyStyle.percent(stats.share, ru))% · level \(stats.level)")
    }
}

/// Around ◐ in the side panel: the centres' ring, thin as water's.
struct JourneyDockRing: View {
    @ObservedObject private var store = SelfStore.shared
    var body: some View {
        JourneyCentersRing(stats: JourneyStats.on(store.today), size: 41, line: 2, gap: 0.016)
            .allowsHitTesting(false)
    }
}

/// The glass of a card: matte or glossy as set, with its light edge.
private struct JourneyCardGlass: ViewModifier {
    func body(content: Content) -> some View {
        // The open island's own corners, as the card grows out of it.
        let shape = RoundedRectangle(cornerRadius: NotchLayout.surfaceRadius(height: 1_000), style: .continuous)
        content
            .foregroundStyle(.white)
            .background { AlertCardBackground(shape: shape, soft: true) }
            // The island's own faint rim, at the strength set for it: its
            // 1.5 pt line shows only its inner half, one pixel on screen.
            .overlay(shape.strokeBorder(Color.white.opacity(0.18 * NotchProXDRFit.rimStrength()), lineWidth: 0.75))
            .clipShape(shape)
            .environment(\.colorScheme, .dark)
    }
}

private struct JourneyClose: View {
    let ru: Bool
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.16 : 0.08)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(ru ? "Закрыть" : "Close")
    }
}

// MARK: - «Путь к себе»

struct JourneyPathCard: View {
    let stats: JourneyStats
    let close: () -> Void
    private var ru: Bool { L10n.shared.language == .ru }
    private static let ring: CGFloat = 26
    private static let label: CGFloat = 118

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(ru ? "Путь к себе" : "The way to oneself").font(.system(size: 15, weight: .bold))
                Spacer()
                JourneyClose(ru: ru, action: close)
            }
            .padding(.bottom, 18)
            head.padding(.bottom, 32)
            centres
            Rectangle().fill(.white.opacity(0.07)).frame(height: 1).padding(.vertical, 14)
            general
        }
        // Clear of the island's round corners on every side.
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(width: 400, alignment: .leading)
        // Grown out of the island: black at the top as the island is,
        // melting into the glass below.
        .background(alignment: .top) {
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.3),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 110)
        }
        .modifier(JourneyCardGlass())
    }

    private var head: some View {
        HStack(alignment: .center, spacing: 22) {
            ZStack {
                JourneyCentersRing(stats: stats, size: 88, line: 8, gap: 0.008)
                VStack(spacing: -2) {
                    Text("\(stats.level)").font(.system(size: 28, weight: .medium)).monospacedDigit()
                    Text(ru ? "уровень" : "level").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(JourneyStyle.percent(stats.share, ru)).font(.system(size: 34, weight: .medium)).monospacedDigit()
                    Text("%").font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                Text(stats.level < 10
                     ? "\(JourneyStats.levelName(stats.level, ru)) → \(JourneyStats.levelName(stats.level + 1, ru))"
                     : JourneyStats.levelName(10, ru))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                (Text(JourneyStyle.points(stats.points, ru)) + Text(" / \(JourneyStyle.points(stats.most, ru))")
                 + Text(stats.toNext.map { ru ? " · ещё \($0) до \(stats.level + 1)-го" : " · \($0) to level \(stats.level + 1)" } ?? ""))
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    /// The centres, the seventh at the top: a neon ring each and its
    /// balance beside, with a small even gap between them.
    private var centres: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach((0..<7).reversed(), id: \.self) { index in
                let part = stats.parts[index]
                let center = SelfCenter.allCases[index]
                row(badge: badge(index, part), title: center.title(ru), programs: part.programs, part: part,
                    color: JourneyStyle.color(index))
                    .help("\(index + 1) · \(center.title(ru)): \(center.about(ru))")
            }
        }
    }

    private func badge(_ index: Int, _ part: JourneyStats.Part) -> some View {
        let color = JourneyStyle.color(index)
        let lit = 0.35 + 0.65 * part.fill
        return ZStack {
            Circle().fill(color.opacity(0.55 * lit)).frame(width: Self.ring + 6, height: Self.ring + 6).blur(radius: 6)
            Circle().fill(Color(white: 0.08))
            Circle().stroke(color.opacity(0.2), lineWidth: 2.8)
            Circle().trim(from: 0, to: part.fill)
                .stroke(color, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.8 * lit), radius: 3)
            Text("\(index + 1)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(color)
        }
        .frame(width: Self.ring, height: Self.ring)
    }

    private func row<Badge: View>(badge: Badge, title: String, programs: Int, part: JourneyStats.Part, color: Color) -> some View {
        HStack(spacing: 12) {
            badge
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(programs > 0 ? JourneyStyle.programs(programs, ru) : (ru ? "нет программ" : "no programs"))
                    .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
            }
            .frame(width: Self.label, alignment: .leading)
            .opacity(programs > 0 ? 1 : 0.5)
            JourneyBalanceBar(value: part.balance, color: color, empty: programs == 0)
        }
        .frame(height: Self.ring + 2)
    }

    private var general: some View {
        let part = stats.parts[7]
        return row(badge: Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5).frame(width: 14, height: 14).frame(width: Self.ring),
                   title: ru ? "Общее" : "General", programs: part.programs, part: part, color: JourneyStyle.general)
    }
}

/// The balance on a thin track, as in the island's scale: a soft gradient
/// from the zero mark to the balance, and the number riding there in a pill.
struct JourneyBalanceBar: View {
    let value: Int
    let color: Color
    var empty = false
    private static let pill = CGSize(width: 38, height: 17)

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, middle = width / 2
            let x = width * CGFloat(min(100, max(-100, value)) + 100) / 200
            let pillX = min(width - Self.pill.width / 2, max(Self.pill.width / 2, x))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.08)).frame(height: 3)
                if value != 0 {
                    Capsule()
                        .fill(LinearGradient(colors: value > 0 ? [color.opacity(0.3), color] : [color, color.opacity(0.3)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, abs(x - middle)), height: 3)
                        .offset(x: min(x, middle))
                }
                Capsule().fill(.white.opacity(0.5)).frame(width: 1.5, height: 9).offset(x: middle - 0.75)
                Text(value > 0 ? "+\(value)" : value < 0 ? "−\(-value)" : "0")
                    .font(.system(size: 10, weight: .bold)).monospacedDigit()
                    .foregroundStyle(empty ? .white.opacity(0.7) : .black)
                    .frame(width: Self.pill.width, height: Self.pill.height)
                    .background(Capsule().fill(empty ? Color.white.opacity(0.1) : color))
                    .shadow(color: empty ? .clear : color.opacity(0.45), radius: 4)
                    .offset(x: pillX - Self.pill.width / 2)
            }
            .frame(height: Self.pill.height).frame(maxHeight: .infinity)
        }
        .frame(height: Self.pill.height)
    }
}

// MARK: - Итоги дня

struct DayReportCard: View {
    let stats: DayStats
    let close: () -> Void
    private var ru: Bool { L10n.shared.language == .ru }
    private let now = Date()

    var body: some View {
        let before = JourneyStats.on(now.addingTimeInterval(-86_400))
        let after = JourneyStats.on(now)
        let streak = DayJournal.shared.streak()
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ru ? "Итоги дня" : "The day").font(.system(size: 15, weight: .bold))
                Text(now.formatted(Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
                    .locale(Locale(identifier: ru ? "ru_RU" : "en_US"))))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                if streak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.system(size: 10)).foregroundStyle(JourneyStyle.tasks)
                        Text(ru ? "\(streak) дн." : "\(streak) d").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(.white.opacity(0.08)))
                    .help(ru ? "Дней подряд с практикой" : "Days in a row with a practice")
                }
                JourneyClose(ru: ru, action: close)
            }
            HStack(spacing: 18) {
                ZStack {
                    JourneyRing(share: stats.taskShare, color: JourneyStyle.tasks, size: 118, line: 11)
                    JourneyRing(share: stats.practiceShare, color: JourneyStyle.practices, size: 92, line: 11)
                    JourneyRing(share: stats.waterShare, color: JourneyStyle.water, size: 66, line: 11)
                    VStack(spacing: -2) {
                        Text("\(Int((stats.share * 100).rounded()))").font(.system(size: 17, weight: .medium)).monospacedDigit()
                        Text("%").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                    }
                }
                VStack(spacing: 11) {
                    legend(JourneyStyle.tasks, ru ? "Фокус" : "Focus",
                           stats.tasksPlanned > 0 ? "\(stats.tasksDone) / \(stats.tasksPlanned)" : "—",
                           stats.timed > 0 ? (ru ? "\(stats.onTime) вовремя" : "\(stats.onTime) on time") : "")
                    legend(JourneyStyle.practices, ru ? "Практики" : "Practices",
                           stats.practices > 0 ? "\(stats.practicesDone) / \(stats.practices)" : "—",
                           stats.gained > 0 ? (ru ? "+\(stats.gained) баллов" : "+\(stats.gained) points") : "")
                    legend(JourneyStyle.water, ru ? "Вода" : "Water",
                           "\(EdgeDockWaterView.litres(stats.water, ru).replacingOccurrences(of: ru ? " л" : " L", with: "")) / \(EdgeDockWaterView.litres(stats.waterGoal, ru))", "")
                }
            }
            potential(before: before, after: after)
            week
            missed
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .modifier(JourneyCardGlass())
    }

    private func legend(_ color: Color, _ title: String, _ value: String, _ sub: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8).shadow(color: color.opacity(0.6), radius: 3)
            Text(title).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value).font(.system(size: 13, weight: .medium)).monospacedDigit().lineLimit(1)
                if !sub.isEmpty { Text(sub).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45)) }
            }
        }
    }

    private func potential(before: JourneyStats, after: JourneyStats) -> some View {
        let gained = after.points - before.points
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(ru ? "Потенциал" : "Potential").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("\(JourneyStyle.percent(before.share, ru)) → \(JourneyStyle.percent(after.share, ru))%")
                    .font(.system(size: 12, weight: .medium)).monospacedDigit()
                if gained != 0 {
                    Text(gained > 0 ? "+\(gained)" : "\(gained)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(gained > 0 ? JourneyStyle.practices : Color(red: 1, green: 0.42, blue: 0.42))
                }
            }
            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { index in
                    let color = JourneyStyle.color(index)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(color.opacity(0.16))
                            Capsule().fill(color).frame(width: geometry.size.width * after.parts[index].share)
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.05)))
        .help(ru ? "Полоса — центры 1–7, насколько каждый проработан" : "The bar: centres 1–7, how far each is worked through")
    }

    /// This week, Monday to Sunday: each day's own three rings.
    private var week: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).locale(Locale(identifier: ru ? "ru_RU" : "en_US"))
        return HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let shares = DayJournal.shared.shares(on: day)
                let today = calendar.isDate(day, inSameDayAs: now)
                let perfect = shares.map { $0.tasks >= 1 && $0.practices >= 1 && $0.water >= 1 } ?? false
                VStack(spacing: 5) {
                    ZStack {
                        JourneyRing(share: shares?.tasks ?? 0, color: JourneyStyle.tasks, size: 32, line: 3.2, glow: false)
                        JourneyRing(share: shares?.practices ?? 0, color: JourneyStyle.practices, size: 23, line: 3.2, glow: false)
                        JourneyRing(share: shares?.water ?? 0, color: JourneyStyle.water, size: 14, line: 3.2, glow: false)
                        if perfect { Image(systemName: "star.fill").font(.system(size: 6)).foregroundStyle(.yellow) }
                    }
                    .opacity(day > now && !today ? 0.45 : 1)
                    Text(day.formatted(format).lowercased().replacingOccurrences(of: ".", with: ""))
                        .font(.system(size: 10, weight: today ? .bold : .medium))
                        .foregroundStyle(today ? Color.black : .white.opacity(day > now ? 0.3 : 0.6))
                        .frame(width: 26, height: 16)
                        .background(Capsule().fill(today ? Color.white : .clear))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder private var missed: some View {
        if stats.missed.isEmpty {
            if stats.tasksPlanned > 0 {
                Text(ru ? "Всё запланированное сделано" : "Everything planned is done")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(JourneyStyle.practices)
            }
        } else {
            HStack(spacing: 6) {
                Text(ru ? "Не сделано:" : "Not done:").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                Text(stats.missed.joined(separator: ", ")).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7)).lineLimit(1).truncationMode(.tail)
                    .help(stats.missed.joined(separator: "\n"))
                Spacer(minLength: 0)
            }
        }
    }
}
