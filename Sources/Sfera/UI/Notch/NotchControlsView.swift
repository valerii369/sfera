// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

struct NotchControlsView: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.notchBand) private var band

    var body: some View {
        let items = NotchSupport.controls()
        let levels = items.filter(\.isLevel)
        // The levels go to the island's top row with no readout: the slider
        // there already shows the level. Beside a camera that cannot split
        // them evenly they share one row below it.
        let inBand = NotchLayout.bandLevelCount(levels.count, band: band)
        let bandLevels = Array(levels.prefix(inBand))
        let belowLevels = Array(levels.dropFirst(inBand))
        let shortcuts = items.filter { !$0.isLevel }
        let layout = NotchLayout.controls(levelRow: !belowLevels.isEmpty,
                                          shortcutCount: shortcuts.count, width: size.width, height: size.height)
        if items.isEmpty {
            NotchEmptyView(symbol: "slider.horizontal.3", message: FeatureStrings.notch(l10n.language).empty)
        } else {
            VStack(spacing: NotchLayout.rowSpacing) {
                if layout.levelRow > 0 {
                    NotchLevelRow(levels: belowLevels) { level($0) }
                }
                if layout.shortcutRows > 0 {
                    NotchRail(items: shortcuts, rows: layout.shortcutRows, itemWidth: NotchLayout.shortcutWidth,
                              width: size.width, spacing: NotchLayout.shortcutSpacing,
                              leastSpacing: NotchLayout.shortcutLeastSpacing) { item in
                        shortcut(item)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .notchBand(leading: {
                if bandLevels.isEmpty {
                    Text(NotchModule.controls.title(l10n.language))
                        .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    NotchBandLevels(band: band, levels: bandLevels, side: .leading) { level($0) }
                }
            }, trailing: {
                NotchBandLevels(band: band, levels: bandLevels, side: .trailing) { level($0) }
            })
        }
    }

    @ViewBuilder private func level(_ item: NotchControlItem) -> some View {
        if item == .volume { NotchAudioControls(notch: service) }
    }

    @ViewBuilder private func shortcut(_ item: NotchControlItem) -> some View {
        switch item {
        case .keepAwake: NotchAwakeButton()
        case .microphone: NotchMicButton()
        case .screenshot:
            NotchActionTile(symbol: item.symbol, title: item.title(l10n)) {
                service.perform { ScreenshotService.shared.capture() }
            }
        case .recording: NotchRecorderButton(service: service)
        case .speedTest:
            NotchActionTile(symbol: item.symbol, title: item.title(l10n)) { service.showMetric(.network) }
        case .panel:
            NotchActionTile(symbol: item.symbol, title: item.title(l10n)) { service.openAppPanel() }
        case .timer: NotchTimerTile(service: service)
        case .calendar: NotchCalendarTile(service: service)
        case .volume, .music: EmptyView()
        }
    }
}

extension NotchControlItem {
    func title(_ l10n: L10n) -> String {
        switch self {
        case .volume: return FeatureStrings.notch(l10n.language).volume
        case .keepAwake: return l10n.s.keepAwakeTitle
        case .microphone: return l10n.s.micMuteName
        case .screenshot: return FeatureStrings.recentCaptures(l10n.language).screenshot
        case .recording: return FeatureStrings.recorder(l10n.language).pageTitle
        case .speedTest: return l10n.s.speedTestRun
        case .panel: return FeatureStrings.notch(l10n.language).panel
        case .music: return NotchModule.music.title(l10n.language)
        case .timer: return NotchModule.timer.title(l10n.language)
        case .calendar: return NotchModule.calendar.title(l10n.language)
        }
    }
}

struct NotchAudioControls: View {
    @ObservedObject var notch: NotchService = .shared
    @ObservedObject private var mixer = AppVolumeMixer.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var level: Double? { mixer.systemOutputVolume.map { mixer.systemOutputMuted == true ? 0 : $0 } }
    private var deviceName: String {
        mixer.outputDevices.first(where: { $0.uid == mixer.currentOutputDeviceUID })?.name ?? l10n.s.mixerSystemOutputTitle
    }

    var body: some View {
        HStack(spacing: 6) {
            mute
            slider
            NotchLevelChooser(title: l10n.s.mixerSystemOutputTitle, items: outputItems)
                .accessibilityValue(deviceName)
        }
        .frame(height: 28)
        .help(mixer.outputSwitchError ?? deviceName)
    }

    /// The level this control sets is already on screen, so the island's top
    /// row stays in view instead of repeating it.
    private func adjustOutput(volume: Double? = nil, muted: Bool? = nil) {
        notch.noteOwnLevelAdjustment(.volume)
        mixer.requestOutputAdjustment(volume: volume, muted: muted)
    }

    private var mute: some View {
        Button {
            if let muted = mixer.systemOutputMuted { adjustOutput(muted: !muted) }
        } label: {
            Image(systemName: mixer.systemOutputMuted == true ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(mixer.systemOutputMuted == true ? Color.red : Color.white)
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .smooth(duration: 0.24), value: mixer.systemOutputMuted)
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 9))
        .disabled(mixer.systemOutputMuted == nil)
        .accessibilityLabel(mixer.systemOutputMuted == true ? l10n.s.actionUnmute : l10n.s.actionMute)
    }

    @ViewBuilder private var slider: some View {
        if let level {
            // In the island's top row the volume draws as slim as the song's
            // position bar, keeping the full height to grab it by.
            NotchLevelSlider(value: Binding(get: { level }, set: { adjustOutput(volume: $0) }),
                             label: FeatureStrings.notch(l10n.language).volume, trackThickness: 6, easesChanges: true)
                .frame(height: 24)
        } else {
            Text(l10n.s.mixerOutputUnavailable).font(.system(size: 10)).foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        }
    }

    private var outputItems: [NotchMenuItem] { Self.outputItems(mixer: mixer, notch: notch, l10n: l10n) }

    /// The outputs to choose from; the player's output button lists the same.
    static func outputItems(mixer: AppVolumeMixer, notch: NotchService, l10n: L10n) -> [NotchMenuItem] {
        mixer.outputDevices.filter(\.canBeDefaultOutput).map { device in
            NotchMenuItem(title: device.name, checked: device.uid == mixer.currentOutputDeviceUID) {
                _ = mixer.setUniversalOutputDeviceUID(device.uid)
            }
        }
    }
}

/// A level's chooser in the island's top row: the menu's chevron alone,
/// since the slider beside it already shows the level.
private struct NotchLevelChooser: View {
    let title: String
    let items: [NotchMenuItem]

    var body: some View {
        NotchMenuButton(title: title, items: items) {
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 24)
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }
}

/// The home page's levels in the island's top row, laid out the same on the
/// island and in its Settings preview. Across a full row they share the
/// leading side evenly, after what the island adds there, and leave the
/// trailing side to the island's marks, which give way before a level
/// narrows past its narrowest. Beside a camera the first takes the leading
/// side and the second the trailing one at its full width, so the marks
/// there give way first.
struct NotchBandLevels<Level: View>: View {
    let band: NotchBand
    /// The levels the row holds, in order.
    let levels: [NotchControlItem]
    let side: HorizontalEdge
    @ViewBuilder let level: (NotchControlItem) -> Level

    var body: some View {
        if side == .leading {
            if band.besideCamera {
                if let first = levels.first { level(first).frame(maxWidth: .infinity) }
            } else {
                HStack(spacing: NotchLayout.bandLevelSpacing) {
                    ForEach(levels) { level($0).frame(minWidth: NotchLayout.bandLevelMinimumWidth, maxWidth: .infinity) }
                }
            }
        } else if band.besideCamera, levels.count > 1 {
            level(levels[1]).frame(width: band.side)
        }
    }
}

/// The levels a camera's row cannot split evenly, together in one row
/// across the island below it, each as wide as the next.
struct NotchLevelRow<Level: View>: View {
    let levels: [NotchControlItem]
    @ViewBuilder let level: (NotchControlItem) -> Level

    var body: some View {
        HStack(spacing: NotchLayout.bandLevelSpacing) {
            ForEach(levels) { level($0).frame(maxWidth: .infinity) }
        }
        .frame(height: NotchLayout.levelRowHeight)
    }
}

/// How an active tile reads. Recording and a muted microphone are states the
/// person has to notice, so they carry their own colour instead of the neutral
/// selection fill. A timer keeps the orange it has across the island.
enum NotchTileAccent {
    case selection, alert, awake, timer

    var fill: Color {
        switch self {
        case .selection: return .white
        case .alert: return .red
        case .awake: return .yellow
        case .timer: return .orange
        }
    }

}

/// A block with a glyph over a two-line label, the shape every shortcut
/// rail in the island shares. A live reading, such as a running timer's
/// clock, takes the first line and leaves the title one line below it.
struct NotchActionTile: View {
    let symbol: String
    let title: String
    var reading: String?
    /// A timer's reading rolls down toward zero; a stopwatch's rolls up.
    var readingCountsDown = false
    /// A shorter title for the line under a reading when `title` does not
    /// fit whole; help and VoiceOver keep `title`.
    var compactTitle: String?
    var active = false
    var accent: NotchTileAccent = .selection
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                    .foregroundStyle(active ? accent.fill : .white.opacity(0.9))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(height: 24)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: symbol)
                label
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: NotchLayout.shortcutHeight)
            .background(active ? accent.fill.opacity(0.2) : .white.opacity(0.075), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: active)
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 20))
        .accessibilityLabel(title)
        .accessibilityValue(reading ?? "")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(title)
    }

    @ViewBuilder private var label: some View {
        if let reading {
            VStack(spacing: 1) {
                // A later day's start with a 12-hour clock, such as Spanish
                // "dom, 10:45 p. m.", needs up to 91 pt on a 68 pt line. The
                // smaller optical size spaces its letters wider, so scaling
                // alone would still cut it off.
                Text(reading).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .allowsTightening(true)
                    .minimumScaleFactor(0.7)
                    .modifier(NotchRollingDigits(value: reading, countsDown: readingCountsDown))
                ViewThatFits(in: .horizontal) {
                    readingTitle(title)
                    if let compactTitle { readingTitle(compactTitle) }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        } else {
            Text(title).font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2).multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readingTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
    }
}

/// A running timer, focus cycle or stopwatch keeps its clock on the tile:
/// opening the island covers the reading the closed island showed, and a
/// countdown hidden from the closed island can still be read here.
private struct NotchTimerTile: View {
    let service: NotchService
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if timer.session.isRunning {
            TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                for: timer.session, at: timer.now)), by: 1)) { _ in tile }
        } else {
            tile
        }
    }

    private var tile: some View {
        let session = timer.session
        let active = session.hasSession
        return NotchActionTile(
            symbol: active ? symbol(session) : NotchControlItem.timer.symbol,
            title: active ? FeatureStrings.notchActivities(l10n.language).phase(session.phase)
                : NotchControlItem.timer.title(l10n),
            reading: active ? NotchTimerSupport.clockText(for: session, at: timer.now) : nil,
            readingCountsDown: !session.countsUp,
            // A long phase name, such as a Russian short break, would be cut
            // off on a narrow tile; the module's own title stands in.
            compactTitle: active ? NotchControlItem.timer.title(l10n) : nil,
            active: active, accent: .timer) { service.select(.timer) }
    }

    /// The compact strip's marks, without the circle the tile already draws.
    private func symbol(_ session: NotchTimerSession) -> String {
        if session.completed { return "checkmark" }
        if session.isPaused { return "pause.fill" }
        return session.countsUp ? "stopwatch" : "timer"
    }
}

