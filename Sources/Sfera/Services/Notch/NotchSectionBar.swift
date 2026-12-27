// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Foundation

/// The bar under the open island: one glass capsule with every section's
/// icon in it. It is as wide as what it holds, and the island is always a
/// little wider than the bar.
enum NotchSectionBar {
    static let height: CGFloat = 38
    static let cell: CGFloat = 40
    static let inset: CGFloat = 6
    /// Between the island and the bar, unless the island floats under a black
    /// menu bar: there it repeats the space above the island.
    static let standardGap: CGFloat = 8
    static let gapRange = 2.0...24.0
    /// How far the island reaches past the bar on each side.
    static let overhang: CGFloat = 22
    static let limit = 12
    static let labelFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let labelLimit: CGFloat = 104
    /// The hover corridor: leaving the island for the bar never closes it.
    static let hoverMargin: CGFloat = 16
    static let hoverExitDelay = 0.18

    /// What the island needs to know about its bar.
    struct Size: Equatable {
        /// The bar as it is now, with the open section's name in it.
        var width: CGFloat
        /// The bar with its longest name: the island keeps to this one, so
        /// going from section to section never makes it breathe.
        var widest: CGFloat
        /// What the island asks for on its own account.
        var islandWidth: CGFloat { widest + NotchSectionBar.overhang * 2 }
    }

    /// The buttons in the bar. Nothing chosen yet means every section the
    /// island has, in the island's own order.
    static func actions(in defaults: UserDefaults = .standard) -> [NotchQuickAction] {
        chosen(in: defaults).filter { $0.isAvailable(in: defaults) }
    }

    /// The same with the sections that are off at the moment: they keep
    /// their place and come back to it.
    static func chosen(in defaults: UserDefaults = .standard) -> [NotchQuickAction] {
        guard let stored = defaults.string(forKey: DefaultsKey.notchBarItems), !stored.isEmpty else {
            return Array(NotchSupport.modules(in: defaults).map(NotchQuickAction.module).prefix(limit))
        }
        return parse(stored)
    }

    static func parse(_ stored: String) -> [NotchQuickAction] {
        var seen = Set<NotchQuickAction>()
        return Array(stored.split(separator: ",").compactMap { NotchQuickAction(id: String($0)) }
            // Pin and Settings have their own place in the island's top row.
            .filter { $0 != .pin && $0 != .settings && seen.insert($0).inserted }.prefix(limit))
    }

    static func encode(_ actions: [NotchQuickAction]) -> String { actions.map(\.id).joined(separator: ",") }

    /// The sections that are not in the bar: off, or waiting for their feature.
    static func left(in defaults: UserDefaults = .standard) -> [NotchModule] {
        let shown = Set(actions(in: defaults))
        return NotchModule.allCases.filter { !shown.contains(.module($0)) }
    }

    /// Settings keep one order: the bar's is the island's own.
    static func save(_ actions: [NotchQuickAction], in defaults: UserDefaults = .standard) {
        defaults.set(encode(actions), forKey: DefaultsKey.notchBarItems)
        let shown = actions.compactMap { action -> NotchModule? in if case .module(let module) = action { module } else { nil } }
        defaults.set((shown + NotchModule.allCases.filter { !shown.contains($0) }).map(\.rawValue).joined(separator: ","),
                     forKey: DefaultsKey.notchModuleOrder)
    }

    /// Puts a section or a button at the end of the bar, or takes it out. A
    /// section out of the bar is off in the island too. The last one stays.
    static func set(_ action: NotchQuickAction, on: Bool, in defaults: UserDefaults = .standard) {
        // The whole list, with what is off at the moment: it keeps its place.
        var list = chosen(in: defaults)
        if on {
            guard list.contains(action) || list.count < limit else { return }
            if case .module(let module) = action { show(module, true, in: defaults) }
            guard action.isAvailable(in: defaults) else { return }
            if !list.contains(action) { list.append(action) }
        } else {
            let shown = actions(in: defaults)
            guard shown.contains(action), shown.count > 1 else { return }
            list.removeAll { $0 == action }
            if case .module(let module) = action { show(module, false, in: defaults) }
        }
        save(list, in: defaults)
    }

    /// Puts one button where another stands, the rest moving over.
    static func move(_ action: NotchQuickAction, to other: NotchQuickAction, in defaults: UserDefaults = .standard) {
        var list = chosen(in: defaults)
        guard let from = list.firstIndex(of: action), let to = list.firstIndex(of: other), from != to else { return }
        list.remove(at: from)
        list.insert(action, at: to)
        save(list, in: defaults)
    }

    private static func show(_ module: NotchModule, _ shown: Bool, in defaults: UserDefaults) {
        switch module {
        case .timer: defaults.set(shown, forKey: DefaultsKey.notchTimerEnabled)
        case .calendar: defaults.set(shown, forKey: DefaultsKey.notchCalendarEnabled)
        case .notifications: defaults.set(shown, forKey: DefaultsKey.notchNotificationsEnabled)
        default: break
        }
        var hidden = Set((defaults.string(forKey: DefaultsKey.notchHiddenModules) ?? "").split(separator: ",").map(String.init))
        if shown { hidden.remove(module.rawValue) } else { hidden.insert(module.rawValue) }
        defaults.set(hidden.sorted().joined(separator: ","), forKey: DefaultsKey.notchHiddenModules)
    }

    static func showsName(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: DefaultsKey.notchBarShowsName) as? Bool ?? true
    }

    /// The space chosen in Settings, or nil while it follows the island.
    static func chosenGap(in defaults: UserDefaults = .standard) -> CGFloat? {
        guard let value = (defaults.object(forKey: DefaultsKey.notchBarGap) as? NSNumber)?.doubleValue,
              value.isFinite, value >= 0 else { return nil }
        return CGFloat(min(max(value, gapRange.lowerBound), gapRange.upperBound)).rounded()
    }

    static func labelWidth(_ name: String) -> CGFloat {
        name.isEmpty ? 0 : min(labelLimit, (name as NSString).size(withAttributes: [.font: labelFont]).width.rounded(.up)) + 10
    }

    static func width(count: Int, label: CGFloat = 0) -> CGFloat {
        count > 0 ? inset * 2 + CGFloat(count) * cell + label : 0
    }

    /// `names` are the names a section shows while it is open; `open` is the
    /// one that is open now.
    static func size(names: [String], open: Int?) -> Size {
        let labels = names.map(labelWidth)
        let now = open.flatMap { labels.indices.contains($0) ? labels[$0] : nil } ?? 0
        return Size(width: width(count: names.count, label: now), widest: width(count: names.count, label: labels.max() ?? 0))
    }

    /// In the stage's flipped coordinates, under the island's body.
    static func frame(width: CGFloat, body: CGRect, offset: CGFloat) -> CGRect {
        CGRect(x: body.midX - width / 2, y: body.maxY + offset, width: width, height: height)
    }

    static func hoverRect(_ bar: CGRect, body: CGRect) -> CGRect {
        guard bar.width > 0 else { return .null }
        return CGRect(x: bar.minX, y: body.maxY, width: bar.width, height: bar.maxY - body.maxY)
            .insetBy(dx: -hoverMargin, dy: -hoverMargin)
    }
}
