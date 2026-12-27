// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

// MARK: - With a neural network

/// The points handed to any chat with a neural network, and its answer read
/// back: headings are spheres, the lines under them points already written.
/// Nothing is sent from here; one copies and pastes it oneself.
enum OwnReply {
    struct Sphere: Equatable { var name: String; var points: [UUID] = [] }
    struct Plan: Equatable {
        var spheres: [Sphere] = []
        /// Points it found no sphere for.
        var nowhere: [UUID] = []
        /// Lines that are none of one's points.
        var strange = 0
        var count: Int { spheres.reduce(0) { $0 + $1.points.count } }
    }

    static let best = 8
    private static let marks = ["Собери мои пункты по сферам: в каждой 8 главных.", "Gather my points into spheres: 8 main ones in each.",
                                "Разложи мои пункты по сферам.", "Sort my points into spheres."]
    private static let nowhere = ["без сферы", "no sphere"]

    /// Always there: the rest is built on them.
    static func must(_ ru: Bool) -> [(name: String, about: String)] {
        ru ? [("Сердце и состояние", "что я чувствую и в каком я состоянии: любовь, радость, покой, единство, дух"),
              ("Тело и чистота", "тело, здоровье, энергия, чистота тела, мыслей и пространства"),
              ("Воля", "мой выбор, решения, смелость, твёрдость, действие")]
           : [("Heart and state", "what I feel and the state I am in: love, joy, calm, oneness, spirit"),
              ("Body and purity", "body, health, energy, purity of body, thoughts and space"),
              ("Will", "my choice, decisions, courage, firmness, action")]
    }

    /// What tells that one of them is there under another name.
    private static let signs = [["сердц", "состояни", "heart", "state"], ["тело", "тела", "чистот", "body", "purity"], ["воля", "воли", "волю", "will"]]
    private static let spirit = ["дух", "душа", "духовность", "spirit", "soul"]

    /// Those of them with no sphere yet, by any of their words.
    static func missing(_ own: OwnMandala, _ ru: Bool) -> [(name: String, about: String)] {
        let there = own.spheres.flatMap { key($0.name).split(separator: " ") }
        return zip(must(ru), signs).filter { _, signs in !there.contains { word in signs.contains { word.hasPrefix($0) } } }.map(\.0)
    }

    static func isTask(_ text: String) -> Bool { marks.contains { text.contains($0) } }

    static func task(_ own: OwnMandala, title: String, ru: Bool) -> String {
        let names = own.spheres.map(\.name), must = Array(missing(own, ru).prefix(max(0, best - names.count))), free = max(0, best - names.count - must.count), more = must.count + free, all = names.count + more, n = own.centre.points.count
        let noSpirit = !must.isEmpty && !names.contains { spirit.contains(key($0)) } && must[0].name == Self.must(ru)[0].name
        var out = [marks[ru ? 0 : 1], ""]
        if ru {
            out += ["Ниже список «\(title)»: так я описываю себя. Вокруг него стоят сферы: то, без чего это целое не случится. Всего их будет \(all).", ""]
            if !names.isEmpty {
                out += ["Эти сферы уже выбраны, оставь их названия как есть:"] + names.map { "- \($0)" } + [""]
            }
            if more > 0 {
                if !must.isEmpty {
                    out += ["Обязательные сферы. Это основа, через них строится всё остальное. Названия возьми слово в слово:"]
                        + must.map { "- \($0.name): \($0.about)." } + (noSpirit ? ["Отдельную сферу «Дух» или «Душа» не делай: это часть сферы «\(must[0].name)»."] : []) + [""]
                }
                if free > 0 {
                    out += ["К ним добавь ещё \(free), чтобы всего стало ровно \(all). Как выбирать:",
                            "- Посмотри на все пункты и спроси: «Без чего это не случится?»",
                            "- Проверь каждую новую сферу: «Если её убрать, целое всё равно случится?» Если да, она лишняя, возьми другую. Если нет, оставь.",
                            "- Новые сферы не повторяют друг друга и те, что уже названы. Название: одно-три слова, конкретно, из моей жизни.", ""]
                }
            } else { out += ["Новых сфер не добавляй.", ""] }
            out += ["Как собирать:",
                    "- В каждой сфере ровно \(best) главных пунктов: столько легко держать в фокусе.",
                    "- Близкие по смыслу пункты объединяй в один главный: короткая сильная фраза, до 60 знаков, моими словами и в том же виде, в каком написаны мои пункты.",
                    "- Ничего не теряй: каждый мой пункт от 1 до \(n) стоит ровно под одним главным. Сначала объединяй самое близкое.",
                    "- Если пункт не с чем объединить, он сам становится главным, слова оставь как есть.",
                    "- Пункт ставь в самую близкую по смыслу сферу, а не по одному слову. О том, что я чувствую или какой я внутри, – к сердцу и состоянию, если такая сфера есть.",
                    "- Если на сферу моих пунктов не хватает, допиши главные до \(best) в том же духе и под каждым таким поставь «- новое».", "",
                    "Перед ответом проверь: сфер ровно \(all), \(must.isEmpty ? "" : "все обязательные на месте, ")в каждой ровно \(best) главных, каждый мой пункт от 1 до \(n) стоит один раз.", "",
                    "Ответь одним блоком кода, без пояснений, ровно в таком виде. Главный идёт с номером, под ним через тире мои пункты, которые в нём, с их номерами и словами:", "",
                    "```", "# Название сферы", "1. Главный пункт", "- 3. Мой пункт", "- 12. Мой пункт", "2. Главный пункт", "- 7. Мой пункт", "3. Главный пункт", "- новое", "",
                    "# Название сферы", "1. Главный пункт", "- 5. Мой пункт", "```", "",
                    "Мои пункты:"]
        } else {
            out += ["Below is my list “\(title)”: how I describe myself. Around it stand spheres: what the whole cannot happen without. There will be \(all) of them.", ""]
            if !names.isEmpty {
                out += ["These spheres are chosen already, keep their names as they are:"] + names.map { "- \($0)" } + [""]
            }
            if more > 0 {
                if !must.isEmpty {
                    out += ["Spheres that must be there. They are the ground everything else is built on. Take the names word for word:"]
                        + must.map { "- \($0.name): \($0.about)." } + (noSpirit ? ["Make no separate sphere “Spirit” or “Soul”: it is part of “\(must[0].name)”."] : []) + [""]
                }
                if free > 0 {
                    out += ["To these add \(free) more, to make exactly \(all) in all. How to choose:",
                            "- Look at all the points and ask: “What can this not happen without?”",
                            "- Test each new sphere: “Without it, does the whole still happen?” If yes, take another. If no, keep it.",
                            "- New spheres repeat neither each other nor those named already. A name is one to three words, concrete, from my life.", ""]
                }
            } else { out += ["Add no new spheres.", ""] }
            out += ["How to gather:",
                    "- Exactly \(best) main points in every sphere: as many as are easy to keep in focus.",
                    "- Join points close in meaning into one main point: a short strong phrase, up to 60 characters, in my words and in the form my points have.",
                    "- Lose nothing: every point of mine from 1 to \(n) stands under exactly one main point. Join the closest first.",
                    "- A point with nothing to join becomes a main one itself, its words as they are.",
                    "- A point goes to the sphere closest in meaning, not by a single word. What I feel or how I am inside goes to heart and state, if there is such a sphere.",
                    "- Where my points are too few for a sphere, write main ones up to \(best) in the same spirit, with “- new” under each.", "",
                    "Before answering check: exactly \(all) spheres, \(must.isEmpty ? "" : "all that must be there are there, ")exactly \(best) main points in each, every point of mine from 1 to \(n) stands once.", "",
                    "Answer with one code block, no comments, exactly like this. A main point has a number; under it, after dashes, those of mine it holds, with their numbers and words:", "",
                    "```", "# Sphere name", "1. Main point", "- 3. My point", "- 12. My point", "2. Main point", "- 7. My point", "3. Main point", "- new", "",
                    "# Sphere name", "1. Main point", "- 5. My point", "```", "",
                    "My points:"]
        }
        out += own.centre.points.enumerated().map { "\($0.offset + 1). \($0.element.text.replacingOccurrences(of: "\n", with: " "))" }
        return out.joined(separator: "\n")
    }

