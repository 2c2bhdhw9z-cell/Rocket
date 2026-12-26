import Metal
import QuartzCore
import SwiftUI

/// Whether the launch is still covering the app. It plays once, when Rocket opens fresh.
@MainActor @Observable
final class LaunchShow {
    static let shared = LaunchShow()

    /// The launch is on screen.
    private(set) var showing: Bool
    /// Its picture is moving (before that, a still of its first moment stands in).
    private(set) var live = false
    /// The picture has taken over from the still, which would show through when it melts.
    private(set) var alone = false
    /// It has started melting into the app.
    private(set) var melting = false
    /// The app's own bars and text are coming in, or already there.
    private(set) var appIn: Bool
    /// Rocket is on screen, so there's someone to play it for (it can also be started in the background).
    private(set) var begun = false

    /// The launch keeps its timing whatever the phone's speed: a smooth start and a smooth end.
    private static func ease(_ seconds: Double) -> Animation { .timingCurve(1 / 3, 0, 2 / 3, 1, duration: seconds) }

    private init() {
        let on = !LaunchOptions.demo || LaunchOptions.args.contains("-launch")
        showing = on
        appIn = !on
    }

    /// Rocket is on screen for the first time.
    func begin() {
        guard showing, !begun, !melting else { return }
        begun = true
        if UIAccessibility.isReduceMotionEnabled { return skip() }
        if LaunchOptions.value("-launch-at") != nil { return }
        // Never leave anyone waiting for a launch that can't start.
        Task { try? await Task.sleep(for: .seconds(6)); if !live { skip() } }
    }

    func started() {
        live = true
        Task { try? await Task.sleep(for: .seconds(0.3)); if !melting { alone = true } }
    }

    /// The last second: the scene melts while the app slides in.
    func arrive() {
        guard showing, !melting else { return }
        withAnimation(Self.ease(LaunchShot.length - LaunchShot.fade)) { melting = true }
        withAnimation(Self.ease(LaunchShot.length - LaunchShot.appIn).delay(LaunchShot.appIn - LaunchShot.fade)) { appIn = true }
        finish(after: LaunchShot.length - LaunchShot.fade)
    }

    /// A tap, or a reason not to play it: straight to the app.
    func skip() {
        guard showing, !melting else { return }
        withAnimation(Self.ease(0.38)) { melting = true; appIn = true }
        finish(after: 0.38)
    }

    /// Rocket left the screen: nothing may be drawn there.
    func leave() { if begun { end() } }

    private func end() {
        showing = false
        melting = true
        appIn = true
    }

    private func finish(after seconds: Double) {
        Task { try? await Task.sleep(for: .seconds(seconds + 0.05)); end() }
    }
}

/// The launch, over the whole screen. Tap anywhere to skip it.
struct LaunchOverlay: View {
    private let show = LaunchShow.shared

