// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Edge Light: a glowing frame around the screen, like a ring lamp for calls,
/// or the whole screen as a lamp for a wall. Ported from the standalone
/// EdgeGlow app: brightness up to 150 % (past 100 % the frame uses the
/// display's extended range), white by colour temperature or a colour,
/// width, outer and inner corner radius and a soft inner edge.
///
/// Click-through windows, one per screen, draw the frame. Nothing exists
/// while the feature is off.
final class EdgeLightService: ObservableObject {
    static let shared = EdgeLightService()

    private var windows: [NSWindow] = []
    private var lastHeadroom: [CGFloat] = []
    private var headroomTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var layoutSignature = ""
    private var pendingRefresh = false
    private var hotkeys: [QuickToolHotkey] = []
    /// Keys macOS refused because another app holds them, as "⌃⌥L".
    @Published private(set) var hotkeyConflicts: [String] = []

    private init() {}

    var isOn: Bool {
        AppFeature.edgeLight.isAvailable && UserDefaults.standard.bool(forKey: DefaultsKey.edgeLightEnabled)
    }

    func syncWithPreferences() {
        EdgeLight.importEdgeGlowOnce()
        if isOn { start() } else { stop() }
        syncHotkeys()
    }

    // MARK: Hotkeys

    /// EdgeGlow's keys, kept as they were: they work while the feature is
    /// installed, even with the light off, so ⌃⌥L can switch it on.
    func syncHotkeys() {
        let wanted = AppFeature.edgeLight.isAvailable
            && UserDefaults.standard.bool(forKey: DefaultsKey.edgeLightHotkeysEnabled)
        if hotkeys.isEmpty {
            hotkeys = EdgeLight.hotkeys.map { QuickToolHotkey(id: $0.id) }
        }
        var conflicts: [String] = []
        for (hotkey, key) in zip(hotkeys, EdgeLight.hotkeys) {
            hotkey.onPress = { [weak self] in self?.perform(key.action) }
            let shortcut = GlobalShortcut(keyCode: key.keyCode, modifiers: [.control, .option])
            if !hotkey.sync(enabled: wanted, shortcut: shortcut, storageKey: "edgeLightHotkey.\(key.id)") {
                conflicts.append(key.label)
            }
        }
        if conflicts != hotkeyConflicts { hotkeyConflicts = conflicts }
    }

    private func perform(_ action: EdgeLight.HotkeyAction) {
        let d = UserDefaults.standard
        let wasOn = isOn
        switch action {
        case .toggle:
            setOn(!wasOn)
            return
        case .brighter:
            EdgeLight.set(DefaultsKey.edgeLightBrightness, EdgeLight.clamp(EdgeLight.brightness + 0.1, EdgeLight.brightnessRange))
        case .dimmer:
            EdgeLight.set(DefaultsKey.edgeLightBrightness, EdgeLight.clamp(EdgeLight.brightness - 0.1, EdgeLight.brightnessRange))
        case .warmer:
            if EdgeLight.color.isEmpty {
                EdgeLight.set(DefaultsKey.edgeLightKelvin, EdgeLight.clamp(EdgeLight.kelvin - 500, EdgeLight.kelvinRange))
            } else { EdgeLight.stepColor(-1) }
        case .cooler:
            if EdgeLight.color.isEmpty {
                EdgeLight.set(DefaultsKey.edgeLightKelvin, EdgeLight.clamp(EdgeLight.kelvin + 500, EdgeLight.kelvinRange))
            } else { EdgeLight.stepColor(+1) }
        case .fill:
            d.set(!EdgeLight.fill, forKey: DefaultsKey.edgeLightFill)
        case .nextColor:
            EdgeLight.stepColor(+1)
        case .white:
            d.set("", forKey: DefaultsKey.edgeLightColor)
        }
        // Any change lights the frame, as in EdgeGlow.
        if !wasOn { setOn(true) }
    }

