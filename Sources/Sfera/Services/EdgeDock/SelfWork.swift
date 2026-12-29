// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import SwiftUI
import Charts

// MARK: - Model

/// A program that holds one back ("fear of being seen"), and once turned to
/// the plus, what one is instead ("I show myself freely"). From then on each
/// day with its practice moves it 2 up the scale from −100 to +100, each day
/// without it 2 back down.
struct SelfProgram: Codable, Identifiable, Equatable {
    var id = UUID()
    var negative: String
    var positive: String?
    var created = Date()
    /// When it was turned to the plus: its scale starts at −100 that day.
    var plusSince: Date?
    /// The days its practice was done, "yyyy-MM-dd" in local time.
    var doneDays: [String] = []
    /// The days some of its actions were done, not all: the scale holds.
    var partialDays: [String]?
    /// Its daily task in Tasks → Self-work, when it has one.
    var taskID: UUID?
    /// A resistance noticed from a choice: the choice it stands against.
    var choiceID: UUID?
    /// The centre it belongs to, 1–7; none, general.
    var center: Int?
    /// Its level with the level tabs on: none or 1 a reaction, 2 a belief
    /// behind reactions, 3 the root behind beliefs.
    var level: Int?
    /// What it comes from one level deeper, on the left: a reaction's
    /// belief, a belief's root.
    var deeperID: UUID?
    /// The same on the right: what this choice stands on one level deeper.
    var plusDeeperID: UUID?
    /// A sphere's number in the mandala there was before one's own; kept as read.
    var sphere: Int?
    /// The mandala's words it was taken from, so they are not offered twice.
    var words: String?
    /// The point of one's own mandala it shows in deeds; one point may have
    /// several.
    var point: UUID?

    var inPlus: Bool { positive != nil && plusSince != nil }
    var depth: Int { min(3, max(1, level ?? 1)) }

    static let low = -100, high = 100, step = 2

    /// The scale today: from −100 on its first day, +2 for each day done,
    /// nothing for a day with some of its actions, −2 for a day with none,
    /// held between −100 and +100. Today counts only once done; until
    /// midnight it can still be.
    func score(today: Date = Date()) -> Int? {
        guard let plusSince else { return nil }
        let calendar = Calendar.current
        let done = Set(doneDays)
        let partial = Set(partialDays ?? [])
        var day = calendar.startOfDay(for: plusSince)
        let end = calendar.startOfDay(for: today)
        var value = Self.low
        while day < end {
            let key = Self.key(day)
            let change = done.contains(key) ? Self.step : partial.contains(key) ? 0 : -Self.step
            value = min(Self.high, max(Self.low, value + change))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        if done.contains(Self.key(end)) { value = min(Self.high, value + Self.step) }
        return value
    }

    /// The scale day by day: where it started, each day's end, and today.
    func history(today: Date = Date()) -> [(day: Date, value: Int)] {
        guard let plusSince else { return [] }
        let calendar = Calendar.current
        let done = Set(doneDays)
        let partial = Set(partialDays ?? [])
        var day = calendar.startOfDay(for: plusSince)
        let end = calendar.startOfDay(for: today)
        var value = Self.low
        var out: [(day: Date, value: Int)] = [(day, value)]
        while day < end {
            let key = Self.key(day)
            let change = done.contains(key) ? Self.step : partial.contains(key) ? 0 : -Self.step
            value = min(Self.high, max(Self.low, value + change))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
            out.append((day, value))
        }
        if let s = score(today: today) { out[out.count - 1].value = s }
        return out
    }

    func isDone(on day: Date = Date()) -> Bool { doneDays.contains(Self.key(day)) }

    /// Days in a row up to today (today counted once done).
    func streak(today: Date = Date()) -> Int {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: today)
        if !isDone(on: day), let yesterday = calendar.date(byAdding: .day, value: -1, to: day) { day = yesterday }
        var count = 0
        while isDone(on: day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    static func key(_ day: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

// MARK: - Centres

/// The seven centres a program can belong to, in the words of the author's
/// product «Путь к сердцу» and Alice Bailey's «Трактат о Космическом Огне»
/// for the upper three; general when none is chosen. Rainbow colours, a
/// modern convention, so the dots tell apart.
enum SelfCenter: Int, CaseIterable, Identifiable {
    case safety = 1, pleasure, will, heart, path, clarity, oneness
    var id: Int { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .safety: return ru ? "Безопасность" : "Safety"
        case .pleasure: return ru ? "Наслаждение" : "Pleasure"
        case .will: return ru ? "Воля" : "Will"
        case .heart: return ru ? "Сердце" : "Heart"
        case .path: return ru ? "Проявление пути" : "Showing the path"
        case .clarity: return ru ? "Ясность" : "Clarity"
        case .oneness: return ru ? "Единое" : "Oneness"
        }
    }

    func about(_ ru: Bool) -> String {
        switch self {
        case .safety: return ru ? "жильё, еда, деньги на базовое, тело; живу, выбираю жизнь" : "home, food, money for the basics, the body"
        case .pleasure: return ru ? "наслаждаться, созерцать, восхищаться жизнью" : "to enjoy, contemplate, admire life"
        case .will: return ru ? "выбираю себя, служу себе, говорю «нет», когда не моё" : "choosing myself, saying no"
        case .heart: return ru ? "любовь, благодарность; где энергия прибавляется — моё" : "love, gratitude; where energy grows is mine"
        case .path: return ru ? "предназначение, творчество, легко проявляюсь без страхов" : "purpose, creating, showing myself freely"
        case .clarity: return ru ? "ясновидение, яснознание, интуиция" : "clear seeing, knowing, intuition"
        case .oneness: return ru ? "связь с Единым, ответы на все вопросы" : "connection with the One"
        }
    }

    var color: Color {
        switch self {
        case .safety: return Color(red: 1, green: 0.27, blue: 0.27)
        case .pleasure: return Color(red: 1, green: 0.58, blue: 0.18)
        case .will: return Color(red: 1, green: 0.84, blue: 0.2)
        case .heart: return Color(red: 0.3, green: 0.85, blue: 0.45)
        case .path: return Color(red: 0.3, green: 0.75, blue: 1)
        case .clarity: return Color(red: 0.38, green: 0.42, blue: 1)
        case .oneness: return Color(red: 0.74, green: 0.47, blue: 1)
        }
    }

    static func of(_ value: Int?) -> SelfCenter? { value.flatMap(SelfCenter.init(rawValue:)) }
}

/// Eight dots: general, then the seven centres; the chosen one's name beside.
private struct SelfCenterPicker: View {
    @Binding var selection: Int?
    let ru: Bool

    var body: some View {
        HStack(spacing: 6) {
            dot(nil)
            ForEach(SelfCenter.allCases) { dot($0.rawValue) }
            Text(SelfCenter.of(selection)?.title(ru) ?? (ru ? "Общее" : "General"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(SelfCenter.of(selection)?.color ?? .white.opacity(0.55))
                .lineLimit(1)
                .padding(.leading, 2)
            Spacer(minLength: 0)
        }
    }

    private func dot(_ value: Int?) -> some View {
        let center = SelfCenter.of(value)
        let on = selection == value
        return Button { withAnimation(.easeOut(duration: 0.15)) { selection = value } } label: {
            ZStack {
                if let center {
                    Circle().fill(center.color.opacity(on ? 1 : 0.55))
                } else {
                    Circle().strokeBorder(.white.opacity(on ? 0.8 : 0.35), style: StrokeStyle(lineWidth: 1.2, dash: [2, 2]))
                }
            }
            .frame(width: 14, height: 14)
            .padding(2)
            .overlay(Circle().strokeBorder(.white.opacity(on ? 0.9 : 0), lineWidth: 1.2))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(center.map { "\($0.rawValue) · \($0.title(ru)): \($0.about(ru))" } ?? (ru ? "Общее — без центра" : "General"))
    }
}

/// A row's small dot in its centre's colour; nothing for general.
private struct SelfCenterDot: View {
    let center: Int?
    let ru: Bool
    var body: some View {
        if let c = SelfCenter.of(center) {
            Circle().fill(c.color).frame(width: 7, height: 7)
                .shadow(color: c.color.opacity(0.7), radius: 3)
                .help("\(c.rawValue) · \(c.title(ru)): \(c.about(ru))")
        } else {
            // General: a faint dot, so every row's words start at one line.
            Circle().fill(.white.opacity(0.18)).frame(width: 7, height: 7)
                .help(ru ? "Общее — центр не выбран. Выбрать: «…» → центр" : "General: no centre chosen")
        }
    }
}

/// The centres in a … menu: a line each, the program's ticked.
private func centerItems(_ current: Int?, ru: Bool, set: @escaping (Int?) -> Void) -> [NotchMenuItem] {
    [NotchMenuItem(title: ru ? "Центр: общее" : "Centre: general", checked: current == nil, symbol: "circle.dashed") { set(nil) }]
        + SelfCenter.allCases.map { c in
            NotchMenuItem(title: "\(c.rawValue) · \(c.title(ru))", checked: current == c.rawValue, symbol: "\(c.rawValue).circle") { set(c.rawValue) }
        }
}

/// A column's list: centre labels and rows, grouped 1–7 then general.
struct SelfEntry: Identifiable {
    let id: String
    var label: Int? = nil
    var program: SelfProgram? = nil
}

/// Labels only once some program has a centre; general goes last.
func selfEntries(_ programs: [SelfProgram], _ filter: Int?) -> [SelfEntry] {
    let shown = programs.filter { p in
        guard let f = filter else { return true }
        return f == 0 ? p.center == nil : p.center == f
    }
    guard programs.contains(where: { $0.center != nil }) else {
        return shown.map { SelfEntry(id: $0.id.uuidString, program: $0) }
    }
    var out: [SelfEntry] = []
    for key in Array(1...7) + [0] {
        let group = shown.filter { ($0.center ?? 0) == key }
        guard !group.isEmpty else { continue }
        out.append(SelfEntry(id: "label-\(key)", label: key))
        out += group.map { SelfEntry(id: $0.id.uuidString, program: $0) }
    }
    return out
}

/// «① БЕЗОПАСНОСТЬ ———» over a centre's rows.
struct SelfGroupLabel: View {
    static let height: CGFloat = 18
    let key: Int
    let ru: Bool
    var body: some View {
        let c = SelfCenter.of(key)
        let tint = c?.color ?? .white.opacity(0.5)
        HStack(spacing: 6) {
            ZStack {
                if let c {
                    Circle().fill(c.color)
                    Text("\(c.rawValue)").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                } else {
                    Circle().strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                }
            }
            .frame(width: 14, height: 14)
            Text((c?.title(ru) ?? (ru ? "Общее" : "General")).uppercased())
                .font(.system(size: 9.5, weight: .bold)).tracking(0.8)
                .foregroundStyle(tint.opacity(0.9))
                .lineLimit(1)
            Rectangle()
                .fill(LinearGradient(colors: [tint.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
        }
        .padding(.horizontal, 4)
        .frame(height: Self.height)
        .help(c.map { "\($0.rawValue) · \($0.title(ru)): \($0.about(ru))" } ?? "")
    }
}

/// The hidden centre filter: a round button opening the centres; while one
/// is chosen it wears that centre's colour.
struct SelfCenterFilterButton: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject private var store = SelfStore.shared
    let ru: Bool

    private func count(_ key: Int?) -> Int {
        store.all.filter { p in
            guard !(p.negative.isEmpty && p.positive == nil) else { return false }
            guard let key else { return true }
            return key == 0 ? p.center == nil : p.center == key
        }.filter(model.inSphere).count
    }

    private var items: [NotchMenuItem] {
        [NotchMenuItem(title: ru ? "Все центры · \(count(nil))" : "All · \(count(nil))", checked: model.centerFilter == nil,
                       symbol: "circle.grid.3x3") { model.centerFilter = nil },
         .separator]
        + SelfCenter.allCases.map { c in
            NotchMenuItem(title: "\(c.rawValue) · \(c.title(ru)) · \(count(c.rawValue))", checked: model.centerFilter == c.rawValue,
                          symbol: "\(c.rawValue).circle.fill") { model.centerFilter = c.rawValue }
        }
        + [NotchMenuItem(title: (ru ? "Общее · " : "General · ") + "\(count(0))", checked: model.centerFilter == 0,
                         symbol: "circle.dashed") { model.centerFilter = 0 }]
    }

    var body: some View {
        let c = SelfCenter.of(model.centerFilter)
        NotchMenuButton(title: ru ? "Центр" : "Centre", items: items, cornerRadius: 13) {
            ZStack {
                if let c {
                    Circle().fill(c.color)
                    Text("\(c.rawValue)").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                } else if model.centerFilter == 0 {
                    Circle().fill(.white.opacity(0.16))
                    Circle().strokeBorder(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [2, 2])).padding(5)
                } else {
                    Circle().fill(.white.opacity(0.12))
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(width: 26, height: 26)
            .shadow(color: c?.color.opacity(0.6) ?? .clear, radius: 5)
            .contentShape(Circle())
        }
        .help(c.map { ru ? "Показан центр «\($0.title(ru))». Нажмите, чтобы сменить" : "Showing \($0.title(ru))" }
              ?? (ru ? "Показать один центр" : "Show one centre"))
    }
}

// MARK: - Store

/// Every program, kept in Application Support as JSON.
final class SelfStore: ObservableObject {
    static let shared = SelfStore()

    @Published private(set) var programs: [SelfProgram] = []
    @Published private(set) var today = Date()
    private var started = false
    private var dayObserver: Any?

    private let file = RecordFile<[SelfProgram]>("selfwork.json")

    func start() {
        guard !started else { return }
        started = true
        if let saved = file.open(now: { [unowned self] in programs }, replace: { [unowned self] in programs = $0 }) { programs = saved }
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil,
                                                             queue: .main) { [weak self] _ in self?.today = Date() }
    }

    private func save() { file.save() }

    /// Every program, newest at the bottom.
    var all: [SelfProgram] { programs.sorted { $0.created < $1.created } }
    /// The red column: what is being let go; a choice made straight in the
    /// green one has nothing here.
    var releasing: [SelfProgram] { all.filter { !$0.negative.isEmpty } }
    /// The resistances noticed against a choice.
    func resistances(of choice: UUID) -> [SelfProgram] { all.filter { $0.choiceID == choice } }
    /// A resistance's choice, while it is there.
    func choice(of program: SelfProgram) -> SelfProgram? {
        guard let id = program.choiceID else { return nil }
        return programs.first { $0.id == id && $0.inPlus }
    }
    /// What the scale's left end says: what it lets go of, or the first
    /// resistance noticed against a choice made straight.
    func leftName(_ program: SelfProgram) -> String {
        program.negative.isEmpty ? (resistances(of: program.id).first?.negative ?? "") : program.negative
    }

    /// A choice made straight in the green column; it gets its words in the
    /// editor, and is dropped if left without them.
    func addChoiceDraft(level: Int = 1) -> UUID {
        var program = SelfProgram(negative: "")
        program.level = level > 1 ? level : nil
        programs.append(program)
        return program.id
    }

    /// What one chooses to do for a point of one's own mandala; its scale
    /// starts today.
    func addChoice(_ text: String, for point: UUID) {
        var program = SelfProgram(negative: "", positive: text)
        program.plusSince = Date()
        program.point = point
        programs.append(program)
        save()
    }

    /// Gives a choice to a point of one's own mandala, or takes it back.
    func setPoint(_ id: UUID, _ point: UUID?) {
        guard let index = programs.firstIndex(where: { $0.id == id }), programs[index].point != point else { return }
        programs[index].point = point
        // Taken back, it is no point's by its words either.
        if point == nil { programs[index].words = nil }
        save()
    }

    /// Choices begun and left without words.
    func dropBlanks() {
        let before = programs.count
        programs.removeAll { $0.negative.isEmpty && $0.positive == nil }
        if programs.count != before { save() }
    }

    func dropIfBlank(_ id: UUID) {
        guard let program = program(id), program.negative.isEmpty, program.positive == nil else { return }
        programs.removeAll { $0.id == id }
        save()
    }

    /// A resistance noticed against a choice: it shows in the red column,
    /// joined to the choice.
    func addResistance(_ text: String, to choice: UUID) {
        var program = SelfProgram(negative: text)
        program.choiceID = choice
        // Against a choice, in its centre unless changed.
        program.center = self.program(choice)?.center
        program.level = self.program(choice)?.level
        programs.append(program)
        save()
    }

    func unlink(_ id: UUID) {
        guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
        programs[index].choiceID = nil
        save()
    }
    /// The green column: the ones turned to the plus, in that order.
    var inPlus: [SelfProgram] {
        programs.filter(\.inPlus).sorted { ($0.plusSince ?? $0.created) < ($1.plusSince ?? $1.created) }
    }
    func program(_ id: UUID) -> SelfProgram? { programs.first { $0.id == id } }

    func add(_ negative: String, center: Int? = nil, level: Int = 1) {
        var program = SelfProgram(negative: negative)
        program.center = center
        program.level = level > 1 ? level : nil
        programs.append(program)
        save()
    }

    /// Joins a program to what it comes from one level deeper, or lets go.
    func setDeeper(_ id: UUID, _ deeper: UUID?, plus: Bool = false) {
        guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
        if plus {
            programs[index].plusDeeperID = programs[index].plusDeeperID == deeper ? nil : deeper
        } else {
            programs[index].deeperID = programs[index].deeperID == deeper ? nil : deeper
        }
        save()
    }

    /// Something new one level deeper, written from a program and joined to it.
    func addDeeper(_ text: String, from id: UUID) {
        guard let source = program(id), source.depth < 3 else { return }
        var program = SelfProgram(negative: text)
        program.center = source.center
        program.level = source.depth + 1
        program.sphere = source.sphere
        programs.append(program)
        if let index = programs.firstIndex(where: { $0.id == id }) { programs[index].deeperID = program.id }
        save()
    }

    /// One level deeper or back up, with the resistances noticed against
    /// it; its joins across levels no longer fit. A resistance moved alone
    /// leaves its choice.
    func moveLevel(_ id: UUID, to level: Int) {
        guard let index = programs.firstIndex(where: { $0.id == id }), (1...3).contains(level) else { return }
        let moving = Set([id] + programs.filter { $0.choiceID == id }.map(\.id))
        for i in programs.indices {
            if moving.contains(programs[i].id) {
                programs[i].level = level > 1 ? level : nil
                programs[i].deeperID = nil
                programs[i].plusDeeperID = nil
            } else {
                if let d = programs[i].deeperID, moving.contains(d) { programs[i].deeperID = nil }
                if let d = programs[i].plusDeeperID, moving.contains(d) { programs[i].plusDeeperID = nil }
            }
        }
        programs[index].choiceID = nil
        save()
    }

    func setCenter(_ id: UUID, _ center: Int?) {
        guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
        programs[index].center = center
        save()
    }

    func rename(_ id: UUID, negative: String) {
        guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
        programs[index].negative = negative
        save()
    }

    /// Turned to the plus, or its words changed once it is.
    func setPositive(_ id: UUID, _ positive: String) {
        Records.shared.together {
            guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
            programs[index].positive = positive
            if programs[index].plusSince == nil { programs[index].plusSince = Date() }
            if let task = programs[index].taskID { TaskStore.shared.renameSelfWork(task, title: positive) }
            save()
        }
    }

    /// Back to the red column: its scale and days start over.
    func backToMinus(_ id: UUID) {
        Records.shared.together {
            guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
            if let task = programs[index].taskID { TaskStore.shared.delete(task) }
            programs[index].positive = nil
            programs[index].plusSince = nil
            programs[index].doneDays = []
            programs[index].taskID = nil
            save()
        }
    }

    /// A statistics reset: every scale in the plus starts over at −100 today,
    /// no practice days kept; the programs, their words and links stay.
    func resetStats() {
        let now = Date()
        for i in programs.indices {
            programs[i].doneDays = []
            programs[i].partialDays = nil
            if programs[i].plusSince != nil { programs[i].plusSince = now }
        }
        save()
    }

    func delete(_ id: UUID) {
        Records.shared.together {
            if let task = program(id)?.taskID { TaskStore.shared.delete(task) }
            programs.removeAll { $0.id == id }
            // Its resistances stay, free again.
            for i in programs.indices where programs[i].choiceID == id { programs[i].choiceID = nil }
            for i in programs.indices where programs[i].deeperID == id { programs[i].deeperID = nil }
            for i in programs.indices where programs[i].plusDeeperID == id { programs[i].plusDeeperID = nil }
            save()
        }
    }

    /// "Done today" by hand, or its task ticked or counted down: the island
    /// shows the scale moving. Unticked, today no longer counts.
    func setDone(_ id: UUID, _ done: Bool, announce: Bool = true) {
        Records.shared.together {
            guard let index = programs.firstIndex(where: { $0.id == id }) else { return }
            let key = SelfProgram.key(today)
            let was = programs[index].doneDays.contains(key)
            guard was != done else { return }
            let before = programs[index].score(today: today)
            if done { programs[index].doneDays.append(key) } else { programs[index].doneDays.removeAll { $0 == key } }
            save()
            // Its task follows the tick given here.
            if let task = programs[index].taskID { TaskStore.shared.setSelfWorkDone(task, done) }
            if announce, let before, let after = programs[index].score(today: today) {
                SelfScaleIsland.show(negative: leftName(programs[index]), title: programs[index].positive ?? programs[index].negative,
                                     from: before, to: after, gained: done)
            }
        }
    }

    /// Its actions were ticked, unticked, added or removed: all done, the day
    /// counts; some, the day holds; none, it does not.
    func actionsChanged(_ taskID: UUID, done: Int, total: Int) {
        Records.shared.together {
            guard let index = programs.firstIndex(where: { $0.taskID == taskID }) else { return }
            let key = SelfProgram.key(today)
            let partial = total > 0 && done > 0 && done < total
            var days = programs[index].partialDays ?? []
            if partial, !days.contains(key) { days.append(key) }
            if !partial { days.removeAll { $0 == key } }
            if days != (programs[index].partialDays ?? []) {
                programs[index].partialDays = days.isEmpty ? nil : days
                save()
            }
            guard total > 0 else { return }
            setDone(programs[index].id, done == total)
        }
    }

    /// Its task was ticked off or its countdown ran out (or unticked).
    func taskChanged(_ taskID: UUID, done: Bool) {
        guard let program = programs.first(where: { $0.taskID == taskID }) else { return }
        setDone(program.id, done)
    }

    /// Its practice as a daily task in Tasks → Self-work.
    func addTask(_ id: UUID) {
        Records.shared.together {
            guard let index = programs.firstIndex(where: { $0.id == id }), programs[index].taskID == nil,
                  let title = programs[index].positive else { return }
            let task = TaskStore.shared.addSelfWork(title: title, program: id)
            programs[index].taskID = task
            if programs[index].isDone(on: today) { TaskStore.shared.setSelfWorkDone(task, true) }
            save()
        }
    }

    /// Its task was deleted in Tasks.
    func taskDeleted(_ taskID: UUID) {
        guard let index = programs.firstIndex(where: { $0.taskID == taskID }) else { return }
        programs[index].taskID = nil
        save()
    }

    /// The scale in the island, without changing anything.
    func showScale(_ id: UUID) {
        guard let program = program(id), let score = program.score(today: today) else { return }
        SelfScaleIsland.show(negative: leftName(program), title: program.positive ?? program.negative,
                             from: score, to: score, gained: false)
    }
}

// MARK: - Colours

enum SelfWorkStyle {
    static let red = Color(red: 1, green: 0.36, blue: 0.36)
    static let green = Color(red: 0.32, green: 0.86, blue: 0.48)

    /// A level's colour: deeper on the left turns towards crimson, on the
    /// right towards sea green.
    static func tint(_ level: Int, left: Bool) -> Color {
        switch (level, left) {
        case (2, true): return Color(red: 0.95, green: 0.34, blue: 0.46)
        case (3, true): return Color(red: 0.86, green: 0.3, blue: 0.58)
        case (2, false): return Color(red: 0.3, green: 0.84, blue: 0.64)
        case (3, false): return Color(red: 0.32, green: 0.76, blue: 0.8)
        default: return left ? red : green
        }
    }
}

/// The three levels: what one does, what drives it, where it comes from.
enum SelfLevels {
    static func name(_ level: Int, _ ru: Bool) -> String {
        switch level {
        case 2: return ru ? "Установки" : "Beliefs"
        case 3: return ru ? "Корень" : "Root"
        default: return ru ? "Реакции" : "Reactions"
        }
    }

    static func hint(_ level: Int, left: Bool, _ ru: Bool) -> String {
        switch (level, left) {
        case (2, true): return ru ? "Что управляет реакциями" : "What drives the reactions"
        case (3, true): return ru ? "Откуда всё идёт" : "Where it all comes from"
        case (2, false): return ru ? "Во что выбираю верить" : "What I choose to believe"
        default: return ru ? "На что опираюсь" : "What I stand on"
        }
    }
}

/// A level window's insets: rows start under its header and hint.
enum SelfLevelLayout {
    static let pad: CGFloat = 16
    static let top: CGFloat = pad + 26 + 6 + 14 + 10
}

/// Where the two columns stand.
enum SelfWorkPlacement: String, CaseIterable, Identifiable {
    /// Red at the left edge, green at the right.
    case edges
    /// Both at the right edge, a thin line between them.
    case together
    var id: String { rawValue }
    static var current: SelfWorkPlacement {
        SelfWorkPlacement(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.selfWorkPlacement) ?? "") ?? .edges
    }
    func title(_ ru: Bool) -> String {
        switch self {
        case .edges: return ru ? "По краям" : "At the edges"
        case .together: return ru ? "Рядом справа" : "Together, right"
        }
    }
}

/// Where the levels, pin, centres, the way and the links show.
enum SelfWorkControls: String, CaseIterable, Identifiable {
    /// In the columns' heads, as before.
    case windows
    /// Beside the Dynamic Island; the columns keep only + and ×.
    case island
    /// In both places.
    case both
    var id: String { rawValue }
    static var current: SelfWorkControls {
        SelfWorkControls(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.selfWorkControls) ?? "") ?? .windows
    }
    func title(_ ru: Bool) -> String {
        switch self {
        case .windows: return ru ? "В окнах" : "In the columns"
        case .island: return ru ? "У острова" : "By the island"
        case .both: return ru ? "Там и там" : "Both"
        }
    }
}

// MARK: - Focus mode

/// What the lines between a program and its plus look like.
enum SelfWorkLinkStyle: String, CaseIterable {
    /// Three fine threads braiding as they flow.
    case threads
    /// A restless arc, like plasma.
    case plasma
    /// The threads, with star dust softly appearing and fading around them.
    case dust
    /// No lines at all.
    case none
}

/// How the lines between a program and its plus show.
enum SelfWorkLinks: String, CaseIterable {
    /// Every program in the plus joined to it.
    case all
    /// Only the one under the pointer or last clicked.
    case selected
    case off
    static var current: SelfWorkLinks {
        SelfWorkLinks(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.selfWorkLinks) ?? "") ?? .all
    }
}

/// Self-work: the screen dims, the red column of programs comes out at one
/// edge and the green one of what they become at the other. A click on the
/// dimmed screen, Esc or × puts everything back.
final class SelfWorkService {
    static let shared = SelfWorkService()

    private var dim: NSPanel?
    private var left: SelfWorkPanel?
    private var right: SelfWorkPanel?
    private var links: NSPanel?
    /// The level windows, "L2", "L3", "R2", "R3", made as they first open.
    private var levelPanels: [String: SelfWorkPanel] = [:]
    private var keyMonitor: Any?
    private var resign: Any?
    private var screen: NSScreen?
    private var atIsland = false
    let model = SelfWorkModel()

    static let width: CGFloat = 340
    /// Above and below the rows: the shoulders, the padding and the header.
    static let chrome: CGFloat = 2 * (18 + SelfWorkEdgeShape.shoulder) + 28 + 10

    /// Both columns grow with their rows up to this share of the screen:
    /// 50 %, 75 % or all of it (100); and take at least their rows (0), or
    /// 25 % or 50 % though they hold fewer.
    static let limitChoices = [50, 75, 100]
    static let minChoices = [0, 25, 50]
    static var limit: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.selfWorkLimit) as? Int ?? 100
        return limitChoices.contains(value) ? value : 100
    }
    static var least: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.selfWorkMin) as? Int ?? 0
        return minChoices.contains(value) ? value : 0
    }

    var isOpen: Bool { dim != nil }

    /// Level tabs: chosen in Settings, with the columns at the screen edges.
    static var layersOn: Bool {
        UserDefaults.standard.bool(forKey: DefaultsKey.selfWorkLayers) && SelfWorkPlacement.current == .edges
    }

    /// What a column's rows measure: the rows and the gaps between them,
    /// or the hint when there are none.
    static func estimate(_ entries: [SelfEntry]) -> CGFloat {
        guard !entries.isEmpty else { return 80 }
        let rows = entries.filter { $0.program != nil }.count, labels = entries.count - rows
        return CGFloat(rows) * SelfWorkRow.height + CGFloat(labels) * SelfGroupLabel.height
            + CGFloat(entries.count - 1) * SelfWorkRow.gap
    }

    func toggle() { isOpen ? close() : open() }

    /// The two columns, or the avatar: the mandala by itself, the columns
    /// beside it when asked for.
    func open(avatar: Bool = false) {
        if isOpen, model.avatar != avatar {
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.open(avatar: avatar) }
            return
        }
        guard !isOpen, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        DashboardService.shared.close()
        SelfStore.shared.start()
        self.screen = screen
        model.reset()
        // Beside the avatar the columns are only looked at: their first level, and
        // none of what works on them; that is in self-work itself.
        model.layersOn = Self.layersOn && !avatar
        model.linkMode = SelfWorkLinks.current
        model.loadMandala(avatar: avatar)
        let controls = SelfWorkControls.current
        // No island on this screen: the controls stay in the columns.
        let atIsland = (avatar || controls != .windows) && SelfIslandControls.available(on: screen)
        model.controlsInWindows = !avatar && (controls != .island || !atIsland)
        // Their rows' height known before they show: the columns come out
        // once, at their size, instead of growing after.
        let layered = model.layersOn || avatar
        let first = { [model] (list: [SelfProgram]) in list.filter { (!layered || $0.depth == 1) && model.inSphere($0) } }
        model.leftContent = Self.estimate(selfEntries(first(SelfStore.shared.releasing), model.shownCenter))
        model.rightContent = Self.estimate(selfEntries(first(SelfStore.shared.inPlus), model.shownCenter))
        self.atIsland = atIsland
        let frame = screen.frame

        let dim = overlay(frame, level: .floating, ignoresMouse: false)
        // The mandala is written in; put away, the columns keep the keys.
        dim.takesKeys = { [weak self] in self?.model.ownShown == true }
        model.takeKeys = { [weak dim] in dim?.makeKey() }
        OwnMandalaStore.shared.takeKeys = { [weak self] in if self?.model.ownShown == true, self?.isOpen == true { self?.dim?.makeKey() } }
        model.giveKeys = { [weak self] in if self?.dim?.isKeyWindow == true, self?.model.alone == false { self?.left?.makeKey() } }
        // Going to write in a column puts down what was being changed here.
        resign = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: dim, queue: .main) { _ in
            OwnMandalaStore.shared.finishEdit()
            OwnMandalaStore.shared.finishName()
        }
        dim.contentView = SelfWorkHost(rootView: SelfWorkDim(model: model) { [weak self] in self?.close() })
        dim.orderFrontRegardless()
        self.dim = dim
        OwnIslandPin.shared.sync()

