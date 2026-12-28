// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Data

/// The mandala one fills in oneself, from the middle outward: who I am, in
/// as many points as come, then the spheres it cannot happen without, and
/// each point in its sphere. Kept in mymandala.json; the
/// finished one in mandala.json is never touched by it.
struct OwnMandala: Codable, Equatable {
    struct Point: Codable, Equatable, Identifiable {
        var id = UUID()
        var text: String
        /// The sphere it was sorted into.
        var sphere: UUID?
        /// The point of the way it is to be there by; none, the final one.
        var stop: UUID?
        /// It is there already; and the day its days brought it there.
        var have: Bool?
        var earned: String?
        /// Put back by hand though its scale is full: it does not go over by itself.
        var stays: Bool?
        /// Taken among the beliefs, to be shown in deeds.
        var held: Bool?
        /// One's own points joined into it, in their words; empty, a new one
        /// from the neural network.
        var from: [String]?
        var within: [String] { from ?? [] }
        var suggested: Bool { from?.isEmpty == true }
        enum CodingKeys: String, CodingKey {
            case id, text = "текст", sphere = "сфера", stop = "точка", have = "есть", earned = "стало", stays = "оставить", from = "объединяет", held = "в установках"
        }
    }

    struct Sphere: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        /// The picture chosen for it; none, one by its name.
        var icon: String?
        enum CodingKeys: String, CodingKey { case id, name = "название", icon = "знак" }
        var symbol: String { icon ?? OwnSymbol.of(name) }
    }

    struct Centre: Codable, Equatable {
        var name = ""
        var points: [Point] = []
        enum CodingKeys: String, CodingKey { case name = "название", points = "пункты" }
    }

    /// What sets off what: from one sphere to another.
    struct Link: Codable, Hashable {
        var from: UUID, to: UUID
        enum CodingKeys: String, CodingKey { case from = "от", to = "к" }
    }

    var version = 1
    var centre = Centre()
    /// None in a file from before there were spheres.
    private var around: [Sphere]?
    private var ties: [Link]?
    /// Said to be finished: the setting up is over, till taken up again.
    var ready: Bool?
    /// From today to the whole of it; begun once it is set up.
    var way: OwnWay?
    enum CodingKeys: String, CodingKey { case version = "версия", centre = "центр", around = "сферы", ties = "связи", ready = "готова", way = "путь" }
    init() {}

    var isReady: Bool { ready == true && spheres.count > 1 }

    var spheres: [Sphere] {
        get { around ?? [] }
        set { around = newValue.isEmpty ? nil : newValue }
    }

    var links: [Link] {
        get { ties ?? [] }
        set { ties = newValue.isEmpty ? nil : newValue }
    }

    /// Ties one sphere to another, or unties them.
    mutating func tie(_ from: UUID, to: UUID) {
        let link = Link(from: from, to: to)
        guard from != to, [from, to].allSatisfy({ id in spheres.contains { $0.id == id } }) else { return }
        if links.contains(link) { links.removeAll { $0 == link } } else { links.append(link) }
    }

    /// What a press on a sphere does while setting up: which one is held after
    /// it, and the link it makes or takes away. Linking, the first press says
    /// where from, and till it is let go of every other one says where to.
    static func pressed(_ sphere: UUID, held: UUID?, linking: Bool) -> (held: UUID?, link: Link?) {
        guard linking, let held else { return (sphere, nil) }
        return held == sphere ? (nil, nil) : (held, Link(from: held, to: sphere))
    }

    /// Every link goes; the spheres, their points and the way stay as they are.
    mutating func untie() { links = [] }

    /// Spheres with fewer points than is best.
    var short: [Sphere] { spheres.filter { points(in: $0.id).count < OwnReply.best } }

    /// New points straight into a sphere.
    mutating func add(_ text: String, to sphere: UUID) {
        centre.points += Self.lines(text).map { Point(text: $0, sphere: sphere) }
    }

    func points(in sphere: UUID) -> [Point] { centre.points.filter { $0.sphere == sphere } }

    /// Without a sphere, or with one no longer there.
    var unsorted: [Point] {
        let known = Set(spheres.map(\.id))
        return centre.points.filter { $0.sphere.map(known.contains) != true }
    }

    mutating func place(_ point: UUID, in sphere: UUID?) {
        guard let index = centre.points.firstIndex(where: { $0.id == point }) else { return }
        centre.points[index].sphere = sphere
    }

    /// Spheres by name, one a line; one already there is not doubled, and
    /// there are never more than eight.
    mutating func addSpheres(_ text: String) {
        for name in Self.lines(text) where !spheres.contains(where: { OwnReply.key($0.name) == OwnReply.key(name) }) && spheres.count < OwnReply.best {
            spheres.append(Sphere(name: name))
        }
    }

    /// Its points go back to the unsorted ones.
    mutating func removeSphere(_ id: UUID) {
        spheres.removeAll { $0.id == id }
        links.removeAll { $0.from == id || $0.to == id }
        for index in centre.points.indices where centre.points[index].sphere == id { centre.points[index].sphere = nil }
    }

    /// Points into spheres named here: a sphere already there stays itself,
    /// a point not named stays where it is. Where there is no room for all
    /// eight, a sphere not named and left without points makes way.
    mutating func lay(_ list: [(name: String, points: [UUID])]) {
        let named = Set(list.map { OwnReply.key($0.name) }), moved = Set(list.flatMap(\.points))
        var over = spheres.count + named.subtracting(spheres.map { OwnReply.key($0.name) }).count - OwnReply.best
        for sphere in spheres.reversed() where over > 0 && !named.contains(OwnReply.key(sphere.name)) && points(in: sphere.id).allSatisfy({ moved.contains($0.id) }) {
            removeSphere(sphere.id)
            over -= 1
        }
        for (name, points) in list {
            addSpheres(name)
            guard let sphere = spheres.first(where: { OwnReply.key($0.name) == OwnReply.key(name) }) else { continue }
            for point in points { place(point, in: sphere.id) }
        }
    }

    /// Main points in place of those they hold; whatever none holds stays
    /// itself, without a sphere.
    mutating func gather(_ list: [(name: String, mains: [OwnReply.Main])]) {
        for index in centre.points.indices { centre.points[index].sphere = nil }
        lay(list.map { ($0.name, $0.mains.flatMap(\.from)) })
        let old = Dictionary(uniqueKeysWithValues: centre.points.map { ($0.id, $0) })
        var out: [Point] = [], held = Set<UUID>()
        for (name, mains) in list {
            guard let sphere = spheres.first(where: { OwnReply.key($0.name) == OwnReply.key(name) }) else { continue }
            for main in mains {
                let those = main.from.compactMap { held.insert($0).inserted ? old[$0] : nil }
                if those.isEmpty, !main.from.isEmpty { continue }
                // The first keeps its place on the way and what was chosen for it.
                var point = those.first ?? Point(text: main.text)
                // A main one of before goes inside too: its words may be one's own by now.
                let words = those.flatMap { old in [old.text] + old.within.filter { $0 != old.text } }
                point.text = main.text
                point.sphere = sphere.id
                point.from = words == [main.text] ? nil : words
                out.append(point)
            }
        }
        centre.points = out + centre.points.filter { !held.contains($0.id) }
    }

    /// One of those a main point holds takes its place, and it goes inside.
    mutating func lead(_ id: UUID, with index: Int) {
        guard let at = centre.points.firstIndex(where: { $0.id == id }), centre.points[at].within.indices.contains(index) else { return }
        let text = centre.points[at].text
        centre.points[at].text = centre.points[at].within[index]
        centre.points[at].from?[index] = text
    }

    /// One of those a main point holds is a point of its own again.
    mutating func takeOut(_ id: UUID, _ index: Int) {
        guard let at = centre.points.firstIndex(where: { $0.id == id }), centre.points[at].within.indices.contains(index), let text = centre.points[at].from?.remove(at: index) else { return }
        if centre.points[at].within.isEmpty { centre.points[at].from = nil }
        centre.points.insert(Point(text: text, sphere: centre.points[at].sphere), at: at + 1)
    }

    /// The same, but what is sorted already stays where it is: only the rest
    /// goes, and no sphere comes that would stand empty.
    mutating func layRest(_ list: [(name: String, points: [UUID])]) {
        let rest = Set(unsorted.map(\.id))
        lay(list.map { ($0.name, $0.points.filter(rest.contains)) }.filter { !$0.1.isEmpty })
    }

    /// What was typed or pasted, as points: one a line, without the list's
    /// own bullets and numbers.
    static func lines(_ text: String) -> [String] {
        let all = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard all.count > 1 else { return all }
        return all.map { $0.replacingOccurrences(of: "^([•●▪*+–—-]|#{1,6}|\\d{1,3}[.)])\\s+(\\[[ xX]?\\]\\s+)?", with: "", options: .regularExpression) }
            .filter { !$0.isEmpty }
    }

    mutating func add(_ text: String) {
        centre.points += Self.lines(text).map { Point(text: $0) }
    }

    /// A new list instead of the old one; a point in both stays itself, in
    /// its sphere.
    mutating func replace(_ text: String) {
        var old = centre.points
        centre.points = Self.lines(text).map { line in
            guard let same = old.firstIndex(where: { OwnReply.key($0.text) == OwnReply.key(line) }) else { return Point(text: line) }
            var point = old.remove(at: same)
            point.text = line
            return point
        }
    }

    /// New words for a point; none at all take it away. Gives the point as
    /// it was when it went.
    @discardableResult
    mutating func edit(_ id: UUID, _ text: String) -> (point: Point, index: Int)? {
        guard let index = centre.points.firstIndex(where: { $0.id == id }) else { return nil }
        let words = Self.lines(text)
        guard let first = words.first else { return (centre.points.remove(at: index), index) }
        // Put in one's own words, it is one's own.
        if centre.points[index].suggested, centre.points[index].text != first { centre.points[index].from = nil }
        centre.points[index].text = first
        centre.points.insert(contentsOf: words.dropFirst().map { Point(text: $0, sphere: centre.points[index].sphere) }, at: index + 1)
        return nil
    }

    /// Takes back what was just loaded, but for the points changed since.
    mutating func drop(_ loaded: [Point]) {
        centre.points.removeAll { loaded.contains($0) }
    }

    mutating func put(_ point: Point, at index: Int) {
        guard !centre.points.contains(where: { $0.id == point.id }) else { return }
        centre.points.insert(point, at: min(max(0, index), centre.points.count))
    }

    mutating func swap(_ index: Int, _ other: Int) {
        guard centre.points.indices.contains(index), centre.points.indices.contains(other) else { return }
        centre.points.swapAt(index, other)
    }
}

