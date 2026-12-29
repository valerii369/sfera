// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import CoreGraphics
import Foundation

/// The dashboard: where it stands, which places it takes, and that its page
/// asks for nothing outside the app.
enum DashboardTests {
    static func run(_ suite: TestSuite) {
        // A notch: under the menu bar and the strip, over the Dock.
        let visible = CGRect(x: 0, y: 38, width: 1512, height: 870)
        let plain = DashboardRules.page(visible: visible, islandBottom: 38)
        suite.expect(plain == CGRect(x: 0, y: 78, width: 1512, height: 830), "the page starts under the strip and ends at the Dock")
        // The floating capsule reaches lower than the strip.
        let floats = DashboardRules.page(visible: visible, islandBottom: 90)
        suite.expect(floats.minY == 100 && floats.maxY == visible.maxY, "the page clears the floating island")
        // The Dock at the left.
        let side = DashboardRules.page(visible: CGRect(x: 80, y: 30, width: 1200, height: 770), islandBottom: 0)
        suite.expect(side.minX == 80 && side.maxX == 1280, "the page clears a Dock at the side")
        for page in [plain, floats, side] {
            let button = DashboardRules.close(page: page)
            suite.expect(button.y + 15 <= page.minY && button.y - 15 >= page.minY - DashboardRules.strip && button.x + 15 <= page.maxX,
                         "the close button stands in the strip, off the page")
        }
        suite.expect(DashboardRules.page(visible: CGRect(x: 0, y: 0, width: 100, height: 20), islandBottom: 0).height == 0, "no room is no height below zero")

        // The new looks start right under the menu bar: their frame is whole, a floating island stands inside it.
        for (bar, island) in [(CGFloat(38), CGFloat(38)), (30, 90), (0, 0)] {
            let tall = DashboardRules.tall(visible: CGRect(x: 80, y: bar, width: 1200, height: 800), islandBottom: island)
            suite.expect(tall.page == CGRect(x: 80, y: bar, width: 1200, height: 800), "the new page takes all but the menu bar and the Dock")
            suite.expect(tall.safe == max(0, island - bar), "its name stands under the island")
        }

        for (raw, place) in ["": "", "ig": "ig", " IG/2 ": "ig/2", "ig/all-0": "ig/all-0"] {
            suite.expect(DashboardRules.place(raw) == place, "«\(raw)» is a place")
        }
        for raw in ["ig/", "/2", "ig/2/3", "ig/x", "ig/all-", "../ig", "ig\n2", "ig');alert(1)//", "монтаж", "ig/12345"] {
            suite.expect(DashboardRules.place(raw) == nil, "«\(raw)» is no place")
        }

        suite.expect(DashboardRules.foot(dockHeight: 64) == 3 && DashboardRules.foot(dockHeight: 0) == 0 && DashboardRules.foot(dockHeight: 4) == 0,
                     "only a Dock at the bottom leaves room over itself")
        for (kept, look) in [(nil, .latest), (0, .before), (1, .aqua), (2, .latest), (3, .latest), (4, .latest), (-7, .latest)] as [(Int?, DashboardLook)] {
            suite.expect(DashboardLook(kept: kept) == look, "a kept look \(kept ?? -1) is \(look)")
        }
        suite.expect(DashboardRules.quiet(running: true, bridge: true) == "idle", "Jarvis is there: the line rests")
        for (running, bridge) in [(false, true), (true, false), (false, false)] {
            suite.expect(DashboardRules.quiet(running: running, bridge: bridge) == "off", "Jarvis is not there: no line")
        }
        for (calm, denser, card, see) in [(false, false, "melt", "more"), (true, false, "calm", "more"), (false, true, "melt", "mid"), (true, true, "calm", "mid")] {
            suite.expect(DashboardRules.glass(calm: calm, denser: denser) == (card, see), "the page is told the glass by its own names")
        }
        for t in stride(from: 0.0, to: 20, by: 0.05) where !(0...1).contains(DashboardRules.sampleLevel(at: t)) {
            suite.expect(false, "a made-up speech is as loud as a real one, at \(t)")
        }

        // The glass the page asks for: taken only when it is whole and on the page.
        let size = CGSize(width: 1512, height: 830)
        func glass(_ plate: Any?, _ cards: Any?) -> DashboardGlass? {
            DashboardGlass(["plate": plate as Any, "cards": cards as Any], within: size)
        }
        let plate = [9.0, 9, 1494, 812, 30], card = [28.0, 94, 340, 236, 0, 18, 0, 18]
        let good = glass(plate, [card])
        suite.expect(good?.radius == 30 && good?.plate == CGRect(x: 9, y: 9, width: 1494, height: 812), "the plate is where the page says")
        suite.expect(good?.cards == [.init(frame: CGRect(x: 28, y: 94, width: 340, height: 236), cuts: [0, 18, 0, 18])], "a card keeps its place and its cut corners")
        suite.expect(glass(plate, [Any]())?.cards.isEmpty == true, "between two places there are no cards")
        suite.expect(glass(plate, [[0.0, 0, 20, 10, 90, 0, 0, 0]])?.cards.first?.cuts.first == 5, "a cut is never deeper than half a card")
        for (raw, cards) in [(nil, [card]), (plate, nil), ([1.0, 2], [card]), (plate, [[1.0, 2, 3]]), (plate, [[0.0, 0, 9000, 10, 0, 0, 0, 0]]),
                             (plate, [[-50.0, 0, 90, 10, 0, 0, 0, 0]]), (plate, [[Double.nan, 0, 90, 10, 0, 0, 0, 0]]),
                             (plate, Array(repeating: card, count: 13))] as [([Double]?, [[Double]]?)] {
            suite.expect(glass(raw, cards) == nil, "a broken message draws no glass")
        }

        suite.expect(DashboardLook.allCases.map(\.rawValue) == [4, 1, 0], "three looks, kept by number, the main one first")
        suite.expect(DashboardLook(rawValue: 2) == nil && DashboardLook(rawValue: 3) == nil, "a dropped look is no look: the default takes its place")
        for name in Set(DashboardLook.allCases.map(\.page)).sorted() { check(name, suite) }
    }

