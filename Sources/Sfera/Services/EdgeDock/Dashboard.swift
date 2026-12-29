// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Combine
import SwiftUI
import WebKit

/// The dashboard, on trial: Jarvis's overview over the whole screen, a page
/// of its own on Sfera's glass. What it shows is made up so far; it reads and
/// changes no records. Closed, there is no window and no page: nothing runs.
final class DashboardService {
    static let shared = DashboardService()

    private var window: DashboardWindow?
    private var pane: DashboardPane?
    private var keyMonitor: Any?
    private var screenObserver: Any?

    var isOpen: Bool { window != nil }
    /// The place on screen, as `DashboardRules.place` spells it.
    var place: String { pane?.place ?? "" }

    /// Opens it, or goes to a place in the one that is open. `done` tells
    /// whether the page came and has such a place.
    func open(at place: String? = nil, done: ((Bool) -> Void)? = nil) {
        if let pane {
            window?.makeKeyAndOrderFront(nil)
            return pane.go(to: place, done: done)
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { done?(false); return }
        SelfWorkService.shared.close()
        let window = DashboardWindow(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let pane = DashboardPane(frame: CGRect(origin: .zero, size: screen.frame.size)) { [weak self] in self?.close() }
        window.contentView = pane
        window.setFrame(screen.frame, display: false)
        self.window = window
        self.pane = pane
        fit(to: screen)
        window.alphaValue = 0
        window.orderFrontRegardless()
        window.makeKey()
        fade(window, to: 1, for: 0.22)
        pane.load()
        pane.go(to: place, done: done)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let pane = self.pane, event.window === self.window else { return event }
            // Esc is the page's: a step back, and closed from the overview.
            // While there is no page to take it, it closes at once.
            if event.keyCode == 53, !pane.isReady { self.close(); return nil }
            pane.takeKeys()
            return event
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, let window = self.window else { return }
                guard let screen = window.screen ?? NSScreen.main else { return self.close() }
                window.setFrame(screen.frame, display: true)
                self.fit(to: screen)
            }
    }

    /// The settings changed: the open one follows.
    func restyle() {
        pane?.choose(.chosen)
        pane?.reglaze()
    }

    /// Opens it with a made-up voice, to see how the look speaks.
    func showVoice() { open { [weak self] came in if came { self?.pane?.speakSample(for: 8) } } }

    /// A step back; from the overview it closes.
    func back() { pane?.back() }

    func close() {
        guard let window else { return }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        keyMonitor = nil
        screenObserver = nil
        pane?.stop()
        self.window = nil
        pane = nil
        fade(window, to: 0, for: 0.18) {
            window.orderOut(nil)
            // The page goes with its view, and its process with the page.
            window.contentView = nil
        }
    }

    private func fit(to screen: NSScreen) {
        let frame = screen.frame, seen = screen.visibleFrame
        let visible = CGRect(x: seen.minX - frame.minX, y: frame.maxY - seen.maxY, width: seen.width, height: seen.height)
        let geometry = NotchService.shared.geometry
        let island = SelfIslandControls.available(on: screen)
            ? (geometry.floats ? geometry.floatingDrop : 0) + geometry.restingSize(showsContent: false).height : 0
        pane?.room = (visible, island, DashboardRules.foot(dockHeight: seen.minY - frame.minY))
    }

    private func fade(_ window: NSWindow, to alpha: CGFloat, for time: TimeInterval, then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = time
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = alpha
        }, completionHandler: then)
    }
}

private final class DashboardWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The glass, the page over it and the close button.
final class DashboardPane: NSView, WKNavigationDelegate {
    private let glass = NSVisualEffectView()
    private let tint = NSView()
    private let under: NSView
    private let web: DashboardWeb
    private let button: NSView
    private let model: DashboardModel
    private let close: () -> Void

    private(set) var isReady = false
    /// Counts the pages asked for: a late clock of an earlier one is not this one's.
    private var turn = 0
    /// Closed: a late failure of its page is nobody's business any more.
    private var stopped = false
    private(set) var place = ""
    private var waiting: [(place: String?, done: ((Bool) -> Void)?)] = []
    private var beat: Timer?
    /// Jarvis's voice made up, until then: to see how the look speaks.
    private var sample: (from: Date, until: Date)?
    private var voice: UUID?
    private var jarvis: AnyCancellable?

    /// The screen without the menu bar and the Dock, where the island ends, and
    /// what the Dock leaves over itself.
    var room = (visible: CGRect.zero, island: CGFloat(0), foot: CGFloat(0)) { didSet { settle() } }
    /// The page's place, top-left origin.
    private(set) var page = CGRect.zero
    private var safe: CGFloat = 0
    override var isFlipped: Bool { true }

    var look: DashboardLook { model.look }
    private var file: URL? { Bundle.main.url(forResource: model.look.page, withExtension: "html") }

