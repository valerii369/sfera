// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Foundation

/// «Кто я есть»: one's own points, and the spheres they are sorted into. Each
/// change goes through the page's own store, which keeps a copy of a sorting
/// before it changes and offers to take it back.
extension JarvisBridge {
    private static var own: OwnMandalaStore {
        let store = OwnMandalaStore.shared
        store.start()
        return store
    }
    private static var ru: Bool { L10n.shared.language == .ru }

    static func spheresRead() -> Outcome {
        let mandala = own.mandala
        func json(_ point: OwnMandala.Point) -> [String: Any] {
            var item: [String: Any] = ["id": point.id.uuidString, "text": point.text]
            if !point.within.isEmpty { item["inside"] = point.within }
            return item
        }
        return .success([
            "name": mandala.centre.name.isEmpty ? (ru ? "Кто я есть" : "Who I am") : mandala.centre.name,
            "total": mandala.centre.points.count,
            "best": OwnReply.best,
            "spheres": mandala.spheres.map { ["id": $0.id.uuidString, "name": $0.name, "points": mandala.points(in: $0.id).map(json)] as [String: Any] },
            "unsorted": mandala.unsorted.map(json),
            "missing": OwnReply.missing(mandala, ru).map { ["name": $0.name, "about": $0.about] }
        ] as [String: Any])
    }

    /// `text=`: one point a line; those already there are not doubled.
    static func spheresPoints(_ query: [String: String]) -> Outcome {
        guard let given = text(query, "text", limit: 20_000) else { return .failure("text= is required") }
        let store = own
        store.settle()
        var known = Set(store.points.map { OwnReply.key($0.text) })
        let lines = OwnMandala.lines(given).map { String($0.prefix(300)) }
        let new = lines.filter { known.insert(OwnReply.key($0)).inserted }
        if !new.isEmpty {
            store.draft = new.joined(separator: "\n")
            store.addDraft()
        }
        return .success(["added": new.count, "already": lines.count - new.count, "total": store.points.count])
    }

    /// `text=`: one sphere a line, up to eight in all.
    static func spheresAdd(_ query: [String: String]) -> Outcome {
        guard let given = text(query, "text", limit: 1_000) else { return .failure("text= is required") }
        let store = own
        store.settle()
        let there = store.mandala.spheres
        var known = Set(there.map { OwnReply.key($0.name) })
        let new = OwnMandala.lines(given).map { String($0.prefix(60)) }.filter { known.insert(OwnReply.key($0)).inserted }
        guard there.count + new.count <= OwnReply.best else {
            return .failure("there can be \(OwnReply.best) spheres at most; there are \(there.count) already")
        }
        if !new.isEmpty {
            store.sphereDraft = new.joined(separator: "\n")
            store.addSphere()
        }
        return .success(["added": new.count, "spheres": store.mandala.spheres.map(\.name)])
    }

    /// `plan=` `[{"name": …, "points": [id, …]}]`. Points sorted already stay
    /// where they are, unless `all=1`.
    static func spheresSort(_ query: [String: String]) -> Outcome {
        let store = own
        store.settle()
        let list: [(name: String, item: [String: Any])]
        switch spherePlan(query, store.mandala) { case .success(let found): list = found; case .failure(let error): return .failure(error.message) }
        var plan = OwnReply.Plan(), used = Set<UUID>()
        for (name, item) in list {
            switch pointIDs(item["points"], store.mandala, &used) {
            case .success(let ids): plan.spheres.append(OwnReply.Sphere(name: name, points: ids))
            case .failure(let error): return .failure(error.message)
            }
        }
        guard plan.count > 0 else { return .failure("no points in the plan") }
        let was = store.mandala
        store.lay(plan, rest: !flag(query, "all"), ru: ru)
        return .success(["changed": store.mandala != was, "unsorted": store.mandala.unsorted.count,
                         "spheres": store.mandala.spheres.map { ["name": $0.name, "points": store.mandala.points(in: $0.id).count] as [String: Any] }])
    }

    /// `plan=` `[{"name": …, "main": [{"text": …, "from": [id, …]}]}]`: main
    /// points take the place of those they hold, whose words stay inside. A
    /// sorting already there is done anew only with `again=1`.
    static func spheresGather(_ query: [String: String]) -> Outcome {
        let store = own
        store.settle()
        let mandala = store.mandala
        guard mandala.unsorted.count == mandala.centre.points.count || flag(query, "again") else {
            return .failure("points are sorted already; again=1 gathers them anew, when the person asked for that")
        }
        let list: [(name: String, item: [String: Any])]
        switch spherePlan(query, mandala) { case .success(let found): list = found; case .failure(let error): return .failure(error.message) }
        var gathered = OwnReply.Gathered(), used = Set<UUID>()
        for (name, item) in list {
            guard let mains = item["main"] as? [[String: Any]], !mains.isEmpty else { return .failure("“\(name)” has no main points") }
            var out: [OwnReply.Main] = []
            for main in mains {
                guard let words = (main["text"] as? String).flatMap(plainLine) else { return .failure("a main point in “\(name)” has no text") }
                switch pointIDs(main["from"] ?? [String](), mandala, &used) {
                case .success(let ids): out.append(OwnReply.Main(text: String(words.prefix(300)), from: ids))
                case .failure(let error): return .failure(error.message)
                }
            }
            gathered.spheres.append((name, out))
        }
        guard !used.isEmpty else { return .failure("no points of the person's own in the plan") }
        gathered.left = mandala.centre.points.map(\.id).filter { !used.contains($0) }
        store.gather(gathered, ru: ru)
        return .success(["mains": gathered.mains.count, "new": gathered.mains.filter(\.from.isEmpty).count, "unsorted": store.mandala.unsorted.count,
                         "spheres": store.mandala.spheres.map { ["name": $0.name, "points": store.mandala.points(in: $0.id).count] as [String: Any] }])
    }

    // MARK: Reading a plan

    /// The spheres of a plan, each named once, with room for all of them.
    private static func spherePlan(_ query: [String: String], _ mandala: OwnMandala) -> Result<[(name: String, item: [String: Any])], BridgeError> {
        guard let raw = query["plan"], raw.utf8.count <= 200_000,
              let list = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [[String: Any]], !list.isEmpty else {
            return .failure(BridgeError("plan= must be a list of spheres in JSON"))
        }
        var out: [(name: String, item: [String: Any])] = [], names = Set<String>()
        for item in list {
            guard let name = (item["name"] as? String).flatMap(plainLine) else { return .failure(BridgeError("a sphere in the plan has no name")) }
            guard names.insert(OwnReply.key(name)).inserted else { return .failure(BridgeError("“\(name)” is in the plan twice")) }
            out.append((String(name.prefix(60)), item))
        }
        guard out.count <= OwnReply.best else { return .failure(BridgeError("there can be \(OwnReply.best) spheres at most")) }
        return .success(out)
    }

    private static func plainLine(_ text: String) -> String? {
        let line = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : line
    }

    private static func pointIDs(_ given: Any?, _ mandala: OwnMandala, _ used: inout Set<UUID>) -> Result<[UUID], BridgeError> {
        guard let raw = given as? [String] else { return .failure(BridgeError("points are given by their ids")) }
        var out: [UUID] = []
        for text in raw {
            guard let id = UUID(uuidString: text), mandala.centre.points.contains(where: { $0.id == id }) else { return .failure(BridgeError("no point \(text)")) }
            guard used.insert(id).inserted else { return .failure(BridgeError("point \(text) is in the plan twice")) }
            out.append(id)
        }
        return .success(out)
    }
}
