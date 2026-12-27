// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// Edge Light's controls, shared by its Settings card and its panel section.
/// Every change is written to UserDefaults; the service redraws from there.
struct EdgeLightControls: View {
    /// The panel shows brightness, tone, colour, presets and the lamp mode;
    /// Settings adds the frame's shape and the options.
    var full: Bool

    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.edgeLightEnabled) private var enabled = false
    @AppStorage(DefaultsKey.edgeLightBrightness) private var brightness = 1.0
    @AppStorage(DefaultsKey.edgeLightKelvin) private var kelvin = 4300.0
    @AppStorage(DefaultsKey.edgeLightWidth) private var width = 60.0
    @AppStorage(DefaultsKey.edgeLightOuterRadius) private var outerRadius = 82.0
    @AppStorage(DefaultsKey.edgeLightInnerRadius) private var innerRadius = 40.0
    @AppStorage(DefaultsKey.edgeLightCornerK) private var cornerK = 0.7
    @AppStorage(DefaultsKey.edgeLightSoftness) private var softness = 25.0
    @AppStorage(DefaultsKey.edgeLightLinked) private var linked = true
    @AppStorage(DefaultsKey.edgeLightFill) private var fill = false
    @AppStorage(DefaultsKey.edgeLightBelowMenuBar) private var belowMenuBar = true
    @AppStorage(DefaultsKey.edgeLightAllScreens) private var allScreens = false
    @AppStorage(DefaultsKey.edgeLightInCaptures) private var inCaptures = true
    @AppStorage(DefaultsKey.edgeLightColor) private var color = ""
    @AppStorage(DefaultsKey.edgeLightCustomRGB) private var customRaw = ""

    private var t: EdgeLightStrings { FeatureStrings.edgeLight(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            slider(t.brightness, value: $brightness, range: EdgeLight.brightnessRange, step: 0.05,
                   format: { "\(Int(($0 * 100).rounded()))%" }, note: full ? t.brightnessCaption : nil)
            toneSlider
            if !full {
                // The panel's quick width: left narrower, right wider.
                slider(t.width, value: radiusBinding($width, key: DefaultsKey.edgeLightWidth),
                       range: EdgeLight.widthRange, step: 4, format: { String(Int($0)) + "pt" })
            }
            colorRow
            presetRow
            if full {
                Divider().opacity(0.4)
                slider(t.width, value: radiusBinding($width, key: DefaultsKey.edgeLightWidth),
                       range: EdgeLight.widthRange, step: 4, format: { "\(Int($0)) pt" })
                slider(t.innerRadius, value: radiusBinding($innerRadius, key: DefaultsKey.edgeLightInnerRadius),
                       range: EdgeLight.innerRange, step: 2, format: { "\(Int($0)) pt" })
                slider(t.outerRadius, value: radiusBinding($outerRadius, key: DefaultsKey.edgeLightOuterRadius),
                       range: EdgeLight.outerRange, step: 2, format: { "\(Int($0)) pt" })
                if linked {
                    slider(t.cornerCorrection, value: radiusBinding($cornerK, key: DefaultsKey.edgeLightCornerK),
                           range: EdgeLight.cornerRange, step: 0.05, format: { "\(Int(($0 * 100).rounded()))%" },
                           note: t.linkedCaption)
                }
                slider(t.softness, value: $softness, range: EdgeLight.softRange, step: 2, format: { "\(Int($0)) pt" })
            }
        }
    }

    // MARK: Rows

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double,
                        format: @escaping (Double) -> String, note: String? = nil) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                if let note { SettingsInfoIcon(text: note) }
            }
            .frame(width: full ? 170 : 86, alignment: .leading)
            Slider(value: Binding(get: { EdgeLight.clamp(value.wrappedValue, range) },
                                  set: { value.wrappedValue = (($0 / step).rounded() * step); lightUp() }),
                   in: range) { Text(title) }
                .labelsHidden()
            Text(format(EdgeLight.clamp(value.wrappedValue, range)))
                .monospacedDigit().foregroundStyle(.secondary)
                .frame(width: full ? 56 : 46, alignment: .trailing)
        }
        .font(.system(size: full ? 13 : 12))
    }

    /// Tone runs evenly in mireds; moving it brings back white light.
    private var toneSlider: some View {
        let name = kelvin < 3500 ? t.warm : (kelvin > 5200 ? t.cool : t.neutral)
        return HStack(spacing: 10) {
            Text(t.tone).lineLimit(1).frame(width: full ? 170 : 86, alignment: .leading)
            Slider(value: Binding(get: { EdgeLight.kelvinToSlider(EdgeLight.clamp(kelvin, EdgeLight.kelvinRange)) },
                                  set: { kelvin = EdgeLight.sliderToKelvin($0); color = ""; lightUp() }),
                   in: 0...1) { Text(t.tone) }
                .labelsHidden()
            Text(full ? String(Int(kelvin)) + " K · " + name : String(Int(kelvin)) + "K")
                .monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                .frame(width: full ? 170 : 46, alignment: .trailing)
        }
        .font(.system(size: full ? 13 : 12))
        .opacity(color.isEmpty ? 1 : 0.55)
    }

    private var swatchSize: CGFloat { full ? 18 : 15 }

    private var colorRow: some View {
        HStack(spacing: full ? 6 : 2) {
            swatch(id: "", fill: Color(nsColor: NSColor(srgbRed: EdgeLight.kelvinRGB(kelvin).0,
                                                        green: EdgeLight.kelvinRGB(kelvin).1,
                                                        blue: EdgeLight.kelvinRGB(kelvin).2, alpha: 1)),
                   help: t.white)
            ForEach(EdgeLight.tints) { tint in
                swatch(id: tint.id, fill: Color(nsColor: tint.color), help: tint.title(l10n.language))
            }
            ColorPicker(t.custom, selection: customBinding, supportsOpacity: false)
                .labelsHidden()
                .fixedSize()
                .frame(width: swatchSize, height: swatchSize)
                .clipShape(Circle())
                .padding(3)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: color == "custom" ? 2 : 0))
                .help(t.custom)
            Spacer(minLength: 0)
            if full { fillChip }
        }
    }

    /// The whole-screen lamp: a word in Settings, an icon in the panel.
    private var fillChip: some View {
        Toggle(isOn: Binding(get: { fill }, set: { fill = $0; lightUp() })) {
            if full { Text(t.fill) } else { Image(systemName: "rectangle.fill") }
        }
        .toggleStyle(.button)
        .buttonStyle(KeepAwakeChipStyle(isSelected: fill))
        .fixedSize()
        .help(t.fillCaption)
    }

    private func swatch(id: String, fill swatchFill: Color, help: String) -> some View {
        Button {
            color = id
            lightUp()
        } label: {
            Circle()
                .fill(swatchFill)
                .frame(width: swatchSize, height: swatchSize)
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
                .padding(3)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: color == id ? 2 : 0))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var presetRow: some View {
        HStack(spacing: 6) {
            ForEach(EdgeLight.presets) { preset in
                Button(preset.title(l10n.language)) {
                    EdgeLight.apply(preset)
                    lightUp()
                }
                .buttonStyle(KeepAwakeChipStyle())
                .fixedSize()
            }
            Spacer(minLength: 0)
            if !full { fillChip }
        }
    }

    // MARK: Bindings

    /// The radii follow each other while linked; width and correction move
    /// the outer one.
    private func radiusBinding(_ value: Binding<Double>, key: String) -> Binding<Double> {
        Binding(get: { value.wrappedValue }, set: {
            value.wrappedValue = $0
            EdgeLight.link(from: key)
        })
    }

    private var customBinding: Binding<Color> {
        Binding(get: {
            _ = customRaw
            let (r, g, b) = EdgeLight.customRGB
            return Color(nsColor: NSColor(srgbRed: r, green: g, blue: b, alpha: 1))
        }, set: { newValue in
            guard let c = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            EdgeLight.customRGB = (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
            color = "custom"
            lightUp()
        })
    }

    /// Changing the light while it is off switches it on, as EdgeGlow did.
    private func lightUp() {
        if !enabled { EdgeLightService.shared.setOn(true) }
    }
}

