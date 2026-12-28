// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import Foundation
import CoreGraphics

enum NotchModule: String, CaseIterable, Identifiable {
    case controls, music, clipboard, captures, files, calendar, notifications, timer, downloads, jarvis
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .controls: return "slider.horizontal.3"
        case .music: return "music.note"
        case .timer: return "timer"
        case .downloads: return "arrow.down.circle"
        case .notifications: return "bell"
        case .calendar: return "calendar"
        case .clipboard: return "doc.on.clipboard"
        case .captures: return "camera.viewfinder"
        case .files: return "tray.full"
        case .jarvis: return "waveform"
        }
    }

    /// Stable across ordering and languages; every destination has a direct key.
    var shortcutKey: String {
        switch self {
        case .controls: return "c"
        case .music: return "m"
        case .clipboard: return "b"
        case .captures: return "s"
        case .files: return "f"
        case .calendar: return "a"
        case .notifications: return "n"
        case .timer: return "r"
        case .downloads: return "d"
        case .jarvis: return "j"
        }
    }

    func isAvailable(in defaults: UserDefaults = .standard) -> Bool {
        switch self {
        case .controls, .music: return true
        case .timer: return AppFeature.notchTimer.isAvailable(in: defaults)
        case .downloads: return AppFeature.notchDownloads.isAvailable(in: defaults)
        case .notifications: return AppFeature.notchNotifications.isAvailable(in: defaults)
        case .calendar: return AppFeature.notchCalendar.isAvailable(in: defaults)
        case .clipboard: return AppFeature.clipboardHistory.isAvailable(in: defaults)
        case .captures:
            return AppFeature.screenshot.isAvailable(in: defaults)
                || AppFeature.screenRecorder.isAvailable(in: defaults)
                || AppFeature.screenOCR.isAvailable(in: defaults)
        case .files: return AppFeature.shelf.isAvailable(in: defaults)
        // Read here rather than through JarvisIsland, which the test build leaves out.
        case .jarvis:
            return (defaults.object(forKey: DefaultsKey.jarvisBridgeEnabled) as? Bool ?? true)
                && (defaults.object(forKey: DefaultsKey.jarvisIslandInput) as? Bool ?? true)
        }
    }
}

enum NotchReopeningDestination: String, CaseIterable {
    case appPanel, explore
}

/// ⌘1 to ⌘9 on the island's clipboard page paste the entry at that place in
/// the visible list, as in the quick panel.
struct NotchClipboardPastePress: Equatable {
    let serial: Int
    let index: Int

    /// The digit row by physical key, so every layout keeps the shortcut,
    /// and the numeric keypad's digits.
    static func index(keyCode: UInt16, commandOnly: Bool) -> Int? {
        guard commandOnly else { return nil }
        let digitKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
        let keypadKeys: [UInt16] = [83, 84, 85, 86, 87, 88, 89, 91, 92]
        return digitKeys.firstIndex(of: keyCode) ?? keypadKeys.firstIndex(of: keyCode)
    }
}

enum NotchDisplay: String, CaseIterable {
    /// `pointer` moves the closed island to the display the pointer is on.
    /// `all` does too, and every other display shows the closed island.
    case automatic, builtIn, main, pointer, all
}

/// How the island meets the top of a display without a camera housing: a
/// capsule floating in the menu bar, as on the phone, or a cutout hanging
/// from the top edge. A physical camera always keeps the cutout it covers.
enum NotchSilhouette: String, CaseIterable {
    case capsule, notch

    static func current(in defaults: UserDefaults = .standard) -> NotchSilhouette {
        NotchSilhouette(rawValue: defaults.string(forKey: DefaultsKey.notchSilhouette) ?? "") ?? .capsule
    }
}

enum NotchSize: String, CaseIterable {
    case compact, spacious, custom

    static let widthRange = 360.0...600.0
    static let heightRange = 260.0...640.0
    static let defaultWidth = 440.0
    static let defaultHeight = 480.0

    static func clamped(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
}

/// A correction to the camera housing macOS reports. The report is rounded
/// to points while the cutout follows the panel's own pixels, so on some Macs
/// and resolutions an edge of the real notch can show past the island.
struct NotchCameraFit: Equatable {
    static let widthRange = -10.0...10.0
    static let heightRange = -6.0...6.0
    static let zero = NotchCameraFit(width: 0, height: 0)

    let width: CGFloat
    let height: CGFloat

    /// Whole points keep the island centred on the camera's pixels, and half
    /// points are whole pixels on the notched panels; a value written by hand
    /// is brought back to those steps.
    init(width: Double, height: Double) {
        self.width = NotchSize.clamped(width, to: Self.widthRange, fallback: 0).rounded()
        self.height = (NotchSize.clamped(height, to: Self.heightRange, fallback: 0) * 2).rounded() / 2
    }

    static func current(in defaults: UserDefaults = .standard) -> NotchCameraFit {
        NotchCameraFit(width: defaults.double(forKey: DefaultsKey.notchCameraFitWidth),
                       height: defaults.double(forKey: DefaultsKey.notchCameraFitHeight))
    }
}

/// A capsule sized and placed by hand. By itself it takes the height of the
/// menu bar around it; a fit makes it wider or narrower at rest, taller or
/// shorter from its top edge, and lowers it from the top of the display.
/// Width and height reach as far each way, so an untouched slider rests in
/// the middle, as the camera fit's do.
struct NotchCapsuleFit: Equatable {
    static let widthRange = -40.0...40.0
    static let heightRange = -4.0...4.0
    static let dropRange = 0.0...20.0
    static let zero = NotchCapsuleFit(width: 0, height: 0, drop: 0)

    let width: CGFloat
    let height: CGFloat
    let drop: CGFloat

    /// Whole points keep the capsule's edges on pixels, and even widths keep
    /// it centred; a value written by hand is brought back to those steps.
    init(width: Double, height: Double, drop: Double) {
        self.width = (NotchSize.clamped(width, to: Self.widthRange, fallback: 0) / 2).rounded() * 2
        self.height = NotchSize.clamped(height, to: Self.heightRange, fallback: 0).rounded()
        self.drop = NotchSize.clamped(drop, to: Self.dropRange, fallback: 0).rounded()
    }

    static func current(in defaults: UserDefaults = .standard) -> NotchCapsuleFit {
        NotchCapsuleFit(width: defaults.double(forKey: DefaultsKey.notchCapsuleFitWidth),
                        height: defaults.double(forKey: DefaultsKey.notchCapsuleFitHeight),
                        drop: defaults.double(forKey: DefaultsKey.notchCapsuleFitDrop))
    }
}

/// Pro XDR (experimental): the island as a pill floating below a black menu
/// bar, like Dynamic Island on iPhone. Nil while the mode is off.
struct NotchProXDRFit: Equatable {
    static let widthRange = -160.0...120.0
    static let heightRange = -6.0...10.0
    static let dropRange = 0.0...24.0
    /// Space between the black bar and the pill at the standard size.
    static let standardGap: CGFloat = 5
    /// The standard size, chosen by eye on the built-in display.
    static let standardWidth = -100.0
    static let standardHeight = -3.0
    static let standardDrop = 0.0

    let width: CGFloat
    let height: CGFloat
    let drop: CGFloat

    init(width: Double, height: Double, drop: Double) {
        self.width = (NotchSize.clamped(width, to: Self.widthRange, fallback: 0) / 2).rounded() * 2
        self.height = NotchSize.clamped(height, to: Self.heightRange, fallback: 0).rounded()
        self.drop = NotchSize.clamped(drop, to: Self.dropRange, fallback: 0).rounded()
    }

    /// The pill's faint rim, 0…1 of its full strength; full unless set.
    /// The earlier on/off switch, when off, still reads as none.
    static func rimStrength(in defaults: UserDefaults = .standard) -> CGFloat {
        if let value = (defaults.object(forKey: DefaultsKey.notchProXDRRimStrength) as? NSNumber)?.doubleValue {
            return CGFloat(min(max(value, 0), 100) / 100)
        }
        if (defaults.object(forKey: DefaultsKey.notchProXDRRim) as? NSNumber)?.boolValue == false { return 0 }
        return 1
    }

    static func current(in defaults: UserDefaults = .standard) -> NotchProXDRFit? {
        guard defaults.bool(forKey: DefaultsKey.notchProXDR) else { return nil }
        func value(_ key: String, _ standard: Double) -> Double {
            (defaults.object(forKey: key) as? NSNumber)?.doubleValue ?? standard
        }
        return NotchProXDRFit(width: value(DefaultsKey.notchProXDRWidth, standardWidth),
                              height: value(DefaultsKey.notchProXDRHeight, standardHeight),
                              drop: value(DefaultsKey.notchProXDRDrop, standardDrop))
    }
}

/// How an open page uses the island's top row. The island names no page:
/// the row holds the page's own controls, beside a physical camera when
/// they fit there, as a phone's island wraps its camera.
enum NotchPageTop: Equatable {
    /// Its controls on either side of the camera, or its first row.
    case row
    /// Nothing of its own for the row: beside a camera the row holds only
    /// the island's own buttons, and elsewhere the page starts at the top
    /// unless the row has to lead to the sections.
    case none
    /// The page starts at the top of the row and lays out its leading side
    /// itself, as the player's cover does beside the camera. Only the
    /// trailing side shows controls the page hands the row, and then the way
    /// to the sections when nothing floating offers it.
    case wrapsCamera
}

extension NotchModule {
    var pageTop: NotchPageTop {
        switch self {
        case .music: return .wrapsCamera
        default: return .row
        }
    }
}

/// The open island's top row as a page lays out its controls in it.
struct NotchBand: Equatable {
    /// Room every control keeps from the camera.
    static let cameraClearance: CGFloat = 8
    /// The island's way to its sections: a 28-point button and the row's
    /// spacing after it.
    static let sectionsButtonRoom: CGFloat = 28 + 6
    /// The pin and settings that end every row.
    static let islandMarksRoom: CGFloat = 28 + 2 + 28 + 6

    /// The row wraps a physical camera, half of it on either side.
    var besideCamera = false
    var height: CGFloat = NotchLayout.headerHeight
    /// Each side's width beside the camera, past the clearance; without a
    /// camera, the whole row.
    var side: CGFloat = 0
    /// The island's way to its sections leads the row, before the page's
    /// own controls.
    var sectionsButton = false
    /// On a page that lays out its leading side itself, as the player does
    /// across from its cover, the row ends with it after the page's own
    /// controls where they fit together.
    var trailingSectionsButton = false
    /// Where the row does not hold it, such a page shows it itself.
    var pageSectionsButton = false
    /// Such a page with no camera to wrap has no row: it shows the island's
    /// pin and settings in its own corner.
    var pageIslandMarks = false

    init() {}

    init(geometry: NotchGeometry, contentWidth: CGFloat) {
        besideCamera = geometry.headerCameraGap > 0
        height = geometry.headerRowHeight
        side = besideCamera
            ? max(0, (contentWidth - geometry.headerCameraGap) / 2 - Self.cameraClearance) : max(0, contentWidth)
        sectionsButton = geometry.rowShowsSectionsButton
        trailingSectionsButton = geometry.sectionsButtonEndsRow && besideCamera && side >= geometry.trailingSectionsRoom
        pageSectionsButton = geometry.sectionsButtonEndsRow && !trailingSectionsButton
        pageIslandMarks = geometry.showsIslandMarks && !besideCamera && geometry.pageTop == .wrapsCamera
    }

    /// What the leading side leaves the page's own controls.
    var leadingRoom: CGFloat { max(0, side - (sectionsButton ? Self.sectionsButtonRoom : 0)) }
}

/// Shared measurements keep the window's content budget and its SwiftUI
/// layout in agreement, including small screens and custom sizes.
enum NotchLayout {
    static let shoulder: CGFloat = 14
    static let horizontalInset: CGFloat = 28
    static let headerHeight: CGFloat = 36
    static let navigationHeight: CGFloat = 36
    static let spacing: CGFloat = 12
    static let bottomInset: CGFloat = 16
    static var chromeHeight: CGFloat { headerHeight + spacing + bottomInset }
    /// The island stays a wide strip: pages scroll within the preset's budget.
    static let compactContentHeight: CGFloat = 180
    static let spaciousContentHeight: CGFloat = 264
    /// Surfaces that are vertical by nature (the embedded app panel, a metric
    /// detail, a hosted utility) still get a readable page inside a preset.
    static let pageContentHeight: CGFloat = 320
    static let rowSpacing: CGFloat = 10
    /// A level in the island's top row at its narrowest: its glyph and a
    /// slider still long enough to set it.
    static let bandLevelMinimumWidth: CGFloat = 76
    static let bandLevelSpacing: CGFloat = 12
    /// The row below a camera's for the levels its sides have no room for.
    static let levelRowHeight: CGFloat = 28
    static let shortcutHeight: CGFloat = 78
    static let shortcutWidth: CGFloat = 76
    static let shortcutSpacing: CGFloat = 8
    /// Tiles that would just miss the island's width close their gaps, down
    /// to none, before their rail scrolls: each tile's own margin keeps them
    /// apart, and the narrowest island holds four across.
    static let shortcutLeastSpacing: CGFloat = 0
    /// Three rows fit the gallery's page; two still fill a compact strip.
    static let sectionTileHeight: CGFloat = 86
    static let sectionTileWidth: CGFloat = 92
    static let sectionSpacing: CGFloat = 8
    /// The gallery's row indicator beside the tiles, with its gap.
    static let sectionIndicatorWidth: CGFloat = 12
    /// The search field the clipboard page shows once it is wanted.
    static let clipboardSearchHeight: CGFloat = 36
    static let clipboardCardHeight: CGFloat = 104
    /// One or two lines of the entry, until the pointer rests on it.
    static let clipboardCompactCardHeight: CGFloat = 52
    static let clipboardCardSpacing: CGFloat = 8
    static let emptyHeight: CGFloat = 140
    /// The player as a phone's island lays it out: a small cover, the song
    /// beside it, the timeline and one row of buttons across the island,
    /// which is no wider than that: about 380 points between its sides.
    static let musicContentWidth: CGFloat = 344
    /// Beside a camera each side keeps the cover, or the lyrics and queue
    /// toggles, clear of it.
    static let musicBandSide: CGFloat = 70
    /// What a page's row keeps beside a camera; every page is wide enough for it.
    static let rowBandSide: CGFloat = 100
    static let musicArtworkSize: CGFloat = 56
    /// The song's title and artist, a line each.
    static let musicTitleHeight: CGFloat = 38
    /// The glass build's larger times need a taller row.
    static var musicTimelineHeight: CGFloat { PanelSurface.usesOwnWindow ? 18 : 14 }
    static let musicTransportHeight: CGFloat = 44
    /// From the cover to the timeline, or to the buttons with nothing playing.
    static let musicHeadSpacing: CGFloat = 14
    /// Below a camera the title clears it by this much.
    static let musicCameraClearance: CGFloat = 6
    /// Below the buttons, as much room as the timeline keeps above them.
    static let musicBottomRoom: CGFloat = 8
    /// Lyrics or the queue shorter than this give the player's place to the list.
    static let musicMinimumExtraHeight: CGFloat = 88
    /// The ruler and its clock read at the player's width.
    static let timerContentWidth: CGFloat = 344
    static let timerRowSpacing: CGFloat = 8
    /// The Pomodoro's breaks and sessions as one line of readouts under the ruler.
    /// The glass build's readouts are larger, so their row is 8 pt taller.
    static var timerSettingsRowHeight: CGFloat { PanelSurface.usesOwnWindow ? 36 : 28 }
    static let timerRulerHeight: CGFloat = 82
    static let timerMinimumRulerHeight: CGFloat = 56
    /// Start sits in the island's top row with the modes.
    static var timerStartHeight: CGFloat { PanelSurface.usesOwnWindow ? 32 : 28 }
    /// The month grid a short island opens over its week strip: the weekday
    /// line and six rows sharing what is left. Its title and arrows are in
    /// the island's top row.
    static let calendarMonthWeekdayHeight: CGFloat = 14
    static var calendarMonthMinimumHeight: CGFloat { calendarMonthWeekdayHeight + 6 * 15 }
    static func calendarMonthRowHeight(height: CGFloat) -> CGFloat {
        min(30, max(15, ((height - calendarMonthWeekdayHeight) / 6).rounded(.down)))
    }

    /// Breathing room every compact strip keeps from its silhouette.
    static let compactEdgeGap: CGFloat = 5
    /// The compact player's equalizer, spaced by its own bar width.
    static let compactMusicBarCount = 7
    static let compactMusicBarWidth: CGFloat = 1.8
    static var compactMusicBarsWidth: CGFloat {
        compactMusicBarWidth * (CGFloat(compactMusicBarCount) + CGFloat(compactMusicBarCount - 1) * 0.85)
    }
    /// Corners of a surface of this height. A strip as tall as the camera
    /// keeps the cutout's own corners, so the closed island and the last
    /// frames of a collapse sit inside the notch instead of outlining a
    /// rounder one; the open island reaches the full radius and shoulder.
    /// The glass build rounds the open island more (36 instead of 28).
    static func surfaceRadius(height: CGFloat) -> CGFloat {
        PanelSurface.usesOwnWindow ? min(36, height * 0.40) : min(28, height * 0.34)
    }
    static func shoulder(height: CGFloat) -> CGFloat { min(shoulder, height * 0.19) }
    /// The optional outline's stroke. Only its inner half, inside the island, shows.
    static let outlineWidth: CGFloat = 2

    // MARK: Capsule
    // Without a camera the island can float in the menu bar as a capsule.
    // Open, it keeps the hanging island's sizes, so its window, hover, pages
    // and floating controls stay where they are. Closed, its strips run from
    // end to end, as NotchCapsuleLayout measures them.

    /// The menu bar a capsule leaves above and below itself on a standard bar.
    static let capsuleMargin: CGFloat = 2

    /// A shorter bar leaves less, so the capsule is 20 points tall on a
    /// standard bar and on a display whose bar is hidden.
    static func capsuleGap(barHeight: CGFloat) -> CGFloat {
        guard barHeight.isFinite else { return 0 }
        return min(capsuleMargin, max(0, ((barHeight - 20) / 2).rounded(.down)))
    }

    /// A closed capsule is round at its ends; an open one keeps the island's corners.
    /// Strips up to 64 points tall (Pro XDR's tall player too) get true half
    /// circles; taller surfaces ease back to the island's 28-point corners by
    /// 96 points, so a growing shape never jumps.
    static func capsuleRadius(height: CGFloat) -> CGFloat {
        let h = max(0, height)
        if h <= 64 { return h / 2 }
        if h >= 96 { return 28 }
        return 32 - (h - 64) / 32 * 4
    }

    /// The bare capsule at rest is shorter than the gap between an
    /// activity's wings, closer to the phone's proportions.
    static let capsuleRestingAspect: CGFloat = 5

    /// The capsule of a surface `rect` in size: `gap` inside its top and
    /// bottom, and as wide as the hanging island's body between its
    /// shoulders, which content and floating controls are laid out around.
    static func capsuleBody(in rect: CGRect, gap: CGFloat) -> CGRect {
        let width = max(0, rect.width), height = max(0, rect.height)
        let side = min(shoulder(height: height), width / 2)
        let inset = min(max(0, gap), height / 2)
        return CGRect(x: rect.minX + side, y: rect.minY + inset,
                      width: width - side * 2, height: height - inset * 2)
    }

    /// The surface a capsule was drawn for, from the bounds it was drawn in,
    /// so a resize starts from the size on screen.
    static func capsuleSurface(ofBody body: CGRect, gap: CGFloat) -> CGSize {
        let height = body.height > 0 ? body.maxY + max(0, gap) : body.minY * 2
        return CGSize(width: body.width + shoulder(height: height) * 2, height: max(0, height))
    }

