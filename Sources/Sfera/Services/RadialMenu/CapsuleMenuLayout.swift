// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import CoreGraphics

/// The action capsule's measures and where its cells sit: one row, left to
/// right, around the middle. In a submenu the first cell leads back.
enum CapsuleMenuLayout {
    static let chip: CGFloat = 46
    static let gap: CGFloat = 8
    static let inset: CGFloat = 10
    static let height: CGFloat = 66
    /// The name of the pointed action, above the capsule.
    static let nameGap: CGFloat = 10
    static let nameHeight: CGFloat = 28
    /// Room for the shadow and the name around the capsule.
    static let margin: CGFloat = 56
    /// How far above or below the capsule the pointer still picks an action:
    /// a hand moving sideways rarely keeps to a line.
    static let reach: CGFloat = 26
    /// The pointer must travel this far before it picks anything, so a capsule
    /// opened under it does not start with an action already chosen.
    static let wakeDistance: CGFloat = 8

    enum Cell: Equatable {
        case back
        case item(Int)
    }

    static func width(cells: Int) -> CGFloat {
        let count = CGFloat(max(cells, 1))
        return inset * 2 + chip * count + gap * (count - 1)
    }

    static func windowSize(cells: Int) -> CGSize {
        CGSize(width: width(cells: cells) + margin * 2, height: height + margin * 2)
    }

    /// A cell's middle, from the middle of the capsule.
    static func offset(cell: Int, of cells: Int) -> CGFloat {
        (CGFloat(cell) - CGFloat(cells - 1) / 2) * (chip + gap)
    }

    /// The cell under a point given from the capsule's middle. The gaps belong
    /// to the nearest cell.
    static func cell(dx: CGFloat, dy: CGFloat, items: Int, back: Bool, reach: CGFloat = reach) -> Cell? {
        let cells = items + (back ? 1 : 0)
        guard cells > 0, abs(dx) <= width(cells: cells) / 2, abs(dy) <= height / 2 + reach else { return nil }
        let index = min(max(Int(((dx + width(cells: cells) / 2 - inset + gap / 2) / (chip + gap)).rounded(.down)), 0), cells - 1)
        if back { return index == 0 ? .back : .item(index - 1) }
        return .item(index)
    }

    /// The middle nearest to the wanted one that keeps the capsule on screen.
    static func center(_ wanted: CGPoint, cells: Int, in frame: CGRect) -> CGPoint {
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            low > high ? (low + high) / 2 : min(max(value, low), high)
        }
        let half = width(cells: cells) / 2 + 8
        let above = height / 2 + nameGap + nameHeight + 4
        return CGPoint(x: clamp(wanted.x, frame.minX + half, frame.maxX - half),
                       y: clamp(wanted.y, frame.minY + height / 2 + 8, frame.maxY - above))
    }
}