    func setOn(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: DefaultsKey.edgeLightEnabled)
        syncWithPreferences()
    }

    private func start() {
        installObservers()
        rebuild()
        if headroomTimer == nil {
            // The extended range headroom follows the display's brightness:
            // redraw when it changes so a boosted frame keeps its colour.
            headroomTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                guard let self, EdgeLight.brightness > 1 else { return }
                let now = self.windows.map { $0.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1 }
                if now != self.lastHeadroom { self.lastHeadroom = now; self.redraw() }
            }
        }
    }

    func stop() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        headroomTimer?.invalidate(); headroomTimer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        // Settings still change while off; turning on reads them fresh.
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        defaultsObserver = nil
        layoutSignature = ""
    }

    private func installObservers() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.rebuild() }
        }
        if defaultsObserver == nil {
            defaultsObserver = NotificationCenter.default.addObserver(
                forName: UserDefaults.didChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.scheduleRefresh() }
        }
    }

    /// Many keys change at once (a preset); one refresh covers them.
    private func scheduleRefresh() {
        guard !pendingRefresh else { return }
        pendingRefresh = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingRefresh = false
            guard self.isOn else { self.stop(); return }
            if EdgeLight.layoutSignature != self.layoutSignature { self.rebuild() } else { self.redraw() }
        }
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        layoutSignature = EdgeLight.layoutSignature
        guard isOn, let primary = NSScreen.screens.first else { return }
        let screens = EdgeLight.allScreens ? NSScreen.screens : [primary]
        for screen in screens {
            var frame = screen.frame
            // The whole-screen lamp keeps the primary menu bar open, so
            // there is always somewhere to switch it off.
            let keepMenuBar = EdgeLight.fill && screen == primary
            if EdgeLight.belowMenuBar || keepMenuBar {
                var menuBar = screen.frame.maxY - screen.visibleFrame.maxY
                if keepMenuBar { menuBar = max(menuBar, screen.safeAreaInsets.top, NSStatusBar.system.thickness) }
                frame.size.height -= max(0, menuBar)
            }
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(frame, display: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none
            window.level = .statusBar
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.sharingType = EdgeLight.inCaptures ? .readOnly : .none
            window.contentView = EdgeLightRingView(frame: NSRect(origin: .zero, size: frame.size))
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    private func redraw() {
        for window in windows {
            window.contentView?.needsDisplay = true
            window.contentView?.displayIfNeeded()
        }
    }
}

/// Edge Light's settings, colours and presets.
enum EdgeLight {
    private static var d: UserDefaults { .standard }

    static let brightnessRange = 0.05...1.5
    static let kelvinRange = 2500.0...7500.0
    static let widthRange = 4.0...240.0
    static let outerRange = 0.0...280.0
    static let innerRange = 0.0...200.0
    static let cornerRange = 0.3...1.0
    static let softRange = 0.0...80.0

    static var brightness: Double { clamp(d.double(forKey: DefaultsKey.edgeLightBrightness), brightnessRange) }
    static var kelvin: Double { clamp(d.double(forKey: DefaultsKey.edgeLightKelvin), kelvinRange) }
    static var width: Double { clamp(d.double(forKey: DefaultsKey.edgeLightWidth), widthRange) }
    static var outerRadius: Double { clamp(d.double(forKey: DefaultsKey.edgeLightOuterRadius), outerRange) }
    static var innerRadius: Double { clamp(d.double(forKey: DefaultsKey.edgeLightInnerRadius), innerRange) }
    static var cornerK: Double { clamp(d.double(forKey: DefaultsKey.edgeLightCornerK), cornerRange) }
    static var softness: Double { clamp(d.double(forKey: DefaultsKey.edgeLightSoftness), softRange) }
    static var linked: Bool { d.bool(forKey: DefaultsKey.edgeLightLinked) }
    static var fill: Bool { d.bool(forKey: DefaultsKey.edgeLightFill) }
    static var belowMenuBar: Bool { d.bool(forKey: DefaultsKey.edgeLightBelowMenuBar) }
    static var allScreens: Bool { d.bool(forKey: DefaultsKey.edgeLightAllScreens) }
    static var inCaptures: Bool { d.bool(forKey: DefaultsKey.edgeLightInCaptures) }
    /// "" is white by temperature; otherwise a tint id or "custom".
    static var color: String { d.string(forKey: DefaultsKey.edgeLightColor) ?? "" }

    /// What changes the windows rather than only their drawing.
    static var layoutSignature: String {
        "\(fill)|\(belowMenuBar)|\(allScreens)|\(inCaptures)"
    }

    static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        min(range.upperBound, max(range.lowerBound, value))
    }

    struct Tint: Identifiable {
        let id: String
        let ru: String
        let en: String
        let rgb: (Double, Double, Double)
        func title(_ language: AppLanguage) -> String { language == .ru ? ru : en }
        var color: NSColor { NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1) }
    }

    static let tints: [Tint] = [
        Tint(id: "red", ru: "Красный", en: "Red", rgb: (1, 0, 0)),
        Tint(id: "orange", ru: "Оранжевый", en: "Orange", rgb: (1, 0.42, 0)),
        Tint(id: "yellow", ru: "Жёлтый", en: "Yellow", rgb: (1, 0.85, 0)),
        Tint(id: "green", ru: "Зелёный", en: "Green", rgb: (0, 1, 0.15)),
        Tint(id: "aqua", ru: "Аква", en: "Aqua", rgb: (0, 1, 0.8)),
        Tint(id: "sky", ru: "Голубой", en: "Sky", rgb: (0, 0.6, 1)),
        Tint(id: "blue", ru: "Синий", en: "Blue", rgb: (0.1, 0.2, 1)),
        Tint(id: "purple", ru: "Фиолетовый", en: "Purple", rgb: (0.55, 0.1, 1)),
        Tint(id: "pink", ru: "Розовый", en: "Pink", rgb: (1, 0.1, 0.6)),
    ]

    /// The colour from the picker, sRGB 0…1, stored as "r,g,b".
    static var customRGB: (Double, Double, Double) {
        get {
            let parts = (d.string(forKey: DefaultsKey.edgeLightCustomRGB) ?? "").split(separator: ",").compactMap { Double($0) }
            return parts.count == 3 ? (parts[0], parts[1], parts[2]) : (1, 1, 1)
        }
        set { d.set("\(newValue.0),\(newValue.1),\(newValue.2)", forKey: DefaultsKey.edgeLightCustomRGB) }
    }

    static func currentRGB() -> (Double, Double, Double) {
        let id = color
        if id == "custom" { return customRGB }
        if let tint = tints.first(where: { $0.id == id }) { return tint.rgb }
        return kelvinRGB(kelvin)
    }

    /// The tone slider runs evenly in mireds, so warm to cool reads evenly by eye.
    private static let miredWarm = 1e6 / 2500, miredCool = 1e6 / 7500
    static func kelvinToSlider(_ k: Double) -> Double { (miredWarm - 1e6 / k) / (miredWarm - miredCool) }
    static func sliderToKelvin(_ t: Double) -> Double {
        ((1e6 / (miredWarm - t * (miredWarm - miredCool))) / 50).rounded() * 50
    }

    /// Colour of a black body (Tanner Helland's approximation).
    static func kelvinRGB(_ kelvin: Double) -> (Double, Double, Double) {
        let t = kelvin / 100
        var r: Double, g: Double, b: Double
        if t <= 66 {
            r = 255
            g = 99.4708025861 * log(t) - 161.1195681661
        } else {
            r = 329.698727446 * pow(t - 60, -0.1332047592)
            g = 288.1221695283 * pow(t - 60, -0.0755148492)
        }
        if t >= 66 { b = 255 } else if t <= 19 { b = 0 } else { b = 138.5177312231 * log(t - 10) - 305.0447927307 }
        func n(_ x: Double) -> Double { min(255, max(0, x)) / 255 }
        return (n(r), n(g), n(b))
    }

    /// Up to 1, brightness is opacity; past it, a gain in extended range,
    /// scaled as a whole so the colour keeps its hue against the headroom.
    static func glowColor(_ rgb: (Double, Double, Double), brightness: Double, headroom: Double) -> CGColor {
        let (r, g, b) = rgb
        let peak = max(r, g, b, 0.001)
        let gain = min(max(1, brightness), max(1, headroom) / peak)
        let alpha = min(1, brightness)
        func c(_ x: Double) -> CGFloat { CGFloat(x * gain) }
        let space = CGColorSpace(name: CGColorSpace.extendedSRGB)!
        return CGColor(colorSpace: space, components: [c(r), c(g), c(b), CGFloat(alpha)])!
    }

    // MARK: Changes

    static func set(_ key: String, _ value: Double) { d.set(value, forKey: key) }

    /// Linked radii: outer = inner + width × corner correction. 100 % is a
    /// band of even width; less rounds the inner corner a touch more, which
    /// reads as even by eye next to the soft edge.
    static func link(from key: String) {
        guard linked else { return }
        let w = width * cornerK
        if key == DefaultsKey.edgeLightOuterRadius {
            set(DefaultsKey.edgeLightInnerRadius, clamp(max(0, outerRadius - w), innerRange))
        } else {
            set(DefaultsKey.edgeLightOuterRadius, clamp(innerRadius + w, outerRange))
        }
    }

    struct Preset: Identifiable {
        let id: String
        let ru: String
        let en: String
        let values: [String: Double]
        func title(_ language: AppLanguage) -> String { language == .ru ? ru : en }
    }

    static let presets: [Preset] = [
        Preset(id: "call", ru: "Звонок", en: "Call", values: [
            DefaultsKey.edgeLightBrightness: 0.9, DefaultsKey.edgeLightKelvin: 4500, DefaultsKey.edgeLightWidth: 70,
            DefaultsKey.edgeLightInnerRadius: 44, DefaultsKey.edgeLightSoftness: 25]),
        Preset(id: "evening", ru: "Вечер", en: "Evening", values: [
            DefaultsKey.edgeLightBrightness: 0.6, DefaultsKey.edgeLightKelvin: 2800, DefaultsKey.edgeLightWidth: 50,
            DefaultsKey.edgeLightInnerRadius: 40, DefaultsKey.edgeLightSoftness: 25]),
        Preset(id: "day", ru: "День", en: "Day", values: [
            DefaultsKey.edgeLightBrightness: 1.0, DefaultsKey.edgeLightKelvin: 6200, DefaultsKey.edgeLightWidth: 90,
            DefaultsKey.edgeLightInnerRadius: 48, DefaultsKey.edgeLightSoftness: 25]),
        Preset(id: "thin", ru: "Тонкая", en: "Thin", values: [
            DefaultsKey.edgeLightBrightness: 0.8, DefaultsKey.edgeLightKelvin: 4300, DefaultsKey.edgeLightWidth: 16,
            DefaultsKey.edgeLightInnerRadius: 24, DefaultsKey.edgeLightSoftness: 6]),
    ]

    // MARK: Hotkeys

    enum HotkeyAction { case toggle, brighter, dimmer, warmer, cooler, fill, nextColor, white }

    struct Hotkey {
        let id: UInt32
        let keyCode: Int64
        let label: String
        let action: HotkeyAction
    }

    /// ⌃⌥ with L, arrows, F, C and W, as in EdgeGlow. Ids 90–97 are free
    /// among the quick tool hotkeys.
    static let hotkeys: [Hotkey] = [
        Hotkey(id: 90, keyCode: 37, label: "⌃⌥L", action: .toggle),
        Hotkey(id: 91, keyCode: 126, label: "⌃⌥↑", action: .brighter),
        Hotkey(id: 92, keyCode: 125, label: "⌃⌥↓", action: .dimmer),
        Hotkey(id: 93, keyCode: 123, label: "⌃⌥←", action: .warmer),
        Hotkey(id: 94, keyCode: 124, label: "⌃⌥→", action: .cooler),
        Hotkey(id: 95, keyCode: 3, label: "⌃⌥F", action: .fill),
        Hotkey(id: 96, keyCode: 8, label: "⌃⌥C", action: .nextColor),
        Hotkey(id: 97, keyCode: 13, label: "⌃⌥W", action: .white),
    ]

    /// The next colour among the tints and the custom one; from white the
    /// first tint (or the last when going back).
    static func stepColor(_ direction: Int) {
        let ids = tints.map(\.id) + ["custom"]
        let next: String
        if let i = ids.firstIndex(of: color) {
            next = ids[(i + direction + ids.count) % ids.count]
        } else {
            next = direction > 0 ? ids[0] : ids[ids.count - 2]
        }
        d.set(next, forKey: DefaultsKey.edgeLightColor)
    }

    static func apply(_ preset: Preset) {
        for (key, value) in preset.values { set(key, value) }
        // A preset with a tone goes back to white light, and a frame.
        d.set("", forKey: DefaultsKey.edgeLightColor)
        d.set(false, forKey: DefaultsKey.edgeLightFill)
        link(from: DefaultsKey.edgeLightInnerRadius)
    }

    // MARK: EdgeGlow

    /// Once, the standalone EdgeGlow app's settings become Edge Light's,
    /// so the frame looks as it did there.
    static func importEdgeGlowOnce() {
        guard !d.bool(forKey: DefaultsKey.edgeLightImported) else { return }
        d.set(true, forKey: DefaultsKey.edgeLightImported)
        guard let glow = UserDefaults(suiteName: "local.valerii.edgeglow"),
              glow.object(forKey: "width") != nil else { return }
        let numbers: [(String, String)] = [
            ("brightness", DefaultsKey.edgeLightBrightness), ("kelvin", DefaultsKey.edgeLightKelvin),
            ("width", DefaultsKey.edgeLightWidth), ("outerR", DefaultsKey.edgeLightOuterRadius),
            ("innerR", DefaultsKey.edgeLightInnerRadius), ("linkK", DefaultsKey.edgeLightCornerK),
            ("soft", DefaultsKey.edgeLightSoftness)]
        for (from, to) in numbers where glow.object(forKey: from) != nil { d.set(glow.double(forKey: from), forKey: to) }
        let flags: [(String, String)] = [
            ("linked", DefaultsKey.edgeLightLinked), ("belowMenuBar", DefaultsKey.edgeLightBelowMenuBar),
            ("allScreens", DefaultsKey.edgeLightAllScreens), ("inCapture", DefaultsKey.edgeLightInCaptures),
            ("fill", DefaultsKey.edgeLightFill)]
        for (from, to) in flags where glow.object(forKey: from) != nil { d.set(glow.bool(forKey: from), forKey: to) }
        if let color = glow.string(forKey: "color") { d.set(color, forKey: DefaultsKey.edgeLightColor) }
        if let rgb = glow.array(forKey: "customRGB") as? [Double], rgb.count == 3 { customRGB = (rgb[0], rgb[1], rgb[2]) }
    }
}