        let placement = SelfWorkPlacement.current
        let (l, r) = columnFrames(height: height(), on: screen)
        left = makePanel(l, root: AnyView(SelfWorkNegativeColumn(model: model, atLeftEdge: placement == .edges)))
        right = makePanel(r, root: AnyView(SelfWorkPositiveColumn(model: model) { [weak self] in self?.close() }))
        publishFrames()

        // The lines between the columns, over them, never in the way of a click.
        let links = overlay(frame, level: NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2), ignoresMouse: true)
        links.takesKeys = { false }
        links.contentView = NSHostingView(rootView: SelfWorkLinksView(model: model))
        links.orderFrontRegardless()
        self.links = links

        if atIsland { SelfIslandControls.shared.show(model: model, on: screen) }

        tuckAway()
        if model.alone || model.ownShown { dim.makeKey() } else { left?.makeKey() }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // The file window over self-work has its own keys.
            if OwnMandalaStore.shared.picking { return event }
            // Pasted into one's own mandala: a list, every line a point, or the neural network's answer.
            if event.keyCode == 9, event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command,
               let self, self.model.ownShown, event.window === self.dim, !OwnMandalaStore.shared.changing,
               let text = NSPasteboard.general.string(forType: .string),
               withAnimation(.easeOut(duration: 0.2), { OwnMandalaStore.shared.paste(text, ru: L10n.shared.language == .ru) }) {
                return nil
            }
            // Sorting: a sphere's number sends the point at hand there.
            if let self, self.model.ownShown, event.window === self.dim, OwnMandalaStore.shared.step == .sort, !OwnMandalaStore.shared.grouped,
               !OwnMandalaStore.shared.changing,
               !event.isARepeat, event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
               let n = event.charactersIgnoringModifiers.flatMap(Int.init), n > 0 {
                withAnimation(.easeOut(duration: 0.18)) { OwnMandalaStore.shared.send(to: n - 1, ru: L10n.shared.language == .ru) }
                return nil
            }
            if event.keyCode == 53, self?.isOpen == true {
                // A row written under a belief in its own window only closes.
                if event.window !== self?.dim, OwnMandalaStore.shared.beside != nil { OwnMandalaStore.shared.beside = nil; return nil }
                if event.window !== self?.dim || !OwnMandalaStore.shared.escape() { self?.close() }
                return nil
            }
            return event
        }
        DispatchQueue.main.async { [model] in
            withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) { model.shown = true }
        }
    }

    private func overlay(_ frame: CGRect, level: NSWindow.Level, ignoresMouse: Bool) -> SelfWorkPanel {
        let panel = SelfWorkPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = level
        panel.ignoresMouseEvents = ignoresMouse
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.setFrame(frame, display: false)
        return panel
    }

    /// As tall as the fuller column's rows, between the least and the most
    /// chosen in Settings; both columns the same, for symmetry.
    private func height() -> CGFloat {
        guard let visible = screen?.visibleFrame else { return 520 }
        let content = Self.chrome + max(model.leftContent, model.rightContent)
        let cap = visible.height * CGFloat(Self.limit) / 100 - (Self.limit == 100 ? 20 : 0)
        let floor = max(Self.chrome + 60, visible.height * CGFloat(Self.least) / 100)
        return min(max(content, floor), cap).rounded()
    }

    static let sideGap: CGFloat = 14

    private func columnFrames(height: CGFloat, on screen: NSScreen) -> (CGRect, CGRect) {
        let frame = screen.frame, visible = screen.visibleFrame
        let y = (visible.midY - height / 2).rounded()
        // Side by side, a small gap parts the two.
        let leftX = SelfWorkPlacement.current == .edges ? frame.minX : frame.maxX - Self.width * 2 - Self.sideGap
        return (CGRect(x: leftX, y: y, width: Self.width, height: height),
                CGRect(x: frame.maxX - Self.width, y: y, width: Self.width, height: height))
    }

    /// A column measured its rows: both grow or shrink to the fuller one.
    func contentChanged() {
        guard isOpen, let screen, let left, let right else { return }
        let height = height()
        guard abs(height - left.frame.height) > 0.5 else { return }
        if model.layersOn { applyLayout(depth: model.depth); return }
        let (l, r) = columnFrames(height: height, on: screen)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            left.animator().setFrame(l, display: true)
            right.animator().setFrame(r, display: true)
        }
        model.leftWindow = flipped(l)
        model.rightWindow = flipped(r)
        makeRoom([l], [r])
    }

    /// The beliefs' window measured its rows, the mandala's points among them.
    func beliefsChanged(_ height: CGFloat) {
        guard abs(height - model.beliefsContent) > 0.5 else { return }
        model.beliefsContent = height
        if isOpen, model.layersOn, model.depth >= 2 { applyLayout(depth: model.depth) }
    }

    /// What the columns leave free for the mandala, under the island's
    /// controls and over the Dock.
    private func makeRoom(_ left: [CGRect], _ right: [CGRect]) {
        guard model.avatar, let screen else { return }
        let left = model.alone ? [] : left, right = model.alone ? [] : right
        let visible = flipped(screen.visibleFrame), frame = screen.frame
        let edges = SelfWorkPlacement.current == .edges
        let from = edges ? (left.map(\.maxX).max() ?? frame.minX) : frame.minX
        let to = (edges ? right : left + right).map(\.minX).min() ?? frame.maxX
        let gap: CGFloat = 20
        // Under the island too, where it floats below the menu bar.
        let geometry = NotchService.shared.geometry
        let island = SelfIslandControls.available(on: screen)
            ? (geometry.floats ? geometry.floatingDrop : 0) + geometry.restingSize(showsContent: false).height + SelfIslandModel.extra + 12 : 0
        let top = max(visible.minY + (atIsland ? 62 : 14), island)
        let room = CGRect(x: from - frame.minX + gap, y: top, width: max(0, to - from - gap * 2), height: max(0, visible.maxY - 10 - top))
        guard room != model.room else { return }
        withAnimation(model.shown ? .easeInOut(duration: 0.3) : nil) {
            model.room = room
            // Too narrow between open levels: as if put away, filter and all.
            let fits = MandalaLayout.scale(in: room.size) >= MandalaLayout.least
            if fits != model.mandalaFits { model.mandalaFits = fits }
        }
    }

    /// Both columns come out beside the avatar, or leave it alone.
    func setSides(alone: Bool) {
        guard isOpen, alone != model.alone, let screen else { return }
        let (l, r) = columnFrames(height: height(), on: screen)
        if !alone {
            for (panel, frame) in [(left, l), (right, r)] {
                panel?.setFrame(frame, display: false)
                panel?.orderFrontRegardless()
            }
        }
        withAnimation(alone ? .spring(response: 0.36, dampingFraction: 1) : .spring(response: 0.46, dampingFraction: 0.86)) { model.alone = alone }
        // Columns on their way out keep no keys: Esc still closes.
        if alone { dim?.makeKey() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in if self?.isOpen == true { self?.tuckAway() } }
        if alone { makeRoom([], []) } else if model.layersOn, model.depth > 1 { applyLayout(depth: model.depth) } else { publishFrames() }
        if !alone { contentChanged() }
        if !alone, !model.ownShown { left?.makeKey() }
    }

    /// The windows of the columns that are away go, not to stand in the way of a click.
    private func tuckAway() {
        guard model.alone else { return }
        for panel in [left, right].compactMap({ $0 }) + Array(levelPanels.values) { panel.orderOut(nil) }
    }

    // MARK: Level windows

    static let levelGap: CGFloat = 16
    static let spineWidth: CGFloat = 56
    static let spineGap: CGFloat = 8

    /// Where each open level stands on both sides, from the screen edge
    /// inward: the deepest open and the pinned ones full, the others folded
    /// into narrow spines; the deeper, the lower and shorter, centred on
    /// the column.
    private func layout(depth: Int, on screen: NSScreen) -> (left: [Int: CGRect], right: [Int: CGRect]) {
        let frame = screen.frame
        let main = columnFrames(height: height(), on: screen).0
        let levels = Array(1...depth)
        let folded = { (n: Int) in n < depth && !self.model.pinned.contains(n) }
        var widths: [CGFloat] = levels.map { folded($0) ? Self.spineWidth : [Self.width, 320, 300][$0 - 1] }
        let gaps: [CGFloat] = levels.map { folded($0) ? Self.spineGap : Self.levelGap }
        // Both sides and a gap between them fit the screen: deeper full
        // windows give way first.
        let over = widths.reduce(0, +) + gaps.dropLast().reduce(0, +) - (frame.width - 40) / 2
        let shrinking = levels.filter { $0 > 1 && !folded($0) }
        if over > 0, !shrinking.isEmpty {
            for n in shrinking { widths[n - 1] = max(180, widths[n - 1] - over / CGFloat(shrinking.count)) }
        }
        var left: [Int: CGRect] = [:], right: [Int: CGRect] = [:]
        var offset: CGFloat = 0
        for n in levels {
            let w = widths[n - 1].rounded()
            let share: CGFloat = n == 2 ? 0.82 : 0.66
            let h = n == 1 ? main.height : max(min(260, main.height), (main.height * share).rounded())
            let y = (main.midY - h / 2).rounded()
            left[n] = CGRect(x: frame.minX + offset, y: y, width: w, height: h)
            // The mandala's points among the beliefs all show, while there is room.
            let own = n == 2 && !folded(2) && model.beliefsOwn ? min(screen.visibleFrame.height - 40, model.beliefsContent + SelfLevelLayout.top + SelfLevelLayout.pad + 6).rounded() : 0
            let tall = max(h, own), rise = (main.midY - tall / 2).rounded(), low = screen.visibleFrame.minY + 10
            right[n] = CGRect(x: frame.maxX - offset - w, y: max(low, min(rise, screen.visibleFrame.maxY - 10 - tall)), width: w, height: tall)
            offset += w + gaps[n - 1]
        }
        return (left, right)
    }

    /// Moves every open window to the layout for this depth, making the
    /// level windows that are missing.
    private func applyLayout(depth: Int) {
        guard let screen, let left, let right, !model.alone else { return }
        let (l, r) = layout(depth: depth, on: screen)
        var moves: [(NSPanel, CGRect)] = []
        if let f = l[1] { moves.append((left, f)) }
        if let f = r[1] { moves.append((right, f)) }
        for level in 2...3 {
            for side in [true, false] {
                guard let f = (side ? l : r)[level] else { continue }
                let key = (side ? "L" : "R") + "\(level)"
                if let panel = levelPanels[key] {
                    if panel.isVisible { moves.append((panel, f)) } else { panel.setFrame(f, display: false); panel.orderFrontRegardless() }
                } else {
                    let root = side
                        ? AnyView(SelfWorkNegativeColumn(model: model, atLeftEdge: true, level: level))
                        : AnyView(SelfWorkPositiveColumn(model: model, level: level) { [weak self] in self?.close() })
                    levelPanels[key] = makePanel(f, root: root)
                }
            }
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for (panel, f) in moves { panel.animator().setFrame(f, display: true) }
        }
        if let f = l[1] { model.leftWindow = flipped(f) }
        if let f = r[1] { model.rightWindow = flipped(f) }
        for (level, f) in l where level > 1 { model.leftLevels[level] = flipped(f) }
        for (level, f) in r where level > 1 { model.rightLevels[level] = flipped(f) }
        makeRoom(Array(l.values), Array(r.values))
    }

    /// Opens the levels down to this one, on both sides, or closes the
    /// deeper ones.
    func setDepth(_ n: Int) {
        guard isOpen, model.layersOn, screen != nil, !model.alone else { return }
        let target = min(3, max(1, n))
        guard target != model.depth else { return }
        if target > model.depth {
            applyLayout(depth: target)
            DispatchQueue.main.async { [model] in
                withAnimation(.spring(response: 0.44, dampingFraction: 0.86)) { model.depth = target }
            }
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 1)) { model.depth = target }
            applyLayout(depth: target)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
                guard let self else { return }
                for (key, panel) in self.levelPanels where (Int(key.dropFirst()) ?? 0) > self.model.depth { panel.orderOut(nil) }
            }
        }
    }

    /// Keeps a level open in full while a deeper one is open, or lets it
    /// fold into a spine again; on both sides.
    func togglePin(_ level: Int) {
        var pinned = model.pinned
        if pinned.contains(level) { pinned.remove(level) } else { pinned.insert(level) }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) { model.pinned = pinned }
        if isOpen, model.layersOn { applyLayout(depth: model.depth) }
    }

    /// The window a column of this level and side stands in takes the keys,
    /// for its editor.
    func makeKey(left: Bool, level: Int) {
        let panel: NSPanel? = level > 1 ? levelPanels[(left ? "L" : "R") + "\(level)"] : (left ? self.left : self.right)
        panel?.makeKey()
    }

    private func publishFrames() {
        if let left { model.leftWindow = flipped(left.frame) }
        if let right { model.rightWindow = flipped(right.frame) }
        if let left, let right { makeRoom([left.frame], [right.frame]) }
    }

    /// A window's frame with the screen's top-left as origin, as the lines draw.
    private func flipped(_ rect: CGRect) -> CGRect {
        guard let frame = screen?.frame else { return rect }
        return CGRect(x: rect.minX - frame.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    func setLinks(_ mode: SelfWorkLinks) {
        UserDefaults.standard.set(mode.rawValue, forKey: DefaultsKey.selfWorkLinks)
        withAnimation(.easeInOut(duration: 0.25)) { model.linkMode = mode }
    }

    private func makePanel(_ rect: CGRect, root: AnyView) -> SelfWorkPanel {
        let panel = SelfWorkPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = SelfWorkHost(rootView: root.environment(\.colorScheme, .dark))
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(rect, display: false)
        panel.orderFrontRegardless()
        return panel
    }

    func close() {
        guard isOpen else { return }
        SelfStore.shared.dropBlanks()
        OwnMandalaStore.shared.settle()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        SelfIslandControls.shared.hide()
        withAnimation(.spring(response: 0.32, dampingFraction: 1)) { model.shown = false }
        let windows: [NSPanel] = [dim, left, right, links].compactMap { $0 } + levelPanels.values.map { $0 as NSPanel }
        dim = nil; left = nil; right = nil; links = nil
        levelPanels = [:]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            windows.forEach { $0.orderOut(nil) }
            OwnIslandPin.shared.sync()
        }
    }
}

