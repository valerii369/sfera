// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import AppKit

/// Real icons and display names for slices that point at the disk, cached so
/// the wheel never touches the file system while the pointer is tracked (a
/// dead network mount would otherwise stall every highlight change).
/// Configurations are tiny (a wheel holds 12 items), so entries accumulate.
enum RadialMenuIconStore {
    private static var icons: [String: NSImage] = [:]
    private static var names: [String: String] = [:]
    private static var customIcons: [UUID: NSImage] = [:]

    static func fileIcon(for payload: String) -> NSImage {
        if let cached = icons[payload] { return cached }
        let path = (payload as NSString).expandingTildeInPath
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 34, height: 34)
        icons[payload] = icon
        return icon
    }

    static func customIcon(for item: RadialMenuItem) -> NSImage? {
        guard let data = item.customIconData else { return nil }
        if let cached = customIcons[item.id] { return cached }
        guard let image = NSImage(data: data) else { return nil }
        image.size = NSSize(width: 34, height: 34)
        customIcons[item.id] = image
        return image
    }

    static func fileName(for payload: String) -> String {
        if let cached = names[payload] { return cached }
        let path = (payload as NSString).expandingTildeInPath
        let name = FileManager.default.displayName(atPath: path)
        names[payload] = name
        return name
    }

    static func invalidate(_ payload: String) {
        icons.removeValue(forKey: payload)
        names.removeValue(forKey: payload)
    }

    static func invalidate(item: RadialMenuItem) {
        icons.removeValue(forKey: item.payload)
        names.removeValue(forKey: item.payload)
        customIcons.removeValue(forKey: item.id)
    }
}

/// Name resolution shared by the wheel and the Settings editor: a custom name
/// wins, everything else derives from the target in the user's language.
extension RadialMenuItem {
    func displayName(_ text: RadialMenuFeatureStrings,
                     nowPlayingState: RadialNowPlayingState? = nil) -> String {
        if !name.isEmpty { return name }
        switch kind {
        case .app, .file:
            return RadialMenuIconStore.fileName(for: payload)
        case .url:
            let normalized = RadialMenuSupport.normalizedURL(payload) ?? payload
            return URL(string: normalized)?.host ?? payload
        case .shortcut:
            return GlobalShortcut(storageValue: payload)?.displayString ?? text.kindShortcut
        case .tool:
            guard let tool else { return text.kindTool }
            return tool.feature.hubTitle(L10n.shared.s, hub: FeatureStrings.hub(L10n.shared.language))
        case .windowLayout:
            guard let windowLayoutAction else {
                return FeatureStrings.windowLayout(L10n.shared.language).title
            }
            return windowLayoutAction.title(FeatureStrings.windowLayout(L10n.shared.language))
        case .media:
            switch mediaKey {
            case .playPause: return text.mediaPlayPause
            case .previousTrack: return text.mediaPrevious
            case .nextTrack: return text.mediaNext
            case .nowPlaying:
                switch nowPlayingState {
                case let .some(.playing(snapshot)): return snapshot.radialLabel ?? text.mediaNowPlaying
                case .some(.nothingPlaying): return text.mediaNothingPlaying
                case .some(.loading), .none: return text.mediaNowPlaying
                }
            case nil: return text.kindMedia
            }
        case .submenu:
            return text.kindSubmenu
        }
    }

    var usesFileIcon: Bool {
        (kind == .app || kind == .file) && symbolName.isEmpty
    }
}
