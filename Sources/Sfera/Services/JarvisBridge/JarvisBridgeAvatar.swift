// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import Foundation

/// The avatar by voice: its views, spheres, points of the way, and going into
/// a sphere and a point and back. Everything here only looks: nothing in the
/// mandala's file changes by it.
extension JarvisBridge {
    private enum AvatarView: String { case segments, ribbons, flow }

    private static var avatar: OwnMandalaStore { OwnMandalaStore.shared }
    private static var avatarOpen: Bool { SelfWorkService.shared.isOpen && SelfWorkService.shared.model.avatar }

    private static var avatarLook: OwnMode {
        UserDefaults.standard.string(forKey: DefaultsKey.selfWorkOwnMode).flatMap(OwnMode.init) ?? .walk
    }
    private static var avatarView: AvatarView {
        !avatar.linking ? .segments : UserDefaults.standard.bool(forKey: DefaultsKey.selfWorkOwnFlow) ? .flow : .ribbons
    }

    private static let avatarViews: [String: AvatarView] = [
        "segments": .segments, "сегменты": .segments, "ribbons": .ribbons, "ленты": .ribbons, "flow": .flow, "поток": .flow
    ]
    private static let avatarLooks: [String: OwnMode] = [
        "constellation": .web, "web": .web, "созвездие": .web, "tree": .walk, "walk": .walk, "дерево": .walk,
        "map": .map, "схема": .map, "grid": .grid, "сетка": .grid, "сетка скиллов": .grid
    ]
    private static func lookName(_ look: OwnMode) -> String {
        switch look {
        case .web: "constellation"
        case .walk: "tree"
        case .map: "map"
        case .grid: "grid"
        }
    }

    /// Loads it as opening does; a text when there is nothing to show yet.
    private static func avatarProblem() -> String? {
        guard EdgeDockItem.avatar.isAvailable, EdgeDockService.shared.isOn else { return "the side panel is off" }
        SelfStore.shared.start()
        avatar.start()
        return avatar.mandala.isReady ? nil : "the avatar is still being set up: the user finishes it by hand first"
    }

    // MARK: Telling

    static func avatarStatus() -> Outcome {
        if let problem = avatarProblem() { return .failure(problem) }
        return .success(avatarJSON())
    }

    private static func percent(_ share: Double) -> Int { Int((share * 100).rounded()) }

    private static func avatarJSON() -> [String: Any] {
        let own = avatar.mandala, programs = SelfStore.shared.programs, view = avatarView, shown = Set(avatar.shown.map(\.id))
        let weak = Set(own.weakest(in: programs))
        var item: [String: Any] = [
            "open": avatarOpen, "view": view.rawValue, "percent": percent(own.share(in: programs)),
            "list": !UserDefaults.standard.bool(forKey: DefaultsKey.selfWorkOwnBare),
            "sides": avatarOpen ? SelfWorkService.shared.model.withSides : avatar.sides,
            "spheres": own.spheres.map { sphere -> [String: Any] in
                ["id": sphere.id.uuidString, "name": sphere.name, "percent": percent(own.share(of: sphere.id, in: programs)),
                 "points": own.points(in: sphere.id).count, "shown": shown.contains(sphere.id), "weakest": weak.contains(sphere.id)]
            }
        ]
        if view == .flow {
            item["look"] = lookName(avatarLook)
            if avatarLook == .walk { item["from"] = avatar.above ? "above" : "3d" }
        }
        let at = place()
        if let sphere = own.spheres.first(where: { $0.id == at.sphere }) { item["sphere"] = sphere.name }
        if let point = own.centre.points.first(where: { $0.id == at.point }) { item["point"] = OwnLevel.short(point.text) }
        if view == .segments { item["inside"] = avatar.inside }
        if let way = own.way {
            item["stop"] = way.letter(avatar.aim)
            item["daysLeft"] = way.left(Date())
            item["stops"] = (0..<way.count).map { index -> [String: Any] in
                var stop: [String: Any] = ["letter": way.letter(index), "day": OwnWay.key(way.date(index)), "term": OwnWayBar.term(way, index, true)]
                if let done = own.reached(by: index, in: programs) { stop["percent"] = percent(done) }
                return stop
            }
        }
        return item
    }

    /// The sphere and the point looked at now, in the view that shows.
    private static func place() -> OwnTrail {
        if avatarView == .flow, avatarLook == .walk { return avatar.walk }
        if avatarView == .flow, avatarLook == .grid { return avatar.web }
        return OwnTrail(sphere: avatar.tied, point: avatar.opened)
    }