    /// Words only, so quotes, dashes and ё make no difference.
    static func key(_ text: String) -> String {
        let words = text.lowercased().replacingOccurrences(of: "ё", with: "е").components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return words.isEmpty ? text.trimmingCharacters(in: .whitespaces) : words.joined(separator: " ")
    }

    private static func cut(_ text: String, _ pattern: String) -> String {
        text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
    }

    private static func rows(_ text: String) -> [String] {
        text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("```") }
    }

    /// Which point a line is: by its words, else by its number when most words agree.
    private static func finder(_ points: [OwnMandala.Point]) -> (String) -> [Int] {
        var byKey: [String: [Int]] = [:]
        for (index, point) in points.enumerated() { byKey[key(point.text), default: []].append(index) }
        return { line in
            let bare = cut(line, "^([•●▪*+–—-]\\s+)?(\\[[ x]?\\]\\s+)?")
            let body = cut(bare, "^\\d{1,3}[.)]\\s+")
            // The words as they stand first: a point may itself begin with a number.
            for words in [bare, body] { if let same = byKey[key(words)] { return same } }
            guard body != bare, let number = Int(bare.prefix { $0.isNumber }), points.indices.contains(number - 1) else { return [] }
            let mine = Set(key(points[number - 1].text).split(separator: " ")), theirs = Set(key(body).split(separator: " "))
            return Double(mine.intersection(theirs).count) >= Double(mine.count) * 0.6 ? [number - 1] : []
        }
    }

    private static func heading(_ line: String) -> (level: Int, name: String)? {
        let level = line.prefix { $0 == "#" }.count
        if (1...6).contains(level), line.dropFirst(level).first == " " { return (level, String(line.dropFirst(level))) }
        if line.range(of: "^\\*\\*[^*]+\\*\\*:?$", options: .regularExpression) != nil { return (7, line) }
        return nil
    }

    private static func clean(_ name: String) -> String {
        var name = name.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespaces)
        name = cut(name, "^((сфера|sphere)\\s*\\d*\\s*[:.–—-]\\s*|\\d{1,2}[.)]\\s+)")
        name = cut(name, "\\s*\\(\\d+[^)]*\\)$")
        return cut(name, "[\\s:]+$").trimmingCharacters(in: .whitespaces)
    }

    /// A main point and those of one's own it holds; none, and it is new.
    struct Main: Equatable { var text: String; var from: [UUID] = [] }
    struct Gathered: Equatable {
        var spheres: [(name: String, mains: [Main])] = []
        /// One's own that stand under none.
        var left: [UUID] = []
        var strange = 0
        static func == (a: Gathered, b: Gathered) -> Bool {
            a.spheres.map(\.name) == b.spheres.map(\.name) && a.spheres.map(\.mains) == b.spheres.map(\.mains) && a.left == b.left && a.strange == b.strange
        }
        var mains: [Main] { spheres.flatMap(\.mains) }
    }

    /// The answer as main points with one's own under them; nil when it is
    /// not such an answer.
    static func gather(_ text: String, for own: OwnMandala) -> Gathered? {
        let points = own.centre.points, find = finder(points)
        var out = Gathered(), used = Set<Int>(), told = Set<Int>(), all: [Main] = [], place: [Int] = []
        func take(_ line: String) -> Bool {
            let which = find(line)
            guard !which.isEmpty else { return false }
            if let free = which.first(where: { !used.contains($0) }) { used.insert(free); all[all.count - 1].from.append(points[free].id) }
            return true
        }
        for line in rows(text) {
            if let head = heading(line) { out.spheres.append((clean(head.name), [])); continue }
            guard !out.spheres.isEmpty else { continue }
            if line.range(of: "^[•●▪*+–—-]\\s", options: .regularExpression) != nil {
                // A dash with no main point over it: a plain sorting.
                guard place.last == out.spheres.count - 1 else { return nil }
                told.insert(all.count - 1)
                let words = cut(line, "^[•●▪*+–—-]\\s+")
                if ["новое", "новый", "новая", "new"].contains(key(words)) { continue }
                if let n = Int(words), points.indices.contains(n - 1) {
                    if used.insert(n - 1).inserted { all[all.count - 1].from.append(points[n - 1].id) }
                } else if !take(line) { out.strange += 1 }
            } else if line.range(of: "^\\d{1,2}[.)]\\s", options: .regularExpression) != nil {
                let words = cut(line.replacingOccurrences(of: "**", with: ""), "^\\d{1,2}[.)]\\s+").trimmingCharacters(in: .whitespaces)
                if words.isEmpty { continue }
                all.append(Main(text: words))
                place.append(out.spheres.count - 1)
            }
        }
        guard !all.isEmpty, told.count * 2 >= all.count, !used.isEmpty else { return nil }
        for (index, main) in all.enumerated() {
            var main = main
            // Nothing under it, but it is one of one's own as it stands.
            if main.from.isEmpty, !told.contains(index), let same = find(main.text).first(where: { !used.contains($0) }) { used.insert(same); main.from = [points[same].id] }
            out.spheres[place[index]].mains.append(main)
        }
        // A title over the spheres is none itself, and one under two headings is one.
        var joined: [(name: String, mains: [Main])] = []
        for sphere in out.spheres where !sphere.mains.isEmpty && !sphere.name.isEmpty {
            if let same = joined.firstIndex(where: { key($0.name) == key(sphere.name) }) { joined[same].mains += sphere.mains } else { joined.append(sphere) }
        }
        guard joined.count >= 2 else { return nil }
        out.spheres = Array(joined.prefix(best))
        let there = Set(out.mains.flatMap(\.from))
        out.left = points.map(\.id).filter { !there.contains($0) }
        return out
    }

    /// The answer as spheres with one's own points; nil when it is not one.
    static func read(_ text: String, for own: OwnMandala) -> Plan? {
        let lines = rows(text), points = own.centre.points, find = finder(points)
        let marked = lines.contains { heading($0) != nil }
        var found: [(level: Int, sphere: Sphere)] = [], used = Set<Int>(), matched = 0, strange = 0
        for (n, line) in lines.enumerated() {
            if let head = heading(line) { found.append((head.level, Sphere(name: clean(head.name)))); continue }
            let which = find(line)
            if which.isEmpty {
                // Copied from the chat as seen, headings lose their marks; a
                // heading then comes first of all, or it is a plain list.
                if !marked, matched == 0 || !found.isEmpty, line.count <= 40, line.split(separator: " ").count <= 3,
                   line.range(of: "^([•●▪*+–—-]|\\d{1,3}[.)])\\s", options: .regularExpression) == nil,
                   n + 1 < lines.count, !find(lines[n + 1]).isEmpty {
                    found.append((0, Sphere(name: clean(line))))
                } else if !found.isEmpty { strange += 1 }
                continue
            }
            matched += 1
            guard !found.isEmpty, let free = which.first(where: { !used.contains($0) }) else { continue }
            used.insert(free)
            found[found.count - 1].sphere.points.append(points[free].id)
        }
        // A title over the spheres is none itself.
        let levels = Set(found.filter { !$0.sphere.points.isEmpty }.map(\.level))
        var plan = Plan(strange: strange)
        for (level, sphere) in found where levels.contains(level) && !sphere.name.isEmpty {
            if nowhere.contains(key(sphere.name)) { plan.nowhere += sphere.points; continue }
            if let same = plan.spheres.firstIndex(where: { key($0.name) == key(sphere.name) }) { plan.spheres[same].points += sphere.points }
            else { plan.spheres.append(sphere) }
        }
        guard plan.spheres.filter({ !$0.points.isEmpty }).count >= 2, matched >= strange else { return nil }
        // Closing words under a heading of their own are no sphere.
        let mine = Set(own.spheres.map { key($0.name) })
        while plan.spheres.count > max(best, mine.count),
              let last = plan.spheres.lastIndex(where: { $0.points.isEmpty && !mine.contains(key($0.name)) }) { plan.spheres.remove(at: last) }
        // Never more than eight: the smallest of the new ones gives its points back.
        let must = Set((Self.must(true) + Self.must(false)).map { key($0.name) })
        while plan.spheres.count > max(best, mine.count) {
            let new = plan.spheres.indices.filter { !mine.contains(key(plan.spheres[$0].name)) }
            let plain = new.filter { !must.contains(key(plan.spheres[$0].name)) }
            guard let least = (plain.isEmpty ? new : plain).min(by: { plan.spheres[$0].points.count < plan.spheres[$1].points.count }) else { break }
            plan.nowhere += plan.spheres.remove(at: least).points
        }
        return plan
    }

    /// A piece of an answer, or one too free to read: headings, and some of
    /// one's points under them.
    static func isPiece(_ text: String, of own: OwnMandala) -> Bool {
        let known = Set(own.centre.points.map { key($0.text) })
        let headed = text.range(of: "(?m)^\\s*(#{1,6}\\s|\\*\\*[^*\\n]+\\*\\*:?\\s*$)", options: .regularExpression) != nil
        return headed && OwnMandala.lines(text).contains { known.contains(key($0)) }
    }
}

