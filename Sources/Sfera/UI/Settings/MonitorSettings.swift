// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// The "Monitor" settings page: pick what shows next to the menu bar icon, how
/// it looks and how often it refreshes, which blocks appear in the panel, when
/// to warn, and which metrics draw a history graph. Everything is opt-in or
/// reversible, so users keep only what they find useful. The live menu bar
/// preview stays pinned while the choices that change it scroll under it.
struct MonitorSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared

    @AppStorage(DefaultsKey.menuBarCombineTemperatures) private var combineTemperatures = true
    @AppStorage(DefaultsKey.menuBarSeparateMetrics) private var separateMetrics = false
    @AppStorage(DefaultsKey.menuBarMetricSpacing) private var metricSpacing = "standard"
    @AppStorage(DefaultsKey.menuBarMetricAppearance) private var metricAppearance = "values"
    @AppStorage(DefaultsKey.menuBarHideIconWithMetrics) private var hideIconWithMetrics = false
    @AppStorage(DefaultsKey.monitorInterval) private var interval = 2
    @AppStorage(DefaultsKey.monitorGraphScale) private var graphScale = true
    @AppStorage(DefaultsKey.temperatureUnit) private var temperatureUnit = TemperatureUnit.celsius.rawValue
    @AppStorage(DefaultsKey.networkSpeedUnit) private var networkSpeedUnit = NetworkSpeedUnit.bytes
    @AppStorage(DefaultsKey.monitorMemoryMetric) private var memoryMetric = "used"

    var body: some View {
        // A plain stack, not a lazy one: a lazy stack estimates the rows it
        // has not built yet, and with the taller Bars options this page kept
        // it re-measuring and re-anchoring without ever settling, which hung
        // Settings on the first scroll. Pinned headers exist only on lazy
        // stacks, so the preview sits above the scroll view instead, where it
        // also stays in view for the shared units further down that change it.
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                SettingsPageTitle(l10n.s.tabMonitor, note: FeatureStrings.settingsPages(l10n.language).monitorDescription)
                MenuBarMetricsPreview().help(l10n.s.monitorMenuBarPreview)
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding([.horizontal, .top], SettingsMetrics.page)
            .padding(.bottom, SettingsMetrics.cardGap)
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsMetrics.cardGap) {
                    menuBarCard
                    menuBarStyleCard
                    panelCard
                    readingsCard
                    alertsCard
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding([.horizontal, .bottom], SettingsMetrics.page)
            }
        }
        .toggleStyle(PanelSwitchStyle())
        .onAppear {
            interval = Defaults.sanitizedMonitorInterval(interval)
            metricAppearance = Defaults.sanitizedMenuBarMetricAppearance(metricAppearance)
            if TemperatureUnit(rawValue: temperatureUnit) == nil {
                temperatureUnit = TemperatureUnit.celsius.rawValue
            }
            memoryMetric = Defaults.sanitizedMonitorMemoryMetric(memoryMetric)
        }
    }

    private var appearanceStrings: MenuBarAppearanceStrings {
        FeatureStrings.menuBarAppearance(l10n.language)
    }

    private var appearance: MenuBarMetricAppearance {
        MenuBarMetricAppearance(rawValue: Defaults.sanitizedMenuBarMetricAppearance(metricAppearance)) ?? .values
    }

    /// The readings that can sit in the menu bar, as tiles in the order they
    /// appear there.
    private var menuBarCard: some View {
        SettingsCard(title: l10n.s.monitorMenuBarSection) {
            SettingsNote(l10n.s.monitorMenuBarCaption + "\n\n" + FeatureStrings.notchEditor(l10n.language).reorderHint)
            MenuBarMetricTiles()
        }
    }

    private var menuBarStyleCard: some View {
        SettingsCard(title: appearanceStrings.label) {
            SettingsNote(appearanceStrings.caption)
            let ru = l10n.language == .ru
            let looks: [(MenuBarMetricAppearance, String)] = [
                (.values, appearanceStrings.values), (.bars, appearanceStrings.bars),
                (.icons, ru ? "Иконки" : "Icons"), (.rings, ru ? "Кольца" : "Rings"),
                (.capsules, ru ? "Капсулы" : "Capsules"), (.line, ru ? "Строка" : "Line"),
            ]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(looks, id: \.0) { look, title in
                    MenuBarStyleChoice(appearance: look, title: title,
                                       selected: appearance == look) { metricAppearance = look.rawValue }
                }
            }
            if appearance.usesGauges {
                MenuBarUsageBarSettings(strings: appearanceStrings)
            }
            if appearance.allowsCombinedTemperatures {
                SettingsRow(symbol: "thermometer.medium", title: l10n.s.monitorCombineTemperatures,
                            caption: l10n.s.monitorCombineTemperaturesCaption) {
                    Toggle(l10n.s.monitorCombineTemperatures, isOn: $combineTemperatures).labelsHidden()
                }
            }
            Divider()
            SettingsRow(symbol: "arrow.left.and.right", title: l10n.s.menuBarSpacingLabel) {
                SettingsSegmented(l10n.s.menuBarSpacingLabel, selection: $metricSpacing) {
                    Text(l10n.s.menuBarSpacingStandard).tag("standard")
                    Text(l10n.s.menuBarSpacingCompact).tag("compact")
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "eye.slash", title: l10n.s.menuBarHideIconToggle,
                        caption: l10n.s.menuBarHideIconCaption) {
                Toggle(l10n.s.menuBarHideIconToggle, isOn: $hideIconWithMetrics).labelsHidden()
            }
            SettingsRow(symbol: "rectangle.split.3x1", title: l10n.s.monitorSeparateMenuBarMetrics,
                        caption: appearance.allowsCombinedTemperatures
                            ? l10n.s.monitorSeparateMenuBarMetricsCaption : nil) {
                Toggle(l10n.s.monitorSeparateMenuBarMetrics, isOn: $separateMetrics).labelsHidden()
            }
        }
    }

    private var readingsCard: some View {
        SettingsCard(title: FeatureStrings.monitorLayout(l10n.language).shared) {
            SettingsRow(symbol: "timer", title: l10n.s.monitorIntervalLabel) {
                SettingsSegmented(l10n.s.monitorIntervalLabel, selection: $interval) {
                    Text(l10n.s.monitorInterval1).tag(1)
                    Text(l10n.s.monitorInterval2).tag(2)
                    Text(l10n.s.monitorInterval5).tag(5)
                }
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(symbol: "thermometer.medium", title: l10n.s.temperatures) {
                SettingsSegmented(l10n.s.temperatures, selection: $temperatureUnit) {
                    Text("°C").tag(TemperatureUnit.celsius.rawValue)
                    Text("°F").tag(TemperatureUnit.fahrenheit.rawValue)
                }
                .labelsHidden()
                .fixedSize()
            }
            if AppFeature.monitorNetwork.isAvailable {
                let title = FeatureStrings.monitorLayout(l10n.language).networkSpeedUnit
                SettingsRow(symbol: "network", title: title) {
                    SettingsSegmented(title, selection: $networkSpeedUnit) {
                        Text("MB/s").tag(NetworkSpeedUnit.bytes)
                        Text("Mbps").tag(NetworkSpeedUnit.bits)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if AppFeature.monitorMemory.isAvailable {
                SettingsRow(symbol: "memorychip", title: l10n.s.monitorMemoryMetricLabel) {
                    SettingsSegmented(l10n.s.monitorMemoryMetricLabel, selection: $memoryMetric) {
                        Text(l10n.s.memoryMetricUsed).tag("used")
                        Text(l10n.s.memoryMetricApp).tag("app")
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private var alertsCard: some View {
        SettingsCard(title: FeatureStrings.monitorAlerts(l10n.language).section) {
            MonitorAlertsControls(compact: false)
        }
    }

    private var panelCard: some View {
        SettingsCard(title: l10n.s.monitorPanelSection) {
            SettingsNote(l10n.s.monitorPanelConfigHint)
            MonitorPanelConfig(tiles: true)
            SettingsRow(symbol: "arrow.up.to.line", title: GraphScaleStrings.localized(l10n.language).title) {
                Toggle(GraphScaleStrings.localized(l10n.language).title, isOn: $graphScale).labelsHidden()
            }
        }
    }

}

/// Values or bars, each drawn the way the menu bar would draw a CPU reading.
private struct MenuBarStyleChoice: View {
    let appearance: MenuBarMetricAppearance
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                mockup
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: SettingsMetrics.tilePicture, style: .continuous))
                Text(title)
                    .font(.settingsBlock)
                    .foregroundStyle(selected ? Color.settingsSelectedLabel : .primary)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(selected ? Color.settingsAccent.opacity(0.10) : Color.secondary.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous)
                    .strokeBorder(selected ? Color.settingsAccent.opacity(0.55) : .clear, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // The same proportions the real blocks use (MenuBarRenderer), reduced to
    // a CPU sample so the two styles read as themselves.
    @ViewBuilder
    private var mockup: some View {
        switch appearance {
        case .values:
            HStack(spacing: 10) {
                block(label: "CPU", value: "42%")
                block(label: "RAM", value: "61%")
            }
        case .bars:
            HStack(spacing: 10) {
                bar(label: "CPU", fraction: 0.42)
                bar(label: "RAM", fraction: 0.61)
            }
        case .icons:
            HStack(spacing: 8) {
                inline(Image(systemName: "cpu"), value: "42%")
                inline(Image(systemName: "memorychip"), value: "61%")
            }
        case .rings:
            HStack(spacing: 8) {
                ring(letter: "C", fraction: 0.42)
                ring(letter: "R", fraction: 0.61)
            }
        case .capsules:
            HStack(spacing: 8) {
                capsule(label: "CPU", fraction: 0.42)
                capsule(label: "RAM", fraction: 0.61)
            }
        case .line:
            HStack(spacing: 6) {
                Text("CPU").foregroundStyle(.white.opacity(0.5)) + Text(" 42%").foregroundStyle(.white)
                Text("RAM").foregroundStyle(.white.opacity(0.5)) + Text(" 61%").foregroundStyle(.white)
            }
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .fixedSize()
        }
    }

    /// The colour the menu bar itself fills them with.
    @AppStorage(DefaultsKey.menuBarUsageBarNormalColor) private var fillColor = MenuBarUsageBarSupport.defaultNormalColor

    private var gauge: Color {
        let rgb = MenuBarUsageBarSupport.rgb(for: fillColor, fallback: MenuBarUsageBarSupport.defaultNormalColor)
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private func inline(_ icon: Image, value: String) -> some View {
        HStack(spacing: 3) {
            icon.font(.system(size: 10, weight: .medium))
            Text(value).font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .fixedSize()
    }

    private func ring(letter: String, fraction: CGFloat) -> some View {
        HStack(spacing: 3) {
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 2)
                Circle().trim(from: 0, to: fraction)
                    .stroke(gauge, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(letter).font(.system(size: 6, weight: .bold))
            }
            .frame(width: 13, height: 13)
            Text("\(Int(fraction * 100))%").font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .fixedSize()
    }

    private func capsule(label: String, fraction: CGFloat) -> some View {
        HStack(spacing: 3) {
            Text(label).font(.system(size: 7, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
            ZStack(alignment: .leading) {
                Capsule(style: .circular).strokeBorder(.white.opacity(0.55), lineWidth: 1)
                Capsule(style: .circular).fill(gauge)
                    .frame(width: max(7, 22 * fraction), height: 7)
                    .padding(.leading, 2)
            }
            .frame(width: 26, height: 11)
        }
        .fixedSize()
    }

    private func block(label: String, value: String) -> some View {
        VStack(spacing: -1) {
            Text(label)
                .font(.system(size: 6.6, weight: .medium))
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(.white)
    }

    private func bar(label: String, fraction: CGFloat) -> some View {
        HStack(spacing: 2) {
            VStack(spacing: -1.8) {
                ForEach(Array(label.enumerated()), id: \.offset) { _, character in
                    Text(String(character))
                        .font(.system(size: 6.1, weight: .semibold))
                }
            }
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                    .stroke(Color.white, lineWidth: 1.15)
                RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                    .fill(gauge)
                    .frame(width: 4.8, height: 13.8 * fraction)
                    .padding(.bottom, 2.1)
            }
            .frame(width: 9, height: 18)
        }
        .foregroundStyle(.white)
    }
}

/// The menu bar readings as tiles: drag to put them in order, click the
/// checkmark to show or hide one. The order stays independent from which
/// metrics are visible, so toggles do not reshuffle it.
private struct MenuBarMetricTiles: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared
    @AppStorage(DefaultsKey.menuBarMetricOrder) private var metricOrder = ""
    @State private var order: [MenuBarMetric] = MenuBarMetric.order(in: .standard)
    @State private var dragging: MenuBarMetric?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: monitorTokenColumns, spacing: 8) {
                ForEach(visibleOrder) { metric in
                    // Dragging moves within the full saved order, so metrics
                    // hidden by the hub keep their slot for their return.
                    PanelReorderableItem(item: metric, order: $order, dragging: $dragging) {
                        MenuBarMetricTile(metric: metric)
                    }
                }
            }
            .monitorTokenGroup()
        }
        .onAppear { order = MenuBarMetric.order(in: .standard) }
        .onChange(of: order) { _, order in
            // Only a drag writes; reloading the saved order must not.
            if order != MenuBarMetric.order(in: .standard) { MenuBarMetric.setOrder(order) }
        }
        .onChange(of: metricOrder) { _, _ in order = MenuBarMetric.order(in: .standard) }
    }

    /// Metrics whose family left the hub keep their saved slot but stay out
    /// of the editor until they return.
    private var visibleOrder: [MenuBarMetric] {
        order.filter { $0.feature.isAvailable && $0.isAvailableOnCurrentHardware }
    }
}

extension MenuBarMetric: PanelOrderItem {}

/// One reading, backed by its own key so the preview above updates the
/// moment it is ticked. A reading with its own option carries it in its card.
private struct MenuBarMetricTile: View {
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.colorScheme) private var colorScheme
    let metric: MenuBarMetric
    @AppStorage private var shown: Bool
    @AppStorage(DefaultsKey.menuBarMemoryStyle) private var memoryStyle = "percent"
    @AppStorage(DefaultsKey.menuBarNetworkUploadFirst) private var uploadFirst = false
    @AppStorage(DiskMenuBarStyle.defaultsKey) private var diskStyle = DiskMenuBarStyle.percent

    init(metric: MenuBarMetric) {
        self.metric = metric
        _shown = AppStorage(wrappedValue: false, metric.defaultsKey)
    }

    var body: some View {
        MonitorToken(symbol: metric.symbolName, title: metric.title(l10n.s), included: $shown,
                     options: options, optionsSummary: optionsSummary)
    }

    /// What the reading's option makes the menu bar show, in its own terms.
    private var optionsSummary: String {
        switch metric {
        case .memory:
            return Defaults.sanitizedMenuBarMemoryStyle(memoryStyle) != "percent"
                ? l10n.s.monitorMemoryPressureDot : FeatureStrings.moreOptions(l10n.language)
        case .network: return uploadFirst ? "↑ ↓" : "↓ ↑"
        case .diskUsage:
            switch diskStyle {
            case DiskMenuBarStyle.free: return l10n.s.diskMenuBarAvailableSpace
            case DiskMenuBarStyle.used: return l10n.s.diskMenuBarUsedSpace
            default: return l10n.s.diskMenuBarUsedPercentage
            }
        default: return ""
        }
    }

    private var options: AnyView? {
        switch metric {
        case .memory:
            return AnyView(MonitorTokenOption(
                symbol: "circle.fill",
                title: l10n.s.monitorMemoryPressureDot,
                tint: PanelMetricColor.green(for: colorScheme),
                isOn: Binding(get: { Defaults.sanitizedMenuBarMemoryStyle(memoryStyle) != "percent" },
                              set: { memoryStyle = $0 ? "both" : "percent" })))
        case .network:
            return AnyView(MonitorTokenOption(symbol: "arrow.up.arrow.down",
                                                 title: l10n.s.monitorNetworkUploadFirst,
                                                 isOn: $uploadFirst))
        case .diskUsage:
            return AnyView(SettingsMenuPicker(l10n.s.diskMenuBarStyleLabel, selection: $diskStyle) {
                Text(l10n.s.diskMenuBarUsedPercentage).tag(DiskMenuBarStyle.percent)
                Text(l10n.s.diskMenuBarAvailableSpace).tag(DiskMenuBarStyle.free)
                Text(l10n.s.diskMenuBarUsedSpace).tag(DiskMenuBarStyle.used)
            })
        default:
            return nil
        }
    }
}

private struct MenuBarUsageBarSettings: View {
    let strings: MenuBarAppearanceStrings

    @AppStorage(DefaultsKey.menuBarUsageBarNormalColor) private var normalColor = MenuBarUsageBarSupport.defaultNormalColor
    @AppStorage(DefaultsKey.menuBarUsageBarElevatedColor) private var elevatedColor = MenuBarUsageBarSupport.defaultElevatedColor
    @AppStorage(DefaultsKey.menuBarUsageBarCriticalColor) private var criticalColor = MenuBarUsageBarSupport.defaultCriticalColor
    @AppStorage(DefaultsKey.menuBarUsageBarMediumThreshold) private var mediumThreshold = MenuBarUsageBarSupport.defaultMediumThreshold
    @AppStorage(DefaultsKey.menuBarUsageBarHighThreshold) private var highThreshold = MenuBarUsageBarSupport.defaultHighThreshold

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(strings.customize)
                .font(.settingsText)

            SettingsLabeled(strings.normalColor) { ColorPicker(strings.normalColor,
                        selection: colorBinding($normalColor,
                                                fallback: MenuBarUsageBarSupport.defaultNormalColor),
                        supportsOpacity: false).labelsHidden() }
            SettingsLabeled(strings.mediumColor) { ColorPicker(strings.mediumColor,
                        selection: colorBinding($elevatedColor,
                                                fallback: MenuBarUsageBarSupport.defaultElevatedColor),
                        supportsOpacity: false).labelsHidden() }
            SettingsLabeled(strings.highColor) { ColorPicker(strings.highColor,
                        selection: colorBinding($criticalColor,
                                                fallback: MenuBarUsageBarSupport.defaultCriticalColor),
                        supportsOpacity: false).labelsHidden() }

            Divider()

            SettingsLabeled(strings.mediumFrom) {
                SettingsStepper(strings.mediumFrom, value: mediumBinding, in: 1...99, step: 1, text: "\(mediumThreshold)%")
            }
            SettingsLabeled(strings.highFrom) {
                SettingsStepper(strings.highFrom, value: highBinding, in: 2...100, step: 1, text: "\(highThreshold)%")
            }
        }
        .onAppear(perform: sanitize)
    }

    private var mediumBinding: Binding<Int> {
        Binding(get: { mediumThreshold },
                set: { mediumThreshold = min(max(1, $0), max(1, highThreshold - 1)) })
    }

    private var highBinding: Binding<Int> {
        Binding(get: { highThreshold },
                set: { highThreshold = min(100, max(mediumThreshold + 1, $0)) })
    }

    private func colorBinding(_ storage: Binding<String>, fallback: String) -> Binding<Color> {
        Binding {
            let rgb = MenuBarUsageBarSupport.rgb(for: storage.wrappedValue, fallback: fallback)
            return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
        } set: { color in
            guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return }
            storage.wrappedValue = MenuBarUsageBarSupport.hex(red: Double(converted.redComponent),
                                                              green: Double(converted.greenComponent),
                                                              blue: Double(converted.blueComponent))
        }
    }

    private func sanitize() {
        normalColor = MenuBarUsageBarSupport.sanitizedColorHex(normalColor,
                                                               fallback: MenuBarUsageBarSupport.defaultNormalColor)
        elevatedColor = MenuBarUsageBarSupport.sanitizedColorHex(elevatedColor,
                                                                 fallback: MenuBarUsageBarSupport.defaultElevatedColor)
        criticalColor = MenuBarUsageBarSupport.sanitizedColorHex(criticalColor,
                                                                 fallback: MenuBarUsageBarSupport.defaultCriticalColor)
        let thresholds = MenuBarUsageBarSupport.thresholds(medium: mediumThreshold,
                                                           high: highThreshold)
        mediumThreshold = thresholds.medium
        highThreshold = thresholds.high
    }
}
