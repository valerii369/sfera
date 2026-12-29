// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Sfera Guro

import AppKit
import Metal
import QuartzCore

/// What Jarvis tells of its voice in `bridge/voice.json`: whether it speaks,
/// since when, and how loud each moment of the phrase is. The whole phrase
/// comes at once, so the light follows the sound without a message per beat.
struct JarvisSpeech: Equatable {
    enum State: String { case speaking, paused, waiting, idle }
    var state: State
    /// When the state began, and the second of the phrase it began from.
    var at: TimeInterval
    var from: Double = 0
    var step: Double = 0.05
    var levels: [Double] = []

    /// The light between phrases, while Jarvis is still in the talk.
    static let hush = 0.12
    /// Silence this long means the talk is over, or Jarvis is gone.
    static let patience: TimeInterval = 12
    /// A phrase whose loudness is not known: an even light, until the next
    /// word from Jarvis or for this long.
    static let unknown = 0.5, unknownLimit: TimeInterval = 60
    static let sizeLimit = 256 * 1024

    /// Nil for anything malformed: the file is another program's.
    static func parse(_ data: Data) -> JarvisSpeech? {
        guard data.count <= sizeLimit, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let state = (json["state"] as? String).flatMap(State.init),
              let at = (json["at"] as? NSNumber)?.doubleValue, at.isFinite else { return nil }
        var speech = JarvisSpeech(state: state, at: at)
        if let from = (json["from"] as? NSNumber)?.doubleValue, from.isFinite { speech.from = max(0, from) }
        if let step = (json["step"] as? NSNumber)?.doubleValue, step.isFinite { speech.step = min(max(step, 0.01), 1) }
        speech.levels = (json["levels"] as? [NSNumber] ?? []).map { min(max($0.doubleValue / 100, 0), 1) }
        return speech
    }

    /// How loud it is at `now`, 0…1, or nil when there is nothing to light.
    func loudness(at now: TimeInterval) -> Double? {
        let passed = now - at
        // A clock set back, or a file from another day.
        guard passed > -5 else { return nil }
        switch state {
        case .idle: return nil
        case .paused, .waiting: return passed < Self.patience ? Self.hush : nil
        case .speaking where levels.isEmpty:
            return passed < Self.unknownLimit ? Self.unknown : nil
        case .speaking:
            let time = max(0, passed) + from, length = Double(levels.count) * step
            guard time < length else { return time < length + Self.patience ? Self.hush : nil }
            return Self.hush + (1 - Self.hush) * levels[min(Int(time / step), levels.count - 1)]
        }
    }

    /// What it says of itself at `now`: the state and the loudness, or nil
    /// when the talk is over. A phrase that has ended is no longer spoken.
    func voice(at now: TimeInterval) -> (state: State, level: Double)? {
        guard let level = loudness(at: now) else { return nil }
        let over = state == .speaking && !levels.isEmpty && max(0, now - at) + from >= Double(levels.count) * step
        return (over ? .idle : state, over ? 0 : level)
    }

    /// A phrase made up for the settings' «Показать».
    static func sample(at now: TimeInterval) -> JarvisSpeech {
        let levels = (0..<110).map { index -> Double in
            let t = Double(index) * 0.05
            if (2.1..<2.5).contains(t) || (3.8..<4.1).contains(t) { return 0.05 }
            return 0.55 + 0.27 * sin(t * 11) * sin(t * 2.3 + 1) + 0.18 * sin(t * 6.1)
        }
        return JarvisSpeech(state: .speaking, at: now, levels: levels)
    }
}

/// How the light looks, as chosen in the settings.
struct JarvisGlowStyle: Equatable {
    enum Look: Int, CaseIterable { case aura, rim, ice, island }
    enum Width: Int, CaseIterable { case thin, medium, wide }
    var look = Look.aura, width = Width.medium, brightness = 1.0, voice = true
    /// In Pro XDR the light starts under the black bar, around the pill.
    var belowBar = false