    /// `sphere=`: its points in the order they stand in, with what is chosen for each.
    static func avatarPoints(_ query: [String: String]) -> Outcome {
        if let problem = avatarProblem() { return .failure(problem) }
        let own = avatar.mandala, programs = SelfStore.shared.programs
        guard let raw = text(query, "sphere") else { return .failure("sphere= is required") }
        let sphere: OwnMandala.Sphere
        switch findSphere(raw) { case .success(let found): sphere = found; case .failure(let error): return .failure(error.message) }
        return .success(["sphere": sphere.name, "percent": percent(own.share(of: sphere.id, in: programs)),
                         "points": own.points(in: sphere.id).enumerated().map { index, point -> [String: Any] in
            let choices = own.choices(of: point, in: programs)
            var item: [String: Any] = ["id": point.id.uuidString, "number": index + 1, "text": point.text, "short": OwnLevel.short(point.text) as Any,
                                       "percent": percent(own.share(of: point, in: programs)), "have": point.have == true]
            if let way = own.way { item["stop"] = way.letter(own.place(of: point)) }
            if !choices.isEmpty {
                item["choices"] = choices.map { ["id": $0.id.uuidString, "text": ($0.positive ?? $0.words) as Any, "doneToday": $0.isDone()] as [String: Any] }
            }
            return item
        }])
    }

    // MARK: Showing

    /// What is asked for, all of it checked before anything moves.
    private struct AvatarWish {
        var view: AvatarView?
        var look: OwnMode?
        var above: Bool?
        /// The spheres looked at; empty, all of them.
        var only: [UUID]?
        var sphere: UUID?
        var point: UUID?
        var aim: Int?
        var inside: Bool?
        var list: Bool?
        var sides: Bool?
        var home = false
        var back = false
    }