    init(frame: CGRect, close: @escaping () -> Void) {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        web = DashboardWeb(frame: frame, configuration: setup)
        self.close = close
        model = DashboardModel(look: .chosen)
        under = DashboardUnder(rootView: DashboardGlassView(model: model))
        let ru = L10n.shared.language == .ru
        button = DashboardButtonHost(rootView: SelfWorkRoundButton(symbol: "xmark", size: 30, help: ru ? "Закрыть" : "Close", action: close)
            .environment(\.colorScheme, .dark))
        super.init(frame: frame)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .darkAqua)
        tint.wantsLayer = true
        // Words stand on the bare glass too, so it is darker than a panel's:
        // over a white window they must still read. It is the page's darkness
        // too, laid over the whole screen: the page's own would end in a line.
        let transparency = GlassTransparency(rawValue: UserDefaults.standard.integer(forKey: DefaultsKey.glassTransparency)) ?? .medium
        tint.layer?.backgroundColor = NSColor.black.withAlphaComponent(Self.tint(transparency)).cgColor
        // The page has no ground of its own: the glass shows through.
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        web.allowsMagnification = false
        web.allowsBackForwardNavigationGestures = false
        web.alphaValue = 0
        // Held weakly: the page's settings would keep the pane for good.
        setup.userContentController.add(DashboardEar(self), name: "sfera")
        under.appearance = NSAppearance(named: .darkAqua)
        for view in [glass, tint, under, web, button] { addSubview(view) }
        dress()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    static func tint(_ transparency: GlassTransparency) -> CGFloat {
        switch transparency {
        // The dark glass under it takes its own share of the light first.
        case .low: 0.66
        case .medium: 0.52
        case .high: 0.42
        }
    }

    /// The new looks stand on a plate of their own; the screen around it stays bare.
    private func dress() {
        let before = model.look == .before
        glass.isHidden = !before
        tint.isHidden = !before
        button.isHidden = !before   // the new page has its own, in its head
        under.isHidden = before
        settle()
    }

    /// The old look stands under a strip, the new ones right under the menu bar.
    private func settle() {
        if model.look == .before {
            (page, safe) = (DashboardRules.page(visible: room.visible, islandBottom: room.island), 0)
        } else {
            (page, safe) = DashboardRules.tall(visible: room.visible, islandBottom: room.island)
            if isReady { call("Panel.safe(px, foot)", ["px": safe, "foot": room.foot]) }
        }
        needsLayout = true
    }

    /// How much darker than usual the new page lays its plate.
    static func dark(_ transparency: GlassTransparency) -> Double {
        switch transparency {
        case .low: 0.16
        case .medium: 0
        case .high: -0.14
        }
    }

    override func layout() {
        super.layout()
        glass.frame = bounds
        tint.frame = bounds
        under.frame = page
        web.frame = page
        let size = button.fittingSize, middle = DashboardRules.close(page: page)
        button.frame = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
    }

    // MARK: The page