// MARK: - Look

/// Rows that scroll once there is no more room.
struct OwnScroll<Content: View>: View {
    let room: CGFloat
    /// Kept in sight as it changes.
    var shown: UUID?
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat = 0
    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                VStack(spacing: SelfWorkRow.gap) { content() }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(height <= room + 1)
            .frame(height: max(0, min(room, height)))
            .onChange(of: shown) { _, id in
                guard let id else { return }
                DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.18)) { reader.scrollTo(id) } }
            }
        }
    }
}

/// A step's head, as the side columns have it.
struct OwnHead<Trailing: View>: View {
    let symbol: String
    let title: String
    let note: String
    let hint: String
    @ViewBuilder let trailing: () -> Trailing
    static var height: CGFloat { OwnSize.round + 20 }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(MandalaStyle.sun)
                    .shadow(color: MandalaStyle.sun.opacity(0.7), radius: 4)
                Text(title).font(.system(size: 14.5, weight: .semibold)).lineLimit(1).fixedSize()
                Spacer(minLength: 4)
                // Whole, or not at all where it is narrow.
                ViewThatFits(in: .horizontal) {
                    Text(note).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).lineLimit(1).fixedSize()
                    Color.clear.frame(width: 0, height: 1)
                }
                trailing().fixedSize()
            }
            .frame(height: OwnSize.round)
            Text(hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).minimumScaleFactor(0.85).frame(height: 14)
        }
        .frame(height: Self.height)
    }
}

