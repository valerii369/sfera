// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import SwiftUI

// MARK: - Model

/// A task: daily ones untick themselves each new day; the others stay until
/// they are done. With minutes, ▶ counts them down in the island.
struct DayTask: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var minutes: Int?
    var daily = false
    /// When it was last ticked off; a daily task counts as done only today.
    var doneAt: Date?
    var created = Date()
    /// The task it belongs to, when it is a subtask.
    var parentID: UUID?
    /// Its subtasks folded away.
    var collapsed: Bool?
    /// A subtask's share of its task's work, 1–10; 5 when never set.
    var weight: Int?
    /// The self-work program it is the daily practice of.
    var programID: UUID?
    /// A breathing practice its countdown paces; none, a plain timer.
    var breath: TaskBreath?
    /// Which part of life it belongs to; never set, general (a breathing
    /// practice, state).
    var area: TaskArea?
    /// The words of the idea it came from.
    var note: String?
    /// Its time in the day, kept as an event in the «Я» calendar.
    var schedule: TaskSchedule?
    /// Not urgent: it waits below the near ones. Never set, near.
    var later: Bool?
    /// Videos, documents, pages it needs, opened from the mark after its title.
    var links: [TaskLink]?
    /// The «Полка» project it is a step of.
    var shelfID: UUID?
    /// The block of that project it belongs to; none, outside any block.
    var blockID: UUID?

    var effectiveWeight: Int { min(10, max(1, weight ?? 5)) }
    var effectiveArea: TaskArea { area ?? (breath != nil ? .state : .general) }

    func isDone(on day: Date = Date()) -> Bool {
        guard let doneAt else { return false }
        return daily ? Calendar.current.isDate(doneAt, inSameDayAs: day) : true
    }
}

// MARK: - Choices

extension View {
    /// One choice among a few. The chosen one is light glass with a light
    /// rim: the orange fill belongs to the main action alone.
    func choice<S: InsettableShape>(_ on: Bool, in shape: S) -> some View {
        background(shape.fill(Color.white.opacity(on ? 0.14 : 0.06)))
            .overlay(shape.strokeBorder(Color.white.opacity(on ? 0.2 : 0), lineWidth: 1))
    }
    func choice(_ on: Bool) -> some View { choice(on, in: Capsule()) }
}

// MARK: - Areas

/// The parts tasks are sorted into: general, state (body, breathing,
/// exercise) and money. Self-work practices make their own part.
enum TaskArea: String, Codable, CaseIterable, Identifiable {
    case general, state, money
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .general: return ru ? "Общие" : "General"
        case .state: return ru ? "Состояние" : "State"
        case .money: return ru ? "Деньги / проекты" : "Money / projects"
        }
    }
    var symbol: String {
        switch self {
        case .general: return "circle.grid.2x2"
        case .state: return "figure.mind.and.body"
        case .money: return "banknote"
        }
    }
}

/// What the tasks page shows: everything, one part, or self-work.
enum TaskFilter: String, CaseIterable, Identifiable {
    case all, general, state, money, selfWork
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .all: return ru ? "Все" : "All"
        case .general: return TaskArea.general.title(ru)
        case .state: return TaskArea.state.title(ru)
        case .money: return TaskArea.money.title(ru)
        case .selfWork: return ru ? "С собой" : "Self"
        }
    }
    var area: TaskArea? { TaskArea(rawValue: rawValue) }
    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .selfWork: return "circle.lefthalf.filled"
        default: return area?.symbol ?? "circle"
        }
    }

    func shows(_ task: DayTask) -> Bool {
        switch self {
        case .all: return true
        case .selfWork: return task.programID != nil
        default: return task.programID == nil && task.effectiveArea == area
        }
    }
}

/// Which tasks by time: today's, the near ones, the ones that can wait, or
/// all of them. It sits beside the part filter and works with it.
enum TaskWhen: String, CaseIterable, Identifiable {
    case today, near, later, all
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .today: return ru ? "Сегодня" : "Today"
        case .near: return ru ? "Ближайшие" : "Near"
        case .later: return ru ? "Несрочные" : "Can wait"
        case .all: return ru ? "Все" : "All"
        }
    }
    var symbol: String {
        switch self {
        case .today: return "sun.max"
        case .near: return "flame"
        case .later: return "tray"
        case .all: return "list.bullet"
        }
    }
}

// MARK: - Breathing

/// How a task's countdown runs: a plain timer, or a paced practice whose
/// phases the island shows in a ring below the timer.
enum TaskKind: String, Codable, CaseIterable, Identifiable {
    case timer, pomodoro, triangle, interval
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .timer: return ru ? "Таймер" : "Timer"
        case .pomodoro: return ru ? "Помодоро" : "Pomodoro"
        case .triangle: return ru ? "Треугольник" : "Triangle"
        case .interval: return ru ? "С перерывом" : "With breaks"
        }
    }
    var symbol: String {
        switch self {
        case .timer: return "timer"
        case .pomodoro: return "hourglass"
        case .triangle: return "triangle"
        case .interval: return "arrow.triangle.2.circlepath"
        }
    }
    func help(_ ru: Bool) -> String {
        switch self {
        case .timer: return ru ? "Просто обратный отсчёт" : "A plain countdown"
        case .pomodoro: return ru ? "Фокус и перерыв подходами, как Помодоро в острове" : "Focus and breaks in rounds, as the island's Pomodoro"
        case .triangle: return ru ? "Дыхание треугольником: вдох, задержка, выдох по секундам" : "Triangle breathing: in, hold, out, in seconds"
        case .interval: return ru ? "Практика и перерыв по кругу: дыхание, отжимания, что угодно" : "Practice and rest, round and round: breathing, push-ups, anything"
        }
    }
}

/// How the island draws a paced task's round.
enum TaskRingStyle: String, CaseIterable, Identifiable {
    /// One ring, parted into the phases, filling once a round.
    case single
    /// A ring for each phase, one inside the other, each filling in its phase.
    case nested
    /// One ring a phase: it fills in a full turn, then the next phase's takes its place.
    case sequence
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .single: return ru ? "Один круг" : "One ring"
        case .nested: return ru ? "Круг в круге" : "Rings inside rings"
        case .sequence: return ru ? "По очереди" : "One after another"
        }
    }
    /// One word, for the island's readout.
    func short(_ ru: Bool) -> String {
        switch self {
        case .single: return ru ? "Круг" : "Ring"
        case .nested: return ru ? "Кольца" : "Rings"
        case .sequence: return ru ? "Фазы" : "Phases"
        }
    }
    var symbol: String {
        switch self {
        case .single: return "circle.dashed"
        case .nested: return "circle.circle"
        case .sequence: return "arrow.clockwise.circle"
        }
    }
}

/// Where a round stands: the phase's word, its seconds left, its place in
/// the round and how far it has gone, how far the round has gone, and where
/// each phase starts in it (0–1).
struct TaskBreathMoment {
    let word: String
    let left: Int
    let index: Int
    let phase: Double
    let round: Double
    let starts: [Double]
    var count: Int { starts.count }
}

/// A paced practice: triangle breathing (in, hold, out) or practice with
/// breaks (practice, then rest), in seconds, repeated until the task's
/// minutes run out.
struct TaskBreath: Codable, Equatable {
    var kind: TaskKind
    var inhale = 4
    var hold = 4
    var exhale = 4
    var work = 120
    var rest = 30
    /// Pomodoro: focus and break in minutes, and how many focuses.
    var focus = 25
    var pause = 5
    var rounds = 4
    /// Triangle and practice with breaks: how many rounds; set, the whole
    /// time is theirs, not the minutes'.
    var cycles: Int?

    init(kind: TaskKind) { self.kind = kind }

    /// One round, in seconds: in, hold and out, or practice and rest.
    var roundSeconds: Int {
        switch kind {
        case .triangle: return inhale + hold + exhale
        case .interval: return work + rest
        case .timer, .pomodoro: return 0
        }
    }
    /// The whole practice when set by rounds; nil, by minutes.
    var cycleSeconds: Int? {
        guard let cycles, cycles > 0, roundSeconds > 0, kind == .triangle || kind == .interval else { return nil }
        return cycles * roundSeconds
    }

    /// The most rounds that fit the timer's three hours, and never past 50.
    var maxCycles: Int {
        guard roundSeconds > 0 else { return 50 }
        return max(1, min(50, Int(NotchTimerSupport.timerLimit) / roundSeconds))
    }

    /// Every value a phase steps through, by wheel or by ±: seconds one by
    /// one while short, then coarser. The hold reaches three minutes.
    static let breathLadder = Array(1...20) + [25, 30, 40, 45, 50, 60]
    static let holdLadder = Array(0...20) + [25, 30, 35, 40, 45, 50, 55, 60, 75, 90, 105, 120, 135, 150, 165, 180]
    static let workLadder = [15, 30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 270, 300, 360, 420, 480, 540, 600,
                             900, 1200, 1500, 1800]
    static let restLadder = [5, 10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90, 120, 150, 180, 240, 300, 420, 600]

    /// `value` moved `steps` places along `ladder`, from the nearest place.
    static func step(_ value: Int, by steps: Int, in ladder: [Int]) -> Int {
        guard !ladder.isEmpty, steps != 0 else { return value }
        let index: Int
        if let exact = ladder.firstIndex(of: value) {
            index = exact + steps
        } else {
            // Between two places: one step up is the next above, down the one below.
            let above = ladder.firstIndex { $0 > value } ?? ladder.count
            index = steps > 0 ? above + steps - 1 : above + steps
        }
        return ladder[min(ladder.count - 1, max(0, index))]
    }

    /// Seconds as said: "16 с" while short, "1:30" from a minute on.
    static func seconds(_ value: Int, _ ru: Bool) -> String {
        value >= 60 ? clock(value) : (ru ? "\(value) с" : "\(value) s")
    }

