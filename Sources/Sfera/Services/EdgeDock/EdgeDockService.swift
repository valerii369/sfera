// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import SwiftUI

/// Something the side panel can hold. Each opens inside the panel itself:
/// the black shape grows left from the screen edge around it, the way the
/// island grows down from the menu bar, and never leaves the edge.
/// Where on the right edge the panel sits: at the top, the middle or the
/// bottom. Top and bottom hold the panel's end in place and let it grow
/// toward the middle.
enum EdgeDockPlacement: String, CaseIterable, Identifiable {
    case top, middle, bottom
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .top: return ru ? "Сверху" : "Top"
        case .middle: return ru ? "Посередине" : "Middle"
        case .bottom: return ru ? "Снизу" : "Bottom"
        }
    }

    static var current: EdgeDockPlacement {
        EdgeDockPlacement(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.edgeDockPlacement) ?? "") ?? .middle
    }

    /// The panel's own alignment inside its window.
    var alignment: Alignment {
        switch self {
        case .top: return .topTrailing
        case .middle: return .trailing
        case .bottom: return .bottomTrailing
        }
    }
}

enum EdgeDockItem: String, CaseIterable, Identifiable {
    case calendar, scratchpad, recorder, stickers, tasks, selfWork, avatar, water, state, projects, income, dashboard

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .calendar: return "calendar"
        case .scratchpad: return "note.text"
        case .recorder: return "mic"
        case .stickers: return "note"
        case .tasks: return "checklist"
        case .selfWork: return "circle.lefthalf.filled"
        case .avatar: return "person"
        case .water: return "drop"
        case .state: return "heart"
        case .projects: return "books.vertical"
        case .income: return CoinsGlyph.name
        case .dashboard: return "brain"
        }
    }
    func title(_ ru: Bool) -> String {
        switch self {
        case .calendar: return ru ? "Календарь" : "Calendar"
        case .scratchpad: return ru ? "Черновик" : "Scratchpad"
        case .recorder: return ru ? "Диктофон" : "Recorder"
        case .stickers: return ru ? "Стикеры" : "Stickers"
        case .tasks: return ru ? "Фокус" : "Focus"
        case .selfWork: return ru ? "Работа с собой" : "Self-work"
        case .avatar: return ru ? "Аватар" : "Avatar"
        case .water: return ru ? "Вода" : "Water"
        case .state: return ru ? "Состояние" : "State"
        case .projects: return ru ? "Полка" : "Shelf"
        case .income: return ru ? "Финансы" : "Finance"
        case .dashboard: return ru ? "Дашборд" : "Dashboard"
        }
    }
    /// Still on trial: the settings say so beside its name.
    var isTrial: Bool { self == .dashboard }
    /// The page's size inside the opened panel. The calendar is as tall as
    /// the number of events chosen for it.
    var contentSize: CGSize {
        switch self {
        // The now line adds a column of times on the left, as Apple's Calendar.
        case .calendar: return CGSize(width: EdgeDockService.calendarWidth, height: EdgeDockService.calendarHeight)
        case .scratchpad: return CGSize(width: 320, height: 320)
        case .recorder: return CGSize(width: 320, height: EdgeDockService.recorderHeight)
        case .stickers: return CGSize(width: 340, height: 440)
        case .tasks: return CGSize(width: 340, height: EdgeDockService.tasksHeight)
        // Opens its own two columns instead of a page.
        case .selfWork, .avatar, .dashboard: return CGSize(width: 320, height: 200)
        case .water: return CGSize(width: 320, height: EdgeDockService.waterHeight)
        case .state: return CGSize(width: EdgeDockService.stateWidth, height: EdgeDockService.stateHeight)
        case .projects: return CGSize(width: 340, height: EdgeDockService.shelfHeight)
        case .income: return CGSize(width: 340, height: EdgeDockService.incomeHeight)
        }
    }
    var isAvailable: Bool {
        switch self {
        case .calendar: return AppFeature.notchCalendar.isAvailable
        case .scratchpad: return AppFeature.scratchpad.isAvailable
        case .recorder: return true
        case .stickers: return true
        case .tasks: return true
        case .selfWork, .avatar: return true
        case .water: return true
        case .state: return true
        case .projects: return true
        case .income: return true
        case .dashboard: return true
        }
    }

    /// The chosen buttons, top to bottom. Never set, the calendar.
    static func chosen(_ defaults: UserDefaults = .standard) -> [EdgeDockItem] {
        let raw = defaults.string(forKey: DefaultsKey.edgeDockItems) ?? EdgeDockItem.calendar.rawValue
        return raw.split(separator: ",").compactMap { EdgeDockItem(rawValue: String($0)) }
    }
    static func setChosen(_ items: [EdgeDockItem], _ defaults: UserDefaults = .standard) {
        defaults.set(items.map(\.rawValue).joined(separator: ","), forKey: DefaultsKey.edgeDockItems)
    }

    /// Moves a chosen button to a new place among the chosen.
    static func move(_ item: EdgeDockItem, to index: Int, _ defaults: UserDefaults = .standard) {
        var items = chosen(defaults)
        guard let from = items.firstIndex(of: item) else { return }
        items.remove(at: from)
        items.insert(item, at: max(0, min(items.count, index)))
        setChosen(items, defaults)
    }
}

/// Drag a row up or down to move it: it follows the pointer and the others
/// make way, a place at a time.
///
/// Steady by design: the drag is read in screen coordinates (the row moves
/// under the pointer, so its own coordinates would feed back and shake); a
/// place changes only past 60% of a step, so it never flips back and forth
/// at the edge; the dragged row itself is never animated, only the others.
struct ReorderDrag<ID: Hashable>: ViewModifier {
    let id: ID
    let order: [ID]
    /// One row's height plus the gap.
    let step: CGFloat
    @Binding var dragging: ID?
    var enabled = true
    let move: (ID, Int) -> Void
    var ended: () -> Void = {}
    @State private var offset: CGFloat = 0
    @State private var shift: CGFloat = 0

    func body(content: Content) -> some View {
        let lifted = dragging == id
        content
            .scaleEffect(lifted ? 1.05 : 1)
            .shadow(color: .black.opacity(lifted ? 0.35 : 0), radius: 8, y: 3)
            .animation(.easeOut(duration: 0.15), value: lifted)
            // The others glide to their new places; the dragged one follows
            // the pointer exactly.
            .animation(lifted ? nil : .easeOut(duration: 0.18), value: order)
            .offset(y: offset)
            .zIndex(lifted ? 1 : 0)
            .simultaneousGesture(enabled ? DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { value in
                if dragging == nil { dragging = id; shift = 0 }
                guard dragging == id, let i = order.firstIndex(of: id) else { return }
                let y = (value.translation.height - shift) / step
                let steps = y > 0 ? Int((y + 0.4).rounded(.down)) : Int((y - 0.4).rounded(.up))
                if steps != 0 {
                    let target = max(0, min(order.count - 1, i + steps))
                    if target != i {
                        // No animation of its own: the others glide by
                        // their `.animation(value: order)`, this one stays put.
                        move(id, target)
                        shift += CGFloat(target - i) * step
                    }
                }
                offset = value.translation.height - shift
            }.onEnded { _ in
                shift = 0
                withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { offset = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { if dragging == id { dragging = nil } }
                ended()
            } : nil)
    }
}

/// Side panel at the right edge. At the middle of the edge a thin black
/// line peeks out, like the volume indicator on iPhone; a click grows it into
/// the panel, a column of round buttons. A button opens its page inside the
/// panel, which grows left around it, black at the edge and glass further
/// in. A pin keeps an opened page on screen; otherwise everything goes back
/// once the pointer leaves, so passing the edge by chance never opens it.
///
/// The window exists only while something is shown; while hidden nothing
/// covers the screen and only the pointer's position is read.
final class EdgeDockService {
    static let shared = EdgeDockService()

    // MARK: Size