/// A button with words, of one height all through the middle; the one that
/// leads on is orange, as on the other pages.
struct OwnButton: View {
    var symbol = ""
    let title: String
    var main = false
    /// Its picture after the words: it leads on.
    var leads = false
    /// What it opens is open.
    var on = false
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if !leads { Image(systemName: symbol).font(.system(size: 11, weight: .semibold)) }
                Text(title).font(.system(size: 12, weight: main ? .semibold : .medium)).lineLimit(1).fixedSize()
                if leads { Image(systemName: symbol).font(.system(size: 11, weight: .bold)) }
            }
            .foregroundStyle(.white.opacity(main ? 1 : 0.9))
            .padding(.horizontal, leads ? 16 : 13).frame(height: OwnSize.button)
            .background(Capsule().fill(main ? Color.orange : .white.opacity(on ? 0.16 : 0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(main ? 0 : on ? 0.3 : 0.14), lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Under every step: how it stands, and the one way on, orange when the step
/// is done. The neural network is offered only while there is what to sort.
struct OwnFoot: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let ru: Bool
    static let height: CGFloat = OwnSize.button
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(ru ? "Скопировать для нейросети" : "Copy for a neural network")
            // Where it is narrow.
            row(ru ? "Для нейросети" : "For an AI chat")
        }
        .frame(height: Self.height)
    }

    /// Worth asking while much is left; the last few are quicker by hand.
    private var asks: Bool {
        let n = store.points.count, left = store.mandala.unsorted.count
        return n > 1 && left >= min(10, n) && store.gap != .am && store.step != .fill && !rest
    }
    /// Seen by spheres, with some still to sort.
    private var rest: Bool {
        store.step == .sort && store.grouped && !store.mandala.spheres.isEmpty && !store.mandala.unsorted.isEmpty
    }

    /// Where one stands, in a few words.
    private var state: String {
        let own = store.mandala, short = own.short.count, left = own.unsorted.count
        if let gap = store.gap { return Self.lacks(gap, own, ru) }
        switch store.step {
        case .sort where own.unsorted.isEmpty:
            return short == 0 ? (ru ? "Всё разложено" : "All sorted")
                : ru ? "Дальше: дописать \(short) \(IdeaStore.ruPlural(short, "сферу", "сферы", "сфер"))" : "Next: fill in \(short) \(short == 1 ? "sphere" : "spheres")"
        case .fill:
            let need = own.short.reduce(0) { $0 + OwnReply.best - own.points(in: $1.id).count }
            return need == 0 ? (ru ? "Все сферы полные" : "Every sphere is full")
                : ru ? "Не хватает \(need) \(IdeaStore.ruPlural(need, "пункта", "пунктов", "пунктов"))" : "\(need) more needed"
        default: return own.spheres.isEmpty ? "" : left > 0 ? Self.lacks(.sort, own, ru) : ru ? "Все пункты уже в сферах" : "Every point is in a sphere"
        }
    }

    static func lacks(_ gap: OwnStep, _ own: OwnMandala, _ ru: Bool) -> String {
        switch gap {
        case .am: return ru ? "Сначала нужны пункты" : "Points come first"
        case .spheres: return ru ? "Сначала нужны сферы" : "Spheres come first"
        case .fill: return ru ? "Не везде по 8 пунктов" : "Not every sphere has 8 points"
        default: return ru ? "Без сферы: \(own.unsorted.count)" : "Without a sphere: \(own.unsorted.count)"
        }
    }

    static func back(_ gap: OwnStep, _ ru: Bool) -> some View {
        OwnButton(symbol: "arrow.left", title: ru ? "К шагу \(gap.rawValue + 1): \(gap.title(ru).lowercased())" : "To step \(gap.rawValue + 1): \(gap.title(ru))", main: true, help: gap.help(ru)) {
            withAnimation(.easeInOut(duration: 0.22)) { OwnMandalaStore.shared.go(gap) }
        }
    }

    private func row(_ copy: String) -> some View {
        HStack(spacing: 8) {
            if asks {
                OwnButton(symbol: "doc.on.doc", title: copy,
                          help: ru ? "Скопировать ваши пункты вместе с заданием, чтобы вставить в чат с Claude или ChatGPT" : "Copies your points with the task, to paste into a chat with Claude or ChatGPT") {
                    store.copyTask(ru: ru)
                }
                OwnButton(symbol: "arrow.down.doc", title: ru ? "Вставить ответ" : "Paste the answer",
                          help: ru ? "Скопируйте ответ нейросети и нажмите: в каждой сфере встанет по 8 главных" : "Copy the answer and press: 8 main points come to every sphere") {
                    withAnimation(.easeOut(duration: 0.2)) { store.pasteReply(ru: ru) }
                }
            } else {
                Text(state).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 0)
            if let gap = store.gap { Self.back(gap, ru) }
            else if rest {
                OwnButton(symbol: "square.grid.2x2", title: ru ? "Разложить оставшиеся" : "Sort the rest", main: true, help: ru ? "По одному, нажатием на сферу" : "One by one, by pressing a sphere") {
                    withAnimation(.easeOut(duration: 0.18)) { store.grouped = false }
                }
            } else if store.step == .fill, let next = store.nextShort {
                // This one is full: the way on is the next one.
                let full = store.filled.map { store.mandala.points(in: $0.id).count >= OwnReply.best } ?? false
                OwnButton(symbol: "arrow.right", title: ru ? "Следующая сфера" : "Next sphere", main: full, leads: true, help: next.name) {
                    withAnimation(.easeOut(duration: 0.2)) { store.fill(next.id) }
                }
            }
            if let next = store.step.next, store.gap == nil || store.gap == .sort {
                OwnButton(symbol: "arrow.right", title: ru ? "Далее" : "Next", main: store.done(store.step), leads: true, help: "\(next.title(ru)): \(next.help(ru))") {
                    withAnimation(.easeInOut(duration: 0.22)) { store.go(next) }
                }
            }
        }
    }
}

