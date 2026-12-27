// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The island's production event monitor runs against plain doubles. No
/// window is shown, no native monitor is installed and no key is posted.
enum NotchKeyMonitorTests {
    struct NSEvent {
        struct ModifierFlags: OptionSet {
            let rawValue: Int
            static let command = Self(rawValue: 1)
            static let control = Self(rawValue: 2)
            static let option = Self(rawValue: 4)
            static let shift = Self(rawValue: 8)
        }
        enum EventType: UInt { case leftMouseDown = 1, rightMouseDown = 3, keyDown = 10, otherMouseDown = 25 }
        struct EventTypeMask: OptionSet {
            let rawValue: UInt64
            static let leftMouseDown = Self(rawValue: 1 << 1)
            static let rightMouseDown = Self(rawValue: 1 << 3)
            static let keyDown = Self(rawValue: 1 << 10)
            static let otherMouseDown = Self(rawValue: 1 << 25)
        }
        static let mouseLocation = CGPoint.zero
        static var handler: ((Self) -> Self?)?
        var type = EventType.keyDown
        let window: Panel?
        let keyCode: UInt16
        var modifierFlags: ModifierFlags = []
        var charactersIgnoringModifiers: String?
        static func addGlobalMonitorForEvents(matching: EventTypeMask, handler: @escaping (Self) -> Void) -> Any? { nil }
        static func addLocalMonitorForEvents(matching: EventTypeMask, handler: @escaping (Self) -> Self?) -> Any? {
            self.handler = handler
            return 1
        }
    }
    final class Panel { var firstResponder: AnyObject? }
    final class NSTextView {
        let isFieldEditor: Bool
        let delegate: AnyObject? = nil
        var composing = false
        init(isFieldEditor: Bool) { self.isFieldEditor = isFieldEditor }
        func hasMarkedText() -> Bool { composing }
    }
    final class MixerPercentNativeTextField {}
    enum PlainTextEditor { static func findBarHasKeyboard(in window: Panel?) -> Bool { false } }
    final class Host { func contains(_ point: CGPoint) -> Bool { false } }
    final class AppDelegate { func isOverStatusItem(_ point: CGPoint) -> Bool { false } }
    struct Application { let delegate: AnyObject? = nil }
    static let NSApp = Application()
    enum AssistiveKeyboard { static func ownsCocoaPoint(_ point: CGPoint) -> Bool { false } }
    /// What each Escape did: the gallery toggled, Tools took it or the island closed.
    static var actions: [String] = []
    final class Launcher {
        var isEditing = false
        var visibleItems = [0, 1, 2]
        var flows: [QuickToolsSupport.GridFlow] = []
        func handlePanelKey(_ event: NSEvent, flow: QuickToolsSupport.GridFlow) -> NSEvent? {
            NotchKeyMonitorTests.actions.append("tools")
            flows.append(flow)
            return nil
        }
    }
    enum QuickLauncherService { static let shared = Launcher() }

    class State {
        var eventMonitors: [Any] = []
        var clickedSinceOpening = false
        var showsKeyboardFocus = false
        var keepsWorkingSurface = false
        let panel: Panel? = Panel()
        var windowHost: Host? = Host()
        var captureControls: Int?
        var modules = NotchModule.allCases
        var selected = NotchModule.controls
        var showingAppPanel = false
        var showingSections = false
        var showingCommandBar = false
        var geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1470, height: 956),
                                     safeAreaTop: 32, cameraWidth: 180)
        var fullWidthRow = false
        var expandedGeometry: NotchGeometry {
            var result = geometry
            result.requiresFullWidthHeader = fullWidthRow
            return result
        }
        func collapse() { NotchKeyMonitorTests.actions.append("collapse") }
        func openSettings() { NotchKeyMonitorTests.actions.append("settings") }
        func stepBack() { NotchKeyMonitorTests.actions.append("stepBack") }
        func toggleSections() { NotchKeyMonitorTests.actions.append("sections") }
        func select(_ module: NotchModule) { selected = module }
        func handleSectionKey(_ event: NSEvent) -> Bool { false }
        func handleScratchpadKey(_ event: NSEvent) -> Bool { false }
        func handleClipboardPasteKey(_ event: NSEvent) -> Bool { false }
        func ownsWindow(_ window: Panel?) -> Bool { window === panel }
    }

    static func run(_ suite: TestSuite) {
        defer {
            NSEvent.handler = nil
            actions = []
        }
        let service = Service()
        service.installEventMonitors()
        let click = NSEvent(type: .leftMouseDown, window: service.panel, keyCode: 0)
        _ = NSEvent.handler?(click)
        _ = NSEvent.handler?(NSEvent(window: Panel(), keyCode: 48))
        suite.expect(!service.showsKeyboardFocus,
                     "pointer input and keys in another window do not expose the island's automatic focus")
        let tab = NSEvent(window: service.panel, keyCode: 48)
        suite.expect(NSEvent.handler?(tab) != nil && service.showsKeyboardFocus,
                     "Tab restores visible focus and still reaches the controls for navigation")
        _ = NSEvent.handler?(click)
        suite.expect(service.showsKeyboardFocus,
                     "pointer input after keyboard navigation keeps the focused control visible")
        service.showsKeyboardFocus = false
        let backTab = NSEvent(window: service.panel, keyCode: 48, modifierFlags: .shift)
        suite.expect(NSEvent.handler?(backTab) != nil && service.showsKeyboardFocus,
                     "reverse keyboard navigation restores visible focus without consuming Shift-Tab")
        let escape = NSEvent(window: service.panel, keyCode: 53)
        actions = []
        suite.expect(NSEvent.handler?(escape) == nil && actions == ["stepBack"],
                     "without the bar, Escape steps back through the island again")
        // With no settings button in the island, Command-Comma opens its page.
        actions = []
        let commandComma = NSEvent(window: service.panel, keyCode: 43, modifierFlags: .command,
                                   charactersIgnoringModifiers: ",")
        suite.expect(NSEvent.handler?(commandComma) == nil && actions == ["settings"],
                     "Command-Comma opens the island's settings from inside it")
        // Keep open, Settings and Collapse have no button in the row; besides
        // the secondary-click menu, VoiceOver reaches them as named actions.
        let islandSource = ((try? String(contentsOfFile: "Sources/Sfera/UI/Notch/NotchView.swift",
                                         encoding: .utf8)) ?? "")
            .filter { !$0.isWhitespace }
        suite.expect([".accessibilityAction(named:service.pinned?text.unpin:text.pin){service.pinned.toggle()}",
                      ".accessibilityAction(named:l10n.s.menuSettings){service.openSettings()}",
                      ".accessibilityAction(named:text.collapse){service.collapse()}"]
                        .allSatisfy(islandSource.contains),
                     "the open island names Keep open, Settings and Collapse as accessibility actions")
        // A top row that cannot wrap the camera takes a row below it, so a
        // custom island leaves the Tools rail fewer rows than the island
        // without its page would. The arrows walk the rail the page draws.
        let launcher = QuickLauncherService.shared
        let items = launcher.visibleItems
        defer { launcher.visibleItems = items; launcher.flows = [] }
        launcher.visibleItems = Array(0..<12)
        service.selected = .controls
        service.showingSections = false
        service.showingAppPanel = false
        service.panel?.firstResponder = nil
        service.geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1710, height: 1112), safeAreaTop: 37.5,
                                         cameraWidth: 208, layout: .custom, customWidth: 480, customHeight: 330)
        service.fullWidthRow = true
        launcher.flows = []
        _ = NSEvent.handler?(NSEvent(window: service.panel, keyCode: 125))
    }
}
