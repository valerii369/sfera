// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// One's own mandala: its spheres, its way and its links.
/// The words here are made up.
enum MandalaTests {
    static func run(_ suite: TestSuite) {
        ownMandala(suite)
        ownSpheres(suite)
        ownWay(suite)
        ownGathered(suite)
        ownMap(suite)
        ownFilter(suite)
        ownLevel(suite)
        ownLanes(suite)
        ownWheel(suite)

        let old = #"[{"id":"4E2ED637-8E8F-4BCB-8C94-984184BF850E","negative":"x","created":1,"doneDays":[]}]"#
        let rows = try? JSONDecoder().decode([SelfProgram].self, from: Data(old.utf8))
        suite.expect(rows?.count == 1 && rows?.first?.sphere == nil, "a row from before the spheres still reads")
        var row = SelfProgram(negative: "y")
        row.sphere = 4
        let back = try? JSONDecoder().decode(SelfProgram.self, from: JSONEncoder().encode(row))
        suite.expect(back?.sphere == 4, "a row keeps its sphere")
    }

    /// The mandala as skills: levels, and where they stand in the tree.
    private static func ownLevel(_ suite: TestSuite) {
        for percent in 0...100 {
            let share = Double(percent) / 100, level = OwnLevel.of(share), days = OwnLevel.days(share)
            suite.expect(level == percent / 10, "\(percent) % is level \(percent / 10)")
            suite.expect(percent == 100 ? days == 0 : days == 10 - percent % 10, "\(percent) %: \(days) days to the next")
            suite.expect(OwnLevel.part(share) >= 0 && OwnLevel.part(share) <= 1, "a part of a level at \(percent) %")
        }
        suite.expect(OwnLevel.days(0.125) == 8, "half a day more is a whole day")
        suite.expect(OwnLevel.short("Я есть тот, кто держит слово") == "Держит слово" && OwnLevel.short("я есть садовник") == "Садовник", "only what tells it apart")
        suite.expect(OwnLevel.short("Держу слово") == "Держу слово" && OwnLevel.short("Я есть ") == "Я есть ", "nothing else is taken away")
        suite.expect(OwnLevel.order([(false, 0, 3), (false, 0.2, 2), (true, 1, 0), (false, 0, 1), (false, 0, 1)]) == [2, 1, 3, 4, 0], "mastered, then grown, then by the way")
    }

    /// The links round the middle: they do not cross wherever they need not.
    private static func ownLanes(_ suite: TestSuite) {
        typealias Links = [(from: Int, to: Int)]
        func turn(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }
        func cross(_ a: [CGPoint], _ b: [CGPoint]) -> Int {
            zip(a, a.dropFirst()).reduce(0) { sum, x in
                sum + zip(b, b.dropFirst()).filter { y in turn(x.0, x.1, y.0) * turn(x.0, x.1, y.1) < 0 && turn(y.0, y.1, x.0) * turn(y.0, y.1, x.1) < 0 }.count
            }
        }
        func check(_ links: Links, _ count: Int, _ name: String) -> Int {
            let lanes = OwnLanes(count: count, links: links)
            // At both of the sizes they come in.
            let even = (0..<count).map { (angle: Double($0) * 2 * .pi / Double(count), far: 150.0, size: 84.0) }
            let small = even.map { (angle: $0.angle - .pi / 2, far: 96.0, size: 54.0) }
            for (spheres, heart) in [(even, 100.0), (small, 65)] {
                let ways = lanes.points(spheres, heart: heart)
                suite.expect(ways.count == links.count && ways.allSatisfy { $0.allSatisfy { $0.x.isFinite && hypot($0.x, $0.y) > heart / 2 } }, "every link has its line past the heart: \(name)")
                let found = ways.indices.reduce(0) { sum, a in sum + (0..<a).reduce(0) { $0 + cross(ways[a], ways[$1]) } }
                suite.expect(found == lanes.crossings, "\(found) crossings where there need be \(lanes.crossings): \(name)")
            }
            return lanes.crossings
        }
        suite.expect(check([(3, 6), (6, 7), (6, 5), (3, 4), (2, 1), (0, 2), (0, 3), (0, 1), (1, 2)], 8, "nine links") == 0, "nine links as they usually are, none crossed")
        suite.expect(check([(0, 1), (1, 0)], 8, "there and back") == 0, "there and back do not cross")
        suite.expect(check([(0, 1), (0, 2), (0, 3), (0, 4), (0, 5), (0, 6), (0, 7)], 8, "from one to all") == 0, "from one to all the others none is crossed")
        suite.expect(check((0..<8).map { ($0, ($0 + 1) % 8) }, 8, "a ring") == 0, "a ring is not crossed")
        var seed: UInt64 = 5
        for round in 0..<60 {
            var links: Links = []
            for a in 0..<8 { for b in 0..<8 where a != b { seed = seed &* 6364136223846793005 &+ 1442695040888963407; if (seed >> 33) % 100 < 5 + UInt64(round % 12) { links.append((a, b)) } } }
            _ = check(links, 8, "at random \(round)")
        }
    }