    /// The island's own round buttons, so both read as one set.
    static let button: CGFloat = 44
    static let spacing: CGFloat = 10
    static let padding: CGFloat = 12
    /// The inward curves joining the panel to the screen edge, as the island
    /// joins the menu bar.
    static let shoulder: CGFloat = 18
    /// Opened into a page, the wider shape meets the edge with rounder curves.
    static let expandedShoulder: CGFloat = 28
    /// The shoulder for a shape this wide: the panel's at its width, the
    /// page's from a little wider on, eased between.
    static func shoulder(forWidth w: CGFloat) -> CGFloat {
        let t = min(1, max(0, (w - columnWidth) / 120))
        return shoulder + (expandedShoulder - shoulder) * t
    }
    /// Half the column's width: the outer side is a full half circle.
    static var corner: CGFloat { columnWidth / 2 }
    static var columnWidth: CGFloat { button + padding * 2 }
    /// The pin under the buttons of an opened page.
    static let pin: CGFloat = 30
    /// Between an opened page and the panel's outer side.
    static let contentInset: CGFloat = 14

    /// The number in the round button above the calendar's: 1 to 12, or
    /// all of them (0), as many as the screen's height holds.
    static var nowLineOn: Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.edgeDockNowLine) as? Bool ?? true
    }
    static let calendarAll = 0
    static let calendarChoices = Array(1...12) + [calendarAll]
    static var calendarShown: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.edgeDockCalendarShown) as? Int ?? 5
        let chosen = calendarChoices.contains(value) ? value : 5
        return chosen == calendarAll ? 99 : chosen
    }
    /// Seconds an opened panel stays after the pointer leaves.
    static let hideChoices = Array(1...5)
    static var openHideDelay: TimeInterval {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.edgeDockHideDelay) as? Int ?? 3
        return TimeInterval(hideChoices.contains(value) ? value : 3)
    }
    /// The calendar page's height for the chosen number of events, kept in
    /// step with the events by the service.
    fileprivate(set) static var calendarHeight: CGFloat = 250
    /// The now line adds a column of times on the left, as Apple's Calendar;
    /// opened wide, the page is the board's own size.
    fileprivate(set) static var calendarWidth: CGFloat = measuredCalendarWidth()
    static func measuredCalendarWidth() -> CGFloat {
        if CalendarBoard.isOpen { return CalendarBoard.size(maxHeight: maxPageHeight).width }
        return 320 + (nowLineOn ? EdgeDockNowLine.gutter + EdgeDockNowLine.gap : 0)
    }
    static func measuredCalendarHeight() -> CGFloat {
        // Wide, it is never shorter than the list it opens from: the button that
        // opens and folds it stays under the pointer.
        if CalendarBoard.isOpen { return max(CalendarBoard.size(maxHeight: maxPageHeight).height, listHeight()) }
        // An event's page keeps the list's height where that is enough.
        return EventEditor.shared.isOpen ? max(listHeight(), min(EventPage.height, maxPageHeight)) : listHeight()
    }
    private static func listHeight() -> CGFloat {
        let events = NotchCalendarService.shared.events, now = Date()
        let page = calendarFollows
            ? NotchCalendarShown.pageHeight(listing: NotchCalendarShown.followWindow(events, now: now, shown: calendarShown),
                                            all: events, now: now, shown: 99)
            : NotchCalendarShown.pageHeight(events, now: now, shown: calendarShown)
        return min(max(page ?? 180, 160) + NotchCalendarView.dockHeader + incomeRoom(now), maxPageHeight).rounded()
    }
    /// The line of sums under the dates and, once today brought something,
    /// its own line above the events.
    private static func incomeRoom(_ now: Date) -> CGFloat {
        guard UserDefaults.standard.object(forKey: DefaultsKey.edgeDockCalendarIncome) as? Bool ?? true,
              !PaymentLedger.shared.records.isEmpty else { return 0 }
        return NotchCalendarWeekStrip.incomeHeight + (PaymentLedger.shared.day(now).isEmpty ? 0 : IncomeDayLine.height + 7)
    }
    /// How many of the latest recordings the recorder lists, 3 to 15.
    static let recorderChoices = Array(3...15)
    static var recorderShown: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.edgeDockRecorderShown) as? Int ?? 5
        return recorderChoices.contains(value) ? value : 5
    }
    /// The recorder's page: its title, the time row and one 46 pt row with a
    /// 6 pt gap for each recording shown, three rows' room at least.
    fileprivate(set) static var recorderHeight: CGFloat = measuredRecorderHeight()

    /// The water page: the glass, the sizes and the button, then today's
    /// glasses. Growing (as set), it takes every glass up to the screen's
    /// room; otherwise it stays this tall and its list scrolls.
    static let waterBase: CGFloat = 316
    static let waterRow: CGFloat = 32
    static var waterGrows: Bool {
        UserDefaults.standard.object(forKey: DefaultsKey.waterGrows) as? Bool ?? true
    }
    fileprivate(set) static var waterHeight: CGFloat = measuredWaterHeight()
    static func measuredWaterHeight() -> CGFloat {
        guard waterGrows else { return 470 }
        let rows = CGFloat(max(1, WaterStore.shared.todayEntries.count))
        return min(waterBase + rows * waterRow, maxPageHeight).rounded()
    }
    /// The state page keeps one height: its day and its week swap in place.
    static var stateHeight: CGFloat { min(684, maxPageHeight).rounded() }
    /// A whole month opens wide, as far as the screen lets it.
    fileprivate(set) static var stateWidth: CGFloat = measuredStateWidth()
    static func measuredStateWidth() -> CGFloat {
        guard StateSpan.current == .month else { return 320 }
        return min(660, max(320, (NSScreen.main?.visibleFrame.width ?? 1200) - 240)).rounded()
    }
    static func measuredRecorderHeight() -> CGFloat {
        let rows = CGFloat(max(3, min(recorderShown, EdgeDockRecorder.shared.recordings.count)))
        return min(107 + rows * 52, maxPageHeight).rounded()
    }

    /// The tasks page grows with its tasks, up to this share of the screen:
    /// 50 %, 75 % or the whole of it (100).
    static let tasksLimitChoices = [50, 75, 100]
    static var tasksLimit: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.edgeDockTasksLimit) as? Int ?? 100
        return tasksLimitChoices.contains(value) ? value : 100
    }
    /// The least the tasks page takes: as tall as its tasks (0), or 25 % or
    /// 50 % of the screen though it holds fewer.
    static let tasksMinChoices = [0, 25, 50]
    static var tasksMin: Int {
        let value = UserDefaults.standard.object(forKey: DefaultsKey.edgeDockTasksMin) as? Int ?? 0
        return tasksMinChoices.contains(value) ? value : 0
    }
    /// What the tasks page's content measured last, its own scroll included.
    fileprivate(set) static var tasksContent: CGFloat = 480
    fileprivate(set) static var tasksHeight: CGFloat = measuredTasksHeight()
    /// What the shelf page's content measured last; it grows as the tasks page does.
    fileprivate(set) static var shelfContent: CGFloat = 320
    fileprivate(set) static var shelfHeight: CGFloat = measuredShelfHeight()
    /// The finance page keeps one height on every tab: the panel grows from its
    /// middle, so a page as tall as its tab would carry the tabs away from the
    /// pointer that has just clicked them.
    fileprivate(set) static var incomeHeight: CGFloat = measuredIncomeHeight()
    static func measuredIncomeHeight() -> CGFloat {
        // Never shorter than the buttons beside it with the pin below them.
        let column = columnHeight(count: EdgeDockItem.chosen().filter(\.isAvailable).count) + (spacing + pin) * 2
        return min(max(600, column - contentInset * 2), maxPageHeight).rounded()
    }
    static func measuredShelfHeight() -> CGFloat { grown(shelfContent) }
    private static func grown(_ content: CGFloat) -> CGFloat {
        var cap = maxPageHeight
        if tasksLimit < 100, let screen = NSScreen.main {
            cap = min(cap, screen.visibleFrame.height * CGFloat(tasksLimit) / 100 - expandedShoulder * 2 - contentInset * 2)
        }
        return min(max(content, 160), cap).rounded()
    }
    static func measuredTasksHeight() -> CGFloat {
        var cap = maxPageHeight
        if tasksLimit < 100, let screen = NSScreen.main {
            cap = min(cap, screen.visibleFrame.height * CGFloat(tasksLimit) / 100 - expandedShoulder * 2 - contentInset * 2)
        }
        var floor: CGFloat = 100
        if tasksMin > 0, let screen = NSScreen.main {
            floor = screen.visibleFrame.height * CGFloat(tasksMin) / 100 - expandedShoulder * 2 - contentInset * 2
        }
        return min(max(tasksContent, floor), cap).rounded()
    }

    /// The side calendar follows the events: its page fits the moving window.
    static var calendarFollows: Bool {
        UserDefaults.standard.bool(forKey: DefaultsKey.edgeDockCalendarFollow)
    }

    /// The tallest a page may be: as far as the screen goes from where the
    /// panel sits, its shape's ends and a little room left over.
    static var maxPageHeight: CGFloat {
        guard let screen = NSScreen.main else { return 700 }
        let top = screen.visibleFrame.maxY, bottom = screen.frame.minY
        let room: CGFloat
        switch EdgeDockPlacement.current {
        case .top, .bottom: room = top - bottom
        case .middle: room = 2 * min(top - screen.frame.midY, screen.frame.midY - bottom)
        }
        return room - expandedShoulder * 2 - contentInset * 2 - 8
    }

    static func columnHeight(count: Int) -> CGFloat {
        let n = CGFloat(max(1, count))
        return n * button + (n - 1) * spacing + padding * 2
    }
    /// The open panel, shoulders included.
    static func openSize(count: Int) -> CGSize {
        CGSize(width: columnWidth, height: columnHeight(count: count) + shoulder * 2)
    }
    /// The panel opened into a page: the page to the left of the buttons.
    static func expandedSize(_ item: EdgeDockItem, count: Int) -> CGSize {
        let content = item.contentSize
        // The pin below the buttons; the calendar's and recorder's count above them.
        let column = columnHeight(count: count) + (spacing + pin) * (item == .calendar || item == .recorder ? 2 : 1)
        return CGSize(width: columnWidth + content.width + contentInset,
                      height: max(column, content.height + contentInset * 2) + expandedShoulder * 2)
    }
    /// Room for a form and the spring's slight overshoot. The window is no
    /// larger than what it shows, so it never takes clicks near the edge.
    static func windowSize(count: Int, expanded: EdgeDockItem? = nil) -> CGSize {
        let size = expanded.map { expandedSize($0, count: count) } ?? openSize(count: count)
        // An opened page is glass, whose soft shadow needs room around it,
        // or the window's edge cuts it off in a straight line.
        let shadow: CGFloat = expanded == nil ? 0 : 28
        return CGSize(width: size.width + 16 + shadow, height: size.height + 28 + shadow * 2)
    }

    /// How close to the edge the pointer must come, and how far around the
    /// shown panel it may wander before the panel leaves.
    private static let edgeReach: CGFloat = 2
    private static let leaveMargin: CGFloat = 24
    private static let hideDelay: TimeInterval = 0.35
    /// The line that peeks out, as tall as the panel it opens into.
    static let peekWidth: CGFloat = 8
    /// Each end of the line is one long S from the edge to its outer side,
    /// this tall.
    static let peekCurve: CGFloat = 64
    /// How far from the edge the pointer may go while the line peeks.
    private static let peekReach: CGFloat = 30

    private let model = EdgeDockModel()
    /// Whether the panel is out on this page now (for the Jarvis bridge).
    func isShowing(_ item: EdgeDockItem) -> Bool { model.state == .expanded(item) }
    private var panel: EdgeDockPanel?
    /// Clicks anywhere else, in other apps and in ours, close an opened panel.
    private var clickMonitors: [Any] = []
    /// Opened from the island: stays this long though the pointer is away.
    private var holdUntil: Date?
    /// The panel, for an alert raised above it.
    var window: NSWindow? { panel }
    private var timer: Timer?
    private var defaultsObserver: NSObjectProtocol?
    private var eventsObserver: AnyCancellable?
    private var hideWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?
    /// The middle of the edge the panel was shown at.
    private var anchorMidY: CGFloat = 0

    private init() {
        model.select = { [weak self] item in self?.select(item) }
        model.addButtons = { [weak self] in self?.openSettings() }
    }

    var isOn: Bool {
        AppFeature.edgeDock.isAvailable
            && UserDefaults.standard.object(forKey: DefaultsKey.edgeDockEnabled) as? Bool ?? true
    }

    func start() {
        guard defaultsObserver == nil else { return }
        // The income page is new: its button joins the chosen ones once, and
        // stays away if it is taken off after.
        if !UserDefaults.standard.bool(forKey: DefaultsKey.incomeButtonOffered) {
            UserDefaults.standard.set(true, forKey: DefaultsKey.incomeButtonOffered)
            let chosen = EdgeDockItem.chosen()
            if !chosen.contains(.income) { EdgeDockItem.setChosen(chosen + [.income]) }
        }
        // The avatar was in the middle of self-work: with it on there, its own
        // button joins the chosen ones once, under self-work's.
        if !UserDefaults.standard.bool(forKey: DefaultsKey.avatarButtonOffered) {
            UserDefaults.standard.set(true, forKey: DefaultsKey.avatarButtonOffered)
            var chosen = EdgeDockItem.chosen()
            if UserDefaults.standard.bool(forKey: DefaultsKey.selfWorkMandala), !chosen.contains(.avatar) {
                chosen.insert(.avatar, at: chosen.firstIndex(of: .selfWork).map { $0 + 1 } ?? chosen.count)
                EdgeDockItem.setChosen(chosen)
            }
        }
        // One's state is new: its button joins the chosen ones once, under water's.
        if !UserDefaults.standard.bool(forKey: DefaultsKey.stateButtonOffered) {
            UserDefaults.standard.set(true, forKey: DefaultsKey.stateButtonOffered)
            var chosen = EdgeDockItem.chosen()
            if !chosen.contains(.state) {
                chosen.insert(.state, at: chosen.firstIndex(of: .water).map { $0 + 1 } ?? chosen.count)
                EdgeDockItem.setChosen(chosen)
            }
        }
        FinanceStore.shared.start()
        // Pinned before, the avatar's point comes back beside the island.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { OwnIslandPin.shared.sync() }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.sync() }
        eventsObserver = NotificationCenter.default.publisher(for: .edgeDockNeedsLayout).merge(
            with: NotchCalendarService.shared.$events.map { _ in Notification(name: .edgeDockNeedsLayout) },
            EdgeDockRecorder.shared.$recordings.map { _ in Notification(name: .edgeDockNeedsLayout) })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.relayoutCalendar() }
        sync()
    }

    /// Follows the events and the chosen count; an opened calendar grows or
    /// shrinks with them, its window first so the shape has room.
    private func relayoutCalendar() {
        relayoutRecorder()
        relayoutWater()
        let size = CGSize(width: Self.measuredCalendarWidth(), height: Self.measuredCalendarHeight())
        let old = CGSize(width: Self.calendarWidth, height: Self.calendarHeight)
        guard size != old else { return }
        Self.calendarWidth = size.width
        Self.calendarHeight = size.height
        guard case .expanded(.calendar) = model.state else {
            model.calendarSize = size
            return
        }
        // The window holds both sizes while the shape goes from one to the
        // other, then fits the new one.
        let target = Self.windowSize(count: model.items.count, expanded: .calendar)
        let current = panel?.frame.size ?? target
        resizeWindow(CGSize(width: max(target.width, current.width), height: max(target.height, current.height)))
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.calendarSize = size }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, case .expanded(.calendar) = self.model.state,
                  size == CGSize(width: Self.calendarWidth, height: Self.calendarHeight) else { return }
            self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .calendar))
        }
    }

    /// The day's glasses changed or growing was turned on or off.
    func waterChanged() { relayoutWater() }

    private func relayoutWater() {
        let height = Self.measuredWaterHeight()
        guard height != Self.waterHeight else { return }
        let grows = height > Self.waterHeight
        Self.waterHeight = height
        guard case .expanded(.water) = model.state else {
            model.waterHeight = height
            return
        }
        let target = Self.windowSize(count: model.items.count, expanded: .water)
        if grows { resizeWindow(target) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.waterHeight = height }
        if !grows {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, case .expanded(.water) = self.model.state, Self.waterHeight == height else { return }
                self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .water))
            }
        }
    }

    /// The month opens the state page wide, the day and the week fold it: the
    /// window holds both widths while the shape goes from one to the other.
    private func relayoutState() {
        let width = Self.measuredStateWidth()
        guard width != Self.stateWidth else { return }
        let grows = width > Self.stateWidth
        Self.stateWidth = width
        guard case .expanded(.state) = model.state else {
            model.stateWidth = width
            return
        }
        if grows { resizeWindow(Self.windowSize(count: model.items.count, expanded: .state)) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.stateWidth = width }
        if !grows {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, case .expanded(.state) = self.model.state, Self.stateWidth == width else { return }
                self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .state))
            }
        }
    }

    /// The recorder's page grows or shrinks with the chosen count and the
    /// recordings there are, its window first so the shape has room.
    private func relayoutRecorder() {
        let height = Self.measuredRecorderHeight()
        guard height != Self.recorderHeight else { return }
        Self.recorderHeight = height
        if case .expanded(.recorder) = model.state {
            resizeWindow(Self.windowSize(count: model.items.count, expanded: .recorder))
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.recorderHeight = height }
        } else {
            model.recorderHeight = height
        }
    }

    /// The tasks page measured its content: the page grows or shrinks to it.
    func shelfContentChanged(_ height: CGFloat) {
        guard abs(height - Self.shelfContent) > 0.5 else { return }
        Self.shelfContent = height
        relayoutShelf()
    }

    private func relayoutShelf() {
        let height = Self.measuredShelfHeight()
        guard height != Self.shelfHeight else { return }
        let grows = height > Self.shelfHeight
        Self.shelfHeight = height
        guard case .expanded(.projects) = model.state else {
            model.shelfHeight = height
            return
        }
        let target = Self.windowSize(count: model.items.count, expanded: .projects)
        if grows { resizeWindow(target) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.shelfHeight = height }
        if !grows {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, case .expanded(.projects) = self.model.state, Self.shelfHeight == height else { return }
                self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .projects))
            }
        }
    }

    private func relayoutIncome() {
        let height = Self.measuredIncomeHeight()
        guard height != Self.incomeHeight else { return }
        let grows = height > Self.incomeHeight
        Self.incomeHeight = height
        guard case .expanded(.income) = model.state else {
            model.incomeHeight = height
            return
        }
        let target = Self.windowSize(count: model.items.count, expanded: .income)
        if grows { resizeWindow(target) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.incomeHeight = height }
        if !grows {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, case .expanded(.income) = self.model.state, Self.incomeHeight == height else { return }
                self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .income))
            }
        }
    }

    func tasksContentChanged(_ height: CGFloat) {
        guard abs(height - Self.tasksContent) > 0.5 else { return }
        Self.tasksContent = height
        relayoutTasks()
    }

    /// Growing, the window gets room first and the shape follows; shrinking,
    /// the shape goes first and the window fits it after.
    private func relayoutTasks() {
        let height = Self.measuredTasksHeight()
        guard height != Self.tasksHeight else { return }
        let grows = height > Self.tasksHeight
        Self.tasksHeight = height
        guard case .expanded(.tasks) = model.state else {
            model.tasksHeight = height
            return
        }
        let target = Self.windowSize(count: model.items.count, expanded: .tasks)
        if grows { resizeWindow(target) }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.tasksHeight = height }
        if !grows {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, case .expanded(.tasks) = self.model.state, Self.tasksHeight == height else { return }
                self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: .tasks))
            }
        }
    }

    private func sync() {
        if Self.measuredTasksHeight() != Self.tasksHeight { relayoutTasks() }
        if Self.measuredShelfHeight() != Self.shelfHeight { relayoutShelf() }
        if Self.measuredIncomeHeight() != Self.incomeHeight { relayoutIncome() }
        if Self.measuredStateWidth() != Self.stateWidth { relayoutState() }
        if Self.measuredCalendarHeight() != Self.calendarHeight || Self.measuredCalendarWidth() != Self.calendarWidth
            || Self.measuredRecorderHeight() != Self.recorderHeight
            || Self.measuredWaterHeight() != Self.waterHeight { relayoutCalendar() }
        let items = EdgeDockItem.chosen().filter(\.isAvailable)
        // Mid-drag the panel's own order stands; it is saved on release.
        if items != model.items, !model.reordering {
            model.items = items
            if case .expanded(let item) = model.state, !items.contains(item) {
                model.pinned = false
                withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.state = .open }
                shrinkWindow(after: 0.5)
            }
        }
        if isOn {
            guard timer == nil else { return }
            let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            watchClicks()
        } else {
            timer?.invalidate(); timer = nil
            clickMonitors.forEach(NSEvent.removeMonitor); clickMonitors = []
            hideWork?.cancel(); hideWork = nil
            orderOutWork?.cancel(); orderOutWork = nil
            model.state = .hidden
            model.pinned = false
            panel?.orderOut(nil); panel = nil
        }
    }

    // MARK: Pointer

    /// A click outside the panel closes it at once, as a popover does,
    /// rather than waiting out the delay. A pinned panel stays, and so does
    /// one whose own dialog (a delete question) takes the click.
    private func watchClicks() {
        guard clickMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.clickedElsewhere(inOwnWindow: nil)
        }) { clickMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.clickedElsewhere(inOwnWindow: event.window)
            return event
        }) { clickMonitors.append(local) }
    }

    private func clickedElsewhere(inOwnWindow window: NSWindow?) {
        guard model.state != .hidden, !model.pinned, let panel, NSApp.modalWindow == nil else { return }
        if let window, window === panel { return }
        // The count above the buttons and the pin below sit just outside the shape.
        if visibleRect(in: panel).insetBy(dx: -6, dy: -(Self.pin + Self.spacing + 6)).contains(NSEvent.mouseLocation) { return }
        hide()
    }

    /// What is on screen now, in screen coordinates.
    /// Where an opened page is on screen; nil with no page open. The pinned
    /// income card steps aside for it, or it would shine through the glass.
    var pageRects: AnyPublisher<CGRect?, Never> {
        model.objectWillChange.receive(on: DispatchQueue.main).map { [weak self] _ -> CGRect? in
            guard let self, let panel = self.panel, case .expanded = self.model.state else { return nil }
            return self.visibleRect(in: panel)
        }
        .removeDuplicates().eraseToAnyPublisher()
    }

    private func visibleRect(in panel: NSWindow) -> CGRect {
        let size = EdgeDockView.formSize(model.state, count: model.items.count)
        let inset: CGFloat
        if case .expanded = model.state { inset = 0 } else { inset = model.restInset }
        let y: CGFloat
        switch model.placement {
        case .middle: y = panel.frame.midY - size.height / 2
        case .top: y = panel.frame.maxY - Self.slack - inset - size.height
        case .bottom: y = panel.frame.minY + Self.slack + inset
        }
        return CGRect(x: panel.frame.maxX - size.width, y: y,
                      width: size.width, height: size.height)
    }

    private func tick() {
        let point = NSEvent.mouseLocation
        if model.state != .hidden, let panel {
            var zone = visibleRect(in: panel).insetBy(dx: -Self.leaveMargin, dy: -Self.leaveMargin)
            if model.state == .peek {
                zone = CGRect(x: panel.frame.maxX - Self.peekReach, y: zone.minY,
                              width: Self.peekReach + Self.leaveMargin, height: zone.height)
            }
            // A pinned page stays until it is unpinned or closed.
            // A scratchpad being typed in stays until another app takes the keyboard.
            // So does a Finance form or an event with the cursor in one of its fields.
            let typing = panel.isKeyWindow && (model.state == .expanded(.scratchpad)
                || (model.state == .expanded(.income) || model.state == .expanded(.calendar)) && panel.firstResponder is NSTextView)
            // An open menu or dialog of the panel's keeps it too.
            let mode = RunLoop.main.currentMode
            let busy = mode == .eventTracking || mode == .modalPanel || NSApp.modalWindow != nil
            let held = holdUntil.map { Date() < $0 } ?? false
            if zone.contains(point) { holdUntil = nil }
            if model.pinned || typing || busy || held || zone.contains(point) {
                hideWork?.cancel(); hideWork = nil
            } else if hideWork == nil {
                let work = DispatchWorkItem { [weak self] in self?.hide() }
                hideWork = work
                // The line alone goes at once; an opened panel waits as long
                // as Settings says.
                let delay = model.state == .peek ? Self.hideDelay : Self.openHideDelay
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            }
            return
        }
        // A drag to the edge (moving a window, selecting) does not open it.
        guard NSEvent.pressedMouseButtons == 0,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return }
        let frame = screen.frame
        let band = Self.openSize(count: model.items.count).height / 2
        model.placement = EdgeDockPlacement.current
        guard point.x >= frame.maxX - Self.edgeReach, abs(point.y - restingMidY(on: screen)) <= band else { return }
        show(on: screen)
    }

    // MARK: Show and hide

    private func show(on screen: NSScreen) {
        orderOutWork?.cancel(); orderOutWork = nil
        hideWork?.cancel(); hideWork = nil
        model.placement = EdgeDockPlacement.current
        anchorMidY = Self.anchor(on: screen, model.placement)
        model.restInset = Self.restInset(on: screen, model.placement)
        let frame = Self.frame(Self.windowSize(count: model.items.count),
                               edge: screen.frame.maxX, midY: anchorMidY, placement: model.placement,
                               inset: model.restInset)
        let panel = self.panel ?? makePanel(frame: frame)
        self.panel = panel
        panel.setFrame(frame, display: false)
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        DispatchQueue.main.async { [model] in
            // Eases out as smoothly as it goes back, with no pop.
            withAnimation(.spring(response: 0.42, dampingFraction: 1)) { model.state = .peek }
        }
    }

    /// The island's recorder capsule: the panel comes out on the main screen
    /// straight to the recorder, and the recording leaves the island.
    func openRecorder() { openPage(.recorder) }

    /// Back over another window of ours on the same level.
    func keepInFront() {
        if let panel, panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Finance opened on one of its tabs.
    func openFinance(_ tab: FinanceTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: DefaultsKey.financePage)
        openPage(.income)
    }

    /// The panel out on the main screen, straight to one of its pages.
    func openPage(_ item: EdgeDockItem) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        // The pointer is up at the island: give it time to come over.
        holdUntil = Date().addingTimeInterval(6)
        if model.state == .hidden { show(on: screen) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self else { return }
            if self.model.state == .peek {
                withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) { self.model.state = .open }
            }
            if self.model.state != .expanded(item) { self.select(item) }
        }
    }

    /// The panel out on the main screen with its buttons, no page opened:
    /// for the Jarvis bridge, as a click on the line would.
    func openPanel() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        holdUntil = Date().addingTimeInterval(6)
        if model.state == .hidden { show(on: screen) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.model.state == .peek else { return }
            withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) { self.model.state = .open }
        }
    }

    /// A click on the peeking line slides the whole panel out.
    fileprivate func open() {
        guard model.state == .peek else { return }
        hideWork?.cancel(); hideWork = nil
        // The line grows into the panel, as the island opens: one shape whose
        // size and curves spring together. It stays anchored to the edge, so
        // the slight overshoot only swells it and never opens a gap.
        withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) { model.state = .open }
    }

    /// From a page: the panel goes and the self-work columns come out.
    func openSelfWork(avatar: Bool = false) {
        hide()
        SelfWorkService.shared.open(avatar: avatar)
    }

    /// A button opens its page inside the panel; the same button closes it.
    private func select(_ item: EdgeDockItem) {
        // Nor is the dashboard: it takes the whole screen.
        if item == .dashboard {
            hide()
            DashboardService.shared.open()
            return
        }
        // Self-work is no page: the panel goes and its two columns come out,
        // or the avatar over the whole screen.
        if item == .selfWork || item == .avatar {
            hide()
            SelfWorkService.shared.open(avatar: item == .avatar)
            return
        }
        if model.state == .expanded(item) {
            model.pinned = false
            giveBackKeyboard()
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { model.state = .open }
            shrinkWindow(after: 0.5)
            return
        }
        // The scratchpad types: the panel takes the keyboard, as the island
        // does, while the app in front stays active.
        // The stickers' editor types as well.
        if item == .scratchpad || item == .stickers || item == .tasks || item == .water || item == .projects
            || item == .income || item == .calendar && EventEditor.shared.isOpen {
            panel?.acceptsKeyFocus = true
            panel?.makeKey()
        } else {
            giveBackKeyboard()
        }
        // Opened here, the recording leaves the island.
        if item == .recorder {
            EdgeDockRecorder.shared.inIsland = false
            EdgeDockRecorder.shared.reload()
            Self.recorderHeight = Self.measuredRecorderHeight()
            model.recorderHeight = Self.recorderHeight
        }
        if item == .calendar {
            NotchCalendarService.shared.refresh()
            Self.calendarHeight = Self.measuredCalendarHeight()
            Self.calendarWidth = Self.measuredCalendarWidth()
            model.calendarSize = CGSize(width: Self.calendarWidth, height: Self.calendarHeight)
        }
        // Room first, then the shape grows into it. Switching between pages,
        // the window holds both while the old one leaves, then fits the new.
        let target = Self.windowSize(count: model.items.count, expanded: item)
        let current = panel?.frame.size ?? target
        resizeWindow(CGSize(width: max(target.width, current.width), height: max(target.height, current.height)))
        withAnimation(.spring(response: 0.48, dampingFraction: 0.8)) { model.state = .expanded(item) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.model.state == .expanded(item) else { return }
            self.resizeWindow(Self.windowSize(count: self.model.items.count, expanded: item))
        }
    }

    /// Held at the top or the bottom, the window starts at the screen's
    /// edge: below the menu bar, or at the screen's lower edge.
    private static let slack: CGFloat = 0
    /// Closed, the buttons keep 12 pt from the menu bar or the Dock.
    private static let restGap: CGFloat = 12
    /// Opened into a page, the shape reaches its end: the same gap at the top
    /// (below the menu bar) and the bottom (the screen's lower edge).
    private static let pageGap: CGFloat = 0

    /// Middle: the window centred on the anchor. Top: the shape's top held at
    /// the anchor, the window reaching its slack above. Bottom: the same at
    /// the shape's bottom.
    /// `inset` is room for the closed panel's gap from the end.
    private static func frame(_ size: CGSize, edge: CGFloat, midY anchor: CGFloat,
                              placement: EdgeDockPlacement = .current, inset: CGFloat = 0) -> CGRect {
        let height = size.height + (placement == .middle ? 0 : inset)
        let y: CGFloat
        switch placement {
        case .middle: y = anchor - height / 2
        case .top: y = anchor + slack - height
        case .bottom: y = anchor - slack
        }
        return CGRect(x: edge - size.width, y: y.rounded(), width: size.width, height: height)
    }

    /// Where the panel is held on this screen: its middle, its top or its
    /// bottom, clear of the menu bar and the Dock.
    private static func anchor(on screen: NSScreen, _ placement: EdgeDockPlacement) -> CGFloat {
        switch placement {
        case .middle: return screen.frame.midY
        case .top: return screen.visibleFrame.maxY - pageGap
        case .bottom: return screen.frame.minY + pageGap
        }
    }

    /// How far the closed panel sits in from where a page reaches: 12 pt
    /// below the menu bar, or 12 pt above the Dock.
    private static func restInset(on screen: NSScreen, _ placement: EdgeDockPlacement) -> CGFloat {
        switch placement {
        case .middle: return 0
        case .top: return restGap - pageGap
        case .bottom: return screen.visibleFrame.minY - screen.frame.minY + restGap - pageGap
        }
    }

    /// The middle of the closed panel's height, where the pointer finds it.
    private func restingMidY(on screen: NSScreen) -> CGFloat {
        let placement = model.placement, anchor = Self.anchor(on: screen, placement)
        let half = Self.openSize(count: model.items.count).height / 2
        let inset = Self.restInset(on: screen, placement)
        switch placement {
        case .middle: return anchor
        case .top: return anchor - inset - half
        case .bottom: return anchor + inset + half
        }
    }

    /// Keeps the right edge and the middle it was shown at, so what is
    /// drawn never moves and no rounding piles up across resizes.
    private func resizeWindow(_ size: CGSize) {
        guard let panel, panel.frame.size != size else { return }
        panel.setFrame(Self.frame(size, edge: panel.frame.maxX, midY: anchorMidY, placement: model.placement,
                                  inset: model.restInset), display: true)
    }

    /// An event opened on the calendar's page types; the calendar does not.
    func calendarTypes(_ on: Bool) {
        guard case .expanded(.calendar) = model.state else { return }
        guard on else { giveBackKeyboard(); return }
        panel?.acceptsKeyFocus = true
        panel?.makeKey()
    }

    /// Whether the side panel has the calendar to open an event in.
    var showsEvents: Bool { isOn && model.items.contains(.calendar) }

    private func giveBackKeyboard() {
        guard let panel, panel.acceptsKeyFocus else { return }
        panel.acceptsKeyFocus = false
        panel.resignKey()
    }

    private func shrinkWindow(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, case .open = self.model.state else { return }
            self.resizeWindow(Self.windowSize(count: self.model.items.count))
        }
    }

    private func openSettings() {
        hide()
        SettingsRouter.shared.request(FeatureSettingsDestination(.sidePanel))
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }

    private func hide() {
        hideWork?.cancel(); hideWork = nil
        // A recording goes on: as the panel leaves, a drop runs up the edge
        // and along the top into the island, which then shows it.
        let recorder = EdgeDockRecorder.shared
        if recorder.state != .idle, !recorder.inIsland, model.state != .hidden, model.state != .peek,
           let screen = panel?.screen ?? NSScreen.main {
            let fromY = panel.map { visibleRect(in: $0).midY } ?? anchorMidY
            EdgeDockDrop.run(on: screen, fromY: fromY) { recorder.inIsland = true }
        }
        model.pinned = false
        giveBackKeyboard()
        withAnimation(.spring(response: 0.32, dampingFraction: 1)) { model.state = .hidden }
        panel?.ignoresMouseEvents = true
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state == .hidden else { return }
            self.panel?.orderOut(nil)
        }
        orderOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func makePanel(frame: CGRect) -> EdgeDockPanel {
        let panel = EdgeDockPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.onPeekClick = { [weak self] in
            guard let self, self.model.state == .peek else { return false }
            self.open()
            return true
        }
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // Above Edge Light's frame (.statusBar), which otherwise covered the line.
        // Over other apps' windows, but under the screenshot thumbnail macOS
        // shows at the lower right, so a fresh shot can still be dragged away.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let host = EdgeDockHostingView(rootView: EdgeDockView(model: model))
        host.frame = CGRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        // The window's size is the service's alone. By default the hosting
        // view pushes the page's size onto the window, and AppKit grows a
        // window from its top-left corner: switching pages slid the panel down.
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }
}