    // Saved before Pomodoro: its fields may be missing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(TaskKind.self, forKey: .kind)
        inhale = try c.decodeIfPresent(Int.self, forKey: .inhale) ?? 4
        hold = try c.decodeIfPresent(Int.self, forKey: .hold) ?? 4
        exhale = try c.decodeIfPresent(Int.self, forKey: .exhale) ?? 4
        work = try c.decodeIfPresent(Int.self, forKey: .work) ?? 120
        rest = try c.decodeIfPresent(Int.self, forKey: .rest) ?? 30
        focus = try c.decodeIfPresent(Int.self, forKey: .focus) ?? 25
        pause = try c.decodeIfPresent(Int.self, forKey: .pause) ?? 5
        rounds = try c.decodeIfPresent(Int.self, forKey: .rounds) ?? 4
        cycles = try c.decodeIfPresent(Int.self, forKey: .cycles)
    }

    /// The phases of one round, those with time: word, seconds and colour.
    func phases(_ ru: Bool) -> [(word: String, seconds: Int, color: Color)] {
        let all: [(String, Int, Color)]
        switch kind {
        case .timer, .pomodoro: return []
        case .triangle:
            all = [(ru ? "Вдох" : "In", inhale, Self.orange), (ru ? "Задержка" : "Hold", hold, Self.aqua),
                   (ru ? "Выдох" : "Out", exhale, Self.violet)]
        case .interval:
            all = [(ru ? "Практика" : "Practice", work, Self.orange), (ru ? "Перерыв" : "Rest", rest, Self.aqua)]
        }
        return all.filter { $0.1 > 0 }.map { (word: $0.0, seconds: $0.1, color: $0.2) }
    }
    static let orange = Color.orange
    static let aqua = Color(red: 0.25, green: 0.86, blue: 0.92)
    static let violet = Color(red: 0.70, green: 0.52, blue: 1.0)

    func moment(elapsed: TimeInterval, _ ru: Bool) -> TaskBreathMoment? {
        let list = phases(ru)
        let total = list.reduce(0) { $0 + $1.seconds }
        guard total > 0 else { return nil }
        let t = max(0, elapsed).truncatingRemainder(dividingBy: Double(total))
        var start = 0.0, starts: [Double] = [], index = 0, left = 0, phase = 0.0
        for (i, item) in list.enumerated() {
            starts.append(start / Double(total))
            let end = start + Double(item.seconds)
            if t >= start, t < end {
                index = i
                left = Int((end - t).rounded(.up))
                phase = (t - start) / Double(item.seconds)
            }
            start = end
        }
        return TaskBreathMoment(word: list[index].word, left: max(1, left), index: index, phase: phase,
                                round: t / Double(total), starts: starts)
    }

    /// Short, for the task's second line: "3-12-6" or "2:00 / 0:30".
    var summary: String {
        switch kind {
        case .timer: return ""
        case .pomodoro: return "\(focus)/\(pause) × \(rounds)"
        case .triangle: return "\(inhale)-\(hold)-\(exhale)" + (cycleSeconds != nil ? " × \(cycles!)" : "")
        case .interval: return "\(Self.clock(work)) / \(Self.clock(rest))" + (cycleSeconds != nil ? " × \(cycles!)" : "")
        }
    }
    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
}

/// A paced task's round in the island, in the window below the large
/// timer: one ring parted into the phases, a ring for each phase one inside
/// the other, or one ring a phase in turn. Each phase has its colour;
/// inside, the phase and its seconds left.
struct TaskBreathRing: View {
    let side: CGFloat
    /// In the open island: orange and white, the clock as large as the timer's.
    var island = false
    @AppStorage(DefaultsKey.tasksRingSize) private var sizeRaw = "standard"
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.tasksRingStyle) private var styleRaw = TaskRingStyle.single.rawValue

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !timer.session.isRunning)) { _ in
            if let breath = timer.breath, let m = timer.breathMoment(l10n.language == .ru) {
                ring(m, colors: island ? breath.phases(l10n.language == .ru).map { _ in Color.orange }
                                       : breath.phases(l10n.language == .ru).map(\.color))
            }
        }
        .frame(width: side, height: side)
    }

    private func ring(_ m: TaskBreathMoment, colors: [Color]) -> some View {
        let style = TaskRingStyle(rawValue: styleRaw) ?? .single
        let line = island ? (style == .nested ? 7 : 9) : (side * (style == .nested ? 0.055 : 0.065)).rounded()
        let color = colors[min(m.index, colors.count - 1)]
        let rings = style == .nested ? CGFloat(m.count) : 1
        let spacing = (line * 0.6).rounded()
        let inner = side - (rings * line + (rings - 1) * spacing) * 2
        return ZStack {
            Group {
                switch style {
                case .single: single(m, colors: colors, line: line)
                case .nested: nested(m, colors: colors, line: line, spacing: spacing)
                case .sequence: arc(m.phase, color: color, line: line)
                }
            }
            // From the top, as a clock's hand; the text stays upright.
            .rotationEffect(.degrees(-90))
            .animation(.easeInOut(duration: 0.35), value: m.index)
            let large = island || sizeRaw != "small"
            let digits = island ? (m.left >= 60 ? 0.26 : 0.31) : large ? (m.left >= 60 ? 0.25 : 0.33) : (m.left >= 60 ? 0.2 : 0.27)
            VStack(spacing: large ? -3 : 0) {
                Text(m.word)
                    .font(.system(size: (side * (large ? 0.1 : 0.12)).rounded(), weight: .semibold))
                    .foregroundStyle(island ? .white : color)
                Text(m.left >= 60 ? TaskBreath.clock(m.left) : "\(m.left)")
                    .font(.system(size: (side * digits).rounded(), weight: island ? .thin : large ? .regular : .medium)).monospacedDigit()
                    .foregroundStyle(island ? .orange : .white)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.easeOut(duration: 0.25), value: m.left)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: max(10, inner * 0.8))
        }
    }

    /// A phase's ring: its colour faint all round, bright as far as it has gone.
    private func arc(_ fill: Double, color: Color, line: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: line)
            // Nothing yet, nothing drawn: a round cap alone showed as a dot.
            if fill > 0.002 {
                Circle().trim(from: 0, to: fill)
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
        }
        .padding(line / 2)
    }

    private func single(_ m: TaskBreathMoment, colors: [Color], line: CGFloat) -> some View {
        let gap = m.count > 1 ? Double(line / side) * 0.9 : 0
        let ends = Array(m.starts.dropFirst()) + [1]
        return ZStack {
            ForEach(Array(m.starts.enumerated()), id: \.offset) { i, start in
                let from = start + gap / 2, to = max(start + gap / 2, ends[i] - gap / 2)
                let c = colors[min(i, colors.count - 1)]
                Circle().trim(from: from, to: to)
                    .stroke(c.opacity(0.2), style: StrokeStyle(lineWidth: line, lineCap: .round))
                if m.round > from {
                    Circle().trim(from: from, to: min(to, m.round))
                        .stroke(c, style: StrokeStyle(lineWidth: line, lineCap: .round))
                }
            }
        }
        .padding(line / 2)
    }

    private func nested(_ m: TaskBreathMoment, colors: [Color], line: CGFloat, spacing: CGFloat) -> some View {
        ZStack {
            ForEach(0..<m.count, id: \.self) { i in
                arc(i < m.index ? 1 : i == m.index ? m.phase : 0, color: colors[min(i, colors.count - 1)], line: line)
                    .padding(CGFloat(i) * (line + spacing))
            }
        }
    }
}

// MARK: - Store

/// Every task, kept in Application Support as JSON.
final class TaskStore: ObservableObject {
    static let shared = TaskStore()

    @Published private(set) var tasks: [DayTask] = []
    /// The task open in the panel's editor, if one is: outside changes to it
    /// (the Jarvis bridge) wait, since saving the editor writes over them.
    var editingID: UUID?
    /// Moves on at midnight, so the daily ticks clear on screen.
    @Published private(set) var today = Date()
    private var started = false
    private var dayObserver: Any?

    static let minuteChoices = [5, 10, 15, 20, 30, 45, 60]

    private let file = RecordFile<[DayTask]>("tasks.json")

