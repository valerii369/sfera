// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// What the closed island shows for a moment, as an example.
struct NotchSignalSample: Equatable {
    let symbol: String
    let text: String
}

/// The top of the screen with the island on it, drawn by the island's own
/// shape, pages and bar from the settings in force, so every choice on the
/// page shows here as it will on the screen.
struct NotchPicture: View {
    enum Scene: Equatable {
        case open(NotchModule, hidden: Bool)
        case closed(NotchSignalSample?)
    }

    let scene: Scene
    let width: CGFloat
    /// A click in the bar, as on the island itself.
    var choose: (NotchQuickAction) -> Void = { _ in }
    @ObservedObject private var notch = NotchService.shared
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.notchBarShowsName) private var showsName = true
    @AppStorage(DefaultsKey.notchBarItems) private var items = ""
    @AppStorage(DefaultsKey.notchOutlineEnabled) private var outline = false
    @AppStorage(DefaultsKey.notchProXDRRimStrength) private var rim = 100.0
    @AppStorage(DefaultsKey.notchIdleContent) private var idle = NotchIdleContent.music.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var windowVisible = false

    static let openHeight: CGFloat = 270
    static let closedHeight: CGFloat = 104
    private static let margin: CGFloat = 18
    /// Room for the menu bar's apple and clock beside an open island.
    private static let side: CGFloat = 72

    private var height: CGFloat { if case .open = scene { Self.openHeight } else { Self.closedHeight } }

    var body: some View {
        ZStack(alignment: .top) {
            SettingsArt.desk(dark: true)
            RadialGradient(colors: [SettingsArt.core.opacity(0.24), .clear],
                           center: .init(x: 0.12, y: 1), startRadius: 0, endRadius: width * 0.55)
            switch scene {
            case .open(let module, let hidden): open(module, hidden: hidden)
            case .closed(let sample): closed(sample)
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .background(WindowVisibilityReader { windowVisible = $0 })
        .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    // MARK: Open

    private func open(_ module: NotchModule, hidden: Bool) -> some View {
        let geometry = notch.previewGeometry(for: module)
        let size = notch.previewSize(for: module)
        let bar = notch.barSize(open: .module(module))
        // The sections share one size, so they share one scale; only a list
        // long enough to stand taller is drawn smaller to fit.
        let below = bar == nil ? 0 : geometry.barOffset + NotchSectionBar.height
        let tall = geometry.floatingDrop + size.height + below
        let scale = min(1, (width - Self.side * 2) / max(1, size.width, bar?.width ?? 0),
                        (Self.openHeight - Self.margin) / max(1, tall))
        return ZStack(alignment: .top) {
            menuBar(geometry, scale: scale)
            if windowVisible {
                VStack(spacing: geometry.barOffset) {
                    page(module, size: size, geometry: geometry)
                        .opacity(hidden ? 0.4 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    if let bar {
                        NotchSectionBarStrip(actions: NotchSectionBar.actions(), open: .module(module),
                                             showsName: showsName, press: choose)
                            .frame(width: bar.width)
                    }
                }
                .padding(.top, geometry.floatingDrop)
                .fixedSize()
                .scaleEffect(scale, anchor: .top)
                .frame(width: 0, height: 0, alignment: .top)
                .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: module)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if hidden {
                Label(l10n.language == .ru ? "Раздел выключен" : "This section is off", systemImage: "eye.slash")
                    .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.6)).padding(12)
            }
        }
        .frame(width: width, height: Self.openHeight, alignment: .top)
    }

    /// The page at its real size with the row the island gives it.
    private func page(_ module: NotchModule, size: CGSize, geometry: NotchGeometry) -> some View {
        let content = geometry.contentSize(for: size)
        let band = NotchBand(geometry: geometry, contentWidth: content.width)
        return NotchPagePreview(module: module, size: content)
            .frame(width: content.width, height: content.height, alignment: .top)
            .clipped()
            .padding(.top, geometry.pageTopInset - geometry.headerTopInset)
            .overlayPreferenceValue(NotchBandKey.self, alignment: .top) { items in
                if geometry.headerRowHeight > 0 {
                    NotchBandRow(band: band) {
                        if geometry.pageTop != .wrapsCamera { items.leading }
                    } trailing: {
                        items.trailing
                        NotchIslandMarks()
                    }
                }
            }
            .environment(\.notchBand, band)
            .padding(.horizontal, NotchLayout.horizontalInset)
            .padding(.top, geometry.headerTopInset)
            .padding(.bottom, NotchLayout.bottomInset)
            .frame(width: size.width, height: size.height, alignment: .top)
            .background { surface(height: size.height, geometry: geometry) }
            .foregroundStyle(.white)
            .tint(.white)
            .environment(\.notchPresentation, true)
            .environment(\.notchSettingsPreview, true)
    }

    // MARK: Closed

    private func closed(_ sample: NotchSignalSample?) -> some View {
        let geometry = notch.pictureGeometry
        let scale: CGFloat = 1.25
        let resting = NotchIdleContent(rawValue: idle) ?? .music
        let bare = sample == nil && resting == .none
        let rest = geometry.restingSize(showsContent: false)
        let wing: CGFloat = sample == nil ? 40 : 92
        let size = CGSize(width: bare ? rest.width : geometry.isNotched ? geometry.cameraWidth + wing * 2 : wing * 2 + 44,
                          height: rest.height)
        return ZStack(alignment: .top) {
            menuBar(geometry, scale: scale)
            HStack(spacing: 8) {
                if let sample {
                    Image(systemName: sample.symbol)
                    Spacer(minLength: 0)
                    Text(sample.text).lineLimit(1)
                } else if resting == .music {
                    Circle().fill(SettingsArt.core.gradient).frame(width: 15, height: 15)
                    Spacer(minLength: 0)
                    Image(systemName: "waveform").foregroundStyle(SettingsArt.core)
                } else if resting == .battery {
                    Image(systemName: "battery.75percent")
                    Spacer(minLength: 0)
                    Text("76%").monospacedDigit()
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(width: size.width, height: size.height)
            .background { surface(height: size.height, geometry: geometry) }
            .padding(.top, geometry.floatingDrop)
            .fixedSize()
            .scaleEffect(scale, anchor: .top)
            .frame(width: 0, height: 0, alignment: .top)
            .animation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.12), value: sample)
        }
        .frame(width: width, height: Self.closedHeight, alignment: .top)
        .accessibilityHidden(true)
    }

    // MARK: Shared

    /// Black across the screen while the island hangs under it.
    private func menuBar(_ geometry: NotchGeometry, scale: CGFloat) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "apple.logo")
            Spacer()
            Image(systemName: "wifi")
            Text(verbatim: "9:41").monospacedDigit()
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.white.opacity(0.55))
        .padding(.horizontal, 16)
        .frame(width: width, height: geometry.menuBarHeight * scale)
        .background(.black.opacity(geometry.narrowPill ? 1 : 0.28))
        .accessibilityHidden(true)
    }

    private func surface(height: CGFloat, geometry: NotchGeometry) -> some View {
        let shape = NotchShape.island(height: height, geometry: geometry)
        return shape.fill(.black).overlay {
            if geometry.narrowPill {
                shape.stroke(.white.opacity(0.18 * rim / 100), lineWidth: 1)
            } else if outline {
                shape.stroke(.white.opacity(0.65), lineWidth: 2).clipShape(shape)
            }
        }
    }
}
