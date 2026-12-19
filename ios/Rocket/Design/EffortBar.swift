import SwiftUI
import RocketCore

/// The effort bar: an upright bar of space (black sky, stars, Earth's edge at the bottom) with the levels marked on
/// it and a drawn rocket at the chosen level, its exhaust trail running down to Earth. The more effort, the bigger its flame and the faster the stars streak past;
/// at Off it stands at the bottom with no flame and the stars hold still. Drag the rocket or tap a level.
struct EffortBar: View {
    var slug: String? = nil
    @Environment(AppModel.self) private var model
    @Environment(Appearance.self) private var appearance
    @Environment(\.colorScheme) private var scheme
    /// While dragging: where the finger is, and the level nearest it.
    @State private var dragY: CGFloat?
    @State private var dragIndex: Int?

    static let trackWidth: CGFloat = 64

    var body: some View {
        let t = TK(scheme: scheme, appearance: appearance)
        let bc = model.buildComputer
        let choices = model.settings.builderModel.map { Thinking.choices(for: $0, catalog: bc.models.map(\.id), listed: bc.models.effortTable) } ?? []
        let saved = choices.firstIndex { $0.label == model.thinking(slug)?.label } ?? 0
        let sel = min(dragIndex ?? saved, max(choices.count - 1, 0))
        let h = Self.height(choices.count)
        VStack(alignment: .leading, spacing: 12) {
            Text(choices.contains { $0.effort != nil } ? "Effort" : "Thinking")
                .tkFont(13, weight: .semibold).foregroundStyle(t.secondary)
            HStack(alignment: .top, spacing: 14) {
                track(choices, sel: sel, h: h)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(choices.enumerated()), id: \.element.label) { i, c in
                        Button { choose(i, choices) } label: {
                            Text(c.label).tkFont(16, weight: i == sel ? .semibold : .medium)
                                .foregroundStyle(i == sel ? t.text : t.secondary)
                                .lineLimit(1).fixedSize()
                                .frame(height: 34)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .offset(y: Self.y(i, n: choices.count, h: h) - 17)
                        .accessibilityHidden(true)
                    }
                }
                .frame(height: h, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(minWidth: 180, alignment: .leading)
        .accessibilityIdentifier("effortPicker")
    }

    private func track(_ choices: [ThinkingChoice], sel: Int, h: CGFloat) -> some View {
        let n = choices.count
        let w = Self.trackWidth
        let power = ThinkingChoice.power(of: choices.indices.contains(sel) ? choices[sel].label : nil, in: choices)
        let lo = Self.y(0, n: n, h: h), hi = Self.y(n - 1, n: n, h: h)
        let y = dragY.map { min(lo, max(hi, $0)) } ?? Self.y(sel, n: n, h: h)
        // The exhaust trail from the nozzle down: brighter and wider with more effort, none at Off.
        let nozzle = y + SpaceRocket.rocketHeight * 0.36
        let p = CGFloat(max(0, power))
        let trailW: CGFloat = 8 + 12 * p
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack(alignment: .topLeading) {
            // Deep space: near-black, no colour cast.
            shape.fill(LinearGradient(colors: [Color(red: 0.012, green: 0.016, blue: 0.03), Color(red: 0.03, green: 0.036, blue: 0.055)], startPoint: .top, endPoint: .bottom))
            EarthEdge().frame(width: w, height: h)
            StarField(power: power).frame(width: w, height: h)
            if power >= 0 || dragY != nil {
                Capsule()
                    .fill(LinearGradient(stops: [
                        .init(color: Color(red: 1, green: 0.78, blue: 0.45).opacity(0.30 + 0.35 * Double(p)), location: 0),
                        .init(color: Color(red: 1, green: 0.6, blue: 0.3).opacity(0.12 + 0.18 * Double(p)), location: 0.25),
                        .init(color: Color(red: 0.8, green: 0.8, blue: 0.85).opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                    .frame(width: trailW, height: max(0, h - nozzle))
                    .blur(radius: 3)
                    .position(x: w / 2 - 3, y: nozzle + max(0, h - nozzle) / 2)
                    .allowsHitTesting(false)
            }
            ForEach(0..<n, id: \.self) { i in
                let lit = power >= 0 && i <= sel
                Capsule()
                    .fill(Color.white.opacity(lit ? 0.85 : 0.28))
                    .frame(width: 6, height: 2)
                    .position(x: w - 9, y: Self.y(i, n: n, h: h))
            }
            SpaceRocket(power: power)
                .frame(width: SpaceRocket.boxWidth, height: SpaceRocket.boxHeight)
                .position(x: w / 2 - 3, y: y - SpaceRocket.rocketHeight / 2 + SpaceRocket.boxHeight / 2)
        }
        .frame(width: w, height: h)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
        .animation(dragY == nil ? .spring(response: 0.4, dampingFraction: 0.78) : .interactiveSpring(response: 0.18), value: y)
        .contentShape(shape)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                dragY = v.location.y
                dragIndex = Self.nearest(v.location.y, n: n, h: h)
            }
            .onEnded { v in
                let i = Self.nearest(v.location.y, n: n, h: h)
                dragY = nil; dragIndex = nil
                choose(i, choices)
            })
        .sensoryFeedback(.selection, trigger: sel)
        .accessibilityElement()
        .accessibilityLabel("Effort")
        .accessibilityValue(choices.indices.contains(sel) ? choices[sel].label : "")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: choose(min(n - 1, sel + 1), choices)
            case .decrement: choose(max(0, sel - 1), choices)
            @unknown default: break
            }
        }
    }

    private func choose(_ i: Int, _ choices: [ThinkingChoice]) {
        guard choices.indices.contains(i) else { return }
        model.setThinking(choices[i].label, for: slug)
    }

    /// Room for each level, with space at both ends for the rocket and its flame.
    static func height(_ n: Int) -> CGFloat { max(184, CGFloat(max(n, 2) - 1) * 58 + 100) }

    /// The middle of the rocket at level i (0 is the lowest, at the bottom).
    static func y(_ i: Int, n: Int, h: CGFloat) -> CGFloat {
        guard n > 1 else { return h - 44 }
        return h - 44 - CGFloat(i) * ((h - 88) / CGFloat(n - 1))
    }

    static func nearest(_ y: CGFloat, n: Int, h: CGFloat) -> Int {
        guard n > 1 else { return 0 }
        return (0..<n).min { abs(Self.y($0, n: n, h: h) - y) < abs(Self.y($1, n: n, h: h) - y) } ?? 0
    }
}

/// The pill's small gauge: a little upright bar filled to the chosen level.
struct EffortMeter: View {
    var power: Double

    var body: some View {
        let f = power < 0 ? 0 : 0.2 + 0.8 * power
        ZStack(alignment: .bottom) {
            Capsule().fill(Color.primary.opacity(0.14))
            // The rocket's flame colours: deep orange at the bottom to pale yellow at the top.
            Capsule()
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.42, blue: 0.1), Color(red: 1, green: 0.66, blue: 0.2), Color(red: 1, green: 0.9, blue: 0.55)], startPoint: .bottom, endPoint: .top))
                .frame(height: 18 * f)
        }
        .frame(width: 6, height: 18)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: f)
        .accessibilityHidden(true)
    }
}

