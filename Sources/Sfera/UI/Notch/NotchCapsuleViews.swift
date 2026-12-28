// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

// A floating capsule has no camera inside it, so what the closed island shows
// runs in one row from one round end to the other, and the capsule is as
// wide as that row. The service measures each row with NotchCapsuleLayout,
// and these views draw it with the same measures. A click anywhere on the
// capsule opens the island, on the activity's page when it shows one.

private typealias CapsuleLayout = NotchCapsuleLayout

/// One row between the capsule's round ends, centred in the menu bar.
private struct NotchCapsuleRow<Content: View>: View {
    let size: CGSize
    let geometry: NotchGeometry
    var leading: CGFloat? = nil
    var trailing: CGFloat? = nil
    /// What the row begins and ends with, so that its ink is what is centred.
    var first = CapsuleLayout.RowEnd.edge
    var last = CapsuleLayout.RowEnd.edge
    @ViewBuilder let content: () -> Content

    var body: some View {
        let side = CapsuleLayout.side(geometry), padding = CapsuleLayout.padding(geometry)
        content()
            .padding(.leading, side + (leading ?? padding))
            .padding(.trailing, side + (trailing ?? padding))
            // A cover keeps to its round end: centred, the hair of width the
            // texts are measured with moved it away from the side.
            .frame(width: size.width, height: CapsuleLayout.rowHeight(geometry), alignment: leading == nil ? .center : .leading)
            .offset(x: leading == nil ? -CapsuleLayout.inkShift(first: first, last: last) : 0)
            .foregroundStyle(.white)
    }
}

private extension Text {
    func capsuleTitle() -> some View {
        font(Font(CapsuleLayout.titleFont as CTFont)).lineLimit(1)
    }

    func capsuleDetail() -> some View {
        font(Font(CapsuleLayout.detailFont as CTFont)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
    }
}

private extension CapsuleLayout.RowEnd {
    /// A symbol in the slot `NotchCapsuleSymbol` gives it.
    static func slot(_ symbol: String) -> Self { .symbol(symbol, slot: CapsuleLayout.symbolWidth) }

    /// What `NotchCapsuleCompanionMark` begins with.
    static func companion(_ companion: NotchCompactActivity) -> Self {
        companion == .downloads ? .slot("arrow.down.circle.fill") : .edge
    }
}

private struct NotchCapsuleSymbol: View {
    let name: String
    var tint: Color = .white

    var body: some View {
        Image(systemName: name)
            .font(.system(size: CapsuleLayout.symbolSize, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: CapsuleLayout.symbolWidth)
            .capsuleCentred(name)
            .accessibilityHidden(true)
    }
}

private extension View {
    /// A symbol's ink, not its frame, meets the row's middle line, where the
    /// text beside it has its capitals.
    func capsuleCentred(_ symbol: String, size: CGFloat = CapsuleLayout.symbolSize,
                        weight: NSFont.Weight = .medium) -> some View {
        alignmentGuide(VerticalAlignment.center) {
            $0[VerticalAlignment.center] + CapsuleLayout.symbolDrop(symbol, size: size, weight: weight)
        }
    }
}

/// Feedback, a message or a mirrored banner, read from one end to the other.
struct NotchCapsuleNoticeView: View {
    let notice: NotchNotice
    let geometry: NotchGeometry
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A finished phase's banner has the next one's button beside its close.
    private var startsNext: Bool { NotchService.shared.noticeStartsNext(notice) }

    private var tint: Color {
        switch notice.event {
        case .timer: return .orange
        default: return .white
        }
    }

    var body: some View {
        if notice.level == nil {
            tallBanner
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(notice.accessibilityText)
        } else {
            row
        }
    }

    /// A message or a banner: the tall capsule, its mark in a round end of its
    /// own, the words larger. Only a level's reading keeps the slim strip.
    private var tallBanner: some View {
        let title = notice.notification?.compactTitle ?? notice.title
        let detail = notice.notification?.compactDetail ?? notice.detail
        return HStack(spacing: CapsuleLayout.spacing + 2) {
            roundMark
            Text(title)
                .font(Font(CapsuleLayout.jarvisTitleFont as CTFont)).lineLimit(1).layoutPriority(1)
                // A timer's notice keeps the orange its strip wears.
                .foregroundStyle(notice.event == .timer ? Color.orange : .white)
            if !detail.isEmpty {
                Text(detail)
                    .font(Font(CapsuleLayout.jarvisDetailFont as CTFont))
                    .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    .truncationMode(notice.event == .accessory ? .middle : .tail)
                    .padding(.leading, CapsuleLayout.groupSpacing - CapsuleLayout.spacing - 2)
            }
        }
        // A long text is cut at its end, never at the mark: the row keeps to
        // its leading edge however much it would like.
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, CapsuleLayout.jarvisLeading(geometry))
        .padding(.trailing, CapsuleLayout.jarvisCloseRoom(geometry) + (startsNext
            ? CapsuleLayout.jarvisIconSide(geometry) + CapsuleLayout.spacing : 0))
        .frame(width: size.width, height: size.height)
        .foregroundStyle(.white)
    }