// MARK: - Store

/// The own mandala and what is being typed into it, so nothing typed is
/// lost however self-work closes.
final class OwnMandalaStore: ObservableObject {
    static let shared = OwnMandalaStore()

    @Published private(set) var mandala = OwnMandala()
    /// The new point being typed.
    @Published var draft = ""
    /// The point being changed, and its words so far.
    @Published private(set) var editing: UUID?
    @Published var words = ""
    /// The heading being changed.
    @Published private(set) var naming = false
    @Published var name = ""
    /// The points taken away lately, the last one put back first.
    @Published private(set) var removed: [(point: OwnMandala.Point, index: Int)] = []

    /// The list loaded last, while it can be taken back whole.
    @Published private(set) var loaded: [OwnMandala.Point] = []
    /// Why a file gave nothing, or a word on what was just done.
    @Published private(set) var trouble: String?
    /// The mandala before the last sorting, and what that did.
    @Published private(set) var before: (mandala: OwnMandala, did: String, picked: UUID?, view: (step: OwnStep, grouped: Bool)?)?

    @Published private(set) var step = OwnStep.am {
        didSet { if started, step != oldValue { UserDefaults.standard.set(step.rawValue, forKey: DefaultsKey.selfWorkOwnStep) } }
    }
    @Published var sphereDraft = ""
    /// Sorting: spheres with their points, instead of point after point.
    @Published var grouped = false
    /// The sphere being filled in, and the new point typed for it.
    @Published private(set) var filling: UUID?
    @Published var more = ""
    /// The sphere shown, whose links are being chosen; none, and the whole is.
    @Published var tied: UUID? {
        didSet {
            if let tied { show(tied) }
            if tied != oldValue { told = nil; adding = nil }
            if tied != oldValue, opened != nil { opened = nil }
            whole = tied == nil && mandala.isReady
            keep("tied", tied?.uuidString ?? "")
        }
    }
    /// The one the ring is turned to: the one shown, or the one whose points
    /// are at the top of them all.
    @Published private(set) var front: UUID?
    func show(_ sphere: UUID) { if front != sphere { front = sphere } }
    /// Pressing spheres draws arrows from the chosen one, else it chooses;
    /// it stays so for the next sphere too.
    @Published var linking = false { didSet { keep("linking", linking) } }
    /// The point chosen to be sorted now.
    @Published var picked: UUID?
    /// The file window is open: Esc and the rest of the keys are its own.
    private(set) var picking = false

    /// Gives the middle its keys back after a question or the file window.
    var takeKeys: (() -> Void)?

    private let record = RecordFile<OwnMandala>("mymandala.json", format: [.prettyPrinted, .sortedKeys], follows: true)
    private var started = false
    private var ru: Bool { L10n.shared.language == .ru }
    private var forgetting: DispatchWorkItem?
    private var quieting: DispatchWorkItem?

    static var file: URL? { DataFiles.folder?.appendingPathComponent("mymandala.json") }

    var points: [OwnMandala.Point] { mandala.centre.points }