    /// Which spheres are looked at: all, one, or some.
    private static func ownFilter(_ suite: TestSuite) {
        let all = (0..<4).map { _ in UUID() }
        func press(_ only: Set<UUID>?, _ index: Int) -> Set<UUID>? { OwnMandala.narrowed(only, by: all[index], of: all) }
        suite.expect(press(nil, 1) == [all[1]], "of all, a press leaves only that one")
        suite.expect(press([all[1]], 3) == [all[1], all[3]], "the next one joins it")
        suite.expect(press([all[1], all[3]], 1) == [all[3]], "a second press takes it away")
        suite.expect(press([all[1]], 1) == nil, "none left is all of them")
        suite.expect(press([all[0], all[1], all[2]], 3) == nil, "every one chosen is all of them")
        suite.expect(press([UUID()], 2) == [all[2]], "one that is gone does not count")

        var own = OwnMandala()
        own.spheres = [.init(name: "a"), .init(name: "b")]
        own.centre.points = [.init(text: "x", sphere: own.spheres[0].id), .init(text: "y", sphere: own.spheres[1].id)]
        var program = SelfProgram(negative: "", positive: "deed")
        program.plusSince = Date()
        suite.expect(own.sphere(of: program) == nil, "a choice of no point is in no sphere")
        program.point = own.centre.points[1].id
        suite.expect(own.sphere(of: program) == own.spheres[1].id, "one that shows a point is in its sphere")
    }

    /// The ring that turns to a sphere, and the cards beside it.
    private static func ownWheel(_ suite: TestSuite) {
        do {
            // What was looked at comes back, but for what is gone.
            var own = OwnMandala()
            own.spheres = [OwnMandala.Sphere(name: "Сад"), OwnMandala.Sphere(name: "Дом")]
            own.add("Я есть садовник", to: own.spheres[0].id)
            own.way = OwnWay(from: Date())
            let sphere = own.spheres[0].id, point = own.centre.points[0].id, trail = OwnTrail(sphere: sphere, point: point)
            let all: [String: Any] = ["linking": true, "above": true, "sides": true, "inside": true, "tied": sphere.uuidString, "aim": 2, "walk": trail.words, "web": OwnTrail(sphere: sphere).words]
            let last = OwnLast(all, in: own)
            suite.expect(last.linking && last.above && last.sides && last.inside && last.tied == sphere && last.aim == 2 && !last.whole, "the look, the sphere and the point of the way come back")
            suite.expect(last.walk == trail && last.web == OwnTrail(sphere: sphere), "so does the place in the tree and in the grid")
            var less = own
            less.centre.points = []
            suite.expect(OwnLast(all, in: less).walk == OwnTrail(sphere: sphere), "a point gone, one stands on its sphere")
            less.spheres.removeFirst()
            let gone = OwnLast(all, in: less)
            suite.expect(gone.tied == nil && !gone.inside && gone.walk == OwnTrail() && !gone.whole, "a sphere gone, one begins from oneself")
            suite.expect(OwnLast(["tied": "", "aim": 99], in: own).whole && OwnLast(["aim": 99], in: own).aim == own.way?.last, "the whole is told from nothing yet, and the way has an end")
            suite.expect(OwnLast([:], in: own).aim == nil && !OwnLast([:], in: own).whole && OwnTrail("", in: own) == OwnTrail(), "never opened, it says nothing")
        }
        suite.expect(OwnWheel.turn(0, to: 1, count: 8) == 1, "the next sphere is one step on")
        suite.expect(OwnWheel.turn(6, to: 1, count: 8) == 9, "past the last it goes on round")
        suite.expect(OwnWheel.turn(3, to: 2, count: 8) == 2, "the one before turns back, not all the way round")
        suite.expect(OwnWheel.turn(0, to: 6, count: 8) == -2, "from the first it goes back over the last")
        suite.expect(OwnWheel.turn(0, to: 4, count: 8) == 4, "half round it goes clockwise")
        suite.expect(OwnWheel.turn(9, to: 1, count: 8) == 9, "the one in front stays")
        for (width, height) in [(1180.0, 960.0), (1180, 640), (1060, 690), (900, 960), (720, 690), (560, 640)] {
            let wheel = OwnWheel(size: CGSize(width: width, height: height), count: 8), name = "\(Int(width))×\(Int(height))"
            let points = (0..<8).map { wheel.point($0, turn: 3) }
            suite.expect(points.allSatisfy { $0.x - wheel.disc / 2 > -1 && $0.y - wheel.disc / 2 > -1 && $0.y + wheel.disc / 2 < height + 1 }, "the ring fits \(name)")
            suite.expect(abs(points[3].x - wheel.front.x) < 0.01 && abs(points[3].y - wheel.front.y) < 0.01, "the chosen one is at its right in \(name)")
            suite.expect(wheel.cardsLeft + wheel.cardsWidth < width + 1, "the cards fit across \(name)")
            suite.expect(wheel.cardsWidth >= 150 && wheel.cardsWidth <= OwnWheel.cardWidth + 1, "a card is wide enough to read in \(name)")
            suite.expect(wheel.cardsLeft >= wheel.front.x + wheel.pairShift + OwnWheel.pair / 2 && wheel.cardsLeft > wheel.rim + 20, "the cards are clear of the sphere and its switch in \(name)")
        }
        let wheel = OwnWheel(size: CGSize(width: 1180, height: 960), count: 8)
        suite.expect(OwnWheel.tall(15) + 42 <= 960, "fifteen points show at once on a big screen")
        // Ribbons: every end in its own arc, apart from the others.
        let step = 2 * Double.pi / 8, all = (0..<8).flatMap { a in (0..<8).filter { $0 != a }.map { (from: a, to: $0) } }
        for links in [all, [(from: 0, to: 1), (from: 1, to: 0), (from: 0, to: 4), (from: 4, to: 0), (from: 2, to: 7)], [(from: 3, to: 5)], []] {
            let ends = OwnWheel.ends(links, count: 8)
            suite.expect(ends.count == links.count, "every link has its ends")
            for sphere in 0..<8 {
                let here = zip(links, ends).flatMap { link, end in (link.from == sphere ? [end.from] : []) + (link.to == sphere ? [end.to] : []) }.sorted()
                suite.expect(here.allSatisfy { abs($0) < step / 2 } && zip(here, here.dropFirst()).allSatisfy { $1 - $0 > 0.03 }, "ends stand side by side within sphere \(sphere + 1)")
            }
        }
        // Two that run both ways lie one inside the other, and never cross.
        for (a, b) in [(0, 1), (1, 0), (6, 7), (7, 0), (0, 4), (2, 5)] {
            let ends = OwnWheel.ends([(from: a, to: b), (from: b, to: a)], count: 8)
            let p = [-Double(a) * step + ends[0].from, -Double(b) * step + ends[0].to, -Double(b) * step + ends[1].from, -Double(a) * step + ends[1].to]
            func round(_ x: Double) -> Double { let y = (x - p[0]).truncatingRemainder(dividingBy: 2 * .pi); return y < 0 ? y + 2 * .pi : y }
            suite.expect((round(p[2]) < round(p[1])) == (round(p[3]) < round(p[1])), "there and back between \(a + 1) and \(b + 1) do not cross")
        }
    }

