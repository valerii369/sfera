// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The sounds an event reminder can play: the app's own melodies, made for
/// it, and a set of airy cosmic ones. Stored as "own:Morning"; "mac:Glass"
/// still plays macOS's sound of that name.
enum EventAlertSounds {
    typealias Melody = (id: String, ru: String, en: String)
    static let own: [Melody] = [
        ("Crystal", "Кристалл", "Crystal"), ("Kalimba", "Калимба", "Kalimba"),
        ("Vibes", "Вибрафон", "Vibes"), ("Zen", "Дзен", "Zen"),
    ]
    static let cosmic: [Melody] = [
        ("Nebula", "Туманность", "Nebula"), ("Mantra", "Мантра", "Mantra"),
    ]
    static let fallback = "own:Crystal"

    static var current: String {
        UserDefaults.standard.string(forKey: DefaultsKey.eventAlertSoundName) ?? fallback
    }

    static func title(_ id: String, ru: Bool) -> String {
        if id.hasPrefix("mac:") { return String(id.dropFirst(4)) }
        let name = String(id.dropFirst(4))
        guard let melody = (own + cosmic).first(where: { $0.id == name }) else { return name }
        return ru ? melody.ru : melody.en
    }

    private static var playing: NSSound?
    static var isPlaying: Bool { playing?.isPlaying ?? false }

    /// Plays a sound, stopping the one before so a preview never doubles.
    static func play(_ id: String) {
        playing?.stop()
        let name = String(id.dropFirst(4))
        let sound: NSSound?
        if id.hasPrefix("mac:") {
            sound = NSSound(named: NSSound.Name(name))
        } else {
            sound = Bundle.main.url(forResource: "Sfera\(name)", withExtension: "m4a", subdirectory: "Sounds")
                .flatMap { NSSound(contentsOf: $0, byReference: true) }
        }
        playing = sound ?? Bundle.main.url(forResource: "SferaCrystal", withExtension: "m4a", subdirectory: "Sounds")
            .flatMap { NSSound(contentsOf: $0, byReference: true) }
        // Its own level, under the system volume.
        let volume = UserDefaults.standard.object(forKey: DefaultsKey.eventAlertVolume) as? Double ?? 100
        playing?.volume = Float(max(0, min(100, volume)) / 100)
        playing?.play()
    }
}

/// How see-through the side panel's pages and the pop-up cards are, one
/// setting for all of them: low, medium (the default) or high.
enum GlassTransparency: Int, CaseIterable, Identifiable {
    case low = 0, medium = 1, high = 2
    var id: Int { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .low: ru ? "Слабая" : "Low"
        case .medium: ru ? "Средняя" : "Medium"
        case .high: ru ? "Сильная" : "High"
        }
    }

    /// The dark tint over a pop-up card's glass, top to bottom.
    var cardTint: [Color] {
        switch self {
        case .low: [.black.opacity(0.62), .black.opacity(0.42)]
        case .medium: [.black.opacity(0.48), .black.opacity(0.30)]
        case .high: [.black.opacity(0.34), .black.opacity(0.18)]
        }
    }

    /// The side panel's page: black at the screen edge, lighter outward.
    /// Glossy glass is clearer, so its tint stays a little deeper.
    func pageTint(glossy: Bool) -> [Gradient.Stop] {
        let (a, b, c): (Double, Double, Double) = switch (self, glossy) {
        case (.low, false): (0.94, 0.68, 0.46)
        case (.medium, false): (0.90, 0.55, 0.32)
        case (.high, false): (0.82, 0.40, 0.20)
        case (.low, true): (0.95, 0.74, 0.58)
        case (.medium, true): (0.92, 0.62, 0.46)
        case (.high, true): (0.86, 0.50, 0.34)
        }
        return [.init(color: .black, location: 0), .init(color: .black.opacity(a), location: 0.16),
                .init(color: .black.opacity(b), location: 0.5), .init(color: .black.opacity(c), location: 1)]
    }
}

/// Matte (frosted, the default) or glossy glass, as the open Dynamic Island:
/// clear glass that bends the desktop at its edges, with glare and glow.
enum GlassStyle: Int, CaseIterable, Identifiable {
    case matte = 0, glossy = 1
    var id: Int { rawValue }

    static var current: GlassStyle {
        GlassStyle(rawValue: UserDefaults.standard.integer(forKey: DefaultsKey.glassStyle)) ?? .matte
    }

    func title(_ ru: Bool) -> String {
        switch self {
        case .matte: ru ? "Матовое" : "Matte"
        case .glossy: ru ? "Глянцевое" : "Glossy"
        }
    }
}

/// A shape the glass layers can take; it cannot be inset, and a border
/// stroked on it keeps to its inner half, the thin rim the glass wants.
struct GlassOutline<S: Shape>: InsettableShape {
    var base: S
    func path(in rect: CGRect) -> Path { base.path(in: rect) }
    func inset(by amount: CGFloat) -> GlassOutline { self }
}