    var body: some View {
        ZStack {
            GeometryReader { g in
                if !show.alone { still(g.size) }
                if show.begun { LaunchStage().opacity(show.live ? 1 : 0).animation(.linear(duration: 0.12), value: show.live) }
                Text("Lifting off").font(.system(size: 15)).foregroundStyle(.white)
                    .shadow(color: Color(red: 0.08, green: 0.2, blue: 0.37).opacity(0.7), radius: 7)
                    .opacity(show.live ? 0 : 0.7)
                    .animation(.easeInOut(duration: 0.22).delay(0.04), value: show.live)
                    .frame(width: g.size.width)
                    .position(x: g.size.width / 2, y: g.size.height * 0.83 - 9)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { show.skip() }
        .opacity(show.melting ? 0 : 1)
        .allowsHitTesting(!show.melting)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rocket is opening")
        .accessibilityHint("Tap to skip")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("launch")
    }

    /// The same picture in the same place as iOS's own launch screen: in the middle, at its own size (made for the largest iPhone).
    private func still(_ size: CGSize) -> some View {
        Image("LaunchFirst").resizable()
            .frame(width: max(440, size.width), height: max(956, size.height))
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

// MARK: How the app comes in

private struct LaunchArrival: ViewModifier {
    let edge: VerticalEdge?
    private let show = LaunchShow.shared

    func body(content: Content) -> some View {
        content
            .opacity(show.appIn ? 1 : 0)
            .scaleEffect(show.appIn || edge != nil ? 1 : 1.03)
            .offset(y: show.appIn ? 0 : edge == .top ? -16 : edge == .bottom ? 16 : 0)
    }
}

extension View {
    /// A floating bar that slides in from its edge as the launch ends.
    func launchBar(from edge: VerticalEdge) -> some View { modifier(LaunchArrival(edge: edge)) }
    /// The screen itself, settling into place as the launch ends.
    func launchBody() -> some View { modifier(LaunchArrival(edge: nil)) }
}

// MARK: Drawing it

private struct LaunchStage: UIViewRepresentable {
    func makeUIView(context: Context) -> LaunchStageView { LaunchStageView() }
    func updateUIView(_ view: LaunchStageView, context: Context) {}
    static func dismantleUIView(_ view: LaunchStageView, coordinator: ()) { view.stop() }
}

private final class LaunchStageView: UIView {
    override static var layerClass: AnyClass { CAMetalLayer.self }
    private var flight: LaunchFlight?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let window, bounds.width > 0 else { return }
        // The scene is made for a phone held upright.
        if bounds.width > bounds.height { return LaunchShow.shared.skip() }
        guard flight == nil, !UIAccessibility.isReduceMotionEnabled, let metal = layer as? CAMetalLayer else { return }
        let scale = min(3, window.screen.scale)
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.isOpaque = true
        metal.contentsScale = scale
        metal.drawableSize = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        flight = LaunchFlight(metal)
        flight?.start()
    }

    func stop() { flight?.stop() }
}

/// Runs the scene on its own thread, so the app loading underneath never makes it stutter.
private final class LaunchFlight: NSObject, @unchecked Sendable {
    private let layer: CAMetalLayer
    private let lock = NSLock()
    private var stopped = false
    private var scene: LaunchScene?
    private var t = 0.0, last = 0.0
    private var arrived = false
    // How long the graphics chip needs, added up over a few frames at a time.
    private var spent = 0.0, frames = 0
    /// For checking one moment of the scene: `-launch-at 3.2` holds it there.
    private let hold = LaunchOptions.value("-launch-at").flatMap(Double.init)

    init(_ layer: CAMetalLayer) { self.layer = layer }

    func start() {
        let thread = Thread { [self] in run() }
        thread.name = "Launch"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() { lock.withLock { stopped = true } }
    private var over: Bool { lock.withLock { stopped } }

    private func tell(_ what: @escaping @MainActor (LaunchShow) -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { what(.shared) } }
    }

    private func run() {
        guard let scene = try? LaunchScene(), hold != nil || fits(scene) else { return tell { $0.skip() } }
        self.scene = scene
        layer.device = scene.device
        guard !over, draw(hold ?? 0, wait: true) else { return tell { $0.skip() } }
        tell { $0.started() }
        if hold != nil { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .current, forMode: .default)
        while !over { RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1)) }
        link.invalidate()
        self.scene = nil
    }

    /// Times the heaviest moment on this phone and picks how finely to draw the clouds. False if it can't keep up at all.
    private func fits(_ scene: LaunchScene) -> Bool {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(layer.drawableSize.width), height: Int(layer.drawableSize.height), mipmapped: false)
        d.usage = .renderTarget
        d.storageMode = .private
        guard let out = scene.device.makeTexture(descriptor: d) else { return false }
        var best = Double.infinity
        for i in 0..<3 {
            guard let b = scene.draw(2.7, into: out) else { return false }
            b.waitUntilCompleted()
            if i > 0 { best = min(best, b.gpuEndTime - b.gpuStartTime) }
        }
        if best > 0.09 { return false }
        if best > 0.011 { scene.quality = max(0.24, scene.quality * (0.011 / best).squareRoot()) }
        return true
    }

    @discardableResult
    private func draw(_ t: Double, wait: Bool = false) -> Bool {
        guard let scene, let d = layer.nextDrawable() else { return false }
        let b = scene.draw(t, into: d.texture, present: d) { [weak self] in self?.took($0) }
        if wait { b?.waitUntilCompleted() }
        return b != nil
    }

    private func took(_ seconds: Double) { lock.withLock { spent += seconds; frames += 1 } }

    @objc private func tick(_ link: CADisplayLink) {
        guard !over, t < LaunchShot.length else { return }
        t += last > 0 ? min(link.timestamp - last, 0.05) : 0
        last = link.timestamp
        if !arrived, t >= LaunchShot.fade { arrived = true; tell { $0.arrive() } }
        // A warm phone slows down: draw the clouds a little coarser rather than drop frames.
        let mean: Double? = lock.withLock {
            guard frames >= 12 else { return nil }
            defer { spent = 0; frames = 0 }
            return spent / Double(frames)
        }
        if let mean, mean > 0.0135, let scene, scene.quality > 0.22 { scene.quality *= 0.82 }
        autoreleasepool { _ = draw(min(t, LaunchShot.length)) }
    }
}