    static func current(_ defaults: UserDefaults = .standard) -> JarvisGlowStyle {
        JarvisGlowStyle(look: Look(rawValue: defaults.integer(forKey: DefaultsKey.jarvisGlowLook)) ?? .aura,
                        width: Width(rawValue: defaults.object(forKey: DefaultsKey.jarvisGlowWidth) as? Int ?? 1) ?? .medium,
                        brightness: min(max(defaults.object(forKey: DefaultsKey.jarvisGlowBrightness) as? Double ?? 1, 0.2), 1),
                        voice: defaults.object(forKey: DefaultsKey.jarvisGlowVoice) as? Bool ?? true,
                        belowBar: defaults.bool(forKey: DefaultsKey.jarvisGlowBelowBar))
    }

    static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        JarvisBridge.isEnabled && (defaults.object(forKey: DefaultsKey.jarvisGlowOn) as? Bool ?? true)
    }
}

/// Lights the edge of the screen while Jarvis speaks. Nothing runs between
/// talks: the file's folder is watched, and the window, its clock and its
/// drawing exist only while there is light.
final class JarvisGlow {
    static let shared = JarvisGlow()

    private var watch: DispatchSourceFileSystemObject?
    private var seen: Date?
    private var speech: JarvisSpeech?
    private var sample: JarvisSpeech?
    private var window: NSWindow?
    private var canvas: JarvisGlowView?
    /// The frame asked for: the window's own may be rounded.
    private var placed = CGRect.zero
    private var wasOn = JarvisGlowStyle.isOn()
    /// Whoever else follows the voice: told as each word of it comes.
    private var followers: [UUID: () -> Void] = [:]