    func start() {
        guard !started else { return }
        started = true
        if let saved = record.open(now: { [unowned self] in mandala }, busy: { [unowned self] in isTyping },
                                   replace: { [unowned self] in replace(with: $0) }) {
            mandala = saved
            // Back where one was, not at the beginning again.
            if let on = (UserDefaults.standard.object(forKey: DefaultsKey.selfWorkOwnStep) as? Int).flatMap(OwnStep.init) { step = on }
            grouped = saved.unsorted.isEmpty
            if saved.isReady {
                let last = OwnLast(UserDefaults.standard.dictionary(forKey: DefaultsKey.selfWorkOwnLast) ?? [:], in: saved)
                step = .links
                setOut()
                bring(back: last)
            }
        }
        counting = SelfStore.shared.$programs.sink { [weak self] in self?.count($0) }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.settle()
        }
    }

    /// Something is half-typed here, or a file is being chosen.
    private var isTyping: Bool {
        editing != nil || naming || picking || ![draft, sphereDraft, more].allSatisfy(\.isEmpty)
            || !manners.values.allSatisfy(\.isEmpty)
    }

    /// The spheres from outside: what could be taken back was of the old ones.
    private func replace(with new: OwnMandala) {
        forget()
        won = nil
        mandala = new
        // What was looked at and is gone is looked at no more.
        let spheres = Set(new.spheres.map(\.id)), points = Set(new.centre.points.map(\.id))
        if let tied, !spheres.contains(tied) { self.tied = nil }
        if let front, !spheres.contains(front) { self.front = nil }
        if let filling, !spheres.contains(filling) { self.filling = nil }
        if let opened, !points.contains(opened) { self.opened = nil }
        if let picked, !points.contains(picked) { self.picked = nil }
        aim = min(aim, new.way?.last ?? 1)
        timing = nil
    }

    /// What is looked at is remembered, to be opened so again; the steps are not.
    private func keep(_ name: String, _ value: Any) {
        guard started, mandala.isReady else { return }
        var all = UserDefaults.standard.dictionary(forKey: DefaultsKey.selfWorkOwnLast) ?? [:]
        all[name] = value
        UserDefaults.standard.set(all, forKey: DefaultsKey.selfWorkOwnLast)
    }

    private func bring(back last: OwnLast) {
        // Never opened yet, nothing is said of a sphere.
        if last.tied != nil || last.whole { tied = last.tied }
        linking = last.linking
        if let aim = last.aim { self.aim = aim }
        inside = last.inside
        walk = last.walk
        web = last.web
        above = last.above
        sides = last.sides
        whole = last.whole
    }
    /// The whole was looked at last, not one sphere.
    private(set) var whole = false

    private func change(_ edit: (inout OwnMandala) -> Void) {
        var next = mandala
        edit(&next)
        // Begun anew, it is not finished any more.
        if !next.isReady { next.ready = nil }
        guard next != mandala, started else { return }
        mandala = next
        before = nil
        save()
    }

    /// Where the change led; taking it back leads back too.
    private func show(_ next: OwnStep, grouped now: Bool) {
        before?.view = (step, grouped)
        step = next
        grouped = now
    }

    /// A change that can be taken back whole.
    private func change(did: String, _ edit: (inout OwnMandala) -> Void) {
        let was = mandala, hand = picked
        change(edit)
        guard mandala != was else { return }
        forget()
        before = (was, did, hand, nil)
        forget(after: 60)
    }

    func undo() {
        guard let was = before else { return }
        forget()
        change { $0 = was.mandala }
        picked = was.picked
        if let view = was.view { step = view.step; grouped = view.grouped }
    }

    private func save() { record.save() }

    /// Everything half-typed becomes what it was meant to be.
    func settle() {
        finishEdit()
        finishName()
        addDraft()
        addSphere()
        if !more.isEmpty { addMore() }
        for point in Array(manners.keys) { addManner(for: point) }
        // Small cards over the picture do not wait for the next time.
        adding = nil
        timing = nil
        told = nil
    }

    func go(_ next: OwnStep) {
        settle()
        if next == .sort { grouped = mandala.unsorted.isEmpty }
        filling = nil
        if mandala.isReady { resumeSetup() }
        beginLinks()
        linking = next == .links
        step = next
    }

    /// Nothing more is needed on this step.
    func done(_ step: OwnStep) -> Bool {
        let own = mandala
        switch step {
        case .am: return !own.centre.points.isEmpty
        case .spheres: return own.spheres.count >= OwnReply.best
        case .sort: return !own.spheres.isEmpty && !own.centre.points.isEmpty && own.unsorted.isEmpty
        case .fill: return !own.spheres.isEmpty && own.short.isEmpty
        case .links: return !own.spheres.isEmpty && own.spheres.allSatisfy { s in own.links.contains { $0.to == s.id || $0.from == s.id } }
        }
    }

    // MARK: Filling in

    /// The one chosen, or the first with too few points.
    var filled: OwnMandala.Sphere? {
        mandala.spheres.first { $0.id == filling } ?? mandala.short.first ?? mandala.spheres.first
    }

    func fill(_ sphere: UUID?) {
        settle()
        filling = sphere
    }

    /// The next one with too few points, round and round; none but this one, none.
    var nextShort: OwnMandala.Sphere? { next(after: filled?.id) { own, id in own.points(in: id).count < OwnReply.best } }

    func addMore() {
        let text = more
        if !more.isEmpty { more = "" }
        // The spheres went meanwhile: the words stay all the same.
        guard let sphere = filled else { return change { $0.add(text) } }
        // Its place is kept: the eighth point does not turn the page.
        filling = sphere.id
        change { $0.add(text, to: sphere.id) }
    }

    // MARK: The way

    /// The point of the way looked at: 0, what is there already.
    @Published var aim = 1 { didSet { keep("aim", aim) } }
    /// The point of the way whose day is being chosen.
    @Published var timing: Int?
    /// The point whose joined words are looked at, and where its row stands.
    @Published var told: (point: UUID, row: CGRect)?
    /// One sphere's own wheel, of its points, instead of them all.
    @Published var inside = false { didSet { keep("inside", inside) } }
    /// What has just become one's own by its days.
    @Published private(set) var won: OwnMandala.Point?
    private var counting: AnyCancellable?

    /// The way begins on the day the mandala is ready; what is there already
    /// is marked first.
    private func setOut() {
        if mandala.way?.sound != true { change { $0.way = OwnWay(from: Date()) } }
        aim = mandala.centre.points.contains { $0.have == true } ? 1 : 0
        timing = nil
        inside = false
        count(SelfStore.shared.programs)
    }

    private func count(_ programs: [SelfProgram]) {
        guard mandala.isReady else { return }
        var new: [OwnMandala.Point] = []
        change { new = $0.count(programs) }
        guard let point = new.last else { return }
        won = point
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            if self?.won?.id == point.id { withAnimation(.easeOut(duration: 0.25)) { self?.won = nil } }
        }
    }

    /// The point looked at, or its day when it is looked at already.
    func press(stop index: Int) {
        guard aim == index, index > 0, timing == nil else { timing = nil; aim = index; return }
        timing = index
    }

    func put(_ point: UUID, at index: Int) {
        if won?.id == point { won = nil }
        change { $0.put(point, at: index, SelfStore.shared.programs) }
    }

    func addStop(after index: Int) {
        var new: UUID?
        change { new = $0.way?.add(after: index) }
        guard let new, let way = mandala.way else { return }
        aim = way.index(of: new)
        timing = aim
    }

    func move(stop index: Int, to day: String) {
        guard let way = mandala.way else { return }
        guard let stop = way.stop(at: index) else { return change { $0.way?.finish(day) } }
        change { $0.way?.move(stop, to: day) }
        let now = mandala.way?.index(of: stop) ?? index
        aim = now
        timing = now
    }

    func removeStop(_ index: Int) {
        guard let stop = mandala.way?.stop(at: index) else { return }
        change { $0.drop(stop: stop) }
        timing = nil
        aim = min(aim, mandala.way?.last ?? 1)
    }

    /// The point whose choices are looked at under it.
    @Published private(set) var opened: UUID?
    func open(_ point: UUID, _ on: Bool? = nil) {
        told = nil
        adding = nil
        opened = on ?? (opened != point) ? point : nil
    }

    /// Opens them with the caret where a new one is written.
    func write(for point: UUID) {
        open(point, true)
        asked = point
        writing += 1
    }
    /// The point whose field is to have the caret once it is there.
    var asked: UUID?
    /// Counts up as the field is asked for, to put the caret there.
    @Published private(set) var writing = 0
    /// The point written for right in the constellation.
    @Published var adding: UUID?
    /// How far one has walked along the road.
    @Published var walk = OwnTrail() { didSet { keep("walk", walk.words) } }
    /// Where one is on the grid of skills.
    @Published var web = OwnTrail() { didSet { keep("web", web.words) } }
    /// The tree is looked at from above.
    @Published var above = false { didSet { keep("above", above) } }
    /// The columns stand beside the avatar.
    @Published var sides = false { didSet { keep("sides", sides) } }
    /// The point written for in the beliefs' own window.
    @Published var beside: UUID?
    /// What is being typed for each point.
    @Published var manners: [UUID: String] = [:]

    /// What was written goes to the green column; there or from here it is
    /// taken into Focus. Says whether there was anything.
    @discardableResult
    func addManner(for point: UUID) -> Bool {
        guard let text = manners.removeValue(forKey: point), points.contains(where: { $0.id == point }) else { return false }
        let words = OwnMandala.lines(text)
        for text in words { SelfStore.shared.addChoice(text, for: point) }
        return !words.isEmpty
    }

    /// Among the beliefs, or out of them again.
    func hold(_ point: UUID, _ on: Bool) {
        change { own in
            guard let at = own.centre.points.firstIndex(where: { $0.id == point }) else { return }
            own.centre.points[at].held = on ? true : nil
        }
    }

    func setIcon(_ sphere: UUID, _ icon: String?) {
        change { own in
            guard let at = own.spheres.firstIndex(where: { $0.id == sphere }) else { return }
            own.spheres[at].icon = icon
        }
    }

    // MARK: Links

    /// The spheres looked at; none, all of them. It is only a way to look:
    /// nothing in the mandala changes by it.
    @Published private var chosen: Set<UUID>? = (UserDefaults.standard.stringArray(forKey: DefaultsKey.selfWorkOwnOnly)?.compactMap(UUID.init)).map(Set.init)

    /// Those of them that are still there, once the mandala is set up.
    var only: Set<UUID>? {
        guard mandala.isReady, let there = chosen?.intersection(mandala.spheres.map(\.id)), !there.isEmpty, there.count < mandala.spheres.count else { return nil }
        return there
    }
    var shown: [OwnMandala.Sphere] { only.map { only in mandala.spheres.filter { only.contains($0.id) } } ?? mandala.spheres }

    /// One more is looked at, or one less; none given, all of them.
    func look(at sphere: UUID?) {
        chosen = sphere.flatMap { OwnMandala.narrowed(only, by: $0, of: mandala.spheres.map(\.id)) }
        UserDefaults.standard.set(chosen?.map(\.uuidString), forKey: DefaultsKey.selfWorkOwnOnly)
        told = nil
        let there = shown.map(\.id)
        if let sphere, only?.contains(sphere) == true { tied = sphere } else if let on = tied, !there.contains(on) { tied = there.first }
        if let on = front, !there.contains(on) { front = tied ?? there.first }
    }

    /// The next sphere that sets nothing off yet.
    var nextLoose: OwnMandala.Sphere? { next(after: tied) { own, id in !own.links.contains { $0.from == id } } }
    /// The next one with no link at all.
    var nextLone: OwnMandala.Sphere? { next(after: tied) { own, id in !own.links.contains { $0.from == id || $0.to == id } } }

    /// The next one round the ring.
    var nextTied: OwnMandala.Sphere? { next(after: tied) { _, _ in true } }
    /// The one shown first: while setting up, one that sets nothing off yet.
    var firstTied: UUID? {
        guard mandala.spheres.count > 1 else { return nil }
        return (mandala.isReady ? nil : nextLoose?.id) ?? shown.first?.id
    }

    private func next(after id: UUID?, _ fits: (OwnMandala, UUID) -> Bool) -> OwnMandala.Sphere? {
        let all = mandala.spheres
        guard let at = all.firstIndex(where: { $0.id == id }) else { return all.first { fits(mandala, $0.id) } }
        return (all[(at + 1)...] + all[..<at]).first { fits(mandala, $0.id) }
    }

    /// A press on a sphere while setting up: chosen, or tied to the one held.
    func press(_ sphere: UUID) {
        guard mandala.spheres.count > 1 else { return }
        let next = OwnMandala.pressed(sphere, held: tied.flatMap { on in mandala.spheres.contains { $0.id == on } ? on : nil }, linking: linking)
        if tied != next.held { tied = next.held }
        if let link = next.link { tie(link) }
    }

    /// Links are marked from the beginning: none held, the next press says where from.
    func beginLinks() {
        linking = true
        tied = nil
    }

    /// What the held one sets off is marked: another may be taken now.
    func letGo() { tied = nil }

    /// The points of one sphere after another, from the one looked at last.
    func beginPoints() {
        linking = false
        if tied == nil { tied = shown.first { $0.id == front }?.id ?? firstTied }
    }

    /// The setting up is over, however much of it was done.
    func finishSetup() {
        settle()
        guard mandala.spheres.count > 1 else { return }
        step = .links
        linking = false
        change { $0.ready = true }
        setOut()
        if tied == nil { tied = firstTied }
    }

    /// Back to the steps.
    func resumeSetup() {
        timing = nil
        inside = false
        opened = nil
        adding = nil
        change { $0.ready = nil }
        beginLinks()
    }

    /// Chooses a sphere and starts drawing its arrows.
    func link(from sphere: UUID) { tied = sphere; linking = true }

    /// Adds the link or takes it away, and says which.
    func tie(_ link: OwnMandala.Link) {
        let name = { (id: UUID) in self.mandala.spheres.first { $0.id == id }?.name ?? "" }
        let gone = mandala.links.contains(link), way = "\(name(link.from)) → \(name(link.to))"
        change(did: (gone ? (ru ? "Связь убрана: " : "Link taken away: ") : ru ? "Связь добавлена: " : "Link added: ") + way) { $0.tie(link.from, to: link.to) }
    }

    /// An earlier step this one cannot do without.
    var gap: OwnStep? {
        let own = mandala
        if step.rawValue > OwnStep.am.rawValue, own.centre.points.isEmpty { return .am }
        if step.rawValue > OwnStep.spheres.rawValue, own.spheres.count < (step == .links ? 2 : 1) { return .spheres }
        if step.rawValue > OwnStep.sort.rawValue, !own.unsorted.isEmpty { return .sort }
        return nil
    }

    // MARK: All at once

    /// Asks first; self-work leaves the keys to the question meanwhile.
    private func ask(_ title: String, _ more: String, _ yes: String, ru: Bool) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = more
        alert.addButton(withTitle: yes)
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        // Return never does it: nothing goes with one keystroke.
        alert.buttons[0].hasDestructiveAction = true
        alert.buttons[0].keyEquivalent = ""
        alert.buttons[1].keyEquivalent = "\u{1b}"
        return answer(alert) == .alertFirstButtonReturn
    }

    private func answer(_ alert: NSAlert) -> NSApplication.ModalResponse {
        picking = true
        defer { picking = false; keysBack() }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }

    private func keysBack() { DispatchQueue.main.async { [weak self] in self?.takeKeys?() } }

    /// Some points stand in spheres already: the answer for the rest only, or for all?
    private func askLay(_ sorted: Int, ru: Bool) -> Loading {
        let alert = NSAlert()
        alert.messageText = ru ? "Часть пунктов уже разложена" : "Some points are sorted already"
        alert.informativeText = ru ? "Уже в сферах: \(sorted). «Только оставшиеся» не тронет их. «Все заново» разложит всё так, как в ответе, это можно отменить."
                                   : "In spheres already: \(sorted). “Only the rest” leaves them alone. “All anew” sorts everything as in the answer and can be undone."
        alert.addButton(withTitle: ru ? "Только оставшиеся" : "Only the rest")
        alert.addButton(withTitle: ru ? "Все заново" : "All anew")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        alert.buttons[2].keyEquivalent = "\u{1b}"
        switch answer(alert) {
        case .alertFirstButtonReturn: return .add
        case .alertSecondButtonReturn: return .replace
        default: return .cancel
        }
    }

    private enum Loading { case add, replace, cancel }

    /// A list for a place already written in: added to it, or instead of it.
    private func askLoad(_ count: Int, ru: Bool) -> Loading {
        let alert = NSAlert()
        alert.messageText = ru ? "Добавить список или заменить?" : "Add the list or replace?"
        alert.informativeText = ru ? "Сейчас пунктов: \(points.count), в новом списке: \(count). «Добавить» допишет только те, которых ещё нет. «Заменить» поставит новый список вместо прежнего, это можно отменить."
                                   : "Points now: \(points.count), in the new list: \(count). “Add” writes only those not here yet. “Replace” puts the new list in place of the old one and can be undone."
        alert.addButton(withTitle: ru ? "Добавить" : "Add")
        alert.addButton(withTitle: ru ? "Заменить" : "Replace")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        alert.buttons[2].keyEquivalent = "\u{1b}"
        switch answer(alert) {
        case .alertFirstButtonReturn: return .add
        case .alertSecondButtonReturn: return .replace
        default: return .cancel
        }
    }

    /// A list, asked about when there are points already.
    private func take(_ text: String, ru: Bool) {
        settle()
        switch points.isEmpty ? .add : askLoad(OwnMandala.lines(text).count, ru: ru) {
        case .add: if load(text) { step = .am } else { say(ru ? "Все эти пункты уже есть" : "All these points are here already") }
        case .replace: replace(text, ru: ru)
        case .cancel: break
        }
    }

    func replace(_ text: String, ru: Bool) {
        let was = points.count
        var next = mandala
        next.replace(text)
        guard next != mandala else { return say(ru ? "Этот список уже стоит" : "This list is here already") }
        keepCopy()
        change(did: ru ? "Список заменён: было \(was), стало \(next.centre.points.count)" : "List replaced: \(was) before, \(next.centre.points.count) now") { $0 = next }
        show(.am, grouped: grouped)
    }

    /// Before much changes at once: the mandala as it is, in a folder of its
    /// own beside the file, under the time. The last thirty stay.
    static var copies: URL? { DataFiles.folder?.appendingPathComponent("Моя мандала — копии", isDirectory: true) }
    private func keepCopy() {
        let fm = FileManager.default
        guard !points.isEmpty, let file = Self.file, let folder = Self.copies, let data = try? Data(contentsOf: file) else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let kept = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if let last = kept.last, (try? Data(contentsOf: last)) == data { return }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd HH-mm-ss-SSS"
        try? data.write(to: folder.appendingPathComponent(stamp.string(from: Date()) + ".json"), options: .atomic)
        for old in kept.dropLast(29) { try? fm.trashItem(at: old, resultingItemURL: nil) }
    }

    /// Empties the step one is on.
    func askClear(ru: Bool) {
        settle()
        let n = points.count, m = mandala.spheres.count, ties = mandala.links.count
        let lost = ties == 0 ? "" : ru ? "Связи между ними тоже уберутся: \(ties). " : "Their links go too: \(ties). "
        let soon = ru ? "Сразу после этого можно нажать «Отменить»." : "Right after, you can press “Undo”."
        let sure: Bool
        switch step {
        case .am: sure = ask(ru ? "Убрать все пункты?" : "Take all points away?",
                             (ru ? "Пунктов: \(n). Сферы останутся. " : "Points: \(n). The spheres stay. ") + soon, ru ? "Убрать" : "Take away", ru: ru)
        case .spheres: sure = ask(ru ? "Убрать все сферы?" : "Take all spheres away?",
                                  (ru ? "Сфер: \(m). Пункты останутся, но без сфер. " : "Spheres: \(m). The points stay, without spheres. ") + lost + soon, ru ? "Убрать" : "Take away", ru: ru)
        case .links:
            // With only some spheres looked at, the rest lose theirs too.
            let whole = only == nil ? "" : ru ? "Это связи всех сфер, не только показанных. " : "These are the links of every sphere, not only of those shown. "
            sure = ask(ru ? "Сбросить все связи?" : "Reset all links?",
                       (ru ? "Связей: \(ties). " : "Links: \(ties). ") + whole + (ru ? "Сферы и пункты останутся. " : "Spheres and points stay. ") + soon, ru ? "Сбросить" : "Reset", ru: ru)
        default: return askReset(ru: ru)
        }
        if sure { withAnimation(.easeOut(duration: 0.2)) { clear(ru: ru) } }
    }

    /// The sorting alone, or the spheres with it, to begin anew.
    private func askReset(ru: Bool) {
        let alert = NSAlert()
        alert.messageText = ru ? "Сбросить раскладку?" : "Reset the sorting?"
        alert.informativeText = ru ? "Пункты останутся в любом случае. «Только раскладку» оставит и сферы. «Вместе со сферами» уберёт и их, и связи между ними, тогда нейросеть предложит новые. Сразу после этого можно нажать «Отменить»."
                                   : "The points stay in any case. “Sorting only” keeps the spheres. “Spheres too” takes them away with their links, and a neural network can suggest new ones. Right after, you can press “Undo”."
        alert.addButton(withTitle: ru ? "Только раскладку" : "Sorting only")
        alert.addButton(withTitle: ru ? "Вместе со сферами" : "Spheres too")
        alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
        for button in alert.buttons.prefix(2) { button.hasDestructiveAction = true; button.keyEquivalent = "" }
        alert.buttons[2].keyEquivalent = "\u{1b}"
        let said = answer(alert)
        guard said != .alertThirdButtonReturn else { return }
        withAnimation(.easeOut(duration: 0.2)) { clear(spheres: said == .alertSecondButtonReturn, ru: ru) }
    }

    func clear(spheres: Bool = false, ru: Bool) {
        keepCopy()
        switch step {
        case .am:
            change(did: ru ? "Все пункты убраны" : "All points taken away") { $0.centre.points = [] }
        case .spheres: change(did: ru ? "Все сферы убраны" : "All spheres taken away") { own in own.spheres.map(\.id).forEach { own.removeSphere($0) } }
        case .links: change(did: ru ? "Связи сброшены" : "Links reset") { $0.untie() }
        default:
            change(did: spheres ? (ru ? "Раскладка и сферы убраны" : "Sorting and spheres taken away") : ru ? "Раскладка сброшена" : "Sorting reset") { own in
                own.centre.points.map(\.id).forEach { own.place($0, in: nil) }
                if spheres { own.spheres.map(\.id).forEach { own.removeSphere($0) } }
            }
            picked = nil
            show(.sort, grouped: false)
        }
    }

    // MARK: Spheres

    func addSphere() {
        let text = sphereDraft
        if !sphereDraft.isEmpty { sphereDraft = "" }
        let names = OwnMandala.lines(text), was = mandala.spheres.count
        change { $0.addSpheres(text) }
        let there = Set(mandala.spheres.map { OwnReply.key($0.name) })
        if names.contains(where: { !there.contains(OwnReply.key($0)) }) { say(ru ? "Сфер ровно 8, больше не добавить" : "There are exactly 8 spheres, no more can come") }
        else if !names.isEmpty, mandala.spheres.count == was { say(ru ? "Такая сфера уже есть" : "There is such a sphere already") }
    }

    func removeSphere(_ sphere: OwnMandala.Sphere, ru: Bool) {
        if editing == sphere.id { editing = nil }
        change(did: ru ? "Сфера убрана" : "Sphere taken away") { $0.removeSphere(sphere.id) }
    }

    var current: OwnMandala.Point? {
        let left = mandala.unsorted
        return left.first { $0.id == picked } ?? left.first
    }

    func place(_ point: UUID, in sphere: UUID?, ru: Bool) {
        finishEdit()
        let name = mandala.spheres.first { $0.id == sphere }?.name
        change(did: name.map { ru ? "Пункт в сфере «\($0)»" : "Point in “\($0)”" } ?? (ru ? "Пункт без сферы" : "Point without a sphere")) { $0.place(point, in: sphere) }
    }

    /// The point at hand to a sphere, and the next one comes to hand.
    func send(to index: Int, ru: Bool) {
        guard mandala.spheres.indices.contains(index), let point = current else { return }
        let at = mandala.unsorted.firstIndex { $0.id == point.id } ?? 0
        place(point.id, in: mandala.spheres[index].id, ru: ru)
        let left = mandala.unsorted
        picked = left.isEmpty ? nil : left[min(at, left.count - 1)].id
    }

    // MARK: With a neural network

    /// A word on what happened; what can be taken back stays so under it.
    private func say(_ word: String) {
        quieting?.cancel()
        trouble = word
        let later = DispatchWorkItem { [weak self] in withAnimation(.easeOut(duration: 0.25)) { self?.trouble = nil } }
        quieting = later
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: later)
    }

    func hush() { trouble = nil }

    func copyTask(ru: Bool) {
        settle()
        let name = mandala.centre.name
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(OwnReply.task(mandala, title: name.isEmpty ? (ru ? "Кто я есть" : "Who I am") : name, ru: ru), forType: .string)
        withAnimation(.easeOut(duration: 0.2)) { say(ru ? "Скопировано с заданием. Вставьте в чат с нейросетью" : "Copied with the task. Paste it into a chat") }
    }

    func pasteReply(ru: Bool) {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        if !lay(text, ru: ru) { say(ru ? "Это не похоже на ответ. Скопируйте его целиком" : "This does not look like the answer. Copy all of it") }
    }

    /// An answer pasted: its spheres, and the points in them.
    private func lay(_ text: String, ru: Bool) -> Bool {
        if OwnReply.isTask(text) {
            say(ru ? "Это само задание. Вставьте его в чат, а сюда – ответ" : "This is the task itself. Paste it into a chat, and the answer here")
            return true
        }
        if OwnReply.gather(text, for: mandala) != nil {
            settle()
            guard let gathered = OwnReply.gather(text, for: mandala) else { return false }
            guard points.count > mandala.unsorted.count else { gather(gathered, ru: ru); return true }
            // The question comes after the key is let through.
            DispatchQueue.main.async {
                if self.ask(ru ? "Собрать всё заново?" : "Gather it all anew?",
                            ru ? "Пункты встанут так, как в ответе: главные, а ваши внутри них. Прежняя раскладка сохранится копией, и сразу после этого можно нажать «Отменить»."
                               : "The points go as in the answer: main ones, with yours inside. The sorting as it was is kept as a copy, and right after you can press “Undo”.",
                            ru ? "Собрать" : "Gather", ru: ru) {
                    withAnimation(.easeOut(duration: 0.2)) { self.gather(gathered, ru: ru) }
                }
            }
            return true
        }
        // Anything else leaves what is being typed alone.
        guard OwnReply.read(text, for: mandala) != nil else { return false }
        settle()
        guard let plan = OwnReply.read(text, for: mandala) else { return false }
        let sorted = points.count - mandala.unsorted.count
        guard sorted > 0 else { lay(plan, rest: false, ru: ru); return true }
        // The question comes after the key is let through.
        DispatchQueue.main.async {
            let choice = self.askLay(sorted, ru: ru)
            if choice != .cancel { withAnimation(.easeOut(duration: 0.2)) { self.lay(plan, rest: choice == .add, ru: ru) } }
        }
        return true
    }

    func gather(_ gathered: OwnReply.Gathered, ru: Bool) {
        var next = mandala
        next.gather(gathered.spheres)
        next.ready = nil
        if next != mandala { keepCopy() }
        let mains = gathered.mains.count, new = gathered.mains.filter(\.from.isEmpty).count, mine = points.count - gathered.left.count, left = gathered.left.count
        var did = ru ? "Главных пунктов: \(mains), ваших внутри: \(mine)" : "Main points: \(mains), yours inside: \(mine)"
        if new > 0 { did += ru ? ", новых: \(new)" : ", new: \(new)" }
        if left > 0 { did += ru ? ", без сферы: \(left)" : ", without a sphere: \(left)" }
        change(did: did) { $0 = next }
        if before?.did != did { say(did) }
        show(.sort, grouped: true)
    }

    /// Main points whose own ones are looked at.
    @Published private(set) var unfolded: Set<UUID> = []
    func unfold(_ point: UUID) { if unfolded.remove(point) == nil { unfolded.insert(point) } }

    func lead(_ point: UUID, with index: Int, ru: Bool) {
        finishEdit()
        change(did: ru ? "Пункт заменён" : "Point replaced") { $0.lead(point, with: index) }
    }

    func takeOut(_ point: UUID, _ index: Int, ru: Bool) {
        finishEdit()
        change(did: ru ? "Пункт снова отдельно" : "The point is on its own again") { $0.takeOut(point, index) }
    }

    func lay(_ plan: OwnReply.Plan, rest: Bool, ru: Bool) {
        let was = mandala.unsorted.count
        var next = mandala
        if rest { next.layRest(plan.spheres.map { ($0.name, $0.points) }) } else {
            next.lay(plan.spheres.map { ($0.name, $0.points) })
            for point in plan.nowhere { next.place(point, in: nil) }
        }
        next.ready = nil
        let left = next.unsorted.count, n = rest ? was - left : plan.count, m = rest ? next.spheres.count : plan.spheres.count
        if next != mandala { keepCopy() }
        let did = ru ? "\(IdeaStore.ruPlural(n, "Разложен", "Разложено", "Разложено")) \(n) \(IdeaStore.ruPlural(n, "пункт", "пункта", "пунктов")) по \(m) \(IdeaStore.ruPlural(m, "сфере", "сферам", "сферам"))" + (left > 0 ? ", осталось \(left)" : "")
                     : "\(n) points in \(m) spheres" + (left > 0 ? ", \(left) left" : "")
        let odd = plan.strange
        let more = odd == 0 ? "" : ru ? ", не узнано строк: \(odd)" : ", lines not known: \(odd)"
        change(did: did + more) { $0 = next }
        if before?.did != did + more { say(did + more) }
        show(.sort, grouped: true)
    }

    /// ⌘V: an answer goes to the spheres, a list to the points; a line or
    /// two of words stays for the field.
    func paste(_ text: String, ru: Bool) -> Bool {
        if lay(text, ru: ru) { return true }
        guard OwnMandala.lines(text).count > 1, step != .links else { return false }
        let known = Set(points.map { OwnReply.key($0.text) }), lines = OwnMandala.lines(text)
        if OwnReply.isPiece(text, of: mandala) || step == .sort {
            say(ru ? "Это не похоже на целый ответ. Скопируйте его целиком" : "This does not look like the whole answer. Copy all of it")
        } else if step == .fill {
            guard let sphere = filled else { return false }
            settle()
            filling = sphere.id
            let new = lines.filter { !known.contains(OwnReply.key($0)) }
            guard !new.isEmpty else { say(ru ? "Все эти пункты уже есть" : "All these points are here already"); return true }
            change(did: ru ? "Дописано в «\(sphere.name)»: \(new.count)" : "Added to “\(sphere.name)”: \(new.count)") { $0.centre.points += new.map { OwnMandala.Point(text: $0, sphere: sphere.id) } }
        } else if step == .spheres {
            if lines.count > 20 || lines.contains(where: { known.contains(OwnReply.key($0)) }) {
                say(ru ? "Это не похоже на названия сфер" : "These do not look like spheres")
            } else {
                settle()
                change(did: ru ? "Сферы добавлены" : "Spheres added") { $0.addSpheres(text) }
            }
        } else {
            // The question comes after the key is let through.
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.2)) { self.take(text, ru: ru) } }
        }
        return true
    }

    func addDraft() {
        let text = draft
        if !draft.isEmpty { draft = "" }
        change { $0.add(text) }
    }

    func beginEdit(_ point: OwnMandala.Point) { beginEdit(point.id, point.text) }

    func beginEdit(_ id: UUID, _ now: String) {
        finishEdit()
        finishName()
        words = now
        editing = id
    }

    func finishEdit() {
        guard let id = editing else { return }
        editing = nil
        if let index = mandala.spheres.firstIndex(where: { $0.id == id }) {
            // No name at all, or one already there, and the old one stays.
            let name = OwnMandala.lines(words).joined(separator: " ")
            guard !name.isEmpty else { return }
            guard !mandala.spheres.contains(where: { $0.id != id && OwnReply.key($0.name) == OwnReply.key(name) }) else {
                return say(ru ? "Такая сфера уже есть" : "There is such a sphere already")
            }
            change { $0.spheres[index].name = name }
            return
        }
        var gone: (point: OwnMandala.Point, index: Int)?
        change { gone = $0.edit(id, words) }
        if let gone { keep(gone) }
    }

    func beginName(_ now: String) {
        finishEdit()
        name = now
        naming = true
    }

    func finishName() {
        guard naming else { return }
        naming = false
        let text = OwnMandala.lines(name).joined(separator: " ")
        if !text.isEmpty { change { $0.centre.name = text } }
    }

    /// A point or the heading is being changed.
    var changing: Bool { editing != nil || naming }

    /// Esc: a change under way is let go of, or the sphere links go from, and
    /// self-work stays open.
    func escape() -> Bool {
        guard editing != nil || naming else {
            if adding != nil { adding = nil; return true }
            // What lies over the picture goes first.
            if timing != nil { timing = nil; return true }
            if told != nil { told = nil; return true }
            let seen = UserDefaults.standard, look = seen.string(forKey: DefaultsKey.selfWorkOwnMode).flatMap(OwnMode.init) ?? .walk
            if mandala.isReady, linking, look == .grid, web.sphere != nil, seen.bool(forKey: DefaultsKey.selfWorkOwnFlow) { web = web.fewer; return true }
            if mandala.isReady, linking, look == .walk, walk.sphere != nil, seen.bool(forKey: DefaultsKey.selfWorkOwnFlow) { walk = walk.fewer; return true }
            if opened != nil, mandala.isReady, !linking { opened = nil; return true }
            if inside, mandala.isReady, !linking { inside = false; return true }
            guard step == .links, linking, tied != nil, !mandala.isReady else { return false }
            letGo()
            return true
        }
        editing = nil
        naming = false
        return true
    }

    func remove(_ point: OwnMandala.Point) {
        // With the words typed so far, if it is put back.
        finishEdit()
        var gone: (point: OwnMandala.Point, index: Int)?
        change { gone = $0.edit(point.id, "") }
        if let gone { keep(gone) }
    }

    private func keep(_ gone: (point: OwnMandala.Point, index: Int)) {
        let before = removed
        forget()
        removed = before + [gone]
        forget(after: 10)
    }

    private func forget() {
        forgetting?.cancel()
        removed = []; loaded = []; trouble = nil; before = nil
    }

    private func forget(after seconds: Double) {
        let later = DispatchWorkItem { [weak self] in withAnimation(.easeOut(duration: 0.25)) { self?.forget() } }
        forgetting = later
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: later)
    }

    func putBack() {
        guard let gone = removed.last else { return }
        let rest = removed.dropLast()
        forget()
        if !rest.isEmpty { removed = Array(rest); forget(after: 10) }
        change { $0.put(gone.point, at: gone.index) }
    }

    // MARK: A whole list

    /// Every line of a list as a point, after those already there; a line
    /// that is there already is not doubled.
    @discardableResult
    func load(_ text: String) -> Bool {
        settle()
        let before = points.count, known = Set(points.map { OwnReply.key($0.text) })
        let new = OwnMandala.lines(text).filter { !known.contains(OwnReply.key($0)) }
        // Bare lines already, whatever they begin with.
        change { $0.centre.points += new.map { OwnMandala.Point(text: $0) } }
        guard points.count > before else { return false }
        forget()
        loaded = Array(points[before...])
        forget(after: 60)
        return true
    }

    func unload() {
        let list = loaded
        forget()
        if list.contains(where: { $0.id == editing }) { editing = nil }
        change { $0.drop(list) }
    }

    func load(_ file: URL, ru: Bool) {
        // A list of thoughts, not a book: more than a megabyte is a wrong file.
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        var used = String.Encoding.utf8
        if size <= 1_000_000, let text = (try? String(contentsOf: file, encoding: .utf8)) ?? (try? String(contentsOf: file, usedEncoding: &used)),
           !text.contains("\0"), !OwnMandala.lines(text).isEmpty {
            if lay(text, ru: ru) { return }
            if OwnReply.isPiece(text, of: mandala) {
                say(ru ? "Это не похоже на целый ответ нейросети" : "This does not look like the whole answer")
            } else {
                // The file window, or what was dropped, goes away first.
                DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.2)) { self.take(text, ru: ru) } }
            }
            return
        }
        say(ru ? "В файле «\(file.lastPathComponent)» не нашлось списка" : "No list found in “\(file.lastPathComponent)”")
    }

    /// The file window, over self-work.
    func pick(ru: Bool) {
        guard !picking else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText] + ["md", "markdown", "txt"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = ru ? "Загрузить" : "Load"
        panel.message = ru ? "Файл .md или .txt: каждая строка станет пунктом" : "A .md or .txt file: every line becomes a point"
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 5)
        picking = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            self?.picking = false
            self?.keysBack()
            guard response == .OK, let url = panel.url else { return }
            withAnimation(.easeOut(duration: 0.2)) { self?.load(url, ru: ru) }
        }
    }

    /// What has just happened, and the word that takes it back.
    func news(_ ru: Bool) -> [String]? {
        if let trouble { return [trouble] }
        if !removed.isEmpty { return [ru ? "Пункт убран" : "Point taken away", ru ? "Вернуть" : "Put back"] }
        if let before { return [before.did, ru ? "Отменить" : "Undo"] }
        let n = loaded.count
        guard n > 0, step == .am else { return nil }
        return [ru ? "\(IdeaStore.ruPlural(n, "Добавлен", "Добавлено", "Добавлено")) \(n) \(IdeaStore.ruPlural(n, "пункт", "пункта", "пунктов"))" : "\(n) added",
                ru ? "Отменить" : "Undo"]
    }

    func takeBack() {
        if trouble != nil { hush() } else if !removed.isEmpty { putBack() } else if before != nil { undo() } else { unload() }
    }

    func swap(_ index: Int, _ other: Int) { change { $0.swap(index, other) } }
}

