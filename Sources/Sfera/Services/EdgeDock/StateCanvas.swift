// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Metal
import QuartzCore
import SwiftUI

/// How one's state is drawn: the sun over the heart's horizon, or a fire as
/// tall as one's state is high.
enum StateLook: String, CaseIterable, Identifiable {
    case flame, horizon
    /// Until another is chosen.
    static let standard = StateLook.flame
    var id: String { rawValue }
    func title(_ ru: Bool) -> String {
        switch self {
        case .horizon: return ru ? "Горизонт" : "Horizon"
        case .flame: return ru ? "Пламя" : "Flame"
        }
    }
}

/// One moment of a scene, in points from its top left.
struct StateMoment: Equatable {
    var look = StateLook.horizon
    /// The level shown, between two while it moves.
    var value: Double
    /// Where the light stands across; how far down 4 is; how tall one level is.
    var x: CGFloat
    var heart: CGFloat
    var unit: CGFloat
    /// The sun's radius; none, only its sky.
    var radius: CGFloat = 31
    /// Full once marked, fainter while the state is not known.
    var presence: Double = 1
    /// The fires: across, the foot, the height, the level. The first is the large one.
    var fires: [SIMD4<Float>] = []
    /// How much of the glass behind shows where the scene is dark: light
    /// covers it, darkness lets it through. 0 none … 1 all of it.
    var clear: Double = 0.5
    /// The small ones' half width at most, for them to stand side by side.
    var broad: CGFloat = 20
    static let mostFires = 32
}

/// The scene, moving; or, where nothing should move, one still of it.
struct StateCanvas: View {
    let moment: StateMoment
    var animate = true

    var body: some View {
        if animate {
            // Seen only on a Mac that cannot draw the scene.
            StateMetal(moment: moment)
                .background { if !StateMetalView.canDraw { Color(red: 0.08, green: 0.11, blue: 0.22) } }
        } else {
            GeometryReader { g in
                if let still = StateMetalView.still(g.size, moment: moment, time: 11) {
                    Image(decorative: still, scale: 2)
                }
            }
        }
    }
}

private struct StateMetal: NSViewRepresentable {
    let moment: StateMoment
    func makeNSView(context: Context) -> NSView { StateMetalView(moment: moment) ?? NSView() }
    func updateNSView(_ view: NSView, context: Context) { (view as? StateMetalView)?.moment = moment }
}

final class StateMetalView: NSView {
    var moment: StateMoment {
        didSet { if moment != oldValue { moved = CACurrentMediaTime() } }
    }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let metal = CAMetalLayer()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var moved: CFTimeInterval = 0
    /// One clock for every scene, so a page opened again goes on, not back.
    private static var time = Double.random(in: 0...60)

    private struct Uniforms {
        var size: SIMD2<Float>
        var time: Float, value: Float, x: Float, heart: Float, unit: Float, radius: Float, presence: Float, broad: Float, clear: Float
        var look: Int32, count: Int32
    }