    private static func check(_ name: String, _ suite: TestSuite) {
        guard let page = FileManager.default.contents(atPath: "Resources/Dashboard/\(name).html").map({ String(decoding: $0, as: UTF8.self) }) else {
            return suite.expect(false, "the page «\(name)» is not there")
        }
        suite.expect(page.contains("default-src 'none'"), "the page is shut off from the network")
        suite.expect(page.range(of: #"(src|href)="?https?:|url\(\s*['"]?https?:|@import"#, options: .regularExpression) == nil, "the page names nothing outside")
        // The new page's second font is a part of macOS.
        if name == "looks" { suite.expect(page.contains("local(\"PT Mono\")") && page.contains("Menlo"), "PT Mono is asked for by name, with a font to stand in for it") }
        let second = name == "looks" ? [] : [("Sofia Sans Semi Condensed", "SofiaSansSemiCondensed")]
        for (family, file) in [("Tektur", "Tektur")] + second {
            let fonts = "Resources/Dashboard/fonts/"
            suite.expect(page.contains("\"\(family)\"") && FileManager.default.fileExists(atPath: fonts + file + ".ttf"), "\(family) is asked for and is here")
            suite.expect(FileManager.default.fileExists(atPath: fonts + file + "-OFL.txt"), "\(family) comes with its licence")
        }
        // Between the layers the view is enlarged: measured on screen, a column
        // seemed taller than it is and its last card was cut.
        suite.expect(page.contains("low=c.offsetHeight"), "a column is measured without the layer's zoom")
        suite.expect(page.contains("пример данных"), "made-up figures say that they are")
    }
}
