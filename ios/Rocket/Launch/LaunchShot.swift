import Foundation

/// The launch, moment by moment: where the camera is, how high, and how hard the engine burns.
/// Height is the only thing that drives the scenery.
struct LaunchShot {
    static let length = 6.5
    /// The launch starts melting into the app here, and the app's own bars come in a moment later.
    static let fade = 5.55
    static let appIn = fade + 0.25
    /// The engine eases off from here, and is out there, as the blue air falls away.
    static let burnOut = (3.75, 4.5)

    var alt, tn, pitch, vac, vacRate, burn, cool, lean, x, y, len, air, high, dense, word, stars, engineLight, flicker: Double

    init(_ t: Double) {
        let up: [(Double, Double)] = [(0, 0.50), (0.7, 0.86), (1.4, 1.52), (2.2, 2.46), (3.1, 3.62), (4.1, 4.98), (5.1, 6.24), (6.0, 7.10), (6.5, 7.44)]
        let L = Self.curve(up, t)
        alt = exp(L)
        tn = tan(Self.mix(50, 55, Self.smooth(3, 6.3, t)) * .pi / 360)
        let horizon = Self.curve([(0, 0.55), (1.2, 0.60), (2.6, 0.635), (4.4, 0.64), (6.5, 0.625)], t)
        let heavy = Self.smooth(0.05, 0.7, t) * (1 - Self.smooth(2.4, 5.2, L)), shake = 0.0021 * heavy
        let sx = shake * (Self.wobble(t * 17, 1) + 0.6 * Self.wobble(t * 31, 2)), sy = shake * (Self.wobble(t * 19, 3) + 0.6 * Self.wobble(t * 37, 4))
        pitch = -acos(6371 / (6371 + alt)) - atan((1 - 2 * (horizon + sy)) * tn)
        // the flame opens only as far as a flame does
        let v = Self.smooth(2, 5, L), rate = (Self.smooth(2, 5, Self.curve(up, t - 0.1)) - v) / -0.1
        vac = v < 0.3 ? v : 0.3 + 0.15 * (1 - exp((0.3 - v) / 0.15))
        vacRate = v < 0.3 ? rate : rate * exp((0.3 - v) / 0.15)
        let (ease, out) = Self.burnOut
        burn = 1 - Self.smooth(ease, out, t)
        cool = Self.smooth(out - 0.5, out, t) * exp(-max(0, t - out) * 0.5)
        lean = Self.curve([(0, 1.5), (1.6, 3.5), (3.6, 8.5), (6.5, 12.5)], t) * .pi / 180 + heavy * 0.0016 * Self.wobble(t * 13, 5)
        x = Self.curve([(0, 0.47), (2, 0.485), (4, 0.505), (6.5, 0.53)], t) + sx + shake * 0.5 * Self.wobble(t * 23, 6)
        y = Self.curve([(0, 1.13), (0.4, 0.92), (0.95, 0.62), (1.55, 0.435), (2.4, 0.385), (4.2, 0.372), (6.5, 0.345)], t) + shake * 0.5 * Self.wobble(t * 29, 7)
        len = Self.curve([(0, 0.385), (1.4, 0.365), (3.4, 0.325), (6.5, 0.275)], t)
        air = 1 - Self.smooth(2.4, 4.3, L)
        high = Self.smooth(1.9, 5.6, L)
        dense = 1 - Self.smooth(1.2, 3.3, L)
        word = Self.smooth(0.1, 0.8, t)
        stars = Self.smooth(3.6, 5.0, L)
        flicker = 0.86 + 0.2 * Self.wobble(t * 24, 8) + 0.1 * Self.wobble(t * 53, 9)
        engineLight = burn * flicker * Self.smooth(0.05, 0.4, t) * (1 - Self.smooth(1.3, 2.7, L))
    }

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let u = min(1, max(0, (x - a) / (b - a))); return u * u * (3 - 2 * u) }
    static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    /// A smooth path through points that never overshoots them.
    static func curve(_ k: [(Double, Double)], _ t: Double) -> Double {
        let n = k.count
        if t <= k[0].0 { return k[0].1 }
        if t >= k[n - 1].0 { return k[n - 1].1 }
        var i = 0
        while t > k[i + 1].0 { i += 1 }
        func slope(_ j: Int) -> Double { (k[j + 1].1 - k[j].1) / (k[j + 1].0 - k[j].0) }
        func tangent(_ j: Int) -> Double {
            if j == 0 { return slope(0) }
            if j == n - 1 { return slope(n - 2) }
            let a = slope(j - 1), b = slope(j)
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
        let h = k[i + 1].0 - k[i].0, u = (t - k[i].0) / h, u2 = u * u, u3 = u2 * u
        let from = (2 * u3 - 3 * u2 + 1) * k[i].1 + (u3 - 2 * u2 + u) * tangent(i) * h
        let to = (3 * u2 - 2 * u3) * k[i + 1].1 + (u3 - u2) * tangent(i + 1) * h
        return from + to
    }

    /// Smooth noise between -1 and 1.
    static func wobble(_ t: Double, _ s: Double) -> Double {
        func n(_ x: Double) -> Double { let v = sin(x * 127.1 + s * 311.7) * 43758.5453; return (v - v.rounded(.down)) * 2 - 1 }
        let i = t.rounded(.down), f = t - i, u = f * f * (3 - 2 * f)
        return n(i) * (1 - u) + n(i + 1) * u
    }
}