    /// Compiled once; nil when the Mac cannot draw it.
    private static let drawing: (MTLDevice, MTLCommandQueue, MTLRenderPipelineState)? = {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: shader, options: nil) else { return nil }
        let pass = MTLRenderPipelineDescriptor()
        pass.vertexFunction = library.makeFunction(name: "corner")
        pass.fragmentFunction = library.makeFunction(name: "scene")
        pass.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: pass) else { return nil }
        return (device, queue, pipeline)
    }()

    static var canDraw: Bool { drawing != nil }

    init?(moment: StateMoment) {
        guard let (device, queue, pipeline) = Self.drawing else { return nil }
        self.queue = queue
        self.pipeline = pipeline
        self.moment = moment
        super.init(frame: .zero)
        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.isOpaque = false
        metal.maximumDrawableCount = 2
        layer = metal
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        fit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fit()
    }

    private func fit() {
        let scale = window?.backingScaleFactor ?? 2
        metal.contentsScale = scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard size.width > 0, size.height > 0, size != metal.drawableSize else { return }
        metal.drawableSize = size
        draw()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        fit()
        let link = displayLink(target: Pulse(self), selector: #selector(Pulse.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// A display link keeps its target alive; this one keeps no view alive,
    /// and ends once its view is gone.
    private final class Pulse: NSObject {
        private weak var view: StateMetalView?
        init(_ view: StateMetalView) { self.view = view }
        @objc func tick(_ link: CADisplayLink) {
            if let view { view.tick(link) } else { link.invalidate() }
        }
    }

    private func tick(_ link: CADisplayLink) {
        let now = link.timestamp, busy = now - moved < 1
        // At rest half the frames are enough; moved, it follows at once.
        guard busy || now - last > 1.0 / 34 else { return }
        let step = last == 0 ? 1.0 / 60 : min(max(now - last, 0), 0.1)
        last = now
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        Self.time += still ? step * 0.1 : step
        guard window?.occlusionState.contains(.visible) == true else { return }
        draw()
    }

    private func draw() {
        guard metal.drawableSize.width > 1, let drawable = metal.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        encode(into: drawable.texture, buffer, bounds.size, Self.time)
        buffer.present(drawable)
        buffer.commit()
    }

    private func encode(into texture: MTLTexture, _ buffer: MTLCommandBuffer, _ size: CGSize, _ time: Double) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var fires = Array(moment.fires.prefix(StateMoment.mostFires))
        var uniforms = Uniforms(size: SIMD2(Float(size.width), Float(size.height)), time: Float(time.truncatingRemainder(dividingBy: 3600)),
                                value: Float(moment.value), x: Float(moment.x), heart: Float(moment.heart), unit: Float(moment.unit),
                                radius: Float(moment.radius), presence: Float(moment.presence), broad: Float(moment.broad), clear: Float(moment.clear),
                                look: moment.look == .flame ? 1 : 0, count: Int32(fires.count))
        fires += Array(repeating: .zero, count: StateMoment.mostFires - fires.count)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentBytes(fires, length: MemoryLayout<SIMD4<Float>>.stride * fires.count, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    /// One moment of the scene as a picture.
    static func still(_ size: CGSize, moment: StateMoment, time: Double) -> CGImage? {
        guard size.width >= 1, size.height >= 1, let view = StateMetalView(moment: moment), let device = view.metal.device else { return nil }
        let width = Int(size.width * 2), height = Int(size.height * 2)
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: kind), let buffer = view.queue.makeCommandBuffer() else { return nil }
        view.encode(into: texture, buffer, size, time)
        buffer.commit()
        buffer.waitUntilCompleted()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let data = context.data else { return nil }
        texture.getBytes(data, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return context.makeImage()
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Uniforms { float2 size; float time, value, x, heart, unit, radius, presence, broad, clear; int look, count; };
    struct Point { float4 at [[position]]; float2 uv; };

    vertex Point corner(uint i [[vertex_id]]) {
        float2 p = float2(i & 1, i >> 1);
        return { float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1), p };
    }

    float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
    }
    float fbm(float2 p) {
        float sum = 0, part = 0.5;
        for (int i = 0; i < 5; i++) { sum += part * noise(p); p = float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.3; part *= 0.5; }
        return sum;
    }

    // MARK: the horizon

    float3 palette(int row, float v) {
        // Night, moonlight, the calm at the heart, dawn, gold, full light.
        const float keys[6] = { 0, 3, 4, 6, 8, 10 };
        const float3 colors[3][6] = {
            { float3(.014,.020,.060), float3(.028,.050,.130), float3(.090,.140,.290), float3(.150,.190,.420), float3(.170,.300,.580), float3(.220,.470,.780) },
            { float3(.026,.046,.120), float3(.065,.120,.250), float3(.330,.330,.500), float3(.600,.370,.520), float3(.880,.520,.500), float3(.980,.720,.560) },
            { float3(.040,.075,.165), float3(.140,.230,.370), float3(.700,.580,.620), float3(1.00,.640,.490), float3(1.00,.760,.460), float3(1.00,.900,.620) } };
        for (int i = 0; i < 5; i++)
            if (v <= keys[i + 1]) return mix(colors[row][i], colors[row][i + 1], smoothstep(keys[i], keys[i + 1], v));
        return colors[row][5];
    }
    float3 light(float v) {
        float3 moon = mix(float3(.50,.46,1.0), float3(.55,.74,1.0), saturate(v / 3)), calm = float3(.80,1.0,.86);
        float3 sun = mix(float3(1.0,.72,.50), float3(1.0,.87,.52), saturate((v - 5) / 5));
        return v < 4 ? mix(moon, calm, smoothstep(3.3, 4.0, v)) : mix(calm, sun, smoothstep(4.0, 4.8, v));
    }
    float3 air(float h, float v) {
        float3 c = mix(palette(2, v), palette(1, v), smoothstep(0.0, 0.42, h));
        return mix(c, palette(0, v), smoothstep(0.28, 1.0, h));
    }

    float3 horizon(float2 p, constant Uniforms &u) {
        float v = u.value, t = u.time, W = u.size.x, H = u.size.y;
        float above = smoothstep(3.7, 4.5, v), under = smoothstep(4.1, 3.1, v);
        float2 sun = float2(u.x, u.heart + (4 - v) * u.unit);
        float hy = u.heart + under * (1.4 * sin(p.x * 0.045 + t * 0.8) + 0.8 * sin(p.x * 0.11 - t * 1.3));
        float2 to = p - sun;
        float d = length(to), R = max(u.radius, 1.0), glowing = u.presence;
        float3 shine = light(v), c;

        if (p.y < hy) {
            float h = saturate(1 - p.y / u.heart);
            c = air(h, v);
            // Stars, few at the heart, many at night.
            float2 cell = floor(p / 11);
            float pick = hash(cell);
            if (pick > 0.87) {
                float2 at = (cell + 0.2 + 0.6 * float2(hash(cell + 3.1), hash(cell + 8.7))) * 11;
                float size = 0.45 + 0.75 * hash(cell + 5.5), twinkle = 0.65 + 0.35 * sin(t * (0.7 + 2 * pick) + pick * 90);
                c += float3(.85,.92,1) * smoothstep(size + 0.6, size - 0.4, length(p - at)) * twinkle * smoothstep(4.9, 2.8, v) * smoothstep(0.02, 0.35, h) * 0.9;
            }
            // The light in the air: around the sun and along the horizon.
            float near = above * glowing;
            c = mix(c, shine, saturate(near * (0.62 * exp(-max(d - R, 0.0) / 20) + 0.42 * exp(-d / 88))));
            c += shine * near * 0.20 * exp(-(u.heart - p.y) / 34) * exp(-abs(to.x) / 120);
            // Two veils of cloud, lit from the sun's side.
            float2 q = float2(p.x * 0.0085 + t * 0.0055, p.y * 0.034 + 2.0);
            float veil = fbm(q + 0.7 * fbm(q * 1.7 + t * 0.008));
            float thick = smoothstep(0.44, 0.76, veil) * smoothstep(0.03, 0.20, h) * smoothstep(1.05, 0.62, h);
            float3 lit = mix(palette(1, v) * 0.80 + palette(0, v) * 0.18, mix(palette(2, v), shine, 0.45) * 1.06, saturate(exp(-d / 170) * above + 0.18 * above));
            c = mix(c, lit, thick * mix(0.30, 0.62, above));
            float2 r = float2(p.x * 0.016 - t * 0.008, p.y * 0.085 + 9.0);
            float thin = smoothstep(0.50, 0.78, fbm(r)) * smoothstep(0.02, 0.10, h) * smoothstep(0.55, 0.20, h);
            c = mix(c, palette(2, v) * 1.05 + shine * 0.10 * above, thin * 0.42 * mix(0.35, 1.0, above));
            // Far shores, open where the sun comes up.
            float bay = smoothstep(34, 120, abs(p.x - u.x));
            float far = (5 + 26 * fbm(float2(p.x * 0.017 + 4.0, 1.3))) * bay, close = (1 + 15 * fbm(float2(p.x * 0.030 + 11.0, 5.1))) * bay;
            float rise = u.heart - p.y;
            c = mix(c, mix(palette(2, v), palette(1, v), 0.62) * 0.78, smoothstep(far + 0.7, far - 0.7, rise) * 0.72);
            c = mix(c, mix(palette(1, v), palette(0, v), 0.50) * 0.62, smoothstep(close + 0.6, close - 0.6, rise) * 0.88);
        } else {
            float down = p.y - hy, k = saturate(down / (H - u.heart));
            // Seen from above: the sky on moving water.
            float z = 1 / (k + 0.05);
            float2 sea = float2((p.x - W * 0.5) * z * 0.010, z * 1.9 + t * 0.32);
            float swell = fbm(float2(sea.x * 1.1, sea.y * 2.6)) - 0.48, chop = noise(float2(sea.x * 5.0 + t * 0.2, sea.y * 8.0)) - 0.5;
            float bend = swell * 0.9 + chop * 0.35;
            float3 top = air(saturate(k * 0.95 + bend * (0.10 + 0.55 * k)), v) * mix(0.80, 0.34, k) + float3(.004,.020,.032);
            top *= 0.90 + 0.55 * bend;
            float reach = 13 + down * 0.30, side = (p.x - u.x + bend * 34 * k) / reach;
            float path = exp(-side * side), zoom = 1 / (k + 0.17);
            float2 ripple = float2((p.x - W * 0.5) * zoom * 0.036, zoom * 25.0 + t * 1.5);
            float crest = 0.62 * noise(ripple) + 0.38 * noise(ripple * float2(2.3, 2.1) + float2(t * 0.6, 3.0)) + 0.16 * swell;
            float spark = smoothstep(0.46, 0.84, crest + 0.09 * path);
            float3 bright = mix(shine, float3(1.0), 0.25 * spark);
            top = mix(top, bright, saturate(path * (0.16 + 1.05 * spark) * mix(1.0, 0.34, smoothstep(0.0, 1.0, k)) * above * glowing));
            top += shine * 0.10 * exp(-down / 10) * above;
            // Seen from the side: the depth, with light coming down into it.
            float3 deep = mix(float3(.045,.185,.275), float3(.018,.062,.155), smoothstep(0.0, 0.45, k));
            deep = mix(deep, float3(.010,.014,.055), smoothstep(0.35, 1.0, k));
            float slant = (p.x - W * 0.35 + down * 0.42);
            float rays = noise(float2(slant * 0.050 + t * 0.10, 2.0 + t * 0.05)) * noise(float2(slant * 0.115 - t * 0.13, 7.0));
            deep += float3(.20,.52,.62) * smoothstep(0.18, 0.75, rays) * exp(-down / 95) * 0.42;
            float net = noise(float2(p.x * 0.055 + t * 0.35, t * 0.3)) * exp(-down / 7);
            deep += float3(.35,.75,.80) * net * 0.40;
            float water = under * glowing;
            deep += shine * water * (0.40 * exp(-d / 26) + 0.30 * exp(-d / 80)) * (0.88 + 0.24 * noise(p * 0.030 + float2(0, t * 0.25)));
            for (int i = 0; i < 2; i++) {
                float grid = i == 0 ? 23.0 : 15.0;
                float2 drift = float2(3 * sin(t * 0.3 + i), t * (i == 0 ? 4.0 : 2.4)), place = p + drift + i * 40, box = floor(place / grid);
                float2 seed = float2(hash(box + 1.7), hash(box + 6.2));
                float mote = smoothstep(1.5 - 0.4 * i, 0.1, length(place - (box + 0.2 + 0.6 * seed) * grid)) * step(0.62, hash(box + 9.4));
                deep += shine * mote * (0.10 + 0.55 * exp(-d / 85)) * (0.7 + 0.3 * sin(t + seed.x * 20));
            }
            c = mix(top, deep, under);
        }

        // The sun, the pearl at the heart, the moon under water.
        if (u.radius > 0) {
            float2 seen = to;
            bool sunk = p.y > hy && v > 3.4;
            if (sunk) seen.x += (sin(p.y * 0.42 - t * 1.9) + 0.6 * sin(p.y * 0.23 + t * 1.2)) * mix(0.7, 1.5, above) * saturate((p.y - hy) / 14);
            float e = length(seen), inside = smoothstep(R + 0.8, R - 0.8, e), rim = saturate(e / R);
            float3 heart = mix(float3(1.0), float3(1.0,.995,.955), above);
            float3 disc = mix(heart, mix(shine, float3(1.0,.93,.66), 0.45 * above), pow(rim, 3.2) * 0.85);
            float night = smoothstep(3.6, 2.8, v);
            float3 pearl = mix(float3(.94,.96,1.0), shine, 0.20 + 0.62 * pow(rim, 1.8)) * (0.93 + 0.16 * fbm(seen * 0.075 + 3.0));
            pearl *= 0.86 + 0.22 * saturate(0.5 - dot(seen, float2(0.55, 0.75)) / (2 * R));
            disc = mix(disc, pearl, night);
            float whole = sunk ? mix(0.62, 1.0, night) : 1.0;
            c = mix(c, mix(shine, float3(1), 0.30), 0.46 * exp(-max(e - R, 0.0) / 5.5) * (1 - inside) * glowing);
            c = mix(c, disc, inside * whole * mix(0.55, 1.0, saturate(glowing)));
        }

        // The heart's line.
        float line = abs(p.y - hy), across = mix(0.30, 1.0, smoothstep(0.0, W * 0.9, p.x));
        c = mix(c, float3(.36,.96,.62), (0.72 * smoothstep(1.3, 0.2, line) + 0.10 * exp(-line / 5)) * across);
        return c;
    }

    // MARK: the flame

    void burning(float v, thread float3 &outer, thread float3 &middle, thread float3 &inner) {
        float up = saturate((v - 4) / 6), green = 1 - smoothstep(0.25, 0.80, abs(v - 4));
        bool cold = v < 4;
        outer = cold ? float3(.33,.31,1.0) : mix(float3(1.0,.44,.20), float3(1.0,.56,.20), up);
        middle = cold ? float3(.40,.61,1.0) : mix(float3(1.0,.70,.27), float3(1.0,.78,.34), up);
        inner = cold ? float3(.86,.93,1.0) : float3(1.0,.965,.80);
        outer = mix(outer, float3(.10,.66,.40), green);
        middle = mix(middle, float3(.34,.92,.57), green);
        inner = mix(inner, float3(.93,1.0,.94), green);
    }

    // How far outside one tongue of fire a point is; q is its height in it.
    float tongue(float2 p, float2 foot, float h, float w, float lean, float seed, float t, thread float &q) {
        q = (foot.y - p.y) / h;
        if (q < 0) return length(p - foot);
        float s = saturate(q), curl = s * s;
        float live = min(1.0, h / 60);
        float sway = 0.42 * lean + live * (0.24 * sin(t * 1.9 - s * 3.4 + seed) + 0.62 * (noise(float2(seed * 3 + t * 0.7, s * 2.2 - t * 1.5)) - 0.5));
        float middle = foot.x + w * curl * sway;
        float shape = pow(s, 0.45) * pow(1 - s, 1.00) * 2.33;
        float lick = 1 + live * s * 0.55 * (noise(float2(p.x * 0.045 + seed * 5, p.y * 0.040 + t * 2.1)) - 0.5);
        // Past the tip, round about it.
        if (q > 1) return length(float2(p.x - middle, (q - 1) * h));
        return abs(p.x - middle) - w * shape * lick;
    }

    // One fire laid over what is behind it.
    float3 fire(float3 behind, float2 p, float4 f, float broad, float t, float presence, float seed) {
        float2 foot = f.xy;
        float v = f.w, h = max(f.z, 3.0);
        h *= 1 + 0.012 * sin(t * 6.3 + seed) + 0.035 * (noise(float2(t * 2.3, seed)) - 0.5);
        float w = min(min(h * 0.32, 13 + h * 0.140), broad);
        if (abs(p.x - foot.x) > w * 3.4 + 26 || p.y < foot.y - h * 1.35 - 26 || p.y > foot.y + 44) return behind;
        float3 outer, middle, inner;
        burning(v, outer, middle, inner);
        // A slim fire standing among others keeps its softness and its glow to itself.
        float body = min(h, w * 5.6);
        float q, soft = body * 0.040 + 0.7;
        float a = tongue(p, foot, h, w, 0.36, seed, t, q);
        float fade = smoothstep(44.0, 6.0, p.y - foot.y) * smoothstep(w * 3.4 + 26, w * 2.0, abs(p.x - foot.x)) * smoothstep(h * 1.35 + 26, h * 1.05, foot.y - p.y);
        float3 c = behind + outer * presence * fade * (0.34 * exp(-max(a, 0.0) / (body * 0.055 + 2.0)) + 0.13 * exp(-max(a, 0.0) / (body * 0.16 + 3.5)));
        float cover = smoothstep(soft, -soft * 1.4, a) * smoothstep(1.04, 0.70, q) ;
        float3 skin = mix(middle, outer, smoothstep(0.02, 0.52, q));
        c = mix(c, skin, cover * presence * mix(1.0, 0.82, smoothstep(0.5, 1.0, q)));
        float b = tongue(p, foot, h * 0.76, w * 0.72, -0.34, seed + 1.9, t * 1.08, q);
        c = mix(c, mix(inner, middle, smoothstep(0.0, 0.52, q)), smoothstep(soft * 1.2, -soft * 1.9, b) * smoothstep(1.02, 0.55, q) * presence);
        float e = tongue(p, foot, h * 0.50, w * 0.47, 0.20, seed + 4.1, t * 1.2, q);
        c = mix(c, inner, smoothstep(soft * 1.2, -soft * 1.8, e) * smoothstep(1.0, 0.42, q) * presence);
        return c;
    }

    float3 flames(float2 p, constant Uniforms &u, constant float4 *f) {
        float v = u.value, t = u.time;
        float3 outer, middle, inner;
        burning(v, outer, middle, inner);
        float high = saturate(p.y / u.size.y);
        float3 c = mix(float3(.034,.031,.052), float3(.078,.058,.082), high);
        if (u.count < 1) return c;
        float4 main = f[0];
        bool alone = u.radius > 0;
        if (alone) {
            // The room around the fire, breathing with it, a little smoke in it.
            float breath = 0.94 + 0.12 * noise(float2(t * 1.7, 4.0));
            float2 from = (p - float2(main.x, main.y - main.z * 0.42)) / float2(1.0, 1.12);
            float strength = (0.105 + 0.014 * v) * breath * u.presence;
            float away = length(from) / (52 + main.z * 0.30);
            c += outer * outer * strength * 1.25 * exp(-away * away * 0.55) + outer * strength * 0.22 * exp(-away);
            float smoke = fbm(float2(p.x * 0.013, p.y * 0.013 + t * 0.07));
            c += outer * smoke * 0.055 * strength * 4 * exp(-abs(p.x - main.x) / 95);
        }
        // The heart's line, behind the fire.
        float line = abs(p.y - u.heart), across = mix(0.22, 1.0, smoothstep(0.0, u.size.x * 0.9, p.x));
        c = mix(c, float3(.30,.90,.56), (0.80 * smoothstep(1.25, 0.2, line) + 0.13 * exp(-line / 6)) * across);
        if (alone) {
            // What it stands on: dark glass, warm under it.
            float2 g = (p - float2(main.x, main.y + 3)) / float2(40 + main.z * 0.16, 6);
            c += middle * 0.34 * exp(-dot(g, g)) * u.presence;
            if (p.y > main.y && p.y < main.y + 46) {
                float3 mirror = fire(float3(0), float2(p.x + 1.5 * sin(p.y * 0.8 + t * 2), main.y - (p.y - main.y) * 1.5), main, 200, t, u.presence, 0);
                c += mirror * 0.20 * exp(-(p.y - main.y) / 13) * smoothstep(46.0, 24.0, p.y - main.y);
            }
        }
        for (int i = 0; i < min(u.count, 32); i++) c = fire(c, p, f[i], i == 0 && alone ? 200 : u.broad, t, i == 0 && alone ? u.presence : 1.0, i * 2.37);
        // Sparks: the higher, the more of them.
        if (alone && v > 4.6) {
            float many = saturate((v - 4.6) / 4.5);
            for (int i = 0; i < 18; i++) {
                float a = hash(float2(i, 2.3)), b = hash(float2(i, 7.9)), life = fract(t * (0.13 + 0.12 * a) + b);
                if (b > 0.25 + many) continue;
                float2 at = float2(main.x + (a - 0.5) * (34 + main.z * 0.34) * (0.45 + life) + 5 * sin(t * 1.6 + i * 2.0),
                                   main.y - main.z * (0.50 + 0.72 * life));
                float size = 0.7 + 1.1 * hash(float2(i, 4.4));
                c += mix(middle, inner, 0.35) * (smoothstep(size + 0.7, size - 0.5, length(p - at)) + 0.25 * exp(-length(p - at) / 3)) * sin(3.14159 * life) * 0.95;
            }
        }
        return c;
    }

    fragment float4 scene(Point in [[stage_in]], constant Uniforms &u [[buffer(0)]], constant float4 *f [[buffer(1)]]) {
        float2 p = in.uv * u.size;
        float3 c = u.look == 1 ? flames(p, u, f) : horizon(p, u);
        float2 e = in.uv - 0.5;
        c *= 1 - 0.30 * dot(e, e);
        // A grain finer than one step of colour: no bands in the soft skies.
        c += (hash(in.at.xy + fract(u.time) * 61) - 0.5) / 160;
        c = saturate(c);
        float glow = max(c.r, max(c.g, c.b));
        return float4(c, max(1 - u.clear, saturate(glow * (u.look == 1 ? 1.15 : 1.35))));
    }
    """
}
