// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import AVFoundation
import SwiftUI

/// The side panel's voice recorder: voice notes as plain m4a files in one
/// folder (Documents/Диктофон unless another is chosen), newest first. A
/// recording keeps going while the panel is closed; nothing leaves the Mac.
final class EdgeDockRecorder: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = EdgeDockRecorder()

    struct Recording: Identifiable, Equatable {
        let url: URL
        let date: Date
        let duration: TimeInterval
        var id: URL { url }
    }

    enum State: Equatable { case idle, recording, paused }

    @Published private(set) var state = State.idle
    @Published private(set) var recordings: [Recording] = []
    @Published private(set) var playing: URL?
    @Published private(set) var micDenied = false
    @Published private(set) var failed = false
    /// The recording is shown in the island, the side panel being away.
    @Published var inIsland = false

    private var recorder: AVAudioRecorder?
    /// A voice recording: the microphone through macOS's voice processing,
    /// as Jarvis hears it, so it is as loud beside Jarvis as without it.
    private var voice: VoiceTake?
    private var player: AVAudioPlayer?
    /// Time recorded before the current stretch, and when that stretch began.
    private var banked: TimeInterval = 0
    private var stretchStart: Date?

    private override init() {
        super.init()
        reload()
    }

    // MARK: Folder

    static var defaultFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appending(path: L10n.shared.language == .ru ? "Диктофон" : "Voice Notes", directoryHint: .isDirectory)
    }

    var folder: URL {
        if let path = UserDefaults.standard.string(forKey: DefaultsKey.edgeDockRecorderFolder), !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return Self.defaultFolder
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L10n.shared.language == .ru ? "Выбрать" : "Choose"
        panel.directoryURL = folder
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UserDefaults.standard.set(url.path, forKey: DefaultsKey.edgeDockRecorderFolder)
        reload()
    }

    func revealFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
        // The file still being recorded is not a recording yet.
        let current = recorder?.url.standardizedFileURL
        recordings = files.filter { $0.pathExtension.lowercased() == "m4a" && $0.standardizedFileURL != current }.map { url in
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            let duration = (try? AVAudioPlayer(contentsOf: url))?.duration ?? 0
            return Recording(url: url, date: date, duration: duration)
        }
        .sorted { $0.date > $1.date }
    }

    // MARK: Recording

    /// How long the current recording runs, pauses left out.
    func elapsed(at now: Date) -> TimeInterval {
        banked + (stretchStart.map { now.timeIntervalSince($0) } ?? 0)
    }

    /// The time as the island shows it: minutes and seconds, hours past one.
    func clockText(at now: Date) -> String {
        let total = Int(max(0, elapsed(at: now)))
        let h = total / 3600, m = (total / 60) % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    func toggleRecording() {
        state == .idle ? start() : stop()
    }

    func togglePause() {
        guard recorder != nil || voice != nil else { return }
        switch state {
        case .recording:
            recorder?.pause()
            voice?.pause()
            banked = elapsed(at: Date())
            stretchStart = nil
            state = .paused
        case .paused:
            if let voice { guard voice.resume() else { failed = true; return } } else { recorder?.record() }
            stretchStart = Date()
            state = .recording
        case .idle:
            break
        }
    }

    private func start() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            begin()
        case .notDetermined:
            Permissions.shared.requestMicrophone { [weak self] granted in
                guard let self else { return }
                self.micDenied = !granted
                if granted { self.begin() }
            }
        default:
            micDenied = true
        }
    }

    private func begin() {
        stopPlaying()
        micDenied = false
        failed = false
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
            let name = (L10n.shared.language == .ru ? "Запись " : "Voice note ") + formatter.string(from: Date())
            let url = folder.appending(path: name + ".m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                AVEncoderBitRateKey: Self.highQuality ? 128_000 : 64_000,
            ]
            // Voice processing first: the microphone as loud and as clean as
            // Jarvis has it. Where it cannot run, the plain recorder.
            if let voice = VoiceTake(url: url, settings: settings) {
                self.voice = voice
            } else {
                let recorder = try AVAudioRecorder(url: url, settings: settings)
                guard recorder.record() else { failed = true; return }
                self.recorder = recorder
            }
            banked = 0
            stretchStart = Date()
            state = .recording
        } catch {
            failed = true
        }
    }

    private func stop() {
        recorder?.stop()
        recorder = nil
        voice?.finish()
        voice = nil
        banked = 0
        stretchStart = nil
        state = .idle
        inIsland = false
        reload()
    }

    // MARK: Playback

    func togglePlay(_ recording: Recording) {
        if playing == recording.url { stopPlaying(); return }
        stopPlaying()
        guard state == .idle, let player = try? AVAudioPlayer(contentsOf: recording.url) else { return }
        player.delegate = self
        player.play()
        self.player = player
        playing = recording.url
    }

    func progress() -> Double {
        guard let player, player.duration > 0 else { return 0 }
        return player.currentTime / player.duration
    }

    /// Where playback is, in seconds.
    func playedTime() -> TimeInterval { player?.currentTime ?? 0 }

    /// Moves playback to a share of the recording, from the row's bar.
    func seek(_ fraction: Double) {
        guard let player, player.duration > 0 else { return }
        player.currentTime = max(0, min(1, fraction)) * player.duration
    }

    private func stopPlaying() {
        player?.stop()
        player = nil
        playing = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in self?.stopPlaying() }
    }

    // MARK: Files

    func reveal(_ recording: Recording) {
        NSWorkspace.shared.activateFileViewerSelecting([recording.url])
    }

    // MARK: Settings

    static var askBeforeDelete: Bool {
        get { UserDefaults.standard.object(forKey: DefaultsKey.edgeDockRecorderAskDelete) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKey.edgeDockRecorderAskDelete) }
    }

    static var highQuality: Bool {
        get { UserDefaults.standard.string(forKey: DefaultsKey.edgeDockRecorderQuality) != "standard" }
        set { UserDefaults.standard.set(newValue ? "high" : "standard", forKey: DefaultsKey.edgeDockRecorderQuality) }
    }

    /// Settings changed from the gear redraw the page.
    func settingsChanged() { objectWillChange.send() }

    /// The ✕ on a row: asks first unless told not to, then into the Trash.
    func requestDelete(_ recording: Recording, title: String) {
        guard Self.askBeforeDelete else { trash(recording); return }
        let ru = L10n.shared.language == .ru
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = ru ? "Удалить запись «\(title)»?" : "Delete “\(title)”?"
            alert.informativeText = ru ? "Она попадёт в Корзину, оттуда её можно вернуть."
                                       : "It goes to the Trash, where it can be put back."
            alert.addButton(withTitle: ru ? "Удалить" : "Delete").hasDestructiveAction = true
            alert.addButton(withTitle: ru ? "Отмена" : "Cancel")
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = ru ? "Больше не спрашивать" : "Don’t ask again"
            let answer = NotchIslandAlert.run(alert, above: EdgeDockService.shared.window)
            guard answer == .alertFirstButtonReturn else { return }
            if alert.suppressionButton?.state == .on { Self.askBeforeDelete = false; self.settingsChanged() }
            self.trash(recording)
        }
    }

    /// Into the Trash, where it can still be put back.
    func trash(_ recording: Recording) {
        if playing == recording.url { stopPlaying() }
        NSWorkspace.shared.recycle([recording.url]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }
}