/// The next appointment's start and title, so the week's agenda is a click
/// away rather than the only way to see what comes next.
private struct NotchCalendarTile: View {
    let service: NotchService
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        TimelineView(.everyMinute) { context in tile(now: context.date) }
    }

    private func tile(now: Date) -> some View {
        let event = NotchCalendarSupport.tileEvent(calendar.events, now: now)
        let title = event?.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return NotchActionTile(
            symbol: NotchControlItem.calendar.symbol,
            title: title.map { $0.isEmpty ? FeatureStrings.notchCalendar(l10n.language).untitled : $0 }
                ?? NotchControlItem.calendar.title(l10n),
            reading: event.map {
                NotchCalendarSupport.tileStartText($0.start, now: now, locale: l10n.language.formattingLocale())
            }) { service.select(.calendar) }
    }
}

private struct NotchAwakeButton: View {
    @ObservedObject private var service = KeepAwakeManager.shared
    @ObservedObject private var l10n = L10n.shared
    var body: some View {
        NotchActionTile(symbol: service.isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                        title: l10n.s.keepAwakeTitle, active: service.isActive,
                        accent: .awake, action: service.toggle)
    }
}

private struct NotchMicButton: View {
    @ObservedObject private var service = MicMuteService.shared
    @ObservedObject private var l10n = L10n.shared
    var body: some View {
        NotchActionTile(symbol: service.isMuted ? "mic.slash.fill" : "mic.fill",
                        title: service.isMuted ? l10n.s.micUnmuteName : l10n.s.micMuteName,
                        active: service.isMuted, accent: .alert, action: service.toggle)
    }
}

private struct NotchRecorderButton: View {
    let service: NotchService
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @ObservedObject private var l10n = L10n.shared
    var body: some View {
        NotchActionTile(symbol: recorder.isRecording ? "stop.circle.fill" : "record.circle",
                        title: FeatureStrings.recorder(l10n.language).pageTitle,
                        active: recorder.isRecording, accent: .alert) {
            service.perform { recorder.toggle() }
        }
    }
}