/// Stars rushing down past the rocket in three depths (far ones small and slow, near ones bigger and faster):
/// faster and longer streaks the more effort; still at Off.
struct StarField: View {
    var power: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Star { let x: CGFloat; let y: CGFloat; let size: CGFloat; let alpha: Double; let depth: CGFloat; let tint: Bool }
    /// A fixed sky (the same stars every time).
    private static let stars: [Star] = {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
        let layers: [(count: Int, size: CGFloat, bright: Double, depth: CGFloat)] = [(46, 0.45, 0.45, 0.35), (22, 0.8, 0.7, 0.7), (9, 1.3, 0.95, 1.2)]
        return layers.enumerated().flatMap { i, l in
            (0..<l.count).map { _ in Star(x: next(), y: next(), size: l.size * (0.7 + next() * 0.6), alpha: l.bright * (0.6 + Double(next()) * 0.4), depth: l.depth, tint: i == 0) }
        }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || power < 0)) { tl in
            let t = reduceMotion ? 0.4 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { ctx, box in
                let p = CGFloat(max(0, power))
                for s in Self.stars {
                    let speed = power < 0 ? 0 : (10 + 220 * pow(p, 1.3)) * s.depth
                    let streak = power < 0 ? 0 : 26 * p * p * s.depth
                    let x = 4 + s.x * (box.width - 8)
                    let y = (s.y * box.height + CGFloat(t) * speed).truncatingRemainder(dividingBy: box.height)
                    let r = CGRect(x: x - s.size / 2, y: y - streak, width: s.size, height: s.size + streak)
                    let color = s.tint ? Color(red: 0.85, green: 0.9, blue: 1) : Color.white
                    ctx.fill(Path(roundedRect: r, cornerRadius: s.size / 2), with: .color(color.opacity(s.alpha)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Earth's edge at the bottom of the bar: a dark planet with a thin blue line of atmosphere (the rocket is leaving it).
struct EarthEdge: View {
    var body: some View {
        Canvas { ctx, box in
            let r = box.width * 2.6
            let c = CGPoint(x: box.width / 2, y: box.height + r - 22)
            var glow = ctx
            glow.addFilter(.blur(radius: 1.2))
            let ring = Path(ellipseIn: CGRect(x: c.x - r - 5, y: c.y - r - 5, width: 2 * (r + 5), height: 2 * (r + 5)))
            glow.fill(ring, with: .radialGradient(Gradient(stops: [
                .init(color: Color(red: 0.35, green: 0.6, blue: 1).opacity(0), location: 0.96),
                .init(color: Color(red: 0.45, green: 0.7, blue: 1).opacity(0.55), location: 0.985),
                .init(color: Color(red: 0.45, green: 0.7, blue: 1).opacity(0), location: 1),
            ]), center: c, startRadius: 0, endRadius: r + 5))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.06, green: 0.12, blue: 0.22), Color(red: 0.01, green: 0.02, blue: 0.04)]),
                                           center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.9), startRadius: 0, endRadius: r * 1.2))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A drawn rocket, nose up, with a flickering flame under it. Drawn in a 100 × 160 box, scaled to `rocketHeight`.
struct SpaceRocket: View {
    var power: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let rocketHeight: CGFloat = 54
    static let boxWidth: CGFloat = 60
    static let boxHeight: CGFloat = 108

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || power < 0)) { tl in
            let t = reduceMotion ? 0.4 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { ctx, box in Self.draw(&ctx, box, t: t, power: power) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func g(_ stops: [(Double, Color)]) -> Gradient { Gradient(stops: stops.map { .init(color: $0.1, location: $0.0) }) }
    private static func c(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color { Color(red: r, green: g, blue: b).opacity(a) }

    static let hull = g([(0, c(0.62, 0.64, 0.70)), (0.30, c(0.96, 0.97, 1)), (0.50, c(1, 1, 1)), (0.78, c(0.84, 0.86, 0.91)), (1, c(0.52, 0.54, 0.62))])
    static let red = g([(0, c(1, 0.36, 0.32)), (1, c(0.72, 0.10, 0.16))])
    static let redSide = g([(0, c(0.70, 0.10, 0.15)), (0.35, c(1, 0.38, 0.34)), (0.65, c(0.95, 0.28, 0.28)), (1, c(0.60, 0.08, 0.13))])
    static let nozzle = g([(0, c(0.18, 0.19, 0.23)), (0.45, c(0.55, 0.57, 0.63)), (1, c(0.16, 0.17, 0.20))])
    static let rim = g([(0, c(0.78, 0.80, 0.86)), (1, c(0.32, 0.34, 0.40))])
    static let glass = g([(0, c(0.62, 0.90, 1)), (0.45, c(0.16, 0.48, 0.92)), (1, c(0.04, 0.12, 0.38))])
    static let flameOuter = g([(0, c(1, 0.62, 0.18)), (0.55, c(1, 0.30, 0.10, 0.85)), (1, c(0.9, 0.10, 0.05, 0))])
    static let flameMid = g([(0, c(1, 0.92, 0.45)), (1, c(1, 0.60, 0.15, 0))])
    static let flameCore = g([(0, c(1, 1, 1)), (1, c(1, 0.97, 0.70, 0))])

    static func draw(_ ctx: inout GraphicsContext, _ box: CGSize, t: Double, power: Double) {
        let k = rocketHeight / 160
        let p = CGFloat(min(1, max(0, power)))
        let tau = 2 * Double.pi
        // A shake and a slight bob that grow with the level.
        let shake: CGFloat = power < 0 ? 0 : 0.9 * p * p * CGFloat(0.6 * sin(t * tau * 17) + 0.4 * sin(t * tau * 23 + 1))
        let bob: CGFloat = power < 0 ? 0 : -1.2 * p * CGFloat(sin(t * tau * 1.3))
        let ox = box.width / 2 - 50 * k + shake, oy = bob
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        func lin(_ grad: Gradient, _ a: CGPoint, _ b: CGPoint) -> GraphicsContext.Shading { .linearGradient(grad, startPoint: a, endPoint: b) }
        func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: ox + (cx - rx) * k, y: oy + (cy - ry) * k, width: 2 * rx * k, height: 2 * ry * k))
        }

        // The flame and its glow, from the nozzle down.
        if power >= 0 {
            let hz = 4 + 9 * Double(p)
            let amp: CGFloat = 0.08 + 0.14 * p
            let n: CGFloat = CGFloat(0.6 * sin(t * tau * hz) + 0.4 * sin(t * tau * hz * 1.7 + 1.3))
            let top: CGFloat = 128
            let long: CGFloat = (44 + 110 * p) * (1 + amp * n)
            let wide: CGFloat = 20 + 8 * p
            let glowR: CGFloat = 34 + 26 * p
            let glowC = P(50, 140)
            ctx.fill(oval(50, 140, glowR, glowR), with: .radialGradient(g([(0, c(1, 0.55, 0.2, 0.35 + 0.35 * Double(p))), (1, c(1, 0.4, 0.2, 0))]), center: glowC, startRadius: 0, endRadius: glowR * k))
            ctx.drawLayer { layer in
                layer.addFilter(.blur(radius: 1.1 * k * 3))
                let mid: CGFloat = long * 0.7 * (1 + amp * CGFloat(sin(t * tau * hz * 1.3 + 2)))
                let core: CGFloat = long * 0.4 * (1 + amp * 0.7 * CGFloat(sin(t * tau * hz * 2.1 + 0.5)))
                for (w, l, grad) in [(wide * (1 + 0.06 * n), long, flameOuter), (wide * 0.62, mid, flameMid), (wide * 0.32, core, flameCore)] {
                    var f = Path()
                    f.move(to: P(50 - w / 2, top))
                    f.addCurve(to: P(50, top + l), control1: P(50 - w / 2, top + l * 0.45), control2: P(50 - w * 0.08, top + l * 0.8))
                    f.addCurve(to: P(50 + w / 2, top), control1: P(50 + w * 0.08, top + l * 0.8), control2: P(50 + w / 2, top + l * 0.45))
                    f.closeSubpath()
                    layer.fill(f, with: lin(grad, P(50, top), P(50, top + l)))
                }
            }
        }

        // Side fins.
        for s in [CGFloat(1), -1] {
            func X(_ x: CGFloat) -> CGFloat { 50 + s * (x - 50) }
            var f = Path()
            f.move(to: P(X(67), 76))
            f.addQuadCurve(to: P(X(95), 124), control: P(X(92), 88))
            f.addLine(to: P(X(94), 146))
            f.addQuadCurve(to: P(X(66), 122), control: P(X(78), 126))
            f.closeSubpath()
            ctx.fill(f, with: lin(red, P(50, 76), P(50, 146)))
        }

        // Nozzle.
        var nz = Path()
        nz.move(to: P(36, 114)); nz.addLine(to: P(64, 114)); nz.addLine(to: P(60, 133)); nz.addLine(to: P(40, 133)); nz.closeSubpath()
        ctx.fill(nz, with: lin(nozzle, P(36, 0), P(64, 0)))

        // Hull, with a red nose and band.
        var hullPath = Path()
        hullPath.move(to: P(50, 0))
        hullPath.addCurve(to: P(73, 70), control1: P(69, 12), control2: P(74, 40))
        hullPath.addLine(to: P(68, 118))
        hullPath.addQuadCurve(to: P(32, 118), control: P(50, 124))
        hullPath.addLine(to: P(27, 70))
        hullPath.addCurve(to: P(50, 0), control1: P(26, 40), control2: P(31, 12))
        hullPath.closeSubpath()
        ctx.fill(hullPath, with: lin(hull, P(27, 0), P(73, 0)))
        let bands: [(CGFloat, CGFloat)] = [(0, 30), (92, 100)]
        for (y0, y1) in bands {
            var band = ctx
            band.clip(to: Path(CGRect(x: ox - 5, y: oy + y0 * k, width: 110 * k + 10, height: (y1 - y0) * k)))
            band.fill(hullPath, with: lin(redSide, P(27, 0), P(73, 0)))
        }

        // Window: rim, glass, shine.
        ctx.fill(oval(50, 56, 14, 14), with: lin(rim, P(50, 42), P(50, 70)))
        ctx.fill(oval(50, 56, 10.5, 10.5), with: .radialGradient(glass, center: P(46, 51), startRadius: 0, endRadius: 15 * k))
        ctx.fill(oval(45.5, 51.5, 3.4, 2.6), with: .color(.white.opacity(0.85)))
    }
}

extension ThinkingChoice {
    /// How strong a level is among the model's levels: 0 for the lowest, 1 for the highest. Off is -1 (no flame).
    static func power(of label: String?, in choices: [ThinkingChoice]) -> Double {
        guard let label, let c = choices.first(where: { $0.label == label }) else { return 0 }
        if c.effort == "none" { return -1 }
        let on = choices.filter { $0.effort != "none" }
        guard on.count > 1, let i = on.firstIndex(where: { $0.label == label }) else { return 1 }
        return Double(i) / Double(on.count - 1)
    }
}
