// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Shared look & feel: brand colors, card styling and the brand mark.
enum Theme {
    /// Near-black background behind the brand mark. Neutral greys into black, no
    /// colour cast, with just a hint of depth so the badge does not read as flat.
    static let spaceGradient = LinearGradient(
        colors: [Color(white: 0.10),
                 Color(white: 0.04),
                 Color.black],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

enum PanelMetricColor {
    static func green(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.00, green: 0.44, blue: 0.18) : .green
    }

    static func cyan(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.00, green: 0.43, blue: 0.54) : .cyan
    }

    static func mint(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.00, green: 0.44, blue: 0.40) : .mint
    }

    static func yellow(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.56, green: 0.36, blue: 0.00) : .yellow
    }

    static func red(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.68, green: 0.08, blue: 0.10) : .red
    }

    static func orange(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.68, green: 0.30, blue: 0.00) : .orange
    }

    static func pink(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(red: 0.68, green: 0.06, blue: 0.34) : .pink
    }
}

private struct NotchPresentationKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var notchPresentation: Bool {
        get { self[NotchPresentationKey.self] }
        set { self[NotchPresentationKey.self] = newValue }
    }
}

enum PanelSurface {
    /// Whether the menu popover hosts the panel across its whole balloon, so the
    /// panel's own surface can reach the arrow (#1030). Only macOS 26 lays the
    /// content out that way. On macOS 15, `hasFullSizeContent` publishes the
    /// full-size safe area but leaves the view at its content size in the frame's
    /// lower-left corner: the popover grows by that safe area, the panel sits off
    /// center, and a band of system material shows along the top and right edges.
    static var popoverHostsFullSizeContent: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    /// Rounding of the panel's section cards; rounder than stock (10), closer
    /// to the OpenMontage glass cards.
    static let cardRadius: CGFloat = 16

    /// Width of the menu bar panel's content; 12 pt of padding on each side.
    static let contentWidth: CGFloat = 356

    /// Corner radius of the whole panel in its own window.
    static let panelRadius: CGFloat = 30

    /// Whether the panel lives in its own borderless window (GlassPopover)
    /// rather than an NSPopover. macOS 26's popover balloon is system glass
    /// drawn outside the app, so only an own window lets the panel round its
    /// corners and show its own glass. It needs Liquid Glass, hence macOS 26.
    static var usesOwnWindow: Bool {
#if compiler(>=6.2)
        if #available(macOS 26.0, *) { return true }
#endif
        return false
    }

    static func baseFill(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color.white.opacity(0.68) : Color.black.opacity(0.42)
    }

    static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color.white.opacity(0.38) : Color.white.opacity(0.075)
    }

    /// Raised contrast is asked for by someone who cannot see a hairline at a
    /// tenth of an opacity, so the outlines that separate one card from the
    /// next are the ones that answer. A panel is rebuilt every time it opens,
    /// which is when a change to this setting shows.
    static func border(for scheme: ColorScheme) -> Color {
        let raised = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return scheme == .light
            ? Color.black.opacity(raised ? 0.24 : 0.09)
            : Color.white.opacity(raised ? 0.28 : 0.11)
    }

    /// A control that sits ON a glass surface rather than in it: the system's
    /// own round toggles read as physical because they are lighter than what
    /// is behind them and carry their own shadow.
    static func raisedFill(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color.white.opacity(0.88) : Color.white.opacity(0.14)
    }

    static func raisedBorder(for scheme: ColorScheme) -> Color {
        let raised = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return scheme == .light
            ? Color.black.opacity(raised ? 0.22 : 0.07)
            : Color.white.opacity(raised ? 0.32 : 0.16)
    }

    static func raisedShadow(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color.black.opacity(0.14) : Color.black.opacity(0.38)
    }

    /// The lit edge of a glass surface: bright where the light comes from,
    /// gone by the bottom. Without it a translucent panel reads as paper.
    static func rimHighlight(for scheme: ColorScheme) -> LinearGradient {
        LinearGradient(colors: [Color.white.opacity(scheme == .light ? 0.95 : 0.30),
                                Color.white.opacity(scheme == .light ? 0.12 : 0.04)],
                       startPoint: .top,
                       endPoint: .bottom)
    }
}

func sectionTitle(_ text: String) -> some View {
    PanelSectionTitle(text: text)
}

/// Small capitals in the menu bar panel; on the island a plain title, the
/// size the island's other pages use.
private struct PanelSectionTitle: View {
    let text: String
    @Environment(\.notchPresentation) private var notchPresentation

    var body: some View {
        if notchPresentation {
            Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
        } else {
            Text(text.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.5)
                .foregroundStyle(.secondary)
        }
    }
}

