import RocketCore
import SwiftUI

/// The sample app's Canvas, for the pictures of every screen (no network). Its pictures are drawn here.
extension DemoData {
    static let canvas = RocketCore.Canvas(items: [
        CanvasItem(id: "demo-scoreboard", kind: .picture, title: "Scoreboard", group: CanvasSection.screen.rawValue, addedBy: .agent, assetRef: "demo-scoreboard", updatedAt: Date().addingTimeInterval(-7200)),
        CanvasItem(id: "demo-addmatch", kind: .picture, title: "Add a match", group: CanvasSection.screen.rawValue, addedBy: .agent, assetRef: "demo-addmatch", updatedAt: Date().addingTimeInterval(-5400)),
        CanvasItem(id: "demo-table", kind: .picture, title: "League table", group: CanvasSection.screen.rawValue, summary: "Rocket worked out the points from your season rules.", addedBy: .agent, assetRef: "demo-table"),
        CanvasItem(id: "demo-teams", kind: .note, title: "Team names", group: CanvasSection.work.rawValue, summary: "Rocket wrote this from your fixtures.", addedBy: .agent, text: "Lions, Foxes, Hawks, Owls and Bears."),
        CanvasItem(id: "demo-league", kind: .link, title: "Town Five-a-side", group: CanvasSection.work.rawValue, summary: "Rocket sees a league table with form shown as colored dots.", addedBy: .owner, assetRef: "demo-league", url: "https://league.example.com"),
        CanvasItem(id: "demo-fixtures", kind: .pdf, title: "Fixtures 2027.pdf", group: CanvasSection.work.rawValue, summary: "Rocket sees twelve games from March to June, home games on Tuesdays.", addedBy: .owner, size: 640_000, assetRef: "demo-fixtures"),
        CanvasItem(id: "demo-rules", kind: .note, title: "Season rules", group: CanvasSection.work.rawValue, remember: true, summary: "Rocket sees 20-minute halves, 3 points for a win and 1 for a draw.", addedBy: .owner,
                   text: "Matches are 2 × 20 minutes.\nA win is 3 points, a draw is 1.\nLevel on points? Goal difference decides."),
        CanvasItem(id: "demo-badge", kind: .picture, title: "Club badge.png", group: CanvasSection.look.rawValue, summary: "Rocket sees a round badge in green and gold.", addedBy: .owner, size: 182_000, assetRef: "demo-badge"),
        CanvasItem(id: "demo-pitch", kind: .picture, title: "Our pitch.jpg", group: CanvasSection.look.rawValue, summary: "Rocket sees a floodlit green pitch at night.", addedBy: .owner, size: 910_000, assetRef: "demo-pitch"),
    ], about: "Scores and a league table for a five-a-side club.")

    @MainActor static func canvasPicture(_ item: CanvasItem) -> UIImage? {
        let size: CGSize
        switch item.assetRef {
        case "demo-scoreboard", "demo-addmatch", "demo-table": size = CGSize(width: 402, height: 874)
        case "demo-pitch": size = CGSize(width: 500, height: 320)
        case "demo-badge": size = CGSize(width: 300, height: 300)
        case "demo-fixtures": size = CGSize(width: 420, height: 594)
        case "demo-league": size = CGSize(width: 480, height: 270)
        default: return nil
        }
        let r = ImageRenderer(content: DemoPicture(ref: item.assetRef ?? "").frame(width: size.width, height: size.height).environment(\.colorScheme, .dark))
        r.scale = 1100 / max(size.width, size.height)
        r.isOpaque = true
        return r.uiImage
    }
}

private struct DemoPicture: View {
    var ref: String
    private let green = Color(red: 0.07, green: 0.3, blue: 0.2), gold = Color(red: 0.93, green: 0.76, blue: 0.36)