/// The glass and tint every pop-up card sits on, so all of them match.
struct AlertCardBackground: View {
    let shape: RoundedRectangle
    /// The side panel's latest glossy look: a little deeper, its glare a
    /// third, no corner glare, a softer glow below.
    var soft = false
    @AppStorage(DefaultsKey.glassTransparency) private var level = GlassTransparency.medium.rawValue
    @AppStorage(DefaultsKey.glassStyle) private var style = GlassStyle.matte.rawValue

    private var glossy: Bool { style == GlassStyle.glossy.rawValue }

    var body: some View {
        ZStack {
            glass
            shape.fill(LinearGradient(colors: tint, startPoint: .top, endPoint: .bottom))
            shine
        }
    }

    /// Clear glass shows more of the desktop, so a glossy card is tinted a
    /// little deeper for its text to read.
    private var tint: [Color] {
        let colors = (GlassTransparency(rawValue: level) ?? .medium).cardTint
        return glossy ? colors.map { $0.opacity(soft ? 1.45 : 1.25) } : colors
    }

    @ViewBuilder private var glass: some View {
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
        } else {
            shape.fill(.ultraThinMaterial)
        }
#else
        shape.fill(.ultraThinMaterial)
#endif
    }

    @ViewBuilder private var shine: some View {
#if compiler(>=6.2)
        if #available(macOS 26, *), glossy {
            let recipe = { var r = OMGlassRecipe.glossyLight; r.trim = 0.72; return r }()
            if soft {
                OMGlassSurface(recipe: recipe, shape: GlassOutline(base: shape), includesBase: false,
                               rimScale: 0, bottomGlowScale: 0.3, cornerGlareScale: 0, glareScale: 0.35)
                    .allowsHitTesting(false)
            } else {
                OMGlassSurface(recipe: recipe, shape: GlassOutline(base: shape), includesBase: false,
                               rimScale: 0, bottomGlowScale: 0.4, cornerGlareScale: 0.6)
                    .allowsHitTesting(false)
            }
        }
#endif
    }
}

/// Reminds of calendar events as they come: a sound and a glass card at the
/// top right, each on its own switch, at the start or a few minutes before.
final class EventAlertService {
    static let shared = EventAlertService()

    static let leadChoices = [0, 1, 5, 10, 15]
    /// Minutes a card stays; 0 keeps it until closed.
    static let stayChoices = [1, 5, 10, 0]

    private var timer: Timer?
    private var lastCheck = Date()
    /// Events already announced, by id and start, so none sounds twice.
    private var announced: Set<String> = []
    private var cards: [EventAlertPanel] = []
    private var centered: EventAlertPanel?
    /// Stacks opened into a list, by group, and the «Свернуть» chip above each.
    private var expanded: Set<String> = []
    private var chips: [String: EventAlertPanel] = [:]
    private var pendingChips: Set<String> = []
    /// The count on a closed stack's top left corner, by group.
    private var badges: [String: EventAlertPanel] = [:]
    /// How many cards a group has, and for payments their sum.
    private var infos: [String: AlertGroupInfo] = [:]
    /// The group a two-finger swipe is pulling right, and how far.
    private var swiping: String?
    private var swipeShift: CGFloat = 0
    /// How fast the fingers were going, points a second, and when last.
    private var swipeSpeed: CGFloat = 0
    private var swipeTime: TimeInterval = 0

    /// The groups whose cards stack: reminders and payments, each its own.
    static let eventGroup = "event", paymentGroup = "payment", practiceGroup = "practice"
    /// The question about one's state: one card at a time, on its own.
    static let stateGroup = "state"
    /// How far each older card's top shows above the one in front.
    private static let peekStep: CGFloat = 7