    /// The notice's mark in a grey circle, concentric with the round end.
    private var roundMark: some View {
        let side = CapsuleLayout.jarvisIconSide(geometry)
        return ZStack {
            Circle().fill(.white.opacity(0.16))
            roundMarkContent(side: side)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func roundMarkContent(side: CGFloat) -> some View {
        if notice.event == .jarvis {
            Image(systemName: "waveform")
                .font(.system(size: side * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        } else if let content = notice.notification {
            if let icon = NotchNotificationService.shared.icon(for: content.app) {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: side * 0.62, height: side * 0.62)
            } else {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: side * 0.4, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
        } else if notice.event == .track {
            NotchCapsuleTrackArtwork(side: side).clipShape(Circle())
        } else {
            Image(systemName: notice.symbol)
                .font(.system(size: side * 0.4, weight: .semibold))
                .foregroundStyle(tint)
        }
    }

    private var row: some View {
        let level = notice.level != nil && notice.notification == nil
        return NotchCapsuleRow(size: size, geometry: geometry, first: level ? .slot(notice.symbol) : .edge,
                               last: level ? .text(notice.detail, CapsuleLayout.levelFont) : .edge) {
            if let content = notice.notification {
                banner(content)
            } else if let level = notice.level {
                levelRow(level)
            } else {
                messageRow
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityText)
    }

    private func banner(_ content: NotchNotificationContent) -> some View {
        HStack(spacing: CapsuleLayout.spacing) {
            NotchNotificationAppIcon(app: content.app, size: CapsuleLayout.notificationIconSide(geometry))
            Text(content.compactTitle).capsuleTitle().layoutPriority(1)
            if !content.compactDetail.isEmpty {
                Text(content.compactDetail).capsuleDetail()
                    .padding(.leading, CapsuleLayout.groupSpacing - CapsuleLayout.spacing)
            }
        }
    }

    /// The meter keeps its place while the reading changes: the reading
    /// always has the room of its widest value.
    private func levelRow(_ level: Double) -> some View {
        HStack(spacing: CapsuleLayout.spacing) {
            NotchCapsuleSymbol(name: notice.symbol, tint: tint)
            NotchMeter(value: level, height: CapsuleLayout.meterHeight, tint: tint)
                .frame(width: CapsuleLayout.meterWidth)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: level)
            Text(notice.detail)
                .font(Font(CapsuleLayout.levelFont as CTFont))
                .lineLimit(1)
                .contentTransition(.numericText())
                .frame(width: CapsuleLayout.levelReadingWidth(notice.detail), alignment: .trailing)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: notice.detail)
        .transaction { $0.disablesAnimations = false }
    }

    private var messageRow: some View {
        HStack(spacing: CapsuleLayout.spacing) {
            mark
            // A timer's notice keeps the orange its strip wears.
            Text(notice.title).capsuleTitle().layoutPriority(1)
                .foregroundStyle(notice.event == .timer ? Color.orange : .white)
            if !notice.detail.isEmpty {
                Text(notice.detail).capsuleDetail()
                    .truncationMode(notice.event == .accessory ? .middle : .tail)
                    .padding(.leading, CapsuleLayout.groupSpacing - CapsuleLayout.spacing)
            }
        }
    }

    @ViewBuilder private var mark: some View {
        if notice.event == .track {
            NotchCapsuleTrackArtwork(side: min(CapsuleLayout.symbolWidth, CapsuleLayout.artworkSide(geometry)))
                .frame(width: CapsuleLayout.symbolWidth)
        } else {
            NotchCapsuleSymbol(name: notice.symbol, tint: tint)
        }
    }
}

/// The new song's cover, read as it arrives: it often lands after the title.
private struct NotchCapsuleTrackArtwork: View {
    @ObservedObject private var music = NotchMusicService.shared
    let side: CGFloat

    var body: some View { NotchMusicCover(artwork: music.artwork, side: side, radius: side * 0.24,
                                          source: music.playback?.track) }
}

/// The closed capsule at rest: bare, or with the charge
/// the person chose, in its middle.
struct NotchCapsuleRestingView: View {
    @ObservedObject var service: NotchService
    @ObservedObject private var music = NotchMusicService.shared
    @AppStorage(DefaultsKey.notchLowBatteryTint) private var lowBatteryTint = false
    @AppStorage(DefaultsKey.notchLowBatteryThreshold) private var lowBatteryThreshold = NotchSupport.defaultLowBatteryThreshold
    @AppStorage(DefaultsKey.notchLowBatteryEarly) private var earlyBatteryWarning = false
    @AppStorage(DefaultsKey.notchLowBatteryEarlyThreshold) private var earlyBatteryThreshold = NotchSupport.defaultEarlyBatteryThreshold
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGSize
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil

    private var geometry: NotchGeometry { displayGeometry ?? service.geometry }

    var body: some View {
        resting
            .accessibilityHidden(true)
    }

    private var resting: some View {
        NotchCapsuleRow(size: size, geometry: geometry) {
            HStack(spacing: 5) {
                switch service.idleContent {
                case .battery:
                    let symbol = NotchRestingBattery.symbol(for: service.power)
                    let tint = NotchRestingBattery.tint(for: service.power, tint: lowBatteryTint,
                                                        threshold: lowBatteryThreshold, early: earlyBatteryWarning,
                                                        earlyThreshold: earlyBatteryThreshold)
                    Image(systemName: symbol).font(.system(size: CapsuleLayout.symbolSize))
                        .capsuleCentred(symbol, weight: .regular)
                        .foregroundStyle(tint)
                    if let percent = service.power.chargePercent {
                        Text("\(percent)%").font(Font(CapsuleLayout.smallFont as CTFont)).lineLimit(1)
                            .foregroundStyle(tint)
                    }
                case .music:
                    if let artwork = music.artwork {
                        NotchMusicCover(artwork: artwork, side: CapsuleLayout.artworkSide(geometry),
                                        radius: CapsuleLayout.artworkSide(geometry) / 2)
                    }
                    if music.playback?.isPlaying == true {
                        NotchLiveEqualizerBars(bars: 3, barWidth: 2, height: 10, tint: music.artworkTint?.color ?? .white)
                    }
                case .none:
                    EmptyView()
                }
            }
            .foregroundStyle(.white.opacity(0.9))
        }
    }
}

/// Playing music: the cover in the round end, concentric with it, the title
/// in the middle and the bars at the other end.
struct NotchCapsuleMusicStrip: View {
    @ObservedObject var service: NotchService
    var snapshot: NotchCompactMusicSnapshot? = nil
    /// The surface the strip fills; a departing strip keeps its own.
    var size: CGSize? = nil
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    /// The island's own capsule answers the pointer. A copy on another
    /// display or a strip on its way out only shows the song.
    var interactive = false
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The song's content shows once the capsule has grown or shrunk to its
    /// new form, so the dark shape opens first and the content fades in.
    @AppStorage(DefaultsKey.notchMusicButtonColor) private var buttonColorChoice = NotchPlayerButtonColor.orange.rawValue
    /// The Pro XDR player's button colour: the one chosen, or the cover's.
    private var playerButtonColor: Color {
        if let fixed = NotchPlayerButtonColor(rawValue: buttonColorChoice)?.color { return fixed }
        let cover = tint?.color ?? .white
        return cover == .white ? Color.white : cover
    }
    @State private var reveal: Double = 1

    private var geometry: NotchGeometry { snapshot?.geometry ?? displayGeometry ?? service.geometry }
    /// A new song stays off the strip until its notice has shown it, and a
    /// held song through a reading from its player without a name.
    private var shown: NotchCompactMusicSnapshot? {
        snapshot ?? service.heldMusic ?? service.keptMusic ?? (interactive ? service.musicStripStandIn(for: music.playback) : nil)
    }
    private var playback: NotchPlayback? { shown?.playback ?? music.playback }
    private var artwork: NSImage? { shown == nil ? music.artwork : shown?.artwork }
    private var tint: NotchArtworkTint? { shown == nil ? music.artworkTint : shown?.tint }
    private var title: String { playback?.track.title ?? FeatureStrings.radialMenu(l10n.language).mediaNowPlaying }
    private var live: Bool { interactive && snapshot == nil }
    private var showsControl: Bool { live && service.musicStripShowsControl }
    /// A click's request shows at once, before the player says so.
    private var playing: Bool { (live ? service.musicStripRequest : nil) ?? playback?.isPlaying == true }

    var body: some View {
        if CapsuleLayout.showsLargeMusic(geometry) {
            Group {
                if live && (service.shownLargeMusicPaused ?? service.largeMusicPaused) { paused } else { large }
            }
            .opacity(reveal)
            .onChange(of: service.shownLargeMusicPaused) { _, _ in
                guard live, !reduceMotion else { return }
                var still = Transaction(); still.disablesAnimations = true
                withTransaction(still) { reveal = 0 }
                withAnimation(.easeOut(duration: 0.3).delay(0.18)) { reveal = 1 }
            }
        } else { small }
    }

    /// A paused song: a small capsule with only previous, play and next.
    private var paused: some View {
        let button = CapsuleLayout.pausedMusicButton(geometry)
        let surface = size ?? CapsuleLayout.pausedMusicSurface(geometry)
        return HStack(spacing: CapsuleLayout.pausedMusicGap) {
            pausedControl("backward.fill", size: 12, width: CapsuleLayout.pausedMusicSkipWidth(geometry), height: button, action: previousSong)
            pausedControl("play.fill", size: 15, width: button, height: button, action: toggleSong)
            pausedControl("forward.fill", size: 12, width: CapsuleLayout.pausedMusicSkipWidth(geometry), height: button, action: nextSong)
        }
        .foregroundStyle(playerButtonColor)
        .frame(width: surface.width, height: surface.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .help(title)
    }

    private func pausedControl(_ symbol: String, size: CGFloat, width: CGFloat, height: CGFloat,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: width, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func previousSong() {
        if service.keptMusic != nil { service.pressKeptMusicKey(18) } else { _ = music.send(.previous) }
    }
    private func nextSong() {
        if service.keptMusic != nil { service.pressKeptMusicKey(17) } else { _ = music.send(.next) }
    }
    private func toggleSong() {
        // A song macOS no longer reports plays again with the media key.
        if service.keptMusic != nil { service.pressKeptMusicKey(16); return }
        if !service.toggleMusicStripSong(holdsUnderPointer: true) { _ = music.send(.toggle) }
    }

    /// The phone's live activity: the cover, the song and its artist, and
    /// previous, play and next.
    private var large: some View {
        let art = CapsuleLayout.largeMusicArtwork(geometry)
        let artist = playback?.track.artist
        let surface = size ?? CapsuleLayout.largeMusicSurface(title: title, artist: artist, geometry: geometry)
        return HStack(spacing: 0) {
            NotchMusicCover(artwork: artwork, side: art, radius: art / 2, source: playback?.track)
                // While the song plays, faint bars over the cover say so.
                .overlay {
                    if playing {
                        ZStack {
                            Circle().fill(.black.opacity(0.28))
                            NotchLiveEqualizerBars(isPlaying: true, bars: 4, barWidth: 2.5,
                                                   height: art * 0.36, tint: .white)
                                .opacity(0.75)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: playing)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Font(CapsuleLayout.largeMusicTitleFont as CTFont))
                    .foregroundStyle(.white)
                    .lineLimit(1).truncationMode(.tail)
                if let artist, !artist.isEmpty {
                    Text(artist)
                        .font(Font(CapsuleLayout.largeMusicArtistFont as CTFont))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1).truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, CapsuleLayout.largeMusicTextGap)
            .padding(.trailing, 14)
            HStack(spacing: CapsuleLayout.largeMusicButtonGap) {
                largeControl("backward.fill", size: 15, action: previousSong)
                largeControl(playing ? "pause.fill" : "play.fill", size: 21, action: toggleSong)
                largeControl("forward.fill", size: 15, action: nextSong)
            }
            .foregroundStyle(playerButtonColor)
        }
        .padding(.leading, CapsuleLayout.largeMusicSide(geometry) + CapsuleLayout.largeMusicInset)
        .padding(.trailing, CapsuleLayout.largeMusicSide(geometry) + CapsuleLayout.largeMusicTrailing)
        .frame(width: surface.width, height: surface.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel([title, artist].compactMap { $0 }.joined(separator: ", "))
        .help(title)
    }

    private func largeControl(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: (size * (CapsuleLayout.largeMusicTall ? 1.08 : 1)).rounded(), weight: .semibold))
                .frame(width: CapsuleLayout.largeMusicButton, height: CapsuleLayout.largeMusicButton)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var small: some View {
        let side = CapsuleLayout.artworkSide(geometry)
        // A song is named as it starts and while the pointer rests on its
        // cover, and a strip on its way out leaves as it was. Otherwise the
        // cover and bars say enough.
        let named = geometry.narrowPill || service.capsuleMusicTitleShown
            || (live ? service.musicStripNamesSong : snapshot?.namesSong == true)
        NotchCapsuleRow(size: size ?? CapsuleLayout.musicSurface(title: named ? title : nil, geometry: geometry),
                        geometry: geometry, leading: 0, trailing: 0) {
            HStack(spacing: 0) {
                NotchMusicCover(artwork: artwork, side: side, radius: side / 2, source: playback?.track)
                    .padding(.leading, CapsuleLayout.artworkInset(geometry))
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { if live { service.hoverMusicStrip(.cover, entered: $0) } }
                Group {
                    if named { Text(title).capsuleTitle().truncationMode(.tail).transition(.opacity) }
                    else { Color.clear }
                }
                .padding(.horizontal, CapsuleLayout.padding(geometry))
                .frame(maxWidth: .infinity, alignment: geometry.narrowPill ? .leading : .center)
                ZStack {
                    NotchLiveEqualizerBars(isPlaying: playing && !showsControl,
                                           bars: NotchLayout.compactMusicBarCount,
                                           barWidth: NotchLayout.compactMusicBarWidth,
                                           height: CapsuleLayout.barsHeight(geometry),
                                           tint: tint?.color ?? .white)
                        .opacity(showsControl ? 0 : 1)
                    if showsControl {
                        NotchMusicStripButton(playing: playing, tint: tint?.color ?? .white,
                                              height: CapsuleLayout.barsHeight(geometry))
                            .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: showsControl)
                .padding(.trailing, CapsuleLayout.padding(geometry))
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { if live { service.hoverMusicStrip(.bars, entered: $0) } }
            }
            .modifier(NotchMusicSwipeFeedback(enabled: snapshot == nil))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, playback?.track.artist].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAction(named: Text(FeatureStrings.radialMenu(l10n.language).mediaPlayPause)) {
            if !service.toggleMusicStripSong() { service.openActivity(.music) }
        }
        .help(title)
    }
}

/// A running timer: its mark, or the activity it shares the capsule with,
/// and its reading.
struct NotchCapsuleTimerStrip: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared

    private var geometry: NotchGeometry { displayGeometry ?? service.geometry }
    private var companion: NotchCompactActivity? { service.compactCompanion }

    var body: some View {
        if CapsuleLayout.showsLargeTimer(timer.session, companion: companion, geometry: geometry) {
            if companion == .music {
                // One card: the large timer above, the song's large player below.
                // It keeps its own width when the picker widens the island.
                let card = service.stackedCardSize(geometry: displayGeometry)
                let inset = CapsuleLayout.stackedInset
                let timerHeight = CapsuleLayout.largeTimerHeight(geometry)
                    + (timer.breath != nil ? CapsuleLayout.largeTimerRingBlock(geometry) : 0)
                let timerWidth = card.width - CapsuleLayout.stackedLead(CapsuleLayout.largeTimerSide(geometry), height: card.height) * 2
                let musicWidth = card.width - CapsuleLayout.stackedLead(CapsuleLayout.largeMusicSide(geometry), height: card.height) * 2
                VStack(spacing: 0) {
                    large(height: timerHeight, width: timerWidth, inCard: true)
                    NotchCapsuleMusicStrip(service: service,
                                           size: CGSize(width: musicWidth, height: card.height - inset * 2 - timerHeight),
                                           displayGeometry: displayGeometry, interactive: displayGeometry == nil)
                }
                .padding(.vertical, inset)
                .frame(width: card.width, height: card.height)
                .frame(width: size.width, height: size.height, alignment: .top)
            } else {
                large(height: size.height, width: size.width)
            }
        } else {
            small
        }
    }

    /// The large timer; a paced task (breathing, practice and rest) adds its
    /// ring in a window below the row.
    /// `inCard`: inside the timer-and-music card, which keeps its own inset.
    @ViewBuilder private func large(height: CGFloat, width: CGFloat, inCard: Bool = false) -> some View {
        if timer.breath != nil {
            let inset = inCard ? 0 : CapsuleLayout.stackedInset
            let side = inCard ? 0 : CapsuleLayout.largeTimerCardSide(height: height, geometry: geometry)
            let row = CapsuleLayout.largeTimerHeight(geometry)
            // The buttons move in from the card's rounder corner; the
            // reading keeps the row's own gap from the right end.
            let lead = inset + side
            VStack(spacing: 0) {
                largeRow(height: row, width: width - lead)
                    .padding(.leading, lead)
                Group {
                    if timer.session.completed { NotchFinishedRing(side: CapsuleLayout.largeTimerRing(geometry)) }
                    else { TaskBreathRing(side: CapsuleLayout.largeTimerRing(geometry)) }
                }
                    .padding(.top, CapsuleLayout.largeTimerRingTop(geometry))
                    .frame(width: width, height: max(0, height - inset * 2 - row), alignment: .top)
            }
            .padding(.vertical, inset)
            .frame(width: width, height: height, alignment: .top)
        } else {
            largeRow(height: height, width: width)
        }
    }

    /// The phone's live activity: pause and stop on the left, the timer's
    /// name and its large reading on the right.
    private func largeRow(height: CGFloat, width: CGFloat) -> some View {
        let button = CapsuleLayout.largeTimerButton(geometry)
        let label = timer.label(l10n.language)
        let next = timer.nextLabel(l10n.language)
        return HStack(spacing: 0) {
            HStack(spacing: CapsuleLayout.largeTimerButtonGap) {
                if !timer.session.completed {
                    Button { timer.pauseOrResume() } label: {
                        largeButton(timer.session.isPaused ? "play.fill" : "pause.fill", side: button,
                                    fill: Color.orange.opacity(0.30), tint: .orange)
                    }
                }
                Button { timer.cancel() } label: {
                    largeButton("xmark", side: button, fill: .white.opacity(0.16), tint: .white)
                }
            }
            .buttonStyle(.plain)
            if let next {
                // A finished phase, in the same capsule: 00:00, and the next
                // phase to start from the other round end.
                largeClock.modifier(NotchFinishedBlink(active: true))
                    .padding(.leading, CapsuleLayout.largeTimerNextGap)
                Spacer(minLength: CapsuleLayout.largeTimerNextGap)
                HStack(spacing: 8) {
                    Text(next)
                        .font(Font(CapsuleLayout.largeTimerLabelFont as CTFont))
                        .foregroundStyle(.white).lineLimit(1).fixedSize()
                    NotchCapsuleNextButton(side: button) { timer.startNext() }
                }
            } else {
                Spacer(minLength: CapsuleLayout.largeTimerMiddle)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(label)
                        .font(Font(CapsuleLayout.largeTimerLabelFont as CTFont))
                        .foregroundStyle(.orange).lineLimit(1).fixedSize()
                    if timer.session.isRunning {
                        TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                            for: timer.session, at: timer.now)), by: 1)) { _ in largeClock }
                    } else {
                        largeClock.modifier(NotchFinishedBlink(active: timer.session.completed))
                    }
                }
            }
        }
        .padding(.leading, CapsuleLayout.largeTimerSide(geometry) + CapsuleLayout.largeTimerInset)
        .padding(.trailing, CapsuleLayout.largeTimerSide(geometry)
                 + (next == nil ? CapsuleLayout.largeTimerTrailing : CapsuleLayout.largeTimerInset))
        .frame(width: width, height: height)
        .onChange(of: label) { _, _ in DispatchQueue.main.async { service.refreshPresentation() } }
    }

    private func largeButton(_ symbol: String, side: CGFloat, fill: Color, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.42, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(Circle().fill(fill))
            .contentShape(Circle())
    }

    private var largeClock: some View {
        let text = NotchTimerSupport.clockText(for: timer.session, at: timer.now)
        return Text(text)
            .font(Font(CapsuleLayout.largeTimerClockFont(geometry) as CTFont))
            .foregroundStyle(.orange)
            .lineLimit(1).fixedSize()
            .modifier(NotchRollingDigits(value: text, countsDown: !timer.session.countsUp, everySecond: true))
            .onChange(of: NotchSupport.readingShape(text)) { _, _ in
                DispatchQueue.main.async { service.refreshPresentation() }
            }
    }

    private var small: some View {
        NotchCapsuleRow(size: size, geometry: geometry,
                        leading: companion == .music ? CapsuleLayout.artworkInset(geometry) : nil,
                        first: companion.map { .companion($0) } ?? .slot(symbol),
                        last: .text(readingText, CapsuleLayout.readingFont)) {
            HStack(spacing: CapsuleLayout.markGap(companion)) {
                mark
                if timer.session.isRunning {
                    TimelineView(.periodic(from: Date(timeIntervalSinceNow: NotchTimerSupport.tickScheduleOffset(
                        for: timer.session, at: timer.now)), by: 1)) { _ in reading }
                } else {
                    reading
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FeatureStrings.notchActivities(l10n.language).phase(timer.session.phase))
        .accessibilityValue(NotchTimerSupport.clockText(for: timer.session, at: timer.now))
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }

    @ViewBuilder private var mark: some View {
        if let companion {
            NotchCapsuleCompanionMark(companion: companion, geometry: geometry)
        } else {
            NotchCapsuleSymbol(name: symbol, tint: .orange)
        }
    }

    private var symbol: String {
        timer.session.completed ? "checkmark.circle" : timer.session.isPaused ? "pause.circle"
            : timer.session.countsUp ? "stopwatch" : "timer"
    }

    private var readingText: String {
        NotchTimerSupport.compactText(for: timer.session, at: timer.now, locale: Locale(identifier: l10n.language.rawValue))
    }

    private var reading: some View {
        let text = readingText
        return Text(text)
            .font(Font(CapsuleLayout.readingFont as CTFont))
            .foregroundStyle(.orange)
            .lineLimit(1).fixedSize()
            .modifier(NotchRollingDigits(value: text, countsDown: !timer.session.countsUp, everySecond: false))
            // A reading that gains or loses a character, like 10m becoming
            // 9m, resizes the capsule; the service measures the same reading.
            .onChange(of: NotchSupport.readingShape(text)) { _, _ in
                DispatchQueue.main.async { service.refreshPresentation() }
            }
    }
}

/// What shares the capsule with a timer or an event: a download's arrow and
/// percentage, the playing track's cover, or the next
/// event's dot and countdown.
private struct NotchCapsuleCompanionMark: View {
    let companion: NotchCompactActivity
    let geometry: NotchGeometry
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        switch companion {
        case .downloads:
            HStack(spacing: CapsuleLayout.markSpacing) {
                NotchCapsuleSymbol(name: "arrow.down.circle.fill")
                if let fraction = downloads.items.first(where: { $0.active && !$0.completed })?.fraction {
                    Text(fraction, format: NotchDownloadSupport.percentFormat(l10n.language))
                        .font(Font(CapsuleLayout.smallFont as CTFont)).lineLimit(1)
                        .frame(width: CapsuleLayout.downloadPercentWidth(fraction, l10n.language), alignment: .trailing)
                }
            }
        case .music:
            let side = CapsuleLayout.artworkSide(geometry)
            NotchMusicCover(artwork: music.artwork, side: side, radius: side / 2, source: music.playback?.track)
        case .calendar:
            if let countdown = calendar.countdown {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    NotchCapsuleCalendarStrip.clockMark(countdown, now: context.date)
                }
            }
        case .timer, .keepAwake, .recorder:
            EmptyView()
        }
    }
}

/// A download: its arrow and name, its progress and the percentage.
struct NotchCapsuleDownloadStrip: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var downloads = NotchDownloadService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let item = downloads.items.first { $0.active && !$0.completed }
        let name = item?.name ?? FeatureStrings.notchFiles(l10n.language).downloadsTitle
        NotchCapsuleRow(size: size, geometry: displayGeometry ?? service.geometry, first: .companion(.downloads),
                        last: item?.fraction.map { .text($0.formatted(NotchDownloadSupport.percentFormat(l10n.language)),
                                                         CapsuleLayout.smallFont) } ?? .edge) {
            HStack(spacing: CapsuleLayout.spacing) {
                NotchCapsuleSymbol(name: "arrow.down.circle.fill")
                Text(name).font(Font(CapsuleLayout.detailFont as CTFont)).lineLimit(1).truncationMode(.middle)
                if let fraction = item?.fraction {
                    NotchMeter(value: fraction, height: CapsuleLayout.meterHeight)
                        .frame(width: CapsuleLayout.downloadMeterWidth)
                        .padding(.leading, CapsuleLayout.groupSpacing - CapsuleLayout.spacing)
                    Text(fraction, format: NotchDownloadSupport.percentFormat(l10n.language))
                        .font(Font(CapsuleLayout.smallFont as CTFont))
                        .lineLimit(1)
                        .frame(width: CapsuleLayout.downloadPercentWidth(fraction, l10n.language), alignment: .trailing)
                } else {
                    ProgressView().controlSize(.mini).frame(width: CapsuleLayout.spinnerWidth)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(item?.fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
    }
}

/// The next timed event, or the one under way: its color and title, and
/// the countdown with the time it starts or ends.
struct NotchCapsuleCalendarStrip: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var calendar = NotchCalendarService.shared
    @ObservedObject private var l10n = L10n.shared

    private var text: NotchCalendarStrings { FeatureStrings.notchCalendar(l10n.language) }
    private var geometry: NotchGeometry { displayGeometry ?? service.geometry }

    var body: some View {
        // An event ending moves the countdown on, or clears it, before the
        // strip has left.
        NotchStripHold(calendar.countdown, shows: service.compactActivity == .calendar) { content($0) }
    }

    @ViewBuilder private func content(_ countdown: NotchCalendarCountdown?) -> some View {
        if let countdown {
            let companion = service.compactCompanion
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let title = CapsuleLayout.calendarTitle(countdown, language: l10n.language)
                let remaining = NotchCalendarSupport.countdownText(until: countdown.target, now: context.date)
                NotchCapsuleRow(size: size, geometry: geometry,
                                leading: companion == .music ? CapsuleLayout.artworkInset(geometry) : nil,
                                first: companion.map { .companion($0) } ?? .edge,
                                last: companion == nil
                                    ? .text(NotchCalendarSupport.timeText(countdown, locale: l10n.language.formattingLocale()),
                                            CapsuleLayout.smallFont)
                                    : .text(remaining, CapsuleLayout.readingFont)) {
                    if let companion {
                        // Paired, what shares the capsule takes the title's place,
                        // and the title moves to the tooltip and VoiceOver.
                        HStack(spacing: CapsuleLayout.markGap(.calendar)) {
                            NotchCapsuleCompanionMark(companion: companion, geometry: geometry)
                            Self.clockMark(countdown, now: context.date)
                        }
                    } else {
                        HStack(spacing: CapsuleLayout.spacing) {
                            Self.dot(countdown.event)
                            Text(title).capsuleTitle().truncationMode(.tail)
                            // The time left keeps its place; the start or end time
                            // beside it gives way first when the bar is short.
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: CapsuleLayout.markSpacing) {
                                    Self.clock(remaining, ongoing: countdown.ongoing)
                                    Text(NotchCalendarSupport.timeText(countdown, locale: l10n.language.formattingLocale()))
                                        .font(Font(CapsuleLayout.smallFont as CTFont))
                                        .foregroundStyle(.white.opacity(0.55))
                                        .lineLimit(1).fixedSize()
                                }
                                Self.clock(remaining, ongoing: countdown.ongoing)
                            }
                            .padding(.leading, CapsuleLayout.groupSpacing - CapsuleLayout.spacing)
                            .layoutPriority(1)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(countdown.ongoing ? text.ongoing : text.next): \(title)")
                .accessibilityValue(NotchCalendarSupport.countdownAccessibilityText(
                    until: countdown.target, now: context.date, locale: l10n.language.formattingLocale()))
                .accessibilityHint(FeatureStrings.notch(l10n.language).open)
                .help(title)
            }
            .accessibilityIdentifier("notch.calendarCountdown")
        }
    }

    /// The event's dot and its countdown, as a pair shows the event.
    static func clockMark(_ countdown: NotchCalendarCountdown, now: Date) -> some View {
        HStack(spacing: CapsuleLayout.markSpacing) {
            dot(countdown.event)
            clock(NotchCalendarSupport.countdownText(until: countdown.target, now: now), ongoing: countdown.ongoing)
        }
    }

    private static func dot(_ event: NotchCalendarEvent) -> some View {
        Circle().fill(event.color.color)
            .frame(width: CapsuleLayout.calendarDotSide, height: CapsuleLayout.calendarDotSide)
            .overlay { Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5) }
    }

    /// Time left in an event under way takes the agenda's "happening now"
    /// color, so it never reads as a wait for the next one.
    private static func clock(_ remaining: String, ongoing: Bool) -> some View {
        Text(remaining)
            .font(Font(CapsuleLayout.readingFont as CTFont))
            .lineLimit(1).fixedSize()
            .foregroundStyle(ongoing ? Color.mint : Color.white)
            .modifier(NotchRollingDigits(value: remaining, countsDown: true, everySecond: false))
    }
}

/// A running Keep Awake session: its chosen icon, then, when asked for, the
/// time it has left, or infinity for a session without an end. The reading changes once
/// a minute, so the clock wakes only then.
struct NotchCapsuleKeepAwakeStrip: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    /// Another display's capsule, when the island shows on every display.
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        // Ending a session clears its end before the strip has left.
        NotchStripHold(awake.endDate, shows: awake.isActive) { content(end: $0) }
    }

