// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Folders and icons.
struct IconStudioSettings: View {
    @ObservedObject private var studio = IconStudio.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var notice: String?

    private var ru: Bool { l10n.language == .ru }
    private var total: Int { studio.places.reduce(0) { $0 + (studio.counts[$1] ?? 0) } }
    private var choices: [IconStudio.Choice] {
        [.classic] + FolderArt.looks.map(IconStudio.Choice.look) + studio.own.map(IconStudio.Choice.own)
    }

    var body: some View {
        SettingsForm(ru ? "Папки и значки" : "Folders and icons",
                     note: ru ? "Меняет только вид: файлы внутри папок остаются прежними, программы работают как раньше."
                              : "Changes the look only: the files in the folders stay as they are and the programs work as before.") {
            folders
            places
            programs
        }
        .onAppear {
            studio.loadPictures()
            studio.count()
            studio.loadPrograms()
        }
    }

    // MARK: Folders

    private var folders: some View {
        SettingsCard(title: ru ? "Вид папок" : "Folder look") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) {
                ForEach(choices) { tile($0) }
                addTile
            }
            HStack(spacing: 10) {
                if studio.working { ProgressView().controlSize(.small) }
                if studio.refused > 0 {
                    Text(ru ? "Не удалось изменить: \(studio.refused)" : "Could not change: \(studio.refused)").foregroundStyle(.orange)
                }
                Spacer()
                Button(ru ? "Вернуть как было" : "Put everything back") { Task { await studio.undo() } }
                    .disabled(!studio.canUndo || studio.working)
                    .help(ru ? "Каждой папке вернётся значок, который был до первой смены" : "Each folder gets the icon it had before the first change")
                Button(ru ? "Применить: \(folderCount(total))" : "Apply to \(total)") { Task { await studio.apply() } }
                    .disabled(studio.chosen == nil || total == 0 || studio.working)
            }
            .buttonStyle(.settings)
        }
    }

    private func tile(_ choice: IconStudio.Choice) -> some View {
        let on = studio.chosen == choice
        let name = title(choice)
        return Button { studio.chosen = choice } label: {
            VStack(spacing: 6) {
                Group {
                    if let picture = studio.pictures[choice.id] {
                        Image(nsImage: picture).resizable().interpolation(.high).scaledToFit()
                    } else { ProgressView().controlSize(.small) }
                }
                .frame(height: 58)
                Text(name).font(.settingsBlock).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(8)
            .background(on ? Color.settingsAccent.opacity(0.14) : Color.secondary.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous)
                    .strokeBorder(on ? Color.settingsAccent.opacity(0.7) : .clear, lineWidth: 1)
            }
            .overlay(alignment: .topTrailing) {
                if studio.applied == choice {
                    Image(systemName: "checkmark.circle.fill").font(.settingsText).foregroundStyle(Color.settingsAccent).padding(7)
                        .help(ru ? "Сейчас стоит" : "In use now")
                        .accessibilityLabel(ru ? "Сейчас стоит" : "In use now")
                }
            }
            .overlay(alignment: .top) {
                if choice == .look(FolderArt.standard) {
                    Text(ru ? "По умолчанию" : "Default").font(.system(size: 9, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Color.settingsAccent, in: Capsule()).offset(y: -7)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            if case .own(let own) = choice {
                Button(ru ? "Убрать этот вид" : "Remove this look", role: .destructive) { studio.removeOwn(own) }
            }
        }
    }

    private var addTile: some View {
        Button { pick([.png, .icns, .tiff, .jpeg]) { studio.addOwn($0) } } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(.secondary).frame(height: 58)
                Text(ru ? "Своя картинка" : "Own picture").font(.settingsBlock).lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity).padding(8)
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.tile, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func title(_ choice: IconStudio.Choice) -> String {
        switch choice {
        case .classic: return ru ? "Стандартная macOS" : "Standard macOS"
        case .look(let look): return look.title(russian: ru)
        case .own(let name): return name
        }
    }

    private var places: some View {
        SettingsCard(title: ru ? "Где менять" : "Where") {
            SettingsNote(ru ? "Меняются папки, которые лежат прямо в этих местах. Папки внутри них остаются как есть."
                            : "The folders right inside these places change. The ones deeper inside stay as they are.")
            ForEach(studio.places, id: \.self) { place in
                SettingsRow(symbol: "folder", title: FileManager.default.displayName(atPath: place.path)) {
                    HStack(spacing: 10) {
                        Text(folderCount(studio.counts[place] ?? 0)).foregroundStyle(.secondary)
                        if studio.places.count > 1 {
                            Button { studio.removePlace(place) } label: { Image(systemName: "xmark") }
                                .buttonStyle(.plain).foregroundStyle(.secondary)
                                .accessibilityLabel(ru ? "Убрать место" : "Remove the place")
                        }
                    }
                }
                .help(place.path)
            }
            SettingsRow(symbol: "sparkles", title: ru ? "Новые папки тоже" : "New folders too",
                        caption: ru ? "Новая папка в этих местах сама получит выбранный вид." : "A new folder in these places gets the look by itself.") {
                Toggle(ru ? "Новые папки тоже" : "New folders too", isOn: $studio.keepsNew).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            Button(ru ? "Добавить место…" : "Add a place…") {
                pick([.folder]) { studio.addPlace($0) }
            }
            .buttonStyle(.settings)
        }
    }

    // MARK: Programs

    private var programs: some View {
        SettingsCard(title: ru ? "Тёмные значки программ" : "Dark program icons") {
            SettingsNote(ru ? "Выключите строку, и вернётся родной значок. После обновления программы Sfera Guro поставит наш значок снова. Finder, Safari, Почту и другие программы macOS менять нельзя."
                            : "Switch a row off for the program’s own icon. After an update Sfera Guro puts yours back. Programs that come with macOS cannot be changed.")
            if studio.programs.isEmpty {
                Text(ru ? "Загрузите папку с картинками, названными как программы: Chrome, Telegram, Zoom." : "Add a folder of pictures named after programs: Chrome, Telegram, Zoom.")
                    .foregroundStyle(.secondary)
            }
            ForEach(studio.programs) { program in
                HStack(spacing: 12) {
                    if let picture = studio.image(for: program) {
                        Image(nsImage: picture).resizable().interpolation(.high).scaledToFit().frame(width: 30, height: 30)
                    }
                    Text(program.name)
                    Spacer()
                    Toggle(program.name, isOn: Binding { program.isOn } set: { studio.setProgram(program, on: $0) })
                        .labelsHidden().toggleStyle(PanelSwitchStyle())
                }
                .contextMenu {
                    Button(ru ? "Убрать из списка" : "Remove from the list", role: .destructive) { studio.removeProgram(program) }
                }
            }
            if studio.needsPermission {
                HStack(spacing: 10) {
                    Text(ru ? "macOS не разрешила менять программы. Включите Sfera Guro в «Управлении приложениями»." : "macOS did not allow it. Turn Sfera Guro on under App Management.")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button(ru ? "Открыть" : "Open") { studio.openPermission() }.buttonStyle(.settings)
                }
            }
            HStack(spacing: 10) {
                Button(ru ? "Загрузить набор…" : "Add a set…") {
                    pick([.folder]) { folder in
                        let fitted = studio.addSet(folder)
                        notice = ru ? "Подошло программам: \(fitted)" : "Fitted \(fitted)"
                    }
                }
                Button(ru ? "Добавить программу…" : "Add a program…") {
                    pick([.application], in: URL(fileURLWithPath: "/Applications")) { app in
                        DispatchQueue.main.async { pick([.png, .icns, .tiff, .jpeg]) { studio.addProgram(app, picture: $0) } }
                    }
                }
                Button(ru ? "Обновить Dock" : "Refresh the Dock") { studio.refreshDock() }
                    .help(ru ? "Dock на секунду исчезнет и покажет новые значки" : "The Dock goes for a second and comes back with the new icons")
                if let notice { Text(notice).foregroundStyle(.secondary) }
            }
            .buttonStyle(.settings)
        }
    }

    private func pick(_ types: [UTType], in folder: URL? = nil, then use: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.canChooseDirectories = types == [.folder]
        panel.canChooseFiles = types != [.folder]
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder
        if panel.runModal() == .OK, let url = panel.url { use(url) }
    }

    private func folderCount(_ n: Int) -> String {
        guard ru else { return n == 1 ? "1 folder" : "\(n) folders" }
        let ten = n % 10, hundred = n % 100
        let word = ten == 1 && hundred != 11 ? "папка" : (2...4).contains(ten) && !(12...14).contains(hundred) ? "папки" : "папок"
        return "\(n) \(word)"
    }
}
