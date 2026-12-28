// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// Neural networks: whether they are let in, to what, and how to connect one.
struct AISettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.aiAccessOn) private var isOn = false
    @State private var open = AIAccess.open()
    /// What was just copied, or what went wrong with Claude.
    @State private var copied: String?
    @State private var problem: String?
    @State private var busy = false

    private var ru: Bool { l10n.language == .ru }

    var body: some View {
        SettingsForm(ru ? "Нейросети" : "Neural networks") {
            SettingsSection(ru ? "Доступ" : "Access") {
                SettingsNote(ru
                    ? "Claude, ChatGPT и другие смогут читать открытые разделы, добавлять и раскладывать записи по вашей просьбе. Удалять они не могут. Каждое действие видно в журнале."
                    : "Claude, ChatGPT and others can read the open sections and add and sort records when you ask. They cannot delete. Every action is in the log.")
                Toggle(ru ? "Пускать нейросети в Sfera Guro" : "Let neural networks into Sfera Guro", isOn: $isOn)
                    .onChange(of: isOn) { _, _ in AIAccess.settle(in: JarvisBridge.folder) }
                SettingsSmallText(ru ? "Что нейросеть прочитает, уходит в её компанию: Anthropic, OpenAI или другую."
                                     : "What a neural network reads goes to its company: Anthropic, OpenAI or another.")
                    .foregroundStyle(.secondary)
            }
            SettingsSection(ru ? "Что открыто" : "What is open") {
                SettingsNote(ru ? "Выключенный раздел нейросеть не прочитает и не изменит." : "A section turned off is neither read nor changed.")
                ForEach(AIAccess.Section.allCases) { section in
                    Toggle(section.title(ru), isOn: Binding {
                        open.contains(section)
                    } set: { now in
                        AIAccess.set(section, open: now)
                        open = AIAccess.open()
                    })
                }
            }
            .disabled(!isOn)
            SettingsSection(ru ? "Подключить" : "Connect") {
                SettingsNote(ru
                    ? "Один раз для каждой программы. После подключения начните новый чат и попросите, например: «Разложи мои пункты по сферам»."
                    : "Once for each program. Then start a new chat and ask, say: “Sort my points into spheres”.")
                SettingsRow(symbol: nil, title: "Claude",
                            caption: ru ? "Claude откроется и сам спросит, установить ли Sfera Guro." : "Claude opens and asks by itself whether to install Sfera Guro.") {
                    Button(ru ? "Подключить" : "Connect") { connectClaude() }
                        .disabled(busy || !AIConnect.hasClaude)
                }
                SettingsRow(symbol: nil, title: ru ? "ChatGPT и Codex" : "ChatGPT and Codex",
                            caption: ru ? "В ChatGPT на Mac: Settings → MCP servers → Add server → STDIO. Вставьте путь в поле команды."
                                        : "In ChatGPT on the Mac: Settings → MCP servers → Add server → STDIO. Paste the path as the command.") {
                    copyButton("path", ru ? "Скопировать путь" : "Copy the path", AIConnect.program.path)
                }
                SettingsRow(symbol: nil, title: "Claude Code",
                            caption: ru ? "Вставьте команду в Терминал." : "Paste the command into Terminal.") {
                    copyButton("code", ru ? "Скопировать команду" : "Copy the command", AIConnect.codeCommand(AIConnect.program.path))
                }
                if let problem { SettingsSmallText(problem).foregroundStyle(.orange) }
                if !AIConnect.isSettled {
                    SettingsSmallText(ru ? "Сначала перенесите Sfera Guro в «Программы»." : "Move Sfera Guro to Applications first.").foregroundStyle(.orange)
                }
            }
            .disabled(!isOn || !AIConnect.isSettled)
        }
    }

    private func copyButton(_ id: String, _ title: String, _ text: String) -> some View {
        Button(copied == id ? (ru ? "Скопировано" : "Copied") : title) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = id
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copied == id { copied = nil } }
        }
    }

    private func connectClaude() {
        busy = true
        problem = nil
        AIConnect.connectClaude(ru: ru) { trouble in
            busy = false
            problem = trouble
        }
    }
}