/// Two coins, one behind the other: the system has no such symbol, and its
/// banknote is a plain rectangle beside the other buttons.
struct CoinsGlyph: View {
    static let name = "coins"
    private let coin: CGFloat = 15, line: CGFloat = 1.6

    var body: some View {
        ZStack {
            Circle().stroke(lineWidth: line).frame(width: coin, height: coin).offset(x: 3, y: -2.7)
            // The front coin keeps a thin gap from the one behind it.
            Circle().frame(width: coin + line + 2.4, height: coin + line + 2.4).offset(x: -3, y: 2.7)
                .blendMode(.destinationOut)
            Circle().stroke(lineWidth: line).frame(width: coin, height: coin).offset(x: -3, y: 2.7)
            Image(systemName: "dollarsign").font(.system(size: 9, weight: .bold)).offset(x: -3, y: 2.7)
        }
        .compositingGroup()
        .accessibilityHidden(true)
    }
}

/// A button's icon at the size of a line of text.
struct EdgeDockItemIcon: View {
    let item: EdgeDockItem

    var body: some View {
        if item.symbol == CoinsGlyph.name {
            CoinsGlyph().scaleEffect(0.62).frame(width: 16, height: 16)
        } else {
            Image(systemName: item.symbol)
        }
    }
}

final class EdgeDockModel: ObservableObject {
    enum State: Equatable { case hidden, peek, open, expanded(EdgeDockItem) }
    @Published var state = State.hidden
    @Published var items: [EdgeDockItem] = EdgeDockItem.chosen().filter(\.isAvailable)
    @Published var pinned = false
    /// A button is being dragged to a new place.
    var reordering = false
    var placement = EdgeDockPlacement.current
    /// The closed panel's gap from where a page reaches (top or bottom).
    var restInset: CGFloat = 0
    /// Redraws the shape when the calendar's size changes.
    @Published var calendarSize = CGSize(width: EdgeDockService.calendarWidth, height: EdgeDockService.calendarHeight)
    /// Redraws the shape when the recorder's height changes.
    @Published var recorderHeight: CGFloat = EdgeDockService.recorderHeight
    /// Redraws the shape when the water page grows or shrinks.
    @Published var waterHeight: CGFloat = EdgeDockService.waterHeight
    /// Redraws the shape when the state page opens to a month or folds.
    @Published var stateWidth: CGFloat = EdgeDockService.stateWidth
    /// Redraws the shape when the tasks page grows or shrinks.
    @Published var tasksHeight: CGFloat = EdgeDockService.tasksHeight
    /// Redraws the shape when the shelf page grows or shrinks.
    @Published var shelfHeight: CGFloat = EdgeDockService.shelfHeight
    /// Redraws the shape when the income page grows or shrinks.
    @Published var incomeHeight: CGFloat = EdgeDockService.incomeHeight
    var select: (EdgeDockItem) -> Void = { _ in }
    var addButtons: () -> Void = {}
}