    /// The capsule outline. Every size, down to a line, has the same elements,
    /// so any two frames of a resize blend, and circular corners make a
    /// strip's ends true half circles that its content can be measured from.
    static func capsulePath(in rect: CGRect, gap: CGFloat) -> CGPath {
        let body = capsuleBody(in: rect, gap: gap)
        let corner = min(capsuleRadius(height: body.height), body.width / 2)
        let handle = corner * (1 - 0.55228475)
        let (left, right, top, bottom) = (body.minX, body.maxX, body.minY, body.maxY)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left + corner, y: top))
        path.addLine(to: CGPoint(x: right - corner, y: top))
        path.addCurve(to: CGPoint(x: right, y: top + corner), control1: CGPoint(x: right - handle, y: top),
                      control2: CGPoint(x: right, y: top + handle))
        path.addLine(to: CGPoint(x: right, y: bottom - corner))
        path.addCurve(to: CGPoint(x: right - corner, y: bottom), control1: CGPoint(x: right, y: bottom - handle),
                      control2: CGPoint(x: right - handle, y: bottom))
        path.addLine(to: CGPoint(x: left + corner, y: bottom))
        path.addCurve(to: CGPoint(x: left, y: bottom - corner), control1: CGPoint(x: left + handle, y: bottom),
                      control2: CGPoint(x: left, y: bottom - handle))
        path.addLine(to: CGPoint(x: left, y: top + corner))
        path.addCurve(to: CGPoint(x: left + corner, y: top), control1: CGPoint(x: left, y: top + handle),
                      control2: CGPoint(x: left + handle, y: top))
        path.closeSubpath()
        return path
    }

    static func preferredWidth(_ layout: NotchSize, custom: CGFloat) -> CGFloat {
        switch layout {
        case .compact: return 480
        case .spacious: return 560
        case .custom: return custom
        }
    }

    // MARK: Rails
    // Items fill the rows a height allows and continue sideways. Every page
    // and the geometry that sizes it share these three functions, so the
    // window never reserves a row the page cannot draw.

    static func railCapacity(width: CGFloat, itemWidth: CGFloat, spacing: CGFloat) -> Int {
        guard width.isFinite, itemWidth > 0 else { return 1 }
        return max(1, Int(((width + spacing) / (itemWidth + spacing)).rounded(.down)))
    }

    static func railRows(count: Int, perRow: Int, rowHeight: CGFloat, spacing: CGFloat, height: CGFloat) -> Int {
        let capacity = max(1, perRow)
        let needed = max(1, (max(0, count) + capacity - 1) / capacity)
        guard rowHeight > 0 else { return 1 }
        guard height.isFinite else { return height > 0 ? needed : 1 }
        let fitting = max(1, Int(((height + spacing) / (rowHeight + spacing)).rounded(.down)))
        return min(needed, fitting)
    }

    static func railHeight(rows: Int, rowHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        CGFloat(max(1, rows)) * rowHeight + CGFloat(max(0, rows - 1)) * spacing
    }

    /// The columns a rail spreads its items over. A rail whose columns all
    /// fit lays the items out in reading order, this many per row, and
    /// centers a short last row; one that scrolls fills its columns instead.
    static func railColumns(count: Int, rows: Int) -> Int {
        (max(0, count) + max(1, rows) - 1) / max(1, rows)
    }

    static func railFits(columns: Int, itemWidth: CGFloat, spacing: CGFloat, width: CGFloat) -> Bool {
        CGFloat(columns) * itemWidth + CGFloat(max(0, columns - 1)) * spacing <= width
    }

    /// The room between the columns of a rail that fits: its own spacing,
    /// or what is left where that would just miss the width, down to
    /// `least`, so the rail closes its gaps before it scrolls. Nil once
    /// the columns would not fit even then.
    static func railGap(columns: Int, itemWidth: CGFloat, spacing: CGFloat, least: CGFloat, width: CGFloat) -> CGFloat? {
        if railFits(columns: columns, itemWidth: itemWidth, spacing: spacing, width: width) { return spacing }
        guard columns > 1, railFits(columns: columns, itemWidth: itemWidth, spacing: least, width: width) else { return nil }
        return (width - CGFloat(columns) * itemWidth) / CGFloat(columns - 1)
    }

    /// Every page is as wide as the player, so the island keeps one shape
    /// from page to page; a bar with more buttons widens them all together.
    static let pageContentWidth = musicContentWidth

    /// How many of the home page's levels the island's top row holds, each
    /// at least at its narrowest after the sections button. A full row
    /// holds them all. Beside a camera they sit one on each side only
    /// while they split evenly; three would leave one side with two and
    /// nothing under the other, so they share a row below the camera's,
    /// as they do where the button leaves the first one too little.
    static func bandLevelCount(_ levels: Int, band: NotchBand) -> Int {
        let count = max(0, levels)
        guard band.besideCamera else {
            // The trailing end keeps the row's spacing before the island's marks.
            let held = CGFloat(count) * bandLevelMinimumWidth + CGFloat(max(0, count - 1)) * bandLevelSpacing
            return held + bandLevelSpacing <= band.leadingRoom ? count : 0
        }
        return count <= 2 && band.leadingRoom >= bandLevelMinimumWidth ? count : 0
    }

    /// A level reading at the trailing end of the home page's full row,
    /// where the levels make room for it.
    static let homeReadingWidth: CGFloat = 220
    static let homeReadingMinimumWidth: CGFloat = 160
    /// The narrowest side a level reading names its percentage in: the
    /// least a page's row keeps beside a camera. Across from the player's
    /// cover a side has less, and the reading keeps its glyph and a meter.
    static let levelReadingDetailWidth: CGFloat = 92

    /// How wide that reading is while every level keeps its narrowest; nil
    /// when the row is too narrow for both, and the reading covers the
    /// levels' side instead.
    static func homeReadingWidth(levels: Int, side: CGFloat) -> CGFloat? {
        let count = max(0, levels)
        let held = count > 0 ? CGFloat(count) * bandLevelMinimumWidth + CGFloat(count - 1) * bandLevelSpacing : 0
        let width = min(homeReadingWidth, side - bandLevelSpacing - held)
        return width >= homeReadingMinimumWidth ? width : nil
    }

    /// The home page: the levels a camera's row has no room for, the
    /// player's card and a rail of shortcuts. A tight budget shortens the
    /// card, then closes the rows of a rail that would scroll, before it
    /// drops a row.
    static func controls(levelRow: Bool = false, shortcutCount: Int,
                         width: CGFloat, height: CGFloat) -> NotchControlsLayout {
        let levels = levelRow ? levelRowHeight : 0
        guard shortcutCount > 0 else { return NotchControlsLayout(levelRow: levels, shortcutRows: 0) }
        let budget = height - (levels > 0 ? levels + rowSpacing : 0)
        return NotchControlsLayout(levelRow: levels, shortcutRows: railRows(
            count: shortcutCount, perRow: railCapacity(width: width, itemWidth: shortcutWidth, spacing: shortcutSpacing),
            rowHeight: shortcutHeight, spacing: shortcutSpacing, height: budget))
    }

    /// The modes and Start are in the island's top row, so setup is the
    /// ruler's row, the same for every mode: the timer and the Pomodoro's
    /// focus on the ruler, the stopwatch's clock alone in it. The Pomodoro
    /// adds a line of readouts and lets the ruler give up height before
    /// anything is cut. A session's button and clock take the ruler row's
    /// height, so starting one never grows the island.
    /// A running breathing practice: its large ring with the clock inside.
    static let timerBreathHeight: CGFloat = 190

    static func timer(mode: NotchTimerMode, hasSession: Bool, height: CGFloat, breath: Bool = false) -> CGFloat {
        if hasSession { return breath ? timerBreathHeight : timerRulerHeight }
        return timerRulerHeight(mode: mode, height: height) + timerBottomRowHeight(mode: mode)
    }

    /// The row under the ruler, with its spacing: the Pomodoro's readouts.
    static func timerBottomRowHeight(mode: NotchTimerMode) -> CGFloat {
        mode == .pomodoro || mode.breathKind != nil ? timerRowSpacing + timerSettingsRowHeight : 0
    }

    static func timerRulerHeight(mode: NotchTimerMode = .timer, height: CGFloat) -> CGFloat {
        let below = timerBottomRowHeight(mode: mode)
        guard below > 0 else { return timerRulerHeight }
        return min(timerRulerHeight, max(timerMinimumRulerHeight, height - below))
    }

    /// The cover and the song, level with the cover's foot. Beside a camera
    /// row `band` high the song sits below the camera and the cover reaches
    /// up beside it.
    static func musicHeadHeight(band: CGFloat) -> CGFloat {
        max(musicArtworkSize, band > 0 ? band + musicCameraClearance + musicTitleHeight : 0)
    }
    /// The whole player, the same in every preset; with nothing playing it
    /// has no timeline.
    static func musicPlayerHeight(band: CGFloat, playing: Bool = true) -> CGFloat {
        musicHeadHeight(band: band) + musicHeadSpacing
            + (playing ? musicTimelineHeight + rowSpacing : 0) + musicTransportHeight + musicBottomRoom
    }

    /// How the music page divides its height between the player and an open
    /// extra, lyrics or the queue. The island grows to hold both, so the
    /// player keeps the height it had at rest, however far the island has
    /// grown; measuring it again from the growing page made it shrink by the
    /// gap and flicker. Where the island cannot grow enough, as at a custom
    /// size, the player yields to the extra below a legible height.
    static func musicSplit(height: CGFloat, extras: CGFloat, resting: CGFloat,
                           keepsPlayer: Bool, extraOpen: Bool = true) -> (player: CGFloat, extra: CGFloat, showsPlayer: Bool) {
        let page = max(0, height)
        guard extraOpen else { return (page, 0, true) }
        // The player keeps its own height, so an island that cannot grow
        // gives the extra what is left, and gives it the whole page when
        // that would not hold a legible list.
        let room = page - resting - rowSpacing
        if keepsPlayer || room >= musicMinimumExtraHeight {
            return (resting, min(extras, max(0, room)), true)
        }
        return (0, min(extras, page), false)
    }}

enum NotchClipboardKey: Equatable {
    case move(backwards: Bool)
    case paste
    /// The key goes on to the search field, which shows to take it.
    case reveal
}

struct NotchControlsLayout: Equatable {
    /// The levels a camera's row cannot split evenly, in a row of their own.
    var levelRow: CGFloat = 0
    let shortcutRows: Int

    var height: CGFloat {
        let rail = shortcutRows > 0
            ? NotchLayout.railHeight(rows: shortcutRows, rowHeight: NotchLayout.shortcutHeight, spacing: NotchLayout.shortcutSpacing) : 0
        let rows = [levelRow, rail].filter { $0 > 0 }
        return rows.reduce(0, +) + CGFloat(max(0, rows.count - 1)) * NotchLayout.rowSpacing
    }
}

enum NotchIdleContent: String, CaseIterable {
    case none, battery, music
}

/// How urgently the charge is shown: amber for the early warning, red when low.
enum BatteryWarning: Equatable {
    case none, early, low
}

/// Resizing can send hover exits and entries without any pointer movement.
struct NotchHoverState {
    private(set) var suppressed = false

    mutating func close(pointerInside: Bool) { suppressed = pointerInside }
    mutating func open() { suppressed = false }
    mutating func update(pointerInside: Bool) {
        if !pointerInside { suppressed = false }
    }
}

enum NotchHoverEmphasis {
    /// `reach` is how much further than half the width one side goes, as a
    /// strip naming its song does on its cover's side.
    static func size(from resting: CGSize, geometry: NotchGeometry, reach: CGFloat = 0) -> CGSize {
        // Keep the pulse inside the measured free menu-bar space on each side.
        let occupiedWing = max(0, (resting.width - geometry.cameraWidth) / 2) + reach
        let freeSide = max(0, (geometry.compactSideRoom ?? 0) - occupiedWing)
        let growth = min(5, freeSide)
        // A capsule stretches along the bar and stays inside it.
        return CGSize(width: resting.width + growth * 2, height: resting.height + (geometry.floats ? 0 : 2.5))
    }
}

/// What the pointer rests on in the closed music strip: the cover names the
/// song, and the bars become its play or pause button.
enum NotchMusicStripPart: Equatable {
    case cover, bars
}

/// The closed music strip beside a camera. Named, its left side grows from
/// the island's curved end with the title and the artist, and the cover keeps
/// its place beside the camera, as do the bars on the other side.
enum NotchMusicStripLayout {
    static let titleFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let artistFont = NSFont.systemFont(ofSize: 9, weight: .medium)
    /// From the island's curved end to the words, as a banner keeps it.
    static let endInset = NotchNotificationBannerLayout.inset
    /// Between the words and the cover.
    static let spacing: CGFloat = 8
    /// The widest a named side grows, as a notice's. A longer title ends in an ellipsis.
    static let maximumWing: CGFloat = 240
    /// How long the pointer rests on the cover before the strip names the song,
    /// so a pass on the way to the menus leaves it alone.
    static let namingDelay: TimeInterval = 0.3

    /// A simulated camera keeps a little air beside its drawn cutout.
    static func innerInset(_ geometry: NotchGeometry) -> CGFloat { geometry.isNotched ? 0 : 8 }

    /// A short wing gives clearance back before the cover turns into a chip.
    static func coverInset(_ geometry: NotchGeometry) -> CGFloat {
        max(0, min(geometry.compactMusicArtworkInset, geometry.compactActivityWingWidth
                   - min(geometry.compactMusicArtworkSide, 20) - innerInset(geometry)))
    }

    static func coverSide(_ geometry: NotchGeometry) -> CGFloat {
        max(0, min(geometry.compactMusicArtworkSide,
                   geometry.compactActivityWingWidth - coverInset(geometry) - innerInset(geometry)))
    }

    /// A simulated camera has room for the track even when its wings disappear.
    static func fillsCameraGap(_ geometry: NotchGeometry) -> Bool {
        !geometry.isNotched && geometry.compactActivityCameraGap >= 56
    }

    static func showsArtist(_ geometry: NotchGeometry) -> Bool { geometry.compactActivityContentHeight >= 28 }

    private static var measuredWords: (title: String, artist: String?, width: CGFloat)?

    /// The wider of the title and the artist below it, measured once per song.
    static func wordsWidth(title: String, artist: String?) -> CGFloat {
        if let measured = measuredWords, measured.title == title, measured.artist == artist { return measured.width }
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            // The widest side is reached long before this much text.
            (String(text.prefix(120)) as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
        }
        let width = max(width(title, titleFont), artist.map { width($0, artistFont) } ?? 0) + NotchCapsuleLayout.air
        measuredWords = (title, artist, width)
        return width
    }

    /// The left side while the strip names its song: the words from the curved
    /// end, then the cover as far from the camera as it rests at the end of
    /// its own wing. Never narrower than that wing.
    static func namedWing(title: String, artist: String?, geometry: NotchGeometry) -> CGFloat {
        let wing = geometry.compactActivityWingWidth
        let shown = showsArtist(geometry) ? artist : nil
        let named = endInset + wordsWidth(title: title, artist: shown) + spacing + wing - coverInset(geometry)
        return max(wing, min(maximumWing, named.rounded(.up)))
    }

    /// The strip's sides while it names its song, short of the display's edge
    /// and of the menus, which leave the island `room` beside the camera.
    /// Nil when the strip has no wings, already shows the song between them,
    /// or the song has no title to name.
    static func namedWings(title: String?, artist: String?, geometry: NotchGeometry,
                           room: CGFloat) -> NotchNoticeWings? {
        let wing = geometry.compactActivityWingWidth
        guard wing > 0, !fillsCameraGap(geometry), let title, !title.isEmpty else { return nil }
        let artist = artist?.trimmingCharacters(in: .whitespaces)
        let named = namedWing(title: title, artist: artist?.isEmpty == false ? artist : nil, geometry: geometry)
        let leading = min(named, geometry.noticeWingWidth(preferred: named), max(0, room).rounded(.down))
        return leading > wing ? NotchNoticeWings(leading: leading, trailing: wing) : nil
    }
}

enum NotchCompactActivity: String, Identifiable {
    case timer, downloads, calendar, music, keepAwake, recorder

    var id: String { rawValue }

    func title(_ language: AppLanguage) -> String {
        switch self {
        case .timer: return FeatureStrings.notchActivities(language).timer
        case .downloads: return FeatureStrings.notchFiles(language).downloadsTitle
        case .calendar: return FeatureStrings.notchCalendar(language).title
        case .music: return FeatureStrings.notch(language).music
        case .keepAwake: return Strings.localized(language).keepAwakeTitle
        case .recorder: return language == .ru ? "Диктофон" : "Recorder"
        }
    }

    /// Keep Awake has no page of its own: its tile is on Controls.
    var module: NotchModule {
        switch self {
        case .timer: return .timer
        case .downloads: return .downloads
        case .calendar: return .calendar
        case .music: return .music
        case .keepAwake: return .controls
        // The recorder's page is in the side panel; the capsule opens it there.
        case .recorder: return .controls
        }
    }

    var symbol: String {
        switch self {
        case .keepAwake: return NotchControlItem.keepAwake.symbol
        case .recorder: return "record.circle"
        default: return module.symbol
        }
    }
}

/// Two activities sharing the closed island: the primary keeps its reading
/// right of the camera and the companion's mark takes the left.
struct NotchActivityCombination: Hashable, Identifiable {
    let primary: NotchCompactActivity
    let companion: NotchCompactActivity

    var id: String { primary.rawValue + "+" + companion.rawValue }

    /// Named in the order the island shows them, left to right.
    func title(_ language: AppLanguage) -> String {
        companion.title(language) + " + " + primary.title(language)
    }
}

/// The closed island on a display it is not on, when it shows on every
/// display: that display's geometry, and what the island shows closed at
/// the size it takes there. The service updates it as the island changes.
final class NotchMirrorModel: ObservableObject {
    @Published private(set) var geometry: NotchGeometry
    /// A strip beside a camera has its own geometry around it, as the island's does.
    @Published private(set) var strip: NotchGeometry
    @Published private(set) var size: CGSize
    @Published private(set) var activity: NotchCompactActivity?
    var shown = false
    /// The outline last drawn around it, and whether a timer's color tinted it.
    var outline: Bool?
    var timerOutline = false

    init(geometry: NotchGeometry, size: CGSize) {
        self.geometry = geometry
        strip = geometry
        self.size = size
    }

    /// Whether anything it draws changed, so a copy is only resized when it did.
    func update(geometry: NotchGeometry, strip: NotchGeometry, size: CGSize, activity: NotchCompactActivity?) -> Bool {
        guard self.geometry != geometry || self.strip != strip || self.size != size || self.activity != activity else {
            return false
        }
        self.geometry = geometry
        self.strip = strip
        self.size = size
        self.activity = activity
        return true
    }
}

/// A choice outlives the gaps in what was chosen, such as a song changing
/// or an agent between turns: the island shows the next activity meanwhile
/// and returns to the chosen one. It ends when nothing is left to show, so
/// work returning later starts from the automatic order again.
struct NotchActivitySelection {
    private(set) var preferred: NotchCompactActivity?
    private(set) var companion: NotchCompactActivity?

    /// `companions` are the pairs `activity` supports now.
    mutating func select(_ activity: NotchCompactActivity, companion: NotchCompactActivity? = nil,
                         available: [NotchCompactActivity], companions: [NotchCompactActivity] = []) {
        guard available.contains(activity) else { return }
        if let companion, !companions.contains(companion) { return }
        preferred = activity
        self.companion = companion
    }

    mutating func reconcile(available: [NotchCompactActivity]) {
        guard available.isEmpty else { return }
        preferred = nil
        companion = nil
    }

    /// The chosen pair's companion while it is there to pair with.
    /// `companions` are the pairs the preferred activity supports now.
    func companion(available companions: [NotchCompactActivity]) -> NotchCompactActivity? {
        guard preferred != nil, let companion, companions.contains(companion) else { return nil }
        return companion
    }

