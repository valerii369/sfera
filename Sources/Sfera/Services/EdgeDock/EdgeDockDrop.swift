// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import SwiftUI

/// How a recording moves from the side panel into the island, chosen in
/// Settings: not at all, as a drop, or as the edge line itself running
/// along the screen's edge.
enum EdgeDockTransition: String, CaseIterable, Identifiable {
    case off, drop, edge
    var id: String { rawValue }

    func title(_ ru: Bool) -> String {
        switch self {
        case .off: return ru ? "Выкл." : "Off"
        case .drop: return ru ? "Капля" : "Drop"
        case .edge: return ru ? "Полоска" : "Edge line"
        }
    }

    static var current: EdgeDockTransition {
        EdgeDockTransition(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.edgeDockTransition) ?? "") ?? .edge
    }
}

/// Draws the chosen transition in its own window that takes no clicks, and
/// hands the recording to the island as it arrives.
enum EdgeDockDrop {
    private static var window: NSPanel?

    static func run(on screen: NSScreen, fromY: CGFloat, completion: @escaping () -> Void) {
        let style = EdgeDockTransition.current
        guard style != .off else { completion(); return }
        window?.orderOut(nil)
        let frame = screen.frame
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        let island = islandRect(on: screen)
        let start = Date(), startY = frame.maxY - fromY
        let duration: TimeInterval
        switch style {
        case .edge:
            // The line runs along the menu bar's lower edge when a black bar
            // holds the island below it, else along the screen's top.
            let geometry = NotchService.shared.geometry
            let top = geometry.narrowPill ? max(24, frame.maxY - screen.visibleFrame.maxY) : 0
            duration = EdgeLineView.duration
            panel.contentView = NSHostingView(rootView: EdgeLineView(size: frame.size, top: top, startY: startY,
                                                                     island: island, start: start))
        default:
            let geometry = NotchService.shared.geometry
            let top = geometry.narrowPill ? max(24, frame.maxY - screen.visibleFrame.maxY) : 0
            duration = InkDropView.duration
            panel.contentView = NSHostingView(rootView: InkDropView(size: frame.size, top: top, startY: startY,
                                                                    island: island, start: start))
        }
        panel.setFrame(frame, display: false)
        panel.orderFrontRegardless()
        window = panel
        // The island takes the recording as it has flowed in.
        DispatchQueue.main.asyncAfter(deadline: .now() + duration * 0.92) { completion() }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.3) {
            guard window === panel else { return }
            panel.orderOut(nil)
            window = nil
        }
    }

    /// The resting island on this screen, top-left origin.
    private static func islandRect(on screen: NSScreen) -> CGRect {
        let frame = screen.frame
        let geometry = NotchService.shared.geometry
        let size = geometry.restingSize(showsContent: false)
        if geometry.screen == frame, size.width > 0, size.height > 0 {
            let top = geometry.floats ? geometry.floatingDrop : 0
            return CGRect(x: frame.width / 2 - size.width / 2 + geometry.surfaceShift, y: top,
                          width: size.width, height: size.height)
        }
        let menuBar = max(24, frame.maxY - screen.visibleFrame.maxY)
        return CGRect(x: frame.width / 2 - 45, y: menuBar + 6, width: 90, height: 30)
    }
}

private func smoothstep(_ x: Double) -> Double { let x = max(0, min(1, x)); return x * x * (3 - 2 * x) }

// MARK: - Drop

/// A small black drop rolling along the screen's edge, as the edge line
/// does: up the right edge, round the corner, along the top edge; over the
/// island's right half it turns down and flows in, joining it like ink.
private struct InkDropView: View {
    static let duration: TimeInterval = 2.4
    /// The side panel's rim setting, for the drop's light edge.
    static var rim: Double {
        (UserDefaults.standard.object(forKey: DefaultsKey.edgeDockRimStrength) as? Double ?? 100) / 100
    }
    /// The drop's head; its tail tapers behind it.
    static let head: CGFloat = 6.5
    let size: CGSize
    /// The edge it rolls along at the top: the menu bar's lower edge or 0.
    let top: CGFloat
    let startY: CGFloat
    let island: CGRect
    let start: Date

    /// Above the island's right half, where it turns down.
    private var dropX: CGFloat { island.midX + island.width * 0.22 }