/// Takes the first click even though the panel never becomes key, so a
/// button works at once.
private final class EdgeDockHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class EdgeDockPanel: NSPanel {
    /// Takes a click while the line only peeks; true when it was used.
    var onPeekClick: (() -> Bool)?
    /// Only while the scratchpad is open: it needs the keyboard.
    var acceptsKeyFocus = false

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, onPeekClick?() == true { return }
        super.sendEvent(event)
    }
    override var canBecomeKey: Bool { acceptsKeyFocus }
    /// Looks active, glass included, without taking the app in front's place.
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// MARK: - View

struct EdgeDockView: View {
    /// A button being dragged to a new place, and how far.
    @State private var dragItem: EdgeDockItem?
    @State private var justDragged = false
    @ObservedObject var model: EdgeDockModel
    @AppStorage(DefaultsKey.edgeDockCalendarShown) private var calendarShownRaw = 5
    @AppStorage(DefaultsKey.edgeDockRecorderShown) private var recorderShownRaw = 5
    @AppStorage(DefaultsKey.edgeDockRimStrength) private var rimStrength = 100.0
    @AppStorage(DefaultsKey.glassTransparency) private var transparency = GlassTransparency.medium.rawValue
    @AppStorage(DefaultsKey.glassStyle) private var glassStyle = GlassStyle.matte.rawValue
    private var glossy: Bool { glassStyle == GlassStyle.glossy.rawValue }
    /// Drawn in Settings: no pointer, a fixed state.
    var preview = false

