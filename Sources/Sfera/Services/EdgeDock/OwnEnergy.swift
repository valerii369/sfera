// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro contributors

import SwiftUI

/// Electricity as in a plasma lamp: thin white-blue threads that wander and
/// flow, never broken and never twice the same.
enum OwnVolt {
    static let main = Color(red: 0.34, green: 0.64, blue: 1), pale = Color(red: 0.88, green: 0.96, blue: 1), violet = Color(red: 0.6, green: 0.47, blue: 1)
    static let tint = OwnTint(main: main, pale: pale, deep: Color(red: 0.12, green: 0.26, blue: 0.62))
    static let pace = 1.0 / 20

    static func now(_ date: Date, _ calm: Bool) -> Double { calm ? 3 : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) }

    /// One of a row of chance values, -1…1, always the same for its place.
    static func chance(_ place: Int, _ row: Int) -> Double {
        var x = UInt64(bitPattern: Int64(place &* 374_761_393 &+ row &* 668_265_263))
        x = (x ^ (x >> 13)) &* 1_274_126_177
        x ^= x >> 16
        return Double(x & 0xFFFF) / 32_767.5 - 1
    }
    /// The same, with an easy way from each to the next.
    static func drift(_ x: Double, _ row: Int) -> Double {
        let i = x.rounded(.down), f = x - i, a = chance(Int(i), row), b = chance(Int(i) + 1, row)
        return a + (b - a) * f * f * (3 - 2 * f)
    }

    /// A thread of light: a wide breath of blue, and a fine white core.
    static func thread(_ canvas: GraphicsContext, _ path: Path, _ light: Double, _ fine: Double = 1) {
        guard light > 0.02 else { return }
        for (wide, o, color) in [(7.0, 0.06, violet), (3.2, 0.16, main), (1.5, 0.4, main)] { canvas.stroke(path, with: .color(color.opacity(o * light)), style: StrokeStyle(lineWidth: wide * fine, lineCap: .round, lineJoin: .round)) }
        canvas.stroke(path, with: .color(pale.opacity(min(1, 0.95 * light))), style: StrokeStyle(lineWidth: 0.75 * fine, lineCap: .round, lineJoin: .round))
    }
}

/// Current along lines: threads of it that keep to their line, cross one another
/// and flow from its beginning to its end. With less motion asked for, it stands still.
struct OwnCurrent: View {
    struct Line {
        let way: [CGPoint]
        /// How bright, how far it strays from its line, and how many threads it has.
        let strong: Double, stray: Double, threads: Int
    }
    let lines: [Line]
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var calm

    /// A line as places a few points apart, each with the way across it.
    private struct Track { let line: Line, spots: [(at: CGPoint, across: CGPoint, gone: Double)], long: Double }

    var body: some View {
        let tracks = lines.compactMap(Self.track)
        TimelineView(.animation(minimumInterval: OwnVolt.pace, paused: calm)) { time in
            Canvas { canvas, _ in
                var light = canvas
                light.blendMode = .plusLighter
                let now = OwnVolt.now(time.date, calm)
                // All of one brightness together: far less to draw.
                var broad = Array(repeating: Path(), count: 9), fine = broad
                for (index, track) in tracks.enumerated() { gather(track, now, index, &broad, &fine) }
                for k in 1..<9 {
                    if !broad[k].isEmpty { OwnVolt.thread(light, broad[k], Double(k) / 8) }
                    if !fine[k].isEmpty { OwnVolt.thread(light, fine[k], Double(k) / 8, 0.72) }
                }
            }
        }
        .frame(width: size.width, height: size.height).allowsHitTesting(false).accessibilityHidden(true)
    }

