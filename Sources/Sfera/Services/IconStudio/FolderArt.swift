// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import Accelerate
import AppKit

/// The black folders, drawn on this Mac from the folder macOS itself shows,
/// so no picture of Apple's travels with the app and a new look of the
/// system's folder is followed.
enum FolderArt {
    enum Material: String, CaseIterable { case matte, soft, glass, gloss }
    /// The back wall and its tab, which a dark wallpaper otherwise swallows.
    enum Wall: String, CaseIterable { case plain, lighter, rim, both, strong }

    struct Look: Hashable, Identifiable {
        let material: Material
        let wall: Wall
        var id: String { material.rawValue + "." + wall.rawValue }

        init(_ material: Material, _ wall: Wall) { self.material = material; self.wall = wall }
        init?(id: String) {
            let parts = id.split(separator: ".").map(String.init)
            guard parts.count == 2, let material = Material(rawValue: parts[0]), let wall = Wall(rawValue: parts[1]) else { return nil }
            self.init(material, wall)
        }

        func title(russian ru: Bool) -> String {
            let name = switch material {
            case .matte: ru ? "Матовая" : "Matte"
            case .soft: ru ? "Матовая+" : "Matte+"
            case .glass: ru ? "Тонкое стекло" : "Thin glass"
            case .gloss: ru ? "Глянцевая" : "Glossy"
            }
            switch wall {
            case .plain: return name
            case .lighter: return name + (ru ? ", светлее" : ", lighter")
            case .rim: return name + (ru ? ", кант" : ", rim")
            case .both: return name + (ru ? ", светлее и кант" : ", lighter, rim")
            case .strong: return name + (ru ? ", яркий кант" : ", bright rim")
            }
        }
    }

    /// The look picked for the desktop; it leads the list.
    static let standard = Look(.soft, .strong)

    static let looks: [Look] = [
        standard, Look(.matte, .plain), Look(.matte, .both), Look(.matte, .strong),
        Look(.soft, .plain), Look(.soft, .lighter), Look(.soft, .rim), Look(.soft, .both),
        Look(.glass, .plain), Look(.glass, .both), Look(.glass, .strong),
        Look(.gloss, .plain),
    ]

    static let side = 1024
    private static let count = side * side
    private static let space = CGColorSpaceCreateDeviceRGB()

    // MARK: Drawing

    /// The look at 1024 points, or nil where macOS keeps its folder elsewhere.
    static func draw(_ look: Look, from folder: NSImage) -> CGImage? {
        let types = Bundle(path: "/System/Library/CoreServices/CoreTypes.bundle")
        func part(_ name: String) -> NSImage? { types?.image(forResource: "FolderComponent_\(name)/image_512") }
        guard var pixels = bytes(folder), blacken(&pixels, look.material) else { return nil }
        // Without the system's separate layers the folder stays as it is: black, and whole.
        if let front = part("FrontFlap").flatMap({ bytes($0) }).map(alpha) {
            if look.wall != .plain, let back = part("BackFlap").flatMap({ bytes($0) }).map(alpha) {
                lift(&pixels, look.wall, back: back, front: front)
            }
            // A sheet a hair lower and narrower than the system's.
            if look.material != .gloss, let sheet = part("PaperSheet").flatMap({
                bytes($0, in: CGRect(x: 511.5 - 511.5 * 859 / 877, y: -9, width: 1024 * 859 / 877, height: 1024))
            }).map(alpha) { paper(&pixels, sheet: sheet, front: front) }
        }
        return image(pixels)
    }

    private struct Style {
        var mapped = true
        var lip: Float = 0, rim: Float = 0, wash: Float = 0
        var glass = false
        var bevelWidth: Float = 24, bevel: Float = 1, gloss: Float = 1, feather: Float = 55, spark: Float = 0.45, diffuse: Float = 0.26
        var front: Float = 0.17, back: Float = 0.10
    }