    /// The shape's size for each state; between them it morphs.
    static func formSize(_ state: EdgeDockModel.State, count: Int) -> CGSize {
        switch state {
        case .hidden: return CGSize(width: 0, height: EdgeDockService.openSize(count: count).height / 2)
        case .peek: return CGSize(width: EdgeDockService.peekWidth, height: EdgeDockService.openSize(count: count).height)
        case .open: return EdgeDockService.openSize(count: count)
        case .expanded(let item): return EdgeDockService.expandedSize(item, count: count)
        }
    }

    private var expandedItem: EdgeDockItem? {
        if case .expanded(let item) = model.state { return item }
        return nil
    }

    var body: some View {
        let count = model.items.count
        let form = Self.formSize(model.state, count: count)
        let panelness: CGFloat = model.state == .hidden || model.state == .peek ? 0 : 1
        let showsColumn = model.state != .hidden && model.state != .peek
        ZStack(alignment: .trailing) {
            surface(panelness: panelness)
                .frame(width: form.width, height: form.height)

            if let item = expandedItem {
                let room = max(item.contentSize.height,
                               form.height - EdgeDockService.expandedShoulder * 2 - EdgeDockService.contentInset * 2)
                page(item)
                    // The scratchpad's field takes all the panel's height; the
                    // other pages keep theirs, at the top, when the buttons
                    // make the panel taller.
                    .frame(width: item.contentSize.width,
                           height: item == .scratchpad || item == .projects ? room : item.contentSize.height)
                    .frame(height: room, alignment: .top)
                    .padding(.trailing, EdgeDockService.columnWidth)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94, anchor: .trailing))
                            .animation(.spring(response: 0.42, dampingFraction: 0.86).delay(0.1)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))))
            }

            // The buttons keep their place while the shape grows around them,
            // and come in just after it, as the island's content does.
            column
                .frame(width: EdgeDockService.columnWidth)
                .opacity(showsColumn ? 1 : 0)
                .scaleEffect(showsColumn ? 1 : 0.72, anchor: .trailing)
                .blur(radius: showsColumn ? 0 : 6)
                .animation(showsColumn ? .spring(response: 0.42, dampingFraction: 0.86).delay(0.08)
                                       : .easeOut(duration: 0.12), value: showsColumn)
        }
        // Held at its top or bottom, the closed panel keeps its gap from the
        // menu bar or the Dock; a page grows from there to the screen's end.
        .padding(model.placement == .bottom ? .bottom : .top,
                 model.placement == .middle || expandedItem != nil ? 0 : model.restInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: model.placement.alignment)
    }

    /// Black where it meets the edge and around the buttons; opened into a
    /// page it turns to glass toward the outer side.
    private func surface(panelness: CGFloat) -> some View {
        let shape = EdgeDockShape(panelness: panelness)
        let glass = expandedItem != nil
        return ZStack {
            glassLayer(shape).opacity(glass ? 1 : 0)
            shape.fill(LinearGradient(stops: (GlassTransparency(rawValue: transparency) ?? .medium).pageTint(glossy: glossy),
                                      startPoint: .trailing, endPoint: .leading))
                .opacity(glass ? 1 : 0)
            shine(shape).opacity(glass ? 1 : 0)
            shape.fill(Color.black).opacity(glass ? 0 : 1)
            // The rim follows only the rounded side: along the screen edge
            // it showed as a faint light line between the panel and the bezel.
            EdgeDockShape(panelness: panelness, closed: false)
                .stroke(Color.white.opacity((glass ? 0.14 : 0.10) * rimStrength / 100), lineWidth: 1)
        }
        .animation(.easeInOut(duration: 0.3), value: glass)
    }

    @ViewBuilder private func glassLayer(_ shape: EdgeDockShape) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *) {
            if glossy {
                // As the island: always the active, vivid glass, though the window never is key.
                Color.clear.glassEffect(.clear, in: shape)
                    .environment(\.appearsActive, true)
                    .materialActiveAppearance(.active)
            } else {
                Color.clear.glassEffect(.regular, in: shape)
            }
        }