    /// The way from today to the whole: its days, its points, and what the
    /// days done bring over by themselves.
    private static func ownWay(_ suite: TestSuite) {
        guard let start = OwnWay.date("2026-12-26") else { return suite.expect(false, "a day is read") }
        var way = OwnWay(from: start)
        suite.expect(way.start == "2026-12-26" && way.stops.map(\.day) == ["2027-03-26", "2027-06-26"] && way.end == "2027-12-31", "to the end of the next year, by way of three months and six")
        suite.expect(way.sound && way.total == 370 && way.passed(start) == 0 && way.left(start) == 370, "every day of it is counted")
        suite.expect((0..<way.count).map(way.letter) == ["A", "B", "C", "D"], "lettered in order")
        suite.expect(way.months(1) == 3 && way.months(3) == nil, "whole months are told")
        if let early = OwnWay.date("2026-12-01"), let late = OwnWay.date("2028-05-01") {
            suite.expect(way.passed(early) == 0 && way.passed(late) == 370, "never before the start nor past the end")
        }
        for bad in ["", "2027-13-01", "2027-02-30", "x-y-z", "2027-1-1"] { suite.expect(OwnWay.date(bad) == nil, "not a day: \(bad)") }

        let near = way.stops[0].id
        way.move(near, to: "2027-06-26")
        suite.expect(way.stops[0].day == "2027-03-26", "two points never share a day")
        for bad in ["2026-12-26", "2027-12-31", "2028-01-01", "no"] { way.move(near, to: bad) }
        suite.expect(way.stops[0].day == "2027-03-26", "a point stays between the start and the end")
        way.move(near, to: "2027-08-26")
        suite.expect(way.index(of: near) == 2 && way.letter(way.index(of: near)) == "C" && way.sound, "moved past another, it takes its letter")
        way.move(near, to: "2027-01-26")
        way.finish("2027-05-01")
        suite.expect(way.end == "2027-12-31", "the end never comes before a point")
        let new = way.add(after: 2)
        suite.expect(new != nil && way.index(of: new) == 3 && way.months(3) == 9 && way.letter(way.last) == "E", "a point added between moves the end's letter on")
        _ = way.add(after: 1)
        suite.expect(way.stops.count == OwnWay.most && way.add(after: 0) == nil && way.sound, "never more points than letters")

        var own = OwnMandala()
        own.addSpheres("Дом\nЛес")
        own.add("a\nb\nc\nd", to: own.spheres[0].id)
        let p = own.centre.points
        own.way = OwnWay(from: start)
        suite.expect(p.allSatisfy { own.place(of: $0) == 3 }, "at first everything is at the end")
        func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: start) ?? start }
        var program = SelfProgram(negative: "", positive: "b")
        program.plusSince = start
        program.doneDays = (0..<99).map { OwnWay.key(day($0)) }
        own.put(p[0].id, at: 0, [])
        own.put(p[1].id, at: 1, [])
        func share(_ n: Int) -> Double { own.share(of: own.centre.points[1], in: [program], today: day(n)) }
        suite.expect(share(0) == 0.01 && share(49) == 0.5 && share(98) == 0.99, "a day done is one in a hundred")
        suite.expect(share(100) == 0.98 && own.share(of: own.centre.points[2], in: [program], today: day(9)) == 0, "a day missed takes one back")
        suite.expect(own.count([program], today: day(99)).isEmpty, "a day short, it is not there yet")
        suite.expect(abs(own.share(of: own.spheres[0].id, in: [program], today: day(49)) - 1.5 / 4) < 0.0001 && own.share(of: own.spheres[1].id, in: []) == 0, "a sphere is the mean of its points")
        suite.expect(own.weakest(in: [program], today: day(49)) == [own.spheres[1].id] && OwnMandala().weakest(in: []).isEmpty, "the weakest sphere is told")
        func plan(_ index: Int, _ point: Int = 1) -> Double { own.plan(of: own.centre.points[point], by: index, in: [], today: start) }
        suite.expect(plan(1) == 0.9 && plan(2) == 1 && plan(0) == 0 && plan(1, 0) == 1 && plan(1, 2) == 0, "how far it comes by a day with none missed")
        program.doneDays.append(OwnWay.key(day(99)))
        suite.expect(own.count([program], today: day(99)).map(\.text) == ["b"] && own.place(of: own.centre.points[1]) == 0, "its scale full, it comes over by itself")
        suite.expect(own.count([program], today: day(99)).isEmpty, "and only once")
        var undone = program
        undone.doneDays.removeLast()
        var back = own
        _ = back.count([undone], today: day(99))
        suite.expect(back.place(of: back.centre.points[1]) == 1, "a tick taken back the same day takes it back")
        _ = own.count([], today: day(100))
        suite.expect(own.place(of: own.centre.points[1]) == 0 && own.place(of: own.centre.points[0]) == 0, "after that it stays, whatever becomes of the choice")
        own.centre.points[1].have = nil
        own.centre.points[1].stays = true
        suite.expect(own.count([program], today: day(100)).isEmpty && own.place(of: own.centre.points[1]) == 1, "put back by hand, it does not go over again")
        _ = own.count([program], today: day(102))
        suite.expect(own.centre.points[1].stays == nil, "until its scale has fallen")
        let same = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(own))
        suite.expect(same == own, "the way saved and read the same")
        if let stop = own.way?.stops.first?.id { own.drop(stop: stop) }
        suite.expect(own.way?.stops.count == 1 && own.place(of: own.centre.points[1]) == 1 && own.centre.points[1].stop == own.way?.stops.first?.id, "a point of the way gone, its own go to the next")
        if let stop = own.way?.stops.first?.id { own.drop(stop: stop) }
        suite.expect(own.centre.points[1].stop == nil && own.place(of: own.centre.points[1]) == own.way?.last, "and from the last one to the end")

        for (name, icon) in [("Сердце и состояние", "heart"), ("Тело и чистота", "figure.walk"), ("Воля", "flame"), ("Деньги", "banknote"), ("Нечто", "circle.hexagongrid")] {
            suite.expect(OwnSymbol.of(name) == icon, "a picture by the name: \(name)")
        }
    }

    /// Every link in one picture from left to right, whatever the links are.
    private static func ownMap(_ suite: TestSuite) {
        typealias Links = [(from: Int, to: Int)]
        func check(_ links: Links, _ count: Int, _ name: String) -> OwnMap {
            let map = OwnMap(count: count, links: links)
            var column: [Int: Int] = [:], passes: [Int: [Int]] = [:], seen = 0
            for (at, stops) in map.columns.enumerated() {
                for stop in stops {
                    switch stop {
                    case .sphere(let index): seen += 1; column[index] = at
                    case .pass(let link): passes[link, default: []].append(at)
                    }
                }
            }
            suite.expect(seen == column.count && Set(column.keys).union(map.loose) == Set(0..<count) && Set(column.keys).isDisjoint(with: map.loose), "every sphere stands once: \(name)")
            suite.expect(map.columns.allSatisfy { !$0.isEmpty }, "no empty column: \(name)")
            for (index, link) in links.enumerated() {
                guard let a = column[link.from], let b = column[link.to] else { suite.expect(false, "a tied sphere has its column: \(name)"); continue }
                suite.expect(map.back.contains(index) ? a > b : a < b, "a link runs on, or is known to run back: \(name)")
                suite.expect((passes[index] ?? []).sorted() == Array((min(a, b) + 1)..<max(min(a, b) + 1, max(a, b))), "a long link has a pass in each column between: \(name)")
            }
            return map
        }
        let chain = check([(2, 0), (0, 1), (1, 3)], 4, "a chain")
        suite.expect(chain.columns == [[.sphere(2)], [.sphere(0)], [.sphere(1)], [.sphere(3)]] && chain.back.isEmpty, "a chain stands in its order")
        suite.expect(check([(0, 1), (1, 2), (0, 2)], 3, "a long link").columns[1].count == 2, "it goes round the sphere between")
        suite.expect(check([(0, 1), (1, 0)], 2, "there and back").back.count == 1, "one of two runs back")
        suite.expect(check([(0, 1), (1, 2), (2, 0)], 3, "a ring").back.count == 1, "a ring is cut once")
        suite.expect(check([], 8, "nothing").loose.count == 8, "with no links all are loose")
        _ = check((0..<8).flatMap { a in (0..<8).filter { $0 != a }.map { (from: a, to: $0) } }, 8, "everything tied to everything")
        var seed: UInt64 = 7
        for round in 0..<60 {
            var links: Links = []
            for a in 0..<8 { for b in 0..<8 where a != b { seed = seed &* 6364136223846793005 &+ 1442695040888963407; if (seed >> 33) % 100 < UInt64(5 + round) { links.append((a, b)) } } }
            _ = check(links, 8, "at random \(round)")
        }
        let waves = OwnMap.waves(from: 0, links: [(0, 1), (0, 2), (1, 0), (2, 4), (2, 1), (4, 7), (3, 5)])
        suite.expect(waves == [[0], [1, 2], [4], [7]], "one after another, each once")
        suite.expect(OwnMap.waves(from: 5, links: [(3, 5)]) == [[5]], "with nothing after it, it stands alone")
    }

    /// Eight main points in every sphere, one's own inside them; and the
    /// choices that show a point in deeds.
    private static func ownGathered(_ suite: TestSuite) {
        var own = OwnMandala()
        own.add("Я есть сила\nЯ есть садовник\n3 окна в доме\nЯ есть рассвет\nЯ есть покой\nЯ есть тишина\nЯ есть сила")
        let p = own.centre.points
        for ru in [true, false] {
            let task = OwnReply.task(own, title: "t", ru: ru)
            suite.expect(OwnReply.isTask(task) && task.contains(ru ? "ровно 8 главных пунктов" : "Exactly 8 main points") && task.contains("7. Я есть сила"), "the task asks for eight main points")
            suite.expect(OwnReply.gather(task, for: own) == nil || OwnReply.isTask(task), "the task is not taken for the answer")
        }
        func gather(_ text: String) -> [String: [String: [Int]]]? {
            OwnReply.gather(text, for: own).map { g in
                Dictionary(uniqueKeysWithValues: g.spheres.map { s in (s.name, Dictionary(uniqueKeysWithValues: s.mains.map { m in (m.text, m.from.compactMap { id in p.firstIndex { $0.id == id }.map { $0 + 1 } }) })) })
            }
        }
        let answer = "```\n# Воля\n1. Я есть садовник: у меня всё растёт\n- 2. Я есть садовник\n- 4. Я есть рассвет\n2. Я есть сила\n- 1. Я есть сила\n- 7. Я есть сила\n3. Я есть смелость\n- новое\n\n# Дом\n1. 3 окна в доме\n- 3. 3 окна в доме\n2. Я есть покой и тишина\n- 5. Я есть покой\n- 6. Я есть тишина\n```"
        let want: [String: [String: [Int]]] = ["Воля": ["Я есть садовник: у меня всё растёт": [2, 4], "Я есть сила": [1, 7], "Я есть смелость": []],
                                               "Дом": ["3 окна в доме": [3], "Я есть покой и тишина": [5, 6]]]
        suite.expect(gather(answer) == want, "main points with one's own under them")
        suite.expect(gather("Вот раскладка:\n\n# Мандала\n## 1. Воля\n1) **Я есть садовник: у меня всё растёт**\n   * Я есть садовник\n   * я есть рассвет.\n2) Я есть сила\n   – 1\n   – 7\n3) Я есть смелость\n   – (новое)\n## 2. Дом\n1) 3 окна в доме\n2) Я есть покой и тишина\n   • 5. Я есть покой\n   • 6. Я есть тишина\n\nГотово!") == want, "another chat's manner of writing it")
        suite.expect(OwnReply.gather(answer.replacingOccurrences(of: "- 6. Я есть тишина\n", with: ""), for: own)?.left == [p[5].id], "one that was lost is told")
        suite.expect(OwnReply.gather("# Лес\n- Я есть сила\n# Дом\n- Я есть покой", for: own) == nil && OwnReply.gather("# Лес\n1. Я есть сила\n# Дом\n5. Я есть покой", for: own) == nil, "a plain sorting is not this")
        suite.expect(OwnReply.gather("# План\n1. Купить хлеб\n- белый\n# Ещё\n1. Позвонить\n- маме", for: own) == nil, "someone else's list is not this")

        guard let got = OwnReply.gather(answer, for: own) else { return suite.expect(false, "the answer is read") }
        own.centre.points[1].have = true
        own.addSpheres("Старая")
        own.place(p[4].id, in: own.spheres[0].id)
        own.gather(got.spheres)
        func texts(_ name: String) -> [String] { own.spheres.first { $0.name == name }.map { own.points(in: $0.id).map(\.text) } ?? [] }
        suite.expect(texts("Воля") == ["Я есть садовник: у меня всё растёт", "Я есть сила", "Я есть смелость"] && texts("Дом").count == 2 && own.centre.points.count == 5 && own.unsorted.isEmpty, "only the main ones stand in the spheres")
        let first = own.centre.points[0]
        suite.expect(first.id == p[1].id && first.have == true && first.within == ["Я есть садовник", "Я есть рассвет"], "the first keeps its place, and all their words are inside")
        suite.expect(own.centre.points[2].suggested && !first.suggested && own.centre.points[3].from == nil, "a new one is told from one's own, one alone is itself")
        let same = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(own))
        suite.expect(same == own, "gathered, saved and read the same")
        let everything = { (o: OwnMandala) in Set(o.centre.points.flatMap { $0.within.isEmpty ? [$0.text] : $0.within + [$0.text] }) }
        own.lead(first.id, with: 1)
        suite.expect(own.centre.points[0].text == "Я есть рассвет" && own.centre.points[0].within == ["Я есть садовник", "Я есть садовник: у меня всё растёт"], "one of them takes its place")
        own.takeOut(first.id, 0)
        suite.expect(own.centre.points[1].text == "Я есть садовник" && own.centre.points[1].sphere == own.centre.points[0].sphere && own.centre.points.count == 6, "one of them is on its own again")
        suite.expect(everything(own).isSuperset(of: Set(p.map(\.text))), "no word of one's own is lost")
        let new = own.centre.points[3]
        own.edit(new.id, "Я есть смелость и риск")
        suite.expect(new.suggested && !own.centre.points[3].suggested, "a new one put in one's own words is one's own")
        if let again = OwnReply.gather("# Воля\n1. Всё вместе\n- 1. Я есть рассвет\n- 2. Я есть садовник\n# Дом\n1. Покой\n- 6. Я есть покой и тишина", for: own) {
            var twice = own
            twice.gather(again.spheres)
            suite.expect(twice.centre.points[0].within == ["Я есть рассвет", "Я есть садовник: у меня всё растёт", "Я есть садовник"] && everything(twice).isSuperset(of: Set(p.map(\.text))) && twice.unsorted.count == own.centre.points.count - 3, "gathered again, the first words stay inside and the rest stays itself")
        } else { suite.expect(false, "gathered again") }

        own.way = OwnWay(from: Date())
        func choice(_ point: UUID?, done: Int, words: String = "x") -> SelfProgram {
            var c = SelfProgram(negative: "", positive: words)
            c.point = point
            c.plusSince = Calendar.current.date(byAdding: .day, value: -done, to: Date())
            c.doneDays = (1...max(1, done)).prefix(done).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.map(OwnWay.key)
            return c
        }
        let one = own.centre.points[1], deeds = [choice(one.id, done: 40), choice(one.id, done: 20), choice(nil, done: 90), choice(own.centre.points[0].id, done: 10)]
        suite.expect(own.choices(of: one, in: deeds).count == 2 && abs(own.share(of: one, in: deeds) - 0.3) < 0.0001, "several choices show one point, and it is their mean")
        suite.expect(own.share(of: own.centre.points[2], in: deeds) == 0, "with none it is not begun")
        suite.expect(own.beliefs(in: deeds).map(\.id) == [own.centre.points[0].id, one.id], "those shown in deeds stand among the beliefs")
        own.centre.points[2].held = true
        suite.expect(own.beliefs(in: []).map(\.id) == [own.centre.points[2].id], "and one taken there before it has any")
    }

    /// Spheres, the points in them, and a neural network's answer read back.
    private static func ownSpheres(_ suite: TestSuite) {
        let old = #"{"версия":1,"центр":{"название":"n","пункты":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","текст":"a"}]}}"#
        let first = try? JSONDecoder().decode(OwnMandala.self, from: Data(old.utf8))
        suite.expect(first?.centre.points.count == 1 && first?.spheres.isEmpty == true, "a file from before the spheres opens")

        var own = OwnMandala()
        own.add("Ёлка зелёная\nСтол из дуба\n3 окна в доме\nСтол из дуба\nДлинная дорога к тёплому морю\nТихий вечер")
        own.addSpheres("Лес\nДом\nлес")
        suite.expect(own.spheres.map(\.name) == ["Лес", "Дом"] && own.unsorted.count == 6, "a sphere is not doubled")
        let p = own.centre.points
        own.place(p[0].id, in: own.spheres[0].id)
        suite.expect(own.points(in: own.spheres[0].id) == [own.centre.points[0]] && own.unsorted.count == 5, "a point in its sphere")
        let same = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(own))
        suite.expect(same == own, "spheres saved and read the same")
        var less = own
        less.removeSphere(own.spheres[0].id)
        suite.expect(less.spheres.count == 1 && less.unsorted.count == 6 && less.centre.points[0].sphere == nil, "a sphere gone, its points stay")

        func names(_ text: String) -> [String: [Int]]? {
            OwnReply.read(text, for: own).map { plan in
                Dictionary(uniqueKeysWithValues: plan.spheres.map { s in (s.name, s.points.compactMap { id in p.firstIndex { $0.id == id } }) })
            }
        }
        let exact = "```\n# Лес\n1. Ёлка зелёная\n5. Длинная дорога к тёплому морю\n\n# Дом\n2. Стол из дуба\n3. 3 окна в доме\n4. Стол из дуба\n\n# Покой\n\n# Без сферы\n6. Тихий вечер\n```"
        suite.expect(names(exact) == ["Лес": [0, 4], "Дом": [1, 2, 3], "Покой": []], "the answer as asked for")
        suite.expect(names("Вот раскладка:\n\n# Мандала\n## 1. **Лес** (2)\n- елка зеленая.\n- «Тихий вечер»\n## Сфера 2: Дом:\n- **Стол из дуба**\n- 3 окна в доме") == ["Лес": [0, 5], "Дом": [1, 2]],
                     "a freer answer: a title, bullets, other quotes")
        suite.expect(names("Лес\nЁлка зелёная\nТихий вечер\nДом\nСтол из дуба") == ["Лес": [0, 5], "Дом": [1]], "copied from the chat without its marks")
        suite.expect(names("**Лес**\n5. Длинная дорога к морю\n**Дом**\n2. Стол из дуба") == ["Лес": [4], "Дом": [1]], "a word lost, the number tells")
        suite.expect(names("# Лес\n5. Совсем другое\n# Дом\n2. Ещё что-то") == nil, "other words are no answer")
        suite.expect(names("# Планы\n- раз\n- два\n# Дом\n- Стол из дуба\n- три") == nil, "a list of one's own is no answer")
        suite.expect(names("Ёлка зелёная") == nil && names("") == nil, "nor is a line")
        suite.expect(names("Ёлка зелёная\nНовое дело\nСтол из дуба\nЕщё одно\nТихий вечер") == nil, "one's own list with new lines is no answer")
        suite.expect(names("- Новое\n- Ёлка зелёная\n- Второе\n- Стол из дуба") == nil, "nor with bullets")
        suite.expect(names("**Тихий вечер**\n1. Ёлка зелёная\n**Дом**\n2. Стол из дуба") == ["Тихий вечер": [0], "Дом": [1]], "a sphere may be named as a point is")
        suite.expect(OwnReply.isPiece("# Лес\n1. Ёлка зелёная", of: own) && !OwnReply.isPiece("- Ёлка зелёная\n- b", of: own) && !OwnReply.isPiece("# План\n- b", of: own),
                     "a piece of an answer is known from a list")
        suite.expect(OwnReply.read(exact, for: own)?.nowhere == [p[5].id], "a point without a sphere is told")
        let long = (1...8).map { "# С\($0)\n" + ($0 <= 5 ? "\($0). \(p[$0 - 1].text)" : "") }.joined(separator: "\n") + "\n# Итог"
        suite.expect(OwnReply.read(long, for: own)?.spheres.map(\.name) == (1...8).map { "С\($0)" }, "closing words are no sphere")
        var kept = own
        let there = Dictionary(uniqueKeysWithValues: own.centre.points.map { ($0.id, $0.sphere) })
        let free = Set(own.unsorted.map(\.id))
        kept.layRest([(name: "Совсем новая", points: own.centre.points.map(\.id)), (name: "Пустая", points: [])])
        suite.expect(kept.centre.points.allSatisfy { free.contains($0.id) || $0.sphere == there[$0.id] }, "sorted points stay when only the rest is laid")
        suite.expect(kept.unsorted.isEmpty && !kept.spheres.contains { $0.name == "Пустая" }, "the rest is laid, and no empty sphere comes")
        var tiedUp = own
        let a = own.spheres[0].id, b = own.spheres[1].id
        tiedUp.tie(a, to: b); tiedUp.tie(b, to: a); tiedUp.tie(a, to: a); tiedUp.tie(a, to: UUID())
        suite.expect(tiedUp.links == [.init(from: a, to: b), .init(from: b, to: a)], "a link each way, none to itself or to nowhere")
        suite.expect((try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(tiedUp))) == tiedUp, "links saved and read the same")
        // Links are marked sphere by sphere: from where, to where, let go, the next.
        do {
            let c = UUID()
            var held: UUID?, made: [OwnMandala.Link] = []
            func press(_ id: UUID) { let next = OwnMandala.pressed(id, held: held, linking: true); held = next.held; if let link = next.link { made.append(link) } }
            press(a)
            suite.expect(held == a && made.isEmpty, "the first press only says where the links go from")
            press(b); press(c)
            suite.expect(held == a && made == [.init(from: a, to: b), .init(from: a, to: c)], "every press after it is a link from the same one")
            held = nil
            press(b)
            suite.expect(held == b && made.count == 2, "let go, the next press takes another sphere and draws nothing")
            press(b)
            suite.expect(held == nil && made.count == 2, "pressed itself, the one held is let go")
            let read = OwnMandala.pressed(b, held: a, linking: false), same = OwnMandala.pressed(a, held: a, linking: false)
            suite.expect(read.held == b && read.link == nil && same.held == a && same.link == nil, "looking at points draws nothing and always has a sphere")
        }
        // All links away at once: nothing else goes with them, and it stays finished.
        var linked = tiedUp
        linked.ready = true
        var untied = linked
        untied.untie()
        suite.expect(untied.links.isEmpty && untied.isReady, "links reset, and the mandala is still set up")
        suite.expect(untied.spheres == linked.spheres && untied.centre == linked.centre, "links reset, every sphere and point is where it was")
        let bareLinks = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(untied))
        suite.expect(bareLinks == untied && bareLinks?.links.isEmpty == true, "links reset, saved and read the same")
        untied.links = linked.links
        suite.expect(untied == linked, "links are all that a reset takes away")
        tiedUp.tie(a, to: b)
        suite.expect(tiedUp.links == [.init(from: b, to: a)], "the same link again takes it away")
        tiedUp.removeSphere(b)
        suite.expect(tiedUp.links.isEmpty, "a sphere gone, its links go too")
        suite.expect(!own.isReady && first?.isReady == false, "not finished till said so")
        var ready = own
        ready.ready = true
        let again = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(ready))
        suite.expect(ready.isReady && again == ready && again?.isReady == true, "finished, saved and read the same")
        ready.removeSphere(b)
        suite.expect(ready.spheres.count > 1 || !ready.isReady, "with one sphere it is not finished")
        var filled = own
        filled.add("раз\nдва", to: a)
        suite.expect(filled.points(in: a).suffix(2).map(\.text) == ["раз", "два"], "points written straight into a sphere")

        var bare = OwnMandala()
        bare.add("a\nb")
        for ru in [true, false] {
            let task = OwnReply.task(bare, title: "t", ru: ru)
            suite.expect(OwnReply.must(ru).allSatisfy { task.contains("- \($0.name): ") }, "the task names the spheres that must be there")
        }
        bare.addSpheres("Тело\nДеньги")
        suite.expect(OwnReply.missing(bare, true).map(\.name) == ["Сердце и состояние", "Воля"], "a sphere there under a shorter name is not asked for twice")
        bare.addSpheres("a1\na2\na3\na4\na5\nСила воли")
        let eight = OwnReply.task(bare, title: "t", ru: true)
        suite.expect(eight.contains("сфер ровно 8") && !eight.contains("Обязательные") && OwnReply.missing(bare, true).map(\.name) == ["Сердце и состояние"], "never a ninth sphere, and will by another form is known")
        bare.addSpheres("Девятая")
        suite.expect(bare.spheres.count == 8 && !bare.spheres.contains { $0.name == "Девятая" }, "a ninth sphere does not come")
        var few = OwnMandala()
        few.add("a\nb")
        suite.expect(OwnReply.task(few, title: "t", ru: true).contains("Отдельную сферу «Дух»"), "no spirit apart")
        few.addSpheres("Дух")
        suite.expect(!OwnReply.task(few, title: "t", ru: true).contains("Отдельную сферу «Дух»"), "a spirit chosen by oneself is left alone")

        var nine = OwnMandala()
        nine.add((1...19).map { "слово \($0)" }.joined(separator: "\n"))
        let names = ["Воля", "b", "c", "d", "e", "f", "g", "h", "i"]
        let wide = names.enumerated().map { n, name in "# \(name)\n" + (n == 0 ? "19. слово 19" : "\(n * 2 - 1). слово \(n * 2 - 1)\n\(n * 2). слово \(n * 2)") }.joined(separator: "\n")
        let cut = OwnReply.read(wide, for: nine)
        suite.expect(cut?.spheres.count == 8 && cut?.spheres.contains { $0.name == "Воля" } == true && cut?.nowhere.count == 2, "an answer of nine keeps eight, those that must be there among them")
        nine.addSpheres("1\n2\n3\n4\n5\n6\n7\n8")
        nine.place(nine.centre.points[18].id, in: nine.spheres[0].id)
        nine.lay(["b", "c"].map { ($0, []) } + [("d", [nine.centre.points[18].id])])
        suite.expect(nine.spheres.count == 8 && nine.spheres.suffix(3).map(\.name) == ["b", "c", "d"] && nine.points(in: nine.spheres[7].id).count == 1, "empty spheres make way for those of the answer")
        var other = own
        other.replace("- Тихий вечер\n- ёлка зеленая\n- Новое")
        suite.expect(other.centre.points.map(\.text) == ["Тихий вечер", "ёлка зеленая", "Новое"] && other.centre.points[0].id == p[5].id, "a new list instead of the old")
        suite.expect(other.centre.points[1].sphere == own.spheres[0].id && other.spheres == own.spheres, "a point in both keeps its sphere")
        var twin = own
        twin.lay([("🏠 «дом»", [p[1].id])])
        suite.expect(twin.spheres.count == 2 && twin.centre.points[1].sphere == own.spheres[1].id, "a sphere is known by its words")
        for ru in [true, false] {
            let task = OwnReply.task(own, title: "Кто я", ru: ru)
            suite.expect(OwnReply.isTask(task) && !OwnReply.isTask(exact), "the task is known from the answer")
            suite.expect(task.hasSuffix("6. Тихий вечер") && task.contains("- Лес\n- Дом"), "it holds every point and the spheres chosen")
        }
        var laid = own
        let plan = OwnReply.read(exact, for: own)
        laid.lay((plan?.spheres ?? []).map { ($0.name, $0.points) })
        suite.expect(laid.spheres.map(\.name) == ["Лес", "Дом", "Покой"] && laid.spheres[0].id == own.spheres[0].id, "spheres already there stay themselves")
        suite.expect(laid.unsorted.map(\.text) == ["Тихий вечер"] && laid.centre.points.map(\.text) == own.centre.points.map(\.text), "no point lost or changed")
    }

    /// One's own mandala: points typed, pasted, changed, moved, put back.
    private static func ownMandala(_ suite: TestSuite) {
        var own = OwnMandala()
        let texts = { own.centre.points.map(\.text) }
        own.add("  a  "); own.add("   "); own.add("")
        suite.expect(texts() == ["a"], "a point is trimmed, an empty one never kept")
        own.add("1. b\n\n- c\n• d")
        suite.expect(texts() == ["a", "b", "c", "d"], "a pasted list becomes points without its bullets")
        own.add("- 5 %")
        suite.expect(texts().last == "- 5 %", "a single line stays as typed")
        let b = own.centre.points[1]
        suite.expect(own.edit(b.id, "bb\nbc") == nil && texts() == ["a", "bb", "bc", "c", "d", "- 5 %"], "a change may bring more points")
        suite.expect(own.centre.points[1].id == b.id, "and the point stays itself")
        let gone = own.edit(b.id, " ")
        suite.expect(gone?.index == 1 && gone?.point.text == "bb" && texts().count == 5, "no words take the point away")
        if let gone { own.put(gone.point, at: gone.index); own.put(gone.point, at: gone.index) }
        suite.expect(texts() == ["a", "bb", "bc", "c", "d", "- 5 %"], "put back once, in its place")
        own.swap(0, 1); own.swap(5, 6); own.swap(-1, 0)
        suite.expect(texts().prefix(2) == ["bb", "a"] && texts().count == 6, "points change places, never past the ends")
        own.put(OwnMandala.Point(text: "z"), at: 99)
        suite.expect(texts().last == "z", "a place that is gone means the end")
        suite.expect(own.edit(UUID(), "x") == nil && texts().count == 7, "an unknown point changes nothing")
        var list = OwnMandala()
        list.add("x")
        list.add((1...67).map { "- line \($0)" }.joined(separator: "\r\n") + "\n\n# h\n- [ ] t\n+ p\n-5 %")
        suite.expect(list.centre.points.count == 72 && list.centre.points[67].text == "line 67", "a whole file loads after what is there")
        suite.expect(list.centre.points.suffix(4).map(\.text) == ["h", "t", "p", "-5 %"], "its marks go, its words stay")
        let loaded = Array(list.centre.points.dropFirst())
        list.edit(loaded[0].id, "mine")
        list.drop(loaded)
        suite.expect(list.centre.points.map(\.text) == ["x", "mine"], "taken back whole, but for what was changed since")
        own.centre.name = "n"
        let back = try? JSONDecoder().decode(OwnMandala.self, from: JSONEncoder().encode(own))
        suite.expect(back == own, "saved and read the same")
    }
}