    func current(available: [NotchCompactActivity]) -> NotchCompactActivity? {
        if let preferred, available.contains(preferred) { return preferred }
        return available.first
    }
}

/// A floating capsule has no camera inside it, so its closed content runs in
/// one row from end to end, and the capsule is as wide as that row needs:
/// never shorter than the bare capsule, never wider than its kind allows or
/// than the menu bar leaves free. The views draw with these same measures.
enum NotchCapsuleLayout {
    /// From the capsule's round end to its first and last content.
    static let endPadding: CGFloat = 8
    /// Below the Pro XDR bar nothing bounds the capsule's height, so a row
    /// that shows something gets more room than the bare pill: this much in
    /// height, and this much more at each round end.
    static let proXDRRowHeight: CGFloat = 6
    static let proXDRRowPadding: CGFloat = 4
    static func rowHeight(_ geometry: NotchGeometry) -> CGFloat {
        geometry.stripHeight + (geometry.narrowPill ? proXDRRowHeight : 0)
    }
    static func rowBodyHeight(_ geometry: NotchGeometry) -> CGFloat {
        geometry.stripBodyHeight + (geometry.narrowPill ? proXDRRowHeight : 0)
    }
    static func padding(_ geometry: NotchGeometry) -> CGFloat {
        endPadding + (geometry.narrowPill ? proXDRRowPadding : 0)
    }
    /// Between a mark and its text.
    static let spacing: CGFloat = 6
    /// Between a title and its detail, or between two groups.
    static let groupSpacing: CGFloat = 10
    /// A symbol's slot, as wide as the widest symbol draws at its size.
    static let symbolSize: CGFloat = 12
    static let symbolWidth: CGFloat = 16
    static let meterWidth: CGFloat = 56
    static let meterHeight: CGFloat = 4
    /// The equalizer's bars, as the music strip draws them.
    static var barsWidth: CGFloat { NotchLayout.compactMusicBarsWidth }
    /// SwiftUI can draw a line a little wider than AppKit measures it.
    static let air: CGFloat = 2
    /// Between the pieces of one mark, such as an arrow and its percentage.
    static let markSpacing: CGFloat = 4
    static let calendarDotSide: CGFloat = 6
    static let downloadMeterWidth: CGFloat = 36
    /// A progress indicator waiting for a download's size.
    static let spinnerWidth: CGFloat = 16
    static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let detailFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    /// A level's reading, with digits of one width, so it never jitters.
    static let levelFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    static let readingFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
    static let smallFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)

    /// The widest each kind of strip grows, in points of capsule.
    enum Maximum {
        static let notification: CGFloat = 380
        static let jarvis: CGFloat = 440
        static let notice: CGFloat = 340
        static let music: CGFloat = 260
        /// Below the Pro XDR bar nothing shares the row, so a song has room.
        static let proXDRMusic: CGFloat = 360
        static let calendar: CGFloat = 300
        static let download: CGFloat = 280
        static let activity: CGFloat = 220
    }

    static func width(_ text: String, font: NSFont) -> CGFloat {
        text.isEmpty ? 0 : (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up) + air
    }

    /// What the capsule needs at rest for the charge or the song's cover. The
    /// charge is measured at its longest, so it never resizes the island.
    static func restingWidth(_ content: NotchIdleContent, geometry: NotchGeometry) -> CGFloat {
        let shown: CGFloat
        switch content {
        case .none: return 0
        case .battery: shown = batteryWidth + 5 + width("100%", font: smallFont)
        case .music: shown = artworkSide(geometry) + 5 + barsWidth
        }
        return (shown + (side(geometry) + padding(geometry)) * 2).rounded(.up)
    }
    /// The battery symbol at the resting size, its bolt included.
    static let batteryWidth: CGFloat = 26

    /// The bare capsule, widened when what it shows would not fit.
    static func restingSize(_ content: NotchIdleContent, geometry: NotchGeometry) -> CGSize {
        var size = geometry.restingSize(showsContent: false)
        guard content != .none else { return size }
        size.width = max(size.width, restingWidth(content, geometry: geometry))
        size.height = rowHeight(geometry)
        return size
    }

    /// Where a symbol's ink lies in its frame: how far below the middle, and
    /// what stays empty on its left and right.
    struct SymbolInk { var drop: CGFloat = 0, left: CGFloat = 0, right: CGFloat = 0, width: CGFloat = 0 }
    private static var symbolInks: [String: SymbolInk] = [:]

    /// How far a symbol's ink sits below the middle of its frame. SF Symbols
    /// hang low in their frames, a circle almost half a point, so centred by
    /// frame a timer looked a pixel low beside its centred digits. Measured
    /// once per symbol, from its own drawing.
    static func symbolDrop(_ name: String, size: CGFloat = symbolSize, weight: NSFont.Weight = .medium) -> CGFloat {
        symbolInk(name, size: size, weight: weight).drop
    }

    static func symbolInk(_ name: String, size: CGFloat = symbolSize, weight: NSFont.Weight = .medium) -> SymbolInk {
        let key = "\(name) \(size) \(weight.rawValue)"
        if let ink = symbolInks[key] { return ink }
        let ink = measuredSymbolInk(name, size: size, weight: weight)
        symbolInks[key] = ink
        return ink
    }

    /// What a row begins or ends with, for its ink to be centred: frames and
    /// slots keep some room of their own, a different one at each end, and a
    /// row centred by them stood a pixel or more off the capsule's middle.
    enum RowEnd {
        /// Ink that fills its frame, such as an event's dot.
        case edge
        case symbol(String, size: CGFloat = symbolSize, slot: CGFloat? = nil)
        case text(String, NSFont)

        func gap(trailing: Bool) -> CGFloat {
            switch self {
            case .edge: return 0
            case let .symbol(name, size, slot):
                let ink = symbolInk(name, size: size)
                return (trailing ? ink.right : ink.left) + (slot.map { ($0 - ink.width) / 2 } ?? 0)
            case let .text(text, font):
                // Digits by their shape: a passing minute never moves the row.
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: NotchSupport.readingShape(text), attributes: [.font: font]))
                let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                guard !ink.isNull, ink.width > 0 else { return 0 }
                return trailing ? CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) - ink.maxX : ink.minX
            }
        }
    }

    /// How far right of the middle a row's ink stands, in whole Retina pixels.
    /// Half a pixel or less is what drawing on whole pixels takes anyway.
    static func inkShift(first: RowEnd, last: RowEnd) -> CGFloat {
        let uneven = first.gap(trailing: false) - last.gap(trailing: true)
        return abs(uneven) <= 0.5 ? 0 : uneven.rounded() / 2
    }

    private static func measuredSymbolInk(_ name: String, size: CGFloat, weight: NSFont.Weight) -> SymbolInk {
        let scale: CGFloat = 4
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight)),
              image.size.width > 0, image.size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((image.size.width * scale).rounded(.up)),
                                         pixelsHigh: Int((image.size.height * scale).rounded(.up)),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32) else { return SymbolInk() }
        // In points before the context exists, so the drawing fills the pixels.
        rep.size = image.size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return SymbolInk() }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: CGRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.bitmapData else { return SymbolInk() }
        // Rows run from the top; a pixel counts once it is about a third inked.
        var top: Int?, bottom = 0, left = rep.pixelsWide, right = 0
        for y in 0..<rep.pixelsHigh {
            let row = data + y * rep.bytesPerRow
            for x in 0..<rep.pixelsWide where row[x * 4 + 3] > 80 {
                top = top ?? y; bottom = y + 1; left = min(left, x); right = max(right, x + 1)
            }
        }
        guard let top else { return SymbolInk() }
        return SymbolInk(drop: CGFloat(top + bottom) / 2 / scale - image.size.height / 2, left: CGFloat(left) / scale,
                         right: max(0, image.size.width - CGFloat(right) / scale), width: image.size.width)
    }

    /// A cover sits in the capsule's round end, concentric with it.
    static func artworkSide(_ geometry: NotchGeometry) -> CGFloat { max(0, rowBodyHeight(geometry) - 6) }
    static func artworkInset(_ geometry: NotchGeometry) -> CGFloat { (rowBodyHeight(geometry) - artworkSide(geometry)) / 2 }

    /// The capsule's side within its surface, as `capsuleBody` places it.
    static func side(_ geometry: NotchGeometry) -> CGFloat { NotchLayout.shoulder(height: rowHeight(geometry)) }

    /// The widest surface the bar leaves: the display less its margins, and
    /// the menus' free space on both sides of the capsule's middle.
    static func availableWidth(_ geometry: NotchGeometry) -> CGFloat {
        // The Pro XDR pill hangs below the menu bar, clear of its menus.
        if geometry.narrowPill { return max(0, geometry.screen.width - 24) }
        let room = geometry.compactSideRoom ?? 0
        return max(0, min(geometry.screen.width - 24, geometry.cameraWidth + 2 * (room.isFinite ? max(0, room) : 0)))
    }

    /// The surface around a row `content` wide between `leading` and
    /// `trailing` insets from the capsule's ends, on whole points like the
    /// window around it.
    static func surface(content: CGFloat, leading: CGFloat? = nil, trailing: CGFloat? = nil,
                        maximum: CGFloat, geometry: NotchGeometry) -> CGSize {
        let side = side(geometry), padding = padding(geometry)
        // The extra room at the ends is not taken from what the row may show.
        let maximum = maximum + (padding - endPadding) * 2
        let resting = geometry.restingSize(showsContent: false).width
        let limit = max(resting, min(maximum + side * 2, availableWidth(geometry)).rounded(.down))
        let wanted = (max(0, content.isFinite ? content : 0) + (leading ?? padding) + (trailing ?? padding) + side * 2).rounded(.up)
        return CGSize(width: min(limit, max(resting, wanted)), height: rowHeight(geometry))
    }

    // MARK: Large music (Pro XDR)

    /// Below the Pro XDR bar a song shows as the phone's live activity: a
    /// taller capsule with the cover on the left, the song in the middle and
    /// previous, play and next on the right.
    static func showsLargeMusic(_ geometry: NotchGeometry) -> Bool { geometry.narrowPill }
    /// One standard for every large Pro XDR capsule: the timer's height and round ends; only the width follows the content.
    /// «Высокий плеер» (default on): the song's capsule is 1.5 times the
    /// large timer's height. Off, it matches the timer.
    static var largeMusicTall: Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.notchMusicTallCapsule) as? Bool ?? true
    }
    static var largeMusicScale: CGFloat { largeMusicTall ? 1.275 : 1 }
    static func largeMusicBody(_ geometry: NotchGeometry) -> CGFloat {
        (largeTimerBody(geometry) * largeMusicScale).rounded()
    }
    static func largeMusicHeight(_ geometry: NotchGeometry) -> CGFloat {
        largeMusicBody(geometry) + (geometry.stripHeight - geometry.stripBodyHeight)
    }
    /// A round cover filling the capsule's height, as the timer's buttons do.
    static func largeMusicArtwork(_ geometry: NotchGeometry) -> CGFloat { largeMusicBody(geometry) - 10 }
    static let largeMusicInset: CGFloat = largeTimerInset
    static let largeMusicTextGap: CGFloat = 12
    /// About 15% narrower than before (180 / 150): long titles end in "…" sooner.
    static var largeMusicTextMax: CGFloat { largeMusicTall ? 125 : 105 }
    static var largeMusicButton: CGFloat { largeMusicTall ? 35 : 32 }
    static let largeMusicButtonGap: CGFloat = 2
    static let largeMusicTrailing: CGFloat = 14
    static var largeMusicTitleFont: NSFont { NSFont.systemFont(ofSize: largeMusicTall ? 15 : 13, weight: .semibold) }
    static var largeMusicArtistFont: NSFont { NSFont.systemFont(ofSize: largeMusicTall ? 13 : 11, weight: .medium) }
    static func largeMusicSide(_ geometry: NotchGeometry) -> CGFloat { NotchLayout.shoulder(height: largeMusicHeight(geometry)) }
    static var largeMusicControls: CGFloat { largeMusicButton * 3 + largeMusicButtonGap * 2 }
    /// From the surface's right edge to before the previous button, which the pill's own click leaves to the buttons.
    static func largeMusicControlsWidth(_ geometry: NotchGeometry) -> CGFloat {
        largeMusicSide(geometry) + largeMusicTrailing + largeMusicControls + 4
    }
    static func largeMusicTextWidth(title: String, artist: String?) -> CGFloat {
        min(largeMusicTextMax, max(width(title, font: largeMusicTitleFont),
                                   artist.map { width($0, font: largeMusicArtistFont) } ?? 0, 60))
    }
    static func largeMusicSurface(title: String, artist: String?, geometry: NotchGeometry) -> CGSize {
        let content = largeMusicInset + largeMusicArtwork(geometry) + largeMusicTextGap
            + largeMusicTextWidth(title: title, artist: artist) + 10 + largeMusicControls + largeMusicTrailing
        return CGSize(width: min(availableWidth(geometry), (content + largeMusicSide(geometry) * 2).rounded(.up)),
                      height: largeMusicHeight(geometry))
    }

    // MARK: Paused music (Pro XDR)

    /// A paused song shrinks to a small capsule with only previous, play
    /// and next, at the resting pill's height.
    /// A little taller than the resting pill.
    static func pausedMusicHeight(_ geometry: NotchGeometry) -> CGFloat { geometry.stripHeight + 6 }
    static func pausedMusicButton(_ geometry: NotchGeometry) -> CGFloat {
        pausedMusicHeight(geometry) - (geometry.stripHeight - geometry.stripBodyHeight)
    }
    /// Previous and next are narrower than play, so the three sit close.
    static func pausedMusicSkipWidth(_ geometry: NotchGeometry) -> CGFloat { (pausedMusicButton(geometry) * 0.7).rounded() }
    static let pausedMusicGap: CGFloat = 0
    static let pausedMusicInset: CGFloat = 12
    static func pausedMusicSide(_ geometry: NotchGeometry) -> CGFloat { NotchLayout.shoulder(height: pausedMusicHeight(geometry)) }
    static func pausedMusicSurface(_ geometry: NotchGeometry) -> CGSize {
        let content = pausedMusicInset * 2 + pausedMusicButton(geometry) + pausedMusicSkipWidth(geometry) * 2
        return CGSize(width: (content + pausedMusicSide(geometry) * 2).rounded(.up), height: pausedMusicHeight(geometry))
    }

    // MARK: Large timer (Pro XDR)

    /// A running timer in the Pro XDR pill may show as the phone's live
    /// activity: a taller capsule, its pause and stop on the left, its name
    /// and a large reading on the right. A finished one keeps it, at 00:00.
    static func showsLargeTimer(_ session: NotchTimerSession, companion: NotchCompactActivity?,
                                geometry: NotchGeometry) -> Bool {
        geometry.narrowPill && (companion == nil || companion == .music) && session.hasSession
            && UserDefaults.standard.bool(forKey: DefaultsKey.notchTimerLargeCapsule)
    }
    static func largeTimerBody(_ geometry: NotchGeometry) -> CGFloat { max(40, (geometry.stripBodyHeight * 1.6).rounded()) }
    static func largeTimerHeight(_ geometry: NotchGeometry) -> CGFloat {
        largeTimerBody(geometry) + (geometry.stripHeight - geometry.stripBodyHeight)
    }
    static func largeTimerButton(_ geometry: NotchGeometry) -> CGFloat { largeTimerBody(geometry) - 10 }
    static let largeTimerButtonGap: CGFloat = 8
    /// A paced task's ring, below the large timer's row: three buttons tall.
    /// Standard, large: about four buttons tall; small, as it first was, three.
    static func largeTimerRing(_ geometry: NotchGeometry) -> CGFloat {
        let small = UserDefaults.standard.string(forKey: DefaultsKey.tasksRingSize) == "small"
        return (largeTimerButton(geometry) * (small ? 3 : 4.2)).rounded()
    }
    /// With its ring the timer is a tall card, its corners rounder than the
    /// row's ends, so it all sits `stackedInset` inside, as timer and music
    /// do: the buttons then keep one even gap from the card's edge, and the
    /// ring keeps that same gap from the buttons above and the edge below.
    static func largeTimerEdgeGap(_ geometry: NotchGeometry) -> CGFloat {
        (largeTimerBody(geometry) - largeTimerButton(geometry)) / 2 + stackedInset
    }
    /// The tall card's ends start further in than the row's, its shoulder
    /// being wider: the row moves in by the difference, so the buttons keep
    /// the same gap from the left edge as from the top.
    static func largeTimerCardSide(height: CGFloat, geometry: NotchGeometry) -> CGFloat {
        max(0, NotchLayout.shoulder(height: height) - largeTimerSide(geometry))
    }
    private static func largeTimerRowGap(_ geometry: NotchGeometry) -> CGFloat {
        (largeTimerBody(geometry) - largeTimerButton(geometry)) / 2 + (geometry.stripHeight - geometry.stripBodyHeight) / 2
    }
    static func largeTimerRingTop(_ geometry: NotchGeometry) -> CGFloat {
        max(0, largeTimerEdgeGap(geometry) - largeTimerRowGap(geometry))
    }
    /// What the ring adds to the large timer's row: room above it, the ring,
    /// and room below it to the card's edge.
    static func largeTimerRingBlock(_ geometry: NotchGeometry) -> CGFloat {
        largeTimerRingTop(geometry) + largeTimerRing(geometry) + largeTimerRowGap(geometry)
    }
    static let largeTimerInset: CGFloat = 5
    static let largeTimerMiddle: CGFloat = 26
    static let largeTimerTrailing: CGFloat = 24
    static let largeTimerLabelFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    static func largeTimerClockFont(_ geometry: NotchGeometry) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: (largeTimerBody(geometry) * 0.64).rounded(), weight: .regular)
    }
    static func largeTimerSide(_ geometry: NotchGeometry) -> CGFloat { NotchLayout.shoulder(height: largeTimerHeight(geometry)) }
    /// From the surface's left edge to past the stop button, which the pill's own click leaves to the buttons.
    /// Timer and music together: the large timer above, the song below, in one card.
    /// The card is as narrow as the timer allows: a longer song name is cut
    /// short with an ellipsis rather than widening it, down to a short line of
    /// text beside the cover and the buttons.
    static func stackedTimerMusic(timer: CGSize, music: CGSize, geometry: NotchGeometry) -> CGSize {
        let musicMinimum = largeMusicSide(geometry) * 2 + largeMusicInset + largeMusicArtwork(geometry)
            + largeMusicTextGap + 70 + 14 + largeMusicControls + largeMusicTrailing
        let height = timer.height + music.height + stackedInset * 2
        let timerLead = stackedLead(largeTimerSide(geometry), height: height)
        let musicLead = stackedLead(largeMusicSide(geometry), height: height)
        return CGSize(width: max(timer.width + timerLead * 2, min(music.width, musicMinimum.rounded(.up)) + musicLead * 2).rounded(.up),
                      height: height)
    }
    /// How far a row drawn with `rowSide` shoulders sits from the side of a
    /// card this tall. The card's own shoulders are wider: with the inset
    /// alone, its buttons and cover stood nearer to the side than to the top.
    static func stackedLead(_ rowSide: CGFloat, height: CGFloat) -> CGFloat {
        stackedInset + max(0, NotchLayout.shoulder(height: height) - rowSide)
    }
    /// The card's corners are rounder than a single row's ends, so both rows
    /// sit this far inside it.
    static let stackedInset: CGFloat = 7

    static func largeTimerControlsWidth(_ geometry: NotchGeometry) -> CGFloat {
        largeTimerSide(geometry) + largeTimerInset + largeTimerButton(geometry) * 2 + largeTimerButtonGap + 4
    }
    /// A finished timer: only its close button is left there, as far in.
    static func largeTimerCloseWidth(_ geometry: NotchGeometry) -> CGFloat {
        largeTimerSide(geometry) + largeTimerInset + largeTimerButton(geometry) + 4
    }
    /// What a finished Pomodoro phase needs: close, 00:00, then the next
    /// phase's name and its start button in the other round end.
    static let largeTimerNextGap: CGFloat = 14
    static func largeTimerNextContent(_ next: String, clock: String, geometry: NotchGeometry) -> CGFloat {
        largeTimerInset * 2 + largeTimerButton(geometry) * 2 + largeTimerNextGap * 2
            + width(NotchSupport.readingShape(clock), font: largeTimerClockFont(geometry))
            + width(next, font: largeTimerLabelFont) + 8
    }
    /// The recorder as the large stopwatch: pause and stop on the left, the
    /// red dot and the running time on the right, as tall as the timer.
    static let largeRecorderDot: CGFloat = 10
    static func largeRecorderSurface(clock: String, geometry: NotchGeometry) -> CGSize {
        let content = largeTimerInset + largeTimerButton(geometry) * 2 + largeTimerButtonGap + largeTimerMiddle
            + largeRecorderDot + 8
            + width(NotchSupport.readingShape(clock), font: largeTimerClockFont(geometry)) + largeTimerTrailing
        let side = largeTimerSide(geometry)
        return CGSize(width: min(availableWidth(geometry), (content + side * 2).rounded(.up)),
                      height: largeTimerHeight(geometry))
    }
    static func recorderSurface(clock: String, geometry: NotchGeometry) -> CGSize {
        surface(content: symbolSize + spacing + width(NotchSupport.readingShape(clock), font: readingFont),
                maximum: Maximum.activity, geometry: geometry)
    }

    static func largeTimerSurface(label: String, clock: String, next: String? = nil, ring: Bool = false,
                                  geometry: NotchGeometry) -> CGSize {
        let running = largeTimerInset + largeTimerButton(geometry) * 2 + largeTimerButtonGap + largeTimerMiddle
            + width(label, font: largeTimerLabelFont) + 8
            + width(NotchSupport.readingShape(clock), font: largeTimerClockFont(geometry)) + largeTimerTrailing
        // At zero it stays as wide as it ran; only a long name asks for more.
        let content = max(running, next.map { largeTimerNextContent($0, clock: clock, geometry: geometry) } ?? 0)
        let side = largeTimerSide(geometry)
        // A paced task: its ring in a window below the row, all of it
        // `stackedInset` inside the taller card.
        let height = largeTimerHeight(geometry) + (ring ? largeTimerRingBlock(geometry) + stackedInset * 2 : 0)
        // The buttons' side moves in by the card's inset and rounder end; the reading's keeps the row's gap.
        let extra = ring ? stackedInset + largeTimerCardSide(height: height, geometry: geometry) : 0
        let width = max(content, ring ? largeTimerRing(geometry) + 40 : 0) + side * 2 + extra
        return CGSize(width: min(availableWidth(geometry), width.rounded(.up)), height: height)
    }

    static func barsHeight(_ geometry: NotchGeometry) -> CGFloat { min(16, max(6, rowBodyHeight(geometry) - 8)) }

    /// A level's reading keeps the room of its widest value, so its meter
    /// stays put while the value changes.
    static func levelReadingWidth(_ detail: String) -> CGFloat {
        max(width(detail, font: levelFont), width("100%", font: levelFont))
    }

    /// Measured by its shape, as a timer's reading is: room kept for 100%
    /// left a hole before every shorter percentage.
    static func downloadPercentWidth(_ fraction: Double, _ language: AppLanguage) -> CGFloat {
        width(NotchSupport.readingShape(fraction.formatted(NotchDownloadSupport.percentFormat(language))), font: smallFont)
    }

    static func calendarTitle(_ countdown: NotchCalendarCountdown, language: AppLanguage) -> String {
        let title = countdown.event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? FeatureStrings.notchCalendar(language).untitled : title
    }

    /// The row a notice reads in: its mark, its title and its detail, or a
    /// level's mark, meter and reading.
    static func noticeContent(title: String, detail: String, level: Bool) -> CGFloat {
        if level { return symbolWidth + spacing + meterWidth + spacing + levelReadingWidth(detail) }
        let detailWidth = width(detail, font: detailFont)
        return symbolWidth + spacing + width(title, font: titleFont) + (detailWidth > 0 ? groupSpacing + detailWidth : 0)
    }

    /// A mirrored banner: the app's icon, the sender and the message.
    static func notificationContent(title: String, message: String, geometry: NotchGeometry) -> CGFloat {
        let messageWidth = width(message, font: detailFont)
        return notificationIconSide(geometry) + spacing + width(title, font: titleFont)
            + (messageWidth > 0 ? groupSpacing + messageWidth : 0)
    }

    static func notificationIconSide(_ geometry: NotchGeometry) -> CGFloat { min(16, max(0, rowBodyHeight(geometry) - 4)) }

    // MARK: Jarvis's answer
    // An answer from Jarvis is read, not glanced at: its capsule is half as
    // tall again as the strip, with larger type, as the tall player is.

    static let jarvisScale: CGFloat = 1.6
    /// The mark sits in the round end, as far from its top as from its side.
    static let jarvisMarkInset: CGFloat = 6
    static let jarvisTitleFont = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
    static let jarvisDetailFont = NSFont.systemFont(ofSize: 13.5, weight: .medium)
    static func jarvisHeight(_ geometry: NotchGeometry) -> CGFloat {
        (geometry.stripBodyHeight * jarvisScale).rounded() + (geometry.stripHeight - geometry.stripBodyHeight)
    }
    static func jarvisSide(_ geometry: NotchGeometry) -> CGFloat { NotchLayout.shoulder(height: jarvisHeight(geometry)) }
    /// The capsule as it is drawn in the tall surface: `capsuleBody` keeps the
    /// floating gap above and below it.
    static func jarvisBodyHeight(_ geometry: NotchGeometry) -> CGFloat {
        let height = jarvisHeight(geometry)
        return height - min(max(0, geometry.floatingGap ?? 0), height / 2) * 2
    }
    static func jarvisIconSide(_ geometry: NotchGeometry) -> CGFloat { max(0, jarvisBodyHeight(geometry) - jarvisMarkInset * 2) }
    /// From the surface's edge to the mark: `capsuleBody` draws the tall
    /// capsule its own shoulder in, and the mark keeps the same inset from it
    /// as from its top and bottom, so it sits concentric in the round end.
    static func jarvisLeading(_ geometry: NotchGeometry) -> CGFloat {
        jarvisSide(geometry) + jarvisMarkInset
    }
    /// From the last word to the surface's edge: the close button, as round
    /// and as far in from its end as the mark is from the other.
    static func jarvisCloseRoom(_ geometry: NotchGeometry) -> CGFloat {
        jarvisIconSide(geometry) + jarvisLeading(geometry) + spacing + 4
    }
    /// `extraButton`: a second round button before the close one.
    static func jarvisSurface(title: String, message: String, extraButton: Bool = false, geometry: NotchGeometry) -> CGSize {
        let messageWidth = width(message, font: jarvisDetailFont)
        let content = jarvisIconSide(geometry) + spacing + 2 + width(title, font: jarvisTitleFont)
            + (messageWidth > 0 ? groupSpacing + messageWidth : 0)
        let side = jarvisSide(geometry)
        let resting = geometry.restingSize(showsContent: false).width
        let limit = max(resting, min(Maximum.jarvis + side * 2, availableWidth(geometry)).rounded(.down))
        let wanted = (content + jarvisLeading(geometry) + jarvisCloseRoom(geometry)
            + (extraButton ? jarvisIconSide(geometry) + spacing : 0) + air * 2).rounded(.up)
        return CGSize(width: min(limit, max(resting, wanted)), height: jarvisHeight(geometry))
    }

    /// Playing music: the cover in the round end, the title and the bars.
    /// Without a title, only the cover and the bars, at the capsule's ends.
    static let proXDRMusicMinimum: CGFloat = 260

    static func musicSurface(title: String?, geometry: NotchGeometry) -> CGSize {
        let named = title.map { padding(geometry) + width($0, font: titleFont) + padding(geometry) } ?? padding(geometry)
        var content = artworkSide(geometry) + named + barsWidth
        // Pro XDR always names the song and keeps a wide, readable pill.
        if geometry.narrowPill { content = max(content, proXDRMusicMinimum) }
        return surface(content: content, leading: artworkInset(geometry),
                       maximum: geometry.narrowPill ? Maximum.proXDRMusic : Maximum.music, geometry: geometry)
    }

    /// A timer's mark, or the mark of what shares the capsule with a timer
    /// or an event: a download's arrow and percentage,
    /// the cover or the event's dot and countdown.
    static func timerMarkWidth(companion: NotchCompactActivity?, downloadPercent: Double?,
                               geometry: NotchGeometry, language: AppLanguage) -> CGFloat {
        switch companion {
        case .downloads:
            return symbolWidth + (downloadPercent.map { markSpacing + downloadPercentWidth($0, language) } ?? 0)
        case .music: return artworkSide(geometry)
        case .calendar: return calendarClockWidth
        default: return symbolWidth
        }
    }

    /// An event's dot and its countdown at its widest, as a pair shows it.
    static var calendarClockWidth: CGFloat { calendarDotSide + markSpacing + width("00:00", font: readingFont) }

    /// Between a mark and the reading beside it; an event's countdown is a
    /// group of its own, so a pair with one keeps two clocks apart.
    static func markGap(_ companion: NotchCompactActivity?) -> CGFloat { companion == .calendar ? groupSpacing : spacing }

    /// A timer's reading beside its mark, measured by its shape, so the
    /// capsule only moves when a character comes or goes.
    static func timerSurface(reading: String, companion: NotchCompactActivity?, downloadPercent: Double?, geometry: NotchGeometry, language: AppLanguage) -> CGSize {
        let mark = timerMarkWidth(companion: companion, downloadPercent: downloadPercent,
                                  geometry: geometry, language: language)
        let content = mark + markGap(companion) + width(NotchSupport.readingShape(reading), font: readingFont)
        return surface(content: content, leading: companion == .music ? artworkInset(geometry) : nil,
                       maximum: Maximum.activity, geometry: geometry)
    }

    /// An event beside what shares the capsule with it: that activity's
    /// mark, then the event's dot and countdown. Its title moves to the
    /// tooltip and VoiceOver.
    static func calendarPairSurface(companion: NotchCompactActivity, downloadPercent: Double?,
                                    geometry: NotchGeometry, language: AppLanguage) -> CGSize {
        let mark = timerMarkWidth(companion: companion, downloadPercent: downloadPercent,
                                  geometry: geometry, language: language)
        return surface(content: mark + markGap(.calendar) + calendarClockWidth,
                       leading: companion == .music ? artworkInset(geometry) : nil,
                       maximum: Maximum.activity, geometry: geometry)
    }

    /// A Keep Awake session: the cup, wider than other marks, then the time
    /// it has left measured by its shape, or infinity for a session without
    /// an end.
    static func keepAwakeSurface(reading: String?, showsTime: Bool = true, geometry: NotchGeometry) -> CGSize {
        let cup = NotchKeepAwakeSupport.symbolWidth(NotchKeepAwakeSupport.symbol, size: symbolSize)
        guard showsTime else { return surface(content: cup, maximum: Maximum.activity, geometry: geometry) }
        let right = reading.map { width(NotchSupport.readingShape($0), font: readingFont) }
            ?? NotchKeepAwakeSupport.symbolWidth(NotchKeepAwakeSupport.openSymbol, size: readingFont.pointSize) + air
        return surface(content: cup + spacing + right, maximum: Maximum.activity, geometry: geometry)
    }

    /// A download's arrow and name, then its meter and percentage, or a
    /// spinner until its size is known.
    static func downloadSurface(name: String, progress fraction: Double?, geometry: NotchGeometry, language: AppLanguage) -> CGSize {
        let progress = fraction.map { groupSpacing + downloadMeterWidth + spacing + downloadPercentWidth($0, language) }
            ?? spacing + spinnerWidth
        let content = symbolWidth + spacing + width(name, font: detailFont) + progress
        return surface(content: content, maximum: Maximum.download, geometry: geometry)
    }

    /// An event's color and title, then its countdown at its widest and the
    /// time it starts or ends.
    static func calendarSurface(title: String, time: String, geometry: NotchGeometry) -> CGSize {
        let content = calendarDotSide + spacing + width(title, font: titleFont) + groupSpacing
            + width("00:00", font: readingFont) + markSpacing + width(time, font: smallFont)
        return surface(content: content, maximum: Maximum.calendar, geometry: geometry)
    }

    /// Screen capture controls folded while an area is chosen: the tool and a chevron.
    static func captureSurface(geometry: NotchGeometry) -> CGSize {
        surface(content: symbolWidth * 2 + spacing, maximum: Maximum.activity, geometry: geometry)
    }
}

