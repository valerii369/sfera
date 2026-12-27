// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

// MARK: - Measures

/// The ring of spheres at the left, turned so that the chosen one is at its
/// right, and beside it the cards. The ring keeps its size whichever
/// sphere is in front, so nothing jumps.
struct OwnWheel: Equatable {
    /// The place under the steps.
    let size: CGSize
    let count: Int

    static let card: CGFloat = 42, gap: CGFloat = 7, cardWidth: CGFloat = 350
    /// How many cards show at once, by the setting; the rest scroll.
    static let rowChoices = [5, 8, 10, 12, 15]
    /// The place this many cards take.
    static func tall(_ rows: Int) -> CGFloat { CGFloat(rows) * (card + gap) - gap }
    /// The ring at its full size, from the left rim to the front sphere's right one.
    private static let across: CGFloat = 272 + 62 + 272 + 75, high: CGFloat = 2 * (272 + 62)

    private var leastSide: CGFloat { size.width < 760 ? 240 : 400 }
    var scale: CGFloat { max(0.36, min(1.15, size.height / Self.high, (size.width - leastSide) / Self.across)) }

    var radius: CGFloat { 272 * scale }
    var disc: CGFloat { min(124, 990 / CGFloat(max(1, count))) * scale }
    /// The front one.
    var big: CGFloat { max(disc * 1.21, 0) }

    private var ringWidth: CGFloat { Self.across * scale }
    private var side: CGFloat { min(size.width - ringWidth, Self.cardWidth + lead) }
    /// Ring and cards together stand in the middle.
    private var margin: CGFloat { max(0, (size.width - ringWidth - side) / 2) }
    var middle: CGPoint { CGPoint(x: margin + 334 * scale, y: size.height / 2) }
    /// The front sphere's middle, and its right rim.
    var front: CGPoint { CGPoint(x: middle.x + radius, y: middle.y) }
    var rim: CGFloat { front.x + big / 2 }

    /// The switch over the front sphere: a little to the right, clear of the
    /// arrow from the sphere above.
    static let pair: CGFloat = 136
    var pairShift: CGFloat { big * 0.2 }
    /// The column of cards begins past the front sphere and its switch.
    private var lead: CGFloat { max(28, pairShift + Self.pair / 2 + 10 - big / 2) }
    var cardsLeft: CGFloat { rim + lead }
    var cardsWidth: CGFloat { side - lead }

    func point(_ index: Int, turn: Double) -> CGPoint {
        let angle = (turn - Double(index)) * 2 * .pi / Double(max(1, count))
        return CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
    }

    /// Where the ring turns to, always the short way; half round, clockwise.
    static func turn(_ now: Double, to index: Int, count: Int) -> Double {
        let n = Double(max(1, count)), now = now.rounded()
        var way = (Double(index) - now).truncatingRemainder(dividingBy: n)
        if way < 0 { way += n }
        if way > n / 2 { way -= n }
        return now + way
    }

    /// Where a link's two ends stand on the arcs of their spheres, from each
    /// arc's middle: side by side, in the order of where they lead, so that
    /// ribbons from one sphere do not cross at the rim.
    static func ends(_ links: [(from: Int, to: Int)], count: Int) -> [(from: Double, to: Double)] {
        let n = max(1, count), step = 2 * Double.pi / Double(n)
        var out = links.map { _ in (from: 0.0, to: 0.0) }
        for sphere in 0..<n {
            // Round from this sphere to the other end's, the way the angle grows.
            func round(_ other: Int) -> Int { ((sphere - other) % n + n) % n }
            var here: [(link: Int, away: Int, key: Int)] = []
            for (index, link) in links.enumerated() where link.from != link.to && (link.from == sphere || link.to == sphere) {
                let other = link.from == sphere ? link.to : link.from, away = round(other), up = link.from < link.to ? 0 : 1
                // Two that run both ways lie one inside the other.
                let first = 2 * away == n ? sphere < other : 2 * away < n
                here.append((index, away, first ? up : 1 - up))
            }
            here.sort { ($0.away, 1 - $0.key) > ($1.away, 1 - $1.key) }
            let apart = min(0.125, step * 0.8 / Double(max(1, here.count)))
            for (place, end) in here.enumerated() {
                let at = (Double(place) - Double(here.count - 1) / 2) * apart
                if links[end.link].from == sphere { out[end.link].from = at } else { out[end.link].to = at }
            }
        }
        return out
    }
}

// MARK: - The cards

/// What a card says, and what its sign does.
struct OwnCard: View {
    enum Sign { case none, cross }
    let text: String
    var arrow: Bool?
    var sign = Sign.none
    let width: CGFloat
    var height: CGFloat = OwnWheel.card
    let help: String
    var signHelp = ""
    /// The finished mandala's glass is under it already.
    var onGlass = false
    let press: () -> Void
    var cross: () -> Void = {}
    @State private var over = false

    private var lives: Bool { arrow != nil }

