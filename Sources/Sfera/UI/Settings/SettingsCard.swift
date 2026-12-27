// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import AppKit

/// One rounded group of related controls on a redesigned Settings page, with
/// an optional heading. The same card the Dynamic Island page draws, so the
/// pages read as one design.
struct SettingsCard<Content: View>: View {
    let title: String?
    let content: Content

    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        SettingsRows {
            if let title { Text(title).font(.headline).settingsTitle() }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SettingsMetrics.cardPadding)
        .background(SettingsCardBackground(cornerRadius: SettingsMetrics.corner))
    }
}

/// Where a row's text column starts, so follow-up controls can line up with it.
let settingsRowTextInset: CGFloat = 0

/// Icon, title, one line of explanation and the control on the right. A nil
/// symbol shows the app's own menu bar glyph, for rows about that icon.
struct SettingsRow<Accessory: View>: View {
    let symbol: String?
    let title: String
    let badge: String?
    let caption: String?
    let accessory: Accessory

    init(symbol: String?, title: String, badge: String? = nil, caption: String? = nil,
         @ViewBuilder accessory: () -> Accessory) {
        self.symbol = symbol
        self.title = title
        self.badge = badge
        self.caption = caption
        self.accessory = accessory()
    }

    @Environment(\.colorScheme) private var colorScheme

    /// Glass build: the explanation sits behind an "i" beside the title and
    /// shows on hover, so a page reads as titles and controls, not paragraphs.
    private var captionAsInfo: Bool {
        PanelSurface.usesOwnWindow && colorScheme == .dark
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).settingsTitle()
                    if let badge {
                        Text(badge)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule(style: .circular).fill(Color.settingsAccent))
                            .accessibilityHidden(true)
                    }
                    if let caption, captionAsInfo {
                        SettingsInfoIcon(text: caption)
                    }
                }
                if let caption, !captionAsInfo {
                    SettingsNote(caption)
                }
            }
            Spacer(minLength: 12)
            accessory
        }
    }
}

/// A switch for an option that needs another feature. While it cannot be
/// used, its feature uninstalled or something else ruling it out, the option
/// reads greyed and off, since a disabled switch looks like one that is just
/// off, and a readable line under it says why.
struct SettingsFeatureSwitchRow: View {
    let symbol: String
    let title: String
    var caption: String? = nil
    @Binding var isOn: Bool
    let feature: AppFeature
    /// False while something else rules the option out, as the caption says.
    var enabled = true
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var features = FeatureRuntime.shared

    var body: some View {
        let installed = features.isAvailable(feature)
        let usable = installed && enabled
        SettingsRows {
            SettingsRow(symbol: symbol, title: title, caption: usable ? caption : nil) {
                Toggle(title, isOn: usable ? $isOn : .constant(false)).labelsHidden().toggleStyle(PanelSwitchStyle())
            }
            .disabled(!usable)
            .saturation(usable ? 1 : 0)
            .opacity(usable ? 1 : 0.45)
            if !installed {
                HStack(spacing: 10) {
                    SettingsNote(feature.enableReason(l10n))
                    Button(FeatureStrings.notchEditor(l10n.language).openFeatures) { feature.showInFeatures() }
                        .controlSize(.small)
                }
                .padding(.leading, settingsRowTextInset)
            } else if !usable, let caption {
                SettingsNote(caption)
                    .padding(.leading, settingsRowTextInset)
            }
        }
    }
}

/// A row that picks one of a few options: segments beside the title while the
/// row fits on one line, under the title otherwise, and a menu there when the
/// segments don't fit either. A row wider than its column would center the page
/// and cut it on both sides.
struct SettingsChoiceRow<Value: Hashable, Options: View>: View {
    let symbol: String?
    let title: String
    @Binding var selection: Value
    let options: Options

    init(symbol: String?, title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.symbol = symbol
        self.title = title
        _selection = selection
        self.options = options()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            SettingsRow(symbol: symbol, title: title) {
                segments.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                SettingsRow(symbol: symbol, title: title) { EmptyView() }
                ViewThatFits(in: .horizontal) {
                    segments.fixedSize()
                    SettingsMenuPicker(title, selection: $selection) { options }
                }
                .padding(.leading, settingsRowTextInset)
            }
        }
    }

    private var segments: some View {
        SettingsSegmented(title, selection: $selection) { options }.labelsHidden()
    }
}

