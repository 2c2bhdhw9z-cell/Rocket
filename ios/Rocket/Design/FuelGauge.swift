import SwiftUI
import RocketCore

/// A small fuel gauge for money (Part 1): the owner's real OneProvider prepaid balance. The bar only shows when Rocket has
/// seen a top-up (it is measured against the balance right after that top-up); otherwise just the balance.
struct FuelGauge: View {
    var fuel: PrepaidFuel
    var compact: Bool = false
    @Environment(Appearance.self) private var appearance

    private var fraction: Double { 1 - (fuel.fraction ?? 0) }   // the bar below is drawn as "used" = 1 - left

    private var tint: Color {
        if let f = fuel.fraction, f <= 0.1 { return .orange }
        return appearance.accentColor
    }

    var body: some View {
        if compact {
            ZStack {
                Circle().trim(from: 0.15, to: 0.85).stroke(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Circle().trim(from: 0.15, to: 0.15 + 0.7 * (1 - fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Image(systemName: "fuelpump.fill").tkFont(9).foregroundStyle(.secondary)
            }
            .rotationEffect(.degrees(90))
            .frame(width: 26, height: 26)
            .accessibilityLabel(label)
        } else {
            HStack(spacing: 12) {
                Image(systemName: "fuelpump").font(.system(size: 17, weight: .regular)).foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 4) {
                    if fuel.fraction != nil {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.secondary.opacity(0.18))
                                Capsule().fill(tint)
                                    .frame(width: max(6, geo.size.width * (1 - fraction)))
                            }
                        }
                        .frame(height: 8)
                    }
                    Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private var label: String {
        guard let l = fuel.label else { return "Your OneProvider balance shows here once Rocket can read it." }
        return l + " on OneProvider"
    }
}
