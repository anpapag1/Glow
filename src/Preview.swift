// The live previews in the settings, drawn by the same shader as the real effect.
import AppKit
import Metal
import SwiftUI

/// Draws an effect on a small made-up screen.
@MainActor final class PreviewStage: ObservableObject {
    static let shared = PreviewStage()
    static let size = CGSize(width: 640, height: 380), pill = CGSize(width: 104, height: 19)
    static let pixels = (w: 512, h: 304)
    @Published private var renderer: LightRenderer?
    private var texture: MTLTexture?
    private var loading = false
    /// Whether the made-up screen has a notch: as this Mac does while the settings are open, and always in pictures for others.
    @Published var notched = true
    #if TOOLS
    private(set) var drawn = 0
    var posing = false                   // for a picture of the window, which has no eye for what Metal draws
    #else
    let posing = false
    #endif
    var device: MTLDevice? { renderer?.device }
    var ready: Bool { renderer != nil }

    func load() {
        guard renderer == nil, !loading else { return }
        loading = true
        look()
        DispatchQueue.global(qos: .userInitiated).async {
            let r = LightRenderer(format: .bgra8Unorm)
            DispatchQueue.main.async { MainActor.assumeIsolated { if SettingsWindow.shared.window != nil { self.adopt(r) } else { self.loading = false } } }
        }
    }

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if PreviewStage.shared.ready { PreviewStage.shared.look() } }
        }
    }

    private func look() {
        let now = IslandController.shared?.lightScreen.map(IslandController.hasNotch) ?? true
        if now != notched { notched = now }
    }

    func adopt(_ r: LightRenderer?) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Self.pixels.w, height: Self.pixels.h, mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared
        texture = r?.device.makeTexture(descriptor: d)
        renderer = r; loading = false
    }

    /// Gives back what the previews took, until the settings open again.
    func unload() { renderer = nil; texture = nil }

    /// Starts again with a graphics card that isn't stuck.
    func recover(_ reaction: LightScore.Reaction) {
        adopt(LightRenderer(format: .bgra8Unorm))
        if case .custom(let p, _) = reaction { DispatchQueue.main.async { Plugins.shared.heldUp(p, badly: true) } }
    }

    /// Draws a moment, or an empty screen.
    func draw(_ moment: (LightScore.Reaction, Double)?, look: Look, from: Float, into texture: MTLTexture) -> MTLCommandBuffer? {
        guard let renderer, let buffer = renderer.queue.makeCommandBuffer() else { return nil }
        guard let (reaction, t) = moment else {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = texture; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)      // left alone it is solid black
            buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
            return buffer
        }
        #if TOOLS
        drawn += 1
        #endif
        var u = LightUniforms()
        u.W = Float(Self.size.width); u.H = Float(Self.size.height)
        u.pillX = u.W / 2; u.pillW = Float(Self.pill.width); u.pillH = Float(Self.pill.height); u.pillR = 7
        u.notch = notched ? 1 : 0
        u.scale = Float(Self.pixels.w) / u.W
        let touch = Seam.right(of: Self.size)
        u.seamX = Float(touch.x); u.seamY = Float(touch.y); u.seamL = Float(touch.half)
        look.apply(to: &u); u.from = from
        if from == 1 { if case .screen = reaction {} else { let far = Seam.left(of: Self.size); u.side = 1; u.seamX = Float(far.x) } }
        if from == 2 { u.side = 2 }                              // up both sides, as on the real screen
        LightScore.apply(reaction, at: t, to: &u)
        var values: [Float] = [0]
        if case .custom(let p, _) = reaction { values = p.values(look) }
        renderer.encode(u, reaction, values, into: texture, buffer)
        return buffer
    }

    func image(_ reaction: LightScore.Reaction, at t: Double, look: Look = Look(), from: Float = 0) -> CGImage? {
        guard let texture, let buffer = draw((reaction, t), look: look, from: from, into: texture) else { return nil }
        let done = DispatchSemaphore(value: 0)
        buffer.addCompletedHandler { _ in done.signal() }
        buffer.commit()
        // A plugin that never ends mustn't take the settings with it.
        guard done.wait(timeout: .now() + 1) == .success, buffer.status == .completed else {
            recover(reaction)
            return nil
        }
        let row = Self.pixels.w * 4
        // Memory of its own and not the heap's: dragging a slider makes dozens a second, which would leave the heap full of holes long after the settings close.
        let size = row * Self.pixels.h
        guard let page = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0), page != MAP_FAILED else { return nil }
        texture.getBytes(page, bytesPerRow: row, from: MTLRegionMake2D(0, 0, Self.pixels.w, Self.pixels.h), mipmapLevel: 0)
        guard let provider = CGDataProvider(dataInfo: nil, data: page, size: size, releaseData: { _, p, n in munmap(UnsafeMutableRawPointer(mutating: p), n) }) else { munmap(page, size); return nil }
        return CGImage(width: Self.pixels.w, height: Self.pixels.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.displayP3)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// A moving preview. Metal draws straight into it, because a new picture for SwiftUI sixty times a second