struct NotchActivityPickerLayout {
    static let rowHeight: CGFloat = 32
    static let spacing: CGFloat = 6
    static let horizontalInset: CGFloat = 24
    static let verticalInset: CGFloat = 12
    static let combinationHeight: CGFloat = 24
    let columns: Int
    let headerHeight: CGFloat
    let size: CGSize
    /// Pro XDR: small glass capsules close around the strip, so choosing
    /// barely widens the floating island.
    let compact: Bool
    var rowHeight: CGFloat { compact ? 26 : Self.rowHeight }
    var horizontalInset: CGFloat { compact ? 14 : Self.horizontalInset }
    var verticalInset: CGFloat { compact ? 10 : Self.verticalInset }

    init(count: Int, labelWidth: CGFloat, stripSize: CGSize, screenWidth: CGFloat,
         hasCombinations: Bool = false, compact: Bool = false) {
        self.compact = compact
        columns = min(3, max(1, count))
        headerHeight = stripSize.height
        let rows = (max(1, count) + columns - 1) / columns
        let row: CGFloat = compact ? 26 : Self.rowHeight
        let side: CGFloat = compact ? 14 : Self.horizontalInset
        let vertical: CGFloat = compact ? 10 : Self.verticalInset
        let width = CGFloat(columns) * (labelWidth + (compact ? 36 : 48))
            + CGFloat(columns - 1) * Self.spacing + side * 2
        // The taller picker has deeper shoulders than a compact strip. Keep
        // the entire original strip inside those shoulders, not at its edge.
        size = CGSize(width: min(max(stripSize.width + side * 2, width), max(1, screenWidth - 24)),
                      height: headerHeight + CGFloat(rows) * row
                        + CGFloat(rows - 1) * Self.spacing + vertical * 2
                        + (hasCombinations ? Self.combinationHeight + Self.spacing : 0))
    }
}

/// Screen capture controls keep their title and buttons where the open
/// island keeps its header: at the top, beside a physical camera when the
/// title and the buttons each fit whole on their side, or in a row below it.
struct NotchCaptureControlsLayout {
    /// The row below a camera, as tall as its buttons.
    static let rowHeight: CGFloat = 28
    static let buttonSpacing: CGFloat = 6
    /// The repeat key, collapse and close at their narrowest, as squares.
    static let narrowButtonsWidth: CGFloat = 28 * 3 + buttonSpacing * 2
    /// Room the title and the buttons keep from the camera.
    static let cameraClearance: CGFloat = 8
    /// The title's font: the window is sized from it and the view draws it.
    static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)

    static func titleWidth(_ title: String) -> CGFloat {
        (title as NSString).size(withAttributes: [.font: titleFont]).width.rounded(.up)
    }
    /// From the top of the island to the top of the title row.
    let headerTop: CGFloat
    let headerHeight: CGFloat
    /// The camera between the title and the buttons; 0 when one row holds both.
    let cameraGap: CGFloat
    /// Each side of the camera, from the island's inset to the cutout.
    let sideWidth: CGFloat
    let size: CGSize

    /// `titleWidth` is measured with the title's font.
    init(geometry: NotchGeometry, titleWidth: CGFloat, capturesAudio: Bool) {
        let side = (geometry.contentWidth - geometry.headerCameraGap) / 2
        let fits = max(titleWidth, Self.narrowButtonsWidth) + Self.cameraClearance <= side
        // Without a camera one row spans the top, as the open header does,
        // below a capsule's rounded top corners.
        if geometry.headerTopInset == 0 || geometry.floats, geometry.headerCameraGap == 0 || fits {
            headerTop = geometry.headerTopInset
            headerHeight = geometry.headerRowHeight
            cameraGap = geometry.headerCameraGap
        } else {
            headerTop = geometry.safeContentTop
            headerHeight = Self.rowHeight
            cameraGap = 0
        }
        sideWidth = cameraGap > 0 ? side : 0
        size = CGSize(width: geometry.expandedWidth,
                      height: headerTop + headerHeight + 12 + NotchLayout.shortcutHeight + 16
                        + (capturesAudio ? 40 : 0))
    }
}

enum NotchControlSetupRequirement: Equatable {
    case feature(AppFeature)
    case page(NotchModule, feature: AppFeature?)
    case none
}

enum NotchControlItem: String, CaseIterable, Identifiable {
    case volume, music, keepAwake, timer, calendar, microphone, screenshot, recording, speedTest, panel
    static let defaultHidden = ""
    var id: String { rawValue }

    /// A level draws as a slider in the card row; everything else is a tile.
    var isLevel: Bool { self == .volume }

    var symbol: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .keepAwake: return "cup.and.saucer"
        case .microphone: return "mic.fill"
        case .screenshot: return "camera.viewfinder"
        case .recording: return "record.circle"
        case .speedTest: return "speedometer"
        // The app panel opens as a bubble under the menu bar icon.
        case .panel: return "bubble.middle.top"
        case .music: return NotchModule.music.symbol
        case .timer: return NotchModule.timer.symbol
        case .calendar: return NotchModule.calendar.symbol
        }
    }

    var setupRequirement: NotchControlSetupRequirement {
        switch self {
        case .volume: return .feature(.mixer)
        case .keepAwake: return .feature(.keepAwake)
        case .microphone: return .feature(.micMute)
        case .screenshot: return .feature(.screenshot)
        case .recording: return .feature(.screenRecorder)
        case .panel: return .none
        case .speedTest: return .feature(.monitorNetwork)
        case .music: return .page(.music, feature: nil)
        case .timer: return .page(.timer, feature: .notchTimer)
        case .calendar: return .page(.calendar, feature: .notchCalendar)
        }
    }

    func isAvailable(in defaults: UserDefaults = .standard) -> Bool {
        switch self {
        case .volume: return AppFeature.mixer.isAvailable(in: defaults)
        case .keepAwake: return AppFeature.keepAwake.isAvailable(in: defaults)
        case .microphone: return AppFeature.micMute.isAvailable(in: defaults)
        case .screenshot: return AppFeature.screenshot.isAvailable(in: defaults)
        case .recording: return AppFeature.screenRecorder.isAvailable(in: defaults)
        case .speedTest: return AppFeature.monitorNetwork.isAvailable(in: defaults)
        case .panel: return true
        case .music: return NotchSupport.modules(in: defaults).contains(.music)
        case .timer: return NotchSupport.modules(in: defaults).contains(.timer)
        case .calendar: return NotchSupport.modules(in: defaults).contains(.calendar)
        }
    }
}

enum NotchQuickAction: Hashable, Identifiable {
    case explore, settings, pin, module(NotchModule), control(NotchControlItem)

    var id: String {
        switch self {
        case .explore: return "explore"
        case .settings: return "settings"
        case .pin: return "pin"
        case .module(let module): return module.rawValue
        case .control(let item): return "control." + item.rawValue
        }
    }

    init?(id: String) {
        switch id {
        case "explore": self = .explore
        case "settings": self = .settings
        case "pin": self = .pin
        default:
            if id.hasPrefix("control."), let item = NotchControlItem(rawValue: String(id.dropFirst(8))) {
                self = .control(item)
            } else if let module = NotchModule(rawValue: id) { self = .module(module) }
            else { return nil }
        }
    }