// MARK: - Look

/// The way from the middle outward, one step at a time.
enum OwnStep: Int, CaseIterable {
    case am, spheres, sort, fill, links
    var next: OwnStep? { OwnStep(rawValue: rawValue + 1) }
    func help(_ ru: Bool) -> String {
        switch self {
        case .am: return ru ? "Опишите себя полностью, по пунктам" : "Describe yourself in full, point by point"
        case .spheres: return ru ? "Без чего это не случится" : "What it cannot happen without"
        case .sort: return ru ? "Каждый пункт в свою сферу" : "Each point to its sphere"
        case .fill: return ru ? "В каждой сфере не меньше восьми пунктов" : "At least eight points in every sphere"
        case .links: return ru ? "Какая сфера что запускает, и вся мандала целиком" : "Which sphere sets off which, and the whole mandala"
        }
    }
    func title(_ ru: Bool) -> String {
        switch self {
        case .am: return ru ? "Я есть" : "I am"
        case .spheres: return ru ? "Сферы" : "Spheres"
        case .sort: return ru ? "Раскладка" : "Sorting"
        case .fill: return ru ? "Дописать" : "Filling in"
        case .links: return ru ? "Связи" : "Links"
        }
    }
}

/// The middle's measures: buttons one's hand finds at once, beside rows of 38.
enum OwnSize {
    /// The steps, and the switch beside them.
    static let bar: CGFloat = 38
    static let button: CGFloat = 34
    static let round: CGFloat = 30
    /// The ring with its cards, wider than a step's column.
    static let wheel: CGFloat = 1180
}