    private init() {
        let center = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            // Turned on in the middle of a phrase: join it.
            guard let self, JarvisGlowStyle.isOn() != self.wasOn else { return }
            self.wasOn.toggle()
            if self.wasOn { self.resume() }
        }
        // The clock of a sleeping screen stands still, and so would the light.
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.hide() }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.resume() }
    }

    private func resume() {
        read()
        if loudness() != nil { show() }
    }

    private static var file: URL? { JarvisBridge.folder?.appendingPathComponent("voice.json") }

    func start() {
        guard watch == nil, let folder = JarvisBridge.folder,
              PrivateFileStore.createDirectory(at: folder, container: folder) else { return }
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        // Jarvis puts the file in place whole, so the folder changes with it.
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self, let watch = self.watch else { return }
            if !watch.data.isDisjoint(with: [.delete, .rename]) {
                // The folder itself went: watch the one that takes its place.
                watch.cancel()
                self.watch = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.start() }
            }
            self.read()
        }
        source.setCancelHandler { close(descriptor) }
        watch = source
        source.resume()
        read()
    }

    private func read() {
        // Read with the light off too: the dashboard follows the voice by itself.
        guard JarvisBridge.isEnabled, let file = Self.file,
              let facts = try? FileManager.default.attributesOfItem(atPath: file.path),
              facts[.type] as? FileAttributeType == .typeRegular,
              let changed = facts[.modificationDate] as? Date, changed != seen,
              (facts[.size] as? Int ?? .max) <= JarvisSpeech.sizeLimit,
              let data = try? Data(contentsOf: file) else { return }
        seen = changed
        speech = JarvisSpeech.parse(data)
        if loudness() != nil { show() }
        followers.values.forEach { $0() }
    }

    /// The settings' «Показать»: works with the light turned off too.
    func preview() {
        sample = .sample(at: Date().timeIntervalSince1970)
        show()
        followers.values.forEach { $0() }
    }

    /// The voice now, whether the screen's edge lights with it or not.
    var voice: (state: JarvisSpeech.State, level: Double)? {
        let now = Date().timeIntervalSince1970
        if let sample, now - sample.at < Double(sample.levels.count) * sample.step { return sample.voice(at: now) }
        return JarvisBridge.isEnabled ? speech?.voice(at: now) : nil
    }

    func follow(_ act: @escaping () -> Void) -> UUID {
        let id = UUID()
        followers[id] = act
        return id
    }
    func forget(_ id: UUID) { followers[id] = nil }

    /// The loudness to draw now, nil to go dark.
    fileprivate func loudness() -> Double? {
        let now = Date().timeIntervalSince1970
        if let sample {
            if now - sample.at < Double(sample.levels.count) * sample.step { return sample.loudness(at: now) }
            self.sample = nil
        }
        return JarvisGlowStyle.isOn() ? speech?.loudness(at: now) : nil
    }

    /// While lit, follows the black bar and the screen as they change.
    private func follow() {
        guard let window else { return }
        show(on: window.screen)
    }

    private func show(on place: NSScreen? = nil) {
        guard let screen = place ?? NSScreen.main ?? NSScreen.screens.first else { return hide() }
        var frame = screen.frame
        let bar = JarvisGlowStyle.current().belowBar ? NotchService.shared.proXDRBarFrame : nil
        let below = bar.map { screen.frame.contains($0) } ?? false
        if below, let bar { frame.size.height -= bar.height }
        // Still lit, and where it should be; or moved, and lit as it was.
        if window != nil, placed == frame { return }
        let before = canvas
        hide()
        guard let canvas = JarvisGlowView(size: frame.size) else { return }
        if let before { canvas.carryOn(from: before) }
        if below {
            canvas.pill = {
                guard let pill = NotchService.shared.islandFrame, frame.intersects(pill) else { return .none }
                return .pill(CGRect(x: pill.minX - frame.minX, y: frame.maxY - pill.maxY, width: pill.width, height: pill.height))
            }
        }
        canvas.island = screen.auxiliaryTopLeftArea.map { screen.frame.width - $0.width - (screen.auxiliaryTopRightArea?.width ?? $0.width) } ?? 200
        canvas.loudness = { [weak self] in self?.loudness() }
        canvas.dark = { [weak self] in self?.hide() }
        canvas.follow = { [weak self] in self?.follow() }
        let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        // Over the windows and the menu bar, under the island.
        window.level = NSWindow.Level(rawValue: NotchPanel.normalLevel.rawValue - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.setAccessibilityElement(false)
        window.contentView = canvas
        window.setFrame(frame, display: false)
        window.orderFrontRegardless()
        canvas.run()
        self.window = window
        self.canvas = canvas
        placed = frame
    }

    private func hide() {
        canvas?.stop()
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
        canvas = nil
    }
}

/// Draws the light with one small shader, at a point per pixel: the light is
/// soft, and the finer grid would cost four times as much for nothing.
final class JarvisGlowView: NSView {
    var loudness: () -> Double? = { nil }
    var dark: () -> Void = {}
    /// Asked twice a second whether the light is still in its place.
    var follow: () -> Void = {}
    /// The island's width, for the light that flows from it.
    var island: CGFloat = 200
    /// Where the island is under the black bar, from the view's top left.
    enum Island { case camera, none, pill(CGRect) }
    var pill: () -> Island = { .camera }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let metal = CAMetalLayer()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var time = 0.0
    private var level = 0.0
    private var presence = 0.0
    private var followed: CFTimeInterval = 0

    private struct Uniforms {
        var size: SIMD2<Float>
        var time: Float, loud: Float, alpha: Float, width: Float, island: Float
        var look: Int32
        /// The pill's centre and half size; a zero height is the camera, below zero nothing.
        var pill: SIMD4<Float>
    }