    func start() {
        guard !started else { return }
        started = true
        if let saved = file.open(now: { [unowned self] in tasks }, busy: { [unowned self] in editingID != nil },
                                 replace: { [unowned self] in replace(with: $0) }) { tasks = saved }
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil,
                                                             queue: .main) { [weak self] _ in self?.today = Date() }
    }

    /// The tasks from outside: a countdown of one that is gone stops.
    private func replace(with new: [DayTask]) {
        tasks = new
        if let running = NotchTimerService.shared.task?.id, !new.contains(where: { $0.id == running }) { NotchTimerService.shared.cancel() }
        TaskCalendar.shared.sync()
    }

    private func save() {
        guard started else { return }
        file.save()
        TaskCalendar.shared.sync()
    }

    var daily: [DayTask] { ordered(tasks.filter { $0.daily && $0.parentID == nil && $0.programID == nil }) }
    /// The practices of self-work programs, each day.
    var selfWork: [DayTask] { ordered(tasks.filter { $0.programID != nil && $0.parentID == nil }) }
    var oneOff: [DayTask] { ordered(tasks.filter { !$0.daily && $0.parentID == nil }) }
    /// One-off tasks being worked on, and the ones that can wait.
    var near: [DayTask] { oneOff.filter { $0.later != true } }
    var later: [DayTask] { oneOff.filter { $0.later == true } }

    /// On today: every daily task, and the ones the «Я» calendar has today.
    func isToday(_ task: DayTask) -> Bool {
        task.parentID == nil && (task.daily || task.schedule?.comes(on: today) == true)
    }
    /// Today's tasks: those without a time first, then by their time.
    var todayTasks: [DayTask] {
        let list = ordered(tasks.filter(isToday))
        return list.filter { $0.schedule == nil } + list.filter { $0.schedule != nil }.sorted { $0.schedule!.time < $1.schedule!.time }
    }

    /// How far today has got: each task an equal part, a task with subtasks
    /// by their weights; its minutes, and those still to do.
    func summary(of list: [DayTask]) -> (done: Int, total: Int, share: Double, minutes: Int, left: Int) {
        var done = 0, share = 0.0, minutes = 0, left = 0
        for task in list {
            if hasChildren(task.id) {
                let p = progress(task.id)
                share += p.share
                if p.total > 0, p.done == p.total { done += 1 }
                minutes += p.minutes
                left += children(of: task.id).filter { !$0.isDone(on: today) }.compactMap(\.minutes).reduce(0, +)
            } else {
                let isDone = task.isDone(on: today)
                if isDone { done += 1; share += 1 }
                minutes += task.minutes ?? 0
                if !isDone { left += task.minutes ?? 0 }
            }
        }
        return (done, list.count, list.isEmpty ? 0 : share / Double(list.count), minutes, left)
    }

    func setLater(_ id: UUID, _ later: Bool) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].later = later ? true : nil
        save()
    }

    func children(of id: UUID) -> [DayTask] {
        tasks.filter { $0.parentID == id }.sorted { $0.created < $1.created }
    }
    func hasChildren(_ id: UUID) -> Bool { tasks.contains { $0.parentID == id } }

    /// What counts at the top: the subtasks, and the tasks without any.
    private var leaves: [DayTask] { tasks.filter { !hasChildren($0.id) } }

    /// A task with subtasks: how many are done, of how many, the share done
    /// by their weights, and their minutes.
    func progress(_ id: UUID) -> (done: Int, total: Int, share: Double, minutes: Int) {
        let list = children(of: id)
        let all = list.reduce(0) { $0 + $1.effectiveWeight }
        let done = list.filter { $0.isDone(on: today) }
        let share = all > 0 ? Double(done.reduce(0) { $0 + $1.effectiveWeight }) / Double(all) : 0
        return (done.count, list.count, share, list.compactMap(\.minutes).reduce(0, +))
    }

    /// A subtask's part of its task, by weight.
    func share(of task: DayTask) -> Double {
        guard let parent = task.parentID else { return 0 }
        let all = children(of: parent).reduce(0) { $0 + $1.effectiveWeight }
        return all > 0 ? Double(task.effectiveWeight) / Double(all) : 0
    }

    /// Open ones first in the order they were added; done ones below.
    private func ordered(_ list: [DayTask]) -> [DayTask] {
        let open = list.filter { !$0.isDone(on: today) }.sorted { $0.created < $1.created }
        let done = list.filter { $0.isDone(on: today) }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
        return open + done
    }

    /// A new task, or a subtask under `parent`, which repeats as its task does.
    @discardableResult
    func add(title: String, minutes: Int?, daily: Bool, parent: UUID? = nil, weight: Int? = nil,
             breath: TaskBreath? = nil, area: TaskArea? = nil, later: Bool = false) -> UUID {
        var task = DayTask(title: title, minutes: minutes, daily: daily, parentID: parent,
                           weight: parent == nil ? nil : weight, breath: breath)
        task.area = parent == nil ? area : nil
        task.later = parent == nil && !daily && later ? true : nil
        if let parent, let index = tasks.firstIndex(where: { $0.id == parent }) {
            task.daily = tasks[index].daily
            tasks[index].collapsed = false
        }
        tasks.append(task)
        if let parent { syncParent(parent) }
        save()
        return task.id
    }

    /// Done and all, as the top counts them, of the tasks a part shows.
    func counts(_ shows: (DayTask) -> Bool) -> (done: Int, total: Int) {
        let list = leaves.filter { leaf in
            if let parent = leaf.parentID, let root = tasks.first(where: { $0.id == parent }) { return shows(root) }
            return shows(leaf)
        }
        return (list.filter { $0.isDone(on: today) }.count, list.count)
    }

    func update(_ id: UUID, title: String, minutes: Int?, daily: Bool, weight: Int? = nil, breath: TaskBreath? = nil,
                area: TaskArea? = nil, later: Bool? = nil) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].title = title
        if tasks[index].parentID == nil, let area { tasks[index].area = area }
        tasks[index].minutes = minutes
        tasks[index].breath = breath
        if tasks[index].parentID != nil, let weight { tasks[index].weight = weight }
        if tasks[index].parentID == nil {
            tasks[index].daily = daily
            if let later { tasks[index].later = !daily && later ? true : nil }
            // Its subtasks repeat as it does.
            for child in tasks.indices where tasks[child].parentID == id { tasks[child].daily = daily }
        }
        save()
    }

    func delete(_ id: UUID) {
        Records.shared.together {
            let gone = Set([id] + tasks.filter { $0.parentID == id }.map(\.id))
            if tasks.contains(where: { $0.id == id && $0.programID != nil }) { SelfStore.shared.taskDeleted(id) }
            if let running = NotchTimerService.shared.task?.id, gone.contains(running) { NotchTimerService.shared.cancel() }
            let parent = tasks.first { $0.id == id }?.parentID
            tasks.removeAll { gone.contains($0.id) }
            if let parent { syncParent(parent) }
            save()
        }
    }

    func toggleCollapsed(_ id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].collapsed = !(tasks[index].collapsed ?? false)
        save()
    }

    func toggle(_ id: UUID) {
        Records.shared.together {
            guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            let done = tasks[index].isDone(on: today)
            tasks[index].doneAt = done ? nil : Date()
            // Ticked off by hand, its countdown is no longer needed.
            if !done, NotchTimerService.shared.task?.id == id { NotchTimerService.shared.cancel() }
            if let parent = tasks[index].parentID { syncParent(parent) }
            save()
            if tasks[index].programID != nil { SelfStore.shared.taskChanged(id, done: !done) }
        }
    }

    /// A statistics reset: ticks taken off, the tasks themselves kept. Self-work
    /// practices and their actions belong to self-work's own reset.
    func resetTicks(selfWork: Bool) {
        let practices = Set(tasks.filter { $0.programID != nil }.map(\.id))
        for i in tasks.indices {
            let ofSelf = tasks[i].programID != nil || tasks[i].parentID.map(practices.contains) == true
            if ofSelf == selfWork { tasks[i].doneAt = nil }
        }
        save()
    }

    /// The island's countdown for it has run out.
    func finished(_ id: UUID) {
        Records.shared.together {
            guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            // A task with subtasks is done by them, not by its countdown.
            guard !hasChildren(id) else { return }
            tasks[index].doneAt = Date()
            if let parent = tasks[index].parentID { syncParent(parent) }
            save()
            if tasks[index].programID != nil { SelfStore.shared.taskChanged(id, done: true) }
        }
    }

    /// A self-work program's practice, each day, without minutes until set.
    func addSelfWork(title: String, program: UUID) -> UUID {
        let task = DayTask(title: title, minutes: nil, daily: true, programID: program)
        tasks.append(task)
        save()
        return task.id
    }

    /// Any change to one task, saved.
    func amend(_ id: UUID, _ change: (inout DayTask) -> Void) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        change(&tasks[index])
        save()
    }

    /// A step or an action to another place: the same record, so its words,
    /// links, minutes, weight, tick and running countdown go with it.
    func move(_ id: UUID, to place: StepPlace) {
        guard let index = tasks.firstIndex(where: { $0.id == id }), tasks[index].programID == nil else { return }
        let old = tasks[index].parentID
        var task = tasks[index]
        let done = task.isDone(on: today)
        switch place {
        case .inside(let target):
            // Two levels only, and never into a self-work practice: its actions score.
            guard target != id, target != old, !hasChildren(id),
                  let t = tasks.firstIndex(where: { $0.id == target }),
                  tasks[t].parentID == nil, tasks[t].programID == nil else { return }
            task.parentID = target
            task.daily = tasks[t].daily
            // A step's own: its part, its place in the list, its time, its project.
            task.area = nil
            task.later = nil
            task.schedule = nil
            task.shelfID = nil
            task.blockID = nil
            task.collapsed = nil
            // Unfolded, to show where it went.
            tasks[t].collapsed = false
        case .own, .project:
            if let old, let root = tasks.first(where: { $0.id == old }) {
                // It stays in the part of the list it was seen in.
                task.parentID = nil
                task.area = root.programID == nil ? root.effectiveArea : nil
                task.later = root.daily ? nil : root.later
            }
            if case .project(let shelf, let block) = place {
                task.shelfID = shelf
                task.blockID = block
            } else {
                task.shelfID = nil
                task.blockID = nil
            }
        }
        // A daily tick from another day is no tick for a step done once.
        if !done { task.doneAt = nil }
        tasks[index] = task
        if let old { syncParent(old) }
        if case .inside(let target) = place { syncParent(target) }
        save()
    }

    /// A whole block's steps to another project, with it.
    func moveSteps(ofBlock block: UUID, from shelf: UUID, to other: UUID) {
        for i in tasks.indices where tasks[i].shelfID == shelf && tasks[i].blockID == block { tasks[i].shelfID = other }
        save()
    }

    func renameSelfWork(_ id: UUID, title: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].title = title
        save()
    }

    /// Ticked in the self-work window: the task follows, without echoing back.
    func setSelfWorkDone(_ id: UUID, _ done: Bool) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        guard tasks[index].isDone(on: today) != done else { return }
        tasks[index].doneAt = done ? Date() : nil
        save()
    }

    /// A task is done once every subtask is, and open again when one is not.
    private func syncParent(_ id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        let list = children(of: id)
        // A self-work practice: all its actions done, the day counts (+2);
        // some, it holds (0); none, it goes down (−2).
        if tasks[index].programID != nil {
            let done = list.filter { $0.isDone(on: today) }.count, total = list.count
            DispatchQueue.main.async { SelfStore.shared.actionsChanged(id, done: done, total: total) }
        }
        guard !list.isEmpty else { return }
        let was = tasks[index].isDone(on: today)
        let allDone = list.allSatisfy { $0.isDone(on: today) }
        if allDone, !was { tasks[index].doneAt = Date() }
        if !allDone { tasks[index].doneAt = nil }
    }

    /// A task to show when the tasks page opens next: its part, it unfolded,
    /// and a new subtask begun when it has none.
    @Published var focusRequest: UUID?
    func focus(_ id: UUID) {
        if let index = tasks.firstIndex(where: { $0.id == id }) { tasks[index].collapsed = false }
        focusRequest = id
    }

    /// A self-work practice's actions today: done, of how many.
    func actions(of id: UUID?) -> (done: Int, total: Int) {
        guard let id else { return (0, 0) }
        let list = children(of: id)
        return (list.filter { $0.isDone(on: today) }.count, list.count)
    }

    /// ▶ on a task: its countdown in the island, or pause and resume when it
    /// already runs there. False when the island's timer is turned off.
    @discardableResult
    func play(_ task: DayTask) -> Bool {
        let timer = NotchTimerService.shared
        if timer.task?.id == task.id, timer.session.hasSession, !timer.session.completed {
            timer.pauseOrResume()
            return true
        }
        if let breath = task.breath, breath.kind == .pomodoro {
            return timer.startTask(id: task.id, title: task.title, minutes: breath.focus, breath: breath)
        }
        if let breath = task.breath, let seconds = breath.cycleSeconds {
            return timer.startTask(id: task.id, title: task.title, seconds: seconds, breath: breath)
        }
        guard let minutes = task.minutes else { return false }
        return timer.startTask(id: task.id, title: task.title, minutes: minutes, breath: task.breath)
    }
}