/// What is being written in the middle column.
enum OwnField: Hashable { case new, point(UUID), name, sphere, more }

/// A column in the middle, the same as the red and the green one beside it:
/// one writes oneself down in it, point by point.
struct OwnMandalaView: View {
    @ObservedObject var model: SelfWorkModel
    @ObservedObject private var store = OwnMandalaStore.shared
    let size: CGSize
    /// Where the steps stand, and the height the side columns centre on.
    let top: CGFloat
    let centre: CGFloat
    let ru: Bool

    @FocusState private var focus: OwnField?
    @State private var over: UUID?
    @State private var overName = false
    @State private var dropping = false
    @State private var content: CGFloat = 0
    @State private var inputHeight: CGFloat = SelfWorkRow.height
    @State private var height: CGFloat = 0
    @State private var heights: [UUID: CGFloat] = [:]
    /// The point being dragged, how far it is from its place, and how far
    /// its place itself has moved.
    @State private var dragged: UUID?
    @State private var shift: CGFloat = 0
    @State private var passed: CGFloat = 0

    /// About as wide as the steps over it.
    static let width: CGFloat = 520
    private static let pad: CGFloat = 18, header: CGFloat = OwnSize.round, gap: CGFloat = 12
    private var least: CGFloat { top + OwnSize.bar + 14 }
    private var most: CGFloat { size.height - (size.width < 600 ? 104 : 54) }
    /// The room for a step between the column's edges and over its foot.
    private var inside: CGFloat { most - least - 2 * Self.pad - Self.gap - OwnFoot.height }
    private var title: String { store.mandala.centre.name.isEmpty ? (ru ? "Кто я есть" : "Who I am") : store.mandala.centre.name }