    /// Opens the avatar if it is not, and shows it as asked: `view=`, `look=`,
    /// `from=`, `only=`, `sphere=`, `point=`, `stop=`, `inside=`, `list=`,
    /// `sides=`, `home=1`, `back=1`. With none of them it only opens.
    static func avatarShow(_ query: [String: String], done: @escaping (Outcome) -> Void) {
        if let problem = avatarProblem() { return done(.failure(problem)) }
        let wish: AvatarWish
        switch avatarWish(query) { case .success(let read): wish = read; case .failure(let error): return done(.failure(error.message)) }
        if avatarOpen { return apply(wish, done) }
        EdgeDockService.shared.openSelfWork(avatar: true)
        // It comes out as it was left: only then is it told more.
        func wait(_ left: Int) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if avatarOpen, SelfWorkService.shared.model.shown {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { apply(wish, done) }
                } else if left > 0 { wait(left - 1) } else { done(.failure("the avatar did not open")) }
            }
        }
        wait(20)
    }

    static func avatarClose() -> Outcome {
        guard avatarOpen else { return .success(["open": false]) }
        SelfWorkService.shared.close()
        return .success(["open": false])
    }

    private static func avatarWish(_ query: [String: String]) -> Result<AvatarWish, BridgeError> {
        func fail(_ words: String) -> Result<AvatarWish, BridgeError> { .failure(BridgeError(words)) }
        let own = avatar.mandala
        var wish = AvatarWish()
        if let raw = text(query, "view")?.lowercased() {
            guard let view = avatarViews[raw] else { return fail("view= must be segments, ribbons or flow") }
            wish.view = view
        }
        if let raw = text(query, "look")?.lowercased() {
            guard let look = avatarLooks[raw] else { return fail("look= must be constellation, tree, map or grid") }
            wish.look = look
        }
        if let raw = text(query, "from")?.lowercased() {
            guard ["3d", "above"].contains(raw) else { return fail("from= must be 3d or above") }
            guard wish.look == nil || wish.look == .walk else { return fail("from= is only for look=tree") }
            wish.look = .walk
            wish.above = raw == "above"
        }
        if wish.look != nil {
            guard wish.view == nil || wish.view == .flow else { return fail("look= is only for view=flow") }
            wish.view = .flow
        }
        for (key, path) in [("inside", \AvatarWish.inside), ("list", \.list), ("sides", \.sides)] where text(query, key) != nil {
            guard let on = ["1": true, "true": true, "0": false, "false": false][query[key]?.lowercased() ?? ""] else { return fail("\(key)= must be 1 or 0") }
            wish[keyPath: path] = on
        }
        wish.home = flag(query, "home")
        wish.back = flag(query, "back")
        if let raw = text(query, "only", limit: 2000) {
            if ["all", "все"].contains(raw.lowercased()) { wish.only = [] } else {
                var only: [UUID] = []
                for name in raw.split(separator: ",") {
                    switch findSphere(String(name)) { case .success(let found): only.append(found.id); case .failure(let error): return .failure(error) }
                }
                guard !only.isEmpty else { return fail("only= must be sphere names, comma-separated, or all") }
                wish.only = Set(only).count == own.spheres.count ? [] : only
            }
        }
        let shown = wish.only.map { only in only.isEmpty ? own.spheres : own.spheres.filter { only.contains($0.id) } } ?? avatar.shown
        let here = place().sphere ?? avatar.tied ?? avatar.front
        if let raw = text(query, "sphere") {
            if ["next", "previous"].contains(raw.lowercased()) {
                guard !shown.isEmpty else { return fail("no spheres") }
                let at = shown.firstIndex { $0.id == here }, step = raw.lowercased() == "next" ? 1 : -1
                wish.sphere = shown[at.map { ($0 + step + shown.count) % shown.count } ?? 0].id
            } else {
                switch findSphere(raw) { case .success(let found): wish.sphere = found.id; case .failure(let error): return .failure(error) }
            }
        }
        if let raw = text(query, "point") {
            switch findPoint(raw, in: wish.sphere, near: here) {
            case .success(let found): wish.point = found.id; wish.sphere = found.sphere
            case .failure(let error): return .failure(error)
            }
            let view = wish.view ?? avatarView
            if view == .ribbons || view == .flow && (wish.look ?? avatarLook) == .map {
                return fail("only spheres show there: for a point use view=segments, or look=constellation, tree or grid")
            }
        }
        if let only = wish.only, !only.isEmpty, let sphere = wish.sphere, !only.contains(sphere) { return fail("sphere= is not among only=") }
        if let raw = text(query, "stop") {
            guard let way = own.way else { return fail("the avatar has no way yet") }
            guard let index = stop(raw, way) else {
                return fail("stop= must be one of " + (0..<way.count).map { "\(way.letter($0)) (\(OwnWayBar.term(way, $0, true)))" }.joined(separator: ", ") + "; or next, previous")
            }
            wish.aim = index
        }
        if wish.home, wish.back || wish.sphere != nil { return fail("home= goes without back=, sphere= and point=") }
        if wish.back, wish.sphere != nil || wish.view != nil { return fail("back= goes without a view, sphere= and point=") }
        return .success(wish)
    }

    private static func apply(_ wish: AvatarWish, _ done: @escaping (Outcome) -> Void) {
        let store = avatar
        guard avatarOpen, store.mandala.isReady else { return done(.failure("the avatar was closed")) }
        store.adding = nil
        store.told = nil
        store.timing = nil
        // Other spheres make another picture, which begins anew: it comes first.
        let was = store.only
        if let only = wish.only {
            if Set(only) != was ?? [] { store.look(at: nil); only.forEach { store.look(at: $0) } }
        } else if let sphere = wish.sphere, !store.shown.contains(where: { $0.id == sphere }) { store.look(at: nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + (store.only != was ? 0.2 : 0)) {
            guard avatarOpen else { return done(.failure("the avatar was closed")) }
            turn(wish)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { done(.success(avatarJSON())) }
        }
    }

    private static func turn(_ wish: AvatarWish) {
        let store = avatar, defaults = UserDefaults.standard
        if let look = wish.look { defaults.set(look.rawValue, forKey: DefaultsKey.selfWorkOwnMode) }
        if let view = wish.view {
            if view != .segments { defaults.set(view == .flow, forKey: DefaultsKey.selfWorkOwnFlow); store.inside = false }
            store.linking = view != .segments
            if store.linking, store.tied == nil { store.tied = store.front ?? store.firstTied }
        }
        if let above = wish.above { store.above = above }
        if let aim = wish.aim { store.aim = aim }
        if let list = wish.list { defaults.set(!list, forKey: DefaultsKey.selfWorkOwnBare) }
        if let sides = wish.sides { SelfWorkService.shared.model.withSides = sides; store.sides = sides }
        let view = avatarView, look = avatarLook
        func walk(to trail: OwnTrail) { if look == .walk { store.walk = trail } else if look == .grid { store.web = trail } }
        if wish.home {
            if view == .flow { walk(to: OwnTrail()); store.open(UUID(), false) } else { store.inside = false; store.tied = view == .segments ? nil : store.tied }
        } else if wish.back {
            if view == .flow, look == .walk || look == .grid { walk(to: (look == .walk ? store.walk : store.web).fewer) }
            else if let opened = store.opened, !(view == .segments && store.inside) { store.open(opened, false) }
            else if store.inside { store.inside = false } else if view == .segments { store.tied = nil }
        } else if let sphere = wish.sphere {
            store.tied = sphere
            if view == .flow { walk(to: OwnTrail(sphere: sphere, point: wish.point)) }
            if let point = wish.point {
                store.open(point, true)
                // Its row may be put away; on the sphere's own wheel it shows all the same.
                if view == .segments { store.inside = true }
            }
        }
        if let inside = wish.inside, view == .segments {
            if inside, store.tied == nil { store.tied = store.front ?? store.firstTied }
            store.inside = inside
        }
    }

    // MARK: By their names

    private static func findSphere(_ raw: String) -> Result<OwnMandala.Sphere, BridgeError> {
        let all = avatar.mandala.spheres
        if let found = all.first(where: { $0.id.uuidString == raw.uppercased() }) { return .success(found) }
        let found = OwnSpoken.matches(raw, all.map { [$0.name] }).map { all[$0] }
        if found.count == 1 { return .success(found[0]) }
        return .failure(BridgeError(found.isEmpty ? "no sphere named \(raw); there are: \(all.map(\.name).joined(separator: ", "))"
                                                  : "several spheres match: \(found.map(\.name).joined(separator: ", "))"))
    }

    /// By its id, its number in the sphere, or its words: in the sphere given,
    /// else in the one looked at, else in all of them.
    private static func findPoint(_ raw: String, in sphere: UUID?, near here: UUID?) -> Result<OwnMandala.Point, BridgeError> {
        let own = avatar.mandala, all = own.centre.points.filter { point in own.spheres.contains { $0.id == point.sphere } }
        if let found = all.first(where: { $0.id.uuidString == raw.uppercased() }) {
            return sphere == nil || found.sphere == sphere ? .success(found) : .failure(BridgeError("that point is in another sphere"))
        }
        if let number = Int(raw) {
            guard let sphere = sphere ?? here else { return .failure(BridgeError("a point's number needs sphere=")) }
            let points = own.points(in: sphere)
            return points.indices.contains(number - 1) ? .success(points[number - 1]) : .failure(BridgeError("the sphere has \(points.count) points"))
        }
        let lists = (sphere.map { [own.points(in: $0)] } ?? [here.map { own.points(in: $0) } ?? [], all]).filter { !$0.isEmpty }
        for list in lists {
            let found = OwnSpoken.matches(raw, list.map { [OwnLevel.short($0.text), $0.text] }).map { list[$0] }
            if found.count == 1 { return .success(found[0]) }
            if found.count > 1 { return .failure(BridgeError("several points match: " + found.prefix(6).map { OwnLevel.short($0.text) }.joined(separator: "; "))) }
        }
        return .failure(BridgeError("no point like \(raw); see avatar/points"))
    }

    /// A letter, heard or written in either alphabet; whole months from the
    /// start; the start, the final one, the nearest ahead, or one on or back.
    private static func stop(_ raw: String, _ way: OwnWay) -> Int? {
        let word = raw.lowercased()
        if let months = Int(word) { return (1...way.last).first { way.months($0) == months } }
        switch word {
        case "start", "старт": return 0
        case "final", "finish", "финал": return way.last
        case "nearest", "ближайшая": return way.near(Date())
        case "next": return min(way.last, avatar.aim + 1)
        case "previous": return max(0, avatar.aim - 1)
        default: break
        }
        let heard = [["a", "а", "эй"], ["b", "б", "в", "би", "бэ"], ["c", "с", "ц", "си", "сэ"], ["d", "д", "ди", "дэ"], ["e", "е", "э"], ["f", "ф", "эф"]]
        return heard.firstIndex { $0.contains(word) }.flatMap { $0 <= way.last ? $0 : nil }
    }
}