// MARK: - Side panel page

/// The tasks in the side panel: every day, then the ones until done; a tick,
/// the minutes, ▶ for the island's countdown, + for a new one.
struct EdgeDockTasksView: View {
    var preview = false
    @ObservedObject private var store = TaskStore.shared
    /// The self-work centre filter, shared with the two columns.
    @ObservedObject private var selfModel = SelfWorkService.shared.model
    private func centerOf(_ task: DayTask) -> Int? {
        task.programID.flatMap { SelfStore.shared.program($0)?.center }
    }
    @ObservedObject private var timer = NotchTimerService.shared
    @State private var editing: UUID?
    /// The task whose description is open under it.
    @State private var noteOpen: UUID?
    @State private var noteDraft = ""
    @State private var noteHover: UUID?
    @FocusState private var noteFocused: Bool
    @State private var adding = false
    @State private var draftTitle = ""
    @State private var draftMinutes: Int?
    @State private var draftDaily = false
    /// The task a new subtask goes under, while it is being typed.
    @State private var draftParent: UUID?
    @State private var draftWeight = 5
    @State private var draftBreath = TaskBreath(kind: .timer)
    @State private var draftArea = TaskArea.general
    /// The task whose «Я» card is open under it, and the card's choices.
    @State private var calendarFor: UUID?
    /// The task a link is being added to, its field open under it.
    @State private var linkFor: UUID?
    @State private var calendarDraft = TaskSchedule()
    @AppStorage(DefaultsKey.tasksFilter) private var filterRaw = TaskFilter.all.rawValue
    @AppStorage(DefaultsKey.tasksWhen) private var whenRaw = TaskWhen.all.rawValue
    @AppStorage(DefaultsKey.tasksLaterFolded) private var laterFolded = false
    private var when: TaskWhen { TaskWhen(rawValue: whenRaw) ?? .all }
    @State private var draftLater = false
    /// Tasks, or the ideas that come before them.
    @AppStorage(DefaultsKey.tasksTab) private var tab = "tasks"
    private var showsIdeas: Bool { tab == "ideas" }
    @ObservedObject private var ideas = IdeaStore.shared
    private var filter: TaskFilter { TaskFilter(rawValue: filterRaw) ?? .all }
    @State private var timerOff = false
    /// A + beside a task's … adds a subtask in one click, instead of through the menu.
    @AppStorage(DefaultsKey.tasksSubtaskButton) private var subtaskButton = false
    @AppStorage(DefaultsKey.tasksRingStyle) private var ringStyle = TaskRingStyle.single.rawValue
    @AppStorage(DefaultsKey.tasksRingSize) private var ringSize = "standard"
    private var ru: Bool { L10n.shared.language == .ru }