extension View {
    /// The rounded card background used by every panel section. A card
    /// holding a list of rows is not padded: each row brings its own insets,
    /// so hover highlights and separators can reach the card's edges.
    func panelCard(interactive: Bool = true, padded: Bool = true) -> some View {
        modifier(PanelCardModifier(interactive: interactive, padded: padded))
    }

    /// A restrained glass base for the menu panel: still translucent, but with a
    /// stable tint so text and controls do not depend too much on the wallpaper.
    /// It reaches the popover's arrow; see PanelGlassSurface.
    func panelGlassSurface() -> some View {
        background(PanelGlassSurface())
    }
}

private struct PanelCardModifier: ViewModifier {
    var interactive: Bool
    var padded = true
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.notchPresentation) private var notchPresentation

    func body(content: Content) -> some View {
        if notchPresentation {
            content.padding(padded ? 12 : 0).modifier(NotchControlSurface(cornerRadius: 18, interactive: interactive))
        } else if PanelSurface.usesOwnWindow, colorScheme == .dark {
            content
                .padding(padded ? 10 : 0)
                .background(GlassCardSurface(cornerRadius: PanelSurface.cardRadius))
        } else {
        content
            .padding(padded ? 10 : 0)
            .background(
                RoundedRectangle(cornerRadius: PanelSurface.cardRadius, style: .continuous)
                    .fill(PanelSurface.cardFill(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelSurface.cardRadius, style: .continuous)
                    .strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.7)
            )
        }
    }
}

/// A section card on the panel's matte glass, drawn in the same manner as the
/// glass buttons (OMGlassButtonStyle): a light see-through body, lighter at the
/// top, a bright rim at the top and bottom, dark sides and a soft shadow. Not
/// system glass: the panel under it already is, and glass can't see glass.
struct GlassCardSurface: View {
    var cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            // body: a little lighter at the top, like the glass's thickness
            .fill(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.045)],
                                 startPoint: .top, endPoint: .bottom))
            // rim: bright along the top, quieter along the bottom, gone on the sides
            .overlay(shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(0.42), location: 0),
                .init(color: .white.opacity(0.06), location: 0.12),
                .init(color: .white.opacity(0.04), location: 0.88),
                .init(color: .white.opacity(0.18), location: 1),
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            // dark sides
            .overlay(shape.strokeBorder(LinearGradient(stops: [
                .init(color: .black.opacity(0.24), location: 0),
                .init(color: .black.opacity(0), location: 0.05),
                .init(color: .black.opacity(0), location: 0.95),
                .init(color: .black.opacity(0.24), location: 1),
            ], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
            .shadow(color: .black.opacity(0.14), radius: 7, y: 5)
    }
}

private struct PanelGlassSurface: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.notchPresentation) private var notchPresentation
    @Environment(\.notchGlassSurface) private var notchGlassSurface
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(DefaultsKey.liquidGlassEnabled) private var liquidGlassEnabled = false

    var body: some View {
        // AppKit hands the hosted panel a safe area for the popover's border and
        // arrow, so a surface that stopped at the panel would leave the tip in the
        // plain system material. The panel content keeps that inset and never sits
        // under the arrow; only this background bleeds into it. The popover clips
        // it to its own balloon, so the surface is a plain rectangle: rounding would
        // expose the system material at the corners, while stroking would duplicate
        // the outline AppKit already draws. Where the popover still insets its
        // content, the panel is a card inside the balloon instead; see
        // PanelSurface.popoverHostsFullSizeContent.
        if notchPresentation {
            Rectangle().fill(notchGlassSurface ? Color.clear : .black)
        } else if PanelSurface.usesOwnWindow {
            ownWindowSurface
        } else if PanelSurface.popoverHostsFullSizeContent {
            surface.ignoresSafeArea()
        } else {
            insetSurface
        }
    }

    @ViewBuilder
    private var surface: some View {
#if compiler(>=6.2)
        if #available(macOS 26.0, *), liquidGlassEnabled, !reduceTransparency {
            Rectangle()
                .fill(Color.clear)
                .glassEffect(.regular, in: Rectangle())
                .overlay(
                    Rectangle()
                        .fill(PanelSurface.baseFill(for: colorScheme).opacity(colorScheme == .light ? 0.35 : 0.45))
                )
        } else {
            standardSurface
        }
#else
        standardSurface
#endif
    }

    /// The whole background of the panel's own window (GlassPopover): rounded,
    /// and the only glass there is. Dark mode is OpenMontage's matte glass (M1),
    /// which is drawn for white text; light mode is plain Liquid Glass under the
    /// usual light tint; reduced transparency is opaque.
    @ViewBuilder
    private var ownWindowSurface: some View {
        let shape = RoundedRectangle(cornerRadius: PanelSurface.panelRadius, style: .continuous)
#if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            if colorScheme == .dark {
                OMGlassSurface(recipe: .matte, shape: shape, rimScale: 0.4, sideScale: 0.5)
            } else {
                shape.fill(Color.clear)
                    .glassEffect(.regular, in: shape)
                    .overlay(shape.fill(PanelSurface.baseFill(for: colorScheme).opacity(0.35)))
                    .overlay(shape.strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.8))
            }
        } else {
            shape.fill(Color(nsColor: .windowBackgroundColor))
                .overlay(shape.strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.8))
        }
