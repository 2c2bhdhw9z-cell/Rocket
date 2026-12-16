import SwiftUI
import RocketCore

/// A rocket taking off, for the effort levels: the more effort, the bigger and wilder its flames, the more it
/// shakes and climbs, with speed streaks from High up and smoke at the top level. Low is a small, calm flame.
/// `power` runs from 0 (the lowest level) to 1 (the highest); below 0 is Off (no flames, standing still).
/// The rocket is Apple's own emoji, turned to point up.
struct EffortRocket: View {
    var power: Double
    /// The rocket's size; the view is 1.5× as wide and 2.5× as tall (room for the flames).
    var size: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || power < 0)) { tl in
            let t = reduceMotion ? 0.3 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { ctx, box in Self.draw(&ctx, box, t: t, p: power, s: size) }
        }
        .frame(width: size * 1.5, height: size * 2.5)
        .accessibilityHidden(true)
    }

    private static let flameOuter = Gradient(colors: [Color(red: 1, green: 0.58, blue: 0.12), Color(red: 1, green: 0.27, blue: 0.06).opacity(0.85), Color(red: 0.9, green: 0.1, blue: 0.05).opacity(0)])
    private static let flameMid = Gradient(colors: [Color(red: 1, green: 0.88, blue: 0.35), Color(red: 1, green: 0.6, blue: 0.12).opacity(0)])
    private static let flameCore = Gradient(colors: [.white, Color(red: 1, green: 0.96, blue: 0.65).opacity(0)])

    static func draw(_ ctx: inout GraphicsContext, _ box: CGSize, t: Double, p raw: Double, s: CGFloat) {
        // Off: the rocket just stands there.
        guard raw >= 0 else {
            let rocket = ctx.resolve(Text("🚀").font(.system(size: s)))
            var r = ctx
            r.translateBy(x: box.width / 2, y: s * 0.75)
            r.rotate(by: .degrees(-45))
            r.draw(rocket, at: .zero, anchor: .center)
            return
        }
        let pd = min(1, raw)
        let p = CGFloat(pd)
        let tau = 2 * Double.pi
        func wave(_ hz: Double, _ phase: Double = 0) -> CGFloat { CGFloat(sin(t * tau * hz + phase)) }
        // Climbing and shaking grow with the level.
        let shake: CGFloat = s * 0.03 * p * p * (0.6 * wave(17) + 0.4 * wave(23, 1))
        let lift: CGFloat = -s * 0.1 * p - s * 0.035 * p * wave(1.3)
        let cx: CGFloat = box.width / 2 + shake
        let cy: CGFloat = s * 0.75 + lift

        // Speed streaks rushing past (it looks like it's moving up).
        let streaks = p >= 0.45 ? Int((p * 4).rounded()) : 0
        for k in 0..<streaks {
            let len: CGFloat = s * (0.3 + 0.25 * p)
            let speed = Double(s * (2.2 + 4 * p))
            let span = Double(box.height + len)
            let start = (t * speed + Double(k) * span / Double(streaks)).truncatingRemainder(dividingBy: span)
            let y: CGFloat = CGFloat(start) - len
            let side: CGFloat = k % 2 == 0 ? -1 : 1
            let x: CGFloat = box.width / 2 + side * s * (0.5 + 0.08 * CGFloat(k / 2))
            var line = Path()
            line.move(to: CGPoint(x: x, y: y))
            line.addLine(to: CGPoint(x: x, y: y + len))
            ctx.stroke(line, with: .color(.gray.opacity(0.45)), style: StrokeStyle(lineWidth: max(1, s * 0.05), lineCap: .round))
        }

        // The flames, flickering faster and further the higher the level. They start behind the rocket's tail.
        let hz = 4 + 9 * pd
        let amp: CGFloat = 0.08 + 0.14 * p
        let n: CGFloat = 0.6 * wave(hz) + 0.4 * wave(hz * 1.7, 1.3)
        let top: CGFloat = cy + s * 0.3
        let length: CGFloat = s * (0.42 + 1.0 * p)
        let width: CGFloat = s * (0.2 + 0.1 * p)
        let tip: CGFloat = top + length * (1 + amp * n)

        // Smoke at the top levels, puffing out from the flame's tip.
        if p >= 0.7 {
            for k in 0..<3 {
                let u = CGFloat((t * 0.9 + Double(k) / 3).truncatingRemainder(dividingBy: 1))
                let r: CGFloat = s * (0.08 + 0.2 * u)
                let side: CGFloat = k % 2 == 0 ? -1 : 1
                let c = CGPoint(x: cx + side * s * 0.35 * u, y: min(box.height - r, tip - s * 0.1 + s * 0.25 * u))
                let fade = Double((1 - u) * 0.4 * (p - 0.6) / 0.4)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(.gray.opacity(fade)))
            }
        }

        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: s * 0.035))
            // Glow around the nozzle.
            let g: CGFloat = s * (0.28 + 0.22 * p)
            let gc = CGPoint(x: cx, y: top + s * 0.28)
            let glow = Gradient(colors: [Color(red: 1, green: 0.6, blue: 0.15).opacity(0.25 + 0.35 * pd), .clear])
            layer.fill(Path(ellipseIn: CGRect(x: gc.x - g, y: gc.y - g, width: 2 * g, height: 2 * g)),
                       with: .radialGradient(glow, center: gc, startRadius: 0, endRadius: g))
            let layers: [(CGFloat, CGFloat, Gradient)] = [
                (width * (1 + 0.06 * n), tip - top, flameOuter),
                (width * 0.66, length * 0.72 * (1 + amp * wave(hz * 1.3, 2)), flameMid),
                (width * 0.36, length * 0.42 * (1 + amp * 0.7 * wave(hz * 2.1, 0.5)), flameCore),
            ]
            for (wide, long, grad) in layers {
                let rect = CGRect(x: cx - wide / 2, y: top, width: wide, height: long)
                layer.fill(flamePath(rect), with: .linearGradient(grad, startPoint: CGPoint(x: cx, y: top), endPoint: CGPoint(x: cx, y: top + long)))
            }
        }

        // The rocket on top, nose up.
        let rocket = ctx.resolve(Text("🚀").font(.system(size: s)))
        var r = ctx
        r.translateBy(x: cx, y: cy)
        r.rotate(by: .degrees(-45))
        r.draw(rocket, at: .zero, anchor: .center)
    }

    /// A teardrop: as wide as the rect at the top, pointed at the bottom.
    static func flamePath(_ r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY + h), control1: CGPoint(x: r.minX, y: r.minY + h * 0.45), control2: CGPoint(x: r.minX + w * 0.42, y: r.minY + h * 0.8))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY), control1: CGPoint(x: r.minX + w * 0.58, y: r.minY + h * 0.8), control2: CGPoint(x: r.maxX, y: r.minY + h * 0.45))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.midX, y: r.minY - h * 0.08))
        p.closeSubpath()
        return p
    }
}

extension ThinkingChoice {
    /// How strong a level is among the model's levels: 0 for the lowest, 1 for the highest.
    /// Off is -1 (no flames).
    static func power(of label: String?, in choices: [ThinkingChoice]) -> Double {
        guard let label, let c = choices.first(where: { $0.label == label }) else { return 0 }
        if c.effort == "none" { return -1 }
        let on = choices.filter { $0.effort != "none" }
        guard on.count > 1, let i = on.firstIndex(where: { $0.label == label }) else { return 1 }
        return Double(i) / Double(on.count - 1)
    }
}