    /// Every row, task or subtask, with or without a second line, one height.
    static let rowHeight: CGFloat = 48
    /// The title row and the timer note above the list, and the list itself,
    /// as measured: the page is as tall as both, up to the chosen limit.
    @State private var headHeight: CGFloat = 28
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(showsIdeas ? (ru ? "Идеи" : "Ideas") : (ru ? "Фокус" : "Focus"))
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                TasksTabSwitch(ideas: Binding(get: { showsIdeas }, set: { tab = $0 ? "ideas" : "tasks" }), ru: ru)
            }
            .frame(height: 28)
            if showsIdeas {
                HStack(spacing: 8) {
                    if ideas.openID == nil {
                        Text(ideas.summary(ru)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                    } else {
                        Button { ideas.close() } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left").font(.system(size: 10.5, weight: .semibold))
                                Text(ru ? "Все идеи" : "All ideas").font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(.white.opacity(0.7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    StickerIcon(symbol: "plus", help: ru ? "Новая идея" : "New idea", size: 28) { ideas.create() }
                }
                .frame(height: 28)
            } else {
                HStack(spacing: 8) {
                    partMenu
                    if filter == .selfWork {
                        // Back to the two self-work columns.
                        StickerIcon(symbol: "circle.lefthalf.filled",
                                    help: ru ? "Открыть «Отпускаю» и «Выбираю»" : "Open the two self-work columns",
                                    size: 26) { EdgeDockService.shared.openSelfWork() }
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        // The same centre filter as in the two columns.
                        SelfCenterFilterButton(model: selfModel, ru: ru)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    }
                    Spacer()
                    let count = store.counts { filter.shows($0) && (filter != .selfWork || selfModel.passes(centerOf($0))) }
                    if count.total > 0 {
                        Text(ru ? "\(count.done) из \(count.total)" : "\(count.done) of \(count.total)")
                            .font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                    }
                    StickerIcon(symbol: "plus", help: ru ? "Новый шаг" : "New step", size: 28) { startDraft(nil) }
                    settingsButton
                    whenMenu
                }
                .frame(height: 28)
            }
            if timerOff {
                Text(ru ? "Включите «Таймер» в настройках Dynamic Island, чтобы шаги шли в острове."
                        : "Turn on the Timer in the Dynamic Island settings to count steps down in the island.")
                    .font(.system(size: 10.5)).foregroundStyle(.orange.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            }
            .background(GeometryReader { g in Color.clear.preference(key: TasksHeadHeightKey.self, value: g.size.height) })
            ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if showsIdeas {
                        IdeasContent(ru: ru) { taskID, area in
                            // Sent: show it among the tasks of its part.
                            filterRaw = area.rawValue
                            tab = "tasks"
                            _ = taskID
                        }
                    } else {
                    if adding, draftParent == nil { editor }
                    let daily = store.daily.filter(shows)
                    let near = store.near.filter(shows)
                    let later = store.later.filter(shows)
                    let selfWork = store.selfWork.filter(shows)
                    let today = when == .today ? store.todayTasks.filter(shows) : []
                    switch when {
                    case .today:
                        if !today.isEmpty {
                            todaySection(today)
                            ForEach(today) { task in item(task) }
                        }
                    case .near:
                        if !near.isEmpty {
                            section(ru ? "БЛИЖАЙШИЕ" : "NEAR", note: ru ? "в работе" : "being done")
                            ForEach(near) { task in item(task) }
                        }
                    case .later:
                        if !later.isEmpty {
                            section(ru ? "НЕСРОЧНЫЕ" : "CAN WAIT", note: ru ? "подождут" : "they can wait")
                            ForEach(later) { task in item(task) }
                        }
                    case .all:
                        if !daily.isEmpty {
                            section(ru ? "КАЖДЫЙ ДЕНЬ" : "EVERY DAY", note: ru ? "обновятся завтра" : "reset tomorrow")
                            ForEach(daily) { task in item(task) }
                        }
                        if !near.isEmpty {
                            section(ru ? "БЛИЖАЙШИЕ" : "NEAR", note: ru ? "в работе" : "being done")
                            ForEach(near) { task in item(task) }
                        }
                        if !later.isEmpty {
                            laterSection(later.count)
                            if !laterFolded {
                                // Quieter: they can wait.
                                ForEach(later) { task in item(task).opacity(0.6) }
                            }
                        }
                        if !selfWork.isEmpty {
                            section(ru ? "РАБОТА С СОБОЙ" : "SELF-WORK", note: ru ? "все +2 · часть 0 · ни одного −2" : "all +2 · some 0 · none −2")
                            ForEach(selfWork) { task in item(task) }
                        }
                    }
                    let shownNone = when == .all ? (daily.isEmpty && near.isEmpty && later.isEmpty && selfWork.isEmpty)
                                                 : tasks(when).isEmpty
                    if !store.tasks.isEmpty, shownNone, !adding {
                        Text(when == .today ? (ru ? "На сегодня шагов нет: здесь шаги каждого дня и со временем в «Я» на сегодня"
                                                  : "Nothing today: daily steps and those with a time in «Я» today show here")
                             : when == .near ? (ru ? "Ближайших шагов нет. Нажмите +" : "No near steps. Press +")
                             : when == .later ? (ru ? "Несрочных шагов нет. Пометить шаг — в его «…»" : "Nothing can wait. Mark a step in its …")
                             : filter == .selfWork
                             ? (ru ? "Практики появятся из «Работы с собой»" : "Practices come from Self-work")
                             : (ru ? "В этом разделе шагов нет. Нажмите +" : "No steps here. Press +"))
                            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                            .frame(maxWidth: .infinity).padding(.top, 20)
                    }
                    if store.tasks.isEmpty, !adding {
                        Text(ru ? "Шагов пока нет. Нажмите +" : "No steps yet. Press +")
                            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                            .frame(maxWidth: .infinity).padding(.top, 30)
                    }
                    }
                }
                .background(GeometryReader { g in Color.clear.preference(key: TasksListHeightKey.self, value: g.size.height) })
            }
            .scrollIndicators(.hidden)
            // An editor opened low in the list scrolls into view whole.
            .onChange(of: "\(adding)|\(editing?.uuidString ?? "")|\(draftParent?.uuidString ?? "")") { _, _ in
                store.editingID = editing
                guard adding || editing != nil else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    withAnimation(.easeInOut(duration: 0.25)) { scroller.scrollTo(Self.editorID, anchor: .bottom) }
                }
            }
            }
        }
        .padding(.horizontal, 4)
        .onAppear(perform: takeFocus)
        // A page closed mid-edit leaves no step held from the bridge.
        .onDisappear { if !preview { store.editingID = nil } }
        .onChange(of: store.focusRequest) { _, _ in takeFocus() }
        .onAppear {
            // `--open-task-note`: the first described task's words open, to look at them.
            if CommandLine.arguments.contains("--open-task-note"), noteOpen == nil,
               let task = store.tasks.first(where: { !($0.note ?? "").isEmpty }) {
                noteDraft = task.note ?? ""
                noteOpen = task.id
            }
            // `--open-task-calendar`: the first task's «Я» card opens, to look at it.
            if CommandLine.arguments.contains("--open-task-calendar"), calendarFor == nil,
               let task = (store.oneOff + store.daily).first {
                toggleCalendar(task)
            }
        }
        .onPreferenceChange(TasksHeadHeightKey.self) { headHeight = $0; reportHeight() }
        .onPreferenceChange(TasksListHeightKey.self) { listHeight = $0; reportHeight() }
    }

    /// The side panel grows or shrinks the page to what it holds.
    private func reportHeight() {
        guard !preview, listHeight > 0 else { return }
        EdgeDockService.shared.tasksContentChanged((headHeight + 8 + listHeight + 2).rounded(.up))
    }

    private static let editorID = "task-editor"

    @ViewBuilder
    private func item(_ task: DayTask) -> some View {
        if editing == task.id {
            editor
        } else if store.hasChildren(task.id) || draftParent == task.id {
            group(task)
        } else {
            row(task)
        }
    }

    /// A small mark beside a title that has a description: the pointer on
    /// it shows the words in a pop-up, a click opens them to change.
    @ViewBuilder private func noteMark(_ task: DayTask) -> some View {
        if let note = task.note, !note.isEmpty {
            Button { toggleNote(task) } label: {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(noteOpen == task.id || noteHover == task.id ? 0.9 : 0.45))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside { noteHover = task.id } else if noteHover == task.id { noteHover = nil }
            }
            .popover(isPresented: Binding(get: { noteHover == task.id && noteOpen != task.id },
                                          set: { if !$0, noteHover == task.id { noteHover = nil } }),
                     arrowEdge: .bottom) {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 260, alignment: .leading)
                    .padding(12)
            }
        }
    }

    /// The links after a title: their kind or how many, opened from there.
    /// A project's step wears its shelf's capsule: a click opens the shelf.
    @ViewBuilder private func shelfMark(_ task: DayTask) -> some View {
        // Only while «Полка» is among the panel's buttons: a page not there closes again.
        if task.parentID == nil, let id = task.shelfID, let shelf = ProjectShelfStore.shared.shelf(id),
           EdgeDockItem.chosen().contains(.projects) {
            ProjectShelfCapsule(shelf: shelf)
        }
    }

    @ViewBuilder private func linkMark(_ task: DayTask) -> some View {
        if let links = task.links, !links.isEmpty {
            TaskLinkMark(links: links, ru: ru) { link in store.removeLink(task.id, link.id) }
                .fixedSize()
        }
    }

    private func linkField(_ task: DayTask) -> some View {
        TaskLinkField(ru: ru) { url, title in
            store.addLink(task.id, url: url, title: title)
            withAnimation(.easeInOut(duration: 0.18)) { linkFor = nil }
        } cancel: {
            withAnimation(.easeInOut(duration: 0.18)) { linkFor = nil }
        }
    }

    private func toggleNote(_ task: DayTask) {
        noteHover = nil
        withAnimation(.easeInOut(duration: 0.18)) {
            if noteOpen == task.id { noteOpen = nil } else {
                noteDraft = task.note ?? ""
                noteOpen = task.id
                DispatchQueue.main.async { noteFocused = true }
            }
        }
    }

    /// The description inside the task's own card, under its title and
    /// progress; saved as it is typed.
    private func inlineNote(_ task: DayTask) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(ru ? "ОПИСАНИЕ" : "DESCRIPTION")
                    .font(.system(size: 9.5, weight: .bold)).tracking(0.6)
                    .foregroundStyle(.white.opacity(0.4))
                Spacer()
                Button(ru ? "Готово" : "Done") { withAnimation(.easeInOut(duration: 0.18)) { noteOpen = nil } }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            TextField(ru ? "Пара слов: что это и зачем" : "A few words: what and why", text: $noteDraft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1...10)
                .focused($noteFocused)
                .padding(8)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onChange(of: noteDraft) { _, new in
                    let text = new.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.amend(task.id) { $0.note = text.isEmpty ? nil : new }
                }
        }
        .padding(.leading, 28)
        .padding(.trailing, 4)
        .padding(.bottom, 10)
        .transition(.opacity)
    }

    /// A task with its subtasks hanging below it as a branch.
    private func group(_ task: DayTask) -> some View {
        let children = store.children(of: task.id)
        let open = !(task.collapsed ?? false) || draftParent == task.id
        return VStack(alignment: .leading, spacing: 0) {
            parentRow(task)
            if open {
                ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
                    HStack(spacing: 0) {
                        TaskBranch(last: index == children.count - 1 && draftParent != task.id)
                            .stroke(TaskBranch.color, style: TaskBranch.style)
                            .frame(width: 26)
                        Group {
                            if editing == child.id { editor } else { row(child, sub: true) }
                        }
                        // The gap under the task as between subtasks (3 + 3).
                        .padding(.top, index == 0 ? 6 : 3)
                        .padding(.bottom, 3)
                    }
                    .padding(.leading, 10)
                }
                if draftParent == task.id {
                    HStack(spacing: 0) {
                        TaskBranch(last: true)
                            .stroke(TaskBranch.color, style: TaskBranch.style)
                            .frame(width: 26)
                        editor
                            .padding(.top, children.isEmpty ? 6 : 3)
                            .padding(.bottom, 3)
                    }
                    .padding(.leading, 10)
                } else {
                    Button { startDraft(nil, parent: task.id) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                            Text(ru ? "Действие" : "Action").font(.system(size: 11))
                        }
                        .foregroundStyle(.white.opacity(0.45))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 44)
                    .padding(.top, 3)
                    .padding(.bottom, 2)
                }
            }
        }
    }

    private func parentRow(_ task: DayTask) -> some View {
        let p = store.progress(task.id)
        let share = p.share
        let done = p.total > 0 && p.done == p.total
        let open = !(task.collapsed ?? false)
        return VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
                Circle().trim(from: 0, to: share)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.orange)
                }
            }
            .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let c = SelfCenter.of(centerOf(task)) {
                        Circle().fill(c.color).frame(width: 7, height: 7)
                            .shadow(color: c.color.opacity(0.7), radius: 3)
                            .help("\(c.rawValue) · \(c.title(ru))")
                    }
                    Text(task.title)
                        .font(.system(size: 13, weight: .semibold))
                        .strikethrough(done)
                        .foregroundStyle(.white.opacity(done ? 0.5 : 1))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(task.title)
                    noteMark(task)
                    linkMark(task)
                    shelfMark(task)
                }
                HStack(spacing: 5) {
                    if let schedule = task.schedule {
                        Image(systemName: "calendar").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.orange)
                        Text(schedule.clock).monospacedDigit().foregroundStyle(.orange)
                        Text("·")
                    }
                    Text(ru ? "\(p.done) из \(p.total)" : "\(p.done) of \(p.total)").monospacedDigit()
                    Text("·")
                    Text("\(Int((share * 100).rounded()))%").monospacedDigit().foregroundStyle(.orange)
                    if p.minutes > 0 {
                        Text("·")
                        Text(ru ? "\(p.minutes) мин" : "\(p.minutes) min").monospacedDigit()
                    }
                    if task.daily {
                        Image(systemName: "repeat").font(.system(size: 9, weight: .semibold))
                    }
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: Self.controlGap) {
                NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: { menu(task) }) {
                    rowGlyph("ellipsis")
                }
                .padding(.horizontal, Self.glyphTrim)
                Button { withAnimation(.easeInOut(duration: 0.2)) { store.toggleCollapsed(task.id) } } label: {
                    rowGlyph("chevron.down", size: 10, rotation: open ? 0 : -90)
                }
                .buttonStyle(.plain)
                .help(open ? (ru ? "Свернуть" : "Collapse") : (ru ? "Развернуть" : "Expand"))
                .padding(.horizontal, Self.glyphTrim)
            }
            .padding(.trailing, Self.controlEnd)
        }
        .frame(minHeight: Self.rowHeight)
        if noteOpen == task.id { inlineNote(task) }
        if linkFor == task.id { linkField(task) }
        if calendarFor == task.id { calendarCard(task) }
        }
        .padding(.horizontal, 10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
    }

    /// The page's own settings: how subtasks are added.
    private var settingsButton: some View {
        let items = [
            NotchMenuItem(title: ru ? "Действия — кнопкой + у шага" : "Actions: a + beside each step",
                          checked: subtaskButton, symbol: "plus.circle") { subtaskButton = true },
            NotchMenuItem(title: ru ? "Действия — через меню «…»" : "Actions: through the … menu",
                          checked: !subtaskButton, symbol: "ellipsis.circle") { subtaskButton = false },
            .separator,
        ] + TaskRingStyle.allCases.map { style in
            NotchMenuItem(title: (ru ? "Кольцо в острове — " : "Ring in the island: ") + style.title(ru).lowercased(),
                          checked: ringStyle == style.rawValue, symbol: style.symbol) { ringStyle = style.rawValue }
        } + [
            .separator,
            NotchMenuItem(title: ru ? "Круг в капсуле — стандартный" : "Ring in the capsule: standard",
                          checked: ringSize != "small", symbol: "circle") { ringSize = "standard" },
            NotchMenuItem(title: ru ? "Круг в капсуле — маленький" : "Ring in the capsule: small",
                          checked: ringSize == "small", symbol: "smallcircle.filled.circle") { ringSize = "small" },
        ]
        // The recorder's gear: the same quiet grey glyph, size and hover.
        // A round glass button, like the + beside it.
        return NotchMenuButton(title: ru ? "Настройки фокуса" : "Focus settings", items: items, cornerRadius: 14) {
            Image(systemName: "gearshape")
                .font(.system(size: 28 * 0.43, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white.opacity(0.08)))
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .fixedSize()
        .help(ru ? "Настройки фокуса" : "Focus settings")
    }

    /// Whether a task shows under the part filter (and self-work's centre).
    private func shows(_ task: DayTask) -> Bool {
        filter.shows(task) && (task.programID == nil || selfModel.passes(centerOf(task)))
    }

    /// The top tasks one time choice shows.
    private func tasks(_ choice: TaskWhen) -> [DayTask] {
        switch choice {
        case .today: return store.todayTasks.filter(shows)
        case .near: return store.near.filter(shows)
        case .later: return store.later.filter(shows)
        case .all: return (store.daily + store.oneOff + store.selfWork).filter(shows)
        }
    }

    /// Today, near, can wait, all: a round button with the chosen one's icon;
    /// the names come up in its menu. Lit when it narrows the list.
    private var whenMenu: some View {
        let items: [NotchMenuItem] = TaskWhen.allCases.flatMap { choice -> [NotchMenuItem] in
            let item = NotchMenuItem(title: "\(choice.title(ru))  ·  \(tasks(choice).count)",
                                     checked: when == choice, symbol: choice.symbol) {
                withAnimation(.easeOut(duration: 0.18)) { whenRaw = choice.rawValue }
            }
            return choice == .all ? [.separator, item] : [item]
        }
        let narrowed = when != .all
        return NotchMenuButton(title: ru ? "Когда" : "When", items: items, cornerRadius: 14) {
            Image(systemName: when.symbol)
                .font(.system(size: 28 * 0.43, weight: .semibold))
                .foregroundStyle(.white.opacity(narrowed ? 1 : 0.8))
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white.opacity(narrowed ? 0.16 : 0.08)))
                .overlay(Circle().strokeBorder(.white.opacity(narrowed ? 0.24 : 0.14), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .fixedSize()
        .help(when.title(ru))
    }

    private static func span(_ minutes: Int, _ ru: Bool) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return ru ? "\(m) мин" : "\(m) min" }
        if m == 0 { return ru ? "\(h) ч" : "\(h) h" }
        return ru ? "\(h) ч \(m) мин" : "\(h) h \(m) min"
    }

    /// TODAY, how many are done, their time and what is left, the share done.
    private func todaySection(_ list: [DayTask]) -> some View {
        let sum = store.summary(of: list)
        var note = ru ? "\(sum.done) из \(sum.total)" : "\(sum.done) of \(sum.total)"
        if sum.minutes > 0 { note += " · " + Self.span(sum.minutes, ru) }
        if sum.left > 0, sum.left < sum.minutes { note += (ru ? " · ост. " : " · left ") + Self.span(sum.left, ru) }
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(ru ? "СЕГОДНЯ" : "TODAY").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 4)
                Text(note).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.4)).lineLimit(1)
                Text("\(Int((sum.share * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(Color.orange).frame(width: max(0, g.size.width * sum.share))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    /// CAN WAIT: a click on it folds the section into its count.
    private func laterSection(_ count: Int) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.18)) { laterFolded.toggle() }
        } label: {
            HStack(spacing: 5) {
                Text(ru ? "НЕСРОЧНЫЕ" : "CAN WAIT").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text("\(count)").font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.4))
                Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white.opacity(0.45))
                    .rotationEffect(.degrees(laterFolded ? 0 : 90))
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(laterFolded ? (ru ? "Показать несрочные" : "Show them") : (ru ? "Свернуть несрочные" : "Fold them"))
    }

    private func section(_ title: String, note: String) -> some View {
        HStack {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(note).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    private func isRunning(_ task: DayTask) -> Bool {
        timer.task?.id == task.id && timer.session.hasSession && !timer.session.completed
    }

    private func row(_ task: DayTask, sub: Bool = false) -> some View {
        let done = task.isDone(on: store.today)
        let running = isRunning(task)
        return VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: sub ? 9 : 10) {
            Button { store.toggle(task.id) } label: {
                ZStack {
                    Circle().strokeBorder(done ? Color.orange : .white.opacity(0.35), lineWidth: 1.5)
                    if done {
                        Circle().fill(Color.orange)
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                    }
                }
                .frame(width: 18, height: 18)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(done ? (ru ? "Снять отметку" : "Untick") : (ru ? "Отметить выполненной" : "Mark done"))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    // A self-work task wears its choice's centre.
                    if !sub, let c = SelfCenter.of(centerOf(task)) {
                        Circle().fill(c.color).frame(width: 7, height: 7)
                            .shadow(color: c.color.opacity(0.7), radius: 3)
                            .help("\(c.rawValue) · \(c.title(ru))")
                    }
                    Text(task.title)
                        .font(.system(size: sub ? 12.5 : 13, weight: sub ? .medium : .semibold))
                        .strikethrough(done)
                        .foregroundStyle(.white.opacity(done ? 0.4 : 1))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(task.title)
                    noteMark(task)
                    linkMark(task)
                    shelfMark(task)
                }
                if task.minutes != nil || (task.daily && !sub) || sub || task.schedule != nil {
                    HStack(spacing: 5) {
                        let pomodoro = task.breath?.kind == .pomodoro
                        if let schedule = task.schedule, !sub {
                            Button { toggleCalendar(task) } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "calendar").font(.system(size: 8.5, weight: .semibold))
                                    Text(schedule.clock).monospacedDigit()
                                }
                                .foregroundStyle(.orange)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(ru ? "Время в календаре «Я» — изменить" : "Its time in the «Я» calendar: change it")
                            if task.minutes != nil || task.breath != nil || task.daily { Text("·") }
                        }
                        if let minutes = task.minutes, !pomodoro { Text(ru ? "\(minutes) мин" : "\(minutes) min").monospacedDigit() }
                        if let breath = task.breath, breath.kind != .timer {
                            if task.minutes != nil, !pomodoro { Text("·") }
                            Image(systemName: breath.kind.symbol).font(.system(size: 8.5, weight: .semibold))
                            Text(breath.summary).monospacedDigit()
                        }
                        if sub {
                            if task.minutes != nil { Text("·") }
                            Text("\(Int((store.share(of: task) * 100).rounded()))%").monospacedDigit()
                                .help(ru ? "Доля действия в шаге, по весу" : "Its part of the step, by weight")
                        }
                        if task.daily && !sub {
                            Image(systemName: "repeat").font(.system(size: 9, weight: .semibold))
                            Text(ru ? "каждый день" : "every day")
                        }
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(running ? .orange : .white.opacity(0.5))
                    .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: Self.controlGap) {
            if running {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(NotchTimerSupport.clockText(for: timer.session, at: timer.now))
                        .font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.orange)
                }
            }
            if task.minutes != nil, !done {
                Button {
                    timerOff = !store.play(task)
                } label: {
                    let paused = running && timer.session.isPaused
                    Image(systemName: running && !paused ? "pause.fill" : "play.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(running ? .black : .orange)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(running ? Color.orange : .white.opacity(0.08)))
                        .overlay(Circle().strokeBorder(.white.opacity(running ? 0 : 0.14), lineWidth: 0.75))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(running ? (ru ? "Пауза" : "Pause") : (ru ? "Запустить в острове" : "Start in the island"))
            }
            // The weight sits after play, so every subtask's meter lines up
            // in one column whether or not the row has a timer.
            if sub, !running {
                TaskWeightMeter(weight: task.effectiveWeight)
                    .help(ru ? "Вес действия: чем больше, тем сильнее оно двигает шаг" : "Weight: how much it moves the step")
            }
            NotchMenuButton(title: ru ? "Ещё" : "More", items: [], cornerRadius: 12, fresh: { menu(task) }) {
                rowGlyph("ellipsis")
            }
            .padding(.horizontal, Self.glyphTrim)
            // Its first subtask in one click; from then on the branch's own
            // "+ Subtask" row and its fold take over.
            if subtaskButton, !sub, task.parentID == nil {
                Button { startDraft(nil, parent: task.id) } label: { rowGlyph("plus") }
                    .buttonStyle(.plain)
                    .help(ru ? "Добавить действие" : "Add an action")
                    .padding(.horizontal, Self.glyphTrim)
            }
            }
            .padding(.trailing, Self.controlEnd)
        }
        .frame(minHeight: Self.rowHeight)
        if noteOpen == task.id { inlineNote(task) }
        if linkFor == task.id { linkField(task) }
        if !sub, calendarFor == task.id { calendarCard(task) }
        }
        .padding(.horizontal, sub ? 9 : 10)
        .background(.white.opacity(running ? 0.08 : sub ? 0.035 : 0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(running ? Color.orange.opacity(0.45) : .white.opacity(0.065), lineWidth: running ? 1 : 0.5))
    }

    /// The same visible gap between a row's controls (▶, …, +, the fold),
    /// whatever their shape: bare glyphs take only their own width in the
    /// row, their click area still a 26 pt square.
    static let controlGap: CGFloat = 12
    /// The last glyph keeps about the row's left inset from the edge.
    static let controlEnd: CGFloat = 2
    /// A 26 pt square laid out as 14 pt: the glyph's own width.
    private static let glyphTrim: CGFloat = -(26 - 14) / 2

    private func rowGlyph(_ symbol: String, size: CGFloat = 11, rotation: Double = 0) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(0.6))
            .rotationEffect(.degrees(rotation))
            .frame(width: 26, height: 26)
            // The whole square takes the click, not just the glyph.
            .contentShape(Rectangle())
    }

    private func menu(_ task: DayTask) -> [NotchMenuItem] {
        // Links first: a copied address in one click, or the field for one.
        var items: [NotchMenuItem] = []
        if let copied = TaskLink.onClipboard() {
            let host = TaskLink(url: copied.isFileURL ? copied.path : copied.absoluteString).host
            items.append(NotchMenuItem(title: ru ? "Вставить ссылку · \(host)" : "Paste the link · \(host)",
                                       symbol: "doc.on.clipboard") { store.addLink(task.id, url: copied) })
        }
        items.append(NotchMenuItem(title: ru ? "Добавить ссылку…" : "Add a link…", symbol: "link.badge.plus") {
            withAnimation(.easeInOut(duration: 0.18)) { linkFor = task.id }
        })
        items.append(.separator)
        items.append(NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { startDraft(task) })
        if task.parentID == nil {
            items.append(NotchMenuItem(title: ru ? "Добавить действие" : "Add an action", symbol: "arrow.turn.down.right") {
                startDraft(nil, parent: task.id)
            })
            items.append(NotchMenuItem(title: task.schedule == nil ? (ru ? "В календарь «Я»…" : "To the «Я» calendar…")
                                                                   : (ru ? "Время в календаре…" : "Its time in the calendar…"),
                                       symbol: "calendar.badge.plus") { toggleCalendar(task) })
            let has = !(task.note ?? "").isEmpty
            items.append(NotchMenuItem(title: noteOpen == task.id ? (ru ? "Скрыть описание" : "Hide description")
                                              : has ? (ru ? "Описание" : "Description") : (ru ? "Добавить описание" : "Add a description"),
                                       symbol: "text.alignleft") { toggleNote(task) })
        } else if !(task.note ?? "").isEmpty {
            // A step moved inside keeps its description.
            items.append(NotchMenuItem(title: noteOpen == task.id ? (ru ? "Скрыть описание" : "Hide description")
                                                                  : (ru ? "Описание" : "Description"),
                                       symbol: "text.alignleft") { toggleNote(task) })
        }
        let moves = StepMoves.items(for: task) {
            if noteOpen == task.id { noteOpen = nil }
            if linkFor == task.id { linkFor = nil }
            if calendarFor == task.id { calendarFor = nil }
        }
        if !moves.isEmpty { items += [.separator] + moves }
        if task.parentID == nil {
            if !task.daily, task.programID == nil {
                items.append(.separator)
                items.append(NotchMenuItem(title: ru ? "Ближайшая" : "Near", checked: task.later != true,
                                           symbol: TaskWhen.near.symbol) { store.setLater(task.id, false) })
                items.append(NotchMenuItem(title: ru ? "Несрочная" : "Can wait", checked: task.later == true,
                                           symbol: TaskWhen.later.symbol) { store.setLater(task.id, true) })
            }
        }
        return items + [
            .separator,
            NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { store.delete(task.id) },
        ]
    }

    /// Sent from self-work: its part and its task, a first action begun.
    private func takeFocus() {
        guard !preview, let id = store.focusRequest, let task = store.tasks.first(where: { $0.id == id }) else { return }
        store.focusRequest = nil
        tab = "tasks"
        filterRaw = task.programID != nil ? TaskFilter.selfWork.rawValue : task.effectiveArea.rawValue
        if !store.hasChildren(id) { startDraft(nil, parent: id) }
    }

    private func startDraft(_ task: DayTask?, parent: UUID? = nil) {
        draftTitle = task?.title ?? ""
        // A new task starts without minutes: most need none.
        draftMinutes = task?.minutes
        draftDaily = task?.daily ?? false
        // A new task waits when «Несрочные» is on show; near otherwise.
        draftLater = task.map { $0.later == true } ?? (when == .later)
        draftParent = parent
        draftWeight = task?.effectiveWeight ?? 5
        draftBreath = task?.breath ?? TaskBreath(kind: .timer)
        // A new task goes to the part on show; all shown, to general.
        draftArea = task?.effectiveArea ?? filter.area ?? .general
        editing = task?.id
        adding = task == nil
    }

    private func finishDraft(save: Bool) {
        let title = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if save, !title.isEmpty {
            let breath = draftBreath.kind == .timer ? nil : draftBreath
            if draftBreath.kind == .pomodoro { draftMinutes = draftBreath.focus }
            // By rounds: the minutes follow, rounded up, for the calendar and the list.
            if let seconds = draftBreath.cycleSeconds { draftMinutes = max(1, (seconds + 59) / 60) }
            let id: UUID
            if let editing {
                store.update(editing, title: title, minutes: draftMinutes, daily: draftDaily, weight: draftWeight,
                             breath: breath, area: draftArea, later: draftLater)
                id = editing
            } else {
                id = store.add(title: title, minutes: draftMinutes, daily: draftDaily, parent: draftParent, weight: draftWeight,
                               breath: breath, area: draftArea, later: draftLater)
            }
            _ = id
        }
        editing = nil
        adding = false
        draftParent = nil
    }

    private var editor: some View {
        editorBody.id(Self.editorID)
    }

    private var editorBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(draftParent == nil ? (ru ? "Что сделать" : "What to do") : (ru ? "Действие" : "Action"),
                      text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold))
                .padding(8)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .onSubmit { finishDraft(save: true) }
            if draftBreath.kind != .pomodoro, draftBreath.cycleSeconds == nil {
                HStack(spacing: 4) {
                    Text(ru ? "Минуты" : "Minutes").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    minuteChip(nil)
                    ForEach(TaskStore.minuteChoices, id: \.self) { minuteChip($0) }
                }
            }
            if draftParent != nil || isSubtask(editing) {
                HStack(spacing: 3) {
                    Text(ru ? "Вес" : "Weight").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    ForEach(1...10, id: \.self) { value in
                        let chosen = draftWeight == value
                        Button { draftWeight = value } label: {
                            Text("\(value)")
                                .font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                                .frame(width: 20, height: 20)
                                .choice(chosen, in: Circle())
                                .foregroundStyle(.white.opacity(chosen ? 1 : 0.75))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .help(ru ? "Вес: насколько действие большое по сравнению с остальными" : "Weight: how big it is next to the others")
            }
            HStack(spacing: 8) {
                if draftParent == nil, !isSubtask(editing) {
                    Toggle(isOn: $draftDaily) {
                        Text(ru ? "Повторять каждый день" : "Repeat every day").font(.system(size: 11.5))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(.orange)
                } else {
                    Text(ru ? "Тип" : "Kind").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 4)
                kindMenu
            }
            if draftBreath.kind != .timer { breathRow }
            if draftParent == nil, !isSubtask(editing), !isSelfWork(editing), !draftDaily {
                HStack(spacing: 4) {
                    Text(ru ? "Когда" : "When").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    ForEach([false, true], id: \.self) { waits in
                        let on = draftLater == waits
                        Button { draftLater = waits } label: {
                            HStack(spacing: 4) {
                                Image(systemName: (waits ? TaskWhen.later : .near).symbol).font(.system(size: 9.5, weight: .semibold))
                                Text(waits ? (ru ? "Несрочная" : "Can wait") : (ru ? "Ближайшая" : "Near"))
                                    .font(.system(size: 11, weight: on ? .semibold : .medium))
                            }
                            .foregroundStyle(.white.opacity(on ? 1 : 0.75))
                            .padding(.horizontal, 9).frame(height: 22)
                            .choice(on)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if draftParent == nil, !isSubtask(editing), !isSelfWork(editing) {
                HStack(spacing: 4) {
                    Text(ru ? "Раздел" : "Part").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    ForEach(TaskArea.allCases) { area in
                        let on = draftArea == area
                        Button { draftArea = area } label: {
                            Text(area.title(ru))
                                .font(.system(size: 11, weight: on ? .semibold : .medium))
                                .foregroundStyle(.white.opacity(on ? 1 : 0.75))
                                .padding(.horizontal, 9).frame(height: 22)
                                .choice(on)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack {
                Spacer()
                Button(ru ? "Отмена" : "Cancel") { finishDraft(save: false) }
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button(ru ? "Сохранить" : "Save") { finishDraft(save: true) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.14)))
            }
        }
        .padding(10)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.orange.opacity(0.4), lineWidth: 1))
    }

    private func isSelfWork(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return store.tasks.first { $0.id == id }?.programID != nil
    }

    /// All, general, state, money / projects, self-work: one capsule, a menu.
    private var partMenu: some View {
        let items = TaskFilter.allCases.map { item in
            NotchMenuItem(title: "\(item.title(ru))  ·  \(store.counts(item.shows).total)",
                          checked: filter == item, symbol: item.symbol) {
                withAnimation(.easeOut(duration: 0.18)) { filterRaw = item.rawValue }
            }
        }
        return NotchMenuButton(title: ru ? "Раздел" : "Part", items: items, cornerRadius: 13) {
            HStack(spacing: 5) {
                Image(systemName: filter.symbol).font(.system(size: 10.5, weight: .semibold))
                Text(filter.title(ru)).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold)).opacity(0.6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(.white.opacity(0.12)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
            .contentShape(Capsule())
        }
        .fixedSize()
        .help(ru ? "Какие шаги показать" : "Which steps to show")
    }

    /// Timer, triangle breathing or breathing with breaks.
    private var kindMenu: some View {
        let items = TaskKind.allCases.map { kind in
            NotchMenuItem(title: kind.title(ru), checked: draftBreath.kind == kind, symbol: kind.symbol) {
                draftBreath.kind = kind
                // A practice runs for some minutes: five, until chosen.
                if kind != .timer, draftMinutes == nil { draftMinutes = 5 }
            }
        }
        return NotchMenuButton(title: ru ? "Тип" : "Kind", items: items, cornerRadius: 11) {
            HStack(spacing: 5) {
                Image(systemName: draftBreath.kind.symbol).font(.system(size: 9.5, weight: .semibold))
                Text(draftBreath.kind.title(ru)).font(.system(size: 11, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold)).opacity(0.6)
            }
            .foregroundStyle(draftBreath.kind == .timer ? .white : .orange)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(.white.opacity(0.08)))
            .contentShape(Capsule())
        }
        .fixedSize()
        .help(draftBreath.kind.help(ru))
    }

    // MARK: Calendar card

    private func toggleCalendar(_ task: DayTask) {
        withAnimation(.easeOut(duration: 0.18)) {
            if calendarFor == task.id { calendarFor = nil; return }
            calendarDraft = task.schedule ?? TaskSchedule.fresh(daily: task.daily)
            calendarFor = task.id
        }
    }

    /// Time in one small capsule: ‹ five minutes earlier, the time (a click
    /// lists the hours), five minutes later ›.
    private func timeControl(_ schedule: TaskSchedule) -> some View {
        let hours = (5..<24).map { $0 } + (0..<5).map { $0 }
        let items = hours.map { hour in
            NotchMenuItem(title: String(format: "%02d:%02d", hour, schedule.time % 60), checked: schedule.time / 60 == hour) {
                calendarDraft.time = hour * 60 + calendarDraft.time % 60
            }
        }
        return HStack(spacing: 0) {
            capsuleStep("chevron.left") { calendarDraft.time = (calendarDraft.time + 24 * 60 - 5) % (24 * 60) }
            NotchMenuButton(title: ru ? "Час" : "Hour", items: items, cornerRadius: 10) {
                Text(schedule.clock).font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 22)
                    .contentShape(Rectangle())
            }
            .fixedSize()
            .help(ru ? "Выбрать час; стрелки — по 5 минут" : "Pick the hour; arrows move by 5 minutes")
            capsuleStep("chevron.right") { calendarDraft.time = (calendarDraft.time + 5) % (24 * 60) }
        }
        .frame(height: 22)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
    }

    /// The day of a one-time task: ‹ day before, «пт, 19 дек.», day after ›.
    private func dayControl(_ schedule: TaskSchedule) -> some View {
        let format = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
            .locale(Locale(identifier: ru ? "ru_RU" : "en_US"))
        return HStack(spacing: 0) {
            capsuleStep("chevron.left") {
                let earlier = Calendar.current.date(byAdding: .day, value: -1, to: calendarDraft.date) ?? calendarDraft.date
                // Never before today.
                if Calendar.current.startOfDay(for: earlier) >= Calendar.current.startOfDay(for: Date()) { calendarDraft.date = earlier }
            }
            Text(schedule.date.formatted(format)).font(.system(size: 11, weight: .semibold))
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 2)
            capsuleStep("chevron.right") {
                calendarDraft.date = Calendar.current.date(byAdding: .day, value: 1, to: calendarDraft.date) ?? calendarDraft.date
            }
        }
        .frame(height: 22)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
    }

    private func capsuleStep(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 20, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// «Задача → «Я»» under the task: time, how often, the reminder. Saved,
    /// the task becomes an event in the «Я» calendar, on the iPhone too.
    private func calendarCard(_ task: DayTask) -> some View {
        let schedule = calendarDraft
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "calendar.badge.plus").font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
                Text(ru ? "В календарь «Я»" : "To the «Я» calendar").font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 4)
            }
            HStack(spacing: 6) {
                Text(ru ? "Время" : "Time").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 4)
                Text(range(schedule, task)).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.4))
                timeControl(schedule)
            }
            HStack(spacing: 4) {
                Text(ru ? "Повтор" : "Repeat").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize()
                Spacer(minLength: 4)
                ForEach(TaskRepeat.allCases) { item in
                    calendarChip(item.title(ru), on: schedule.repeats == item) {
                        calendarDraft.repeats = item
                        if item == .days, calendarDraft.days.isEmpty { calendarDraft.days = [2, 3, 4, 5, 6] }
                    }
                }
            }
            if schedule.repeats == .days {
                HStack(spacing: 4) {
                    Spacer(minLength: 4)
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                        let on = schedule.days.contains(day)
                        Button {
                            if on { calendarDraft.days.removeAll { $0 == day } } else { calendarDraft.days.append(day) }
                        } label: {
                            Text(Self.dayName(day, ru)).font(.system(size: 10, weight: .semibold))
                                .frame(width: 27, height: 22)
                                .choice(on)
                                .foregroundStyle(.white.opacity(on ? 1 : 0.7))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if schedule.repeats == .once {
                HStack(spacing: 4) {
                    Text(ru ? "День" : "Day").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Spacer(minLength: 4)
                    let today = Date(), tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                    calendarChip(ru ? "Сегодня" : "Today", on: Calendar.current.isDate(schedule.date, inSameDayAs: today)) {
                        calendarDraft.date = today
                    }
                    calendarChip(ru ? "Завтра" : "Tomorrow", on: Calendar.current.isDate(schedule.date, inSameDayAs: tomorrow)) {
                        calendarDraft.date = tomorrow
                    }
                    dayControl(schedule)
                }
            }
            HStack(spacing: 4) {
                Text(ru ? "Напомнить" : "Remind").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize()
                Spacer(minLength: 4)
                ForEach(Array(TaskSchedule.alertChoices.enumerated()), id: \.offset) { _, choice in
                    calendarChip(alertTitle(choice), on: schedule.alert == choice) { calendarDraft.alert = choice }
                }
            }
            if EKAccess.calendarMissing {
                Text(ru ? "Нужен доступ к календарю: Системные настройки → Конфиденциальность → Календари."
                        : "Calendar access is needed: System Settings → Privacy → Calendars.")
                    .font(.system(size: 10.5)).foregroundStyle(.orange.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if task.schedule != nil {
                    Button(ru ? "Убрать из календаря" : "Remove") {
                        store.amend(task.id) { $0.schedule = nil }
                        withAnimation(.easeOut(duration: 0.18)) { calendarFor = nil }
                    }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer(minLength: 4)
                Button(ru ? "Отмена" : "Cancel") { withAnimation(.easeOut(duration: 0.18)) { calendarFor = nil } }
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button {
                    let chosen = calendarDraft
                    store.amend(task.id) { $0.schedule = chosen }
                    withAnimation(.easeOut(duration: 0.18)) { calendarFor = nil }
                } label: {
                    Text(task.schedule == nil ? (ru ? "В календарь" : "Add") : (ru ? "Сохранить" : "Save"))
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 12).frame(height: 24)
                        .background(Capsule().fill(Color.orange))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(schedule.repeats == .days && schedule.days.isEmpty)
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.orange.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.orange.opacity(0.3), lineWidth: 0.8))
        .padding(.bottom, 9)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func calendarChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10.5, weight: on ? .semibold : .medium)).lineLimit(1).fixedSize()
                .foregroundStyle(.white.opacity(on ? 1 : 0.75))
                .padding(.horizontal, 8).frame(height: 22)
                .choice(on)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func range(_ schedule: TaskSchedule, _ task: DayTask) -> String {
        let end = (schedule.time + task.blockMinutes) % (24 * 60)
        return schedule.clock + "–" + String(format: "%02d:%02d", end / 60, end % 60)
    }

    private func alertTitle(_ choice: Int?) -> String {
        switch choice {
        case nil: return ru ? "Нет" : "None"
        case 0: return ru ? "В начале" : "At start"
        case let minutes?: return ru ? "За \(minutes)" : "\(minutes) min"
        }
    }

    static func dayName(_ weekday: Int, _ ru: Bool) -> String {
        let names = ru ? ["Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"] : ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
        return names[(weekday - 1) % 7]
    }

    /// The practice's seconds: in, hold and out, or breathe and rest.
    private var breathRow: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top, spacing: 8) {
            if draftBreath.kind == .triangle {
                breathStepper(ru ? "Вдох" : "In", value: $draftBreath.inhale, range: 1...60, step: 1, ladder: TaskBreath.breathLadder)
                breathStepper(ru ? "Задержка" : "Hold", value: $draftBreath.hold, range: 0...180, step: 1, ladder: TaskBreath.holdLadder)
                breathStepper(ru ? "Выдох" : "Out", value: $draftBreath.exhale, range: 1...60, step: 1, ladder: TaskBreath.breathLadder)
            } else if draftBreath.kind == .pomodoro {
                breathStepper(ru ? "Фокус" : "Focus", value: $draftBreath.focus, range: 5...120, step: 5, unit: ru ? "мин" : "min")
                breathStepper(ru ? "Перерыв" : "Break", value: $draftBreath.pause, range: 1...30, step: 1, unit: ru ? "мин" : "min")
                breathStepper(ru ? "Подходы" : "Rounds", value: $draftBreath.rounds, range: 1...12, step: 1, unit: "×", before: true)
            } else {
                breathStepper(ru ? "Практика" : "Practice", value: $draftBreath.work, range: 15...1800, step: 15, clock: true,
                              ladder: TaskBreath.workLadder)
                breathStepper(ru ? "Перерыв" : "Rest", value: $draftBreath.rest, range: 5...600, step: 5, clock: true,
                              ladder: TaskBreath.restLadder)
            }
        }
        if draftBreath.kind == .triangle || draftBreath.kind == .interval { cyclesRow }
        }
    }

    /// Rounds instead of minutes: chosen, the whole time is worked out.
    private var cyclesRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            breathStepper(ru ? "Циклы" : "Rounds", value: cyclesBinding, range: 0...draftBreath.maxCycles, step: 1,
                          unit: "×", before: true, zero: ru ? "по минутам" : "by minutes")
                .frame(width: 132)
            Spacer(minLength: 4)
            if let seconds = draftBreath.cycleSeconds {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(ru ? "Всего" : "In all").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                    Text(TaskBreath.clock(seconds)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.orange).frame(height: 24)
                }
            }
        }
    }

    private var cyclesBinding: Binding<Int> {
        Binding(get: { draftBreath.cycles ?? 0 },
                set: { draftBreath.cycles = $0 > 0 ? min($0, draftBreath.maxCycles) : nil })
    }

    private func breathStepper(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int,
                               clock: Bool = false, unit: String? = nil, before: Bool = false,
                               zero: String? = nil, ladder: [Int]? = nil) -> some View {
        // ± and the wheel go along the ladder when there is one: a second at
        // a time while short, coarser from there.
        let move: (Int) -> Void = { steps in
            if let ladder {
                value.wrappedValue = TaskBreath.step(value.wrappedValue, by: steps, in: ladder)
            } else {
                value.wrappedValue = min(range.upperBound, max(range.lowerBound, value.wrappedValue + steps * step))
            }
        }
        return breathStepperBody(label, value: value, range: range, clock: clock, unit: unit, before: before,
                                 zero: zero, move: move)
    }

    private func breathStepperBody(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, clock: Bool,
                                   unit: String?, before: Bool, zero: String?, move: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            HStack(spacing: 0) {
                stepButton("minus", enabled: value.wrappedValue > range.lowerBound) { move(-1) }
                Text(zero != nil && value.wrappedValue == 0 ? zero!
                     : clock ? TaskBreath.clock(value.wrappedValue)
                     : unit.map { before ? "\($0) \(value.wrappedValue)" : "\(value.wrappedValue) \($0)" }
                     ?? TaskBreath.seconds(value.wrappedValue, ru))
                    .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                stepButton("plus", enabled: value.wrappedValue < range.upperBound) { move(1) }
            }
            .frame(height: 24)
            .background(Capsule().fill(.white.opacity(0.08)))
            .scrollSteps(move)
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.white.opacity(enabled ? 0.75 : 0.25))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func isSubtask(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return store.tasks.first { $0.id == id }?.parentID != nil
    }

    private func minuteChip(_ value: Int?) -> some View {
        let chosen = draftMinutes == value
        return Button { draftMinutes = value } label: {
            Text(value.map(String.init) ?? "–")
                .font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                .frame(width: 24, height: 20)
                .choice(chosen)
                .foregroundStyle(.white.opacity(chosen ? 1 : 0.75))
        }
        .buttonStyle(.plain)
        .help(value == nil ? (ru ? "Без времени" : "No time") : (ru ? "\(value!) мин" : "\(value!) min"))
    }
}