    /// The route as points with their distances, for an even pace, and how
    /// far along it the turn down begins.
    private var route: (points: [(CGPoint, CGFloat)], turn: CGFloat) {
        let r = Self.head, x = size.width - r, y = top + r, corner: CGFloat = 30
        var points: [CGPoint] = [CGPoint(x: x, y: startY)]
        func line(to p: CGPoint, steps: Int) {
            let a = points.last!
            for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); points.append(CGPoint(x: a.x + (p.x - a.x) * k, y: a.y + (p.y - a.y) * k)) }
        }
        func quad(to e: CGPoint, control c: CGPoint, steps: Int) {
            let a = points.last!
            for i in 1...steps {
                let k = CGFloat(i) / CGFloat(steps), u = 1 - k
                points.append(CGPoint(x: u * u * a.x + 2 * u * k * c.x + k * k * e.x, y: u * u * a.y + 2 * u * k * c.y + k * k * e.y))
            }
        }
        line(to: CGPoint(x: x, y: y + corner), steps: 60)
        quad(to: CGPoint(x: x - corner, y: y), control: CGPoint(x: x, y: y), steps: 20)
        line(to: CGPoint(x: dropX + 18, y: y), steps: 140)
        let turnIndex = points.count - 1
        quad(to: CGPoint(x: dropX, y: island.midY), control: CGPoint(x: dropX, y: y), steps: 24)
        var out: [(CGPoint, CGFloat)] = [(points[0], 0)]
        for p in points.dropFirst() { out.append((p, out.last!.1 + hypot(p.x - out.last!.0.x, p.y - out.last!.0.y))) }
        return (out, out[turnIndex].1)
    }

    private func point(_ route: [(CGPoint, CGFloat)], at d: CGFloat) -> CGPoint {
        let d = max(0, min(route.last!.1, d))
        guard let i = route.firstIndex(where: { $0.1 >= d }), i > 0 else { return route[0].0 }
        let (a, da) = route[i - 1], (b, db) = route[i], k = (d - da) / max(0.0001, db - da)
        return CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
    }

    /// Distance at time t, at the edge line's pace: eased along the edge,
    /// slowing a little over the island, then running down into it.
    private func travelled(_ t: Double, length: CGFloat, turn: CGFloat) -> CGFloat {
        let along = CGFloat(smoothstep(t / 0.74)) * turn
        let down = CGFloat(smoothstep((t - 0.7) / 0.24)) * (length - turn)
        return min(length, along + down)
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = min(1, context.date.timeIntervalSince(start) / Self.duration)
            ZStack {
                // A faint light edge so it reads on a dark screen; it gives
                // way as the drop joins the island.
                ink(t, grow: 1.2, color: .white).opacity(0.16 * Self.rim * max(0, 1 - max(0, t - 0.68) / 0.16))
                ink(t, grow: 0, color: .black)
            }
            .opacity(t > 0.96 ? max(0, 1 - (t - 0.96) / 0.04) : 1)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private func ink(_ t: Double, grow: CGFloat, color: Color) -> some View {
        Canvas { gc, _ in
            gc.addFilter(.alphaThreshold(min: 0.5, color: color))
            gc.addFilter(.blur(radius: 4))
            gc.drawLayer { layer in
                let (route, turn) = self.route
                let length = route.last!.1
                let d = travelled(t, length: length, turn: turn)
                let head = point(route, at: d)
                // Inside the island it shrinks away into it.
                let inside = max(0, min(1, (head.y - island.minY) / (island.height / 2)))
                let h = Self.head * (1 - 0.7 * inside)
                for i in 0..<10 {
                    let r = h - CGFloat(i) * 0.55 + grow
                    guard r > 0.4 else { continue }
                    let p = point(route, at: d - CGFloat(i) * 4)
                    layer.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.black))
                }
                if grow == 0 {
                    // The island reaches up to meet it and swells as it joins.
                    let near = CGFloat(smoothstep((t - 0.66) / 0.14))
                    let swell = CGFloat(sin(.pi * smoothstep((t - 0.76) / 0.22))) * 3
                    let blob = island.insetBy(dx: 6 - near * 8 - swell, dy: 5 - near * 7 - swell * 0.5)
                    layer.fill(Path(roundedRect: blob, cornerRadius: blob.height / 2), with: .color(.black))
                }
            }
        }
    }
}

