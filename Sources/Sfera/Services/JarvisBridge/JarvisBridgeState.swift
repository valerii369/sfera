// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import Foundation

/// One's state by voice: 0…10 with the heart at 4, marked, looked back at,
/// and how often it is asked for.
extension JarvisBridge {
    private static func stateJSON(_ entry: StateEntry) -> [String: Any] {
        ["id": entry.id.uuidString, "level": entry.level, "name": StateScale.name(entry.level, true),
         "side": "\(StateScale.side(entry.level))", "at": timeFormat.string(from: entry.date)]
    }

    /// How many marks, their mean, and how many on each side of the heart;
    /// with no marks there is no mean.
    private static func stateSum(_ levels: [Int]) -> [String: Any] {
        let shares = StateShares(levels)
        var sum: [String: Any] = ["count": shares.total, "below": shares.below, "heart": shares.heart, "above": shares.above]
        if let average = StateShares.average(levels) { sum["average"] = (average * 10).rounded() / 10 }
        return sum
    }

    private static func askingJSON() -> [String: Any] {
        let schedule = StateAskService.schedule
        var asking: [String: Any] = ["on": StateAskService.isOn, "every": schedule.every, "allDay": schedule.allDay,
                                     "from": StateStyle.clock(schedule.from), "to": StateStyle.clock(schedule.to),
                                     "sound": UserDefaults.standard.object(forKey: DefaultsKey.stateAskSound) as? Bool ?? true]
        if let next = StateAskService.next() { asking["next"] = timeFormat.string(from: next) }
        if let since = StateAskService.shared.waitingSince { asking["waitingSince"] = timeFormat.string(from: since) }
        return asking
    }

    /// `now` is the last mark while it still says how one is, twelve hours;
    /// `last` is the last one of all.
    static func stateStatus() -> Outcome {
        let store = StateStore.shared, date = Date()
        var item: [String: Any] = ["today": stateSum(store.log.on(date).map(\.level)), "asking": askingJSON(),
                                   "tab": UserDefaults.standard.string(forKey: DefaultsKey.stateTab) ?? "day"]
        if let now = store.log.current(date) { item["now"] = stateJSON(now) }
        if let last = store.log.last(date) { item["last"] = stateJSON(last) }
        return .success(item)
    }

    /// `level=` 0…10. Marked again within half a minute, the mark just made is
    /// corrected, as on the page; an open question is answered by it.
    static func stateSet(_ query: [String: String]) -> Outcome {
        guard let raw = text(query, "level"), let level = Int(raw), StateScale.levels.contains(level) else {
            return .failure("level= must be a whole number, 0…10; 4 is the heart")
        }
        let store = StateStore.shared, before = store.log.entries
        store.set(level)
        guard let made = store.log.last(Date()), made.level == level else { return .failure("not marked") }
        var item = stateJSON(made)
        if let was = before.first(where: { $0.id == made.id }) { item["corrected"] = was.level }
        item["today"] = stateSum(store.log.on(Date()).map(\.level))
        return .success(item)
    }