/// What both columns share while open.
final class SelfWorkModel: ObservableObject {
    @Published var shown = false
    /// The program whose new words are being written in the green column.
    @Published var converting: UUID?
    /// Each column's rows measured, for the windows' height.
    var leftContent: CGFloat = 0
    var rightContent: CGFloat = 0
    var beliefsContent: CGFloat = 0
    /// The columns on screen, top-left origin.
    @Published var leftWindow: CGRect = .zero
    @Published var rightWindow: CGRect = .zero
    /// Each row in its column's window, top-left origin.
    @Published var leftRows: [UUID: CGRect] = [:]
    @Published var rightRows: [UUID: CGRect] = [:]
    /// The program under the pointer, in either column, and the last clicked.
    @Published var hovered: UUID?
    @Published var picked: UUID?
    @Published var linkMode = SelfWorkLinks.all
    /// Level tabs on for this opening, and how deep they are open: 1 the
    /// reactions alone, 2 with the beliefs, 3 with the root too.
    var layersOn = false
    /// The levels, pin, centres, way and links in the columns' heads.
    var controlsInWindows = true
    @Published var depth = 1
    /// The levels kept open in full while a deeper one is open; the others
    /// fold into spines.
    @Published var pinned: Set<Int> = Set(UserDefaults.standard.array(forKey: DefaultsKey.selfWorkPinned) as? [Int] ?? []) {
        didSet { UserDefaults.standard.set(pinned.sorted(), forKey: DefaultsKey.selfWorkPinned) }
    }
    /// Folded: a level above the deepest open, not pinned.
    func isSpine(_ level: Int) -> Bool { layersOn && level < depth && !pinned.contains(level) }
    /// The level windows 2 and 3 on screen, top-left origin.
    @Published var leftLevels: [Int: CGRect] = [:]
    @Published var rightLevels: [Int: CGRect] = [:]
    /// The window a level's column stands in on this side.
    func window(left: Bool, level: Int) -> CGRect {
        guard layersOn, level > 1 else { return left ? leftWindow : rightWindow }
        return (left ? leftLevels : rightLevels)[level] ?? .zero
    }
    /// The level a program shows at: its own with the tabs on, else the first.
    func level(_ program: SelfProgram) -> Int { byLevel ? program.depth : 1 }
    /// Each window shows its own level only: with the tabs on, and beside the
    /// avatar, where the first is all there is.
    var byLevel: Bool { layersOn || beside }
    /// The columns stand beside the avatar, not by themselves.
    private var beside: Bool { avatar && shown }
    /// The centre chosen in self-work; beside the avatar every one shows.
    var shownCenter: Int? { beside ? nil : centerFilter }
    /// The choice whose chart opens under it.
    @Published var chartFor: UUID?
    /// The centre both columns show: nil all, 0 general, 1–7 a centre.
    @Published var centerFilter: Int? = UserDefaults.standard.object(forKey: "selfWorkCenterFilter") as? Int {
        didSet { UserDefaults.standard.set(centerFilter, forKey: "selfWorkCenterFilter") }
    }
    func passes(_ center: Int?) -> Bool {
        guard let f = shownCenter else { return true }
        return f == 0 ? center == nil : center == f
    }
    /// There is room for it between the columns.
    @Published var mandalaFits = true
    /// The free place between the columns, top-left origin.
    @Published var room: CGRect = .zero

    /// The avatar is open: the mandala, and not only the columns.
    @Published private(set) var avatar = false
    /// The user has an avatar: its points stand among the beliefs too.
    private(set) var mandalaOn = false
    /// The columns stand beside the avatar, asked for by its button.
    @Published var withSides = false
    /// The avatar has the screen to itself: it is so while it is being made,
    /// and until the columns are asked for.
    @Published var alone = false
    func wantsAlone(ready: Bool) -> Bool { avatar && !(ready && withSides) }
    /// The columns are out.
    var sides: Bool { shown && !alone }
    /// Gives the middle the keyboard, to be written in, and takes it back.
    var takeKeys: (() -> Void)?
    var giveKeys: (() -> Void)?

    /// One's own mandala's points stand among the beliefs, beside it and without it.
    var beliefsOwn: Bool { mandalaOn && OwnMandalaStore.shared.mandala.isReady }
    /// The spheres whose points show there: those chosen in the mandala, all with it away.
    var beliefSpheres: [OwnMandala.Sphere] { ownShown ? OwnMandalaStore.shared.shown : OwnMandalaStore.shared.mandala.spheres }
    var ownShown: Bool { avatar && mandalaFits }