    func start() {
        guard timer == nil else { return }
        lastCheck = Date()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.check() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func check() {
        let now = Date()
        defer { lastCheck = now }
        let defaults = UserDefaults.standard
        let sound = defaults.bool(forKey: DefaultsKey.eventAlertSound)
        let popup = defaults.bool(forKey: DefaultsKey.eventAlertPopup)
        guard sound || popup else { return }
        let lead = TimeInterval(defaults.integer(forKey: DefaultsKey.eventAlertLead) * 60)
        var due: [NotchCalendarEvent] = []
        // Tasks in «Я» have their own card, with ▶.
        let ownCard = defaults.object(forKey: DefaultsKey.taskStartCard) as? Bool ?? true
        for event in NotchCalendarService.shared.events where !event.allDay && event.end > now
            && !(ownCard && event.calendar == TaskCalendar.title) {
            let at = event.start.addingTimeInterval(-lead)
            let key = "\(event.id)|\(event.start.timeIntervalSince1970)"
            // Only the moment just passed: after a sleep, nothing stale rings.
            guard at > lastCheck, at <= now, now.timeIntervalSince(at) < 120, !announced.contains(key) else { continue }
            announced.insert(key)
            due.append(event)
        }
        guard !due.isEmpty else { return }
        if sound { EventAlertSounds.play(EventAlertSounds.current) }
        if popup { due.forEach { show($0, lead: lead) } }
    }

    /// Plays the sound and shows a sample card, from Settings.
    func preview() {
        let now = Date()
        let sample = NotchCalendarEvent(id: "preview-\(now.timeIntervalSince1970)",
                                        title: L10n.shared.language == .ru ? "Пример события" : "Sample event",
                                        calendar: L10n.shared.language == .ru ? "Календарь" : "Calendar",
                                        start: now.addingTimeInterval(5 * 60), end: now.addingTimeInterval(65 * 60),
                                        allDay: false, location: "")
        EventAlertSounds.play(EventAlertSounds.current)
        show(sample, lead: 5 * 60)
    }

    /// Three reminders and three payments, one after another without a sound.
    func showSamples() {
        let now = Date()
        let colors = [NotchCalendarColor(red: 0.35, green: 0.65, blue: 1), NotchCalendarColor(red: 0.69, green: 0.45, blue: 0.95),
                      NotchCalendarColor(red: 1, green: 0.62, blue: 0.2)]
        let titles = ["Созвон с командой", "Тренировка", "Встреча с клиентом"]
        let payments = [Payment(amount: 120, currency: nil, product: "Консультация", source: "Telegram"),
                        Payment(amount: 35, currency: nil, product: "Медитация «Тишина»", source: "Бот"),
                        Payment(amount: 49, currency: nil, product: "Онлайн-курс", source: "Почта")]
        for index in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(700 * index)) { [weak self] in
                let event = NotchCalendarEvent(id: "sample-\(index)", title: titles[index], calendar: "Календарь",
                                               start: now.addingTimeInterval(TimeInterval(5 + index * 25) * 60),
                                               end: now.addingTimeInterval(TimeInterval(65 + index * 25) * 60),
                                               allDay: false, location: "", color: colors[index])
                self?.show(event, lead: 5 * 60)
                PaymentAlertService.shared.announce(payments[index], sound: false)
            }
        }
        // `--close-alerts`: the payments' stack leaves as by its ✕, to watch it go.
        if CommandLine.arguments.contains("--close-alerts") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.closeAll(Self.paymentGroup) }
        }
        if CommandLine.arguments.contains("--expand-alerts") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                self?.expand(Self.eventGroup)
                self?.expand(Self.paymentGroup)
            }
        }
    }

    private func show(_ event: NotchCalendarEvent, lead: TimeInterval) {
        let stay = UserDefaults.standard.object(forKey: DefaultsKey.eventAlertPopupStay) as? Int ?? 0
        present(stay: stay, group: Self.eventGroup) { close in
            EventAlertCard(event: event, lead: lead, close: close)
        }
    }

    /// Shows a card at the top right, stacked under any already there, for
    /// `stay` minutes or, with 0, until it is closed. Payments use it too.
    /// Cards of one `group` stack, if Settings says so: the newest in front,
    /// the older ones behind it, their top edges showing.
    func present<Content: View>(stay: Int, width: CGFloat = 320, group: String? = nil,
                                amount: (Double, String?)? = nil,
                                _ build: @escaping (_ close: @escaping () -> Void) -> Content) {
        guard let screen = NSScreen.main else { return }
        let card = EventAlertPanel(width: width, build) { [weak self] panel in self?.close(panel) }
        card.group = group
        card.amount = amount
        card.expandAction = { [weak self, weak card] in
            guard let group = card?.group else { return }
            self?.expand(group)
        }
        card.swipe = { [weak self, weak card] event in
            guard let self, let group = card?.group else { return false }
            return self.swipe(event, group: group)
        }
        cards.append(card)
        layout(on: screen, animated: false, newest: card)
        card.present()
        if stay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(stay * 60)) { [weak self, weak card] in
                guard let card else { return }
                self?.close(card)
            }
        }
    }

    /// One card in the middle of the screen, above the self-work columns,
    /// until it is closed.
    /// One card at a time, growing out of the Dynamic Island: its top on the
    /// island's, covering it, closed by its ✕.
    func presentUnderIsland<Content: View>(width: CGFloat, _ build: @escaping (_ close: @escaping () -> Void) -> Content) {
        guard let screen = NSScreen.main else { return }
        centered?.dismiss()
        let card = EventAlertPanel(width: width, build) { [weak self] panel in
            panel.dismiss()
            if self?.centered === panel { self?.centered = nil }
        }
        card.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 4)
        card.slide = CGVector(dx: 0, dy: 18)
        // Part of the island: no window shadow, whose light edge would
        // outline it brighter than the island's own rim.
        card.hasShadow = false
        let frame = screen.frame
        let geometry = NotchService.shared.geometry
        let island = geometry.restingSize(showsContent: false)
        var centreX = frame.midX, top = frame.maxY
        if geometry.screen == frame, island.width > 0, island.height > 0 {
            centreX = frame.midX + geometry.surfaceShift
            top = frame.maxY - (geometry.floats ? geometry.floatingDrop : 0)
        }
        let size = card.frame.size
        card.setFrame(CGRect(x: centreX - size.width / 2, y: top - size.height,
                             width: size.width, height: size.height).integral, display: false)
        centered = card
        card.present()
    }

    private func close(_ card: EventAlertPanel) {
        guard let index = cards.firstIndex(where: { $0 === card }) else { return }
        cards.remove(at: index)
        card.dismiss()
        relayout()
    }

    /// Closes all but the newest `keep` cards of a group, oldest first.
    func trim(group: String, keep: Int) {
        let mine = cards.filter { $0.group == group }
        guard mine.count > keep else { return }
        for card in mine.dropLast(keep) {
            cards.removeAll { $0 === card }
            card.dismiss()
        }
        relayout()
    }

    /// Keeps a group's cards on screen: a closed stack keeps its three; a list
    /// (or an opened stack) runs down to the bottom of the screen, and from
    /// there each new card pushes the oldest out.
    func trimToFit(group: String) {
        guard let screen = NSScreen.main else { return }
        if stacks(group) && !expanded.contains(group) { return trim(group: group, keep: 3) }
        let bottom = screen.visibleFrame.minY + 10
        var mine = cards.filter { $0.group == group }
        while mine.count > 1, let newest = mine.last, newest.target.minY < bottom {
            let oldest = mine.removeFirst()
            cards.removeAll { $0 === oldest }
            oldest.dismiss()
            layout(on: screen, animated: true, newest: nil)
        }
    }

    /// Lays the cards out again, as after a change in Settings.
    func relayout() {
        if let screen = NSScreen.main { layout(on: screen, animated: true, newest: nil) }
    }

    private func expand(_ group: String) {
        expanded.insert(group)
        relayout()
    }

    private func collapse(_ group: String) {
        expanded.remove(group)
        relayout()
    }

    /// Closes every card of a group, its count and bar with them: the whole
    /// stack slides off to the right as one, at the fingers' speed if swiped.
    private func closeAll(_ group: String, speed: CGFloat = 0) {
        let leaving = panels(of: group)
        cards.removeAll { $0.group == group }
        expanded.remove(group)
        badges[group] = nil
        chips[group] = nil
        pendingChips.remove(group)
        let edge = NSScreen.main?.frame.maxX ?? 0
        // One distance for all, enough to take the leftmost off the screen.
        let left = leaving.map(\.frame.minX).min() ?? edge
        let distance = max(60, edge - left + 12)
        // A flick keeps its pace; the ✕ starts the stack from rest, gently.
        let duration = speed > 0 ? min(0.36, max(0.22, Double(distance / speed) * 1.6)) : 0.46
        for panel in leaving { panel.slideAway(by: distance, duration: duration, fromRest: speed == 0) }
        // The stacks below close up once this one is mostly gone.
        DispatchQueue.main.asyncAfter(deadline: .now() + duration * 0.55) { [weak self] in self?.relayout() }
    }

    /// Two fingers to the right over a stack: the stack follows them and,
    /// let go far enough, leaves; not far enough, it comes back.
    private func swipe(_ event: NSEvent, group: String) -> Bool {
        guard stacks(group), event.momentumPhase.isEmpty, !event.phase.isEmpty else { return false }
        let fingers = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
        switch event.phase {
        case .began, .mayBegin:
            swiping = group
            swipeShift = 0
            swipeSpeed = 0
            swipeTime = event.timestamp
        case .changed:
            guard swiping == group else { return false }
            swipeShift += fingers
            let gap = event.timestamp - swipeTime
            if gap > 0 {
                // Smoothed, so one jumpy event does not decide a flick.
                swipeSpeed = swipeSpeed * 0.6 + CGFloat(Double(fingers) / gap) * 0.4
            }
            swipeTime = event.timestamp
            // To the right it follows the fingers; to the left it gives a
            // little and resists, as if held at the screen's edge.
            let shown = swipeShift >= 0 ? swipeShift : max(-18, swipeShift * 0.2)
            for panel in panels(of: group) {
                panel.setFrame(panel.target.offsetBy(dx: shown, dy: 0), display: false)
                if panel.stack.mode != .hidden {
                    // Fades slowly at first, more as it nears going.
                    let progress = min(1, max(0, shown / 260))
                    panel.alphaValue = 1 - 0.75 * progress * progress
                }
            }
        case .ended, .cancelled:
            guard swiping == group else { return false }
            swiping = nil
            // Far enough, or a quick flick to the right even if short.
            let flick = swipeSpeed > 700 && swipeShift > 24
            if event.phase == .ended, swipeShift > 90 || flick {
                closeAll(group, speed: max(swipeSpeed, 900))
            } else {
                springBack(group)
            }
            swipeShift = 0
            swipeSpeed = 0
        default:
            return swiping == group
        }
        return true
    }

    /// Let go too soon: the stack settles back where it was, its light with it.
    private func springBack(_ group: String) {
        for panel in panels(of: group) {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.38
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
                panel.animator().setFrame(panel.target, display: false)
                panel.animator().alphaValue = panel.stack.mode == .hidden ? 0 : 1
            }
        }
    }

    /// A group's cards with its count and its bar, all that moves together.
    private func panels(of group: String) -> [EventAlertPanel] {
        cards.filter { $0.group == group } + [badges[group], chips[group]].compactMap { $0 }
    }

    private func info(_ group: String) -> AlertGroupInfo {
        if let info = infos[group] { return info }
        let info = AlertGroupInfo()
        infos[group] = info
        return info
    }

    private func stacks(_ group: String?) -> Bool {
        let defaults = UserDefaults.standard
        switch group {
        case Self.eventGroup: return defaults.object(forKey: DefaultsKey.eventAlertStack) as? Bool ?? true
        case Self.paymentGroup, Self.practiceGroup: return defaults.object(forKey: DefaultsKey.paymentAlertStack) as? Bool ?? true
        default: return false
        }
    }

    /// Cards go down from the top right, below the menu bar, newest last.
    /// Reminders and payments each keep to their own block; in a stack only
    /// the newest shows whole, the two before it are behind with their top edges out, and a
    /// click opens the stack into a list with «Свернуть» above it.
    private func layout(on screen: NSScreen, animated: Bool, newest: EventAlertPanel?) {
        let area = screen.visibleFrame
        let right = area.maxX - 10
        // Below the income panel, when it is pinned there.
        var top = min(area.maxY - 10, (IncomePanelService.shared.bottom(on: screen) ?? .infinity) - 8)
        // A card on its own, or every card of a stacking group, where its oldest is.
        var blocks: [[EventAlertPanel]] = []
        var at: [String: Int] = [:]
        for card in cards {
            if let group = card.group, stacks(group) {
                if let index = at[group] { blocks[index].append(card) } else {
                    at[group] = blocks.count
                    blocks.append([card])
                }
            } else {
                blocks.append([card])
            }
        }
        expanded = expanded.filter { group in blocks.contains { $0.count > 1 && $0[0].group == group } }

        func place(_ card: EventAlertPanel, _ frame: CGRect, _ mode: AlertStackState.Mode, tap: Bool = false) {
            let changed = card.stack.mode != mode
            card.target = frame
            card.stack.tapExpands = tap
            card.ignoresMouseEvents = mode == .hidden
            if card === newest || !animated {
                card.setFrame(frame, display: false)
                card.stack.mode = mode
                if card !== newest { card.alphaValue = mode == .hidden ? 0 : 1 }
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    // Slow and soft, as the stack opens and folds; the
                    // card's own fade keeps the same time.
                    context.duration = 0.45
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.8, 0.25, 1)
                    card.animator().setFrame(frame, display: true)
                    card.animator().alphaValue = mode == .hidden ? 0 : 1
                }
                if changed { withAnimation(.timingCurve(0.25, 0.8, 0.25, 1, duration: 0.45)) { card.stack.mode = mode } }
            }
        }

        var shownChips: Set<String> = []
        var shownBadges: Set<String> = []
        for block in blocks {
            let group = block[0].group
            let stacked = block.count > 1 && stacks(group)
            if stacked, let group {
                let info = info(group)
                info.count = block.count
                let amounts = block.compactMap(\.amount)
                let codes = Set(amounts.map { $0.1 ?? PaymentCurrency.chosen.rawValue })
                if amounts.count == block.count, codes.count == 1,
                   let currency = PaymentCurrency(rawValue: codes.first!) {
                    info.sum = currency.total(amounts.reduce(0) { $0 + $1.0 })
                } else {
                    info.sum = nil
                }
            }
            if stacked, let group, !expanded.contains(group) {
                let front = block[block.count - 1]
                let peeks = min(2, block.count - 1)
                let frontTop = top - Self.peekStep * CGFloat(peeks)
                let full = front.fullSize
                // Farthest first, so the newest ends in front.
                for (index, card) in block.enumerated() {
                    let level = block.count - 1 - index
                    if level == 0 {
                        place(card, CGRect(x: right - full.width, y: frontTop - full.height,
                                           width: full.width, height: full.height), .full, tap: true)
                    } else {
                        let shown = min(level, peeks)
                        // The same card behind the newest, a little narrower,
                        // only its top edge showing; the rest hides behind.
                        let width = (full.width * (1 - 0.03 * CGFloat(shown))).rounded()
                        let height = full.height
                        let peekTop = frontTop + Self.peekStep * CGFloat(shown)
                        place(card, CGRect(x: right - full.width + (full.width - width) / 2, y: peekTop - height,
                                           width: width, height: height),
                              level <= peeks ? .peek(level) : .hidden)
                    }
                    if card !== newest { card.orderFrontRegardless() }
                }
                // The count, on the stack's top left corner, above the cards.
                let badge = badge(for: group)
                let side = badge.fullSize.width
                let corner = CGPoint(x: right - full.width + 3, y: top - 5)
                let badgeFrame = CGRect(x: corner.x - side / 2, y: corner.y - side / 2, width: side, height: side)
                if badge.isVisible { place(badge, badgeFrame, .full) } else {
                    badge.setFrame(badgeFrame, display: false)
                    badge.target = badgeFrame
                    badge.present()
                }
                shownBadges.insert(group)
                top = frontTop - full.height - 8
            } else {
                if stacked, let group {
                    let chip = chip(for: group)
                    let size = chip.fullSize
                    let frame = CGRect(x: right - size.width, y: top - size.height, width: size.width, height: size.height)
                    if chip.isVisible { place(chip, frame, .full) } else if !pendingChips.contains(group) {
                        // It comes once the cards have spread, not over them.
                        chip.setFrame(frame, display: false)
                        pendingChips.insert(group)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                            guard let self, self.pendingChips.remove(group) != nil, self.chips[group] === chip else { return }
                            chip.present()
                        }
                    }
                    shownChips.insert(group)
                    top -= size.height + 6
                }
                for card in block {
                    let size = card.fullSize
                    place(card, CGRect(x: right - size.width, y: top - size.height,
                                       width: size.width, height: size.height), .full)
                    top -= size.height + 8
                }
            }
        }
        for (group, chip) in chips where !shownChips.contains(group) {
            pendingChips.remove(group)
            chip.dismiss()
            chips[group] = nil
        }
        for (group, badge) in badges where !shownBadges.contains(group) {
            badge.dismiss()
            badges[group] = nil
        }
    }

    /// The count on a closed stack: a click opens the stack.
    private func badge(for group: String) -> EventAlertPanel {
        if let badge = badges[group] { return badge }
        let info = info(group)
        let badge = EventAlertPanel(width: 34, minHeight: 34, { _ in
            AlertCountBadge(info: info) { [weak self] in self?.expand(group) }
        }) { _ in }
        badge.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        badge.slide = CGVector(dx: 0, dy: 0)
        badge.hasShadow = false
        badge.group = group
        badge.swipe = { [weak self] event in self?.swipe(event, group: group) ?? false }
        badges[group] = badge
        return badge
    }

    /// The bar above an opened stack: ✕ for all of them and how many (with
    /// their sum) on the left, «Свернуть» on the right.
    private func chip(for group: String) -> EventAlertPanel {
        if let chip = chips[group] { return chip }
        let info = info(group)
        let width = cards.first { $0.group == group }?.fullSize.width ?? 320
        let chip = EventAlertPanel(width: width, minHeight: 24, { _ in
            AlertOpenBar(info: info, closeAll: { [weak self] in self?.closeAll(group) },
                         collapse: { [weak self] in self?.collapse(group) })
        }) { _ in }
        chip.group = group
        chip.swipe = { [weak self] event in self?.swipe(event, group: group) ?? false }
        // It fades in where it stands, without the cards' slide.
        chip.slide = CGVector(dx: 0, dy: 4)
        chip.hasShadow = false
        chips[group] = chip
        return chip
    }
}