    func load() {
        guard let file else { return fail() }
        turn += 1
        let turn = turn
        web.loadFileURL(file, allowingReadAccessTo: file)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            if let self, self.turn == turn, !self.isReady { self.fail() }
        }
    }

    /// Another look, at the same place.
    func choose(_ look: DashboardLook) {
        guard look != model.look, !stopped else { return }
        let samePage = look.page == model.look.page
        model.look = look
        if samePage {
            if isReady { call("Panel.look(n)", ["n": look.rawValue]) }
            return
        }
        if isReady { waiting.append((place, nil)) }
        isReady = false
        model.glass = nil
        web.alphaValue = 0
        dress()
        load()
    }

    /// The glass as it is chosen in the settings, told to the page.
    func reglaze() {
        let kept = UserDefaults.standard
        let glass = DashboardRules.glass(calm: kept.bool(forKey: DefaultsKey.dashboardCalm), denser: kept.bool(forKey: DefaultsKey.dashboardDenser))
        if isReady, model.look != .before { call("Panel.glass(card, see)", ["card": glass.card, "see": glass.see]) }
    }

    /// Jarvis's voice made up, to see how the look speaks; his own goes first.
    func speakSample(for time: TimeInterval) {
        sample = (Date(), Date().addingTimeInterval(time))
        speak()
    }

    private var sampleLevel: Double? {
        guard let sample, sample.until > Date() else { return nil }
        return DashboardRules.sampleLevel(at: Date().timeIntervalSince(sample.from))
    }

    /// No page came: whoever waits is told, and the glass goes.
    private func fail() {
        guard !stopped else { return }
        let asked = waiting
        waiting = []
        asked.forEach { $0.done?(false) }
        close()
    }

    func go(to place: String?, done: ((Bool) -> Void)?) {
        guard isReady else { waiting.append((place, done)); return }
        guard let place else { done?(true); return }
        call("return Panel.open(at)", ["at": place]) { done?($0 as? Bool ?? false) }
    }

    func back() { if isReady { call("Panel.back()") } else { close() } }

    func takeKeys() {
        guard let window, (window.firstResponder as? NSView)?.isDescendant(of: web) != true else { return }
        window.makeFirstResponder(web)
    }

    func stop() {
        stopped = true
        beat?.invalidate()
        beat = nil
        if let voice { JarvisGlow.shared.forget(voice) }
        voice = nil
        jarvis = nil
        let asked = waiting
        waiting = []
        asked.forEach { $0.done?(false) }
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        web.navigationDelegate = nil
        if isReady { call("Panel.pause(true)") }
        isReady = false
    }

    /// Values go in as arguments, never as a part of the script.
    private func call(_ script: String, _ values: [String: Any] = [:], then: ((Any?) -> Void)? = nil) {
        web.callAsyncJavaScript(script, arguments: values, in: nil, in: .page) { result in then?(try? result.get()) }
    }

    fileprivate func heard(_ message: WKScriptMessage) {
        // The page that was left may still have a word on its way.
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.lastPathComponent == file?.lastPathComponent,
              let body = message.body as? [String: Any] else { return }
        switch body["do"] as? String {
        case "ready" where !isReady:
            isReady = true
            if model.look == .before {
                call("Panel.veil(0)")
            } else {
                let transparency = (UserDefaults.standard.object(forKey: DefaultsKey.glassTransparency) as? Int).flatMap(GlassTransparency.init) ?? .medium
                reglaze()
                call("Panel.safe(px, foot); Panel.dark(dark); Panel.look(n)",
                     ["n": model.look.rawValue, "dark": Self.dark(transparency), "px": safe, "foot": room.foot])
            }
            NSAnimationContext.runAnimationGroup { $0.duration = 0.25; web.animator().alphaValue = 1 }
            takeKeys()
            listen()
            let asked = waiting
            waiting = []
            asked.forEach { go(to: $0.place, done: $0.done) }
        case "place": place = (body["at"] as? String).flatMap(DashboardRules.place) ?? ""
        case "glass":
            guard model.look != .before else { break }
            model.glass = DashboardGlass(body, within: page.size)
        case "close": close()
        // An answer to a made-up question stays on the page: records are not touched.
        default: break
        }
    }

    /// The page stays the page: nothing leads out of it.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let file, url.isFileURL else { return .cancel }
        return url.standardizedFileURL.path == file.standardizedFileURL.path && action.targetFrame?.isMainFrame == true ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // Another look was chosen before this one came: its page is on the way.
        if (error as NSError).code != NSURLErrorCancelled { fail() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail() }

    // MARK: The voice

    /// The brain lights with Jarvis's voice, as the edge of the screen does.
    /// The clock runs only while he speaks.
    private func listen() {
        if voice == nil { voice = JarvisGlow.shared.follow { [weak self] in self?.speak() } }
        if jarvis == nil {
            // The value comes before it is set: look at it a turn later.
            jarvis = JarvisControl.shared.$state.removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.rest() }
            ask()
        }
        rest()
        speak()
    }

    /// Whether Jarvis is there, asked again while the dashboard is open: he may
    /// be started or stopped from elsewhere.
    private func ask() {
        JarvisControl.shared.refresh { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                if let self, !self.stopped { self.ask() }
            }
        }
    }

    /// Nobody speaks: the line rests, or is gone with Jarvis.
    private func rest() {
        guard beat == nil else { return }
        tell(DashboardRules.quiet(running: JarvisControl.shared.state == .running, bridge: JarvisBridge.isEnabled), 0)
    }

    private func speak() {
        guard beat == nil, isReady, JarvisGlow.shared.voice != nil || sampleLevel != nil else { return }
        let beat = Timer(timeInterval: 1 / 20, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if let now = JarvisGlow.shared.voice { return self.tell(now.state.rawValue, now.level) }
            if let level = self.sampleLevel { return self.tell(JarvisSpeech.State.speaking.rawValue, level) }
            timer.invalidate()
            self.beat = nil
            self.rest()
        }
        RunLoop.main.add(beat, forMode: .common)
        self.beat = beat
    }

    private func tell(_ state: String, _ level: Double) {
        guard isReady else { return }
        call("Panel.voice({state, level})", ["state": state, "level": level])
    }
}

/// The glass takes no clicks: they are the page's.
private final class DashboardUnder<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A click works at once, and the page has no menu of a browser.
private final class DashboardWeb: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) { menu.removeAllItems() }
}

private final class DashboardButtonHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class DashboardEar: NSObject, WKScriptMessageHandler {
    private weak var pane: DashboardPane?
    init(_ pane: DashboardPane) { self.pane = pane }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { pane?.heard(message) }
}