/// A row whose choice is a menu: beside the title while the row fits on one
/// line, under the title otherwise, lined up with its text, or with its icon
/// when the menu is wider than the text leaves room for. A menu kept beside a
/// title that has to wrap squeezes the title letter by letter, and a row
/// wider than its column would center the page and cut it on both sides.
struct SettingsMenuRow<Value: Hashable, Options: View>: View {
    let symbol: String?
    let title: String
    @Binding var selection: Value
    let options: Options

    init(symbol: String?, title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.symbol = symbol
        self.title = title
        _selection = selection
        self.options = options()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            SettingsRow(symbol: symbol, title: title) { menu }
            VStack(alignment: .leading, spacing: 8) {
                SettingsRow(symbol: symbol, title: title) { EmptyView() }
                // Only the menu's width decides here: a title too long for one
                // line wraps above it either way.
                ViewThatFits(in: .horizontal) {
                    menu.padding(.leading, settingsRowTextInset)
                    menu
                }
            }
        }
    }

    private var menu: some View {
        SettingsMenuPicker(title, selection: $selection) { options }
    }
}

/// A switch pushed to the trailing edge with its label at the leading one,
/// so a shared control that carries its own label lines up with the rows
/// around it on a redesigned page.
struct TrailingSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label.settingsTitle()
            Spacer(minLength: 12)
            Toggle(isOn: configuration.$isOn) { EmptyView() }
                .labelsHidden()
                .toggleStyle(PanelSwitchStyle())
        }
    }
}

/// Glass build: the Settings window's background is the menu panel's matte
/// glass (M1) in dark appearance, so the two read as one design. Light
/// appearance and Reduce Transparency keep the ordinary window background.
struct SettingsGlassBackground: View {
#if compiler(>=6.2)
    /// M1 with an even dark body, so the large window reads as dark as the
    /// menu panel does over the same desktop (plain M1 came out light here).
    @available(macOS 26.0, *)
    static var recipe: OMGlassRecipe {
        var recipe = OMGlassRecipe.matte
        recipe.flatBody = 0.42
        return recipe
    }
#endif
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), colorScheme == .dark, !reduceTransparency {
            // The menu panel's M1 exactly: the Liquid Glass under it is the
            // window's own (SettingsGlassSupport), these are M1's layers, with
            // the edge glow and dark sides twice as deep to show at this size.
            // The title bar is a safe area SwiftUI would leave empty.
            OMGlassSurface(recipe: Self.recipe, shape: Rectangle(), includesBase: false, rimScale: 0.4, edgeScale: 2, sideScale: 0.3)
                .ignoresSafeArea()
        } else {
            Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
        }
#else
        Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
#endif
    }
}

/// The glass behind the Settings window takes no clicks, so the title bar
/// still drags the window and nothing under it loses its mouse.
final class SettingsGlassHostingView: NSHostingView<SettingsGlassBackground> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { true }
}

/// The system blur behind the Settings window; it takes no clicks either.
final class SettingsGlassEffectView: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { true }
}

#if compiler(>=6.2)
/// Liquid Glass itself behind the Settings window, as the panel's M1 uses.
@available(macOS 26.0, *)
final class SettingsLiquidGlassView: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { true }
}
#endif

enum SettingsGlassSupport {
    /// The window's corners in the glass build, a little rounder than the system's.
    static let cornerRadius: CGFloat = 26
    /// The window's glass: Liquid Glass (.regular, as M1) with the M1 layers
    /// as its content; the system blur where Liquid Glass is missing.
    static func base(frame: NSRect, content: NSView) -> NSView {
#if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = SettingsLiquidGlassView(frame: frame)
            glass.style = .regular
            glass.cornerRadius = SettingsGlassSupport.cornerRadius
            content.frame = glass.bounds
            glass.contentView = content
            return glass
        }
#endif
        let blur = SettingsGlassEffectView(frame: frame)
        blur.material = .underWindowBackground
        blur.blendingMode = .behindWindow
        blur.state = .active
        content.frame = blur.bounds
        blur.addSubview(content)
        return blur
    }
}