/// Step two: what the whole cannot happen without.
struct OwnSpheres: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    var focus: FocusState<OwnField?>.Binding
    let title: String
    let room: CGFloat
    let ru: Bool
    @State private var over: UUID?

    var body: some View {
        let list = store.mandala.spheres, full = list.count >= OwnReply.best
        let lack = full ? OwnReply.missing(store.mandala, ru).map { "«\($0.name)»" }.joined(separator: ", ") : ""
        VStack(alignment: .leading, spacing: 12) {
            OwnHead(symbol: "circle.hexagongrid.fill", title: ru ? "Сферы" : "Spheres", note: ru ? "\(list.count) из \(OwnReply.best)" : "\(list.count) of \(OwnReply.best)",
                    hint: ru ? "Без чего «\(title)» не случится?" : "What can “\(title)” not happen without?") {
                HStack(spacing: 6) {
                    if !list.isEmpty {
                        SelfWorkRoundButton(symbol: "trash", size: OwnSize.round, help: ru ? "Убрать все сферы" : "Take all spheres away") { store.askClear(ru: ru) }
                    }
                    if !full { SelfWorkRoundButton(symbol: "plus", size: OwnSize.round, help: ru ? "Добавить сферу" : "Add a sphere") { focus.wrappedValue = .sphere } }
                }
            }
            OwnScroll(room: room - OwnHead<EmptyView>.height - 12 - SelfWorkRow.height - SelfWorkRow.gap - 40) {
                ForEach(Array(list.enumerated()), id: \.element.id) { row($0.offset, $0.element) }
            }
            .padding(.bottom, list.isEmpty ? -12 : full ? 0 : SelfWorkRow.gap - 12)
            if !full { HStack(spacing: 9) {
                number(list.count + 1)
                TextField("", text: $store.sphereDraft, prompt: Text(ru ? "Новая сфера" : "New sphere").foregroundStyle(.white.opacity(0.4)))
                    .textFieldStyle(.plain)
                    .focused(focus, equals: .sphere)
                    .onSubmit { withAnimation(.easeOut(duration: 0.18)) { store.addSphere() }; again() }
            }
            .modifier(OwnCapsule(lit: focus.wrappedValue == .sphere, dim: focus.wrappedValue != .sphere))
            .onTapGesture { focus.wrappedValue = .sphere } }
            Text(!lack.isEmpty ? (ru ? "Все 8 сфер есть, но среди них нет обязательных: \(lack). Переименуйте или уберите лишнюю" : "All 8 are here, but not those that must be: \(lack). Rename or take one away")
                 : full ? (ru ? "Все 8 сфер есть. Чтобы поставить другую, уберите или переименуйте лишнюю" : "All 8 are here. To have another, take one away or rename it")
                 : ru ? "Проверьте каждую: если её убрать, целое случится? Случится – она лишняя, не случится – оставьте"
                    : "Test each: without it, does the whole still happen? If so, take it away; if not, keep it")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).multilineTextAlignment(.center).lineLimit(2)
                .frame(maxWidth: .infinity).frame(height: 28)
        }
    }

    private func again() { DispatchQueue.main.async { focus.wrappedValue = .sphere } }

    private func number(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).frame(minWidth: 16, alignment: .trailing)
    }

    private func row(_ index: Int, _ sphere: OwnMandala.Sphere) -> some View {
        let editing = store.editing == sphere.id, hot = over == sphere.id && !editing
        let count = store.mandala.points(in: sphere.id).count
        return HStack(spacing: 9) {
            number(index + 1)
            if editing {
                TextField("", text: $store.words).textFieldStyle(.plain)
                    .focused(focus, equals: .point(sphere.id))
                    .onSubmit { store.finishEdit(); again() }
                    .onAppear { DispatchQueue.main.async { focus.wrappedValue = .point(sphere.id) } }
            } else {
                Text(sphere.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            if count > 0, !hot, !editing { Text("\(count)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42)) }
        }
        .padding(.trailing, 50)
        .modifier(OwnCapsule(lit: editing || hot))
        .onTapGesture { if !editing { store.beginEdit(sphere.id, sphere.name) } }
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                Button { withAnimation(.easeOut(duration: 0.18)) { store.removeSphere(sphere, ru: ru) } } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                        .frame(width: 28, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(ru ? "Убрать сферу, её пункты вернутся в общий список" : "Take the sphere away; its points go back to the list")
                .opacity(hot ? 1 : 0).allowsHitTesting(hot)
                OwnPencil(on: editing, bright: hot, ru: ru) { store.beginEdit(sphere.id, sphere.name) }
            }
            .padding(.trailing, 6)
        }
        .onHover { inside in if inside { over = sphere.id } else if over == sphere.id { over = nil } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: ru ? "Убрать" : "Take away") { store.removeSphere(sphere, ru: ru) }
    }
}

/// Step three: each point to its sphere, by a click or a number key.
struct OwnSorting: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    var focus: FocusState<OwnField?>.Binding
    let room: CGFloat
    let ru: Bool
    private static let chip: CGFloat = SelfWorkRow.height

    var body: some View {
        let own = store.mandala, left = own.unsorted
        VStack(alignment: .leading, spacing: 12) {
            OwnHead(symbol: "square.grid.2x2.fill", title: ru ? "Раскладка" : "Sorting",
                    note: own.centre.points.isEmpty || own.spheres.isEmpty ? "" : left.isEmpty ? (ru ? "всё разложено" : "all sorted") : ru ? "осталось \(left.count)" : "\(left.count) left",
                    hint: own.centre.points.isEmpty ? (ru ? "Сначала нужны пункты" : "Points come first")
                        : own.spheres.isEmpty ? (ru ? "Сначала нужны сферы" : "Spheres come first")
                        : store.grouped && own.centre.points.contains { !$0.within.isEmpty } ? (ru ? "Похожее соединено: 8 проще держать в фокусе. Ваши слова внутри" : "Alike is joined: 8 are easier to keep in focus. Your words are inside")
                        : store.grouped ? (ru ? "Карандаш меняет пункт, «…» переносит в другую сферу" : "The pencil changes a point, … moves it to another sphere")
                        : (ru ? "Куда этот пункт? Нажмите сферу или цифру 1–9" : "Where does this point go? Click a sphere or press 1–9")) {
                if !own.spheres.isEmpty, !own.centre.points.isEmpty {
                    sides
                    if left.count < own.centre.points.count {
                        SelfWorkRoundButton(symbol: "arrow.counterclockwise", size: OwnSize.round, help: ru ? "Сбросить раскладку" : "Reset the sorting") { store.askClear(ru: ru) }
                    }
                }
            }
            if own.spheres.isEmpty || own.centre.points.isEmpty { empty(own.centre.points.isEmpty) }
            else if store.grouped { groups(own) }
            else { one(own, left) }
        }
    }

    private var sides: some View {
        HStack(spacing: 2) {
            side(ru ? "По одному" : "One by one", false)
            side(ru ? "По сферам" : "By sphere", true)
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.06)))
    }

    private func side(_ title: String, _ grouped: Bool) -> some View {
        let on = store.grouped == grouped
        return Button { store.finishEdit(); withAnimation(.easeOut(duration: 0.18)) { store.grouped = grouped } } label: {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(on ? 1 : 0.55)).fixedSize()
                .padding(.horizontal, 10).frame(height: OwnSize.round - 4)
                .background(Capsule().fill(.white.opacity(on ? 0.16 : 0.001)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func empty(_ nothing: Bool) -> some View {
        Text(nothing ? (ru ? "Сначала запишите пункты на шаге 1" : "Write your points in step 1 first")
             : ru ? "Назовите сферы на шаге 2 или отдайте список нейросети:\nона предложит сферы и соберёт в каждой 8 главных"
                : "Name the spheres in step 2, or give the list to a neural network:\nit suggests the spheres and gathers 8 main points in each")
            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center).lineSpacing(2)
            .frame(maxWidth: .infinity).padding(.vertical, 18)
    }

    @ViewBuilder private func one(_ own: OwnMandala, _ left: [OwnMandala.Point]) -> some View {
        let rows = CGFloat((own.spheres.count + 1) / 2), chips = rows * Self.chip + (rows - 1) * 6
        let most = room * 0.45
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                ForEach(Array(own.spheres.enumerated()), id: \.element.id) { index, sphere in
                    chip(index, sphere, own.points(in: sphere.id).count, off: left.isEmpty)
                }
            }
        }
        .scrollIndicators(.hidden).scrollDisabled(chips <= most).frame(height: min(chips, most))
        if left.isEmpty {
            Text(ru ? "Все пункты на своих местах" : "Every point is in its place")
                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity).padding(.vertical, 10)
        } else {
            let now = store.current?.id
            OwnScroll(room: room - OwnHead<EmptyView>.height - 24 - min(chips, most), shown: now) {
                ForEach(left) { point in
                    OwnWords(point: point, focus: focus)
                        .padding(.leading, 4).padding(.trailing, 24)
                        .modifier(OwnCapsule(lit: point.id == now, dim: point.id != now))
                        .onTapGesture { if store.editing != point.id { store.finishEdit(); store.picked = point.id } }
                        .overlay(alignment: .trailing) {
                            OwnPencil(on: store.editing == point.id, bright: point.id == now, ru: ru) { store.picked = point.id; store.beginEdit(point) }.padding(.trailing, 6)
                        }
                        .accessibilityAddTraits(point.id == now ? [.isButton, .isSelected] : .isButton)
                        .id(point.id)
                }
            }
        }
    }

    private func chip(_ index: Int, _ sphere: OwnMandala.Sphere, _ count: Int, off: Bool) -> some View {
        OwnChip(mark: "\(index + 1)", name: sphere.name, note: "\(count)") {
            // What is being typed in a point goes first with it.
            store.finishEdit()
            withAnimation(.easeOut(duration: 0.18)) { store.send(to: index, ru: ru) }
        }
        .disabled(off)
    }

    private func groups(_ own: OwnMandala) -> some View {
        OwnScroll(room: room - OwnHead<EmptyView>.height - 12) {
            if !own.unsorted.isEmpty { group(ru ? "Без сферы" : "No sphere", own.unsorted, nil, own) }
            ForEach(own.spheres) { group($0.name, own.points(in: $0.id), $0.id, own) }
        }
    }

    @ViewBuilder private func group(_ name: String, _ points: [OwnMandala.Point], _ sphere: UUID?, _ own: OwnMandala) -> some View {
        HStack(spacing: 7) {
            Text(name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 4)
            Text(sphere == nil || points.count >= OwnReply.best ? "\(points.count)" : ru ? "\(points.count) из \(OwnReply.best)" : "\(points.count) of \(OwnReply.best)")
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.42))
        }
        .padding(.horizontal, 10).padding(.top, 8)
        ForEach(points) { OwnPointRow(point: $0, focus: focus, ru: ru) }
    }
}