    func loadMandala(avatar: Bool = false) {
        self.avatar = avatar
        mandalaOn = avatar || EdgeDockItem.chosen().contains(.avatar)
        mandalaFits = true
        alone = false
        guard mandalaOn else { return }
        OwnMandalaStore.shared.start()
        withSides = avatar && OwnMandalaStore.shared.sides
        alone = wantsAlone(ready: OwnMandalaStore.shared.mandala.isReady)
    }

    /// Shown with the spheres chosen in the mandala: a choice that shows a
    /// point of another one waits. What is no point's stays, for no sphere
    /// could bring it back; put away, the mandala takes its choice along.
    func inSphere(_ program: SelfProgram) -> Bool {
        guard ownShown, program.inPlus, let only = OwnMandalaStore.shared.only else { return true }
        return OwnMandalaStore.shared.mandala.sphere(of: program).map(only.contains) ?? true
    }

    /// The chosen spheres' rows first, for a short list of them.
    func nearFirst(_ programs: [SelfProgram]) -> [SelfProgram] {
        programs.filter(inSphere) + programs.filter { !inSphere($0) }
    }

    /// Showing only the chosen line, a click fixes it and the pointer passing
    /// other rows leaves it; showing all, the one under the pointer lights up.
    var selected: UUID? { linkMode == .selected ? picked : hovered ?? picked }

    /// A click on a row picks its line, or lets it go when picked already.
    func pick(_ id: UUID) { picked = picked == id ? nil : id }

    func reset() {
        shown = false; converting = nil; hovered = nil; picked = nil; room = .zero; withSides = false
        leftRows = [:]; rightRows = [:]; rowSources = [:]
        depth = 1; leftLevels = [:]; rightLevels = [:]
        leftContent = 0; rightContent = 0
    }

    /// Where each row last reported from: its level's window and its frame
    /// there. A row moving to another window, or folding into a spine's dot,
    /// is not forgotten by the view it left.
    private var rowSources: [String: (level: Int, rect: CGRect)] = [:]

    func forget(_ id: UUID, left: Bool, level: Int = 1, _ rect: CGRect) {
        let key = (left ? "L" : "R") + id.uuidString
        if let source = rowSources[key], source.level != level || source.rect != rect { return }
        rowSources[key] = nil
        if left { leftRows[id] = nil } else { rightRows[id] = nil }
    }

    func report(_ id: UUID, left: Bool, _ rect: CGRect, level: Int = 1) {
        rowSources[(left ? "L" : "R") + id.uuidString] = (level, rect)
        if left { if leftRows[id] != rect { leftRows[id] = rect } } else if rightRows[id] != rect { rightRows[id] = rect }
    }
}

private final class SelfWorkPanel: NSPanel {
    var takesKeys: () -> Bool = { true }
    override var canBecomeKey: Bool { takesKeys() }
    override var canBecomeMain: Bool { false }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// A click works at once, whichever of the windows has the keyboard.
private final class SelfWorkHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct SelfWorkDim: View {
    @ObservedObject var model: SelfWorkModel
    let close: () -> Void
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var own = OwnMandalaStore.shared
    var body: some View {
        let scale = MandalaLayout.scale(in: model.room.size)
        let ownWidth = min(own.step == .links ? OwnSize.wheel : MandalaLayout.size.width, model.room.width)
        ZStack(alignment: .topLeading) {
            Color.black.opacity(model.shown ? 0.5 : 0)
                .contentShape(Rectangle())
                .onTapGesture { close() }
            if model.ownShown, scale >= MandalaLayout.least {
                // The steps at the top of the place it is made for; in a narrow place at its top.
                let top = model.room.width >= 600 ? (model.room.height - MandalaLayout.size.height * scale) / 2 : 0
                OwnMandalaView(model: model, size: CGSize(width: ownWidth, height: model.room.height),
                               top: top, centre: model.leftWindow.midY - model.room.minY, ru: l10n.language == .ru)
                    .scaleEffect(model.shown ? 1 : 0.96)
                    .position(x: model.room.midX, y: model.room.midY)
                    .opacity(model.shown ? 1 : 0)
                    .transition(.opacity)
            }
            if model.alone {
                // At the right; under it where it is narrow.
                let wide = model.room.width >= 600, half = MandalaLayout.size.height * scale / 2
                HStack(spacing: 8) {
                    // The columns with it are away.
                    SelfWorkRoundButton(symbol: "xmark", size: OwnSize.button, help: l10n.language == .ru ? "Закрыть (Esc)" : "Close (Esc)", action: close)
                }
                    .frame(width: own.mandala.isReady ? ownWidth : min(MandalaLayout.size.width + 200, model.room.width), alignment: wide ? .trailing : .center)
                    .position(x: model.room.midX, y: model.room.midY + (wide ? OwnSize.bar / 2 - half : model.ownShown ? (model.room.height - OwnSize.bar) / 2 : min(half + 24, (model.room.height - OwnSize.bar) / 2)))
                    .opacity(model.shown ? 1 : 0)
            }
        }
        .ignoresSafeArea()
        .onChange(of: model.wantsAlone(ready: own.mandala.isReady)) { _, alone in SelfWorkService.shared.setSides(alone: alone) }
        .onChange(of: model.ownShown) { _, own in if !own { model.giveKeys?() } }
    }
}

// MARK: - Lines

/// Thin lines of light from each program to what it became: red at the
/// program, green at its plus, a soft glow, and pulses running along them.
private struct SelfWorkLinksView: View {
    @ObservedObject var model: SelfWorkModel
    @AppStorage(DefaultsKey.selfWorkLinkStyle) private var style = SelfWorkLinkStyle.threads.rawValue
    @AppStorage(DefaultsKey.selfWorkLinkPlay) private var playAmount = 50.0
    @ObservedObject private var store = SelfStore.shared

    /// Rows hidden under a column's header or its lower edge draw no line.
    private func visible(_ rect: CGRect, in window: CGRect, level: Int = 1) -> Bool {
        guard window.width > 0 else { return false }
        if level > 1 { return rect.midY > SelfLevelLayout.top && rect.midY < window.height - SelfLevelLayout.pad }
        let top = 18 + SelfWorkEdgeShape.shoulder + 28 + 10, bottom = 18 + SelfWorkEdgeShape.shoulder
        return rect.midY > top && rect.midY < window.height - bottom
    }

    private struct Link: Identifiable {
        let id: String; let from: CGPoint; let to: CGPoint; let lit: Bool
        var colors = (SelfWorkStyle.red, SelfWorkStyle.green)
    }

    /// Each choice to what it lets go of: its own words, and every
    /// resistance noticed against it. With the level tabs open, only at the
    /// deepest level open.
    private var links: [Link] {
        guard style != SelfWorkLinkStyle.none.rawValue else { return [] }
        let deepest = model.layersOn ? model.depth : 1
        let lw = model.window(left: true, level: deepest), rw = model.window(left: false, level: deepest)
        let across: [Link] = model.linkMode == .off || model.alone ? [] : store.inPlus.filter {
            model.passes($0.center) && model.inSphere($0) && model.level($0) == deepest
        }.flatMap { choice -> [Link] in
            let sources = ((choice.negative.isEmpty ? [] : [choice.id]) + store.resistances(of: choice.id).map(\.id))
                .filter { id in store.program(id).map { model.level($0) == deepest && model.inSphere($0) } ?? false }
            return sources.compactMap { source in
                guard let a = model.leftRows[source], let b = model.rightRows[choice.id],
                      visible(a, in: lw, level: deepest), visible(b, in: rw, level: deepest) else { return nil }
                let lit = model.selected == source || model.selected == choice.id
                if model.linkMode == .selected, !lit { return nil }
                return Link(id: "\(source)-\(choice.id)",
                            from: CGPoint(x: lw.minX + a.maxX + 3, y: lw.minY + a.midY),
                            to: CGPoint(x: rw.minX + b.minX - 3, y: rw.minY + b.midY),
                            lit: lit)
            }
        }
        return across + tree(deepest)
    }

    /// Between the open levels on each side: a reaction to its belief, a
    /// belief to its root; on the right, their pluses.
    private func tree(_ deepest: Int) -> [Link] {
        guard model.layersOn, deepest > 1 else { return [] }
        var out: [Link] = []
        for p in store.programs where p.depth < deepest && model.passes(p.center) && model.inSphere(p) {
            // To the point of one's own mandala it shows in deeds.
            if p.inPlus, let point = p.point, model.beliefsOwn, let a = model.rightRows[p.id], let b = model.rightRows[point] {
                let lit = model.selected == p.id || model.selected == point
                let wa = model.window(left: false, level: p.depth), wb = model.window(left: false, level: 2)
                if visible(a, in: wa, level: p.depth), visible(b, in: wb, level: 2), model.linkMode != .selected || lit {
                    out.append(Link(id: "O\(p.id)", from: CGPoint(x: wb.minX + b.maxX + 3, y: wb.minY + b.midY),
                                    to: CGPoint(x: wa.minX + a.minX - 3, y: wa.minY + a.midY), lit: lit,
                                    colors: (SelfWorkStyle.tint(2, left: false), SelfWorkStyle.tint(p.depth, left: false))))
                }
            }
            // On the left, what it lets go of to what drives that.
            if !p.negative.isEmpty, let id = p.deeperID, let q = store.program(id), !q.negative.isEmpty,
               q.depth == p.depth + 1, model.passes(q.center), model.inSphere(q),
               let a = model.leftRows[p.id], let b = model.leftRows[q.id] {
                let lit = model.selected == p.id || model.selected == q.id
                let wa = model.window(left: true, level: p.depth), wb = model.window(left: true, level: q.depth)
                if visible(a, in: wa, level: p.depth), visible(b, in: wb, level: q.depth), model.linkMode != .selected || lit {
                    out.append(Link(id: "L\(p.id)-\(q.id)",
                                    from: CGPoint(x: wa.minX + a.maxX + 3, y: wa.minY + a.midY),
                                    to: CGPoint(x: wb.minX + b.minX - 3, y: wb.minY + b.midY), lit: lit,
                                    colors: (SelfWorkStyle.tint(p.depth, left: true), SelfWorkStyle.tint(q.depth, left: true))))
                }
            }
            // On the right, a choice to what it stands on.
            if p.inPlus, let id = p.plusDeeperID, let q = store.program(id), q.inPlus,
               q.depth == p.depth + 1, model.passes(q.center), model.inSphere(q),
               let a = model.rightRows[p.id], let b = model.rightRows[q.id] {
                let lit = model.selected == p.id || model.selected == q.id
                let wa = model.window(left: false, level: p.depth), wb = model.window(left: false, level: q.depth)
                if visible(a, in: wa, level: p.depth), visible(b, in: wb, level: q.depth), model.linkMode != .selected || lit {
                    out.append(Link(id: "R\(p.id)-\(q.id)",
                                    from: CGPoint(x: wb.minX + b.maxX + 3, y: wb.minY + b.midY),
                                    to: CGPoint(x: wa.minX + a.minX - 3, y: wa.minY + a.midY), lit: lit,
                                    colors: (SelfWorkStyle.tint(q.depth, left: false), SelfWorkStyle.tint(p.depth, left: false))))
                }
            }
        }
        return out
    }