// MARK: - View

/// The recorder's page: the running time large, with a red dot that breathes
/// while recording, the record and pause buttons, then the recordings.
struct EdgeDockRecorderView: View {
    var preview = false
    @ObservedObject private var recorder = EdgeDockRecorder.shared
    @State private var breathe = false
    @AppStorage(DefaultsKey.edgeDockRecorderShown) private var shownRaw = 5
    private var shown: Int { EdgeDockService.recorderChoices.contains(shownRaw) ? shownRaw : 5 }

    private var ru: Bool { L10n.shared.language == .ru }
    private static let red = Color(red: 1, green: 0.27, blue: 0.23)

    var body: some View {
        VStack(spacing: 12) {
            header
            clockRow
            list
        }
        .padding(.horizontal, 4)
        .onAppear { if !preview { recorder.reload() } }
    }

    private var header: some View {
        HStack {
            Text(ru ? "Диктофон" : "Recorder").font(.system(size: 14, weight: .semibold))
            Spacer()
            HStack(spacing: 4) {
                iconButton("folder", help: ru ? "Открыть папку записей" : "Open recordings folder", size: 28) {
                    recorder.revealFolder()
                }
                NotchMenuButton(title: ru ? "Настройки диктофона" : "Recorder settings", items: settingsItems,
                                cornerRadius: 9) {
                    icon("gearshape", size: 28)
                }
                .help(ru ? "Настройки диктофона" : "Recorder settings")
            }
        }
        .frame(height: 28)
    }

