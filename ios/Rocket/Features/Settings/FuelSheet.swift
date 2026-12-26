import SwiftUI
import RocketCore

/// Fuel: the money left at your AI service, what's been spent, and where to add more.
struct FuelSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        RKForm {
            FuelReading()
            if let w = model.keyBalance?.warning() ?? model.spendGap { QuietNote(text: w).padding(.horizontal, 6) }
            RKGroup {
                fact("Spent today", FuelReading.money(model.spentToday))
                RKDivider(inset: 16)
                fact("Spent this month", FuelReading.money(model.spentThisMonth))
                if let cap = model.settings.monthlyCapUsd {
                    RKDivider(inset: 16)
                    fact("Monthly limit", FuelReading.money(cap))
                }
                if !BuildComputer.machineURLSet {
                    RKDivider(inset: 16)
                    fact("Build computer credit", "about " + FuelReading.money(model.e2bCredit.leftUsd), color: model.e2bCredit.warning == nil ? nil : .need)
                }
            }
            Button { if let u = URL(string: "https://oneprovider.dev") { openURL(u) } } label: { Text("Add fuel") }
                .buttonStyle(AccentButtonStyle())
                .padding(.top, 4)
        }
        .pageHeader("Fuel")
        .tkSheet()
        .fitSheet()
        .task { await model.loadKeyBalance() }
    }

    private func fact(_ name: String, _ value: String, color: Color? = nil) -> some View {
        RKRow(title: name, value: value, valueColor: color, accessory: .plain).accessibilityElement(children: .combine)
    }
}

/// The big number and its bar. The bar shows once Rocket has seen a top-up to measure against.
struct FuelReading: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let fuel = model.prepaidFuel
        VStack(spacing: 6) {
            Text(fuel.lastSeen.map(Self.money) ?? "Fuel").tkFont(46, weight: .bold).kerning(-1.4).monospacedDigit()
                .foregroundStyle(model.fuelLow ? Color.need : Color.ink)
                .contentTransition(.numericText())
            Text(line(fuel)).tkFont(16).foregroundStyle(Color.soft).multilineTextAlignment(.center)
            if let f = fuel.fraction {
                FuelBar(fraction: f, tint: f <= 0.1 ? .need : .ink).padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }

    private func line(_ fuel: PrepaidFuel) -> String {
        guard fuel.lastSeen != nil else { return "What's left shows here once Rocket can read it." }
        if fuel.fraction != nil, let full = fuel.afterTopUp { return "left of \(Self.money(full))" }
        return "left"
    }

    static func money(_ v: Double) -> String { v == v.rounded() ? String(format: "$%.0f", v) : String(format: "$%.2f", v) }
}