    @ViewBuilder private func content(end: Date?) -> some View {
        if let end {
            TimelineView(.periodic(from: NotchKeepAwakeSupport.tickStart(until: end, now: Date()), by: 60)) { context in
                row(end: end, now: context.date)
            }
        } else {
            row(end: nil, now: Date())
        }
    }

    private func row(end: Date?, now: Date) -> some View {
        let tint = KeepAwakeIconTint.current.color ?? .white
        let icon: CapsuleLayout.RowEnd = NotchKeepAwakeSupport.drawsAppMark ? .edge : .symbol(NotchKeepAwakeSupport.symbol)
        let time: CapsuleLayout.RowEnd = end.map {
            .text(NotchKeepAwakeSupport.compactText(until: $0, now: now, locale: Locale(identifier: l10n.language.rawValue)),
                  CapsuleLayout.readingFont)
        } ?? .symbol(NotchKeepAwakeSupport.openSymbol, size: CapsuleLayout.readingFont.pointSize)
        return NotchCapsuleRow(size: size, geometry: displayGeometry ?? service.geometry, first: icon,
                               last: NotchKeepAwakeSupport.showsTime() ? time : icon) {
            HStack(spacing: CapsuleLayout.spacing) {
                // The icon can be wider than the slot other marks share; the
                // capsule measures it as drawn.
                NotchKeepAwakeMark(size: CapsuleLayout.symbolSize)
                    .foregroundStyle(tint)
                    .capsuleCentred(NotchKeepAwakeSupport.symbol)
                if !NotchKeepAwakeSupport.showsTime() {
                    EmptyView()
                } else if let end {
                    let text = NotchKeepAwakeSupport.compactText(until: end, now: now,
                                                                locale: Locale(identifier: l10n.language.rawValue))
                    Text(text)
                        .font(Font(CapsuleLayout.readingFont as CTFont))
                        .foregroundStyle(tint)
                        .lineLimit(1).fixedSize()
                        // A reading that gains or loses a character, like 10m
                        // becoming 9m, resizes the capsule; the service measures the same.
                        .onChange(of: NotchSupport.readingShape(text)) { _, _ in
                            DispatchQueue.main.async { service.refreshPresentation() }
                        }
                } else {
                    Image(systemName: NotchKeepAwakeSupport.openSymbol)
                        .font(.system(size: CapsuleLayout.readingFont.pointSize, weight: .medium))
                        .foregroundStyle(tint)
                        .capsuleCentred(NotchKeepAwakeSupport.openSymbol, size: CapsuleLayout.readingFont.pointSize)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.localized(l10n.language).keepAwakeTitle)
        .accessibilityValue(NotchKeepAwakeStrip.status(end: end, language: l10n.language))
        .accessibilityHint(FeatureStrings.notch(l10n.language).open)
        .accessibilityIdentifier("notch.keepAwake")
    }
}

/// Screen capture controls folded while an area is chosen: the tool and the
/// way back to the controls.
struct NotchCapsuleCaptureStrip: View {
    let symbol: String
    let geometry: NotchGeometry
    let size: CGSize

    var body: some View {
        NotchCapsuleRow(size: size, geometry: geometry, first: .slot(symbol), last: .slot("chevron.down")) {
            HStack(spacing: CapsuleLayout.spacing) {
                NotchCapsuleSymbol(name: symbol)
                NotchCapsuleSymbol(name: "chevron.down")
            }
        }
        .accessibilityHidden(true)
    }
}


/// The colours the Pro XDR player's buttons can take.
enum NotchPlayerButtonColor: String, CaseIterable, Identifiable {
    case artwork, orange, red, pink, purple, blue, green, white
    var id: String { rawValue }

    /// The fixed colour, or nil when the buttons follow the cover.
    var color: Color? {
        switch self {
        case .artwork: return nil
        case .orange: return .orange
        case .red: return .red
        case .pink: return .pink
        case .purple: return .purple
        case .blue: return .blue
        case .green: return .green
        case .white: return .white
        }
    }

    func name(_ ru: Bool) -> String {
        switch self {
        case .artwork: return ru ? "Как обложка" : "Like the cover"
        case .orange: return ru ? "Оранжевый" : "Orange"
        case .red: return ru ? "Красный" : "Red"
        case .pink: return ru ? "Розовый" : "Pink"
        case .purple: return ru ? "Фиолетовый" : "Purple"
        case .blue: return ru ? "Синий" : "Blue"
        case .green: return ru ? "Зелёный" : "Green"
        case .white: return ru ? "Белый" : "White"
        }
    }
}

/// A voice note recording while the side panel is away: the large stopwatch's
/// shape, pause and stop on the left, the red dot and the time on the right.
/// Below the Pro XDR bar it is large; elsewhere a dot and the time.
struct NotchCapsuleRecorderStrip: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    var displayGeometry: NotchGeometry? = nil
    @ObservedObject private var recorder = EdgeDockRecorder.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var breathe = false

    private var geometry: NotchGeometry { displayGeometry ?? service.geometry }
    private static let red = Color(red: 1, green: 0.27, blue: 0.23)
    private var ru: Bool { l10n.language == .ru }

    var body: some View {
        Group {
            if CapsuleLayout.showsLargeMusic(geometry) { large } else { small }
        }
        .onChange(of: recorder.state, initial: true) { _, state in breathe = state == .recording }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ru ? "Диктофон" : "Recorder")
    }