    /// As the island's large timer: the time big and light, the red dot on
    /// its left.
    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let active = recorder.state != .idle
            HStack(spacing: 10) {
                Circle()
                    .fill(Self.red.opacity(active ? 1 : 0.35))
                    .frame(width: 12, height: 12)
                    .opacity(recorder.state == .recording && breathe ? 0.35 : 1)
                    .animation(recorder.state == .recording
                               ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default, value: breathe)
                Text(Self.format(recorder.elapsed(at: context.date)))
                    .font(.system(size: 44, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(active ? 1 : 0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .onChange(of: recorder.state, initial: true) { _, state in breathe = state == .recording }
    }

    /// The time and its red dot on the left, pause and record on the right
    /// of the same row, the record button as tall as the digits.
    private var clockRow: some View {
        HStack(spacing: 10) {
            clock
            Spacer(minLength: 4)
            if recorder.state != .idle {
                roundButton(recorder.state == .paused ? "play.fill" : "pause.fill",
                            help: recorder.state == .paused ? (ru ? "Продолжить" : "Resume") : (ru ? "Пауза" : "Pause"),
                            size: 32) { recorder.togglePause() }
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            Button { recorder.toggleRecording() } label: {
                ZStack {
                    Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2).frame(width: 40, height: 40)
                    RoundedRectangle(cornerRadius: recorder.state == .idle ? 15 : 4, style: .continuous)
                        .fill(Self.red)
                        .frame(width: recorder.state == .idle ? 30 : 16, height: recorder.state == .idle ? 30 : 16)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(recorder.state == .idle ? (ru ? "Начать запись" : "Record") : (ru ? "Остановить и сохранить" : "Stop and save"))
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: recorder.state)
        .overlay(alignment: .bottomLeading) {
            if recorder.micDenied || recorder.failed {
                Text(recorder.micDenied
                     ? (ru ? "Нет доступа к микрофону: разрешите в Системных настройках" : "No microphone access: allow it in System Settings")
                     : (ru ? "Не удалось начать запись" : "Couldn’t start recording"))
                    .font(.system(size: 10.5)).foregroundStyle(.orange)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .offset(y: 14)
            }
        }
    }

    private var list: some View {
        Group {
            if recorder.recordings.isEmpty {
                Text(ru ? "Записей пока нет" : "No recordings yet")
                    .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(recorder.recordings.prefix(shown)) { row($0) }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.top, 8)
    }

    private func row(_ recording: EdgeDockRecorder.Recording) -> some View {
        let playing = recorder.playing == recording.url
        return HStack(spacing: 10) {
            roundButton(playing ? "stop.fill" : "play.fill", help: playing ? (ru ? "Остановить" : "Stop") : (ru ? "Слушать" : "Play"),
                        size: 28) { recorder.togglePlay(recording) }
                .disabled(recorder.state != .idle)
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.title(recording.date, ru: ru))
                    .font(.system(size: 12, weight: .medium)).lineLimit(1)
                // The second line keeps its height while playing, so the row
                // does not shrink: the time, or a bar to drag through it.
                Group {
                    if playing {
                        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                            HStack(spacing: 8) {
                                EdgeDockScrubBar(progress: recorder.progress(), tint: Self.red) { recorder.seek($0) }
                                Text(Self.format(recorder.playedTime(), tenths: false))
                                    .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                            }
                        }
                    } else {
                        Text(Self.format(recording.duration, tenths: false))
                            .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(height: 14)
            }
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                NotchMenuButton(title: ru ? "Действия" : "Actions", items: [
                    NotchMenuItem(title: ru ? "Показать в Finder" : "Show in Finder", symbol: "folder") { recorder.reveal(recording) },
                    NotchMenuItem(title: ru ? "Удалить в Корзину" : "Move to Trash", symbol: "trash") {
                        recorder.requestDelete(recording, title: Self.title(recording.date, ru: ru))
                    },
                ], cornerRadius: 8) {
                    icon("ellipsis", size: 24)
                }
                iconButton("folder", help: ru ? "Показать в Finder" : "Show in Finder", size: 24) { recorder.reveal(recording) }
                iconButton("xmark", help: ru ? "Удалить" : "Delete", size: 24) {
                    recorder.requestDelete(recording, title: Self.title(recording.date, ru: ru))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.065), lineWidth: 0.5))
    }

    /// The gear's choices: how deleting goes, the recording quality, the folder.
    private var settingsItems: [NotchMenuItem] {
        let ask = EdgeDockRecorder.askBeforeDelete, high = EdgeDockRecorder.highQuality
        return [
            NotchMenuItem(title: ru ? "Спрашивать перед удалением" : "Ask before deleting", checked: ask) {
                EdgeDockRecorder.askBeforeDelete = true; recorder.settingsChanged()
            },
            NotchMenuItem(title: ru ? "Удалять сразу (в Корзину)" : "Delete at once (to the Trash)", checked: !ask) {
                EdgeDockRecorder.askBeforeDelete = false; recorder.settingsChanged()
            },
            .separator,
            NotchMenuItem(title: ru ? "Высокое качество (128 кбит/с)" : "High quality (128 kbit/s)", checked: high) {
                EdgeDockRecorder.highQuality = true; recorder.settingsChanged()
            },
            NotchMenuItem(title: ru ? "Обычное качество (64 кбит/с, меньше файлы)" : "Standard quality (64 kbit/s, smaller files)",
                          checked: !high) {
                EdgeDockRecorder.highQuality = false; recorder.settingsChanged()
            },
            .separator,
            NotchMenuItem(title: (ru ? "Папка: " : "Folder: ") + recorder.folder.lastPathComponent + " – "
                          + (ru ? "выбрать…" : "choose…"), symbol: "folder.badge.gearshape") { recorder.chooseFolder() },
        ]
    }

    /// A quiet glyph, the same grey as the scratchpad's controls.
    private func icon(_ symbol: String, size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.43, weight: .regular))
            .foregroundStyle(.white.opacity(0.55))
            .frame(width: size, height: size)
            .contentShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }

    private func iconButton(_ symbol: String, help: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) { icon(symbol, size: size) }
            .buttonStyle(NotchButtonStyle(cornerRadius: size * 0.32, lifts: false))
            .help(help)
            .accessibilityLabel(help)
    }

    /// The island's round buttons: one even dark tone and a faint ring.
    private func roundButton(_ symbol: String, help: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: size, height: size)
                .background(Circle().fill(Color(red: 30 / 255, green: 29 / 255, blue: 33 / 255)))
                .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 0.75))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    static func format(_ seconds: TimeInterval, tenths: Bool = true) -> String {
        let total = max(0, seconds)
        let minutes = Int(total) / 60, secs = Int(total) % 60
        let hours = minutes / 60
        let base = hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes % 60, secs)
                             : String(format: "%02d:%02d", minutes, secs)
        return tenths ? base + String(format: ",%d", Int(total * 10) % 10) : base
    }

    static func title(_ date: Date, ru: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: ru ? "ru_RU" : "en_US")
        f.dateFormat = Calendar.current.isDateInToday(date) ? (ru ? "'Сегодня', HH:mm" : "'Today', HH:mm") : "d MMM, HH:mm"
        return f.string(from: date)
    }
}