/// How a card in a stack shows: whole, as an empty card whose top peeks
/// above the one in front (1 nearest, 2 farther), or not at all.
final class AlertStackState: ObservableObject {
    enum Mode: Equatable { case full, peek(Int), hidden }
    @Published var mode: Mode = .full
    /// The newest card of a closed stack: a click opens the stack.
    @Published var tapExpands = false
}

/// The card, or the empty card behind the newest, as the stack wants.
private struct AlertStackHost<Card: View>: View {
    @ObservedObject var state: AlertStackState
    let card: Card
    /// The card's own width: as the window narrows into a back card, the
    /// card shrinks with it instead of being cut.
    let width: CGFloat
    let expand: () -> Void

    // Pinned to the window's top left: a peeking window is only as tall as
    // its line, so the card inside must not push the content down.
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                card
                    .scaleEffect(min(1, proxy.size.width / width), anchor: .topLeading)
                    .onTapGesture { if state.tapExpands { expand() } }
                    .opacity(state.mode == .full ? 1 : 0)
                    .allowsHitTesting(state.mode == .full)
                if case .peek(let level) = state.mode {
                    AlertBackCard(level: level, scale: proxy.size.width / width)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .onTapGesture(perform: expand)
                        .transition(.opacity)
                }
            }
        }
    }
}