    private var large: some View {
        let button = CapsuleLayout.largeTimerButton(geometry)
        return HStack(spacing: 0) {
            HStack(spacing: CapsuleLayout.largeTimerButtonGap) {
                Button { recorder.togglePause() } label: {
                    largeButton(recorder.state == .paused ? "play.fill" : "pause.fill", side: button,
                                fill: Self.red.opacity(0.30), tint: Self.red)
                }
                .help(recorder.state == .paused ? (ru ? "Продолжить" : "Resume") : (ru ? "Пауза" : "Pause"))
                Button { recorder.toggleRecording() } label: {
                    largeButton("stop.fill", side: button, fill: .white.opacity(0.16), tint: .white)
                }
                .help(ru ? "Остановить и сохранить" : "Stop and save")
            }
            .buttonStyle(.plain)
            Spacer(minLength: CapsuleLayout.largeTimerMiddle)
            Button { EdgeDockService.shared.openRecorder() } label: {
                HStack(spacing: 8) {
                    dot(CapsuleLayout.largeRecorderDot)
                    TimelineView(.periodic(from: .now, by: 0.5)) { context in
                        clock(context.date, font: CapsuleLayout.largeTimerClockFont(geometry))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(ru ? "Открыть диктофон" : "Open the recorder")
        }
        .padding(.leading, CapsuleLayout.largeTimerSide(geometry) + CapsuleLayout.largeTimerInset)
        .padding(.trailing, CapsuleLayout.largeTimerSide(geometry) + CapsuleLayout.largeTimerTrailing)
        .frame(width: size.width, height: size.height)
    }

    private var small: some View {
        NotchCapsuleRow(size: size, geometry: geometry) {
            Button { EdgeDockService.shared.openRecorder() } label: {
                HStack(spacing: CapsuleLayout.spacing) {
                    dot(9)
                    TimelineView(.periodic(from: .now, by: 0.5)) { context in
                        clock(context.date, font: CapsuleLayout.readingFont)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func dot(_ side: CGFloat) -> some View {
        Circle().fill(Self.red)
            .frame(width: side, height: side)
            .opacity(recorder.state == .paused ? 0.45 : breathe ? 0.35 : 1)
            .animation(recorder.state == .recording
                       ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default, value: breathe)
    }

    private func clock(_ now: Date, font: NSFont) -> some View {
        let text = recorder.clockText(at: now)
        return Text(text)
            .font(Font(font as CTFont))
            .monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1).fixedSize()
            .onChange(of: NotchSupport.readingShape(text)) { _, _ in
                DispatchQueue.main.async { service.refreshPresentation() }
            }
    }

    private func largeButton(_ symbol: String, side: CGFloat, fill: Color, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: side * 0.42, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: side, height: side)
            .background(Circle().fill(fill))
            .contentShape(Circle())
    }
}

/// Starts a finished Pomodoro's next phase, in the pause button's own look.
struct NotchCapsuleNextButton: View {
    let side: CGFloat
    let action: () -> Void
    @ObservedObject private var timer = NotchTimerService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var hovering = false

    private var title: String {
        let text = FeatureStrings.notchActivities(l10n.language)
        return text.start + ": " + text.phase(timer.session.nextPhase)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: side * 0.42, weight: .bold))
                .foregroundStyle(.orange)
                .frame(width: side, height: side)
                .background(Circle().fill(Color.orange.opacity(hovering ? 0.42 : 0.30)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A finished practice: one whole ring and a tick, as large as the ring was.
struct NotchFinishedRing: View {
    let side: CGFloat
    var island = false

    var body: some View {
        let line = island ? 9 : (side * 0.065).rounded()
        ZStack {
            Circle().stroke(Color.orange, lineWidth: line).padding(line / 2)
            Image(systemName: "checkmark")
                .font(.system(size: (side * 0.26).rounded(), weight: .medium))
                .foregroundStyle(island ? .orange : .white)
        }
        .frame(width: side, height: side)
    }
}

/// A finished timer's 00:00 breathes for its first minute, then rests lit.
private struct NotchFinishedBlink: ViewModifier {
    let active: Bool
    @State private var began = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let beat = 0.8, beats = 76

    func body(content: Content) -> some View {
        if active, !reduceMotion {
            TimelineView(.explicit((0...Self.beats).map { began.addingTimeInterval(Double($0) * Self.beat) })) { context in
                let step = Int((context.date.timeIntervalSince(began) / Self.beat).rounded())
                let dim = step < Self.beats && step % 2 == 1
                content.opacity(dim ? 0.3 : 1).animation(.easeInOut(duration: Self.beat * 0.8), value: dim)
            }
        } else {
            content
        }
    }
}

/// The close button at a tall banner's other round end, concentric with it
/// as the mark is with its own.
struct NotchCapsuleCloseButton: View {
    let geometry: NotchGeometry
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let side = NotchCapsuleLayout.jarvisIconSide(geometry)
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: side * 0.32, weight: .bold))
                .foregroundStyle(.white.opacity(hovering ? 1 : 0.8))
                .frame(width: side, height: side)
                .background(.white.opacity(hovering ? 0.24 : 0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.trailing, NotchCapsuleLayout.jarvisLeading(geometry))
        .accessibilityLabel(L10n.shared.language == .ru ? "Закрыть" : "Close")
    }
}