/// The on/off row and the options, around the shared controls.
struct EdgeLightSettingsCard: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.edgeLightEnabled) private var enabled = false
    @AppStorage(DefaultsKey.edgeLightLinked) private var linked = true
    @AppStorage(DefaultsKey.edgeLightBelowMenuBar) private var belowMenuBar = true
    @AppStorage(DefaultsKey.edgeLightAllScreens) private var allScreens = false
    @AppStorage(DefaultsKey.edgeLightInCaptures) private var inCaptures = true
    @AppStorage(DefaultsKey.edgeLightHotkeysEnabled) private var hotkeysEnabled = true
    @ObservedObject private var service = EdgeLightService.shared

    private var t: EdgeLightStrings { FeatureStrings.edgeLight(l10n.language) }

    private func keyTitle(_ action: EdgeLight.HotkeyAction) -> String {
        switch action {
        case .toggle: return t.keyToggle
        case .brighter: return t.keyBrighter
        case .dimmer: return t.keyDimmer
        case .warmer: return t.keyWarmer
        case .cooler: return t.keyCooler
        case .fill: return t.keyFill
        case .nextColor: return t.keyNextColor
        case .white: return t.keyWhite
        }
    }

    private var hotkeysCard: some View {
        SettingsCard(title: t.hotkeysCard) {
            SettingsRow(symbol: "command", title: t.hotkeysToggle, caption: t.hotkeysCaption) {
                Toggle(t.hotkeysToggle, isOn: Binding(get: { hotkeysEnabled }, set: {
                    hotkeysEnabled = $0
                    EdgeLightService.shared.syncHotkeys()
                })).labelsHidden()
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16, alignment: .leading),
                                GridItem(.flexible(), spacing: 16, alignment: .leading)],
                      alignment: .leading, spacing: 8) {
                ForEach(EdgeLight.hotkeys, id: \.id) { key in
                    let taken = hotkeysEnabled && service.hotkeyConflicts.contains(key.label)
                    HStack(spacing: 8) {
                        Text(key.label)
                            .font(.system(size: 12, weight: .medium).monospaced())
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(Capsule().fill(.white.opacity(0.08)))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                        Text(keyTitle(key.action))
                            .font(.system(size: 12))
                            .foregroundStyle(taken ? Color.orange : .secondary)
                            .lineLimit(1)
                            .help(taken ? t.hotkeyTaken : keyTitle(key.action))
                    }
                }
            }
            .padding(.leading, 30)
            .opacity(hotkeysEnabled ? 1 : 0.45)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsCard {
                SettingsRow(symbol: "rectangle.inset.filled", title: t.enable, caption: t.enableCaption) {
                    Toggle(t.enable, isOn: Binding(get: { enabled }, set: { EdgeLightService.shared.setOn($0) }))
                        .labelsHidden()
                }
            }
            SettingsCard(title: t.frameCard) {
                EdgeLightControls(full: true)
            }
            SettingsCard(title: t.optionsCard) {
                SettingsRow(symbol: "link", title: t.linked, caption: t.linkedCaption) {
                    Toggle(t.linked, isOn: Binding(get: { linked }, set: {
                        linked = $0
                        EdgeLight.link(from: DefaultsKey.edgeLightInnerRadius)
                    })).labelsHidden()
                }
                SettingsRow(symbol: "menubar.rectangle", title: t.belowMenuBar) {
                    Toggle(t.belowMenuBar, isOn: $belowMenuBar).labelsHidden()
                }
                SettingsRow(symbol: "display.2", title: t.allScreens) {
                    Toggle(t.allScreens, isOn: $allScreens).labelsHidden()
                }
                SettingsRow(symbol: "camera.viewfinder", title: t.inCaptures) {
                    Toggle(t.inCaptures, isOn: $inCaptures).labelsHidden()
                }
            }
            hotkeysCard
        }
    }
}

/// Edge Light in the menu-bar panel: the switch, brightness, tone, colour
/// and presets.
struct EdgeLightPanelCard: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.edgeLightEnabled) private var enabled = false
    var collapsible = true

    private var t: EdgeLightStrings { FeatureStrings.edgeLight(l10n.language) }

    var body: some View {
        PanelSection(.edgeLight, title: t.title, collapsible: collapsible) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(t.enableCaption)
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.tail)
                        .help(t.enableCaption)
                    Spacer(minLength: 4)
                    Toggle(t.enable, isOn: Binding(get: { enabled }, set: { EdgeLightService.shared.setOn($0) }))
                        .labelsHidden()
                        .toggleStyle(PanelSwitchStyle())
                }
                EdgeLightControls(full: false)
            }
        }
    }
}