/// An older card behind the newest: the same glass card, empty, only its
/// top edge showing above the one in front.
private struct AlertBackCard: View {
    let level: Int
    /// Its width against the card in front: the corners round in step.
    let scale: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20 * min(1, scale), style: .continuous)
        AlertCardBackground(shape: shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(shape)
            .opacity(level == 1 ? 0.85 : 0.6)
            .contentShape(shape)
            .environment(\.colorScheme, .dark)
    }
}

/// Above an opened stack: folds it back.
private struct AlertCollapseChip: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let ru = L10n.shared.language == .ru
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.up").font(.system(size: 8.5, weight: .bold))
                Text(ru ? "Свернуть" : "Collapse").font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.82))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background { AlertCardBackground(shape: shape) }
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .environment(\.colorScheme, .dark)
    }
}

/// How many cards a stack holds and, for payments, their sum.
final class AlertGroupInfo: ObservableObject {
    @Published var count = 0
    @Published var sum: String?
}

/// The colours the count can take: glass, as the cards, or a solid colour.
enum AlertCountColor: String, CaseIterable, Identifiable {
    case glass, red, orange, green, blue, purple

    var id: String { rawValue }
    var color: Color? {
        switch self {
        case .glass: nil
        case .red: Color(red: 1, green: 0.27, blue: 0.23)
        case .orange: Color(red: 1, green: 0.58, blue: 0.1)
        case .green: Color(red: 0.2, green: 0.78, blue: 0.4)
        case .blue: Color(red: 0.2, green: 0.5, blue: 1)
        case .purple: Color(red: 0.62, green: 0.36, blue: 0.95)
        }
    }
    func name(_ ru: Bool) -> String {
        switch self {
        case .glass: ru ? "Стекло" : "Glass"
        case .red: ru ? "Красный" : "Red"
        case .orange: ru ? "Оранжевый" : "Orange"
        case .green: ru ? "Зелёный" : "Green"
        case .blue: ru ? "Синий" : "Blue"
        case .purple: ru ? "Фиолетовый" : "Purple"
        }
    }
}

