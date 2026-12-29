// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import CoreGraphics
import Foundation

/// Where the dashboard stands on the screen, and the names of its places.
enum DashboardRules {
    /// The strip over the page, for its close button.
    static let strip: CGFloat = 40

    /// The page's place, top-left origin: under the menu bar and the island,
    /// clear of the Dock. `visible` is the screen without the two.
    static func page(visible: CGRect, islandBottom: CGFloat) -> CGRect {
        let top = max(visible.minY + strip, islandBottom + 10)
        return CGRect(x: visible.minX, y: top, width: visible.width, height: max(0, visible.maxY - top))
    }

    /// The new looks' page: right under the menu bar, so its frame is whole and
    /// a floating island stands inside it. `safe` is how much of its top the
    /// island takes; the page keeps its name under that.
    static func tall(visible: CGRect, islandBottom: CGFloat) -> (page: CGRect, safe: CGFloat) {
        (visible, max(0, islandBottom - visible.minY))
    }

    /// What the Dock leaves over itself: its own edge stands that much under
    /// the room the system gives, so the page's frame may come closer to it.
    static func foot(dockHeight: CGFloat) -> CGFloat { dockHeight > 20 ? 3 : 0 }

    /// The close button's middle: in the strip, at the page's right.
    static func close(page: CGRect) -> CGPoint {
        CGPoint(x: page.maxX - 34, y: page.minY - strip / 2 + 2)
    }

    /// What the page is told while nobody speaks: that Jarvis is there, or that
    /// he is not. Not known counts as not there.
    static func quiet(running: Bool, bridge: Bool) -> String { running && bridge ? "idle" : "off" }

    /// The glass as the page names it: how the cards end, how much shows through.
    static func glass(calm: Bool, denser: Bool) -> (card: String, see: String) { (calm ? "calm" : "melt", denser ? "mid" : "more") }

    /// How loud a made-up speech is, 0…1: syllables, phrases and short breaths.
    static func sampleLevel(at t: Double) -> Double {
        let word = 0.55 + 0.27 * sin(t * 11) * sin(t * 2.3 + 1) + 0.18 * sin(t * 6.1)
        return sin(t * 1.7 + 1) > 0.93 ? 0.12 : 0.12 + 0.88 * min(1, max(0, word))
    }

    /// A place as the page spells it: nothing for the overview, `ig`, `ig/2`
    /// or `ig/all-0`. Nil for anything else; whether it is there the page
    /// itself tells.
    static func place(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard text.range(of: #"^([a-z]{1,8}(/(all-)?[0-9]{1,3})?)?$"#, options: .regularExpression) != nil else { return nil }
        return text
    }
}

/// How the dashboard looks, on trial: chosen in the settings of the side panel.
enum DashboardLook: Int, CaseIterable {
    case latest = 4, aqua = 1, before = 0   // 2 and 3 were tried and dropped

    /// What is kept; anything unknown is the main one.
    init(kept: Int?) { self = kept.flatMap(Self.init) ?? .latest }
    static var chosen: DashboardLook { DashboardLook(kept: UserDefaults.standard.object(forKey: DefaultsKey.dashboardLook) as? Int) }

    func title(_ ru: Bool) -> String {
        switch self {
        case .before: ru ? "Как было" : "As it was"
        case .aqua: ru ? "Аква" : "Aqua"
        case .latest: ru ? "Новый" : "New"
        }
    }

    /// The page it is drawn by; the new ones are one page.
    var page: String { self == .before ? "dashboard" : "looks" }
}

/// Where the page wants glass under it, in the page's points: the system draws
/// it, a page cannot see behind its window.
struct DashboardGlass: Equatable {
    struct Card: Equatable {
        var frame: CGRect
        /// The corners cut off: top left, top right, bottom right, bottom left.
        var cuts: [CGFloat]
    }

    var plate: CGRect
    var radius: CGFloat
    var cards: [Card]
    /// From the page's message; nil when it is not what the page sends.
    init?(_ body: [String: Any], within size: CGSize) {
        let room = CGRect(origin: .zero, size: size).insetBy(dx: -2, dy: -2)
        func numbers(_ raw: Any?, _ count: Int) -> (CGRect, [CGFloat])? {
            guard let raw = raw as? [NSNumber], raw.count == count else { return nil }
            let values = raw.map { CGFloat($0.doubleValue) }
            guard values.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
            let frame = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            return room.contains(frame) ? (frame, Array(values[4...])) : nil
        }
        guard let plate = numbers(body["plate"], 5), let raw = body["cards"] as? [Any], raw.count <= 12 else { return nil }
        let cards = raw.compactMap { numbers($0, 8) }
        guard cards.count == raw.count else { return nil }
        self.plate = plate.0
        radius = min(plate.1[0], min(plate.0.width, plate.0.height) / 2)
        self.cards = cards.map { frame, cuts in
            Card(frame: frame, cuts: cuts.map { min($0, min(frame.width, frame.height) / 2) })
        }
    }
}