    var body: some View {
        let shape = Capsule()
        HStack(spacing: 8) {
            if let arrow {
                Image(systemName: arrow ? "arrow.up.right" : "arrow.down.left").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(arrow ? AnyShapeStyle(MandalaStyle.sun) : AnyShapeStyle(.white.opacity(0.6))).frame(width: 16)
            }
            Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.94))
                .lineLimit(2).minimumScaleFactor(0.9).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            mark
        }
        .padding(.leading, 16).padding(.trailing, sign == .none ? 16 : 8)
        .frame(width: width, height: height)
        .background {
            ZStack {
                if !onGlass { shape.fill(Color(red: 0.105, green: 0.1, blue: 0.115).opacity(0.9)) }
                shape.fill(.white.opacity(over && lives ? 0.11 : 0.06))
            }
        }
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(over && lives ? 0.32 : 0.2), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
        .contentShape(shape)
        .onHover { over = $0 }
        .onTapGesture(perform: press)
        .help(help)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(lives ? .isButton : [])
        .animation(.easeOut(duration: 0.12), value: over)
    }

    @ViewBuilder private var mark: some View {
        switch sign {
        case .none: EmptyView()
        case .cross:
            Button(action: cross) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(signHelp)
        }
    }
}

/// One line of the cards: a head over them, a card or a point's row, or
/// words where there are none.
struct OwnLine: Identifiable {
    enum Kind { case head(String, Int, (() -> Void)?), top(OwnTop), card(OwnCard), row(OwnRow), choice(OwnChoice), field(OwnManner), quiet(String) }
    let id: String
    /// The sphere it belongs to.
    let sphere: UUID
    let kind: Kind

    var height: CGFloat {
        switch kind {
        case .head: 32
        case .top: OwnTop.height
        case .card, .row: OwnWheel.card
        case .choice, .field: OwnChoice.height
        case .quiet: 24
        }
    }
}

/// The cards beside the front sphere, in one column level with it. More
/// than the setting shows at once, or than there is room for, they scroll.
struct OwnCards: View {
    let lines: [OwnLine]
    let size: CGSize
    /// They come out one after another, near the end of the ring's turn;
    /// nothing, and they are simply there.
    @State var wait: Double?
    @Binding var top: String?
    @AppStorage(DefaultsKey.selfWorkOwnRows) private var rows = 15

    /// Above and below the cards, where they fade once they scroll.
    private static let over: CGFloat = 12, under: CGFloat = 30

    var body: some View {
        let whole = lines.reduce(-OwnWheel.gap) { $0 + $1.height + OwnWheel.gap }
        // A sphere's own head is not one of its points.
        let head: CGFloat = if case .top? = lines.first?.kind { OwnTop.height + OwnWheel.gap } else { 0 }
        let least = OwnWheel.rowChoices[0], most = OwnWheel.rowChoices.last ?? 15
        let place = min(size.height, OwnWheel.tall(min(most, max(least, rows))) + Self.over + Self.under + head)
        let scrolls = whole + Self.over * 2 > place
        let height = scrolls ? place : whole + Self.over * 2
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: OwnWheel.gap) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    OwnCardLine(line: line, wait: wait.map { $0 + Double(min(index, 15)) * 0.02 })
                }
            }
            .scrollTargetLayout()
            .padding(.top, Self.over).padding(.bottom, scrolls ? Self.under : Self.over)
        }
        .scrollPosition(id: $top, anchor: .top)
        .scrollIndicators(.hidden)
        .scrollDisabled(!scrolls)
        .frame(width: size.width, height: height)
        .mask(LinearGradient(stops: [.init(color: scrolls ? .clear : .black, location: 0), .init(color: .black, location: Self.over / height),
                                     .init(color: .black, location: 1 - Self.under / height), .init(color: scrolls ? .clear : .black, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .frame(height: size.height)
    }
}

private struct OwnCardLine: View {
    let line: OwnLine
    @State var wait: Double?
    @State private var out = false

    var body: some View {
        let there = out || wait == nil
        content
            .opacity(there ? 1 : 0).offset(x: there ? 0 : -14)
            .animation(.easeOut(duration: 0.28).delay(wait ?? 0), value: out)
            .onAppear { out = true }
    }

    @ViewBuilder private var content: some View {
        switch line.kind {
        case .head(let title, let count, let action):
            HStack(spacing: 8) {
                Circle().fill(MandalaStyle.sun).frame(width: 6, height: 6)
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text("\(count)").font(.system(size: 12)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
            }
            .frame(height: 32, alignment: .bottom)
            .contentShape(Rectangle())
            .onTapGesture { action?() }
            .accessibilityAddTraits(action == nil ? .isHeader : .isButton)
        case .card(let card): card
        case .top(let top): top
        case .row(let row): row
        case .choice(let choice): choice
        case .field(let field): field
        case .quiet(let text):
            Text(text).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.45)).lineLimit(1).frame(height: 24).help(text)
        }
    }
}