    /// Compiled once; nil when the Mac cannot draw it.
    private static let drawing: (MTLDevice, MTLCommandQueue, MTLRenderPipelineState)? = {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: shader, options: nil) else { return nil }
        let pass = MTLRenderPipelineDescriptor()
        pass.vertexFunction = library.makeFunction(name: "corner")
        pass.fragmentFunction = library.makeFunction(name: "glow")
        pass.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: pass) else { return nil }
        return (device, queue, pipeline)
    }()

    init?(size: CGSize) {
        guard let (device, queue, pipeline) = Self.drawing else { return nil }
        self.queue = queue
        self.pipeline = pipeline
        super.init(frame: NSRect(origin: .zero, size: size))
        metal.device = device
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.isOpaque = false
        metal.contentsScale = 1
        metal.drawableSize = size
        metal.maximumDrawableCount = 2
        layer = metal
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func run() {
        // The link keeps its target alive; stop() lets go of both.
        let link = displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func carryOn(from other: JarvisGlowView) {
        (time, level, presence) = (other.time, other.level, other.presence)
    }

    @objc private func tick(_ link: CADisplayLink) {
        if link.timestamp - followed > 0.5 {
            followed = link.timestamp
            follow()
            // Moved: another view draws from here on.
            if self.link == nil { return }
        }
        let now = link.timestamp, step = last == 0 ? 1.0 / 60 : min(max(now - last, 0), 0.1)
        last = now
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let style = JarvisGlowStyle.current()
        time += still ? step * 0.12 : step
        let heard = loudness()
        // Light comes quickly, and leaves slowly.
        presence += ((heard == nil ? 0 : 1) - presence) * (1 - exp(-step / (heard == nil ? 0.28 : 0.14)))
        let calm = 0.5 + (still ? 0 : 0.14 * sin(time * 1.9))
        let target = heard.map { style.voice && !still ? $0 : calm } ?? 0
        level += (target - level) * (1 - exp(-step / (target > level ? 0.055 : 0.19)))
        if heard == nil, presence < 0.01 { return dark() }
        draw(style)
    }

    private func draw(_ style: JarvisGlowStyle) {
        guard let drawable = metal.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = uniforms(style)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private func uniforms(_ style: JarvisGlowStyle) -> Uniforms {
        let place: SIMD4<Float>
        switch pill() {
        case .camera: place = .zero
        case .none: place = SIMD4(0, 0, 0, -1)
        case .pill(let rect): place = SIMD4(Float(rect.midX), Float(rect.midY), Float(rect.width / 2), Float(rect.height / 2))
        }
        return Uniforms(size: SIMD2(Float(bounds.width), Float(bounds.height)), time: Float(time), loud: Float(level),
                 alpha: Float(presence * style.brightness), width: (style.look == .rim ? [0.55, 1, 2] : [0.6, 1, 1.5])[style.width.rawValue],
                 island: Float(island), look: Int32(style.look.rawValue), pill: place)
    }

    /// One moment of the light as a picture, to look at it without a screen.
    static func still(_ size: CGSize, style: JarvisGlowStyle, time: Double, loud: Double, island: CGFloat = 208, pill: Island = .camera) -> CGImage? {
        guard let view = JarvisGlowView(size: size), let device = view.metal.device else { return nil }
        view.time = time; view.level = loud; view.presence = 1; view.island = island; view.pill = { pill }
        let width = Int(size.width), height = Int(size.height)
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: kind), let buffer = view.queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var uniforms = view.uniforms(style)
        encoder.setRenderPipelineState(view.pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let data = context.data else { return nil }
        texture.getBytes(data, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return context.makeImage()
    }

    /// Soft bands along the edge, their inner line waving, colours going round
    /// both ways.
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Uniforms { float2 size; float time, loud, alpha, width, island; int look; float4 pill; };
    struct Point { float4 at [[position]]; };
    vertex Point corner(uint i [[vertex_id]]) {
        return { float4(float2(i & 1, i >> 1) * 2 - 1, 0, 1) };
    }
    constant float3 warm[8] = { float3(.31,.55,1), float3(.545,.361,.965), float3(.902,.294,.847), float3(1,.361,.478),
                                float3(1,.624,.271), float3(.902,.294,.847), float3(.427,.482,1), float3(.231,.788,.961) };
    constant float3 cold[8] = { float3(.216,.835,1), float3(.298,.553,1), float3(.608,.91,1), float3(.184,.482,1),
                                float3(.322,.941,.878), float3(.298,.553,1), float3(.722,.941,1), float3(.25,.7,1) };
    float3 hue(float turn, bool ice) {
        float at = fract(turn) * 8, part = smoothstep(0.0, 1.0, fract(at));
        int one = int(at) % 8, two = (one + 1) % 8;
        return ice ? mix(cold[one], cold[two], part) : mix(warm[one], warm[two], part);
    }
    float wave(float a, float t) { return .5 * sin(5 * a + t * 1.3) + .3 * sin(9 * a - t * 1.9) + .2 * sin(14 * a + t * 2.6); }
    float band(float d, float depth, float blur) { return 1 / (1 + exp((d - depth) / (blur * .6))); }
    void lay(thread float4 &under, float3 color, float alpha) {
        under = float4(color * alpha, alpha) + under * (1 - alpha);
    }
    fragment float4 glow(Point in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 half_ = u.size / 2, p = in.at.xy - half_;
        float w = u.width, L = u.loud;
        // The distance in from the edge. The two sides melt into each other
        // near a corner, so a wide band turns there without a crease.
        float2 in_ = half_ - abs(p);
        float melt = u.look == 1 ? min(8 + 48 * w, 70.0) : 60 + 90 * w, h = max(melt - abs(in_.x - in_.y), 0.0) / melt;
        float soft = min(in_.x, in_.y) - h * h * melt * .25;
        if (soft > 330 * w) return float4(0);
        bool ice = u.look == 2, rim = u.look == 1;
        float a = atan2(p.y / half_.y, p.x / half_.x), turn = a / (2 * M_PI_F);
        float3 one = hue(turn - u.time * .105, ice), two = hue(-turn - u.time * .075 + .37, ice);
        float4 c = float4(0);
        if (rim) {
            lay(c, one, band(soft, (7 + 9 * L) * w * (1 + .4 * wave(a, u.time)), 9 * w) * (.5 + .4 * L));
        } else {
            lay(c, one, band(soft, (22 + 34 * L) * w * (1 + .55 * wave(a, u.time)), 30 * w) * (.5 + .38 * L));
            lay(c, two, band(soft, (9 + 15 * L) * w * (1 + .6 * wave(a, u.time * 1.2 + 2)), 11 * w) * (.6 + .35 * L));
        }
        if (u.look == 3) {
            // From the island: even along the top and into the sides, then
            // running down them, gone by the bottom. A corner, lit from two
            // sides, is held back to match, most when the light is low.
            c *= .76 * (1 - smoothstep(.12, 1.0, in.at.y / u.size.y)) * (1 - max(.36 - .4 * L, .06) * smoothstep(0.0, 1.0, h));
            float2 n = float2(abs(p.x), in.at.y) - float2(u.island / 2 + 8 * L, 34 + 10 * L);
            float corner_ = 0;
            if (u.pill.w > 0) {
                corner_ = min(u.pill.w, 28.0);
                n = abs(in.at.xy - u.pill.xy) - (u.pill.zw - corner_);
            }
            float out = length(max(n, 0)) + min(max(n.x, n.y), 0.0) - corner_;
            if (u.pill.w >= 0) lay(c, one, band(out, 2 + 6 * L, (9 + 7 * L) * w) * (.36 + .32 * L));
        }
        // A grain too fine to see, so the fade has no steps.
        float grain = fract(sin(dot(in.at.xy, float2(12.9898, 78.233))) * 43758.5453) - .5;
        c *= u.alpha;
        return clamp(c + grain / 255 * step(.002, c.a), 0, 1);
    }
    """
}
