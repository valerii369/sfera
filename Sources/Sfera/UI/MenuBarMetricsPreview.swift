// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The corner of the menu bar as it will look: the very picture the app puts
/// there, so every look, colour, order and spacing chosen below shows here at
/// once. With nothing chosen yet it shows the processor and the memory, so
/// the looks can still be compared.
struct MenuBarMetricsPreview: View {
    @ObservedObject private var monitor = SystemMonitor.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.menuBarHideIconWithMetrics) private var hideIcon = false
    @AppStorage(DefaultsKey.menuBarSeparateMetrics) private var separate = false
    /// Any choice on the page redraws the picture.
    @State private var choice = 0

    private static let height: CGFloat = 24

    var body: some View {
        let _ = choice
        let chosen = MenuBarMetric.enabled(in: .standard)
        let pictures = Self.pictures(chosen, separate: separate, live: monitor.snapshot, strings: l10n.s)
        HStack(spacing: 12) {
            if chosen.isEmpty {
                Text(l10n.language == .ru ? "Пример: пока ничего не выбрано" : "Example: nothing is chosen yet")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            Spacer(minLength: 0)
            ForEach(Array(pictures.enumerated()), id: \.offset) { _, picture in
                Image(nsImage: picture).resizable().scaledToFit()
                    .frame(maxWidth: picture.size.width, maxHeight: picture.size.height)
            }
            if !hideIcon || pictures.isEmpty {
                MenuBarGlyph().frame(width: BlackHoleGlyph.pointSize.width, height: BlackHoleGlyph.pointSize.height)
            }
            Image(systemName: "wifi").foregroundStyle(.white.opacity(0.5))
            if PowerSampler.hasInternalBattery {
                Image(systemName: "battery.75percent").foregroundStyle(.white.opacity(0.5))
            }
        }
        .foregroundStyle(.white)
        .font(.system(size: 12))
        .padding(.horizontal, 18)
        .frame(height: 38)
        .frame(maxWidth: .infinity)
        .background(Capsule(style: .circular).fill(Color.black.opacity(0.82)))
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)) { _ in choice &+= 1 }
    }

    /// One picture, or one for every reading that is an item of its own.
    private static func pictures(_ chosen: [MenuBarMetric], separate: Bool, live: SystemSnapshot,
                                 strings: Strings) -> [NSImage] {
        guard !chosen.isEmpty else { return [picture([.cpu, .memory], from: sample)].compactMap { $0 } }
        let groups = separate ? StatusItemController.metricStatusGroups(for: chosen, strings: strings).map(\.metrics) : [chosen]
        // Until the first reading arrives the sample stands in for it.
        return groups.compactMap { picture($0, from: live) ?? picture($0, from: sample) }
    }

    private static func picture(_ metrics: [MenuBarMetric], from snapshot: SystemSnapshot) -> NSImage? {
        let title = MenuBarRenderer.attributed(for: snapshot, metrics: metrics, allowStacked: false)
        guard title.length > 0 else { return nil }
        let size = title.size()
        guard size.width > 0 else { return nil }
        // The strip is dark whatever the wallpaper, as a menu bar over a dark one.
        return NSImage(size: NSSize(width: ceil(size.width), height: height), flipped: false) { _ in
            NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
                title.draw(at: NSPoint(x: 0, y: (height - size.height) / 2))
            }
            return true
        }
    }

    private static let sample: SystemSnapshot = {
        var sample = SystemSnapshot()
        sample.cpuUsage = 0.42
        sample.gpuUsage = 0.18
        sample.memoryUsed = 61
        sample.memoryAppUsed = 61
        sample.memoryTotal = 100
        sample.memoryPressure = .normal
        sample.cpuTemperature = 48
        sample.gpuTemperature = 44
        sample.batteryTemperature = 31
        sample.netDownBytesPerSec = 1_200_000
        sample.netUpBytesPerSec = 240_000
        return sample
    }()
}