    var body: some View {
        let links = self.links
        TimelineView(.animation(minimumInterval: 1 / 30, paused: links.isEmpty || !model.sides)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { canvas, _ in
                for link in links {
                    let path = Self.curve(link.from, link.to)
                    let shading = GraphicsContext.Shading.linearGradient(
                        Gradient(colors: [link.colors.0, link.colors.1]), startPoint: link.from, endPoint: link.to)
                    let strong = model.linkMode == .selected || link.lit
                    let k = CGFloat(link.from.y * 0.013)
                    func draw(_ strand: Path, width: CGFloat, opacity: Double, glow: CGFloat) {
                        var g = canvas
                        g.addFilter(.blur(radius: glow))
                        g.opacity = opacity * 0.55
                        g.stroke(strand, with: shading, lineWidth: width + 2.5)
                        var l = canvas
                        l.opacity = opacity
                        l.stroke(strand, with: shading, lineWidth: width)
                    }
                    let scale = strong ? 1.0 : 0.6
                    let play = CGFloat(max(0, min(100, playAmount))) / 100
                    let drift = Self.float(link.from, link.to, play: play, seed: k, time: t)
                    let lively = 1 + 0.6 * play
                    if style == SelfWorkLinkStyle.plasma.rawValue {
                        // A living arc: two restless strands, flickering like plasma.
                        draw(Self.plasma(link.from, link.to, amp: 6, seed: k, time: t, drift: drift), width: 1.0, opacity: 0.85 * scale, glow: 5)
                        draw(Self.plasma(link.from, link.to, amp: 4, seed: k + 4, time: t * 1.3, drift: drift), width: 0.6, opacity: 0.45 * scale, glow: 3)
                    } else {
                        if style == SelfWorkLinkStyle.dust.rawValue {
                            Self.starDust(canvas, link.from, link.to, seed: k, time: t, strength: scale, drift: drift)
                        }
                        // Three fine threads of different pace, braiding as they flow.
                        let T = CGFloat(t)
                        let breath = 0.85 + 0.15 * sin(T * 0.9 + k)
                        draw(Self.wave(link.from, link.to, amp: 7 * breath * lively, waves: 4, phase: 0.2 + T * 1.6, drift: drift), width: 0.8, opacity: 0.55 * scale, glow: 4)
                        draw(Self.wave(link.from, link.to, amp: 5 * breath * lively, waves: 6, phase: 2.2 + T * 2.1, drift: drift), width: 0.8, opacity: 0.55 * scale, glow: 4)
                        draw(Self.wave(link.from, link.to, amp: 3 * breath * lively, waves: 9, phase: 4.1 + T * 2.7, drift: drift), width: 0.9, opacity: 0.7 * scale, glow: 4)
                    }
                    _ = path
                    // Ends.
                    for (point, color) in [(link.from, link.colors.0), (link.to, link.colors.1)] {
                        let dot = Path(ellipseIn: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
                        canvas.fill(dot, with: .color(color.opacity(strong ? 1 : 0.7)))
                    }
                }
            }
        }
        .opacity(model.sides ? 1 : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A point on the curve and the direction across it there.
    static func along(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> (CGPoint, CGPoint) {
        let pull = max(60, abs(b.x - a.x) * 0.42)
        let c1 = CGPoint(x: a.x + pull, y: a.y), c2 = CGPoint(x: b.x - pull, y: b.y)
        let u = 1 - t
        let p = CGPoint(x: u * u * u * a.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * b.x,
                        y: u * u * u * a.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * b.y)
        let d = CGPoint(x: 3 * u * u * (c1.x - a.x) + 6 * u * t * (c2.x - c1.x) + 3 * t * t * (b.x - c2.x),
                        y: 3 * u * u * (c1.y - a.y) + 6 * u * t * (c2.y - c1.y) + 3 * t * t * (b.y - c2.y))
        let length = max(0.001, (d.x * d.x + d.y * d.y).squareRoot())
        return (p, CGPoint(x: -d.y / length, y: d.x / length))
    }

    /// Faint specks of light that come and go around a link, drifting a little.
    static func starDust(_ canvas: GraphicsContext, _ a: CGPoint, _ b: CGPoint, seed: CGFloat, time: Double, strength: Double,
                         drift: (CGFloat) -> CGFloat) {
        var add = canvas
        add.blendMode = .plusLighter
        let count = max(10, Int(abs(b.x - a.x) / 45))
        for i in 0..<count {
            let x = CGFloat(i)
            let r1 = abs(sin(x * 12.9898 + seed * 4.1)), r2 = abs(sin(x * 78.233 + seed)), r3 = abs(sin(x * 37.719 + seed * 2.3))
            let life = 2.6 + Double(r2) * 2.8
            let age = CGFloat((time / life + Double(r1)).truncatingRemainder(dividingBy: 1))
            let at = 0.06 + 0.88 * r3
            let (p, n) = along(a, b, at)
            let side = (r1 - 0.5) * 16 + drift(at)
            let q = CGPoint(x: p.x + n.x * side, y: p.y + n.y * side + age * 6 - 3)
            let twinkle = 0.55 + 0.45 * sin(CGFloat(time) * (2 + r2 * 4) + x)
            let opacity = Double(sin(.pi * age) * twinkle) * 0.55 * strength
            let r: CGFloat = 0.5 + 0.8 * r2
            var glow = add
            glow.addFilter(.blur(radius: 1.6))
            glow.opacity = opacity
            glow.fill(Path(ellipseIn: CGRect(x: q.x - r * 2, y: q.y - r * 2, width: r * 4, height: r * 4)),
                      with: .color(r3 < 0.5 ? SelfWorkStyle.red : SelfWorkStyle.green))
            var dot = add
            dot.opacity = opacity
            dot.fill(Path(ellipseIn: CGRect(x: q.x - r / 2, y: q.y - r / 2, width: r, height: r)), with: .color(.white))
        }
    }

    /// How the whole link floats: still with play 0, a slow wave that drifts
    /// and plays along it as play grows; the ends stay at their rows.
    static func float(_ a: CGPoint, _ b: CGPoint, play: CGFloat, seed: CGFloat, time: Double) -> (CGFloat) -> CGFloat {
        guard play > 0 else { return { _ in 0 } }
        let T = CGFloat(time)
        let size = play * min(30, abs(b.x - a.x) * 0.026)
        return { t in
            let envelope = pow(sin(.pi * t), 1.3)
            let slow = sin(2 * .pi * 1.15 * t - T * 0.75 + seed)
            let quick = sin(2 * .pi * 2.4 * t + T * 1.2 + seed * 2)
            return size * envelope * (0.65 * slow + 0.35 * quick)
        }
    }

    /// The curve with a wave running along it, still at both ends.
    static func wave(_ a: CGPoint, _ b: CGPoint, amp: CGFloat, waves: CGFloat, phase: CGFloat,
                     drift: (CGFloat) -> CGFloat) -> Path {
        offsetCurve(a, b) { t in sin(2 * .pi * waves * t - phase) * amp * pow(sin(.pi * t), 0.9) + drift(t) }
    }

    /// The curve shaken by layered ripples that move at their own pace.
    static func plasma(_ a: CGPoint, _ b: CGPoint, amp: CGFloat, seed: CGFloat, time: Double,
                       drift: (CGFloat) -> CGFloat) -> Path {
        let T = CGFloat(time)
        return offsetCurve(a, b) { t in
            let x = t * 3
            let n = sin(x * 12.9898 + T * 3.1 + seed) * 0.5
                + sin(x * 31.4 - T * 4.7 + seed * 2.1) * 0.3
                + sin(x * 77.7 + T * 7.3 + seed * 3.7) * 0.2
            return n * amp * pow(sin(.pi * t), 0.7) + drift(t)
        }
    }

    private static func offsetCurve(_ a: CGPoint, _ b: CGPoint, _ offset: (CGFloat) -> CGFloat) -> Path {
        var path = Path()
        let steps = max(60, Int(abs(b.x - a.x) / 6))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let (p, n) = along(a, b, t)
            let o = offset(t)
            let q = CGPoint(x: p.x + n.x * o, y: p.y + n.y * o)
            if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        return path
    }

    /// Leaves the program level, bends across, arrives level at its plus.
    static func curve(_ a: CGPoint, _ b: CGPoint) -> Path {
        var path = Path()
        let pull = max(60, abs(b.x - a.x) * 0.42)
        path.move(to: a)
        path.addCurve(to: b, control1: CGPoint(x: a.x + pull, y: a.y), control2: CGPoint(x: b.x - pull, y: b.y))
        return path
    }
}

// MARK: - Columns

/// A column's glass, the side panel's own: matte or glossy as chosen, black
/// at its screen edge and clearer outward, rounded on the side facing the
/// screen, the rim on that side only.
struct SelfWorkColumnShape: View {
    /// The flat side: at the left edge, at the right, or none.
    let leftFlat: Bool
    let rightFlat: Bool
    @AppStorage(DefaultsKey.edgeDockRimStrength) private var rimStrength = 100.0
    @AppStorage(DefaultsKey.glassTransparency) private var transparency = GlassTransparency.medium.rawValue
    @AppStorage(DefaultsKey.glassStyle) private var glassStyle = GlassStyle.matte.rawValue
    private var glossy: Bool { glassStyle == GlassStyle.glossy.rawValue }
    /// Its black side: the screen edge it stands at.
    private var edge: UnitPoint { leftFlat ? .leading : .trailing }
    private var outward: UnitPoint { leftFlat ? .trailing : .leading }

    /// At a screen edge it meets it as the calendar's page does, with soft
    /// shoulders above and below; standing beside the other column, its
    /// corners on the open side are simply round.
    private var atEdge: Bool { leftFlat != rightFlat }

    var body: some View {
        let shape: AnyShape = atEdge
            ? AnyShape(SelfWorkEdgeShape(atLeft: leftFlat))
            : AnyShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        let stops = (GlassTransparency(rawValue: transparency) ?? .medium).pageTint(glossy: glossy)
        ZStack {
            glass(shape)
            if atEdge {
                shape.fill(LinearGradient(stops: stops, startPoint: edge, endPoint: outward))
            } else {
                // Away from any edge: evenly clear, as the other column's open side.
                shape.fill(stops.last?.color ?? .black.opacity(0.3))
            }
            shine(shape)
            // The rim follows only the rounded side, none along the screen edge.
            if atEdge {
                SelfWorkEdgeShape(atLeft: leftFlat, closed: false)
                    .stroke(Color.white.opacity(0.14 * rimStrength / 100), lineWidth: 1)
            } else {
                shape.stroke(Color.white.opacity(0.14 * rimStrength / 100), lineWidth: 1)
            }
        }
    }

    @ViewBuilder private func glass(_ shape: AnyShape) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            if glossy {
                Color.clear.glassEffect(.clear, in: shape)
                    .environment(\.appearsActive, true)
                    .materialActiveAppearance(.active)
            } else {
                Color.clear.glassEffect(.regular, in: shape)
            }
        } else {
            shape.fill(.ultraThinMaterial)
        }
#else
        shape.fill(.ultraThinMaterial)
#endif
    }

    @ViewBuilder private func shine(_ shape: AnyShape) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *), glossy {
            let recipe = { var r = OMGlassRecipe.glossyLight; r.trim = 0.72; return r }()
            OMGlassSurface(recipe: recipe, shape: GlassOutline(base: shape), includesBase: false,
                           rimScale: 0, bottomGlowScale: 0.3, cornerGlareScale: 0, glareScale: 0.35)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.12),
                                           .init(color: .black, location: 0.5), .init(color: .black, location: 1)],
                                   startPoint: edge, endPoint: outward)
                }
                .allowsHitTesting(false)
        }
#endif
    }
}

/// A column against a screen edge, drawn as the side panel's page: the edge
/// runs its full height; above and below, a soft shoulder curves in from it
/// and a round corner turns down the open side.
struct SelfWorkEdgeShape: Shape {
    /// Against the left edge (else the right).
    var atLeft: Bool
    /// Open, the outline skips its side along the screen edge.
    var closed = true

    static let shoulder: CGFloat = 28
    static let corner: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 1, rect.height > 1 else { return path }
        var s = Self.shoulder, r = Self.corner
        if s + r > rect.width { let f = rect.width / (s + r); s *= f; r *= f }
        if s + r > rect.height / 2 { let f = (rect.height / 2) / (s + r); s *= f; r *= f }
        let c: CGFloat = 0.5523
        let right = rect.maxX, left = rect.minX, top = rect.minY, bottom = rect.maxY
        // Drawn against the right edge; mirrored for the left.
        func x(_ v: CGFloat) -> CGFloat { atLeft ? left + right - v : v }
        func p(_ px: CGFloat, _ py: CGFloat) -> CGPoint { CGPoint(x: x(px), y: py) }
        path.move(to: p(right, top))
        path.addCurve(to: p(right - s, top + s), control1: p(right, top + c * s), control2: p(right - s + c * s, top + s))
        path.addLine(to: p(left + r, top + s))
        path.addCurve(to: p(left, top + s + r), control1: p(left + r - c * r, top + s), control2: p(left, top + s + r - c * r))
        path.addLine(to: p(left, bottom - s - r))
        path.addCurve(to: p(left + r, bottom - s), control1: p(left, bottom - s - r + c * r), control2: p(left + r - c * r, bottom - s))
        path.addLine(to: p(right - s, bottom - s))
        path.addCurve(to: p(right, bottom), control1: p(right - s + c * s, bottom - s), control2: p(right, bottom - c * s))
        if closed { path.closeSubpath() }
        return path
    }
}

private let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

private struct SelfWorkHeader<Trailing: View>: View {
    let tint: Color
    let title: String
    var note: String = ""
    @ViewBuilder let trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 8, height: 8).shadow(color: tint.opacity(0.9), radius: 4)
            Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(.white)
                .lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            if !note.isEmpty {
                Text(note).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).lineLimit(1)
            }
            trailing().foregroundStyle(.white)
        }
    }
}

/// A row as a capsule, its rim the column's colour fading off to the right.
private struct SelfWorkCapsule: ViewModifier {
    let tint: Color
    var dim = false
    var lit = false
    func body(content: Content) -> some View {
        content
            .padding(.leading, 13).padding(.trailing, 6)
            .frame(height: SelfWorkRow.height)
            .background(Capsule().fill(.white.opacity(lit ? 0.11 : dim ? 0.03 : 0.07)))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [tint.opacity(dim ? 0.12 : lit ? 0.6 : 0.38), .white.opacity(0.05)],
                                                           startPoint: .leading, endPoint: .trailing), lineWidth: 0.8))
            .contentShape(Capsule())
    }
}

/// A practice with actions: an orange arc for those done today, the circle
/// filled once all are.
private struct SelfWorkProgress: View {
    let done: Int
    let total: Int
    let help: String
    let action: () -> Void
    var body: some View {
        let all = total > 0 && done >= total
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.white.opacity(all ? 0 : 0.2), lineWidth: 2)
                if !all, done > 0 {
                    Circle().trim(from: 0, to: CGFloat(done) / CGFloat(total))
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1)
                }
                if all {
                    Circle().fill(Color.orange)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                } else {
                    Text("\(done)/\(total)").font(.system(size: 8, weight: .bold)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(width: 26, height: 26)
            .shadow(color: all ? .orange.opacity(0.5) : .clear, radius: 5)
            .contentShape(Circle())
            .animation(.easeInOut(duration: 0.25), value: done)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Done today: the same circle, filled orange; never larger.
private struct SelfWorkCheck: View {
    let done: Bool
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(done ? Color.black : Color.white.opacity(0.6))
                .frame(width: 26, height: 26)
                .background(Circle().fill(done ? Color.orange : .clear))
                .overlay(Circle().strokeBorder(done ? Color.orange : .white.opacity(0.3), lineWidth: 1.2))
                .shadow(color: done ? .orange.opacity(0.5) : .clear, radius: 5)
                .contentShape(Circle())
                .animation(.easeInOut(duration: 0.2), value: done)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct SelfWorkRoundButton: View {
    let symbol: String
    var filled = false
    var size: CGFloat = 26
    var help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size > 26 ? 12.5 : 11, weight: .bold))
                .foregroundStyle(filled ? .black : .white.opacity(0.85))
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? .white : .white.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: size / 2))
        .help(help)
    }
}

/// Level tabs in a column's head: 1 reactions, 2 beliefs, 3 root; the open
/// ones lit. A click opens down to that level; on the deepest open, closes it.
private struct SelfLayerDots: View {
    @ObservedObject var model: SelfWorkModel
    let left: Bool
    let ru: Bool
    var size: CGFloat = 20
    /// Beside the island they serve both sides: white glass, not a side's colour.
    var neutral = false
    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...3, id: \.self) { n in
                if n > 1 {
                    Capsule().fill(n <= model.depth ? (neutral ? .white.opacity(0.32) : SelfWorkStyle.tint(n, left: left).opacity(0.5))
                                                    : .white.opacity(0.14))
                        .frame(width: 6, height: 1.5)
                }
                dot(n)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.depth)
    }

    private func dot(_ n: Int) -> some View {
        let on = n <= model.depth
        let tint = SelfWorkStyle.tint(n, left: left)
        return Button {
            SelfWorkService.shared.setDepth(n == model.depth && n > 1 ? n - 1 : n)
        } label: {
            Text("\(n)").font(.system(size: size / 2, weight: .bold)).monospacedDigit()
                .foregroundStyle(on ? Color.white : .white.opacity(0.5))
                .frame(width: size, height: size)
                .background(Circle().fill(on ? (neutral ? .white.opacity(0.2) : tint.opacity(0.5)) : .white.opacity(0.06)))
                .overlay(Circle().strokeBorder(.white.opacity(on ? 0.24 : 0.14), lineWidth: 0.8))
                .shadow(color: on && !neutral ? tint.opacity(0.4) : .clear, radius: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("\(n) · \(SelfLevels.name(n, ru))")
    }
}

/// Which levels stay open in full while a deeper one is open; the deepest
/// open is always in full.
private struct SelfPinButton: View {
    @ObservedObject var model: SelfWorkModel
    let ru: Bool
    private var items: [NotchMenuItem] {
        [NotchMenuItem(title: ru ? "Держать раскрытыми:" : "Keep open:", enabled: false)]
        + (1...2).map { n in
            NotchMenuItem(title: "\(n) · \(SelfLevels.name(n, ru))", checked: model.pinned.contains(n)) {
                SelfWorkService.shared.togglePin(n)
            }
        }
        + [NotchMenuItem(title: ru ? "3 · Корень — всегда раскрыт" : "3 · Root — always open", enabled: false)]
    }
    var body: some View {
        NotchMenuButton(title: ru ? "Закрепить" : "Pin", items: items, cornerRadius: 13) {
            Image(systemName: model.pinned.isEmpty ? "pin" : "pin.fill")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 26, height: 26)
                .background(Circle().fill(.white.opacity(model.pinned.isEmpty ? 0.08 : 0.16)))
                .contentShape(Circle())
        }
        .help(ru ? "Закрепить уровни: остаются раскрытыми, когда открыт более глубокий"
                 : "Pin levels: they stay open in full while a deeper one is open")
    }
}

/// The eye: every line, only the chosen one, or none.
private struct SelfLinksButton: View {
    @ObservedObject var model: SelfWorkModel
    let ru: Bool
    private var items: [NotchMenuItem] {
        let service = SelfWorkService.shared
        return [NotchMenuItem(title: ru ? "Показывать все связи" : "Show every link", checked: model.linkMode == .all,
                              symbol: "point.3.connected.trianglepath.dotted") { service.setLinks(.all) },
                NotchMenuItem(title: ru ? "Только выбранную" : "Only the chosen one", checked: model.linkMode == .selected,
                              symbol: "point.topleft.down.to.point.bottomright.curvepath") { service.setLinks(.selected) },
                .separator,
                NotchMenuItem(title: ru ? "Скрыть связи" : "Hide links", checked: model.linkMode == .off,
                              symbol: "eye.slash") { service.setLinks(.off) }]
    }
    var body: some View {
        NotchMenuButton(title: ru ? "Связи" : "Links", items: items, cornerRadius: 13) {
            Image(systemName: model.linkMode == .off ? "eye.slash" : "eye")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 26, height: 26)
                .background(Circle().fill(.white.opacity(model.linkMode == .off ? 0.08 : 0.16)))
                .contentShape(Circle())
        }
        .help(ru ? "Связи между программой и её плюсом" : "Lines between a program and its plus")
    }
}

// MARK: - Beside the island

final class SelfIslandModel: ObservableObject {
    @Published var shown = false
    /// The island opened over it: it steps aside until the island closes.
    @Published var covered = false
    @Published var height: CGFloat = 32
    /// The dark place between the two groups: over the camera when the
    /// island hangs from the top edge.
    @Published var middle: CGFloat = 40
    var floats = true
    /// Each group's measured width: the levels left (true), the rest right.
    var widths: [Bool: CGFloat] = [true: 120, false: 94]
    /// The island's own faint rim: its strength, as set for it; none where it has none.
    var rim: CGFloat = 0
    /// A button: 8 points shorter than the island, 4 clear above and below.
    var button: CGFloat { max(18, min(28, height - 8)) }
    /// Inside the ends as far as above and below, so the end buttons sit
    /// as round in them as the island's own corners.
    var pad: CGFloat { (height - button) / 2 }
    /// 3.5 points taller than the island at rest, growing down from its top.
    static let extra: CGFloat = 3.5
}

/// While self-work is open, the Dynamic Island widens into one capsule with
/// its controls: the levels and the pin on the left, the centres, the way
/// and the links on the right, its dark middle between them. It lies over
/// the island at the island's height and steps aside while the island is open.
final class SelfIslandControls {
    static let shared = SelfIslandControls()
    let island = SelfIslandModel()
    private var panel: NSPanel?
    private var timer: Timer?
    private var screen: NSScreen?

    func show(model: SelfWorkModel, on screen: NSScreen) {
        timer?.invalidate()
        panel?.orderOut(nil)
        self.screen = screen
        let geometry = NotchService.shared.geometry
        island.floats = geometry.floats
        island.rim = geometry.floats && NotchProXDRFit.current() != nil ? 0.18 * NotchProXDRFit.rimStrength() : 0
        island.height = anchor().height
        // Hanging from the top edge, the middle keeps clear of the camera
        // and covers the island drawn there.
        island.middle = geometry.floats ? (model.avatar ? 14 : 40) : max(40, geometry.restingSize(showsContent: false).width + 8)
        island.shown = false
        island.covered = false
        // Near their size before they measure themselves.
        island.widths = model.avatar ? [true: OwnIslandWay.width, false: 130] : [true: model.layersOn ? 120 : 28, false: model.layersOn ? 94 : 61]
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Over the island's own window.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: SelfIslandBar(model: model, island: island))
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel
        place()
        follow()
        panel.orderFrontRegardless()
        DispatchQueue.main.async { [island] in
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { island.shown = true }
        }
        // The island opened, or a notice on it: step aside.
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.follow() }
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        guard let panel else { return }
        self.panel = nil
        withAnimation(.spring(response: 0.3, dampingFraction: 1)) { island.shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { panel.orderOut(nil) }
    }