/// The count on a closed stack's corner: a glass or coloured circle.
private struct AlertCountBadge: View {
    @ObservedObject var info: AlertGroupInfo
    let action: () -> Void
    @AppStorage(DefaultsKey.alertCountColor) private var colorID = AlertCountColor.glass.rawValue

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let color = (AlertCountColor(rawValue: colorID) ?? .glass).color
        Button(action: action) {
            Text("\(info.count)")
                .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background {
                    if let color {
                        shape.fill(color)
                        shape.fill(LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top, endPoint: .center))
                    } else {
                        AlertCardBackground(shape: shape)
                        shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom))
                    }
                }
                .overlay(shape.strokeBorder(Color.white.opacity(color == nil ? 0.32 : 0.3), lineWidth: color == nil ? 0.8 : 0.6))
                .clipShape(shape)
                .contentShape(shape)
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
        .frame(width: 34, height: 34)
        .environment(\.colorScheme, .dark)
    }
}

/// Above an opened stack: ✕ for all its cards and how many, with their sum,
/// on the left; «Свернуть» on the right.
private struct AlertOpenBar: View {
    @ObservedObject var info: AlertGroupInfo
    let closeAll: () -> Void
    let collapse: () -> Void
    @State private var hovering = false

    var body: some View {
        let ru = L10n.shared.language == .ru
        let round = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 6) {
            Button(action: closeAll) {
                Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.82))
                    .frame(width: 24, height: 24)
                    .background { AlertCardBackground(shape: round) }
                    .overlay(round.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                    .clipShape(round)
                    .contentShape(round)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(ru ? "Закрыть все" : "Close all")
            count
            Spacer(minLength: 0)
            AlertCollapseChip(action: collapse).fixedSize()
        }
        .environment(\.colorScheme, .dark)
    }

    private var count: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 5) {
            Text("\(info.count)").foregroundStyle(.white.opacity(0.88))
            if let sum = info.sum {
                Text("·").foregroundStyle(.white.opacity(0.45))
                Text(sum).foregroundStyle(Color(red: 0.25, green: 0.86, blue: 0.5))
            }
        }
        .font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
        .clipShape(shape)
    }
}