/// The frame itself, in a floating point, extended range layer so colour
/// values above 1 shine brighter than regular white.
final class EdgeLightRingView: NSView {
    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsFormat = .RGBA16Float
        if #available(macOS 26.0, *) {
            layer?.preferredDynamicRange = .high
        } else {
            layer?.wantsExtendedDynamicRangeContent = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let headroom = Double(window?.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1)
        let color = EdgeLight.glowColor(EdgeLight.currentRGB(), brightness: EdgeLight.brightness, headroom: headroom)
        if EdgeLight.fill {
            ctx.setFillColor(color)
            ctx.fill(bounds)
            return
        }
        let w = CGFloat(EdgeLight.width)
        let outer = bounds
        let inner = bounds.insetBy(dx: w, dy: w)
        guard inner.width > 2, inner.height > 2 else { return }
        let oR = min(CGFloat(EdgeLight.outerRadius), outer.width / 2, outer.height / 2)
        let iR = min(CGFloat(EdgeLight.innerRadius), inner.width / 2, inner.height / 2)
        let path = CGMutablePath()
        path.addPath(CGPath(roundedRect: outer, cornerWidth: oR, cornerHeight: oR, transform: nil))
        path.addPath(CGPath(roundedRect: inner, cornerWidth: iR, cornerHeight: iR, transform: nil))
        let soft = CGFloat(EdgeLight.softness) * (window?.backingScaleFactor ?? 2)
        ctx.saveGState()
        if soft > 0 { ctx.setShadow(offset: .zero, blur: soft, color: color) }
        ctx.setFillColor(color)
        ctx.addPath(path)
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
    }
}
