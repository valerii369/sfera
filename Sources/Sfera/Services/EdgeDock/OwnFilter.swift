// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import AppKit
import SwiftUI

/// The spheres to look at, in the same small menu as every other choice here:
/// all, one, or some. A press on one while all show leaves only it; the next
/// ones join it, so the menu stays up until one presses beside it.
final class OwnFilter: NSObject {
    fileprivate weak var view: NSView?

    func popUp(ru: Bool) {
        guard let view else { return }
        let store = OwnMandalaStore.shared, menu = NSMenu()
        menu.autoenablesItems = false
        menu.appearance = NSAppearance(named: .darkAqua)
        let names = [ru ? "Все сферы" : "All spheres"] + store.mandala.spheres.map(\.name)
        let width = OwnFilterRow.width(names)
        func add(_ name: String, on: @escaping () -> Bool, press: @escaping () -> Void) {
            let entry = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            entry.view = OwnFilterRow(name: name, width: width, on: on) { [weak menu] in
                press()
                menu?.items.forEach { $0.view?.needsDisplay = true }
            }
            menu.addItem(entry)
        }
        add(names[0], on: { store.only == nil }) { [weak menu] in store.look(at: nil); menu?.cancelTracking() }
        menu.addItem(.separator())
        for sphere in store.mandala.spheres {
            add(sphere.name, on: { store.only?.contains(sphere.id) == true }) { store.look(at: sphere.id) }
        }
        menu.popUp(positioning: nil, at: .zero, in: view)
    }
}

/// Where the menu hangs from.
struct OwnFilterAnchor: NSViewRepresentable {
    let menu: OwnFilter
    func makeNSView(context: Context) -> NSView { let view = NSView(); menu.view = view; return view }
    func updateNSView(_ view: NSView, context: Context) { menu.view = view }
}

/// One line of it, drawn as the menu's own are: those close it at a press.
final class OwnFilterRow: NSView {
    private static let left: CGFloat = 30, high: CGFloat = 24
    private static var font: NSFont { .menuFont(ofSize: 0) }
    static func width(_ names: [String]) -> CGFloat {
        min(320, ceil(names.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0) + left + 20)
    }

    private let name: String, on: () -> Bool, press: () -> Void
    private var over = false { didSet { needsDisplay = true } }

    init(name: String, width: CGFloat, on: @escaping () -> Bool, press: @escaping () -> Void) {
        self.name = name
        self.on = on
        self.press = press
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.high))
        autoresizingMask = .width
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(name)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { over = true }
    override func mouseExited(with event: NSEvent) { over = false }
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
    override func accessibilityPerformPress() -> Bool { press(); return true }
    override func accessibilityValue() -> Any? { on() ? 1 : 0 }

    override func draw(_ dirty: NSRect) {
        if over {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 0), xRadius: 8, yRadius: 8).fill()
        }
        let ink: NSColor = over ? .white : .labelColor
        if on(), let mark = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold).applying(.init(paletteColors: [ink]))) {
            mark.draw(in: NSRect(x: 17 - mark.size.width / 2, y: (bounds.height - mark.size.height) / 2, width: mark.size.width, height: mark.size.height))
        }
        let line = NSMutableParagraphStyle()
        line.lineBreakMode = .byTruncatingTail
        let text = NSAttributedString(string: name, attributes: [.font: Self.font, .foregroundColor: ink, .paragraphStyle: line]), high = ceil(text.size().height)
        text.draw(in: NSRect(x: Self.left, y: (bounds.height - high) / 2, width: bounds.width - Self.left - 12, height: high))
    }
}