/// One reminder card: glass, in the app's dark style, closed by its ✕.
final class EventAlertPanel: NSPanel {
    let stack = AlertStackState()
    /// Its stack: reminders, payments, or none.
    var group: String?
    /// Its size as a whole card; a peeking card's window is only its line.
    private(set) var fullSize = CGSize.zero
    /// Where the last layout sent it, while it may still be moving there.
    var target = CGRect.zero
    var expandAction: () -> Void = {}
    /// A payment's amount and currency, for the stack's sum.
    var amount: (Double, String?)?
    /// Takes a two-finger scroll; true when it was used.
    var swipe: ((NSEvent) -> Bool)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, let swipe, swipe(event) { return }
        super.sendEvent(event)
    }

    init<Content: View>(width: CGFloat = 320, minHeight: CGFloat = 60,
                        _ build: (_ close: @escaping () -> Void) -> Content,
                        close: @escaping (EventAlertPanel) -> Void) {
        super.init(contentRect: CGRect(origin: .zero, size: CGSize(width: width, height: 80)),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        alphaValue = 0
        var closeSelf: () -> Void = {}
        let card = build { closeSelf() }
        // As tall as its text, one line of title or two, measured at the
        // card's width before the window takes that size.
        let measured = NSHostingController(rootView: card)
            .sizeThatFits(in: CGSize(width: width, height: 900))
        var expandSelf: () -> Void = {}
        let view = NSHostingView(rootView: AlertStackHost(state: stack, card: card, width: width, expand: { expandSelf() }))
        view.sizingOptions = []
        contentView = view
        fullSize = CGSize(width: width, height: ceil(max(minHeight, measured.height)))
        setContentSize(fullSize)
        closeSelf = { [weak self] in
            guard let self else { return }
            close(self)
        }
        expandSelf = { [weak self] in self?.expandAction() }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }

    /// Where it comes from and goes back to: the right, or the island above.
    var slide = CGVector(dx: 24, dy: 0)

    func present() {
        let end = frame
        setFrame(end.offsetBy(dx: slide.dx, dy: slide.dy), display: false)
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            animator().setFrame(end, display: true)
            animator().alphaValue = 1
        }
    }

    /// Off to the right, fading, as a closed stack leaves: it starts at the
    /// speed it already has and eases out, never stopping before it goes.
    func slideAway(by distance: CGFloat, duration: TimeInterval, fromRest: Bool = false) {
        ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            // From rest it gathers speed, then glides; already moving, it goes on.
            context.timingFunction = fromRest ? CAMediaTimingFunction(controlPoints: 0.45, 0, 0.25, 1)
                                              : CAMediaTimingFunction(controlPoints: 0.25, 0.55, 0.35, 1)
            animator().setFrame(frame.offsetBy(dx: distance, dy: 0), display: false)
        }, completionHandler: { [weak self] in self?.orderOut(nil) })
        // The fade keeps a beat behind, so it is seen moving before it melts.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration * 0.95
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.55, 0, 0.75, 1)
            animator().alphaValue = 0
        }
    }

    func dismiss() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
            animator().setFrame(frame.offsetBy(dx: slide.dx, dy: slide.dy), display: true)
        }, completionHandler: { [weak self] in self?.orderOut(nil) })
    }
}