/// A sphere to press, over the points.
struct OwnChip: View {
    let mark: String
    let name: String
    let note: String
    var on = false
    var full = false
    let action: () -> Void
    static let height = SelfWorkRow.height
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Group {
                    if full { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(MandalaStyle.sun) }
                    else { Text(mark).font(.system(size: 11, weight: .bold)).monospacedDigit().foregroundStyle(.white.opacity(0.8)) }
                }
                .frame(width: 22, height: 22).background(Circle().fill(.white.opacity(0.1)))
                Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 2)
                Text(note).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(on ? 0.7 : 0.42)).lineLimit(1).fixedSize()
            }
            .padding(.leading, 8).padding(.trailing, 13).frame(height: Self.height)
            .background(Capsule().fill(.white.opacity(on ? 0.2 : 0.09)))
            .overlay(Capsule().strokeBorder(.white.opacity(on ? 0.4 : 0.12), lineWidth: 0.8))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Opens a row for writing, and closes it again.
struct OwnPencil: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let on: Bool
    var bright = false
    let ru: Bool
    let action: () -> Void
    var body: some View {
        Button { if on { store.finishEdit() } else { action() } } label: {
            Image(systemName: on ? "checkmark" : "square.and.pencil").font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(on ? AnyShapeStyle(MandalaStyle.sun) : AnyShapeStyle(.white.opacity(bright ? 0.9 : 0.55)))
                .frame(width: 28, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(on ? (ru ? "Готово" : "Done") : ru ? "Изменить" : "Change")
    }
}

/// A point's words, or the field to change them in.
struct OwnWords: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let point: OwnMandala.Point
    var focus: FocusState<OwnField?>.Binding
    var body: some View {
        Group {
            if store.editing == point.id {
                TextField("", text: $store.words, axis: .vertical).textFieldStyle(.plain).lineLimit(1...6)
                    .focused(focus, equals: .point(point.id))
                    .onSubmit { store.finishEdit(); focus.wrappedValue = nil }
                    .onAppear { DispatchQueue.main.async { focus.wrappedValue = .point(point.id) } }
            } else {
                Text(point.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A point in its sphere: changed by the pencil, moved or taken away by «…».
struct OwnPointRow: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let point: OwnMandala.Point
    var number: Int?
    var focus: FocusState<OwnField?>.Binding
    let ru: Bool
    var body: some View {
        let editing = store.editing == point.id
        HStack(spacing: 9) {
            if let number {
                Text("\(number)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).frame(minWidth: 16, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                OwnWords(point: point, focus: focus)
                if !editing { OwnWithin(point: point, ru: ru) }
            }
        }
        .padding(.leading, number == nil ? 4 : 0).padding(.trailing, 50)
        .modifier(OwnCapsule(lit: editing))
        .onTapGesture { if !editing { store.beginEdit(point) } }
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                OwnPencil(on: editing, ru: ru) { store.beginEdit(point) }
                NotchMenuButton(title: ru ? "Перенести" : "Move", items: moves, cornerRadius: 15) {
                    Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
            }
            .padding(.trailing, 5)
        }
    }

    private var moves: [NotchMenuItem] {
        let own = store.mandala, now = own.spheres.first { $0.id == point.sphere }?.id
        return own.spheres.map { sphere in
            NotchMenuItem(title: sphere.name, checked: sphere.id == now) { store.place(point.id, in: sphere.id, ru: ru) }
        } + [.separator] + (now == nil ? [] : [NotchMenuItem(title: ru ? "Без сферы" : "No sphere") { store.place(point.id, in: nil, ru: ru) }])
            + within
            + [NotchMenuItem(title: ru ? "Убрать пункт" : "Take the point away", symbol: "trash") { withAnimation(.easeOut(duration: 0.18)) { store.remove(point) } }]
    }
}

private extension OwnPointRow {
    /// One of those it holds in its place, or on its own again.
    var within: [NotchMenuItem] {
        guard !point.within.isEmpty else { return [] }
        return [NotchMenuItem(title: ru ? "Заменить на" : "Put in its place", symbol: "arrow.left.arrow.right", children: point.within.enumerated().map { index, text in
                    NotchMenuItem(title: text) { store.lead(point.id, with: index, ru: ru) } }),
                NotchMenuItem(title: ru ? "Сделать отдельным" : "Take out", symbol: "arrow.up.right.square", children: point.within.enumerated().map { index, text in
                    NotchMenuItem(title: text) { withAnimation(.easeOut(duration: 0.18)) { store.takeOut(point.id, index, ru: ru) } } }), .separator]
    }
}

/// Under a main point: how many of one's own it holds, and they themselves
/// at a press; or that it is a new one.
struct OwnWithin: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    let point: OwnMandala.Point
    let ru: Bool
    var body: some View {
        if point.suggested {
            Text(ru ? "новое, предложено нейросетью" : "new, from the neural network").font(.system(size: 10.5)).foregroundStyle(MandalaStyle.sun.opacity(0.9))
        } else if !point.within.isEmpty {
            let open = store.unfolded.contains(point.id), n = point.within.count
            VStack(alignment: .leading, spacing: 3) {
                Button { withAnimation(.easeOut(duration: 0.18)) { store.unfold(point.id) } } label: {
                    HStack(spacing: 4) {
                        Text(n == 1 ? (ru ? "было иначе" : "was put otherwise") : ru ? "объединяет \(n)" : "holds \(n)")
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(.plain)
                .help(point.within.joined(separator: "\n"))
                if open {
                    ForEach(Array(point.within.enumerated()), id: \.offset) { _, text in
                        Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Step four: every sphere filled up to eight points, one's own words.
struct OwnFilling: View {
    @ObservedObject private var store = OwnMandalaStore.shared
    var focus: FocusState<OwnField?>.Binding
    let room: CGFloat
    let ru: Bool
    @State private var inputHeight: CGFloat = SelfWorkRow.height

    var body: some View {
        let own = store.mandala, now = store.filled
        VStack(alignment: .leading, spacing: 12) {
            OwnHead(symbol: "square.and.pencil", title: ru ? "Дописать" : "Filling in",
                    note: own.spheres.isEmpty ? "" : ru ? "полных \(own.spheres.count - own.short.count) из \(own.spheres.count)" : "\(own.spheres.count - own.short.count) of \(own.spheres.count) full",
                    hint: ru ? "В каждой сфере нужно хотя бы 8 пунктов. Выберите сферу и допишите" : "Every sphere needs at least 8 points. Choose one and write") {
                if now != nil { SelfWorkRoundButton(symbol: "plus", size: OwnSize.round, help: ru ? "Добавить пункт" : "Add a point") { focus.wrappedValue = .more } }
            }
            if let now { full(own, now) } else {
                Text(own.centre.points.isEmpty ? (ru ? "Сначала запишите пункты на шаге 1" : "Write the points in step 1 first") : ru ? "Сначала назовите сферы на шаге 2" : "Name the spheres in step 2 first")
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity).padding(.vertical, 18)
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { if now != nil { ready() } } }
        .onChange(of: now?.id) { if now != nil { ready() } }
    }

    @ViewBuilder private func full(_ own: OwnMandala, _ now: OwnMandala.Sphere) -> some View {
        let rows = CGFloat((own.spheres.count + 1) / 2), chips = rows * OwnChip.height + (rows - 1) * 6, most = min(chips, room * 0.45)
        let mine = own.points(in: now.id)
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                ForEach(Array(own.spheres.enumerated()), id: \.element.id) { index, sphere in
                    let n = own.points(in: sphere.id).count
                    OwnChip(mark: "\(index + 1)", name: sphere.name, note: n >= OwnReply.best ? "\(n)" : ru ? "\(n) из \(OwnReply.best)" : "\(n) of \(OwnReply.best)",
                            on: sphere.id == now.id, full: n >= OwnReply.best) {
                        withAnimation(.easeOut(duration: 0.18)) { store.fill(sphere.id) }
                        ready()
                    }
                }
            }
        }
        .scrollIndicators(.hidden).scrollDisabled(chips <= most).frame(height: most)
        VStack(spacing: SelfWorkRow.gap) {
            if !mine.isEmpty {
                OwnScroll(room: room - OwnHead<EmptyView>.height - 24 - most - inputHeight - SelfWorkRow.gap, shown: mine.last?.id) {
                    ForEach(Array(mine.enumerated()), id: \.element.id) { OwnPointRow(point: $0.element, number: $0.offset + 1, focus: focus, ru: ru).id($0.element.id) }
                }
                .id(now.id)
            }
            HStack(spacing: 9) {
                Text("\(mine.count + 1)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.42)).frame(minWidth: 16, alignment: .trailing)
                TextField("", text: $store.more, prompt: Text(ru ? "Новый пункт в «\(now.name)»" : "New point in “\(now.name)”").foregroundStyle(.white.opacity(0.4)), axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...6)
                    .focused(focus, equals: .more)
                    .onSubmit { withAnimation(.easeOut(duration: 0.18)) { store.addMore() }; ready() }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .modifier(OwnCapsule(lit: focus.wrappedValue == .more, dim: focus.wrappedValue != .more))
            .onTapGesture { focus.wrappedValue = .more }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inputHeight = $0 }
        }
    }

    /// The caret stands where the next words go.
    private func ready() { DispatchQueue.main.async { if store.step == .fill, store.editing == nil { focus.wrappedValue = .more } } }
}
