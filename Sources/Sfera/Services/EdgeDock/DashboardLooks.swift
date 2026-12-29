// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import SwiftUI

/// What lies under the page: the glass it asked for.
final class DashboardModel: ObservableObject {
    @Published var look: DashboardLook
    @Published var glass: DashboardGlass?

    init(look: DashboardLook) { self.look = look }
}

/// A rectangle with its corners cut at 45°, as the page draws its cards.
struct DashboardCut: Shape {
    var cuts: [CGFloat]

    func path(in r: CGRect) -> Path {
        guard cuts.count == 4 else { return Path(r) }
        var path = Path()
        path.addLines([
            CGPoint(x: r.minX + cuts[0], y: r.minY), CGPoint(x: r.maxX - cuts[1], y: r.minY),
            CGPoint(x: r.maxX, y: r.minY + cuts[1]), CGPoint(x: r.maxX, y: r.maxY - cuts[2]),
            CGPoint(x: r.maxX - cuts[2], y: r.maxY), CGPoint(x: r.minX + cuts[3], y: r.maxY),
            CGPoint(x: r.minX, y: r.maxY - cuts[3]), CGPoint(x: r.minX, y: r.minY + cuts[0]),
        ])
        path.closeSubpath()
        return path
    }
}

/// The glass under the page: one rounded plate and the cards on it. The page
/// lays its tint, its edges and its words over them.
struct DashboardGlassView: View {
    @ObservedObject var model: DashboardModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.look != .before, let glass = model.glass {
                pane(RoundedRectangle(cornerRadius: glass.radius, style: .circular), under: true)
                    .frame(width: glass.plate.width, height: glass.plate.height)
                    .offset(x: glass.plate.minX, y: glass.plate.minY)
                // One after another they are other cards: each comes and goes
                // by itself, none slides across the screen.
                ForEach(glass.cards, id: \.frame.debugDescription) { card in
                    pane(DashboardCut(cuts: card.cuts), under: false)
                        .frame(width: card.frame.width, height: card.frame.height)
                        .offset(x: card.frame.minX, y: card.frame.minY)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: model.glass?.cards)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func pane<S: Shape>(_ shape: S, under: Bool) -> some View {
        if reduceTransparency {
            shape.fill(Color(white: under ? 0.13 : 0.2))
        } else {
#if compiler(>=6.2)
            if #available(macOS 26, *) {
                // As the island: always the active, vivid glass.
                // The cards are frosted: words of a window behind would mix with theirs.
                Color.clear.glassEffect(under ? .clear : .regular, in: shape)
                    .environment(\.appearsActive, true)
                    .materialActiveAppearance(.active)
            } else {
                old(shape, under: under)
            }
#else
            old(shape, under: under)
#endif
        }
    }

    /// Before macOS 26: the system's blur under the plate, the cards by the page alone.
    @ViewBuilder private func old<S: Shape>(_ shape: S, under: Bool) -> some View {
        if under { DashboardBlur().clipShape(shape) }
    }
}

private struct DashboardBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
