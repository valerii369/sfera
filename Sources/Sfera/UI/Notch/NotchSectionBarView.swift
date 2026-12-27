// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// The bar's place and whether it takes clicks. A bar on its way out never does.
final class NotchSectionBarMotion: ObservableObject {
    @Published private(set) var frame = CGRect.zero
    @Published private(set) var progress: CGFloat = 0
    @Published private(set) var interactive = false
    private(set) var hoverRect = CGRect.null
    private var visible = false
    private var turn = 0

    func place(_ frame: CGRect, body: CGRect, animated: Bool) {
        hoverRect = NotchSectionBar.hoverRect(frame, body: body)
        guard self.frame != frame else { return }
        withAnimation(animated && visible ? .spring(duration: 0.36, bounce: 0.12) : nil) { self.frame = frame }
    }

    func setVisible(_ visible: Bool, animated: Bool, delay: TimeInterval = 0) {
        guard self.visible != visible else { return }
        self.visible = visible
        turn += 1
        let now = turn
        interactive = false
        let animation: Animation? = !animated ? nil
            : visible ? .spring(duration: 0.4, bounce: 0.16).delay(delay) : .easeIn(duration: Self.withdrawal)
        withAnimation(animation, completionCriteria: .logicallyComplete) {
            progress = visible ? 1 : 0
        } completion: { [weak self] in
            guard let self, self.turn == now else { return }
            self.interactive = visible
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        interactive && CGPath(roundedRect: frame, cornerWidth: min(frame.height, frame.width) / 2,
                              cornerHeight: min(frame.height, frame.width) / 2, transform: nil).contains(point)
    }

    static let withdrawal = 0.16
}

struct NotchSectionBarView: View {
    @ObservedObject var service: NotchService
    @ObservedObject var motion: NotchSectionBarMotion
    @AppStorage(DefaultsKey.notchLiquidGlassEnabled) private var glass = false
    @AppStorage(DefaultsKey.notchBarShowsName) private var showsName = true
    @AppStorage(DefaultsKey.notchBarItems) private var items = ""
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            NotchSectionBarStrip(actions: NotchSectionBar.actions(), open: service.barAction,
                                 showsName: showsName, glass: glass && !reduceTransparency) { service.activateQuickAction($0) }
                .frame(width: motion.frame.width, height: motion.frame.height)
                .scaleEffect(reduceMotion ? 1 : 0.9 + 0.1 * motion.progress, anchor: .top)
                .opacity(Double(min(1, max(0, motion.progress))))
                .offset(x: motion.frame.minX, y: motion.frame.minY - (reduceMotion ? 0 : (1 - motion.progress) * 20))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
        .environment(\.notchPresentation, true)
        .allowsHitTesting(motion.interactive)
        .accessibilityHidden(!motion.interactive)
    }
}

/// The capsule itself, also drawn in Settings.
struct NotchSectionBarStrip: View {
    let actions: [NotchQuickAction]
    var open: NotchQuickAction?
    var showsName = true
    var glass = false
    var press: (NotchQuickAction) -> Void
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var awake = KeepAwakeManager.shared
    @ObservedObject private var microphone = MicMuteService.shared
    @ObservedObject private var recorder = ScreenRecorderService.shared
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var mark
    @State private var hovered: NotchQuickAction?

    var body: some View {
        HStack(spacing: 0) { ForEach(actions) { button($0) } }
            .padding(.horizontal, NotchSectionBar.inset)
            .frame(height: NotchSectionBar.height)
            .background { surface }
            .animation(reduceMotion ? nil : .spring(duration: 0.36, bounce: 0.12), value: open)
            .animation(.easeOut(duration: 0.14), value: hovered)
    }

    private func button(_ action: NotchQuickAction) -> some View {
        let isOpen = action == open
        let name = action.title(l10n)
        let named = isOpen && showsName
        return Button { press(action) } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol(action)).font(.system(size: 14, weight: .medium)).frame(width: 20)
                if named {
                    Text(name).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(.white.opacity(isOpen || isOn(action) ? 1 : hovered == action ? 0.92 : 0.6))
            .frame(width: NotchSectionBar.cell + (named ? NotchSectionBar.labelWidth(name) : 0), height: NotchSectionBar.height - 10)
            .background {
                if isOpen {
                    Capsule(style: .circular).fill(.white.opacity(0.16))
                        .overlay { Capsule(style: .circular).strokeBorder(.white.opacity(contrast == .increased ? 0.7 : 0.12), lineWidth: 0.75) }
                        .matchedGeometryEffect(id: "open", in: mark)
                } else if hovered == action {
                    Capsule(style: .circular).fill(.white.opacity(0.07))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in if over { hovered = action } else if hovered == action { hovered = nil } }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .accessibilityIdentifier("notch.bar.\(action.id)")
    }

    /// A switch in the bar shows what it is set to.
    private func isOn(_ action: NotchQuickAction) -> Bool {
        switch action {
        case .control(.keepAwake): return awake.isActive
        case .control(.microphone): return microphone.isMuted
        case .control(.recording): return recorder.isRecording
        default: return false
        }
    }

    private func symbol(_ action: NotchQuickAction) -> String {
        switch action {
        case .control(.keepAwake) where awake.isActive: return "cup.and.saucer.fill"
        case .control(.microphone) where microphone.isMuted: return "mic.slash.fill"
        case .control(.recording) where recorder.isRecording: return "stop.circle.fill"
        default: return action.symbol
        }
    }

    @ViewBuilder private var surface: some View {
        let shade = Color(red: 18 / 255, green: 16 / 255, blue: 20 / 255)
        ZStack {
#if compiler(>=6.2)
            if glass, #available(macOS 26, *) {
                Capsule(style: .circular).fill(Color.clear).glassEffect(.regular, in: Capsule(style: .circular))
                Capsule(style: .circular).fill(shade.opacity(0.68))
            } else {
                Capsule(style: .circular).fill(.black)
            }
#else
            Capsule(style: .circular).fill(.black)
#endif
            Capsule(style: .circular).strokeBorder(.white.opacity(contrast == .increased ? 0.6 : 0.13), lineWidth: 0.75)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.28), radius: 9, y: 4)
    }
}

/// The island's own two buttons, at the top of every page: keep it open, and settings.
struct NotchIslandMarks: View {
    @ObservedObject private var service = NotchService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notch(l10n.language)
        HStack(spacing: 2) {
            NotchIconButton(symbol: service.pinned ? "pin.fill" : "pin", title: service.pinned ? text.unpin : text.pin,
                            selected: service.pinned) { service.pinned.toggle() }
            NotchIconButton(symbol: "gearshape", title: l10n.s.menuSettings, action: service.openSettings)
        }
    }
}

extension NotchQuickAction {
    var symbol: String {
        switch self {
        case .explore: return "square.grid.2x2"
        case .settings: return "gearshape"
        case .pin: return "pin"
        case .module(let module): return module.symbol
        case .control(let item): return item.symbol
        }
    }

    func title(_ l10n: L10n) -> String {
        switch self {
        case .explore: return FeatureStrings.notch(l10n.language).sectionsTitle
        case .settings: return l10n.s.menuSettings
        case .pin: return FeatureStrings.notch(l10n.language).pin
        case .module(let module): return module.title(l10n.language)
        case .control(let item): return item.title(l10n)
        }
    }
}