/// Finds a name by how it is said: whole, a part of it, or its words with
/// other endings.
enum OwnSpoken {
    static func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// How many letters the same word has in common, but for its ending;
    /// another word, none.
    static func alike(_ a: String, _ b: String) -> Int {
        let short = min(a.count, b.count), common = zip(a, b).prefix { $0 == $1 }.count
        return a == b || short >= 3 && common >= max(3, short - 2) && abs(a.count - b.count) <= 3 ? common : 0
    }

    /// The places of those that match best; more than one, and it is not clear which.
    static func matches(_ said: String, _ names: [[String]]) -> [Int] {
        let wanted = words(said)
        guard !wanted.isEmpty else { return [] }
        let all = names.map { $0.map(words) }, whole = wanted.joined(separator: " ")
        let exact = all.indices.filter { all[$0].contains(wanted) }
        if !exact.isEmpty { return exact }
        let part = all.indices.filter { all[$0].contains { (" " + $0.joined(separator: " ") + " ").contains(" " + whole + " ") } }
        if !part.isEmpty { return part }
        let telling = wanted.filter { $0.count > 2 }
        guard !telling.isEmpty else { return [] }
        // Every word has to be there; the nearest endings win.
        let near = all.map { $0.map { name in
            let each = telling.map { word in name.map { alike(word, $0) }.max() ?? 0 }
            return each.contains(0) ? 0 : each.reduce(0, +)
        }.max() ?? 0 }
        guard let best = near.max(), best > 0 else { return [] }
        return all.indices.filter { near[$0] == best }
    }
}