    /// A group measured itself.
    func measured(left: Bool, _ width: CGFloat) {
        guard abs((island.widths[left] ?? 0) - width) >= 0.5 else { return }
        island.widths[left] = width
        place()
    }

    /// The island stands on this screen.
    static func available(on screen: NSScreen) -> Bool {
        let geometry = NotchService.shared.geometry
        let resting = geometry.restingSize(showsContent: false)
        return geometry.screen == screen.frame && resting.width > 0 && resting.height > 0
    }

    /// The island's resting place on this screen, in screen coordinates.
    private func anchor() -> CGRect {
        let geometry = NotchService.shared.geometry
        guard let frame = screen?.frame ?? NSScreen.main?.frame else { return .zero }
        let resting = geometry.restingSize(showsContent: false)
        guard geometry.screen == frame, resting.width > 0, resting.height > 0 else {
            return CGRect(x: frame.midX - 100, y: frame.maxY - 32, width: 200, height: 32)
        }
        let top = geometry.floats ? geometry.floatingDrop : 0
        let height = resting.height + SelfIslandModel.extra
        return CGRect(x: frame.midX - resting.width / 2, y: frame.maxY - top - height,
                      width: resting.width, height: height)
    }

    private func place() {
        guard let panel else { return }
        let rect = anchor()
        let lw = island.widths[true] ?? 0, rw = island.widths[false] ?? 0
        let pad = island.pad
        let width = pad * 2 + lw + island.middle + rw
        // A capsule floating below the menu bar centres as a whole; hanging
        // from the top edge, its middle stays over the camera.
        let x = island.floats ? rect.midX - width / 2 : rect.midX - island.middle / 2 - lw - pad
        let target = CGRect(x: x, y: rect.minY, width: width, height: rect.height)
        if panel.frame.integral != target.integral { panel.setFrame(target, display: true) }
        if abs(island.height - rect.height) >= 0.5 { island.height = rect.height }
    }

    private func follow() {
        let service = NotchService.shared
        let open = service.expanded || service.notice != nil
        guard open != island.covered else { return }
        withAnimation(.easeInOut(duration: 0.2)) { island.covered = open }
        panel?.ignoresMouseEvents = open
    }
}

/// The widened island: black as it is, with its faint rim.
private struct SelfIslandBar: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject var island: SelfIslandModel
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.selfWorkLinkStyle) private var linkStyle = SelfWorkLinkStyle.threads.rawValue
    private var ru: Bool { l10n.language == .ru }

    var body: some View {
        let h = island.height
        let b = island.button
        let shape = UnevenRoundedRectangle(topLeadingRadius: island.floats ? h / 2 : 0, bottomLeadingRadius: h / 2,
                                           bottomTrailingRadius: h / 2, topTrailingRadius: island.floats ? h / 2 : 0,
                                           style: .continuous)
        let out = !island.shown || island.covered
        HStack(spacing: 0) {
            group(left: true) {
                if model.avatar {
                    OwnIslandWay(size: b, ru: ru)
                } else if model.layersOn {
                    SelfLayerDots(model: model, left: true, ru: ru, size: b - 2, neutral: true)
                    fit(SelfPinButton(model: model, ru: ru), b)
                } else {
                    fit(SelfCenterFilterButton(model: model, ru: ru), b)
                }
            }
            Color.clear.frame(width: island.middle, height: 1)
            group(left: false) {
                if model.avatar {
                    OwnIslandShare(size: b, ru: ru)
                } else {
                    if model.layersOn { fit(SelfCenterFilterButton(model: model, ru: ru), b) }
                    fit(JourneyChip(ru: ru), b)
                    if linkStyle != SelfWorkLinkStyle.none.rawValue { fit(SelfLinksButton(model: model, ru: ru), b) }
                }
            }
        }
        .padding(.horizontal, island.pad)
        .frame(height: h)
        .background(shape.fill(.black))
        // The island's rim: its 1.5-point line shows only its inner half.
        .overlay(shape.strokeBorder(.white.opacity(island.rim), lineWidth: 0.75))
        .fixedSize()
        // Out of the island and back into it.
        .scaleEffect(x: out ? 0.3 : 1, y: out ? 0.85 : 1, anchor: .center)
        .opacity(out ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }

    private func group<C: View>(left: Bool, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 5) { content() }
            .fixedSize()
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { report(left, g.size.width) }
                    .onChange(of: g.size.width) { _, w in report(left, w) }
            })
    }

    /// A 26-point control drawn at the island's button size.
    private func fit<V: View>(_ view: V, _ b: CGFloat) -> some View {
        view.scaleEffect(b / 26).frame(width: b, height: b)
    }

    private func report(_ left: Bool, _ width: CGFloat) {
        DispatchQueue.main.async { SelfIslandControls.shared.measured(left: left, width) }
    }
}

/// A level folded while a deeper one is open: a narrow spine with its
/// number and name and a dot for each row in its centre's colour. Threads
/// run from the dots; a dot tells its words and lights its chain; a click on
/// the spine pins the level open.
private struct SelfLevelSpine: View {
    @ObservedObject var model: SelfWorkModel
    let level: Int
    let left: Bool
    let programs: [SelfProgram]
    let ru: Bool

    var body: some View {
        let tint = SelfWorkStyle.tint(level, left: left)
        let open = model.sides && (level == 1 || model.depth >= level)
        VStack(spacing: 10) {
            Text("\(level)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(tint.opacity(0.5)))
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                .shadow(color: tint.opacity(0.45), radius: 4)
            Text(SelfLevels.name(level, ru).uppercased())
                .font(.system(size: 9.5, weight: .bold)).tracking(1.2).foregroundStyle(tint.opacity(0.85))
                .fixedSize().rotationEffect(.degrees(left ? -90 : 90))
                .frame(width: 20, height: 92)
            VStack(spacing: 12) {
                ForEach(programs) { SelfSpineDot(model: model, program: $0, left: left, level: level) }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, level == 1 ? 18 + SelfWorkEdgeShape.shoulder : SelfLevelLayout.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background(chrome)
        .contentShape(Rectangle())
        .onTapGesture { SelfWorkService.shared.togglePin(level) }
        .help(ru ? "\(level) · \(SelfLevels.name(level, ru)) — нажмите, чтобы закрепить раскрытым"
                 : "\(level) · \(SelfLevels.name(level, ru)) — click to pin it open")
        .opacity(open ? 1 : 0)
        .offset(x: level > 1 || model.sides ? 0 : (left ? -SelfWorkService.width : SelfWorkService.width))
    }

    @ViewBuilder private var chrome: some View {
        if level == 1 {
            SelfWorkColumnShape(leftFlat: left, rightFlat: !left)
        } else {
            ZStack {
                SelfWorkColumnShape(leftFlat: false, rightFlat: false)
                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.black.opacity(level == 2 ? 0.06 : 0.12))
            }
        }
    }
}

/// A row folded into a spine: its centre's dot, dimmer once turned to the plus.
private struct SelfSpineDot: View {
    @ObservedObject var model: SelfWorkModel
    let program: SelfProgram
    let left: Bool
    let level: Int

    var body: some View {
        let color = SelfCenter.of(program.center)?.color ?? .white.opacity(0.4)
        let lit = model.selected == program.id
        let turned = left && program.positive != nil
        Circle().fill(color.opacity(turned ? 0.45 : 1))
            .frame(width: lit ? 10 : 8, height: lit ? 10 : 8)
            .overlay(Circle().strokeBorder(.white.opacity(lit ? 0.9 : 0), lineWidth: 1.2))
            .shadow(color: color.opacity(0.7), radius: lit ? 5 : 2)
            .reportsFrame(program.id, left: left, level: level, model: model)
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
            .onHover { model.hover(program.id, $0) }
            .onTapGesture { model.pick(program.id) }
            .help(left ? program.negative : (program.positive ?? ""))
            .animation(.easeOut(duration: 0.15), value: lit)
    }
}

/// A level window's head: its number, name and count, + and ×; under it,
/// what the level holds.
private struct SelfLevelHeader: View {
    let level: Int
    let left: Bool
    let count: Int
    let ru: Bool
    let add: () -> Void
    let close: () -> Void
    var body: some View {
        let tint = SelfWorkStyle.tint(level, left: left)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(level)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(tint.opacity(0.5)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                    .shadow(color: tint.opacity(0.45), radius: 4)
                Text(SelfLevels.name(level, ru)).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 4)
                if count > 0 {
                    Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42))
                }
                SelfWorkRoundButton(symbol: "plus", help: ru ? "Добавить" : "Add", action: add)
                SelfWorkRoundButton(symbol: "xmark", help: ru ? "Закрыть этот уровень" : "Close this level", action: close)
            }
            .frame(height: 26)
            Text(SelfLevels.hint(level, left: left, ru))
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.42)).lineLimit(1)
                .frame(height: 14)
        }
    }
}

/// A level window: an island of the same glass, a little darker the deeper
/// it goes, sliding out from its column.
private struct SelfLevelChrome: ViewModifier {
    @ObservedObject var model: SelfWorkModel
    let level: Int
    let left: Bool
    func body(content: Content) -> some View {
        let open = model.sides && model.depth >= level
        content
            .padding(SelfLevelLayout.pad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(ZStack {
                SelfWorkColumnShape(leftFlat: false, rightFlat: false)
                RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.black.opacity(level == 2 ? 0.06 : 0.12))
            })
            .opacity(open ? 1 : 0)
            .scaleEffect(open ? 1 : 0.97)
            .offset(x: open ? 0 : (left ? -26 : 26))
    }
}

/// The red column: what holds one back.
private struct SelfWorkNegativeColumn: View {
    @ObservedObject var model: SelfWorkModel
    let atLeftEdge: Bool
    /// 1 the column at the edge; 2 and 3 the level windows beside it.
    var level = 1
    @ObservedObject private var store = SelfStore.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var adding = false
    @State private var editing: UUID?
    @State private var draft = ""
    @State private var draftCenter: Int?
    @FocusState private var focused: Bool
    private var ru: Bool { l10n.language == .ru }
    private var red: Color { SelfWorkStyle.tint(level, left: true) }
    /// This level's programs; all of them with the tabs off.
    private var list: [SelfProgram] { store.releasing.filter { (!model.byLevel || $0.depth == level) && model.inSphere($0) } }
    private var open: Bool { model.sides && (level == 1 || model.depth >= level) }
    private var note: String {
        let n = list.filter { $0.positive == nil && model.passes($0.center) }.count
        return ru ? "\(n) в работе" : "\(n) to work on"
    }

    @ViewBuilder private var header: some View {
        if level == 1 {
            SelfWorkHeader(tint: red, title: ru ? "Отпускаю" : "Letting go",
                           note: list.isEmpty || model.layersOn ? "" : note) {
                HStack(spacing: 6) {
                    if model.controlsInWindows {
                        if model.layersOn {
                            SelfLayerDots(model: model, left: true, ru: ru)
                            SelfPinButton(model: model, ru: ru)
                        }
                        SelfCenterFilterButton(model: model, ru: ru)
                    }
                    SelfWorkRoundButton(symbol: "plus", help: ru ? "Добавить программу" : "Add a program") { start(nil) }
                }
            }
        } else {
            SelfLevelHeader(level: level, left: true, count: list.count, ru: ru,
                            add: { start(nil) }, close: { SelfWorkService.shared.setDepth(level - 1) })
        }
    }

