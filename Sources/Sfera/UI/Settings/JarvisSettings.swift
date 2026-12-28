// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI
import AppKit

/// The voice assistant: running it, what it may do here, and its light.
struct JarvisSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.jarvisBridgeEnabled) private var jarvisBridgeEnabled = true
    @AppStorage(DefaultsKey.jarvisIslandAnswers) private var jarvisIslandAnswers = true
    @AppStorage(DefaultsKey.jarvisIslandImportantOnly) private var jarvisIslandImportantOnly = false
    @AppStorage(DefaultsKey.jarvisIslandInput) private var jarvisIslandInput = true
    @AppStorage(DefaultsKey.jarvisGlowOn) private var jarvisGlowOn = true
    @AppStorage(DefaultsKey.jarvisGlowLook) private var jarvisGlowLook = 0
    @AppStorage(DefaultsKey.jarvisGlowWidth) private var jarvisGlowWidth = 1
    @AppStorage(DefaultsKey.jarvisGlowBrightness) private var jarvisGlowBrightness = 1.0
    @AppStorage(DefaultsKey.jarvisGlowBelowBar) private var jarvisGlowBelowBar = false
    @AppStorage(DefaultsKey.notchProXDR) private var proXDR = false
    @AppStorage(DefaultsKey.jarvisGlowVoice) private var jarvisGlowVoice = true
    @AppStorage(DefaultsKey.jarvisScheduleOn) private var jarvisScheduleOn = false
    @AppStorage(DefaultsKey.jarvisWakeMinute) private var jarvisWakeMinute = 480
    @AppStorage(DefaultsKey.jarvisSleepMinute) private var jarvisSleepMinute = 1380
    @AppStorage(DefaultsKey.jarvisFolder) private var jarvisFolder = ""
    @ObservedObject private var jarvis = JarvisControl.shared

    private var ru: Bool { l10n.language == .ru }

    var body: some View {
        SettingsForm(ru ? "Джарвис" : "Jarvis") {
            jarvisSection
            SettingsSection(ru ? "Что ему можно" : "What it may do") {
                SettingsNote(ru
                    ? "Голосовой ассистент управляет громкостью приложений и плеером, читает задачи и календарь, открывает боковую панель и разделы настроек через ссылки sfera://jarvis/…. Только заданные команды; каждая записывается в журнал."
                    : "The voice assistant sets app volumes, controls the player, reads tasks and the calendar and opens the side panel and Settings pages through sfera://jarvis/… links. Only a fixed set of commands; each one is logged.")
                Toggle(ru ? "Принимать команды Джарвиса" : "Accept Jarvis commands",
                       isOn: $jarvisBridgeEnabled)
                Toggle(ru ? "Показывать ответы Джарвиса в острове" : "Show Jarvis's answers in the island",
                       isOn: $jarvisIslandAnswers)
                    .disabled(!jarvisBridgeEnabled)
                Toggle(ru ? "Выводить только важное" : "Show only what matters",
                       isOn: $jarvisIslandImportantOnly)
                    .disabled(!jarvisBridgeEnabled)
                    .help(ru
                          ? "На экран попадают тексты для копирования и напоминания. Обычные ответы Джарвис только произносит."
                          : "Texts to copy and reminders reach the screen. Ordinary answers are only spoken.")
                Toggle(ru ? "Принимать ссылки и картинки через остров" : "Take links and pictures in the island",
                       isOn: $jarvisIslandInput)
                    .disabled(!jarvisBridgeEnabled)
                    .help(ru
                          ? "Страница «Джарвис» в острове: вставьте ссылку или текст, или картинку из буфера — Джарвис их заберёт."
                          : "The island's Jarvis page: paste a link, a text or a picture from the clipboard for Jarvis to take.")
                Button {
                    if let file = JarvisBridge.logFile, FileManager.default.fileExists(atPath: file.path) {
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    } else if let folder = DataFiles.folder {
                        NSWorkspace.shared.open(folder)
                    }
                } label: {
                    Label(ru ? "Показать журнал" : "Show log", systemImage: "doc.text.magnifyingglass")
                }
            }
            jarvisGlowSection
        }
    }

    private var jarvisSection: some View {
        SettingsSection(ru ? "Работа" : "Running") {
            SettingsNote(ru
                ? "Пока Джарвис остановлен, он не слушает микрофон и не тратит ресурсы. Расписание срабатывает в указанное время, а пропущенное (Mac спал или Sfera Guro был закрыт) догоняет при следующей проверке. Запуск или остановка вручную действуют до следующего времени по расписанию."
                : "While Jarvis is stopped it does not listen and uses nothing. The schedule acts at its times and catches up on a time it missed while the Mac slept or Sfera Guro was closed. Starting or stopping by hand holds until the next scheduled time.")
            HStack(spacing: 10) {
                Circle()
                    .fill(jarvis.state == .running ? Color.green : jarvis.state == .stopped ? Color.secondary : Color.orange)
                    .frame(width: 8, height: 8)
                Text(jarvisStatus).lineLimit(1)
                Spacer(minLength: 8)
                if jarvis.busy { ProgressView().controlSize(.small) }
                Button {
                    if jarvis.state == .running { jarvis.stop() } else { jarvis.start() }
                } label: {
                    Label(jarvis.state == .running ? (ru ? "Остановить" : "Stop") : (ru ? "Запустить" : "Start"),
                          systemImage: jarvis.state == .running ? "stop.fill" : "play.fill")
                }
                .disabled(jarvis.busy || JarvisControl.missing != nil)
            }
            if let problem = jarvis.problem, problem != jarvisStatus {
                SettingsSmallText(problem).foregroundStyle(.orange)
            }
            Toggle(ru ? "Спать и просыпаться по расписанию" : "Sleep and wake on a schedule", isOn: $jarvisScheduleOn)
            if jarvisScheduleOn {
                SettingsLabeled(ru ? "Просыпается в" : "Wakes at") { SettingsTimeField(ru ? "Просыпается в" : "Wakes at", date: minuteBinding($jarvisWakeMinute)) }
                SettingsLabeled(ru ? "Засыпает в" : "Sleeps at") { SettingsTimeField(ru ? "Засыпает в" : "Sleeps at", date: minuteBinding($jarvisSleepMinute)) }
            }
            HStack(spacing: 10) {
                Text(ru ? "Папка" : "Folder").settingsTitle()
                Spacer(minLength: 8)
                Text(JarvisControl.folder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Button(ru ? "Выбрать…" : "Choose…") { chooseJarvisFolder() }
            }
        }
        .task {
            // The state shows while the page is open, Jarvis being started and
            // stopped by voice and by its own watchdog as well.
            while !Task.isCancelled {
                jarvis.refresh()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    /// The light along the screen's edge while Jarvis speaks.
    private var jarvisGlowSection: some View {
        SettingsSection(ru ? "Подсветка" : "Light") {
            SettingsNote(ru
                ? "Свет идёт поверх окон и не мешает нажимать. Когда Джарвис замолкает, плавно гаснет."
                : "The light lies over the windows and never takes a click. It fades once Jarvis is quiet.")
            Toggle(ru ? "Подсвечивать экран, когда Джарвис говорит" : "Light the screen's edge while Jarvis speaks",
                   isOn: $jarvisGlowOn)
                .disabled(!jarvisBridgeEnabled)
            SettingsSegmented(ru ? "Вид" : "Look", selection: $jarvisGlowLook) {
                Text(ru ? "Сияние" : "Aura").tag(0)
                Text(ru ? "Кромка" : "Rim").tag(1)
                Text(ru ? "Лёд" : "Ice").tag(2)
                Text(ru ? "От острова" : "From the island").tag(3)
            }
            SettingsSegmented(ru ? "Толщина" : "Width", selection: $jarvisGlowWidth) {
                Text(ru ? "Тонкая" : "Thin").tag(0)
                Text(ru ? "Средняя" : "Medium").tag(1)
                Text(ru ? "Широкая" : "Wide").tag(2)
            }
            Toggle(ru ? "Начинать под чёрной полосой (Pro XDR)" : "Start under the black bar (Pro XDR)",
                   isOn: $jarvisGlowBelowBar)
                .disabled(!proXDR)
                .help(ru ? "Чёрная полоса сверху остаётся чёрной, а свет идёт под ней, вокруг острова."
                         : "The bar at the top stays black; the light runs under it, around the island.")
            SettingsLabeled(ru ? "Яркость" : "Brightness") {
                HStack(spacing: 8) {
                    Slider(value: $jarvisGlowBrightness, in: 0.2...1, step: 0.05)
                        .frame(width: 180)
                        .accessibilityLabel(ru ? "Яркость" : "Brightness")
                    Text("\(Int((jarvisGlowBrightness * 100).rounded())) %").monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 46, alignment: .trailing)
                }
            }
            Toggle(ru ? "Реагировать на громкость голоса" : "Follow the voice's loudness", isOn: $jarvisGlowVoice)
            SettingsLabeled(ru ? "Проверить" : "Try it") {
                Button(ru ? "Показать" : "Show") { JarvisGlow.shared.preview() }
            }
        }
    }

    private var jarvisStatus: String {
        if let missing = JarvisControl.missing { return missing }
        switch jarvis.state {
        case .running: return ru ? "Работает и слушает" : "Running and listening"
        case .stopped: return ru ? "Остановлен" : "Stopped"
        case .unknown: return ru ? "Проверяю…" : "Checking…"
        }
    }

    private func minuteBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(minutes.wrappedValue * 60))
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }

    private func chooseJarvisFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = JarvisControl.folder
        panel.prompt = ru ? "Выбрать" : "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            jarvisFolder = url.path
            jarvis.refresh()
        }
    }
}