#endif
    }

    /// Glossy glass: the Dynamic Island's glare and glow, kept off the black
    /// by the screen edge and growing toward the page's outer side.
    @ViewBuilder private func shine(_ shape: EdgeDockShape) -> some View {
#if compiler(>=6.2)
        if #available(macOS 26, *), glossy {
            let recipe = { var r = OMGlassRecipe.glossyLight; r.trim = 0.72; return r }()
            OMGlassSurface(recipe: recipe, shape: GlassOutline(base: shape), includesBase: false,
                           rimScale: 0, bottomGlowScale: 0.3, cornerGlareScale: 0,
                           // The tall page stretched the glare into a light haze
                           // over dark wallpapers; a third of it stays.
                           glareScale: 0.35)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.12),
                                           .init(color: .black, location: 0.5), .init(color: .black, location: 1)],
                                   startPoint: .trailing, endPoint: .leading)
                }
                .allowsHitTesting(false)
        }
#endif
    }

    @ViewBuilder private func page(_ item: EdgeDockItem) -> some View {
        switch item {
        case .calendar:
            NotchCalendarView(size: item.contentSize, edgeDock: true)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .environment(\.notchPresentation, true)
                .environment(\.notchGlassSurface, true)
                .environment(\.notchSettingsPreview, preview)
                .allowsHitTesting(!preview)
        case .scratchpad:
            withBandRow(width: item.contentSize.width) {
                if preview {
                    NotchScratchpadStill()
                } else {
                    NotchScratchpadView(service: NotchService.shared)
                        .environment(\.scratchpadSideRow, true)
                }
            }
            .foregroundStyle(.white)
            .tint(.white)
            .environment(\.colorScheme, .dark)
            .environment(\.notchPresentation, true)
            // The island's quiet fills, not a lens of its own that followed
            // the text as it was typed.
            .environment(\.notchGlassSurface, true)
            .allowsHitTesting(!preview)
        case .recorder:
            EdgeDockRecorderView(preview: preview)
                .frame(width: item.contentSize.width, height: item.contentSize.height)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .tasks:
            EdgeDockTasksView(preview: preview)
                .frame(width: item.contentSize.width, height: item.contentSize.height)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .stickers:
            EdgeDockStickersView(preview: preview)
                .frame(width: item.contentSize.width, height: item.contentSize.height)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .water:
            EdgeDockWaterView(preview: preview)
                .frame(width: item.contentSize.width, height: item.contentSize.height)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .state:
            EdgeDockStateView(preview: preview, openSettings: model.addButtons)
                .frame(width: item.contentSize.width, height: item.contentSize.height)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .projects:
            EdgeDockProjectsView(preview: preview)
                // It fills the page and keeps its content at the top, so an
                // open note can reach down to the panel's bottom inset.
                .frame(width: item.contentSize.width, height: preview ? item.contentSize.height : nil)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .income:
            EdgeDockFinanceView(preview: preview)
                .frame(width: item.contentSize.width, height: preview ? item.contentSize.height : nil)
                .foregroundStyle(.white)
                .tint(.white)
                .environment(\.colorScheme, .dark)
                .allowsHitTesting(!preview)
        case .selfWork, .avatar, .dashboard:
            // Opens its own columns; nothing is drawn inside the panel.
            Color.clear.frame(width: item.contentSize.width, height: item.contentSize.height)
        }
    }

    /// The island's top row above a page: the controls the page hands it
    /// (the scratchpad's pads, new pad, text size, preview, copy).
    private func withBandRow<Page: View>(width: CGFloat, @ViewBuilder page: () -> Page) -> some View {
        var band = NotchBand()
        band.height = NotchLayout.headerHeight
        band.side = width
        return page()
            .padding(.top, NotchLayout.headerHeight + 8)
            .overlayPreferenceValue(NotchBandKey.self, alignment: .top) { items in
                NotchBandRow(band: band) { items.leading } trailing: { items.trailing }
                    .frame(height: band.height)
            }
            .environment(\.notchBand, band)
    }

    private var column: some View {
        VStack(spacing: EdgeDockService.spacing) {
            if model.items.isEmpty {
                roundButton(symbol: "plus", selected: false, help: L10n.shared.language == .ru
                            ? "Добавить кнопки" : "Add buttons") { model.addButtons() }
            } else {
                ForEach(model.items) { item in
                    roundButton(symbol: item.symbol, selected: expandedItem == item,
                                help: item.title(L10n.shared.language == .ru)) {
                        // A drag just ended over the button is not a click.
                        if !justDragged { model.select(item) }
                    }
                    .modifier(ReorderDrag(id: item, order: model.items,
                                          step: EdgeDockService.button + EdgeDockService.spacing,
                                          dragging: $dragItem, enabled: !preview,
                                          move: { item, index in
                        var items = model.items
                        guard let from = items.firstIndex(of: item) else { return }
                        items.remove(at: from)
                        items.insert(item, at: index)
                        model.reordering = true
                        model.items = items
                    }, ended: {
                        // Saved once, on release: no settings traffic mid-drag.
                        if model.reordering {
                            let hidden = EdgeDockItem.chosen().filter { !model.items.contains($0) }
                            EdgeDockItem.setChosen(model.items + hidden)
                            model.reordering = false
                        }
                        justDragged = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { justDragged = false }
                    }))
                        // A recording goes on with the panel closed: its
                        // button says so with a red dot.
                        .overlay(alignment: .topTrailing) {
                            if item == .recorder { EdgeDockRecordingDot() }
                        }
                        // Today's water as a ring around its drop.
                        .overlay { if item == .water { EdgeDockWaterRing() } }
                        // One's state now: a ring, and its number.
                        .overlay { if item == .state { EdgeDockStateRing() } }
                        // The way to oneself: the centres' ring around ◐.
                        .overlay { if item == .selfWork { JourneyDockRing() } }
                }
            }
        }
        .overlay(alignment: .top) {
            if expandedItem == .calendar {
                calendarCountButton
                    // The board shows every event: there is nothing to count.
                    .opacity(CalendarBoard.isOpen ? 0 : 1).disabled(CalendarBoard.isOpen)
                    .offset(y: -(EdgeDockService.spacing + EdgeDockService.pin))
                    .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.12)))
            } else if expandedItem == .recorder {
                recorderCountButton
                    .offset(y: -(EdgeDockService.spacing + EdgeDockService.pin))
                    .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.12)))
            }
        }
        .overlay(alignment: .bottom) {
            if expandedItem != nil {
                pinButton
                    .offset(y: EdgeDockService.spacing + EdgeDockService.pin)
                    .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.12)))
            }
        }
    }

    /// The island's buttons: one even dark tone and a faint even ring.
    private func roundButton(symbol: String, selected: Bool, help: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if symbol == CoinsGlyph.name { CoinsGlyph() } else {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                }
            }
                .foregroundStyle(Color.white.opacity(selected ? 1 : 0.85))
                .frame(width: EdgeDockService.button, height: EdgeDockService.button)
                .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                .overlay(Circle().strokeBorder(Color.white.opacity(selected ? 0.6 : 0.16), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .allowsHitTesting(!preview)
    }

    /// How many upcoming events the calendar shows, as the island's own
    /// count: the number in orange, a menu of 1 to 10.
    private var calendarCountButton: some View {
        let ru = L10n.shared.language == .ru
        let help = ru ? "Количество ближайших событий" : "Number of upcoming events"
        let value = EdgeDockService.calendarChoices.contains(calendarShownRaw) ? calendarShownRaw : 5
        let all = EdgeDockService.calendarAll
        return NotchMenuButton(title: help, items: EdgeDockService.calendarChoices.map { choice in
            NotchMenuItem(title: choice == all ? (ru ? "Все" : "All") : "\(choice)",
                          checked: choice == value) {
                calendarShownRaw = choice
            }
        }, cornerRadius: EdgeDockService.pin / 2) {
            Text(value == all ? "–" : "\(value)")
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.orange)
                .frame(width: EdgeDockService.pin, height: EdgeDockService.pin)
                .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .help(help)
        .accessibilityValue(value == EdgeDockService.calendarAll ? (ru ? "все" : "all") : "\(value)")
        .allowsHitTesting(!preview)
    }

    /// How many of the latest recordings the recorder lists: the number in
    /// orange, a menu of 3 to 15, as the calendar's count.
    private var recorderCountButton: some View {
        let ru = L10n.shared.language == .ru
        let help = ru ? "Сколько последних записей показывать" : "How many latest recordings to show"
        let value = EdgeDockService.recorderChoices.contains(recorderShownRaw) ? recorderShownRaw : 5
        return NotchMenuButton(title: help, items: EdgeDockService.recorderChoices.map { choice in
            NotchMenuItem(title: "\(choice)", checked: choice == value) { recorderShownRaw = choice }
        }, cornerRadius: EdgeDockService.pin / 2) {
            Text("\(value)")
                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.orange)
                .frame(width: EdgeDockService.pin, height: EdgeDockService.pin)
                .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .help(help)
        .accessibilityValue("\(value)")
        .allowsHitTesting(!preview)
    }

    private var pinButton: some View {
        let ru = L10n.shared.language == .ru
        return Button { model.pinned.toggle() } label: {
            Image(systemName: model.pinned ? "pin.fill" : "pin")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(model.pinned ? 1 : 0.7))
                .frame(width: EdgeDockService.pin, height: EdgeDockService.pin)
                .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                .overlay(Circle().strokeBorder(Color.white.opacity(model.pinned ? 0.6 : 0.16), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(model.pinned ? (ru ? "Открепить" : "Unpin") : (ru ? "Закрепить" : "Pin"))
        .allowsHitTesting(!preview)
    }
}

/// Flush with the screen's right edge, with no corner anywhere. As the thin
/// line (panelness 0) each end is one long S from the edge round to the outer
/// side; as the panel (1) each end curves in from the edge, runs level and
/// rounds down. Every point blends between the two, so the line grows into
/// the panel as one shape.
private struct EdgeDockShape: Shape {
    var panelness: CGFloat
    /// Open, the outline skips its side along the screen edge.
    var closed = true

    var animatableData: CGFloat {
        get { panelness }
        set { panelness = newValue }
    }

    /// One end, from the edge to the outer side, for a top end at `y0`
    /// growing downward: two cubics joined by a level run.
    private struct End { var p0, a1, a2, j, k, b1, b2, p3: CGPoint }

    private func end(in rect: CGRect) -> End {
        let w = rect.width, h = rect.height, right = rect.maxX, left = rect.minX, y0 = rect.minY
        // The line's S, split in half so it has the panel's joints.
        let tall = min(EdgeDockService.peekCurve, h / 2)
        let p0 = CGPoint(x: right, y: y0), p3 = CGPoint(x: left, y: y0 + tall)
        let c1 = CGPoint(x: right, y: y0 + tall / 2), c2 = CGPoint(x: left, y: y0 + tall / 2)
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        let ab = mid(p0, c1), bc = mid(c1, c2), cd = mid(c2, p3), abc = mid(ab, bc), bcd = mid(bc, cd)
        let j = mid(abc, bcd)
        let line = End(p0: p0, a1: ab, a2: abc, j: j, k: j, b1: bcd, b2: cd, p3: p3)

        // The panel's corners, fitted to the size on screen.
        var s = EdgeDockService.shoulder(forWidth: w), r = EdgeDockService.corner
        if s + r > w { let f = w / (s + r); s *= f; r *= f }
        if s + r > h / 2 { let f = (h / 2) / (s + r); s *= f; r *= f }
        let c: CGFloat = 0.5523
        let panel = End(p0: p0,
                        a1: CGPoint(x: right, y: y0 + c * s),
                        a2: CGPoint(x: right - s + c * s, y: y0 + s),
                        j: CGPoint(x: right - s, y: y0 + s),
                        k: CGPoint(x: left + r, y: y0 + s),
                        b1: CGPoint(x: left + r - c * r, y: y0 + s),
                        b2: CGPoint(x: left, y: y0 + s + r - c * r),
                        p3: CGPoint(x: left, y: y0 + s + r))

        let t = min(1, max(0, panelness))
        func blend(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        return End(p0: p0, a1: blend(line.a1, panel.a1), a2: blend(line.a2, panel.a2), j: blend(line.j, panel.j),
                   k: blend(line.k, panel.k), b1: blend(line.b1, panel.b1), b2: blend(line.b2, panel.b2),
                   p3: blend(line.p3, panel.p3))
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0.5, rect.height > 1 else { return path }
        let e = end(in: rect)
        // The bottom end mirrors the top one.
        func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: rect.minY + rect.maxY - p.y) }
        path.move(to: e.p0)
        path.addCurve(to: e.j, control1: e.a1, control2: e.a2)
        path.addLine(to: e.k)
        path.addCurve(to: e.p3, control1: e.b1, control2: e.b2)
        path.addLine(to: flip(e.p3))
        path.addCurve(to: flip(e.k), control1: flip(e.b2), control2: flip(e.b1))
        path.addLine(to: flip(e.j))
        path.addCurve(to: flip(e.p0), control1: flip(e.a2), control2: flip(e.a1))
        if closed { path.closeSubpath() }
        return path
    }
}

// MARK: - Settings preview

/// The side panel as Settings shows it: opened into its first button's
/// page, against a dark strip standing in for the screen's right edge.
struct EdgeDockSettingsPreview: View {
    let items: [EdgeDockItem]
    @StateObject private var model = EdgeDockModel()

    var body: some View {
        let state: EdgeDockModel.State = items.first.map { .expanded($0) } ?? .open
        let size = EdgeDockView.formSize(state, count: items.count)
        // The wide calendar shrinks to the room there is.
        let scale: CGFloat = min(0.7, 360 / max(1, size.width))
        EdgeDockView(model: model, preview: true)
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
            .padding(.vertical, 10)
            .padding(.leading, 14)
            .background(
                LinearGradient(colors: [Color(white: 0.32), Color(white: 0.2)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onAppear { sync(state) }
            .onChange(of: items) { _, _ in sync(items.first.map { .expanded($0) } ?? .open) }
            .accessibilityHidden(true)
    }

    private func sync(_ state: EdgeDockModel.State) {
        model.items = items
        model.state = state
    }
}

extension Notification.Name {
    static let edgeDockNeedsLayout = Notification.Name("edgeDockNeedsLayout")
}

/// The red dot on the recorder's button while it records.
private struct EdgeDockRecordingDot: View {
    @ObservedObject private var recorder = EdgeDockRecorder.shared

    var body: some View {
        if recorder.state != .idle {
            Circle()
                .fill(Color(red: 1, green: 0.27, blue: 0.23))
                .frame(width: 9, height: 9)
                .overlay(Circle().strokeBorder(.black, lineWidth: 1.5))
                .opacity(recorder.state == .paused ? 0.5 : 1)
                .offset(x: 1, y: -1)
                .allowsHitTesting(false)
        }
    }
}