    var body: some View {
        if model.isSpine(level) {
            SelfLevelSpine(model: model, level: level, left: true, programs: list.filter { model.passes($0.center) }, ru: ru)
        } else if level == 1 {
            stack
                .padding(.leading, atLeftEdge ? 16 : 18)
                .padding(.trailing, 18)
                // Below and above the shoulders at an edge.
                .padding(.vertical, 18 + SelfWorkEdgeShape.shoulder)
                // Beside the green column it stands as tall as that one's body,
                // between its shoulders, a thin line parting the two.
                .background(SelfWorkColumnShape(leftFlat: atLeftEdge, rightFlat: false)
                    .padding(.vertical, atLeftEdge ? 0 : SelfWorkEdgeShape.shoulder))
                .offset(x: model.sides ? 0 : (atLeftEdge ? -SelfWorkService.width : SelfWorkService.width * 2))
                .opacity(model.sides ? 1 : 0)
        } else {
            stack.modifier(SelfLevelChrome(model: model, level: level, left: true))
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: SelfWorkRow.gap) {
                        ForEach(Array(selfEntries(list, model.shownCenter).enumerated()), id: \.element.id) { index, entry in
                            if let key = entry.label {
                                SelfGroupLabel(key: key, ru: ru).arrives(index, open)
                            } else if let program = entry.program {
                                if editing == program.id { editor } else { row(program).arrives(index, open) }
                            }
                        }
                        if adding { editor }
                        if !list.isEmpty, model.shownCenter != nil, !adding,
                           selfEntries(list, model.shownCenter).isEmpty {
                            Text(ru ? "В этом центре пока пусто" : "Nothing in this centre yet")
                                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                                .frame(maxWidth: .infinity).padding(.top, 30)
                        }
                        if list.isEmpty, !adding {
                            Text(level == 2 ? (ru ? "Что стоит за реакциями? Нажмите + или «…» у реакции → «Новая установка»"
                                                  : "What drives the reactions? Press + or … by a reaction")
                                 : level == 3 ? (ru ? "Что в самой глубине? Нажмите + или «…» у установки → «Новый корень»"
                                                    : "What lies deepest? Press + or … by a belief")
                                 : (ru ? "Запишите, что вы отпускаете: страх проявления, страх славы… Нажмите +"
                                       : "Write down what holds you back. Press +"))
                                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity).padding(.top, 30)
                        }
                    }
                    .measured { h in
                        guard level == 1 else { return }
                        model.leftContent = h; SelfWorkService.shared.contentChanged()
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: "\(adding)|\(editing?.uuidString ?? "")") { _, _ in
                    guard adding || editing != nil else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        withAnimation(.easeInOut(duration: 0.25)) { scroller.scrollTo("self-negative-editor", anchor: .bottom) }
                    }
                }
            }
        }
    }

    private func row(_ program: SelfProgram) -> some View {
        let turned = program.positive != nil
        let over = model.hovered == program.id
        return HStack(spacing: 6) {
            SelfCenterDot(center: program.center, ru: ru)
            Text(program.negative)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(turned ? 0.38 : 0.92))
                .strikethrough(turned, color: .white.opacity(0.3))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { model.pick(program.id) }
                .help(program.positive.map { "\(program.negative) → \($0)" } ?? program.negative)
            NotchMenuButton(title: ru ? "Ещё" : "More", items: menu(program), cornerRadius: 12) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 24, height: 26)
                    .contentShape(Rectangle())
            }
            .opacity(over ? 1 : 0)
            if turned {
                Image(systemName: "checkmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(SelfWorkStyle.green.opacity(0.6))
                    .frame(width: 26, height: 26)
                    .help(ru ? "Уже выбрано новое" : "Already chosen")
            } else if let choice = store.choice(of: program) {
                // Noticed against a choice: joined to it, let go of as it grows.
                Image(systemName: "link")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(SelfWorkStyle.green.opacity(0.7))
                    .frame(width: 26, height: 26)
                    .help(ru ? "Мешает выбору «\(choice.positive ?? "")»" : "Stands against “\(choice.positive ?? "")”")
            } else {
                SelfWorkRoundButton(symbol: "arrow.right",
                                    filled: model.converting == program.id,
                                    help: ru ? "Выбрать, кем быть вместо этого" : "Choose who to be instead") {
                    model.converting = program.id
                }
            }
        }
        .modifier(SelfWorkCapsule(tint: red, dim: turned, lit: model.selected == program.id))
        .onHover { model.hover(program.id, $0) }
        .reportsFrame(program.id, left: true, level: level, model: model)
    }

    private func menu(_ program: SelfProgram) -> [NotchMenuItem] {
        var items = [NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") { start(program) }]
        if let choice = store.choice(of: program) {
            items.append(NotchMenuItem(title: ru ? "Отвязать от «\(choice.positive ?? "")»" : "Unlink", symbol: "link.badge.plus") {
                store.unlink(program.id)
            })
        }
        if model.layersOn { items += levelItems(program) }
        items += [.separator]
        items += centerItems(program.center, ru: ru) { store.setCenter(program.id, $0) }
        items += [.separator,
                  NotchMenuItem(title: ru ? "Удалить" : "Delete", symbol: "trash") { confirmDelete(program) }]
        return items
    }

    /// What it comes from one level deeper, and moving it a level down or up.
    private func levelItems(_ program: SelfProgram) -> [NotchMenuItem] {
        let k = program.depth
        var items: [NotchMenuItem] = [.separator]
        if k < 3 {
            let deeper = store.releasing.filter { $0.depth == k + 1 }
            items.append(NotchMenuItem(title: k == 1 ? (ru ? "Из какой установки:" : "From which belief:")
                                                     : (ru ? "Из какого корня:" : "From which root:"), enabled: false))
            items += model.nearFirst(deeper).prefix(12).map { d in
                NotchMenuItem(title: d.negative, checked: program.deeperID == d.id) { store.setDeeper(program.id, d.id) }
            }
            items.append(NotchMenuItem(title: k == 1 ? (ru ? "Новая установка…" : "New belief…") : (ru ? "Новый корень…" : "New root…"),
                                       symbol: "plus") { askDeeper(program) })
            items.append(NotchMenuItem(title: ru ? "Перенести в «\(SelfLevels.name(k + 1, ru))»" : "Move to \(SelfLevels.name(k + 1, ru))",
                                       symbol: "arrow.down.right") {
                store.moveLevel(program.id, to: k + 1)
                SelfWorkService.shared.setDepth(max(model.depth, k + 1))
            })
        }
        if k > 1 {
            items.append(NotchMenuItem(title: ru ? "Вернуть в «\(SelfLevels.name(k - 1, ru))»" : "Back to \(SelfLevels.name(k - 1, ru))",
                                       symbol: "arrow.up.left") { store.moveLevel(program.id, to: k - 1) })
        }
        return items
    }

    /// Writes what lies one level deeper and joins it to this program.
    private func askDeeper(_ program: SelfProgram) {
        let next = program.depth + 1
        let alert = NSAlert()
        alert.messageText = next == 2 ? (ru ? "Какая установка стоит за «\(program.negative)»?" : "What belief drives “\(program.negative)”?")
                                      : (ru ? "Откуда идёт «\(program.negative)»?" : "Where does “\(program.negative)” come from?")
        alert.informativeText = ru ? "Появится в «\(SelfLevels.name(next, ru))», связанное нитью." : "It shows in \(SelfLevels.name(next, ru)), joined by a thread."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = next == 2 ? (ru ? "Например: меня осудят, если ошибусь" : "E.g. they will judge me")
                                            : (ru ? "Например: любовь нужно заслужить" : "E.g. love must be earned")
        alert.accessoryView = field
        alert.addButton(withTitle: ru ? "Добавить" : "Add")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.addDeeper(text, from: program.id)
        SelfWorkService.shared.setDepth(max(model.depth, next))
    }

    private func confirmDelete(_ program: SelfProgram) {
        let alert = NSAlert()
        alert.messageText = ru ? "Удалить «\(program.negative)»?" : "Delete “\(program.negative)”?"
        alert.informativeText = ru ? "Вместе с её плюсом, шкалой и шагом. Это нельзя отменить."
                                   : "With its plus, scale and step. This cannot be undone."
        alert.addButton(withTitle: ru ? "Удалить" : "Delete")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { store.delete(program.id) }
    }

    private func start(_ program: SelfProgram?) {
        draft = program?.negative ?? ""
        // A new one starts in the centre being shown.
        draftCenter = program?.center ?? model.centerFilter.flatMap { $0 == 0 ? nil : $0 }
        editing = program?.id
        adding = program == nil
        DispatchQueue.main.async { focused = true }
    }

    private func commit() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            if let editing {
                store.rename(editing, negative: text)
                store.setCenter(editing, draftCenter)
            } else {
                store.add(text, center: draftCenter, level: level)
            }
        }
        cancel()
    }

    private func cancel() { adding = false; editing = nil; draft = "" }

    private var editor: some View {
        VStack(alignment: .trailing, spacing: 8) {
            TextField(ru ? "Например: страх проявления" : "E.g. fear of being seen", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .focused($focused)
                .onSubmit(commit)
                .padding(8)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            SelfCenterPicker(selection: $draftCenter, ru: ru)
            HStack(spacing: 8) {
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button(action: commit) {
                    Text(ru ? "Сохранить" : "Save").font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.black).padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(.white.opacity(0.04), in: rowShape)
        .overlay(rowShape.strokeBorder(.white.opacity(0.3), lineWidth: 1))
        .id("self-negative-editor")
    }
}

/// The green column: what each program becomes, its practice for today and
/// its task.
private struct SelfWorkPositiveColumn: View {
    @AppStorage(DefaultsKey.selfWorkLinkStyle) private var linkStyle = SelfWorkLinkStyle.threads.rawValue
    @ObservedObject var model: SelfWorkModel
    /// 1 the column at the edge; 2 and 3 the level windows beside it.
    var level = 1
    let close: () -> Void
    @ObservedObject private var store = SelfStore.shared
    @ObservedObject private var tasks = TaskStore.shared
    @ObservedObject private var l10n = L10n.shared
    /// This level's choices; all of them with the tabs off.
    private var list: [SelfProgram] { store.inPlus.filter { (!model.byLevel || $0.depth == level) && model.inSphere($0) } }
    private var shownPlus: [SelfProgram] { list.filter { model.passes($0.center) } }
    private var open: Bool { model.sides && (level == 1 || model.depth >= level) }
    @ObservedObject private var own = OwnMandalaStore.shared
    /// The mandala's points that stand among the beliefs.
    private var held: Int { level == 2 && model.beliefsOwn ? own.mandala.beliefs(in: store.programs).filter { point in model.beliefSpheres.contains { $0.id == point.sphere } }.count : 0 }
    /// What waits here while other spheres are chosen.
    private var hidden: Int { store.inPlus.filter { (!model.byLevel || $0.depth == level) && !model.inSphere($0) }.count + (level == 2 && model.beliefsOwn ? own.mandala.beliefs(in: store.programs).count - held : 0) }
    /// The program being turned to the plus here, at this level.
    private var convertingHere: SelfProgram? {
        guard let id = model.converting, let program = store.program(id), !program.inPlus,
              model.level(program) == level else { return nil }
        return program
    }
    @State private var editing: UUID?
    @State private var draft = ""
    @State private var draftCenter: Int?
    @FocusState private var focused: Bool
    private var ru: Bool { l10n.language == .ru }
    private var green: Color { SelfWorkStyle.tint(level, left: false) }

    @ViewBuilder private var header: some View {
        if level == 1 {
            SelfWorkHeader(tint: green, title: ru ? "Выбираю" : "Choosing",
                           note: shownPlus.isEmpty || model.layersOn ? "" : (ru ? "\(shownPlus.filter { $0.isDone(on: store.today) }.count) из \(shownPlus.count) сегодня"
                                                              : "\(shownPlus.filter { $0.isDone(on: store.today) }.count) of \(shownPlus.count) today")) {
                HStack(spacing: 6) {
                    if model.controlsInWindows {
                        if model.layersOn { SelfLayerDots(model: model, left: false, ru: ru) }
                        JourneyChip(ru: ru)
                        if linkStyle != SelfWorkLinkStyle.none.rawValue { SelfLinksButton(model: model, ru: ru) }
                    }
                    SelfWorkRoundButton(symbol: "plus", help: ru ? "Выбрать новое — без того, что отпускаю" : "Choose something new") {
                        editing = nil
                        model.converting = store.addChoiceDraft()
                    }
                    SelfWorkRoundButton(symbol: "xmark", help: ru ? "Закрыть (Esc)" : "Close (Esc)", action: close)
                }
            }
        } else {
            SelfLevelHeader(level: level, left: false, count: list.count + held, ru: ru,
                            add: { editing = nil; model.converting = store.addChoiceDraft(level: level) },
                            close: { SelfWorkService.shared.setDepth(level - 1) })
        }
    }

    var body: some View {
        if model.isSpine(level) {
            SelfLevelSpine(model: model, level: level, left: false, programs: shownPlus, ru: ru)
        } else if level == 1 {
            stack
                .padding(.leading, 18)
                .padding(.trailing, 16)
                .padding(.vertical, 18 + SelfWorkEdgeShape.shoulder)
                .background(SelfWorkColumnShape(leftFlat: false, rightFlat: true))
                .offset(x: model.sides ? 0 : SelfWorkService.width)
                .opacity(model.sides ? 1 : 0)
        } else {
            stack.modifier(SelfLevelChrome(model: model, level: level, left: false))
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: SelfWorkRow.gap) {
                        if level == 2, model.beliefsOwn { SelfOwnBeliefs(model: model, ru: ru) }
                        ForEach(Array(selfEntries(list, model.shownCenter).enumerated()), id: \.element.id) { index, entry in
                            if let key = entry.label {
                                SelfGroupLabel(key: key, ru: ru).arrives(index, open)
                            } else if let program = entry.program {
                                if editing == program.id { editor(program) } else { row(program).arrives(index, open) }
                                if model.chartFor == program.id {
                                    SelfScaleChart(program: program, ru: ru) {
                                        withAnimation(.easeInOut(duration: 0.2)) { model.chartFor = nil }
                                    }
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                        }
                        if let program = convertingHere {
                            editor(program)
                        }
                        if list.isEmpty, convertingHere == nil, held == 0 {
                            Text(hidden > 0 ? (ru ? "У выбранных сфер здесь пока пусто" : "Nothing here for the spheres chosen")
                                 : level == 2 && model.beliefsOwn ? (ru ? "Нажмите «Проявить» у пункта мандалы – он встанет сюда. Или → у установки слева, или +"
                                                  : "Press “Show it” by a point of the mandala, → by a belief on the left, or +")
                                 : level == 2 ? (ru ? "Нажмите → у установки слева — здесь появится новая. Или +"
                                                  : "Press → by a belief on the left, or +")
                                 : level == 3 ? (ru ? "Нажмите → у корня слева — здесь появится новый. Или +"
                                                    : "Press → by a root on the left, or +")
                                 : (ru ? "Нажмите + и напишите, что выбираете, или → у того, что отпускаете"
                                       : "Press › by a program on the left and write who you are instead"))
                                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity).padding(.top, 30)
                        }
                    }
                    .measured { h in
                        if level == 2, model.beliefsOwn { SelfWorkService.shared.beliefsChanged(h) }
                        guard level == 1 else { return }
                        model.rightContent = h; SelfWorkService.shared.contentChanged()
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: "\(model.converting?.uuidString ?? "")|\(editing?.uuidString ?? "")") { _, _ in
                    // One editor at a time: turning another to the plus elsewhere
                    // ends an edit here.
                    if model.converting != nil, convertingHere == nil, editing != nil { editing = nil }
                    if let program = convertingHere {
                        draft = ""
                        draftCenter = program.center ?? model.centerFilter.flatMap { $0 == 0 ? nil : $0 }
                        editing = nil
                        if level > 1 { SelfWorkService.shared.makeKey(left: false, level: level) }
                        DispatchQueue.main.async { focused = true }
                    }
                    guard convertingHere != nil || editing != nil else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        withAnimation(.easeInOut(duration: 0.25)) { scroller.scrollTo("self-positive-editor", anchor: .bottom) }
                    }
                }
            }
        }
    }

    private func row(_ program: SelfProgram) -> some View {
        let done = program.isDone(on: store.today)
        let streak = program.streak(today: store.today)
        let over = model.hovered == program.id
        return HStack(spacing: 6) {
            HStack(spacing: 6) {
                SelfCenterDot(center: program.center, ru: ru)
                Text(program.positive ?? "")
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if streak > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "flame.fill").font(.system(size: 9.5))
                        Text("\(streak)").font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                    }
                    .foregroundStyle(.orange.opacity(0.9))
                    .help(ru ? "\(streak) \(Self.days(streak)) подряд" : "\(streak) day\(streak == 1 ? "" : "s") in a row")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            // A click on it shows its scale in the island.
            .onTapGesture { model.pick(program.id); store.showScale(program.id) }
            .help(belief(program).map { "\(program.positive ?? "")\n← \($0)" } ?? "\(program.negative) → \(program.positive ?? "")")
            NotchMenuButton(title: ru ? "Ещё" : "More", items: menu(program), cornerRadius: 12) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 24, height: 26)
                    .contentShape(Rectangle())
            }
            .opacity(over ? 1 : 0)
            // Shown here, ticked in Tasks: a click opens its task there.
            let count = tasks.actions(of: program.taskID)
            if count.total > 0 {
                // With actions the day follows them: the ring shows how far;
                // they are ticked in Tasks.
                SelfWorkProgress(done: count.done, total: count.total,
                                 help: ru ? "Сделано \(count.done) из \(count.total). Все — +2, часть — 0, ни одного — −2. Отмечаются в фокусе"
                                          : "\(count.done) of \(count.total) done. All +2, some 0, none −2. Ticked in Focus") {
                    openInTasks(program)
                }
            } else {
                SelfWorkCheck(done: done, help: done ? (ru ? "Сделано сегодня. Отмечается в фокусе" : "Done today. Ticked in Focus")
                                                     : (ru ? "Отметить и добавить действия — в фокусе" : "Tick it and add actions in Focus")) {
                    openInTasks(program)
                }
            }
        }
        .foregroundStyle(.white)
        .modifier(SelfWorkCapsule(tint: green, lit: model.selected == program.id))
        .onHover { model.hover(program.id, $0) }
        .reportsFrame(program.id, left: false, level: level, model: model)
    }

    /// «Проявляет ▸»: the points of one's own mandala, by sphere; one is
    /// given to it by hand.
    private func beliefItems(_ program: SelfProgram) -> [NotchMenuItem] {
        let own = OwnMandalaStore.shared.mandala
        guard model.mandalaOn, own.isReady else { return [] }
        let now = own.centre.points.first { point in own.choices(of: point, in: [program]).isEmpty == false }
        let none = NotchMenuItem(title: ru ? "Ничего" : "None", checked: now == nil, symbol: "circle.dashed") { store.setPoint(program.id, nil) }
        return [NotchMenuItem(title: ru ? "Проявляет установку" : "Shows a belief", symbol: "arrow.turn.down.right", children: [none] + own.spheres.map { sphere in
            NotchMenuItem(title: sphere.name, checked: now?.sphere == sphere.id, symbol: sphere.symbol, children: own.points(in: sphere.id).map { point in
                NotchMenuItem(title: point.text, checked: now?.id == point.id) { store.setPoint(program.id, point.id) }
            })
        })]
    }

    /// The point of one's own mandala it shows in deeds.
    private func belief(_ program: SelfProgram) -> String? {
        program.point.flatMap { id in OwnMandalaStore.shared.points.first { $0.id == id }?.text }
    }

    /// Its task in Tasks → Self (made if missing), a new action begun under
    /// it when it has none; the self-work columns go.
    private func openInTasks(_ program: SelfProgram) {
        if program.taskID == nil { store.addTask(program.id) }
        guard let task = store.program(program.id)?.taskID else { return }
        close()
        TaskStore.shared.focus(task)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { EdgeDockService.shared.openPage(.tasks) }
    }

    private static func days(_ n: Int) -> String {
        let tens = n % 100, ones = n % 10
        if (11...14).contains(tens) { return "дней" }
        if ones == 1 { return "день" }
        if (2...4).contains(ones) { return "дня" }
        return "дней"
    }

    private func menu(_ program: SelfProgram) -> [NotchMenuItem] {
        [NotchMenuItem(title: ru ? "Изменить" : "Edit", symbol: "pencil") {
            draft = program.positive ?? ""
            draftCenter = program.center
            editing = program.id
            DispatchQueue.main.async { focused = true }
         },
         NotchMenuItem(title: ru ? "Показать шкалу" : "Show the scale", symbol: "slider.horizontal.below.rectangle") {
            store.showScale(program.id)
         },
         NotchMenuItem(title: model.chartFor == program.id ? (ru ? "Скрыть график" : "Hide the chart") : (ru ? "График шкалы" : "Scale chart"),
                       symbol: "chart.xyaxis.line") {
            withAnimation(.easeInOut(duration: 0.2)) { model.chartFor = model.chartFor == program.id ? nil : program.id }
         },
         NotchMenuItem(title: ru ? "Добавить, что отпускаю…" : "Add what I let go of…", symbol: "minus.circle") {
            askResistance(program)
         },
         NotchMenuItem(title: program.taskID == nil ? (ru ? "Добавить в фокус" : "Add to Focus")
                                                    : (ru ? "Уже в фокусе" : "Already in Focus"),
                       checked: program.taskID != nil, symbol: "checklist", enabled: program.taskID == nil) {
            store.addTask(program.id)
         },
         .separator]
        + centerItems(program.center, ru: ru) { store.setCenter(program.id, $0) }
        + (program.depth == 1 ? beliefItems(program) : [])
        + (model.layersOn ? levelItems(program) : [])
        + [.separator,
         program.negative.isEmpty
            ? NotchMenuItem(title: ru ? "Удалить выбор" : "Delete the choice", symbol: "trash") { confirmDeleteChoice(program) }
            : NotchMenuItem(title: ru ? "Вернуть в «Отпускаю»" : "Back to letting go", symbol: "arrow.uturn.left") {
                confirmBack(program)
            }]
    }

    /// What this choice stands on one level deeper, and moving it (with what
    /// it lets go of) a level down or up.
    private func levelItems(_ program: SelfProgram) -> [NotchMenuItem] {
        let k = program.depth
        var items: [NotchMenuItem] = [.separator]
        if k < 3 {
            let deeper = store.inPlus.filter { $0.depth == k + 1 }
            if !deeper.isEmpty {
                items.append(NotchMenuItem(title: ru ? "Опирается на:" : "Stands on:", enabled: false))
                items += model.nearFirst(deeper).prefix(12).map { d in
                    NotchMenuItem(title: d.positive ?? "", checked: program.plusDeeperID == d.id) {
                        store.setDeeper(program.id, d.id, plus: true)
                    }
                }
            }
            items.append(NotchMenuItem(title: ru ? "Перенести в «\(SelfLevels.name(k + 1, ru))»" : "Move to \(SelfLevels.name(k + 1, ru))",
                                       symbol: "arrow.down.left") {
                store.moveLevel(program.id, to: k + 1)
                SelfWorkService.shared.setDepth(max(model.depth, k + 1))
            })
        }
        if k > 1 {
            items.append(NotchMenuItem(title: ru ? "Вернуть в «\(SelfLevels.name(k - 1, ru))»" : "Back to \(SelfLevels.name(k - 1, ru))",
                                       symbol: "arrow.up.right") { store.moveLevel(program.id, to: k - 1) })
        }
        return items
    }

    /// What stands against this choice: written down, it shows in the red
    /// column joined to it.
    private func askResistance(_ program: SelfProgram) {
        let alert = NSAlert()
        alert.messageText = ru ? "Что мешает «\(program.positive ?? "")»?" : "What stands against “\(program.positive ?? "")”?"
        alert.informativeText = ru ? "Появится в «Отпускаю», связанное линией с этим выбором."
                                   : "It shows in Letting go, joined to this choice."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = ru ? "Например: страх осуждения" : "E.g. fear of judgement"
        alert.accessoryView = field
        alert.addButton(withTitle: ru ? "Добавить" : "Add")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.addResistance(text, to: program.id)
    }

    private func confirmDeleteChoice(_ program: SelfProgram) {
        let alert = NSAlert()
        alert.messageText = ru ? "Удалить выбор «\(program.positive ?? "")»?" : "Delete “\(program.positive ?? "")”?"
        alert.informativeText = ru ? "Шкала, дни и шаг удалятся. То, что связано с ним в «Отпускаю», останется. Это нельзя отменить."
                                   : "Its scale, days and step go. What is joined to it stays. This cannot be undone."
        alert.addButton(withTitle: ru ? "Удалить" : "Delete")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { store.delete(program.id) }
    }

    private func confirmBack(_ program: SelfProgram) {
        let alert = NSAlert()
        alert.messageText = ru ? "Вернуть «\(program.negative)» в «Отпускаю»?" : "Move “\(program.negative)” back?"
        alert.informativeText = ru ? "Шкала и отмеченные дни сбросятся, шаг удалится. Это нельзя отменить."
                                   : "Its scale and days reset and its step is deleted. This cannot be undone."
        alert.addButton(withTitle: ru ? "Вернуть" : "Move back")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { store.backToMinus(program.id) }
    }

    private func commit(_ program: SelfProgram) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let isNew = !program.inPlus
            store.setPositive(program.id, text)
            store.setCenter(program.id, draftCenter)
            if isNew {
                store.showScale(program.id)
                model.converting = nil
            }
        }
        cancel()
    }

    private func cancel() {
        if let program = convertingHere {
            store.dropIfBlank(program.id)
            model.converting = nil
        }
        editing = nil; draft = ""
    }

    private func editor(_ program: SelfProgram) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !program.negative.isEmpty {
                Text(program.negative)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.45))
                    .strikethrough(color: .white.opacity(0.35))
            }
            if let belief = belief(program) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "arrow.turn.down.right").font(.system(size: 9.5, weight: .semibold))
                    Text(belief).font(.system(size: 11)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(SelfWorkStyle.tint(2, left: false).opacity(0.95))
            }
            TextField(program.negative.isEmpty ? (ru ? "Что выбираю: например, я легко проявляюсь" : "What I choose")
                                               : (ru ? "Какой я вместо неё" : "Who I am instead"), text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5, weight: .semibold))
                .focused($focused)
                .onSubmit { commit(program) }
                .padding(8)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            SelfCenterPicker(selection: $draftCenter, ru: ru)
            HStack(spacing: 8) {
                Spacer()
                Button(ru ? "Отмена" : "Cancel", action: cancel)
                    .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                Button { commit(program) } label: {
                    Text(ru ? "Сохранить" : "Save").font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.black).padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(.white))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(10)
        .background(.white.opacity(0.04), in: rowShape)
        .overlay(rowShape.strokeBorder(.white.opacity(0.3), lineWidth: 1))
        .id("self-positive-editor")
    }
}