    func isAvailable(in defaults: UserDefaults = .standard) -> Bool {
        switch self {
        case .module(let module): return NotchSupport.modules(in: defaults).contains(module)
        case .control(let item): return item.isAvailable(in: defaults)
        default: return true
        }
    }
}

enum NotchEvent: String, CaseIterable {
    case volume, battery, clipboard, capture, systemNotification, timer, accessory, download, track, microphone, inputSource, jarvis

    var preferenceKey: String {
        switch self {
        case .microphone: return DefaultsKey.notchMicrophone
        case .track: return DefaultsKey.notchTrackChange
        case .timer: return DefaultsKey.notchTimerEnabled
        case .jarvis: return DefaultsKey.jarvisIslandAnswers
        case .accessory: return DefaultsKey.notchAccessoriesEnabled
        case .download: return DefaultsKey.notchDownloadsEnabled
        case .systemNotification: return DefaultsKey.notchNotificationsEnabled
        case .inputSource: return DefaultsKey.notchInputSource
        case .volume: return DefaultsKey.notchVolume
        case .battery: return DefaultsKey.notchBattery
        case .clipboard: return DefaultsKey.notchClipboard
        case .capture: return DefaultsKey.notchCapture
        }
    }

    var priority: Int {
        switch self {
        case .volume, .microphone, .inputSource: return 3
        case .capture, .timer: return 2
        case .battery, .systemNotification, .accessory, .jarvis: return 1
        case .clipboard, .download, .track: return 0
        }
    }

    var duration: TimeInterval {
        switch self {
        case .volume, .microphone, .inputSource: return 1.6
        case .systemNotification, .track: return 3
        // Long enough to read a sentence; the page keeps it in full.
        case .jarvis: return 8
        case .timer, .download: return 6
        case .battery, .accessory: return 4
        case .clipboard: return 2.5
        case .capture: return 12
        }
    }
}

enum NotchSupport {
    /// Whether a connected display has a camera housing, wherever the island
    /// is: it can be off, withdrawn with the lid closed or on another display.
    static var hasNotchedDisplay: Bool {
        NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
    }

    /// Whether a connected display, such as an external monitor, has no
    /// camera housing, so the island can float there as a capsule.
    static var hasDisplayWithoutNotch: Bool {
        NSScreen.screens.contains { !($0.safeAreaInsets.top > 0) }
    }

    static let defaultHoverDelay = 0.25
    static let hoverDelayRange = 0.10...1.0

    /// Whether a screen point lies in a top-edge click area, whose top edge
    /// belongs to it as in the flipped native view.
    static func screenEdgeArea(_ area: CGRect, contains point: CGPoint) -> Bool {
        CGRect(origin: .zero, size: area.size).contains(CGPoint(x: point.x - area.minX, y: area.maxY - point.y))
    }

    static func sanitizedHoverDelay(_ value: TimeInterval) -> TimeInterval {
        value.isFinite ? min(hoverDelayRange.upperBound, max(hoverDelayRange.lowerBound, value)) : defaultHoverDelay
    }

    /// How long an island opened by hover waits after the pointer leaves.
    static let defaultCloseDelay = NotchSectionBar.hoverExitDelay
    static let closeDelayRange = 0.10...2.0

    static func sanitizedCloseDelay(_ value: TimeInterval) -> TimeInterval {
        value.isFinite ? min(closeDelayRange.upperBound, max(closeDelayRange.lowerBound, value)) : defaultCloseDelay
    }

    /// An unset value keeps the old pause rather than reading as zero.
    static func closeDelay(in defaults: UserDefaults = .standard) -> TimeInterval {
        sanitizedCloseDelay(defaults.object(forKey: DefaultsKey.notchCloseDelay) as? Double ?? defaultCloseDelay)
    }

    static func moduleShortcut(_ characters: String, modules: [NotchModule]) -> NotchModule? {
        modules.first { $0.shortcutKey == characters.lowercased() }
    }

    /// How names are compared while searching: case, accents and extra
    /// spaces do not matter.
    static func searchText(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// A reading with every digit the same, so a strip is measured by its
    /// shape and only moves when a character comes or goes.
    static func readingShape(_ reading: String) -> String {
        String(reading.map { $0.isNumber ? "0" : $0 })
    }

    static func filteredModules(_ modules: [NotchModule], query: String,
                                title: (NotchModule) -> String) -> [NotchModule] {
        let terms = searchText(query).split(separator: " ")
        guard !terms.isEmpty else { return modules }
        return modules.filter { module in
            let name = searchText(title(module))
            return terms.allSatisfy { name.contains($0) }
        }
    }

    static func adjacentModule(to selected: NotchModule?, modules: [NotchModule], backwards: Bool) -> NotchModule? {
        guard !modules.isEmpty else { return nil }
        guard let selected, let index = modules.firstIndex(of: selected) else { return modules.first }
        return modules[(index + (backwards ? modules.count - 1 : 1)) % modules.count]
    }

    /// The arrow keys step through a searched list without wrapping; the
    /// first press, or one after the highlighted row left the list, lands on
    /// the top result.
    static func steppedItem<ID: Equatable>(from current: ID?, in ids: [ID], backwards: Bool) -> ID? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        return ids[min(max(index + (backwards ? -1 : 1), 0), ids.count - 1)]
    }

    /// Return can paste before an arrow is pressed. A stale highlight falls
    /// back to the first visible entry, never to a filtered-out row.
    static func clipboardPasteTarget<ID: Equatable>(highlighted: ID?, in ids: [ID]) -> ID? {
        if let highlighted, ids.contains(highlighted) { return highlighted }
        return ids.first
    }

    /// The row a search leaves highlighted: the current one while it is still
    /// listed, otherwise the top result of a typed search, so Return pastes it
    /// like the history window does. An empty search waits for the first arrow.
    static func searchHighlight<ID: Equatable>(keeping current: ID?, in ids: [ID], query: String) -> ID? {
        if let current, ids.contains(current) { return current }
        return query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : ids.first
    }

    /// What opening the clipboard highlights: the entry copied last. Pinned
    /// entries sit above the recent ones, so it is the first one that is not
    /// pinned; with only pinned entries, the top of the list.
    static func restingClipboardHighlight<ID>(_ entries: [(ID, Bool)]) -> ID? {
        (entries.first { !$0.1 } ?? entries.first)?.0
    }

    /// What a key does on the clipboard page, whose search field keeps the
    /// focus while hidden. Up, Down and Return drive the list. A typed letter
    /// shows the field and goes on to it, so its editor and any input method
    /// get every key, and so does every key while an input method composes.
    /// Keys held with Command, Control or Option belong to their own shortcuts,
    /// and Shift with the arrows or Return to the field, which selects with them.
    static func clipboardKey(keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags,
                             composing: Bool) -> NotchClipboardKey? {
        guard modifiers.isDisjoint(with: [.command, .control, .option]) else { return nil }
        guard !composing else { return .reveal }
        switch keyCode {
        case 125, 126: return modifiers.contains(.shift) ? nil : .move(backwards: keyCode == 126)
        case 36, 76: return modifiers.contains(.shift) ? nil : .paste
        default: break
        }
        // Function and arrow keys report private-use characters.
        let typed = !characters.isEmpty && !characters.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && characters.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value) }
        return typed ? .reveal : nil
    }

    /// How far an open clipboard entry, drawn over the list from its row's top,
    /// moves so all of it shows: up just enough where it would pass the bottom,
    /// down to the top where its row is partly scrolled away. It always covers
    /// the part of its row in view, so the pointer resting there stays on it,
    /// and once the row has left the list it never moves past the row's edge,
    /// so it scrolls away with its row instead of staying over the others.
    static func clipboardOpenOffset(rowTop: CGFloat, rowHeight: CGFloat, height: CGFloat,
                                    visibleHeight: CGFloat) -> CGFloat {
        min(rowHeight, max(-height, max(-rowTop, min(0, visibleHeight - rowTop - height))))
    }

    /// How many whole rows a clipboard list still at its top, as the page
    /// opens, moves to bring row `index` into view: none while at least
    /// `shown` points of that row show within `visibleHeight`, and otherwise
    /// the fewest that show that much. Moving by whole rows keeps the row at
    /// the list's top whole, where moving only as far as the row needs would
    /// leave the one above it cut to its last few points.
    static func clipboardOpeningScroll(index: Int, rowHeight: CGFloat, spacing: CGFloat, shown: CGFloat,
                                       visibleHeight: CGFloat) -> Int {
        let lowest = ((visibleHeight - min(shown, rowHeight)) / (rowHeight + spacing)).rounded(.down)
        return min(max(0, index), max(0, index - Int(lowest)))
    }

    /// Automatic order until the user chooses one of the live activities.
    static func compactActivity(timer: Bool, downloads: Bool,
                                calendar: Bool = false, music: Bool, keepAwake: Bool = false) -> NotchCompactActivity? {
        compactActivities(timer: timer, downloads: downloads,
                          calendar: calendar, music: music, keepAwake: keepAwake).first
    }

    /// Keep Awake comes last: a session can run all day, even more than
    /// music plays, and it only says that the Mac stays awake.
    static func compactActivities(timer: Bool, downloads: Bool,
                                  calendar: Bool, music: Bool, keepAwake: Bool = false,
                                  recorder: Bool = false) -> [NotchCompactActivity] {
        // A voice note being recorded comes first: the microphone is live.
        let candidates: [(Bool, NotchCompactActivity)] = [
            (recorder, .recorder), (timer, .timer), (downloads, .downloads),
            (calendar, .calendar), (music, .music), (keepAwake, .keepAwake)
        ]
        return candidates.compactMap { $0.0 ? $0.1 : nil }
    }

    /// Supported, explicit pairs for the activity that keeps its reading
    /// right of the camera. A paused or finished timer needs its own mark
    /// beside an event or music; downloads already carry their
    /// status. An event's clock always runs, so a download or music
    /// can take the side its title had.
    static func compactCompanions(of primary: NotchCompactActivity, timer: Bool, running: Bool, downloads: Bool,
                                  calendar: Bool, music: Bool) -> [NotchCompactActivity] {
        let pairs: [(Bool, NotchCompactActivity)]
        switch primary {
        case .timer where timer:
            pairs = [(downloads, .downloads), (running && calendar, .calendar),
                     (running && music, .music)]
        case .calendar where calendar:
            pairs = [(downloads, .downloads), (music, .music)]
        default:
            pairs = []
        }
        return pairs.compactMap { $0.0 ? $0.1 : nil }
    }

    static func gestureIsOverHeader(expanded: Bool, peeking: Bool, fromTop: CGFloat, safeTop: CGFloat,
                                    height: CGFloat = NotchLayout.headerHeight) -> Bool {
        (expanded || peeking) && (safeTop...safeTop + height).contains(fromTop)
    }

    static func keepsPermissionSurface(requesting: Bool, resolvedAt: TimeInterval?, now: TimeInterval) -> Bool {
        if requesting { return true }
        guard let resolvedAt, now.isFinite, resolvedAt.isFinite else { return false }
        return (0..<1).contains(now - resolvedAt)
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        AppFeature.notch.isAvailable(in: defaults)
            && defaults.bool(forKey: DefaultsKey.notchEnabled)
    }

    static func usesHapticFeedback(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchHapticFeedback)
    }

    /// Whether the island's own shortcut should hold its key.
    static func holdsShortcut(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchShortcutEnabled)
    }

    static func modules(in defaults: UserDefaults = .standard) -> [NotchModule] {
        let hidden = Set((defaults.string(forKey: DefaultsKey.notchHiddenModules) ?? "")
            .split(separator: ",").map(String.init))
        let stored = (defaults.string(forKey: DefaultsKey.notchModuleOrder) ?? "")
            .split(separator: ",").compactMap { NotchModule(rawValue: String($0)) }
        var seen = Set<NotchModule>()
        return (stored + NotchModule.allCases).filter {
            seen.insert($0).inserted && !hidden.contains($0.rawValue) && $0.isAvailable(in: defaults)
                && ($0 != .timer || defaults.bool(forKey: DefaultsKey.notchTimerEnabled))
                && ($0 != .calendar || defaults.bool(forKey: DefaultsKey.notchCalendarEnabled))
                && ($0 != .notifications || defaults.bool(forKey: DefaultsKey.notchNotificationsEnabled))
        }
    }

    static func watchesMusicActivity(in defaults: UserDefaults = .standard) -> Bool {
        let choice = idleContent(in: defaults)
        return isEnabled(in: defaults) && modules(in: defaults).contains(.music)
            && choice != .none
            && (defaults.object(forKey: DefaultsKey.notchShowPlayingMusic) as? Bool ?? true)
    }

    static func showsMusicActivity(isPlaying: Bool, in defaults: UserDefaults = .standard) -> Bool {
        isPlaying && watchesMusicActivity(in: defaults)
    }

    static func showsInCaptures(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: DefaultsKey.notchShowInCaptures) as? Bool ?? true
    }

    /// The closed island may cover the menus instead of giving way to them.
    static func coversMenus(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: DefaultsKey.notchCoversMenus) as? Bool ?? true
    }

    static let defaultLowBatteryThreshold = 10
    /// Both level sliders share this scale so their knobs line up; red stops
    /// one short of the top so amber always has room above it.
    static let batteryLevelScale = 1...100
    static let lowBatteryThresholdRange = 1...99
    static let defaultEarlyBatteryThreshold = 20
    static let earlyBatteryThresholdRange = 2...100

    static func sanitizedLowBatteryThreshold(_ value: Int) -> Int {
        min(lowBatteryThresholdRange.upperBound, max(lowBatteryThresholdRange.lowerBound, value))
    }

    static func sanitizedEarlyBatteryThreshold(_ value: Int) -> Int {
        min(earlyBatteryThresholdRange.upperBound, max(earlyBatteryThresholdRange.lowerBound, value))
    }

    /// The amber level, kept at least one point above the red one so the
    /// early warning always comes first.
    static func earlyBatteryThreshold(_ value: Int, above red: Int) -> Int {
        max(sanitizedEarlyBatteryThreshold(value), sanitizedLowBatteryThreshold(red) + 1)
    }

    /// The charge turns red at or below the chosen level once the person asks
    /// for it, and amber a little earlier when they want a first warning.
    /// Neither shows while the Mac is plugged in.
    static func batteryWarning(percent: Int?, externalConnected: Bool, tint: Bool, threshold: Int,
                               early: Bool = false, earlyThreshold: Int = defaultEarlyBatteryThreshold) -> BatteryWarning {
        guard tint, !externalConnected, let percent else { return .none }
        if percent <= sanitizedLowBatteryThreshold(threshold) { return .low }
        if early, percent <= sanitizedEarlyBatteryThreshold(earlyThreshold) { return .early }
        return .none
    }

    static func batteryWarning(percent: Int?, externalConnected: Bool,
                               in defaults: UserDefaults = .standard) -> BatteryWarning {
        batteryWarning(percent: percent, externalConnected: externalConnected,
                       tint: defaults.bool(forKey: DefaultsKey.notchLowBatteryTint),
                       threshold: defaults.object(forKey: DefaultsKey.notchLowBatteryThreshold) as? Int
                           ?? defaultLowBatteryThreshold,
                       early: defaults.bool(forKey: DefaultsKey.notchLowBatteryEarly),
                       earlyThreshold: defaults.object(forKey: DefaultsKey.notchLowBatteryEarlyThreshold) as? Int
                           ?? defaultEarlyBatteryThreshold)
    }

    /// The menu bar's battery reading follows the same warning unless the
    /// person keeps it to the island.
    static func menuBarBatteryWarning(percent: Int?, externalConnected: Bool,
                                      in defaults: UserDefaults = .standard) -> BatteryWarning {
        guard defaults.object(forKey: DefaultsKey.notchLowBatteryMenuBar) as? Bool ?? true else { return .none }
        return batteryWarning(percent: percent, externalConnected: externalConnected, in: defaults)
    }

    /// The closed island stays out of sight until the pointer reaches it.
    /// Unless set to show activity, it shows no notices while it waits.
    static func hidesUntilHover(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: DefaultsKey.notchHideUntilHover) && defaults.bool(forKey: DefaultsKey.notchOpenOnHover)
    }

    /// Hidden until hover, the island can still come into sight for as long
    /// as an activity runs or a notice shows, and then it takes notices.
    static func hiddenShowsActivity(in defaults: UserDefaults = .standard) -> Bool {
        hidesUntilHover(in: defaults) && defaults.bool(forKey: DefaultsKey.notchHiddenShowsActivity)
    }

    /// Hidden until hover and out of sight for everything until then.
    static func hidesNoticesUntilHover(in defaults: UserDefaults = .standard) -> Bool {
        hidesUntilHover(in: defaults) && !defaults.bool(forKey: DefaultsKey.notchHiddenShowsActivity)
    }

    static func idleContent(in defaults: UserDefaults = .standard) -> NotchIdleContent {
        let choice = NotchIdleContent(rawValue: defaults.string(forKey: DefaultsKey.notchIdleContent) ?? "") ?? .none
        return canRest(with: choice, in: defaults) ? choice : .none
    }

    /// Whether the closed island can rest with this content now. A choice it
    /// cannot show waits, still chosen, until its section or feature is back.
    /// The island's own switch stands apart, since it rules out every choice.
    static func canRest(with content: NotchIdleContent, in defaults: UserDefaults = .standard) -> Bool {
        switch content {
        case .none: return true
        case .battery: return AppFeature.monitorPower.isAvailable(in: defaults)
        case .music: return modules(in: defaults).contains(.music)
        }
    }

    static func visibleIdleContent(isPlaying: Bool, in defaults: UserDefaults = .standard) -> NotchIdleContent {
        let choice = idleContent(in: defaults)
        if showsMusicActivity(isPlaying: isPlaying, in: defaults), choice == .music {
            return .music
        }
        return choice == .music ? .none : choice
    }

    static func controls(in defaults: UserDefaults = .standard) -> [NotchControlItem] {
        let hidden = Set((defaults.string(forKey: DefaultsKey.notchHiddenControls) ?? NotchControlItem.defaultHidden)
            .split(separator: ",").map(String.init))
        let stored = (defaults.string(forKey: DefaultsKey.notchControlOrder) ?? "")
            .split(separator: ",").compactMap { NotchControlItem(rawValue: String($0)) }
        var seen = Set<NotchControlItem>()
        return (stored + NotchControlItem.allCases).filter {
            // The player has a page of its own and the volume its keys; here are quick blocks only.
            $0 != .music && !$0.isLevel && seen.insert($0).inserted && !hidden.contains($0.rawValue) && $0.isAvailable(in: defaults)
        }
    }

    /// Direct openings are dismissed explicitly, never by the pointer's
    /// initial position at the menu bar or in the application being used.
    static func closesOnPointerExit(expanded: Bool, peeking: Bool, openedByHover: Bool) -> Bool {
        peeking || (expanded && openedByHover)
    }

    /// Another app becoming active closes the open island like a click away.
    /// One opened by hover stays while the pointer rests on it unclicked:
    /// reaching the island can itself make the app beneath it active, such as
    /// a full-screen app on a display without focus, and leaving closes it
    /// anyway. A click inside may be what brought the other app forward.
    static func closesOnActivation(openedByHover: Bool, clicked: Bool, pointerInside: Bool) -> Bool {
        !openedByHover || clicked || !pointerInside
    }

    static func routes(_ event: NotchEvent, in defaults: UserDefaults = .standard) -> Bool {
        guard isEnabled(in: defaults), defaults.bool(forKey: event.preferenceKey) else { return false }
        switch event {
        case .timer: return NotchTimerSupport.isEnabled(in: defaults)
        case .jarvis: return defaults.object(forKey: DefaultsKey.jarvisBridgeEnabled) as? Bool ?? true
        case .accessory: return NotchAccessorySupport.isEnabled(in: defaults)
        case .download: return AppFeature.notchDownloads.isAvailable(in: defaults)
            && modules(in: defaults).contains(.downloads)
        case .systemNotification: return NotchNotificationSupport.isEnabled(in: defaults)
        case .volume: return AppFeature.mixer.isAvailable(in: defaults)
        case .microphone: return AppFeature.micMute.isAvailable(in: defaults)
        case .battery: return AppFeature.monitorPower.isAvailable(in: defaults)
        case .clipboard:
            return modules(in: defaults).contains(.clipboard)
                && defaults.bool(forKey: DefaultsKey.clipboardHistoryEnabled)
        case .capture:
            return AppFeature.screenshot.isAvailable(in: defaults)
                && modules(in: defaults).contains(.captures)
        case .track: return modules(in: defaults).contains(.music)
        // A layout notice needs no feature of its own, only its own toggle.
        case .inputSource: return true
        }
    }

    static func routesClipboardWindow(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchClipboardWindow)
            && modules(in: defaults).contains(.clipboard)
    }

    /// Whether the island is on and shows its Files module, whichever window
    /// the user chose for the shelf.
    static func showsFiles(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && modules(in: defaults).contains(.files)
    }

    static func routesShelf(in defaults: UserDefaults = .standard) -> Bool {
        showsFiles(in: defaults) && defaults.bool(forKey: DefaultsKey.notchShelf)
    }

    static func revealsShelfDrag(in defaults: UserDefaults = .standard) -> Bool {
        routesShelf(in: defaults) && defaults.bool(forKey: DefaultsKey.notchDragReveal)
    }

    static func routesCaptureControls(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchCaptureControls)
            && modules(in: defaults).contains(.captures)
    }

    static func routesAppPanel(in defaults: UserDefaults = .standard) -> Bool {
        isEnabled(in: defaults) && defaults.bool(forKey: DefaultsKey.notchAppPanel)
    }

    /// A notice the pointer holds open is being read. Only the same kind of
    /// message or something the user just did may take its place.
    static func shouldReplace(_ current: NotchEvent?, with incoming: NotchEvent, held: Bool = false) -> Bool {
        guard let current else { return true }
        if held { return incoming == current || incoming.priority > current.priority }
        return incoming.priority >= current.priority
    }

    static func volumeLevel(current: Double, direction: Int, fine: Bool) -> Double {
        guard current.isFinite else { return 0 }
        return min(1, max(0, current + Double(direction.signum()) / (fine ? 64 : 16)))
    }

    /// The steps a volume key takes, as `volumeLevel` above gives them: a
    /// full step on its own, a quarter of one with the fine modifiers.
    static let fullVolumeKeyStep = 1.0 / 16
    static let finestVolumeKeyStep = 1.0 / 64

    /// How long an output that has just moved its own level is assumed to
    /// still be moving it. Measured from AirPods Pro adapting to the room:
    /// each ramp walks the level a hundredth at a time and closes with a
    /// coarser correction about 1.7 s after its last fine step, so a window
    /// slightly wider than that keeps one ramp together.
    static let volumeRideWindow: TimeInterval = 2

    /// What an observed change of the system output level means.
    enum VolumeChangeOrigin: Equatable {
        /// Something a person did: the island confirms it.
        case announces
        /// The output riding its own level, which is state to keep rather
        /// than news to show.
        case rides
    }

    /// Reads an observed level change. An output that adapts to its
    /// surroundings moves the level in steps finer than a key press makes,
    /// and keeps moving it for as long as the room is noisy, so those steps
    /// ride quietly. A full key step always announces itself, however busy
    /// the output is, and so does a level pressed against either end, where a
    /// press moves it by less than a step or not at all. In between, a step
    /// belongs to a ramp already under way if it lands inside its window.
    static func volumeChangeOrigin(from previous: Double, to next: Double,
                                   sinceRide: TimeInterval) -> VolumeChangeOrigin {
        guard previous.isFinite, next.isFinite else { return .announces }
        if next <= 0 || next >= 1 { return .announces }
        let delta = abs(next - previous)
        // An output that keeps its level in hundredths lands a key step a
        // little short of its nominal size, so a full step is recognized
        // with half of the finest one to spare.
        if delta + finestVolumeKeyStep / 2 >= fullVolumeKeyStep { return .announces }
        if delta + 1e-9 < finestVolumeKeyStep { return .rides }
        return sinceRide < volumeRideWindow ? .rides : .announces
    }

    /// A laptop with its lid closed has no built-in screen to show on, so the
    /// built-in choice hides the island there. A Mac without a built-in panel
    /// never has one, so that choice keeps the main display. The pointer
    /// choice takes the display it last followed the pointer to, if any, and
    /// so does the choice of every display for the island that responds.
    static func screenIndex(preference: NotchDisplay, builtIn: [Bool], notched: [Bool], main: Int,
                            pointer: Int? = nil, hasLid: Bool = true) -> Int? {
        guard !builtIn.isEmpty, builtIn.count == notched.count else { return nil }
        let fallback = builtIn.indices.contains(main) ? main : 0
        switch preference {
        case .main: return fallback
        case .builtIn: return builtIn.firstIndex(of: true) ?? (hasLid ? nil : fallback)
        case .automatic:
            return builtIn.indices.first { builtIn[$0] && notched[$0] }
                ?? notched.firstIndex(of: true) ?? fallback
        case .pointer, .all: return pointer.flatMap { builtIn.indices.contains($0) ? $0 : nil } ?? fallback
        }
    }

    /// Whether the island can rest on a display without a notch, where the
    /// shape chosen for those displays shows. The pointer can take it to any
    /// display; otherwise the chosen display decides, and one with a camera,
    /// or a built-in screen closed under its lid, keeps it off all of them.
    static func reachesDisplayWithoutNotch(preference: NotchDisplay, builtIn: [Bool], notched: [Bool], main: Int,
                                           hasLid: Bool = true) -> Bool {
        guard notched.contains(false) else { return false }
        if preference == .pointer || preference == .all { return true }
        guard let index = screenIndex(preference: preference, builtIn: builtIn, notched: notched, main: main,
                                      hasLid: hasLid) else { return false }
        return !notched[index]
    }
}