private struct EventAlertCard: View {
    let event: NotchCalendarEvent
    let lead: TimeInterval
    let close: () -> Void
    @State private var hovering = false
    @AppStorage(DefaultsKey.eventAlertRim) private var rim = 100.0

    private var ru: Bool { L10n.shared.language == .ru }
    private var when: String {
        let minutes = Int((event.start.timeIntervalSinceNow / 60).rounded())
        if minutes <= 0 { return ru ? "Начинается сейчас" : "Starting now" }
        return ru ? "Через \(minutes) мин" : "In \(minutes) min"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        // Spaced so the gaps between the three lines look the same.
        VStack(alignment: .leading, spacing: 0) {
            Text(when)
                .font(.system(size: 10.5, weight: .regular))
                .foregroundStyle(.mint)
                .padding(.bottom, 2)
            Text(event.title.isEmpty ? (ru ? "Без названия" : "Untitled") : event.title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 3.5)
            HStack(spacing: 6) {
                (Text(event.start, format: .dateTime.hour().minute()) + Text(" · ")
                    + Text(event.end, format: .dateTime.hour().minute()))
                    .monospacedDigit()
                Circle().fill(event.color.color).frame(width: 6, height: 6)
                Text(event.calendar).lineLimit(1)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.white.opacity(0.65))
        }
        // The calendar's colour beside the text, as tall as it.
        .padding(.leading, 13)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(event.color.color).frame(width: 3)
        }
        // Room on the right for the close button in the corner.
        .padding(.trailing, 32)
        .padding(.leading, 14).padding(.vertical, 14)
        .frame(width: 320, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // The same gap above it and to its right.
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(hovering ? 0.16 : 0.08)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(ru ? "Закрыть" : "Close")
            .padding(10)
        }
        .foregroundStyle(.white)
        .background { AlertCardBackground(shape: shape) }
        .overlay(shape.strokeBorder(Color.white.opacity(0.14 * rim / 100), lineWidth: 1))
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }
}