    private static func style(_ material: Material) -> Style {
        switch material {
        case .matte: return Style()
        case .soft: return Style(lip: 0.16, rim: 1, wash: 0.035)
        case .glass: return Style(lip: 0.06, rim: 0.5, glass: true, bevelWidth: 7, gloss: 1.4, feather: 32, spark: 0.9, diffuse: 0.35)
        case .gloss: return Style(mapped: false, lip: 0.10, rim: 1, glass: true, bevel: 1.1, gloss: 1.5, feather: 32, spark: 0.7, diffuse: 0.20,
                                  front: 0.11, back: 0.045)
        }
    }

    /// Turns the folder black, keeping its own light and shade.
    private static func blacken(_ p: inout [UInt8], _ material: Material) -> Bool {
        let n = side, style = style(material)
        var cover = [Float](repeating: 0, count: count), light = cover
        var colour: Float = 0, solid: Float = 0
        for i in 0..<count {
            let a = Float(p[i * 4 + 3]) / 255
            cover[i] = a
            guard a > 0 else { continue }
            let r = Float(p[i * 4]) / 255 / a, g = Float(p[i * 4 + 1]) / 255 / a, b = Float(p[i * 4 + 2]) / 255 / a
            light[i] = r
            if a > 0.6 { colour += max(r, g, b) - min(r, g, b); solid += 1 }
        }
        guard solid > Float(count) / 8 else { return false }
        let body = cover.map { $0 > 0.6 }
        // A coloured folder (blue is the usual one) is read by its lightness,
        // spread over the range the grey one has.
        if colour / solid > 0.08 {
            for i in 0..<count where cover[i] > 0 {
                let a = cover[i] * 255
                light[i] = (0.299 * Float(p[i * 4]) + 0.587 * Float(p[i * 4 + 1]) + 0.114 * Float(p[i * 4 + 2])) / a
            }
            var sorted = stride(from: 0, to: count, by: 7).filter { body[$0] }.map { light[$0] }
            sorted.sort()
            let low = sorted[sorted.count * 4 / 100], high = sorted[sorted.count * 96 / 100]
            guard high - low > 0.02 else { return false }
            for i in 0..<count where cover[i] > 0 { light[i] = 0.55 + (light[i] - low) / (high - low) * 0.14 }
        }
        var x0 = n, x1 = 0, y0 = n, y1 = 0
        for i in 0..<count where body[i] { let x = i % n, y = i / n; x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
        guard x1 - x0 > 400, y1 - y0 > 300, let edge = Edge(light: light, body: body, x0: x0, x1: x1, y0: y0, y1: y1) else { return false }
        let width = Float(x1 - x0), top = edge.top, frontHeight = Float(y1) - top

        // How much of each point the front flap covers, smoothed over 4 × 4 samples.
        var flap = [Float](repeating: 0, count: count), front = [Bool](repeating: false, count: count)
        for x in x0...x1 {
            let at = (0..<4).map { edge.y(Float(x) + (Float($0) + 0.5) / 4) }, middle = edge.y(Float(x) + 0.5)
            for y in 0..<n where cover[y * n + x] > 0 {
                let i = y * n + x
                front[i] = body[i] && Float(y) + 0.5 >= middle
                if Float(y) > at.max()! { flap[i] = 1; continue }
                if Float(y) + 1 < at.min()! { continue }
                var hits = 0
                for a in at { for s in 0..<4 where Float(y) + (Float(s) + 0.5) / 4 >= a { hits += 1 } }
                flap[i] = Float(hits) / 16
            }
        }
        let inFront = distance(front), inBody = distance(body)
        let softFront = blur(inFront, 1.5), softBody = blur(inBody, 1.5)
        let bevel = style.glass ? blur((0..<count).map { front[$0] ? min(inFront[$0], inBody[$0]) : inBody[$0] }, 3) : []
        let sun = unit(-0.42, -0.52, 0.74), half = unit(sun.0, sun.1, sun.2 + 1), flat = powf(half.2, 60)

        for y in 1..<(n - 1) { for x in 1..<(n - 1) {
            let i = y * n + x
            if cover[i] <= 0 || (!body[i] && cover[i] < 0.3) { continue }
            let fy = Float(y), f = flap[i]
            var v: Float
            if style.mapped {
                v = max(0, 0.035 + max(-0.2, min(1.3, (light[i] - 0.52) / 0.18)) * 0.115)
            } else {
                let up = max(0, min(1, (fy - Float(y0)) / max(1, top - Float(y0)))), down = max(0, min(1, (fy - top) / frontHeight))
                let above = edge.y(Float(x) + 0.5) - fy
                let contact: Float = f < 1 && above > -1 ? 1 - 0.35 * expf(-max(0, above) / 7) : 1
                v = style.back * (1.08 - 0.10 * up) * contact * (1 - f) + style.front * (1 - 0.22 * down) * f
            }
            if style.lip > 0, f > 0 {
                let gy = softFront[i + n] - softFront[i - n], gx = softFront[i + 1] - softFront[i - 1]
                v += expf(-softFront[i] / 2.2) * style.lip * max(0, gy / max(2e-4, hypotf(gx, gy))) * f
            }
            if style.rim > 0 {
                let gy = softBody[i + n] - softBody[i - n], gx = softBody[i + 1] - softBody[i - 1]
                v += expf(-softBody[i] / 2) * (0.025 + 0.06 * max(0, gy / max(2e-4, hypotf(gx, gy)))) * style.rim
            }
            if style.wash > 0, f > 0 {
                let dx = (Float(x) - (Float(x0) + width * 0.22)) / (width * 0.62), dy = (fy - top) / (frontHeight * 0.85)
                v += style.wash * expf(-(dx * dx + dy * dy)) * f
            }
            var r = v, g = v * 1.02, b = v * 1.07
            if style.glass {
                let depth = min(f > 0.5 ? min(inFront[i], inBody[i]) : inBody[i], bevel[i] + 0.5)
                if depth < style.bevelWidth {
                    let t = max(0.02, depth / style.bevelWidth)
                    let slope = min(4, (1 - t) / max(0.05, (1 - (1 - t) * (1 - t)).squareRoot())) * 0.6 * style.bevel
                    let gx = (bevel[i + 1] - bevel[i - 1]) * 0.5, gy = (bevel[i + n] - bevel[i - n]) * 0.5, l = max(1e-4, hypotf(gx, gy))
                    let normal = unit(-gx / l * slope, -gy / l * slope, 1)
                    let lit = normal.0 * sun.0 + normal.1 * sun.1 + normal.2 * sun.2 - sun.2
                    if lit > 0 { let w = lit * style.diffuse; r += w; g += w; b += w } else { let k = 1 + lit * 0.45; r *= k; g *= k; b *= k }
                    let spark = max(0, powf(max(0, normal.0 * half.0 + normal.1 * half.1 + normal.2 * half.2), 60) - flat) * style.spark
                    r += spark; g += spark; b += spark
                }
                if f > 0 {
                    let u = max(0, min(1, (Float(x) - Float(x0)) / width))
                    let curve = top + frontHeight * (0.40 - 0.16 * u - 0.035 * sinf(.pi * u))
                    let shine = step(style.feather, -style.feather, fy - curve)
                        * (0.020 + 0.045 * step(top + frontHeight * 0.45, top, fy)) * style.gloss * f
                    r += shine; g += shine; b += shine * 1.04
                }
            }
            put(&p, i, r, g, b, cover[i])
        } }
        return true
    }

    /// Lightens the wall behind the flap, or draws a soft light along its top.
    private static func lift(_ p: inout [UInt8], _ wall: Wall, back: [Float], front: [Float]) {
        let n = side
        let (lift, edge, width, fall): (Float, Float, Float, Float) = switch wall {
        case .plain: (0, 0, 7, 0.6)
        case .lighter: (0.10, 0, 7, 0.55)
        case .rim: (0, 0.16, 8, 0.6)
        case .both: (0.06, 0.10, 8, 0.55)
        case .strong: (0.12, 0.20, 8, 0.55)
        }
        let deep = distance(back.map { $0 > 0.5 }).map { max(0, $0 - 0.5) }
        let top = (back.firstIndex { $0 > 0.5 } ?? 0) / n, flap = Float(269)
        for y in 1..<(n - 1) { for x in 1..<(n - 1) {
            let i = y * n + x, a = Float(p[i * 4 + 3]) / 255, w = back[i] * (1 - front[i])
            if a <= 0 || w <= 0.001 { continue }
            let t = max(0, min(1, Float(y - top) / max(1, flap - Float(top))))
            var add = lift * (1 - fall * t * t)
            if edge > 0 {
                let gy = deep[i + n] - deep[i - n], gx = deep[i + 1] - deep[i - 1]
                add += edge * expf(-deep[i] / (width * 0.45)) * (0.35 + 0.65 * max(0, gy / max(1e-4, hypotf(gx, gy))))
            }
            add *= w
            put(&p, i, Float(p[i * 4]) / 255 / a + add, Float(p[i * 4 + 1]) / 255 / a + add * 1.02,
                Float(p[i * 4 + 2]) / 255 / a + add * 1.07, a)
        } }
    }

    /// A grey sheet between the wall and the flap, as in the system's folder.
    private static func paper(_ p: inout [UInt8], sheet full: [Float], front: [Float]) {
        let n = side
        // Only the part over the flap matters: a lowered sheet never shows under the folder.
        var sheet = full
        for i in (500 * n)..<count { sheet[i] = 0 }
        let shade = blur(sheet, 5), press = blur(front, 4)
        guard let first = sheet.firstIndex(where: { $0 > 0.5 }), let last = sheet.lastIndex(where: { $0 > 0.5 }) else { return }
        let top = first / n, bottom = last / n
        for i in 0..<count {
            let a = Float(p[i * 4 + 3]) / 255, s = sheet[i]
            if a <= 0 || (s <= 0 && shade[min(count - 1, i + 3 * n)] <= 0.001) { continue }
            let y = Float(i / n - top)
            let white = 0.62 * (1 - 0.06 * y / Float(max(1, bottom - top))) * (1 - 0.28 * press[min(count - 1, i + 2 * n)]) + 0.03 * expf(-y / 2.5)
            let shadow = 1 - 0.45 * shade[max(0, i - 3 * n)] * (1 - s)
            func mix(_ c: Int, _ tint: Float) -> Float {
                let own = Float(p[i * 4 + c]) / 255 / a
                return front[i] * own + (1 - front[i]) * (min(1, white * tint) * s + own * shadow * (1 - s))
            }
            put(&p, i, mix(0, 1), mix(1, 1.01), mix(2, 1.03), a)
        }
    }

    // MARK: Where the flap begins

    /// The flap's top edge: straight, with round corners, fitted to the
    /// step in brightness so the light on it has no steps of its own.
    private struct Edge {
        let top: Float
        private let x0: Float, x1: Float
        private var radius: Float = 40

        init?(light: [Float], body: [Bool], x0: Int, x1: Int, y0: Int, y1: Int) {
            let n = side, height = Float(y1 - y0)
            var found = [Int](repeating: -1, count: n)
            for x in x0...x1 {
                for y in (y0 + Int(height * 0.12))..<(y0 + Int(height * 0.45)) {
                    let i = y * n + x
                    if body[i], body[i - 5 * n], abs(light[i] - light[i - 5 * n]) > 0.05 { found[x] = y; break }
                }
            }
            for x in x0...x1 where found[x] < 0 {
                for d in 1..<40 {
                    if x - d >= x0, found[x - d] >= 0 { found[x] = found[x - d]; break }
                    if x + d <= x1, found[x + d] >= 0 { found[x] = found[x + d]; break }
                }
            }
            let smooth = (0..<n).map { x -> Int in
                guard (x0...x1).contains(x) else { return -1 }
                return (-3...3).map { found[min(x1, max(x0, x + $0))] }.sorted()[3]
            }
            let middle = ((x0 + 150)...(x1 - 150)).map { smooth[$0] }.filter { $0 >= 0 }.sorted()
            guard !middle.isEmpty else { return nil }
            top = Float(middle[middle.count / 2])
            self.x0 = Float(x0); self.x1 = Float(x1)
            var best = Float.infinity, fitted: Float = 40
            for candidate in stride(from: Float(15), through: 140, by: 1) {
                var miss: Float = 0
                for x in x0...x1 where smooth[x] >= 0 && min(x - x0, x1 - x) < 150 { miss += abs(y(Float(x), candidate) - Float(smooth[x])) }
                if miss < best { best = miss; fitted = candidate }
            }
            radius = fitted
        }

        func y(_ x: Float) -> Float { y(x, radius) }

        private func y(_ x: Float, _ r: Float) -> Float {
            let s = min(x - x0, x1 - x) + 0.5
            if s >= r { return top }
            return top + r - max(0, r * r - (r - s) * (r - s)).squareRoot()
        }
    }

    // MARK: Arithmetic

    private static func unit(_ x: Float, _ y: Float, _ z: Float) -> (Float, Float, Float) {
        let l = (x * x + y * y + z * z).squareRoot()
        return (x / l, y / l, z / l)
    }

    private static func step(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func put(_ p: inout [UInt8], _ i: Int, _ r: Float, _ g: Float, _ b: Float, _ a: Float) {
        p[i * 4] = UInt8(max(0, min(1, r)) * a * 255 + 0.5)
        p[i * 4 + 1] = UInt8(max(0, min(1, g)) * a * 255 + 0.5)
        p[i * 4 + 2] = UInt8(max(0, min(1, b)) * a * 255 + 0.5)
    }

    private static func alpha(_ p: [UInt8]) -> [Float] { (0..<count).map { Float(p[$0 * 4 + 3]) / 255 } }

    private static func blur(_ source: [Float], _ sigma: Float) -> [Float] {
        let r = Int(ceilf(sigma * 3))
        var kernel = (-r...r).map { expf(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = kernel.reduce(0, +)
        for i in kernel.indices { kernel[i] /= sum }
        var from = source, to = [Float](repeating: 0, count: count)
        from.withUnsafeMutableBytes { f in to.withUnsafeMutableBytes { t in
            var a = vImage_Buffer(data: f.baseAddress, height: vImagePixelCount(side), width: vImagePixelCount(side), rowBytes: side * 4)
            var b = vImage_Buffer(data: t.baseAddress, height: vImagePixelCount(side), width: vImagePixelCount(side), rowBytes: side * 4)
            _ = vImageSepConvolve_PlanarF(&a, &b, nil, 0, 0, kernel, UInt32(kernel.count), kernel, UInt32(kernel.count), 0, 0,
                                          vImage_Flags(kvImageEdgeExtend))
        } }
        return to
    }

    /// How deep each point lies inside the shape, exactly.
    private static func distance(_ inside: [Bool]) -> [Float] {
        let n = side
        var g = inside.map { $0 ? Float(1e10) : 0 }
        var f = [Float](repeating: 0, count: n), v = [Int](repeating: 0, count: n), z = [Float](repeating: 0, count: n + 1)
        func pass(_ start: Int, _ stride: Int) {
            for q in 0..<n { f[q] = g[start + q * stride] }
            var k = 0
            v[0] = 0; z[0] = -.infinity; z[1] = .infinity
            for q in 1..<n {
                var s: Float
                repeat {
                    let p = v[k]
                    s = ((f[q] + Float(q * q)) - (f[p] + Float(p * p))) / Float(2 * q - 2 * p)
                    if s <= z[k] { k -= 1 } else { break }
                } while k >= 0
                k += 1; v[k] = q; z[k] = s; z[k + 1] = .infinity
            }
            k = 0
            for q in 0..<n {
                while z[k + 1] < Float(q) { k += 1 }
                let p = v[k]
                g[start + q * stride] = Float((q - p) * (q - p)) + f[p]
            }
        }
        for x in 0..<n { pass(x, n) }
        for y in 0..<n { pass(y * n, 1) }
        return g.map { $0.squareRoot() }
    }

    private static func bytes(_ image: NSImage, in place: CGRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)) -> [UInt8]? {
        var frame = NSRect(x: 0, y: 0, width: side, height: side)
        guard let source = image.cgImage(forProposedRect: &frame, context: nil, hints: nil) else { return nil }
        var data = [UInt8](repeating: 0, count: count * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(source, in: place)
            return true
        }
        return drawn ? data : nil
    }

    private static func image(_ pixels: [UInt8]) -> CGImage? {
        CGDataProvider(data: Data(pixels) as CFData).flatMap {
            CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: $0,
                    decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }
}