#else
        shape.fill(Color(nsColor: .windowBackgroundColor))
#endif
    }

    @ViewBuilder
    private var standardSurface: some View {
        Rectangle()
            .fill(.regularMaterial)
            .overlay(Rectangle().fill(PanelSurface.baseFill(for: colorScheme)))
    }

    /// The panel as a card inside a popover that insets its content (before
    /// macOS 26): the balloon's rounding never reaches it there, so it carries
    /// its own rounding and rim. Liquid Glass needs macOS 26, so this is always
    /// the standard material.
    private var insetSurface: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return shape
            .fill(.regularMaterial)
            .overlay(shape.fill(PanelSurface.baseFill(for: colorScheme)))
            .overlay(shape.strokeBorder(PanelSurface.border(for: colorScheme), lineWidth: 0.8))
    }
}

func appDelegate() -> AppDelegate? {
    NSApp.delegate as? AppDelegate
}

/// The official mark (Resources/Brand/logo.png, trimmed at build time),
/// tintable for light or dark surfaces.
struct BrandMark: View {
    var width: CGFloat
    var tint: Color = .white

    private static let mark: NSImage? = {
        guard let url = Bundle.main.url(forResource: "BrandMark", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }()

    var body: some View {
        if let mark = Self.mark {
            Image(nsImage: mark)
                .renderingMode(.template)
                .interpolation(.high)
                .antialiased(true)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(tint)
                .frame(width: width)
        } else {
            Image(systemName: "circle.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(tint)
                .frame(width: width * 0.5)
        }
    }
}

/// Squircle badge with the mark on the space gradient — the app's face in the
/// About tab and onboarding.
struct BrandBadge: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(Theme.spaceGradient)
            BrandMark(width: size * 0.8)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - The panel's one switch

/// Every on/off switch in the menu bar panel. In the glass panel it is the
/// GuroStudio switch (GuroStudioControls.swift): one size everywhere, 38 × 18,
/// whatever control size the row asked for, so no switch is bigger or smaller
/// than the next. Elsewhere it is the stock switch.
struct PanelSwitchStyle: ToggleStyle {
    /// The "on" colour: GuroStudio blue, or `.gray` for the quieter grey.
    var onColor: Color = GSTheme.accent

    /// The grey "on" colour (system grey), the panel's stock switch colour.
    static let gray = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)

    func makeBody(configuration: Configuration) -> some View {
        if #available(macOS 15.0, *), PanelSurface.usesOwnWindow {
            PanelGlassSwitch(configuration: configuration, onColor: onColor)
        } else {
            Toggle(configuration).toggleStyle(.switch)
        }
    }
}

@available(macOS 15.0, *)
private struct PanelGlassSwitch: View {
    let configuration: ToggleStyleConfiguration
    var onColor: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.labelsVisibility) private var labelsVisibility

    var body: some View {
        HStack(spacing: 8) {
            if labelsVisibility != .hidden {
                configuration.label.settingsTitle()
                Spacer(minLength: 8)
            }
            Button {
                configuration.isOn.toggle()
            } label: {
                // Off: a see-through light track, so it shows on the lighter top
                // of a card and on its darker bottom alike (the solid GuroStudio
                // grey all but vanished down there). A third of the GuroStudio
                // inner shadow: on the glass the full one read as a dark hole.
                GSSwitch(isOn: configuration.isOn, theme: GSTheme.current(scheme),
                         onColor: onColor,
                         offColor: scheme == .dark ? .white.opacity(0.2) : nil,
                         fieldShadow: GSTheme.current(scheme).fieldShadow * 0.3)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1 : 0.45)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "1" : "0")
    }
}

extension Color {
    /// Icons and selections in Settings: the system accent, as in the menu
    /// panel. (Blue was tried while the window's glass was light, where a
    /// graphite accent vanished; on the dark glass the gray reads well.)
    static var settingsAccent: Color { .accentColor }

    /// The label of a selected choice. On the glass, blue text on blue glass
    /// was hard to read, so the label stays white and the blue frame marks it.
    static var settingsSelectedLabel: Color {
        PanelSurface.usesOwnWindow ? .primary : .accentColor
    }
}

/// The pause between two blocks of a panel card: room instead of a line.
struct PanelGap: View {
    var body: some View {
        Color.clear.frame(height: 1).padding(.vertical, -2).accessibilityHidden(true)
    }
}