/// A hidden menu bar retains only a measurement from the same display and mode.
/// Until that display has a visible bar, use the native fallback rather than
/// borrowing the application's main-menu height from another display.
struct NotchMenuBarMeasurements {
    private struct Reading {
        let size: CGSize
        let scale: CGFloat
        let height: CGFloat
    }
    private static let range: ClosedRange<CGFloat> = 16...64
    private var readings: [UInt32: Reading] = [:]

    /// A bar that hides until the pointer reveals it reserves nothing at the
    /// top of the visible frame, and neither does a display without a bar.
    static func showsBar(frame: CGRect, visibleTop: CGFloat) -> Bool {
        let gap = frame.maxY - visibleTop
        return gap.isFinite && range.contains(gap)
    }

    mutating func retainDisplays(_ ids: [UInt32]) {
        readings = readings.filter { ids.contains($0.key) }
    }

    mutating func height(displayID: UInt32, frame: CGRect, visibleTop: CGFloat,
                         scale: CGFloat, statusBarThickness: CGFloat) -> CGFloat {
        let range = Self.range
        let gap = frame.maxY - visibleTop
        let canRemember = displayID != 0 && scale.isFinite && scale > 0
        if let previous = readings[displayID], previous.size != frame.size || previous.scale != scale {
            readings[displayID] = nil
        }
        if Self.showsBar(frame: frame, visibleTop: visibleTop) {
            if canRemember { readings[displayID] = Reading(size: frame.size, scale: scale, height: gap) }
            return gap
        }
        if canRemember, let previous = readings[displayID] { return previous.height }
        return statusBarThickness.isFinite && range.contains(statusBarThickness) ? statusBarThickness : 24
    }
}

/// Screen coordinates stay in points, including displays to the left or above
/// the primary display. No model name or pixel density is assumed.
/// The two sides of a closed notice beside the camera, each as wide as
/// what it shows.
struct NotchNoticeWings: Equatable {
    var leading: CGFloat
    var trailing: CGFloat
    static let zero = NotchNoticeWings(leading: 0, trailing: 0)
    var widest: CGFloat { max(leading, trailing) }
}

struct NotchGeometry: Equatable {
    let screen: CGRect
    /// How far the island's centre sits right of the camera's: a closed
    /// notice reaches further toward its wider side. Zero everywhere else.
    var surfaceShift: CGFloat = 0
    let cameraWidth: CGFloat
    /// The island's camera region, including optional menu-bar coverage,
    /// manual fit and outline clearance, rather than just the hardware inset.
    let cameraHeight: CGFloat
    let isNotched: Bool
    let layout: NotchSize
    let customWidth: CGFloat
    let customHeight: CGFloat
    let menuBarHeight: CGFloat
    /// Nil hangs the island from the top edge. A capsule floats this far
    /// inside the menu bar, above and below its strips.
    let floatingGap: CGFloat?
    /// How far a fitted capsule sits below the top of the display, open or closed.
    let floatingDrop: CGFloat
    /// How far past a physical camera an outlined island reaches on each side
    /// and below. The line is drawn inside the island's edge, so an island
    /// that only covers the camera would hide it behind the housing.
    let outlineRoom: CGFloat
    private let capsuleWidthFit: CGFloat
    /// Pro XDR lets the bare pill narrow almost to a circle.
    /// The Pro XDR pill, hanging below a black menu bar.
    let narrowPill: Bool
    var compactSideRoom: CGFloat?
    var barBottomInset: CGFloat = 0
    /// The bar with the sections under the open island; the island is always
    /// a little wider than it.
    var sectionBar: NotchSectionBar.Size?
    /// The space over the bar chosen in Settings, or nil to follow the island.
    var chosenBarGap: CGFloat?
    /// A pill under a black menu bar repeats the space above it.
    private(set) var automaticBarGap = NotchSectionBar.standardGap
    /// The space one sees between the island and its bar.
    var barGap: CGFloat { chosenBarGap ?? automaticBarGap }
    /// The same from the edge of the island's surface, which a capsule is
    /// drawn a little inside of.
    var barOffset: CGFloat { max(0, barGap - (floatingGap ?? 0)) }
    /// What the window keeps under the island for the bar and its hover margin.
    var barReserve: CGFloat { barOffset + NotchSectionBar.height + NotchSectionBar.hoverMargin }
    /// The open island's row ends with its pin and settings on every page.
    var showsIslandMarks = false
    var requiresFullWidthHeader = false
    /// What the open page puts in the island's top row.
    var pageTop: NotchPageTop = .row
    /// The width the open page reads best at, inside a preset's width,
    /// which stays the limit; nil takes all of it, as lists do. A width set
    /// by hand is the island's on every page.
    var pageContentWidth: CGFloat? = nil
    /// How much wider than usual the island is while a long text needs it.
    var widening: CGFloat = 1
    static let textGrowth: CGFloat = 1.5
    /// Nothing floating beside the island leads to its sections, so the
    /// open page's row starts with the island's own button for them.
    var sectionsButtonInRow = false
    /// The 28-point controls a page that wraps the camera hands the row,
    /// as the player's lyrics and queue toggles while a song plays.
    var pageTrailingControls = 0
    private var allowsActivityFooter = true
    private var minimumCompactWidth: CGFloat = 0
    /// Narrower wings than this are dropped rather than drawn cramped.
    private var minimumWing: CGFloat = 44

    init(screen: CGRect, safeAreaTop: CGFloat, cameraWidth: CGFloat, layout: NotchSize = .compact,
         menuBarHeight: CGFloat = 24, compactSideRoom: CGFloat? = nil,
         customWidth: Double = NotchSize.defaultWidth, customHeight: Double = NotchSize.defaultHeight,
         cameraFit: NotchCameraFit = .zero, silhouette: NotchSilhouette = .notch, capsuleFit: NotchCapsuleFit = .zero,
         hideMenuBarGap: Bool = false, outline: Bool = false, barEdge: CGFloat = 0,
         proXDR: NotchProXDRFit? = nil) {
        self.screen = screen
        self.layout = layout
        self.customWidth = NotchSize.clamped(customWidth, to: NotchSize.widthRange, fallback: NotchSize.defaultWidth)
        self.customHeight = NotchSize.clamped(customHeight, to: NotchSize.heightRange, fallback: NotchSize.defaultHeight)
        let barHeight = menuBarHeight.isFinite ? min(64, max(16, menuBarHeight)) : 24
        // Pro XDR floats a pill below the bar, clear of any camera.
        isNotched = proXDR == nil && safeAreaTop.isFinite && safeAreaTop > 0 && cameraWidth.isFinite && cameraWidth > 0
        // Only a physical camera has an outline to match; a simulated one follows the bar.
        let fit = isNotched ? cameraFit : .zero
        // A capsule replaces only a simulated cutout. It is as wide as the
        // cutout of the bar it sits in with its usual margins, so a bar hidden
        // on one display and shown on another draws the same capsule on both.
        let gap: CGFloat? = !isNotched && (silhouette == .capsule || proXDR != nil)
            ? NotchLayout.capsuleGap(barHeight: barHeight) : nil
        floatingGap = gap
        // A fitted capsule grows from its top edge, keeping its margins.
        let capsuleFit = gap == nil ? NotchCapsuleFit.zero : capsuleFit
        let fitWidth = proXDR?.width ?? capsuleFit.width
        let fitHeight = proXDR?.height ?? capsuleFit.height
        if let proXDR {
            // Below the whole black bar, camera housing included.
            let bar = max(safeAreaTop.isFinite ? safeAreaTop : 0, barHeight)
            floatingDrop = bar + NotchProXDRFit.standardGap + proXDR.drop
            automaticBarGap = NotchProXDRFit.standardGap + proXDR.drop + (gap ?? 0)
        } else {
            floatingDrop = capsuleFit.drop
        }
        capsuleWidthFit = fitWidth
        narrowPill = proXDR != nil
        // The bar ends in a hairline, `barEdge` thick, that reads as its edge:
        // the capsule's margin below is measured from it, as the one above is
        // from the top of the display, so the capsule shows centred in the
        // bar. Its width keeps following the whole bar.
        let edge = barEdge.isFinite ? min(max(0, barEdge), 1) : 0
        let fullStrip = gap.map { max(barHeight + fitHeight, $0 * 2 + 12) }
        let stripHeight = gap.map { max(barHeight - edge + fitHeight, $0 * 2 + 12) } ?? barHeight
        let profileHeight = gap.flatMap { gap in fullStrip.map { $0 - (gap - NotchLayout.capsuleMargin) * 2 } }
            ?? barHeight
        // A capsule's camera is only the room it keeps, on whole points.
        let simulated = 180 * profileHeight / 32
        // A simulated cutout sits on the menu bar, where its outline already shows.
        let room = isNotched && outline ? NotchLayout.outlineWidth : 0
        outlineRoom = room
        self.cameraWidth = min(isNotched ? max(0, cameraWidth + fit.width + room * 2)
                               : gap == nil ? simulated : max(40, (simulated + fitWidth).rounded()),
                               screen.width * 0.7)
        if isNotched {
            // The menu bar can extend slightly below the camera's safe area.
            // Optionally cover its full height before applying a manual fit.
            let baseHeight = hideMenuBarGap ? max(safeAreaTop, barHeight) : safeAreaTop
            cameraHeight = min(max(0, baseHeight + fit.height + room), 64)
        } else {
            cameraHeight = stripHeight
        }
        self.menuBarHeight = max(cameraHeight, barHeight)
        self.compactSideRoom = compactSideRoom
    }

    /// The island floats in the menu bar instead of hanging from the top edge.
    var floats: Bool { floatingGap != nil }

    func hasSameMenuBar(as other: NotchGeometry) -> Bool {
        screen == other.screen && cameraWidth == other.cameraWidth
            && menuBarHeight == other.menuBarHeight && isNotched == other.isNotched
    }

    /// Below a camera, or below the space it would take. A capsule has
    /// neither, so what it shows keeps even margins inside it.
    var safeContentTop: CGFloat { floats ? NotchLayout.bottomInset : cameraHeight + 10 }
    /// The top row wraps the camera, a page's own controls on either side,
    /// when each side keeps its wing: 100 points, which the compact preset
    /// leaves, or the player's cover. Narrower layouts keep a full row below
    /// the camera.
    var headerCameraGap: CGFloat {
        isNotched && !requiresFullWidthHeader && contentWidth >= cameraWidth + pageBandSide * 2 ? cameraWidth : 0
    }
    /// What each side of the camera keeps for the page's row.
    var pageBandSide: CGFloat { pageTop == .wrapsCamera ? NotchLayout.musicBandSide : NotchLayout.rowBandSide }
    /// The sections button leads the row, unless the page lays out its
    /// leading side itself, as the player does: the row then ends with it.
    var rowShowsSectionsButton: Bool { sectionsButtonInRow && pageTop != .wrapsCamera }
    var sectionsButtonEndsRow: Bool { sectionsButtonInRow && pageTop == .wrapsCamera }
    /// The page's controls and then the button, each control taking the
    /// button's room.
    var trailingSectionsRoom: CGFloat { CGFloat(pageTrailingControls) * NotchBand.sectionsButtonRoom + 28 }