    var body: some View {
        switch ref {
        case "demo-scoreboard": phone("Scores") {
            ForEach(["Lions 3 – 1 Hawks", "Owls 2 – 2 Foxes", "Bears 0 – 4 Lions", "Hawks 1 – 0 Owls", "Foxes 5 – 3 Bears"], id: \.self) { row($0, "Tue") }
            Spacer()
            HStack { Spacer(); Text("+").font(.system(size: 30, weight: .medium)).foregroundStyle(green).frame(width: 62, height: 62).background(gold, in: Circle()) }.padding(.bottom, 24)
        }
        case "demo-addmatch": phone("Add a match") {
            row("Home team", "Lions"); row("Away team", "Hawks"); row("Date", "Tue 9 Mar"); row("Score", "3 – 1")
            Spacer()
            Text("Save match").font(.system(size: 18, weight: .semibold)).foregroundStyle(green).frame(maxWidth: .infinity, minHeight: 56).background(gold, in: Capsule()).padding(.bottom, 30)
        }
        case "demo-table": phone("League table") {
            ForEach(Array(["Lions", "Foxes", "Hawks", "Owls", "Bears"].enumerated()), id: \.offset) { i, t in row("\(i + 1)   \(t)", "\(14 - i * 3)", bold: i == 0) }
            Spacer()
        }
        case "demo-pitch":
            ZStack {
                LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.12), Color(red: 0.05, green: 0.12, blue: 0.16)], startPoint: .top, endPoint: .center)
                VStack(spacing: 0) {
                    Color.clear.frame(height: 140)
                    HStack(spacing: 0) { ForEach(0..<8, id: \.self) { i in Color(red: 0.08, green: i % 2 == 0 ? 0.38 : 0.44, blue: 0.2) } }
                }
                ForEach([70.0, 430.0], id: \.self) { x in
                    Circle().fill(RadialGradient(colors: [.white, .white.opacity(0.25), .clear], center: .center, startRadius: 2, endRadius: 80)).frame(width: 160, height: 160).position(x: x, y: 60)
                }
                Ellipse().stroke(.white.opacity(0.8), lineWidth: 3).frame(width: 190, height: 74).position(x: 250, y: 232)
                Rectangle().fill(.white.opacity(0.8)).frame(width: 3, height: 180).position(x: 250, y: 230)
            }
        case "demo-badge":
            ZStack {
                green
                Circle().stroke(gold, lineWidth: 10).padding(34)
                Circle().stroke(gold.opacity(0.6), lineWidth: 2).padding(52)
                Text("FC").font(.system(size: 92, weight: .heavy, design: .serif)).foregroundStyle(gold)
            }
        case "demo-fixtures":
            VStack(alignment: .leading, spacing: 15) {
                Text("Fixtures 2027").font(.system(size: 34, weight: .bold))
                ForEach(["9 Mar   Lions – Hawks", "16 Mar   Owls – Foxes", "23 Mar   Bears – Lions", "30 Mar   Hawks – Owls", "6 Apr   Foxes – Bears", "13 Apr   Lions – Owls", "20 Apr   Hawks – Foxes", "27 Apr   Bears – Owls", "4 May   Foxes – Lions"], id: \.self) { l in
                    VStack(alignment: .leading, spacing: 9) { Text(l).font(.system(size: 19)); Color.black.opacity(0.15).frame(height: 1) }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.black).padding(36).frame(maxWidth: .infinity, alignment: .leading).background(.white)
        default:
            VStack(alignment: .leading, spacing: 14) {
                Text("Town Five-a-side").font(.system(size: 26, weight: .bold))
                ForEach(["Rovers", "Athletic", "United", "Wanderers"], id: \.self) { t in
                    HStack { Text(t); Spacer(); ForEach(0..<5, id: \.self) { i in Circle().fill((i + t.count) % 3 == 0 ? .red : .green).frame(width: 13, height: 13) } }.font(.system(size: 19))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white).padding(30).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.08, green: 0.13, blue: 0.3))
        }
    }

    private func phone<Rows: View>(_ title: String, @ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 34, weight: .bold)).foregroundStyle(gold).padding(.top, 76).padding(.bottom, 10)
            rows()
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LinearGradient(colors: [green, Color(red: 0.03, green: 0.11, blue: 0.08)], startPoint: .top, endPoint: .bottom))
    }

    private func row(_ a: String, _ b: String, bold: Bool = false) -> some View {
        HStack { Text(a); Spacer(); Text(b).foregroundStyle(gold) }
            .font(.system(size: 19, weight: bold ? .bold : .medium)).foregroundStyle(.white)
            .padding(.horizontal, 18).frame(height: 66).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