    var body: some View {
        // Level with the side columns, but never over the steps nor off the bottom.
        // With spheres over the points its top stays put: none may slip from under the pointer as the points go.
        let y = store.step == .sort || store.step == .fill ? least + height / 2 : max(least + height / 2, min(centre, most - height / 2))
        ZStack(alignment: .topLeading) {
            Group {
                if store.mandala.isReady { OwnReadyBar(model: model, width: size.width, ru: ru) } else { steps }
            }
            .position(x: size.width / 2, y: top + OwnSize.bar / 2)
            .zIndex(1)
            if store.step == .links {
                OwnLinks(model: model, title: title, size: size, top: top, ru: ru).transition(.opacity)
            } else {
                columnBody
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    .position(x: size.width / 2, y: y)
                if store.news(ru) != nil { undo.frame(maxWidth: size.width - 16).position(x: size.width / 2, y: y + height / 2 + 8 + OwnSize.bar / 2).transition(.opacity) }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.2), value: store.news(ru))
        .onAppear {
            // The keys are its own from the start: ⌘V, and a sphere's number.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard model.shown, model.ownShown else { return }
                model.takeKeys?()
                // Empty, it is ready to be written in.
                if store.points.isEmpty { focus = .new }
            }
        }
        .onDisappear { store.settle() }
        // Sorted by the number keys too.
        .onChange(of: store.step) { model.takeKeys?() }
        .onChange(of: focus) { old, new in
            // Only the point that lost the caret, not one opened meanwhile.
            if case .point(let id) = old, new != old, store.editing == id { store.finishEdit() }
            if old == .name, new != .name { store.finishName() }
        }
    }

    // MARK: Steps

    private var steps: some View {
        let short = size.width < 860
        return HStack(spacing: 2) {
            ForEach(OwnStep.allCases, id: \.self) { step in
                let on = step == store.step, pale = on ? 1 : 0.7
                HStack(spacing: 6) {
                    Group {
                        if store.done(step) { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(MandalaStyle.sun) }
                        else { Text("\(step.rawValue + 1)").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white.opacity(pale)) }
                    }
                    .frame(minWidth: 12)
                    if on || !short {
                        Text(step.title(ru)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(pale))
                    }
                }
                .padding(.horizontal, short && !on ? 11 : 14).frame(height: OwnSize.bar - 6)
                .background(Capsule().fill(.white.opacity(on ? 0.16 : 0.001)))
                .contentShape(Capsule())
                .onTapGesture { focus = nil; withAnimation(.easeInOut(duration: 0.22)) { store.go(step) } }
                .help(step.help(ru))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(3)
        .background { AlertCardBackground(shape: RoundedRectangle(cornerRadius: OwnSize.bar / 2, style: .circular), soft: true) }
        .fixedSize()
    }

    // MARK: Column

    private var columnBody: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            switch store.step {
            case .spheres: OwnSpheres(focus: $focus, title: title, room: inside, ru: ru)
            case .sort: OwnSorting(focus: $focus, room: inside, ru: ru)
            case .fill: OwnFilling(focus: $focus, room: inside, ru: ru)
            default:
                header
                list
                if store.points.isEmpty { hint }
            }
            if store.step != .am || !store.points.isEmpty { OwnFoot(ru: ru) }
        }
        .padding(Self.pad)
        .frame(width: min(Self.width, size.width))
        // Over other windows, not beside them: a little darker, so what lies behind does not mix with the words.
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.black.opacity(0.3)))
        .background(SelfWorkColumnShape(leftFlat: false, rightFlat: false))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(.white.opacity(dropping ? 0.6 : 0), lineWidth: 1).allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        // A click beside the words puts what is typed down, and never closes self-work.
        .onTapGesture { focus = nil }
        .dropDestination(for: URL.self) { files, _ in
            guard let file = files.first(where: \.isFileURL) else { return false }
            withAnimation(.easeOut(duration: 0.2)) { store.load(file, ru: ru) }
            return true
        } isTargeted: { dropping = $0 }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sun.max.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(MandalaStyle.sun)
                .shadow(color: MandalaStyle.sun.opacity(0.7), radius: 4)
            heading
            Spacer(minLength: 4)
            if !store.points.isEmpty {
                Text(count).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).lineLimit(1).fixedSize()
            }
            HStack(spacing: 6) {
                if !store.points.isEmpty {
                    SelfWorkRoundButton(symbol: "trash", size: OwnSize.round, help: ru ? "Убрать все пункты" : "Take all points away") { store.askClear(ru: ru) }
                }
                SelfWorkRoundButton(symbol: "arrow.down.doc", size: OwnSize.round, help: loadHelp) { store.pick(ru: ru) }
                SelfWorkRoundButton(symbol: "plus", size: OwnSize.round, help: ru ? "Добавить пункт" : "Add a point") { focus = .new }
            }
        }
        .frame(height: Self.header)
    }

    private var count: String {
        let n = store.points.count
        return ru ? "\(n) \(IdeaStore.ruPlural(n, "пункт", "пункта", "пунктов"))" : "\(n) \(n == 1 ? "point" : "points")"
    }

    private var loadHelp: String {
        ru ? "Загрузить список из файла .md или .txt: каждая строка станет пунктом. Можно перетащить файл сюда или вставить список через ⌘V"
           : "Load a list from a .md or .txt file: every line becomes a point. Or drop the file here, or paste a list with ⌘V"
    }

    @ViewBuilder private var heading: some View {
        Group {
            if store.naming {
                TextField("", text: $store.name).textFieldStyle(.plain)
                    .focused($focus, equals: .name)
                    .onSubmit { store.finishName(); refocus() }
                    .onAppear { DispatchQueue.main.async { focus = .name } }
            } else {
                HStack(spacing: 6) {
                    Text(title).lineLimit(1)
                    Image(systemName: "pencil").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                        .opacity(overName ? 1 : 0)
                }
                .contentShape(Rectangle())
                .onHover { overName = $0 }
                .onTapGesture { store.beginName(title) }
                .help(ru ? "Изменить оглавление" : "Change the heading")
                .accessibilityAddTraits(.isButton)
            }
        }
        .font(.system(size: 14.5, weight: .semibold))
    }

    private var hint: some View {
        VStack(spacing: 12) {
            Text(ru ? "Опишите себя полностью: всё, что приходит.\nEnter – следующий пункт" : "Describe yourself in full: all that comes.\nEnter for the next point")
                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.45)).multilineTextAlignment(.center).lineSpacing(2)
            OwnButton(symbol: "arrow.down.doc", title: ru ? "Загрузить список" : "Load a list", help: loadHelp) { store.pick(ru: ru) }
        }
        .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 4)
    }

    /// Back to the new point's line, ready for the next one.
    private func refocus() { DispatchQueue.main.async { focus = .new } }

    /// The points, scrolling when there are many, and the new one's line
    /// always in sight under them.
    private var list: some View {
        let room = max(SelfWorkRow.height, inside - Self.header - Self.gap - inputHeight - SelfWorkRow.gap)
        return VStack(spacing: SelfWorkRow.gap) {
            if !store.points.isEmpty { points(min(room, content), scrolls: content > room + 1) }
            input.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inputHeight = $0 }
        }
    }

    private func points(_ height: CGFloat, scrolls: Bool) -> some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                VStack(spacing: SelfWorkRow.gap) {
                    ForEach(Array(store.points.enumerated()), id: \.element.id) { index, point in
                        row(index, point)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[point.id] = $0 }
                            .offset(y: dragged == point.id ? shift : 0)
                            .zIndex(dragged == point.id ? 1 : 0)
                            // The lifted one stays under the pointer while the others make way.
                            .transaction { if dragged == point.id { $0.animation = nil } }
                    }
                }
                .coordinateSpace(name: "own-points")
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { content = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(!scrolls)
            .frame(height: height)
            .onChange(of: store.points.map(\.id)) { old, new in
                guard new.count > old.count else { return }
                // A loaded list from its start, a new point at the end, one put back where it was.
                let known = Set(old)
                guard let first = new.first(where: { !known.contains($0) }) else { return }
                let anchor: UnitPoint = first == new.last ? .bottom : new.last.map(known.contains) == true ? .center : .top
                DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(first, anchor: anchor) } }
            }
            .onChange(of: content) {
                if let id = store.editing { reader.scrollTo(id) }
            }
        }
    }

    private func number(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.42))
            .frame(minWidth: 16, alignment: .trailing)
    }

    private func row(_ index: Int, _ point: OwnMandala.Point) -> some View {
        let editing = store.editing == point.id, lifted = dragged == point.id
        let hot = over == point.id && dragged == nil && !editing
        return HStack(spacing: 9) {
            number(index + 1)
            if editing {
                TextField("", text: $store.words, axis: .vertical).textFieldStyle(.plain).lineLimit(1...6)
                    .focused($focus, equals: .point(point.id))
                    .onSubmit { store.finishEdit(); refocus() }
                    .onAppear { DispatchQueue.main.async { focus = .point(point.id) } }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(point.text).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.trailing, 74)
        .modifier(OwnCapsule(lit: editing || lifted || hot, solid: lifted))
        .onTapGesture { if !editing { store.beginEdit(point) } }
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                Group {
                    icon("line.3.horizontal").gesture(drag(point)).help(ru ? "Потяните, чтобы переставить" : "Drag to move")
                    Button { withAnimation(.easeOut(duration: 0.18)) { store.remove(point) } } label: { icon("xmark") }
                        .buttonStyle(.plain).help(ru ? "Убрать пункт" : "Take the point away")
                }
                .opacity(hot || lifted ? 1 : 0)
                .allowsHitTesting(hot || lifted)
                OwnPencil(on: editing, bright: hot, ru: ru) { store.beginEdit(point) }
            }
            .padding(.trailing, 6)
        }
        // Already in a sphere: which one, on the row's own dot.
        .overlay(alignment: .trailing) {
            if !hot, !lifted, !editing, let sphere = store.mandala.spheres.first(where: { $0.id == point.sphere }) {
                Circle().fill(MandalaStyle.sun.opacity(0.75)).frame(width: 5, height: 5).padding(.trailing, 42)
                    .accessibilityLabel(sphere.name)
            }
        }
        .help(store.mandala.spheres.first { $0.id == point.sphere }.map { ru ? "Сфера «\($0.name)»" : "Sphere “\($0.name)”" } ?? "")
        .onHover { inside in if inside { over = point.id } else if over == point.id { over = nil } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: ru ? "Изменить" : "Change") { store.beginEdit(point) }
        .accessibilityAction(named: ru ? "Убрать" : "Take away") { store.remove(point) }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
            .frame(width: 28, height: 32).contentShape(Rectangle())
    }

    private var input: some View {
        HStack(spacing: 9) {
            number(store.points.count + 1)
            TextField("", text: $store.draft, prompt: Text(ru ? "Новый пункт" : "New point").foregroundStyle(.white.opacity(0.4)), axis: .vertical)
                .textFieldStyle(.plain).lineLimit(1...6)
                .focused($focus, equals: .new)
                .onSubmit { withAnimation(.easeOut(duration: 0.18)) { store.addDraft() }; refocus() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(OwnCapsule(lit: focus == .new, dim: focus != .new))
        .onTapGesture { focus = .new }
    }

    // MARK: Moving

    private func drag(_ point: OwnMandala.Point) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("own-points"))
            .onChanged { value in
                if dragged != point.id { focus = nil; dragged = point.id; passed = 0 }
                shift = value.translation.height - passed
                while let index = store.points.firstIndex(where: { $0.id == point.id }) {
                    let down = shift > 0, other = index + (down ? 1 : -1)
                    guard store.points.indices.contains(other) else { break }
                    let step = (heights[store.points[other].id] ?? SelfWorkRow.height) + SelfWorkRow.gap
                    guard abs(shift) > step / 2 else { break }
                    withAnimation(.easeOut(duration: 0.16)) { store.swap(index, other) }
                    passed += down ? step : -step
                    shift = value.translation.height - passed
                }
            }
            .onEnded { _ in
                withAnimation(.easeOut(duration: 0.16)) { shift = 0; dragged = nil }
                passed = 0
            }
    }

    private var undo: some View {
        let news = store.news(ru)
        return Button {
            withAnimation(.easeOut(duration: 0.18)) { store.takeBack() }
        } label: {
            HStack(spacing: 7) {
                Text(news?.first ?? "").foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                if let word = news?.dropFirst().first { Text(word) }
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 18).frame(height: OwnSize.bar)
            .background { AlertCardBackground(shape: RoundedRectangle(cornerRadius: OwnSize.bar / 2, style: .circular), soft: true) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A row as in the side columns, its rim the sun's colour; one with more
/// words grows, its corners the same.
struct OwnCapsule: ViewModifier {
    var lit = false, dim = false, solid = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SelfWorkRow.height / 2, style: .circular)
        content
            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.92))
            .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 9)
            .frame(minHeight: SelfWorkRow.height)
            // Lifted over the others, it hides them.
            .background(shape.fill(.black.opacity(solid ? 0.75 : 0)))
            .background(shape.fill(.white.opacity(lit ? 0.11 : dim ? 0.03 : 0.07)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [MandalaStyle.sun.opacity(dim ? 0.16 : lit ? 0.6 : 0.38), .white.opacity(0.05)],
                                                       startPoint: .leading, endPoint: .trailing), lineWidth: 0.8))
            .contentShape(shape)
    }
}