    /// The island opened on `module` at rest: the page's top row and the
    /// width it reads best at, with the sections button where nothing
    /// floating beside the island offers them.
    func page(_ module: NotchModule, controls: [NotchControlItem], sectionsButton: Bool) -> NotchGeometry {
        var result = self
        result.pageTop = module.pageTop
        result.pageContentWidth = NotchLayout.pageContentWidth
        result.sectionsButtonInRow = sectionsButton
        return result
    }
    /// A capsule's row keeps clear of its rounded top corners, its 28-point
    /// buttons as far from the top edge as the page is from the bottom. A
    /// page with no row starts as far from the top as it ends from the bottom.
    var headerTopInset: CGFloat {
        if isNotched, !floats { return headerCameraGap > 0 ? 0 : safeContentTop }
        guard headerRowHeight > 0 else { return NotchLayout.bottomInset }
        return floats ? NotchLayout.bottomInset - (NotchLayout.headerHeight - 28) / 2 : 0
    }
    /// The row beside a camera is there whatever the page, as the camera is;
    /// elsewhere only a page with something to put in it has one, or a page
    /// the row has to lead to the sections from.
    var headerRowHeight: CGFloat {
        if headerCameraGap > 0 { return max(cameraHeight, NotchLayout.headerHeight) }
        return pageTop == .row || rowShowsSectionsButton || (showsIslandMarks && pageTop != .wrapsCamera) ? NotchLayout.headerHeight : 0
    }
    /// From the top of the island to the top of the page. A page that wraps
    /// the camera starts with the row and lays out its leading side itself.
    var pageTopInset: CGFloat {
        guard pageTop != .wrapsCamera, headerRowHeight > 0 else { return headerTopInset }
        return headerTopInset + headerRowHeight + NotchLayout.spacing
    }
    var headerChromeHeight: CGFloat { pageTopInset - headerTopInset + NotchLayout.bottomInset }
    /// One row beside the camera, including menu-bar coverage when enabled.
    var stripHeight: CGFloat { cameraHeight }
    /// What a strip shows inside: all of it, or the capsule within its margins.
    var stripBodyHeight: CGFloat { max(0, stripHeight - (floatingGap ?? 0) * 2) }
    func activationArea(in size: CGSize, hasHeader: Bool, compactActivity: Bool, expandedHeader: Bool = false) -> CGRect {
        // Open, only the camera toggles the island: beside it the row holds
        // the page's controls. A row below the camera leaves the strip above
        // it, and an island without a camera has nothing to toggle from.
        if expandedHeader, headerCameraGap > 0 || !isNotched || floats {
            return CGRect(x: (size.width - headerCameraGap) / 2, y: 0,
                          width: headerCameraGap, height: min(cameraHeight, size.height))
        }
        // A capsule has no camera to toggle from: all of it opens the island.
        let width = compactActivity && !floats ? cameraWidth : size.width
        let height = hasHeader ? min(safeContentTop, size.height)
            : compactActivity && compactActivityUsesFooter ? compactActivityTopPadding : size.height
        return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: height)
    }

    var restingWingWidth: CGFloat {
        let available = min(44, max(0, compactSideRoom ?? 0)).rounded(.down)
        return available >= 44 ? available : 0
    }
    var collapsed: CGSize {
        CGSize(width: min(screen.width - 24, cameraWidth + restingWingWidth * 2), height: stripHeight)
    }
    func restingSize(showsContent: Bool) -> CGSize {
        if showsContent { return collapsed }
        // Bare, a capsule is shorter than the gap between an activity's
        // wings, closer to the phone's proportions, and on whole points,
        // as the window around it is.
        guard floats else { return CGSize(width: cameraWidth, height: cameraHeight) }
        let shoulders = NotchLayout.shoulder(height: stripHeight) * 2
        let capsule = max(NotchLayout.capsuleRestingAspect * stripBodyHeight + capsuleWidthFit,
                          stripBodyHeight * (narrowPill ? 1.25 : 2))
        return CGSize(width: min(cameraWidth, (capsule + shoulders).rounded()), height: cameraHeight)
    }
    /// Full screen and the Lock Screen remove outline clearance while keeping
    /// the chosen menu-bar coverage and manual fit.
    var bareCutout: CGSize {
        let resting = restingSize(showsContent: false)
        return CGSize(width: max(0, resting.width - outlineRoom * 2), height: max(0, resting.height - outlineRoom))
    }
    /// Music remains one row high, with the physical camera between its wings.
    /// Insufficient menu space hides the wings instead of growing below the camera.
    /// Beside a physical camera each wing is just wide enough for the cover or
    /// the bars, kept as far from the strip's end as from its top and bottom.
    var compactMusicGeometry: NotchGeometry {
        var compact = self
        compact.allowsActivityFooter = false
        let room = compactSideRoom ?? 0
        let wing = isNotched ? compact.compactMusicContentWing : 44
        compact.compactSideRoom = room.isFinite && room >= wing ? min(isNotched ? wing : 56, room) : 0
        compact.minimumWing = wing
        return compact
    }
    /// The Lock Screen keeps no menus beside the camera, so its island always
    /// takes the wings the music strip fits to the cover and the bars.
    var lockScreenMusicGeometry: NotchGeometry {
        var unobstructed = self
        unobstructed.compactSideRoom = screen.width
        return unobstructed.compactMusicGeometry
    }
    /// The cover takes the strip's height less an even gap above and below.
    var compactMusicArtworkSide: CGFloat {
        max(0, min(26, compactActivityContentHeight - NotchLayout.compactEdgeGap * 2))
    }
    /// A cover that fills the strip keeps the same gap from its end as from
    /// its top and bottom, and its corners share a centre with the strip's
    /// lower corners, so both curves run parallel. A cover well short of a
    /// tall strip keeps the usual edge gap and a tile's own corners.
    private var compactMusicArtworkFills: Bool {
        compactActivityContentHeight - compactMusicArtworkSide <= NotchLayout.compactEdgeGap * 4
    }
    var compactMusicArtworkRadius: CGFloat {
        let side = compactMusicArtworkSide
        guard compactMusicArtworkFills else { return side * 0.28 }
        let concentric = NotchLayout.surfaceRadius(height: compactActivitySize.height)
            - (compactActivityContentHeight - side) / 2
        return min(side / 2, max(side * 0.2, concentric))
    }
    var compactMusicArtworkInset: CGFloat {
        let gap = compactMusicArtworkFills ? (compactActivityContentHeight - compactMusicArtworkSide) / 2
            : NotchLayout.compactEdgeGap
        return compactActivityEdgeInset(boxHeight: compactMusicArtworkSide, radius: compactMusicArtworkRadius, gap: gap)
    }
    var compactMusicBarHeight: CGFloat {
        min(16, max(6, compactActivityContentHeight - NotchLayout.compactEdgeGap * 2))
    }
    var compactMusicBarsInset: CGFloat {
        compactActivityEdgeInset(boxHeight: compactMusicBarHeight, radius: NotchLayout.compactMusicBarWidth / 2)
    }
    private var compactMusicContentWing: CGFloat {
        max(compactMusicArtworkInset + compactMusicArtworkSide,
            compactMusicBarsInset + NotchLayout.compactMusicBarsWidth).rounded(.up)
    }
    var musicCameraGap: CGFloat { cameraWidth }
    var compactMusicLabelInset: CGFloat {
        let height = compactActivityContentHeight
        let shoulder = NotchLayout.shoulder(height: height)
        let bottom = NotchLayout.surfaceRadius(height: height)
        // Wings normally provide this room. When menus hide them, the center
        // text must also clear the silhouette's shoulders and bottom corners.
        return max(4, shoulder + bottom + 4 - compactActivityWingWidth)
    }
    /// Both timer wings take the width the wider side needs, so a short
    /// reading leaves no band of empty black at the ends. A download beside
    /// the clock keeps room for its percentage.
    func compactTimerGeometry(showsDownloads: Bool,
                              wing fitted: CGFloat = NotchTimerSupport.stripWingRange.upperBound) -> NotchGeometry {
        var compact = self
        let room = compactSideRoom ?? 0
        let range = NotchTimerSupport.stripWingRange
        let wing = showsDownloads ? 80 : min(range.upperBound, max(range.lowerBound, fitted.isFinite ? fitted.rounded(.up) : 0))
        compact.compactSideRoom = room.isFinite && room >= 64 ? min(wing, room) : 0
        // A wider simulated camera must not consume the timer's text budget.
        compact.minimumCompactWidth = cameraWidth + wing * 2
        // Menu changes, including full-screen transitions, must not push the
        // timer below the camera. Its expanded view remains available by click.
        compact.allowsActivityFooter = false
        return compact
    }
    /// A download keeps its arrow and progress beside the camera. Where the
    /// menus leave room, its name can take a wider wing without a fixed band.
    func compactDownloadGeometry(wing: CGFloat = 56) -> NotchGeometry {
        var compact = self
        let room = compactSideRoom ?? 0
        compact.compactSideRoom = room.isFinite && room >= 44 ? min(wing, room) : 0
        compact.minimumCompactWidth = cameraWidth + wing * 2
        return compact
    }
    static let calendarWingRange: ClosedRange<CGFloat> = 72...120
    /// Give the title useful space beside the camera, as wide as the title or
    /// the clock needs, so neither wing ends in a band of empty black. When
    /// menus leave less than a readable wing, a physical notch uses one row
    /// below the camera. Paired with another activity, the wings hold no
    /// title, only the event's clock and the other's mark, so they fit those
    /// as a timer's pair does instead of keeping a title's minimum.
    var compactCalendarGeometry: NotchGeometry { compactCalendarGeometry(wing: Self.calendarWingRange.upperBound) }
    func compactCalendarGeometry(wing: CGFloat, paired: Bool = false) -> NotchGeometry {
        var compact = self
        let room = compactSideRoom ?? 0
        let range = Self.calendarWingRange
        let lowest = paired ? NotchTimerSupport.stripWingRange.lowerBound : range.lowerBound
        let fitted = min(range.upperBound, max(lowest, wing.isFinite ? wing.rounded(.up) : 0))
        // The narrowest wing still drawn: a readable title, or a whole pair.
        let readable = min(fitted, range.lowerBound)
        compact.compactSideRoom = room.isFinite && room >= readable ? min(fitted, room) : 0
        compact.minimumCompactWidth = cameraWidth + fitted * 2
        compact.minimumWing = readable
        return compact
    }
    var musicStrip: CGSize {
        let preferred = min(max(layout == .spacious ? 520 : 440, cameraWidth + 88, minimumCompactWidth), screen.width - 24)
        let measuredRoom = compactSideRoom ?? 0
        let room = measuredRoom.isFinite ? max(0, measuredRoom).rounded(.down) : 0
        let wings = min(max(0, preferred - cameraWidth), room * 2)
        return CGSize(width: cameraWidth + (wings >= minimumWing * 2 ? wings : 0), height: stripHeight)
    }
    var musicWingWidth: CGFloat { max(0, (musicStrip.width - musicCameraGap) / 2) }

    /// Only a physical camera may need a footer. A simulated cutout and all
    /// of its compact activity stay within the real menu bar's height.
    var compactActivityUsesFooter: Bool { isNotched && allowsActivityFooter && musicWingWidth < 44 }
    var compactActivityContentHeight: CGFloat { compactActivityUsesFooter ? 32 : stripHeight }
    var compactActivityTopPadding: CGFloat { compactActivityUsesFooter ? stripHeight : 0 }
    var compactActivityHorizontalPadding: CGFloat { compactActivityUsesFooter ? 4 : 0 }
    var compactActivityCameraGap: CGFloat { compactActivityUsesFooter ? 0 : musicCameraGap }
    var compactActivitySize: CGSize {
        compactActivityUsesFooter
            ? CGSize(width: cameraWidth, height: compactActivityTopPadding + compactActivityContentHeight)
            : musicStrip
    }
    var compactActivityWingWidth: CGFloat {
        max(0, (compactActivitySize.width - compactActivityCameraGap - compactActivityHorizontalPadding * 2) / 2)
    }
    /// Where the silhouette's straight edge sits, once its shoulder has flared.
    var compactActivityShoulder: CGFloat {
        NotchLayout.shoulder(height: compactActivitySize.height)
    }
    /// Inset that keeps a vertically centred box of `boxHeight`, itself rounded
    /// by `radius`, an even `gap` away from the strip's silhouette.
    /// A strip is barely taller than its corners, so its lower half is one long
    /// arc: padding measured against the straight edge still leaves artwork and
    /// meters grazing the curve. Push the box in until its own corner keeps the
    /// same distance from the arc that its top keeps from the shoulder.
    func compactActivityEdgeInset(boxHeight: CGFloat, radius: CGFloat,
                                  gap: CGFloat = NotchLayout.compactEdgeGap) -> CGFloat {
        let shoulder = compactActivityShoulder
        let corner = min(NotchLayout.surfaceRadius(height: compactActivitySize.height),
                         (compactActivitySize.width - shoulder * 2) / 2)
        let flat = shoulder + gap - compactActivityHorizontalPadding
        let below = (compactActivityContentHeight - boxHeight) / 2
        // Both corner centres, grown by the gap, decide the horizontal offset.
        let reach = corner - radius - gap
        let drop = corner - radius - below
        guard reach > 0, drop > 0 else { return max(0, flat) }
        let span = reach > drop ? (reach * reach - drop * drop).squareRoot() : 0
        return max(0, flat, shoulder + corner - radius - span - compactActivityHorizontalPadding)
    }
    var notice: CGSize {
        noticeSize(wingWidth: 80)
    }
    var noticeCameraGap: CGFloat { cameraWidth }

    func noticeSize(wingWidth: CGFloat) -> CGSize {
        CGSize(width: min(screen.width - 24, noticeCameraGap + wingWidth * 2), height: stripHeight)
    }

    func noticeWingWidth(preferred: CGFloat) -> CGFloat {
        max(0, (noticeSize(wingWidth: preferred).width - noticeCameraGap) / 2)
    }

    /// Each side as wide as it asks, short of the display's edge.
    func noticeWings(_ preferred: NotchNoticeWings) -> NotchNoticeWings {
        NotchNoticeWings(leading: noticeWingWidth(preferred: preferred.leading),
                         trailing: noticeWingWidth(preferred: preferred.trailing))
    }

    func noticeSize(wings preferred: NotchNoticeWings) -> CGSize {
        let wings = noticeWings(preferred)
        return CGSize(width: noticeCameraGap + wings.leading + wings.trailing, height: stripHeight)
    }

    /// How far a notice's centre sits from the camera's, toward its wider side.
    func noticeShift(_ preferred: NotchNoticeWings) -> CGFloat {
        let wings = noticeWings(preferred)
        return (wings.trailing - wings.leading) / 2
    }
    /// A held notification opens as a card about as wide as a native banner,
    /// never wider than the island itself.
    var notificationPreviewWidth: CGFloat { min(max(400, cameraWidth + 200), expandedWidth) }
    var notificationPreviewContentWidth: CGFloat {
        max(0, notificationPreviewWidth - NotchLayout.horizontalInset * 2)
    }
    func notificationPreviewSize(contentHeight: CGFloat) -> CGSize {
        let height = safeContentTop + max(0, contentHeight) + NotchLayout.bottomInset
        return CGSize(width: notificationPreviewWidth, height: min(height, screen.height - 48))
    }
    var peek: CGSize {
        CGSize(width: min(screen.width - 24, max(cameraWidth + 110, 340)), height: safeContentTop + 52)
    }
    var expanded: CGSize { expandedSize(module: .controls) }
    var expandedWidth: CGFloat {
        let chosen = NotchLayout.preferredWidth(layout, custom: customWidth)
        // Under a preset, a page with a width of its own takes no more, still
        // wrapping the camera with its row where the chosen width would have.
        // Each side keeps its room for the page's controls past the sections
        // button, as the camera's sides are as wide as each other. A row that
        // ends with the button grows only when the page's controls leave it
        // no room and the chosen width holds both; otherwise the page shows
        // it. A width set by hand is the island's on every page, so making it
        // wider makes the player and the home page wider too.
        var wing = NotchLayout.rowBandSide + (rowShowsSectionsButton ? NotchBand.sectionsButtonRoom : 0)
        var ending = max(wing, trailingSectionsRoom + NotchBand.cameraClearance)
        if showsIslandMarks { wing += NotchBand.islandMarksRoom; ending += NotchBand.islandMarksRoom }
        if sectionsButtonEndsRow, cameraWidth + ending * 2 + NotchLayout.horizontalInset * 2 <= chosen { wing = ending }
        let preferred = layout == .custom ? chosen : pageContentWidth.map { natural in
            min(chosen, max(natural, isNotched ? cameraWidth + wing * 2 : 0) + NotchLayout.horizontalInset * 2)
        } ?? chosen
        // With the bar under it, a preset opens a little wider than its page asks.
        let aroundBar = sectionBar.map { $0.islandWidth + NotchLayout.shoulder * 2 } ?? 0
        // Beside a camera the pin and settings need their side whatever the page asks.
        let aroundMarks = isNotched && showsIslandMarks && layout != .custom
            ? cameraWidth + (NotchLayout.rowBandSide + NotchBand.islandMarksRoom) * 2 + NotchLayout.horizontalInset * 2 : 0
        return min(max(preferred + (sectionBar != nil && layout != .custom ? 24 : 0), cameraWidth + 36, aroundBar, aroundMarks) * widening, screen.width - 48)
    }
    var contentWidth: CGFloat { max(0, expandedWidth - NotchLayout.horizontalInset * 2) }
    /// Content height available before a page needs to scroll.
    var contentBudget: CGFloat {
        switch layout {
        case .compact: return NotchLayout.compactContentHeight
        case .spacious: return NotchLayout.spaciousContentHeight
        case .custom: return max(0, customHeight - headerTopInset - headerChromeHeight)
        }
    }
    /// Room a vertical surface gets: the budget, or a readable page where a
    /// preset's strip would leave it a few lines.
    var pageBudget: CGFloat { layout == .custom ? contentBudget : max(contentBudget, NotchLayout.pageContentHeight) }
    /// Lyrics and the queue open below the player; custom heights keep them
    /// within the chosen limit and the page swaps the player out instead.
    var musicExtrasHeight: CGFloat { layout == .custom ? min(216, contentBudget) : 216 }
    /// The camera's row the player starts with, which its cover tucks into;
    /// none where the island has no room beside a camera.
    var musicBandHeight: CGFloat { headerCameraGap > 0 ? headerRowHeight : 0 }
    /// The player's height at rest. The island keeps this room for it, and
    /// the page holds it there while lyrics or the queue grow the island.
    var musicPlayerHeight: CGFloat { NotchLayout.musicPlayerHeight(band: musicBandHeight) }

    /// The page height that makes the island as tall as the player's.
    var playerPageHeight: CGFloat {
        var player = self
        player.pageTop = .wrapsCamera
        return max(0, player.headerTopInset + player.headerChromeHeight + player.musicPlayerHeight - headerTopInset - headerChromeHeight)
    }

    func expandedSize(module: NotchModule, detail: Bool = false, panel: Bool = false,
                      shortcutCount: Int = 4,
                      sliderCount: Int = 2, musicHasContent: Bool = true,
                      musicExtraHeight: CGFloat = 0,
                      capturePreviewHeight: CGFloat? = nil,
                      timerHasSession: Bool = false, timerMode: NotchTimerMode = .timer, timerBreath: Bool = false,
                      downloadsHeight: CGFloat? = nil,
                      calendarHeight: CGFloat? = nil,
                      jarvisHeight: CGFloat? = nil) -> CGSize {
        let budget = contentBudget
        // The compact island keeps the player's height on every page; the
        // spacious one gives lists more room.
        let shape = layout == .custom ? 0 : min(budget, playerPageHeight)
        let list = layout == .compact ? shape : budget
        let showsCapturePreview = module == .captures && !detail && capturePreviewHeight != nil
        let contentHeight: CGFloat
        if detail || panel {
            contentHeight = pageBudget
        } else if showsCapturePreview {
            contentHeight = max(0, capturePreviewHeight ?? 0) + 4
        } else {
            switch module {
            case .controls:
                // The levels sit in the top row; only playback, the shortcuts
                // and the levels a camera's row cannot split evenly make the page.
                // Those keep a row below the camera's that a preset adds to
                // the island, as it adds the top row, rather than taking it
                // from the cards and the rail; a custom height holds them all.
                let levels = max(0, sliderCount)
                let band = NotchBand(geometry: self, contentWidth: contentWidth)
                let levelRow = NotchLayout.bandLevelCount(levels, band: band) < levels
                let room = budget + (levelRow && layout != .custom ? NotchLayout.levelRowHeight + NotchLayout.rowSpacing : 0)
                let home = NotchLayout.controls(levelRow: levelRow,
                                                shortcutCount: max(0, shortcutCount), width: contentWidth, height: room)
                let empty = sliderCount <= 0 && shortcutCount <= 0
                contentHeight = max(shape, min(room, empty ? NotchLayout.emptyHeight : home.height))
            case .music:
                let player = NotchLayout.musicPlayerHeight(band: musicBandHeight, playing: musicHasContent)
                contentHeight = min(budget, player) + max(0, musicExtraHeight)
            case .timer:
                contentHeight = max(shape, min(budget, NotchLayout.timer(mode: timerMode, hasSession: timerHasSession, height: budget, breath: timerBreath)))
            // Lists and previews fill the chosen content budget.
            case .downloads, .calendar:
                // Glass build: never shorter than the preset, taller when the
                // chosen number of cards needs it, up to 60% of the display.
                if let wanted = module == .downloads ? downloadsHeight : calendarHeight {
                    let limit = max(budget, screen.height * 0.6 - headerTopInset - headerChromeHeight)
                    contentHeight = max(list, min(wanted, limit))
                } else {
                    contentHeight = list
                }
            case .jarvis:
                // A long text makes the island taller, up to half as tall again.
                contentHeight = jarvisHeight.map { max(list, min($0, Self.grownPage(list, chrome: headerTopInset + headerChromeHeight))) } ?? list
            case .clipboard, .captures, .files, .notifications:
                contentHeight = list
            }
        }
        var preferredHeight = headerTopInset + headerChromeHeight + contentHeight
        // That text is there for a moment, so a chosen height does not hold it back.
        let holdsText = module == .jarvis && !detail && !panel && jarvisHeight != nil
        if layout == .custom, !holdsText { preferredHeight = min(preferredHeight, customHeight) }
        return CGSize(width: expandedWidth,
                      height: min(preferredHeight, screen.height - 48 - barBottomInset))
    }

    /// The page height once the whole island is `textGrowth` times as tall.
    static func grownPage(_ page: CGFloat, chrome: CGFloat) -> CGFloat { (page + chrome) * textGrowth - chrome }

    /// Wider as well once the taller island does not hold the text.
    mutating func widen(forText wanted: CGFloat) {
        let chrome = headerTopInset + headerChromeHeight
        let page = expandedSize(module: .jarvis).height - chrome
        if wanted > Self.grownPage(page, chrome: chrome) { widening = Self.textGrowth }
    }

    /// Leave room for the row indicator without narrowing the tiles below
    /// their readable width. Keyboard navigation uses these same columns.
    var sectionColumns: Int {
        NotchLayout.railCapacity(width: contentWidth - NotchLayout.sectionIndicatorWidth, itemWidth: NotchLayout.sectionTileWidth,
                                 spacing: NotchLayout.sectionSpacing)
    }

    /// Visible rows. The gallery is a page like the app panel, so a preset
    /// shows three rows before any row has to step in; the rest step in whole.
    func sectionRows(count: Int) -> Int {
        NotchLayout.railRows(count: count,
                             perRow: sectionColumns,
                             rowHeight: NotchLayout.sectionTileHeight, spacing: NotchLayout.sectionSpacing, height: pageBudget)
    }

    func sectionPickerSize(count: Int) -> CGSize {
        let content = min(pageBudget, count == 0 ? NotchLayout.emptyHeight
            : NotchLayout.railHeight(rows: sectionRows(count: count), rowHeight: NotchLayout.sectionTileHeight, spacing: NotchLayout.sectionSpacing))
        let desiredHeight = headerTopInset + headerChromeHeight + content
        return CGSize(width: expandedWidth, height: min(desiredHeight, screen.height - 48 - barBottomInset))
    }

    func contentSize(for size: CGSize) -> CGSize {
        CGSize(width: max(0, size.width - NotchLayout.horizontalInset * 2),
               height: max(0, size.height - headerTopInset - headerChromeHeight))
    }
    var appPanelSize: CGSize { contentSize(for: expandedSize(module: .controls, panel: true)) }
    func frame(for size: CGSize) -> CGRect {
        CGRect(x: screen.midX + surfaceShift - size.width / 2,
               y: screen.maxY - floatingDrop - size.height,
               width: size.width, height: size.height)
    }

    func contains(_ point: CGPoint, in size: CGSize) -> Bool {
        let frame = self.frame(for: size)
        // Match the flipped native view: the top edge belongs to the island.
        return CGRect(origin: .zero, size: size).contains(
            CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y))
    }
}