/// A thin bar of how far a recording has played; click or drag along it to
/// move playback there.
private struct EdgeDockScrubBar: View {
    let progress: Double
    let tint: Color
    let seek: (Double) -> Void
    @State private var dragging: Double?
    @State private var hovering = false

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let shown = dragging ?? progress
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16)).frame(height: 3)
                Capsule().fill(tint).frame(width: max(3, width * shown), height: 3)
                Circle().fill(.white)
                    .frame(width: 9, height: 9)
                    .offset(x: width * shown - 4.5)
                    .opacity(hovering || dragging != nil ? 1 : 0)
            }
            .frame(height: proxy.size.height)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let share = max(0, min(1, value.location.x / width))
                    dragging = share
                    seek(share)
                }
                .onEnded { _ in dragging = nil })
        }
        .frame(height: 14)
    }
}

/// One recording through AVAudioEngine with voice processing on its input:
/// gain, noise and echo handled as for a call, other audio left at its level,
/// written to the same m4a the plain recorder makes.
private final class VoiceTake {
    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private let lock = NSLock()

    init?(url: URL, settings: [String: Any]) {
        let input = engine.inputNode
        do { try input.setVoiceProcessingEnabled(true) } catch { return nil }
        if #available(macOS 14.0, *) {
            input.voiceProcessingOtherAudioDuckingConfiguration =
                AVAudioVoiceProcessingOtherAudioDuckingConfiguration(enableAdvancedDucking: false, duckingLevel: .min)
        }
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
              let file = try? AVAudioFile(forWriting: url, settings: settings,
                                          commonFormat: .pcmFormatFloat32, interleaved: false)
        else { return nil }
        self.file = file
        let target = file.processingFormat
        if source != target {
            guard let converter = AVAudioConverter(from: source, to: target) else { return nil }
            // Voice processing may give several channels; the note is mono.
            if source.channelCount > target.channelCount { converter.channelMap = [0] }
            self.converter = converter
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: source) { [weak self] buffer, _ in
            self?.write(buffer)
        }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    private func write(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard let file else { return }
        guard let converter else { try? file.write(from: buffer); return }
        let ratio = file.processingFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity) else { return }
        var given = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buffer
        }
        if error == nil, out.frameLength > 0 { try? file.write(from: out) }
    }

    func pause() { engine.pause() }

    func resume() -> Bool { (try? engine.start()) != nil }

    /// Stops the microphone and closes the file, which only then is whole.
    func finish() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? engine.inputNode.setVoiceProcessingEnabled(false)
        lock.lock(); file = nil; lock.unlock()
    }
}

