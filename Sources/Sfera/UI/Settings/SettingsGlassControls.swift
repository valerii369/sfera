// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Copyright (C) 2026 Sfera Guro

import SwiftUI

// MARK: - The menu panel's controls, in Settings

/// Settings buttons in the glass build, one height everywhere. An ordinary one
/// is a quiet flat capsule, like the menus and fields beside it; only a page's
/// main action (`prominent`) is glass. Elsewhere the stock bordered buttons stay.
struct SettingsButtonStyle: PrimitiveButtonStyle {
    var prominent = false
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        if PanelSurface.usesOwnWindow, colorScheme == .dark {
            Button(configuration)
                .buttonStyle(SettingsGlassCapsuleStyle(prominent: prominent))
        } else if prominent {
            Button(configuration).buttonStyle(.borderedProminent)
        } else {
            Button(configuration).buttonStyle(.bordered)
        }
    }
}

extension PrimitiveButtonStyle where Self == SettingsButtonStyle {
    static var settings: SettingsButtonStyle { SettingsButtonStyle() }
    static var settingsProminent: SettingsButtonStyle { SettingsButtonStyle(prominent: true) }
}

private struct SettingsGlassCapsuleStyle: ButtonStyle {
    var prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        SettingsGlassCapsule(configuration: configuration, prominent: prominent)
    }
}

private struct SettingsGlassCapsule: View {
    let configuration: ButtonStyleConfiguration
    var prominent: Bool
    @Environment(\.isEnabled) private var isEnabled

    static let height = SettingsMetrics.control

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .frame(minHeight: Self.height)
            .background {
                if prominent {
                    Capsule(style: .circular)
                        .fill((configuration.role == .destructive ? Color.red : .accentColor).opacity(pressed ? 0.75 : 0.9))
                        .overlay(Capsule(style: .circular).strokeBorder(LinearGradient(stops: [
                            .init(color: .white.opacity(0.5), location: 0),
                            .init(color: .white.opacity(0.04), location: 0.4),
                            .init(color: .white.opacity(0.04), location: 0.6),
                            .init(color: .white.opacity(0.16), location: 1),
                        ], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                } else {
                    Capsule(style: .circular).fill(Color.white.opacity(pressed ? 0.15 : 0.08))
                }
            }
            .contentShape(Capsule(style: .circular))
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// A Settings card's background: the panel's glass section card in the glass
/// build (dark appearance), the stock quiet fill elsewhere.
struct SettingsCardBackground: View {
    var cornerRadius: CGFloat = 16
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if PanelSurface.usesOwnWindow, colorScheme == .dark {
            GlassCardSurface(cornerRadius: cornerRadius)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.quaternary.opacity(0.35))
        }
    }
}

// MARK: - Segments

/// A segmented choice in Settings. In the glass build it is the menu panel's
/// section strip: a capsule of capsule segments, the chosen one lit in the
/// panel's blue. Elsewhere it is the stock segmented picker. It reads the
/// options straight from the content, as `Picker` does: each option is a view
/// with a `.tag` of the selection's type.
struct SettingsSegmented<Selection: Hashable, Content: View>: View {
    let title: String
    @Binding var selection: Selection
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init<S: StringProtocol>(_ title: S, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.title = String(title)
        _selection = selection
        self.content = content()
    }

    var body: some View {
        if #available(macOS 15.0, *), PanelSurface.usesOwnWindow, colorScheme == .dark {
            LabeledContent {
                SettingsSegmentStrip(selection: $selection, content: content)
            } label: {
                Text(title)
            }
            .labeledContentStyle(SettingsLabeledStyle())
        } else {
            Picker(title, selection: $selection) { content }
                .pickerStyle(.segmented)
        }
    }
}

@available(macOS 15.0, *)
private struct SettingsSegmentStrip<Selection: Hashable, Content: View>: View {
    @Binding var selection: Selection
    let content: Content
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 2) {
            ForEach(subviews: content) { option in
                let tag = option.containerValues.tag(for: Selection.self)
                let active = tag == selection
                Button {
                    if let tag { selection = tag }
                } label: {
                    option
                        .font(.system(size: 13, weight: active ? .semibold : .medium))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .contentShape(Capsule(style: .circular))
                }
                .buttonStyle(.plain)
                .foregroundStyle(active ? Color.white : Color.secondary)
                // The panel strip's lit tab: the accent at a low opacity.
                .background(Capsule(style: .circular).fill(active ? Color.accentColor.opacity(0.30) : Color.clear))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        // The panel's section strip: a quiet capsule with a thin rim.
        .background(Capsule(style: .circular).fill(PanelSurface.cardFill(for: .dark)))
        .overlay(Capsule(style: .circular).strokeBorder(PanelSurface.border(for: .dark), lineWidth: 0.7))
        .opacity(isEnabled ? 1 : 0.45)
        .fixedSize()
        .animation(.easeInOut(duration: 0.15), value: selection)
    }
}

// MARK: - Info

/// A quiet "i" that shows an explanation on hover, in place of a caption line.
struct SettingsInfoIcon: View {
    let text: String
    @State private var hovering = false

    var body: some View {
        Image(systemName: "info.circle")
            .font(.system(size: 14))
            .foregroundStyle(hovering ? .secondary : .tertiary)
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
            .settingsHoverNote(text, hovering: $hovering)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isButton)
    }
}

/// Our own bubble on hover (and on click): the system tooltip waits for a
/// still pointer and often never shows.
private struct SettingsHoverNote: ViewModifier {
    let text: String?
    var hovering: Binding<Bool>?
    @State private var inside = false
    @State private var showing = false

    func body(content: Content) -> some View {
        if let text, !text.isEmpty {
            content
                .onHover { now in
                    inside = now
                    hovering?.wrappedValue = now
                    if now {
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            if inside { showing = true }
                        }
                    } else {
                        showing = false
                    }
                }
                .popover(isPresented: $showing, arrowEdge: .bottom) {
                    Text(text)
                        .font(.settingsText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 280, alignment: .leading)
                        .padding(12)
                }
        } else {
            content
        }
    }
}

extension View {
    func settingsHoverNote(_ text: String?, hovering: Binding<Bool>? = nil) -> some View {
        modifier(SettingsHoverNote(text: text, hovering: hovering))
    }
}

/// An explanatory paragraph on a Settings page. In the glass build it folds
/// into a quiet "i" whose hover shows the text, so a page reads as titles and
/// controls; elsewhere it is the usual secondary caption.
struct SettingsNote: View {
    let text: String
    var font: Font = .settingsSmall
    @Environment(\.colorScheme) private var colorScheme

    init(_ text: String, font: Font = .settingsSmall) {
        self.text = text
        self.font = font
    }

    var body: some View {
        if PanelSurface.usesOwnWindow, colorScheme == .dark {
            SettingsInfoIcon(text: text).layoutValue(key: SettingsNoteTrait.self, value: true)
        } else {
            Text(text)
                .font(font)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A page's title with its one-line description. In the glass build the
/// description sits behind an "i" beside the title.
struct SettingsPageTitle: View {
    let title: String
    let note: String
    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String, note: String) {
        self.title = title
        self.note = note
    }

    var body: some View {
        if PanelSurface.usesOwnWindow, colorScheme == .dark {
            HStack(spacing: 6) {
                Text(title).font(.title2.bold()).settingsTitle()
                SettingsInfoIcon(text: note)
            }
        } else {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title2.bold())
                Text(note).font(.settingsText).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