// MARK: - Edge line

/// The side panel's own peek line, 8 pt thick with its long soft ends,
/// running up the right edge, round the corner and along the top edge; over
/// the island's right half it gathers short and runs down into it, thin.
private struct EdgeLineView: View {
    static let duration: TimeInterval = 2.4
    /// As thick as the resting line, 8 pt.
    static let thick: CGFloat = EdgeDockService.peekWidth
    static let curve: CGFloat = EdgeDockService.peekCurve
    let size: CGSize
    /// The edge it runs along at the top: the menu bar's lower edge or 0.
    let top: CGFloat
    let startY: CGFloat
    let island: CGRect
    let start: Date

    private var fullLength: CGFloat { EdgeDockService.openSize(count: 3).height }
    /// Along the edge, from the bottom right up to the corner, then left.
    private var cornerS: CGFloat { size.height - top }

    private func edge(_ s: CGFloat) -> (CGPoint, CGVector) {
        if s <= cornerS { return (CGPoint(x: size.width, y: size.height - s), CGVector(dx: -1, dy: 0)) }
        return (CGPoint(x: size.width - (s - cornerS), y: top), CGVector(dx: 0, dy: 1))
    }

    private func profile(_ u: CGFloat, length: CGFloat) -> CGFloat {
        let half = length / 2, c = min(Self.curve, half), a = abs(u)
        if a >= half { return 0 }
        if a <= half - c { return Self.thick }
        return Self.thick * (1 - cos(.pi * (half - a) / c)) / 2
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = min(1, context.date.timeIntervalSince(start) / Self.duration)
            Canvas { gc, _ in
                gc.addFilter(.alphaThreshold(min: 0.5, color: .black))
                gc.addFilter(.blur(radius: 2.2))
                gc.drawLayer { layer in draw(t, in: &layer) }
            }
            .opacity(t > 0.97 ? max(0, 1 - (t - 0.97) / 0.03) : 1)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private func draw(_ t: Double, in layer: inout GraphicsContext) {
        let startS = size.height - startY
        let endS = cornerS + (size.width - (island.midX + island.width * 0.22))
        let s = startS + (endS - startS) * CGFloat(smoothstep(t / 0.74))
        // Shorter along the bar, so it meets only the island's right half;
        // then it runs down into it, thin.
        let gather = CGFloat(smoothstep((t - 0.42) / 0.3))
        let drip = CGFloat(smoothstep((t - 0.70) / 0.26))
        let length = (fullLength * (1 - gather) + 46 * gather) * (1 - drip) + 12 * drip
        for side in 0..<2 {
            var outer: [CGPoint] = [], inner: [CGPoint] = []
            var u = -length / 2
            while u <= length / 2 {
                let at = s + u
                if (side == 0 && at <= cornerS + 0.01) || (side == 1 && at >= cornerS - 0.01) {
                    let (p, n) = edge(at)
                    let th = profile(u, length: length)
                    outer.append(CGPoint(x: p.x - n.dx * 2, y: p.y - n.dy * 2))
                    inner.append(CGPoint(x: p.x + n.dx * th, y: p.y + n.dy * th))
                }
                u += 2
            }
            guard outer.count > 1 else { continue }
            var path = Path()
            path.move(to: outer[0])
            outer.dropFirst().forEach { path.addLine(to: $0) }
            inner.reversed().forEach { path.addLine(to: $0) }
            path.closeSubpath()
            layer.fill(path, with: .color(.black))
        }
        if drip > 0 {
            let (p, _) = edge(s)
            let w = Self.thick
            let bottom = top + (island.minY + 8 - top) * min(1, drip * 1.6)
            layer.fill(Path(roundedRect: CGRect(x: p.x - w / 2, y: top - 2, width: w, height: bottom - top + 2),
                            cornerRadius: w / 2), with: .color(.black))
        }
        // The island takes it in with a small swell.
        let swell = CGFloat(sin(.pi * smoothstep((t - 0.78) / 0.22))) * 3
        let blob = island.insetBy(dx: 2 - swell, dy: 2 - swell * 0.5)
        layer.fill(Path(roundedRect: blob, cornerRadius: blob.height / 2), with: .color(.black))
    }
}