private struct TasksHeadHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
private struct TasksListHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The line from a task's ring down its subtasks, turning into each one
/// with a soft corner; the last one ends the line at its corner. One path
/// per row in a solid colour, so where the rows meet the line stays even.
struct TaskBranch: Shape {
    let last: Bool
    static let color = Color(white: 0.36)
    static let style = StrokeStyle(lineWidth: 1.25, lineCap: .butt, lineJoin: .round)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x: CGFloat = 9
        let mid = rect.midY
        let radius: CGFloat = 7
        path.move(to: CGPoint(x: x, y: rect.minY))
        path.addLine(to: CGPoint(x: x, y: mid - radius))
        path.addQuadCurve(to: CGPoint(x: x + radius, y: mid), control: CGPoint(x: x, y: mid))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: mid))
        if !last {
            path.move(to: CGPoint(x: x, y: mid - radius))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        return path
    }
}

/// A subtask's weight: ten short marks filled up to it, nothing more.
struct TaskWeightMeter: View {
    let weight: Int

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 1.5) {
                ForEach(1...10, id: \.self) { mark in
                    Capsule()
                        .fill(mark <= weight ? Color.orange.opacity(0.35 + 0.065 * Double(mark)) : .white.opacity(0.12))
                        .frame(width: 2, height: 9)
                }
            }
        }
        .frame(height: 20)
    }
}
