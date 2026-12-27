// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The island's «Джарвис» page: what Jarvis asked, its last answers in full,
/// and a field to hand it a link or a text, or the picture on the clipboard.
struct NotchJarvisView: View {
    let size: CGSize
    @ObservedObject private var jarvis = JarvisIsland.shared
    @ObservedObject private var l10n = L10n.shared
    /// In Settings the page is a picture of itself: it never takes the keyboard.
    @Environment(\.notchSettingsPreview) private var preview
    @State private var failed = false
    @State private var sentFlash = false
    @State private var noImage = false
    @FocusState private var focused: Bool

    private var ru: Bool { l10n.language == .ru }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            answers
            inputRow
        }
        .padding(.horizontal, 4)
        // The answers start closer under the row than a page's usual gap.
        .padding(.top, -6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The question rides in the island's top row, the highest place it has.
        .notchBand(leading: {
            if let question = jarvis.question { questionLabel(question) } else { nameLabel }
        }, edge: {
            if jarvis.question != nil { dismissButton }
        })
        .onAppear { if !preview { DispatchQueue.main.async { focused = true } } }
        .onChange(of: jarvis.question) { _, question in if question != nil, !preview { focused = true } }
    }

    // MARK: Question

    private func questionLabel(_ question: JarvisQuestion) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "questionmark.bubble.fill")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(.orange)
            Text(question.prompt)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(height: 28)
        .help(question.prompt)
    }

    /// With no question the row names the page, so its top is never an empty band.
    private var nameLabel: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.14), in: Circle())
            Text(ru ? "Диалог с Джарвисом" : "Conversation with Jarvis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(height: 28)
    }

    private var dismissButton: some View {
        Button { jarvis.dismissQuestion() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.08), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(ru ? "Убрать вопрос" : "Dismiss the question")
    }

    // MARK: Answers

    @ViewBuilder private var answers: some View {
        if jarvis.messages.isEmpty {
            Text(ru ? "Здесь будут ответы Джарвиса." : "Jarvis's answers show here.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.45))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(jarvis.messages) { message in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(message.title ?? JarvisIsland.name)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.5))
                                Text(message.date, format: .dateTime.hour().minute())
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.35))
                            }
                            Text(message.text)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.92))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity)
        }
    }

    // MARK: Input

    private var inputRow: some View {
        // One line is a capsule; a longer text grows the field down to five
        // lines and keeps the same round corners.
        HStack(alignment: .bottom, spacing: 8) {
            TextField(placeholder, text: $jarvis.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .disabled(preview)
                .font(.system(size: 12.5))
                .focused($focused)
                .onSubmit(send)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: Self.fieldHeight)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: Self.fieldHeight / 2, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Self.fieldHeight / 2, style: .continuous)
                        .strokeBorder(.white.opacity(focused ? 0.3 : 0.08), lineWidth: 1)
                }
            Button(action: sendImage) {
                Image(systemName: noImage ? "photo.badge.exclamationmark" : "photo.on.rectangle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(noImage ? 0.5 : 0.85))
                    .frame(width: Self.fieldHeight, height: Self.fieldHeight)
                    .background(.white.opacity(0.08), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(preview)
            .help(noImage ? (ru ? "В буфере нет картинки" : "No picture on the clipboard")
                          : (ru ? "Отдать Джарвису картинку из буфера" : "Give Jarvis the picture on the clipboard"))
            Button(action: send) {
                Image(systemName: sentFlash ? "checkmark" : "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: Self.fieldHeight, height: Self.fieldHeight)
                    .background(Color.orange.opacity(jarvis.draft.isEmpty && !sentFlash ? 0.45 : 1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(preview || jarvis.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help(failed ? (ru ? "Не удалось передать" : "Could not hand it over") : (ru ? "Отдать Джарвису" : "Give to Jarvis"))
        }
    }

    private static let fieldHeight: CGFloat = 34

    private var placeholder: String {
        if failed { return ru ? "Не удалось передать — ещё раз" : "Could not hand it over — again" }
        if let kind = jarvis.question?.kind, kind == "link" { return ru ? "Вставьте ссылку" : "Paste a link" }
        return ru ? "Ссылка или текст для Джарвиса" : "A link or a text for Jarvis"
    }

    private func send() {
        guard !preview, !jarvis.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let ok = jarvis.send(text: jarvis.draft)
        failed = !ok
        if ok { jarvis.draft = ""; flash() }
    }

    private func flash() {
        sentFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { sentFlash = false }
    }

    private func sendImage() {
        guard !preview else { return }
        let ok = jarvis.sendClipboardImage()
        noImage = !ok
        if ok { flash() }
        if !ok { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { noImage = false } }
    }
}
