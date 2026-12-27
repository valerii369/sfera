// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit

/// What AppDelegate needs from the menu bar panel's container. NSPopover
/// provides it as is; GlassPopover provides the same with a window of its own.
protocol MenuPanelPopover: AnyObject {
    var behavior: NSPopover.Behavior { get set }
    var animates: Bool { get set }
    var hasFullSizeContent: Bool { get set }
    var delegate: (any NSPopoverDelegate)? { get set }
    var contentViewController: NSViewController? { get set }
    var appearance: NSAppearance? { get set }
    var isShown: Bool { get }
    func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge)
    func close()
}

extension NSPopover: MenuPanelPopover {}

/// The menu bar panel in a borderless window instead of an NSPopover. On
/// macOS 26 the popover's balloon is system glass drawn outside the app's
/// views, so the panel could neither round its own corners nor show its own
/// glass through it. This window draws nothing itself: the panel's SwiftUI
/// surface (PanelGlassSurface) is the whole background.
///
/// It keeps the popover's contract: it hangs centered under the positioning
/// rect, keeps its top edge while the content resizes, and sends the same
/// will-show / will-close / did-close delegate calls. Dismissal (outside
/// clicks, Esc) stays with AppDelegate, which already handles it for the
/// application-defined popover.
final class GlassPopover: NSObject, MenuPanelPopover {
    /// The gap between the menu bar and the panel's top edge, where the
    /// popover's arrow used to be.
    static let menuBarGap: CGFloat = 6

    var behavior: NSPopover.Behavior = .applicationDefined
    var animates = true
    var hasFullSizeContent = true
    weak var delegate: (any NSPopoverDelegate)?
    private(set) var isShown = false

    var appearance: NSAppearance? {
        didSet { window?.appearance = appearance }
    }

    var contentViewController: NSViewController? {
        didSet {
            sizeObservation = nil
            guard let contentViewController else { return }
            window?.contentViewController = contentViewController
            sizeObservation = contentViewController.observe(\.preferredContentSize, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.fitContent() }
            }
        }
    }

    private var window: GlassPopoverWindow?
    private var sizeObservation: NSKeyValueObservation?

    func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
        guard let controller = contentViewController,
              let sourceWindow = positioningView.window else { return }
        let anchor = sourceWindow.convertToScreen(positioningView.convert(positioningRect, to: nil))
        let window = makeWindowIfNeeded(for: controller)
        let wasShown = isShown
        if !wasShown {
            delegate?.popoverWillShow?(Notification(name: NSPopover.willShowNotification, object: self))
        }

        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? sourceWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? anchor
        window.setFrame(StatusItemAnchorSupport.pinnedPanelFrame(size: contentSize(of: controller),
                                                                 anchorMidX: anchor.midX,
                                                                 anchorTop: min(anchor.minY, visible.maxY) - Self.menuBarGap,
                                                                 visibleFrame: visible),
                        display: true)

        guard !wasShown else { return }
        isShown = true
        window.alphaValue = animates ? 0 : 1
        window.orderFrontRegardless()
        window.invalidateShadow()
        if animates {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                window.animator().alphaValue = 1
            }
        }
        delegate?.popoverDidShow?(Notification(name: NSPopover.didShowNotification, object: self))
    }

    func close() {
        guard isShown else { return }
        delegate?.popoverWillClose?(Notification(name: NSPopover.willCloseNotification, object: self))
        isShown = false
        window?.orderOut(nil)
        delegate?.popoverDidClose?(Notification(name: NSPopover.didCloseNotification, object: self))
    }

    private func makeWindowIfNeeded(for controller: NSViewController) -> GlassPopoverWindow {
        if let window {
            if window.contentViewController !== controller { window.contentViewController = controller }
            return window
        }
        let window = GlassPopoverWindow(contentRect: CGRect(origin: .zero, size: contentSize(of: controller)),
                                        styleMask: [.borderless],
                                        backing: .buffered,
                                        defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .popUpMenu
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.appearance = appearance
        window.contentViewController = controller
        self.window = window
        return window
    }

    private func contentSize(of controller: NSViewController) -> CGSize {
        let preferred = controller.preferredContentSize
        if preferred.width > 0, preferred.height > 0 { return preferred }
        return controller.view.fittingSize
    }

    /// Follows the panel's own size, keeping the top edge and the horizontal
    /// center where they are, like the popover did.
    private func fitContent() {
        guard isShown, let window, let controller = contentViewController else { return }
        let size = contentSize(of: controller)
        let frame = window.frame
        guard abs(frame.width - size.width) > 0.5 || abs(frame.height - size.height) > 0.5 else { return }
        let visible = window.screen?.visibleFrame ?? frame
        window.setFrame(StatusItemAnchorSupport.pinnedPanelFrame(size: size,
                                                                 anchorMidX: frame.midX,
                                                                 anchorTop: frame.maxY,
                                                                 visibleFrame: visible),
                        display: true)
        window.invalidateShadow()
    }
}

/// Borderless, so it has to opt in to taking keyboard focus: the panel has
/// text fields (Homebrew search, snippets) and AppDelegate makes it key.
final class GlassPopoverWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