/// would have it lay out the whole window each time, and that takes a whole processor core.
private struct Moving: NSViewRepresentable {
    let effect: Effect, look: Look, from: Float
    var calm = false                     // one of many on the page
    func makeNSView(context: Context) -> Stage { let s = Stage(effect, look, from); s.calm = calm; return s }
    func updateNSView(_ v: Stage, context: Context) { if v.effect.id != effect.id { v.restart() }; v.calm = calm; v.effect = effect; v.look = look; v.from = from }

    final class Stage: NSView {
        var effect: Effect, look: Look, from: Float
        var calm = false { didSet { if calm != oldValue { link?.preferredFrameRateRange = rate } } }
        private var rate: CAFrameRateRange { calm ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) }
        private var began = CACurrentMediaTime()
        private var link: CADisplayLink?, watching: NSObjectProtocol?
        private var sent: CFTimeInterval?, turn = 0, blank = false        // when the frame still being drawn was sent

        init(_ effect: Effect, _ look: Look, _ from: Float) {
            self.effect = effect; self.look = look; self.from = from
            super.init(frame: .zero)
            wantsLayer = true
        }
        required init?(coder: NSCoder) { nil }

        override func makeBackingLayer() -> CALayer {
            let l = CAMetalLayer(), size = PreviewStage.pixels
            l.pixelFormat = .bgra8Unorm; l.colorspace = CGColorSpace(name: CGColorSpace.displayP3)
            l.isOpaque = false; l.framebufferOnly = true; l.maximumDrawableCount = 2
            l.drawableSize = CGSize(width: size.w, height: size.h)
            return l
        }
        func restart() { began = CACurrentMediaTime() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }           // the card under it takes the clicks

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            link?.invalidate(); link = nil
            if let watching { NotificationCenter.default.removeObserver(watching) }
            watching = nil
            guard let window else { return }
            let l = displayLink(target: self, selector: #selector(tick))
            l.preferredFrameRateRange = rate
            l.add(to: .main, forMode: .common)
            link = l
            // Behind another window nothing needs to move.
            watching = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { self.link?.isPaused = self.window?.occlusionState.contains(.visible) != true } }
            }
        }

        @objc private func tick() {
            let stage = PreviewStage.shared, now = CACurrentMediaTime()
            guard let device = stage.device, let layer = layer as? CAMetalLayer else { return }
            let time = (now - began) * LightScore.pace(effect.into, look.speed), moment = effect.moment(at: time)
            if let sent {                                                // one at a time, and never wait for it here
                if now - sent > 1 { self.sent = nil; turn += 1; stage.recover(moment?.0 ?? effect.into) }
                return
            }
            // Waking up starts from a dark screen; it fades to it rather than going black at once.
            let shown = effect.into.isWake ? Float(min(time.truncatingRemainder(dividingBy: effect.loop) / 0.3, 1)) : 1
            if layer.opacity != shown { CATransaction.begin(); CATransaction.setDisableActions(true); layer.opacity = shown; CATransaction.commit() }
            if moment == nil, blank { return }
            layer.device = device
            guard let drawable = layer.nextDrawable(), let buffer = stage.draw(moment, look: look, from: from, into: drawable.texture) else { return }
            blank = moment == nil
            sent = now; turn += 1
            let mine = turn, reaction = moment?.0
            buffer.addCompletedHandler { b in
                let failed = b.status == .error
                DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in
                    guard let self, self.turn == mine else { return }
                    self.sent = nil
                    if failed, let reaction { PreviewStage.shared.recover(reaction) }
                } }
            }
            buffer.present(drawable)
            buffer.commit()
        }
    }
}

/// A little Mac screen with the effect on it. Still until `playing`.
struct EffectPreview: View {
    let effect: Effect
    let playing: Bool
    var plain = false                    // as it comes, not as it has been set
    var scene: Scene?                    // one state of a trigger, in place of all that
    var calm = false
    @ObservedObject private var stage = PreviewStage.shared
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("intensity") private var intensity = 1.0          // redraws the still picture as the slider moves

    var body: some View {
        let e = scene?.effect ?? (plain ? effect : effect.shown), look = scene?.look ?? (plain ? Look() : looks[effect.id].worn(by: effect.id))
        let from: Float = scene?.from ?? (effect.id == Displays.key ? 1 : e.into.isWake || effect.id.hasPrefix("rule:") || (Effect.card(effect.id) != nil && !LightScore.hasCable(effect.id)) ? 2 : 0)
        return ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.23), Color(red: 0.17, green: 0.11, blue: 0.24), Color(red: 0.08, green: 0.06, blue: 0.13)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if playing, !still, !stage.posing {
                if stage.ready { Moving(effect: e, look: look, from: from, calm: calm) }
            } else if let image = stage.image(e.into, at: e.poster, look: look, from: from) {
                Image(decorative: image, scale: 1).resizable().id(intensity)
            }
            if stage.notched { GeometryReader { g in
                let k = g.size.width / PreviewStage.size.width
                UnevenRoundedRectangle(bottomLeadingRadius: 7 * k, bottomTrailingRadius: 7 * k)
                    .fill(.black)
                    .frame(width: PreviewStage.pill.width * k, height: PreviewStage.pill.height * k)
                    .frame(maxWidth: .infinity)
            } }
        }
        .aspectRatio(PreviewStage.size.width / PreviewStage.size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