    /// `date=` one day with every mark, `month=` YYYY-MM as the page's month,
    /// or `days=` 1…31 up to today, 7 when none is given. Over several days
    /// the mean is of the days' own means, as the page tells it.
    static func stateHistory(_ query: [String: String]) -> Outcome {
        let log = StateStore.shared.log, calendar = Calendar.current
        func json(_ day: Date) -> [String: Any] {
            let marks = log.on(day)
            var item = stateSum(marks.map(\.level))
            item["date"] = dayFormat.string(from: day)
            item["marks"] = marks.map(stateJSON)
            return item
        }
        if let raw = text(query, "date") {
            guard let parsed = parseTime(raw), parsed.dayOnly else { return .failure("date= must be YYYY-MM-DD") }
            return .success(["days": [json(parsed.date)]])
        }
        let today = calendar.startOfDay(for: Date()), days: [StateDay]
        if let raw = text(query, "month") {
            guard raw.count == 7, let first = parseTime(raw + "-01"), first.dayOnly else { return .failure("month= must be YYYY-MM") }
            days = log.month(first.date).filter { $0.day <= today }
        } else {
            var count = 7
            if let raw = text(query, "days") {
                guard let days = Int(raw), (1...31).contains(days) else { return .failure("days= must be 1…31") }
                count = days
            }
            days = (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
                .map { StateDay(day: $0, levels: log.on($0).map(\.level)) }
        }
        var item = stateSum(days.flatMap(\.levels))
        if let average = StateShares.average(of: days) { item["average"] = (average * 10).rounded() / 10 }
        item["days"] = days.map { json($0.day) }
        return .success(item)
    }

    /// `id=` a mark of today, or the one that says how one is now though the
    /// day has changed; none, the last of them.
    static func stateDelete(_ query: [String: String]) -> Outcome {
        let store = StateStore.shared, date = Date(), today = store.log.on(date)
        let marks = today.isEmpty ? [store.log.current(date)].compactMap { $0 } : today
        let found: StateEntry?
        if let raw = text(query, "id") {
            guard let id = UUID(uuidString: raw) else { return .failure("id= must be a mark's id from state/history") }
            found = marks.first { $0.id == id }
        } else { found = marks.last }
        guard let mark = found else { return .failure("no such mark: only today's can be taken away") }
        store.remove(mark.id)
        return .success(["deleted": true, "level": mark.level, "at": timeFormat.string(from: mark.date),
                         "today": stateSum(store.log.on(Date()).map(\.level))])
    }

    /// The questions: `on=`, `every=` minutes, `from=` and `to=` as HH:MM,
    /// `sound=`; `now=1` asks at once, `later=1` puts the open one off by ten
    /// minutes. With none of them it only tells how it is set.
    static func stateAsk(_ query: [String: String]) -> Outcome {
        let defaults = UserDefaults.standard, service = StateAskService.shared
        var changes: [(key: String, value: Any)] = []
        for (name, key) in [("on", DefaultsKey.stateAsk), ("sound", DefaultsKey.stateAskSound)] {
            guard let raw = text(query, name) else { continue }
            guard let on = ["1": true, "true": true, "0": false, "false": false][raw.lowercased()] else { return .failure("\(name)= must be 1 or 0") }
            changes.append((key, on))
        }
        if let raw = text(query, "every") {
            guard let every = Int(raw), StateSchedule.everyRange.contains(every), every % StateSchedule.everyStep == 0 else {
                return .failure("every= must be 5…240 minutes, by 5")
            }
            changes.append((DefaultsKey.stateAskEvery, every))
        }
        for (name, key) in [("from", DefaultsKey.stateAskFrom), ("to", DefaultsKey.stateAskTo)] {
            guard let raw = text(query, name) else { continue }
            guard let minutes = clock(raw) else { return .failure("\(name)= must be HH:MM") }
            changes.append((key, minutes))
        }
        let now = flag(query, "now"), later = flag(query, "later")
        guard !(now && later) else { return .failure("now= goes without later=") }
        // Changing the times takes the postponed question away: one or the other.
        guard !later || changes.isEmpty else { return .failure("later= goes by itself") }
        if later {
            guard StateAskService.isOn else { return .failure("the questions are off: one put off would not come back") }
            guard service.putOff() else { return .failure("no question is open") }
            return .success(askingJSON())
        }
        for change in changes { defaults.set(change.value, forKey: change.key) }
        if !changes.isEmpty { service.check() }
        guard now else { return .success(askingJSON()) }
        let asked = service.askNow()
        // What was set is set, though nobody is there to be asked.
        if !asked, changes.isEmpty { return .failure("the question did not show: the screen is locked") }
        var item = askingJSON()
        item["asked"] = asked
        return .success(item)
    }

    private static func clock(_ raw: String) -> Int? {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), parts.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy(\.isNumber) }),
              let hour = Int(parts[0]), let minute = parts.count == 2 ? Int(parts[1]) : 0,
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    /// Opens the page: `tab=` day, week or month, `look=` horizon or flame.
    static func stateOpen(_ query: [String: String]) -> Outcome {
        // Only the page needs the panel: the questions come without it too.
        guard EdgeDockItem.state.isAvailable, EdgeDockService.shared.isOn else { return .failure("the side panel is off") }
        let defaults = UserDefaults.standard, tab = text(query, "tab")?.lowercased(), look = text(query, "look")?.lowercased()
        guard tab == nil || ["day", "week", "month"].contains(tab) else { return .failure("tab= must be day, week or month") }
        guard look == nil || StateLook(rawValue: look ?? "") != nil else {
            return .failure("look= must be \(StateLook.allCases.map(\.rawValue).joined(separator: " or "))")
        }
        if let tab { defaults.set(tab, forKey: DefaultsKey.stateTab) }
        if let look { defaults.set(look, forKey: DefaultsKey.stateLook) }
        EdgeDockService.shared.openPage(.state)
        return .success(["opened": "state", "tab": defaults.string(forKey: DefaultsKey.stateTab) ?? "day",
                         "look": defaults.string(forKey: DefaultsKey.stateLook) ?? StateLook.standard.rawValue])
    }
}