    private static func track(_ line: Line) -> Track? {
        guard line.way.count > 1 else { return nil }
        var gone = [0.0]
        for (a, b) in zip(line.way, line.way.dropFirst()) { gone.append(gone[gone.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
        guard let long = gone.last, long > 10 else { return nil }
        let count = max(4, Int(long / 5))
        var k = 0
        let spots = (0...count).map { step -> (at: CGPoint, across: CGPoint, gone: Double) in
            let want = long * Double(step) / Double(count)
            while k < line.way.count - 2, gone[k + 1] < want { k += 1 }
            let a = line.way[k], b = line.way[k + 1], part = min(1, max(0, (want - gone[k]) / max(0.001, gone[k + 1] - gone[k]))), size = max(0.001, hypot(b.x - a.x, b.y - a.y))
            return (CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part), CGPoint(x: -(b.y - a.y) / size, y: (b.x - a.x) / size), want)
        }
        return Track(line: line, spots: spots, long: long)
    }

    private func gather(_ track: Track, _ t: Double, _ index: Int, _ broad: inout [Path], _ fine: inout [Path]) {
        let line = track.line, count = track.spots.count
        func level(_ light: Double) -> Int { min(8, max(0, Int((light * 8).rounded()))) }
        /// How far a thread is from its line at one place: broad bends that flow on, and a fine tremble in them.
        func off(_ gone: Double, _ thread: Int) -> Double {
            let row = index * 11 + thread * 3, part = gone / track.long, free = min(1, sin(part * .pi) * 1.5), way = thread == 0 ? 1.0 : thread == 1 ? 1.35 : 0.8
            return line.stray * free * way * (0.72 * OwnVolt.drift(gone / 40 - t * (0.75 + 0.2 * Double(thread)), row) + 0.3 * OwnVolt.drift(gone / 15 - t * 1.7, row + 1) + 0.12 * OwnVolt.drift(gone / 6 - t * 3.6, row + 2))
        }
        func at(_ k: Int, _ thread: Int) -> CGPoint { let s = track.spots[k], o = off(s.gone, thread); return CGPoint(x: s.at.x + s.across.x * o, y: s.at.y + s.across.y * o) }
        for thread in 0..<line.threads {
            let live = 0.78 + 0.22 * OwnVolt.drift(t * 1.8, index * 5 + thread + 500), light = line.strong * live * (thread == 0 ? 1 : 0.55), spots = (0..<count).map { at($0, thread) }
            func add(_ part: ArraySlice<CGPoint>, _ light: Double) {
                guard part.count > 1, level(light) > 0 else { return }
                if thread == 0, line.strong > 0.5 { broad[level(light)].addLines(Array(part)) } else { fine[level(light)].addLines(Array(part)) }
            }
            add(spots[...], light * 0.62)
            // The charge that runs on along it, bright in its middle.
            let run = track.long + 120, head = (t * (62 + 9 * Double(index % 5)) + Double(index * 83 + thread * 61)).truncatingRemainder(dividingBy: run), step = track.long / Double(count - 1)
            for (behind, ahead, o) in [(92.0, 0.0, 0.34), (66, 26, 0.5)] {
                let from = max(0, Int(((head - behind) / step).rounded())), to = min(count - 1, Int(((head - ahead) / step).rounded()))
                if to > from { add(spots[from...to], light * o) }
            }
        }
        // Here and there a small thread leaves it, and is gone.
        guard line.threads > 1, track.long > 60, !calm else { return }
        for lane in 0..<3 {
            let beat = t / 0.8 + Double(lane) / 3 + Double(index) * 0.37, turn = Int(beat.rounded(.down)), age = beat - beat.rounded(.down), k = 2 + Int((OwnVolt.chance(turn, index * 7 + lane) * 0.5 + 0.5) * Double(count - 5)), way = OwnVolt.chance(turn, index * 7 + lane + 3) > 0 ? 1.0 : -1
            guard k > 0, k < count - 1 else { continue }
            let from = at(k, 0), s = track.spots[k], long = 13 + 8 * OwnVolt.chance(turn, lane + 90), along = CGPoint(x: s.across.y, y: -s.across.x)
            let path = Path { p in
                p.addLines((0...6).map { step in
                    let u = Double(step) / 6, out = way * long * u, on = long * 0.9 * u + 3 * OwnVolt.drift(u * 4 - t * 2, turn + 11)
                    return CGPoint(x: from.x + s.across.x * out + along.x * on, y: from.y + s.across.y * out + along.y * on)
                })
            }
            let light = level(line.strong * 0.6 * sin(age * .pi))
            if light > 0 { fine[light].addPath(path) }
        }
    }
}