// MARK: - Row helpers

enum SelfWorkRow {
    /// Every row in both columns, so the two stand level.
    static let height: CGFloat = 38
    static let gap: CGFloat = 7
}

extension SelfWorkModel {
    func hover(_ id: UUID, _ inside: Bool) {
        if inside { hovered = id } else if hovered == id { hovered = nil }
    }
}

private extension View {
    /// Rows come in one after another as the column slides out.
    func arrives(_ index: Int, _ shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 6)
            .animation(.easeOut(duration: 0.32).delay(shown ? 0.1 + Double(min(index, 12)) * 0.035 : 0), value: shown)
    }

    /// Tells the model where this row stands in its window, for the lines.
    func reportsFrame(_ id: UUID, left: Bool, level: Int = 1, model: SelfWorkModel) -> some View {
        background(GeometryReader { g in
            let rect = g.frame(in: .global)
            Color.clear
                .onAppear { model.report(id, left: left, rect, level: level) }
                .onChange(of: rect) { _, new in model.report(id, left: left, new, level: level) }
                .onDisappear { model.forget(id, left: left, level: level, rect) }
        })
    }

    /// Hands its height over as it changes, after the update that set it.
    func measured(_ report: @escaping (CGFloat) -> Void) -> some View {
        background(GeometryReader { g in
            Color.clear
                .onAppear { let h = g.size.height; DispatchQueue.main.async { report(h) } }
                .onChange(of: g.size.height) { _, h in DispatchQueue.main.async { report(h) } }
        })
    }
}

// MARK: - One's own mandala, as beliefs

/// The points of the mandala taken to be shown in deeds, among the beliefs,
/// whether the mandala itself is on screen or not: how much of each is one's
/// own, and + for one more choice that shows it.
private struct SelfOwnBeliefs: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject private var own = OwnMandalaStore.shared
    @ObservedObject private var store = SelfStore.shared
    let ru: Bool

    var body: some View {
        let mandala = own.mandala, held = mandala.beliefs(in: store.programs)
        ForEach(model.beliefSpheres) { sphere in
            let mine = held.filter { $0.sphere == sphere.id }
            if !mine.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: sphere.symbol).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                    Text(sphere.name).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6).padding(.top, 2)
                ForEach(mine) { point in
                    row(point, mandala)
                    if own.beside == point.id {
                        OwnManner(point: point.id, width: nil, ru: ru) { SelfWorkService.shared.makeKey(left: false, level: 2) }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
        }
    }

    private func row(_ point: OwnMandala.Point, _ mandala: OwnMandala) -> some View {
        let share = mandala.share(of: point, in: store.programs, today: store.today), shown = !mandala.choices(of: point, in: store.programs).isEmpty
        return HStack(spacing: 7) {
            Text(point.text).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                .onTapGesture { model.pick(point.id) }
                .help(point.text)
            if !shown, model.hovered == point.id {
                Button { own.hold(point.id, false) } label: {
                    Image(systemName: "minus.circle").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)).frame(width: 20, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(ru ? "Убрать из установок. В мандале пункт останется" : "Take out of the beliefs; it stays in the mandala")
            }
            Text("\(Int((share * 100).rounded())) %").font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5)).fixedSize()
            Button { withAnimation(.easeOut(duration: 0.18)) { own.addManner(for: point.id); own.beside = own.beside == point.id ? nil : point.id } } label: {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                    .rotationEffect(.degrees(own.beside == point.id ? 45 : 0))
                    .frame(width: 26, height: 26).background(Circle().fill(.white.opacity(0.08))).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(own.beside == point.id ? (ru ? "Закрыть строку" : "Close the field") : ru ? "Чем я это проявлю: появится в «Выбираю»" : "How I show it: goes to Choosing")
        }
        .foregroundStyle(.white)
        .modifier(SelfWorkCapsule(tint: SelfWorkStyle.tint(2, left: false), lit: model.selected == point.id))
        .onHover { model.hover(point.id, $0) }
        .reportsFrame(point.id, left: false, level: 2, model: model)
    }
}

// MARK: - Scale in the island

/// The island grows for a few seconds into the program's scale, red on the
/// left, green on the right, a line at zero, and the mark moving from the
/// old score to the new one.
enum SelfScaleIsland {
    private static var window: NSPanel?
    private static var hideWork: DispatchWorkItem?
    private static let model = SelfScaleModel()

    /// One row: the program, the track, what it becomes; or the track alone.
    static var labels: Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.selfWorkScaleLabels) as? Bool ?? true
    }
    static var size: CGSize { labels ? CGSize(width: 640, height: 44) : CGSize(width: 360, height: 44) }

    static func show(negative: String, title: String, from: Int, to: Int, gained: Bool) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.frame
        let island = islandRect(on: screen)
        let width = max(size.width, island.width)
        // Top-left origin → AppKit; the capsule's top on the island's.
        let rect = CGRect(x: frame.midX - width / 2 + (island.midX - frame.width / 2),
                          y: frame.maxY - island.minY - size.height, width: width, height: size.height)
        let panel: NSPanel
        if let window {
            panel = window
        } else {
            panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            let host = NSHostingView(rootView: SelfScaleView(model: model))
            host.sizingOptions = []
            panel.contentView = host
            window = panel
        }
        panel.setFrame(rect, display: false)
        model.islandWidth = island.width
        model.islandHeight = min(island.height, size.height)
        model.floats = NotchService.shared.geometry.floats
        model.title = title
        model.negative = negative
        model.labels = labels
        model.value = from
        model.gained = gained
        model.shown = false
        panel.orderFrontRegardless()
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { model.shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.85)) { model.value = to }
            }
        }
        hideWork?.cancel()
        let work = DispatchWorkItem {
            withAnimation(.spring(response: 0.36, dampingFraction: 1)) { model.shown = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard !model.shown else { return }
                window?.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }

    /// The resting island on this screen, top-left origin.
    private static func islandRect(on screen: NSScreen) -> CGRect {
        let frame = screen.frame
        let geometry = NotchService.shared.geometry
        let size = geometry.restingSize(showsContent: false)
        if geometry.screen == frame, size.width > 0, size.height > 0 {
            let top = geometry.floats ? geometry.floatingDrop : 0
            return CGRect(x: frame.width / 2 - size.width / 2 + geometry.surfaceShift, y: top,
                          width: size.width, height: size.height)
        }
        return CGRect(x: frame.width / 2 - 100, y: 0, width: 200, height: 32)
    }
}

final class SelfScaleModel: ObservableObject {
    @Published var shown = false
    @Published var value = -100
    var title = ""
    var negative = ""
    var labels = true
    var gained = false
    var islandWidth: CGFloat = 200
    var islandHeight: CGFloat = 32
    var floats = true
}

private struct SelfScaleView: View {
    @ObservedObject var model: SelfScaleModel
    private let green = SelfWorkStyle.green

    var body: some View {
        let width = model.shown ? SelfScaleIsland.size.width : model.islandWidth
        let height = model.shown ? SelfScaleIsland.size.height : model.islandHeight
        let shape = UnevenRoundedRectangle(topLeadingRadius: model.floats ? height / 2 : 0,
                                           bottomLeadingRadius: height / 2, bottomTrailingRadius: height / 2,
                                           topTrailingRadius: model.floats ? height / 2 : 0, style: .continuous)
        ZStack {
            shape.fill(.black)
            shape.strokeBorder(.white.opacity(model.floats ? 0.1 : 0), lineWidth: 1)
            // In one row: what held one back, the track, what one is now,
            // each name in light grey and cut short when long.
            HStack(spacing: 14) {
                if model.labels {
                    Text(model.negative).frame(width: 150, alignment: .trailing)
                }
                SelfScaleBar(value: model.value)
                if model.labels {
                    Text(model.title).frame(width: 150, alignment: .leading)
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 22)
            .opacity(model.shown ? 1 : 0)
        }
        .frame(width: width, height: height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(model.shown ? 1 : 0.0)
    }
}

/// A thin track with a mark at zero; the stretch from zero to the score
/// lights red below it or green above, and the score rides on it in a pill.
private struct SelfScaleBar: View {
    let value: Int
    private static let pill = CGSize(width: 40, height: 18)

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, mid = w / 2
            let x = w * CGFloat(value - SelfProgram.low) / CGFloat(SelfProgram.high - SelfProgram.low)
            let tint = value >= 0 ? SelfWorkStyle.green : SelfWorkStyle.red
            let pillX = min(w - Self.pill.width / 2, max(Self.pill.width / 2, x))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.09)).frame(height: 4)
                // From zero to the score.
                Capsule()
                    .fill(LinearGradient(colors: value >= 0 ? [tint.opacity(0.35), tint] : [tint, tint.opacity(0.35)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, abs(x - mid)), height: 4)
                    .offset(x: min(x, mid))
                Capsule().fill(.white.opacity(0.55)).frame(width: 1.5, height: 10).offset(x: mid - 0.75)
                Text(value > 0 ? "+\(value)" : value < 0 ? "−\(-value)" : "0")
                    .font(.system(size: 10.5, weight: .bold)).monospacedDigit()
                    .foregroundStyle(.black)
                    .contentTransition(.numericText(value: Double(value)))
                    .frame(width: Self.pill.width, height: Self.pill.height)
                    .background(Capsule().fill(tint))
                    .shadow(color: tint.opacity(0.45), radius: 5)
                    .offset(x: pillX - Self.pill.width / 2)
            }
            .frame(height: Self.pill.height)
        }
        .frame(height: Self.pill.height)
    }
}


// MARK: - Scale chart

/// A choice's scale over its days, from −100 up: the line in its centre's
/// colour (green when general), zero marked, today's value at the top.
private struct SelfScaleChart: View {
    let program: SelfProgram
    let ru: Bool
    let close: () -> Void

    var body: some View {
        let points = program.history()
        let tint = SelfCenter.of(program.center)?.color ?? SelfWorkStyle.green
        let now = points.last?.value ?? -100
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "chart.xyaxis.line").font(.system(size: 10.5, weight: .bold)).foregroundStyle(tint)
                Text(ru ? "Шкала за \(points.count) \(days(points.count))" : "Scale over \(points.count) days")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(now > 0 ? "+\(now)" : "\(now)")
                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                    .foregroundStyle(now >= 0 ? SelfWorkStyle.green : SelfWorkStyle.red)
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        .frame(width: 20, height: 20).background(Circle().fill(.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
            }
            Chart {
                RuleMark(y: .value("0", 0))
                    .foregroundStyle(.white.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    AreaMark(x: .value("День", p.day), yStart: .value("", -100), yEnd: .value("Шкала", p.value))
                        .foregroundStyle(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("День", p.day), y: .value("Шкала", p.value))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
                if let last = points.last {
                    PointMark(x: .value("День", last.day), y: .value("Шкала", last.value))
                        .foregroundStyle(tint).symbolSize(30)
                }
            }
            .chartYScale(domain: -100...100)
            .chartYAxis {
                AxisMarks(position: .leading, values: [-100, 0, 100]) { v in
                    AxisGridLine().foregroundStyle(.white.opacity(0.08))
                    AxisValueLabel { Text("\(v.as(Int.self) ?? 0)").font(.system(size: 9)).foregroundStyle(.white.opacity(0.45)) }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
                }
            }
            .frame(height: 110)
        }
        .padding(10)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.3), lineWidth: 1))
    }

    private func days(_ n: Int) -> String {
        let ones = n % 10, tens = n % 100
        if (11...14).contains(tens) { return "дней" }
        if ones == 1 { return "день" }
        if (2...4).contains(ones) { return "дня" }
        return "дней"
    }
}