struct NotchSessionState {
    var locked = false
    var sleeping = false
    var displaysSleeping = false
    var onConsole = true
    /// Only the lock screen gives way to a screen saver, which it would
    /// otherwise float over; the island keeps its own rules.
    var screenSaverRunning = false
    var canRunTimer: Bool { !locked && !sleeping && onConsole }
    var canPresent: Bool { canRunTimer && !displaysSleeping }
    /// The lock screen itself is on screen, awake and in front of this user.
    var showsLockScreen: Bool { locked && !sleeping && onConsole && !displaysSleeping && !screenSaverRunning }
    /// Someone is at the Mac to hear it lock or unlock, rather than closing
    /// the lid or leaving it to a screen saver or to fall asleep.
    var hearsLockChange: Bool { !sleeping && onConsole && !displaysSleeping && !screenSaverRunning }
}

/// Reserve enough backing space for both ends. The visible silhouette moves
/// inside it; the native window only shrinks after the transition finishes.
///
/// Each side follows its own spring, as the phone's island does. Growing, the
/// island drops a little ahead of widening and passes its size before it
/// settles; shrinking, it pulls up ahead of narrowing and never passes its
/// target, which for a resting island is the camera it hugs.
enum NotchMotion {
    /// Departing content has faded out by 0.16 s; the view then swaps it for
    /// the next content, which fades in once the swap is on screen.
    static let departureHidden: TimeInterval = 0.2

    struct Spring: Equatable {
        /// Perceptual duration and bounce, as SwiftUI and Core Animation define them.
        var duration: TimeInterval
        var bounce: Double

        /// Progress from rest at 0 toward 1.
        func progress(at time: TimeInterval) -> Double {
            guard time > 0 else { return 0 }
            let natural = 2 * Double.pi / duration
            let damping = 1 - bounce
            if damping >= 1 { return 1 - exp(-natural * time) * (1 + natural * time) }
            let damped = natural * (1 - damping * damping).squareRoot()
            return 1 - exp(-damping * natural * time)
                * (cos(damped * time) + damping * natural / damped * sin(damped * time))
        }

        /// How far past the target the spring swings, as a share of its travel.
        var overshoot: Double {
            guard bounce > 0 else { return 0 }
            let damping = 1 - bounce
            return exp(-Double.pi * damping / (1 - damping * damping).squareRoot())
        }

        /// This spring, with only as much bounce as keeps the swing within `limit` points.
        func limited(travel: CGFloat, limit: CGFloat) -> Spring {
            guard bounce > 0, travel > 0, Double(travel) * overshoot > Double(limit) else { return self }
            let share = log(Double(max(limit, 0.01) / travel))
            return Spring(duration: duration, bounce: 1 + share / (Double.pi * Double.pi + share * share).squareRoot())
        }
    }

    static let growingWidth = Spring(duration: 0.44, bounce: 0.25)
    static let growingHeight = Spring(duration: 0.38, bounce: 0.22)
    static let shrinkingWidth = Spring(duration: 0.30, bounce: 0)
    static let shrinkingHeight = Spring(duration: 0.26, bounce: 0)
    /// A strip that stays on screen and only fits a new reading, as a level
    /// passing 99% or 9%, eases to its width without a swing, either way.
    static let steadyWidth = Spring(duration: 0.5, bounce: 0)
    /// The farthest a side may pass its target. The display always keeps at
    /// least this much free around the island and its floating controls.
    static let overshootLimit: CGFloat = 12
    /// Sides closer than this to their targets read as settled.
    static let settledDistance: CGFloat = 0.5

    static func spring(from: CGFloat, to: CGFloat, width: Bool, steady: Bool = false) -> Spring {
        if steady && width { return steadyWidth }
        let spring = to > from ? (width ? growingWidth : growingHeight) : (width ? shrinkingWidth : shrinkingHeight)
        return spring.limited(travel: abs(to - from), limit: overshootLimit)
    }

    /// The perceptual duration of the slower side that moves.
    static func duration(from: CGSize, to: CGSize) -> TimeInterval {
        var durations: [TimeInterval] = []
        if from.width != to.width { durations.append(spring(from: from.width, to: to.width, width: true).duration) }
        if from.height != to.height { durations.append(spring(from: from.height, to: to.height, width: false).duration) }
        return durations.max() ?? growingWidth.duration
    }

    static func size(at time: TimeInterval, from: CGSize, to: CGSize, steady: Bool = false) -> CGSize {
        func side(_ start: CGFloat, _ end: CGFloat, width: Bool) -> CGFloat {
            guard start != end else { return end }
            let spring = spring(from: start, to: end, width: width, steady: steady)
            return max(0, start + (end - start) * CGFloat(spring.progress(at: time)))
        }
        return CGSize(width: side(from.width, to.width, width: true), height: side(from.height, to.height, width: false))
    }

    /// When every side that moves first comes within 1% of its travel from
    /// its target: the island has arrived, though it may still swing.
    static func arrivalTime(from: CGSize, to: CGSize) -> TimeInterval {
        let sides = [(from.width, to.width, true), (from.height, to.height, false)].filter { $0.0 != $0.1 }
        let step = 1.0 / 240
        var time = step
        while time < 2, !sides.allSatisfy({ spring(from: $0.0, to: $0.1, width: $0.2).progress(at: time) >= 0.99 }) {
            time += step
        }
        return sides.isEmpty ? 0 : time
    }

    /// When the size and centre stay within `settledDistance` of their targets for good.
    static func settlingTime(from: CGSize, to: CGSize, steady: Bool = false, offset startOffset: CGFloat = 0) -> TimeInterval {
        let step = 1.0 / 240
        var settled = step
        var time = step
        while time < 2 {
            let size = size(at: time, from: from, to: to, steady: steady)
            let offset = offset(at: time, from: from, to: to, start: startOffset, steady: steady)
            if abs(size.width - to.width) > settledDistance || abs(size.height - to.height) > settledDistance
                || abs(offset) > settledDistance {
                settled = time + step
            }
            time += step
        }
        return settled
    }

    /// How far a moving island's centre still sits from its new one. It
    /// travels with the width's spring, or eases on its own when two notices
    /// have the same total width but different sides.
    static func offset(at time: TimeInterval, from: CGSize, to: CGSize, start: CGFloat, steady: Bool = false) -> CGFloat {
        guard start != 0 else { return 0 }
        let spring = from.width == to.width ? steadyWidth : spring(from: from.width, to: to.width, width: true, steady: steady)
        return start * CGFloat(1 - spring.progress(at: time))
    }

    /// Sizes at a steady rate, ending exactly at `to`, and where each falls
    /// within the duration, including a centre still on its way there.
    static func frames(from: CGSize, to: CGSize,
                       steady: Bool = false, offset: CGFloat = 0) -> (sizes: [CGSize], keyTimes: [Double], duration: TimeInterval) {
        let duration = settlingTime(from: from, to: to, steady: steady, offset: offset)
        let count = max(1, Int((duration * 120).rounded(.up)))
        let keyTimes = (0...count).map { Double($0) / Double(count) }
        let sizes = keyTimes.map { $0 == 1 ? to : size(at: duration * $0, from: from, to: to, steady: steady) }
        return (sizes, keyTimes, duration)
    }

    /// Whole, equal margins around `size`, so the island keeps its exact
    /// pixels when the window returns to that size; half a point would round
    /// to a one-pixel jump on a standard-resolution display.
    static func reservation(_ reserved: CGSize, centring size: CGSize) -> CGSize {
        CGSize(width: size.width + 2 * max(0, (reserved.width - size.width) / 2).rounded(.up),
               height: max(reserved.height, size.height))
    }

    static func envelope(from: CGSize, to: CGSize) -> CGSize {
        func side(_ start: CGFloat, _ end: CGFloat, width: Bool) -> CGFloat {
            let swing = end > start ? spring(from: start, to: end, width: width).overshoot : 0
            guard swing > 0 else { return max(start, end) }
            return (end + (end - start) * CGFloat(swing)).rounded(.up)
        }
        return CGSize(width: side(from.width, to.width, width: true), height: side(from.height, to.height, width: false))
    }
}

/// A resize in flight, each side a sum of the island's springs from rest: the
/// move it began with, and one more from each moment that side's target moved
/// on the way it was already going. The island then carries on at its speed;
/// started again from rest it stalled halfway, as the Command Bar's island did
/// when its rows arrived while it opened. A motion turning back on either side
/// starts again from where it is drawn, as an interrupted island always has.
struct NotchMotionTimeline: Equatable {
    struct Leg: Equatable {
        var begin: CFTimeInterval
        var from: CGFloat
        var to: CGFloat
    }

    private(set) var width: [Leg]
    private(set) var height: [Leg]
    /// When its latest move began, and the size there.
    private(set) var begin: CFTimeInterval
    private(set) var start: CGSize
    /// A width easing without a swing, and how far the centre still sat from
    /// its new one. A motion with either is never carried on.
    let steady: Bool
    let offset: CGFloat

    init(from: CGSize, to: CGSize, begin: CFTimeInterval, steady: Bool = false, offset: CGFloat = 0) {
        width = [Leg(begin: begin, from: from.width, to: to.width)]
        height = [Leg(begin: begin, from: from.height, to: to.height)]
        self.begin = begin
        start = from
        self.steady = steady
        self.offset = offset
    }

    var target: CGSize { CGSize(width: width.last?.to ?? start.width, height: height.last?.to ?? start.height) }

    func size(at time: CFTimeInterval) -> CGSize {
        CGSize(width: value(of: width, at: time, width: true), height: value(of: height, at: time, width: false))
    }

    func offset(at time: CFTimeInterval) -> CGFloat {
        NotchMotion.offset(at: time - begin, from: start, to: target, start: offset, steady: steady)
    }

    /// The same motion with its latest move beginning at `time`: Core
    /// Animation starts a motion when it reaches the screen, not when it is made.
    func rebased(to time: CFTimeInterval) -> NotchMotionTimeline {
        func moved(_ legs: [Leg]) -> [Leg] {
            legs.map { $0.begin == begin ? Leg(begin: time, from: $0.from, to: $0.to) : $0 }
        }
        var rebased = self
        rebased.width = moved(width)
        rebased.height = moved(height)
        rebased.begin = time
        return rebased
    }

    /// This motion headed for `size` from `time` on, or nil when a side turns
    /// back, or the motion eases without a swing or moves its centre.
    func continued(to size: CGSize, at time: CFTimeInterval) -> NotchMotionTimeline? {
        guard !steady, offset == 0, let width = continued(width, to: size.width, at: time),
              let height = continued(height, to: size.height, at: time) else { return nil }
        var next = self
        next.width = width
        next.height = height
        next.begin = time
        next.start = self.size(at: time)
        return next
    }

    /// Sizes at a steady rate from its latest move until every side stays
    /// within `settledDistance` of its target, ending exactly there.
    func frames() -> (sizes: [CGSize], keyTimes: [Double], duration: TimeInterval) {
        let target = target
        let step = 1.0 / 240
        var duration = step
        var time = step
        while time < 2 {
            let size = size(at: begin + time)
            if abs(size.width - target.width) > NotchMotion.settledDistance
                || abs(size.height - target.height) > NotchMotion.settledDistance {
                duration = time + step
            }
            time += step
        }
        let count = max(1, Int((duration * 120).rounded(.up)))
        let keyTimes = (0...count).map { Double($0) / Double(count) }
        let sizes = keyTimes.map { $0 == 1 ? target : size(at: begin + duration * $0) }
        return (sizes, keyTimes, duration)
    }

    private func value(of legs: [Leg], at time: CFTimeInterval, width: Bool) -> CGFloat {
        guard let first = legs.first, let last = legs.last else { return 0 }
        let value = legs.reduce(first.from) { value, leg in
            guard leg.from != leg.to else { return value }
            let spring = NotchMotion.spring(from: leg.from, to: leg.to, width: width, steady: steady)
            return value + (leg.to - leg.from) * CGFloat(spring.progress(at: time - leg.begin))
        }
        // Swings that happen to coincide still pass the target no further
        // than one does, so the display keeps its free margin.
        return max(0, min(value, max(first.from, last.to) + NotchMotion.overshootLimit))
    }

    private func continued(_ legs: [Leg], to end: CGFloat, at time: CFTimeInterval) -> [Leg]? {
        guard let last = legs.last, end != last.to else { return legs }
        let heading = legs.first { $0.from != $0.to }.map { $0.to - $0.from } ?? 0
        guard heading == 0 || (end > last.to) == (heading > 0) else { return nil }
        return legs + [Leg(begin: time, from: last.to, to: end)]
    }
}

/// How open the glass lip is at each height of a resize. The page leaves the
/// island as soon as it starts closing, so glass closing into a black strip
/// shuts at once: open, the empty glass showed the windows beneath it through
/// the whole collapse. Glass leaving a black strip stays shut until the last
/// stretch, where the page fades in over it. An opening that interrupts a
/// close starts from the openness already on screen.
struct NotchGlassFade: Equatable {
    /// Where the lip is shut, and the height over which it opens from there.
    var solidHeight: CGFloat = 0
    var range: CGFloat = 1

    static let open = NotchGlassFade()
    static let stretch: CGFloat = 48

    func openness(atHeight height: CGFloat) -> CGFloat {
        guard height.isFinite, range > 0 else { return 1 }
        return min(1, max(0, (height - solidHeight) / range))
    }

    /// `current` is the openness on screen at `start`: zero while black.
    static func plan(from start: CGFloat, to end: CGFloat, endsInGlass: Bool, current: CGFloat) -> NotchGlassFade {
        guard start.isFinite, end.isFinite else { return .open }
        let current = min(1, max(0, current.isFinite ? current : 1))
        let travel = abs(end - start)
        if endsInGlass {
            guard end > start, current < 1 else { return .open }
            if current == 0 {
                let range = min(stretch, travel)
                return NotchGlassFade(solidHeight: end - range, range: max(1, range))
            }
            let range = travel / (1 - current)
            return NotchGlassFade(solidHeight: start - current * range, range: max(1, range))
        }
        return NotchGlassFade(solidHeight: max(start, end), range: 1)
    }
}

/// Free room on both sides of the camera, in Cocoa screen coordinates.
/// Unknown/occupied camera space is distinct from a known zero-width wing.
enum NotchMenuBarLayout {
    /// A successful AX read can contain menu items from another display.
    /// Without an item on this display, its menu space remains unknown.
    static func measuredSideRoom(screen: CGRect, cameraWidth: CGFloat, barHeight: CGFloat,
                                 menuItems: [CGRect], statusItems: [CGRect]) -> CGFloat? {
        let bar = CGRect(x: screen.minX, y: screen.maxY - barHeight, width: screen.width, height: barHeight)
        guard menuItems.contains(where: { $0.intersects(bar) }) else { return nil }
        return sideRoom(screen: screen, cameraWidth: cameraWidth, barHeight: barHeight,
                        occupied: menuItems + statusItems)
    }

    static func sideRoom(screen: CGRect, cameraWidth: CGFloat, barHeight: CGFloat,
                         occupied: [CGRect]) -> CGFloat? {
        let bar = CGRect(x: screen.minX, y: screen.maxY - barHeight, width: screen.width, height: barHeight)
        let camera = CGRect(x: screen.midX - cameraWidth / 2, y: bar.minY,
                            width: cameraWidth, height: barHeight)
        var left = screen.minX + 8
        var right = screen.maxX - 8
        for rect in occupied where rect.intersects(bar) {
            guard rect.minX.isFinite, rect.maxX.isFinite, rect.width > 0 else { return nil }
            if rect.intersects(camera) { return nil }
            if rect.maxX <= camera.minX { left = max(left, rect.maxX + 8) }
            if rect.minX >= camera.maxX { right = min(right, rect.minX - 8) }
        }
        return max(0, min(camera.minX - left, right - camera.maxX))
    }
}

/// The black tint over the open island's translucent background, measured in
/// points from the top: fully black over the camera strip at every island
/// height (the hover preview is only the strip plus 62 points), then easing
/// toward the translucent body.
enum NotchTranslucentTint {
    static let rampLength: CGFloat = 36

    static func opacity(atDepth depth: CGFloat, stripHeight: CGFloat,
                        openness: Double, increasedContrast: Bool) -> Double {
        guard depth > stripHeight else { return 1 }
        let ramp = Double(min(1, (depth - stripHeight) / rampLength))
        let eased = ramp * ramp * (3 - 2 * ramp)
        return 1 - min(1, max(0, openness)) * (increasedContrast ? 0.3 : 0.62) * eased
    }

    /// Gradient stops over an island `height` points tall, top to bottom.
    static func stops(height: CGFloat, stripHeight: CGFloat, openness: Double,
                      increasedContrast: Bool) -> [(location: Double, opacity: Double)] {
        guard height > 0 else { return [(0, 1), (1, 1)] }
        let depths = [0, stripHeight] + (1...8).map { stripHeight + rampLength * CGFloat($0) / 8 } + [height]
        return depths.filter { $0 >= 0 && $0 <= height }.map {
            (Double($0 / height), opacity(atDepth: $0, stripHeight: stripHeight,
                                          openness: openness, increasedContrast: increasedContrast))
        }
    }
}
